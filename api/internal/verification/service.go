package verification

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"net/netip"
	"time"
	"uuid"

	"github.com/g-tavares14/rota-da-luz/api/internal/email"
	"github.com/g-tavares14/rota-da-luz/api/internal/session"
)

// Repository guarda as verificações. A implementação fica em
// internal/postgres.
type Repository interface {
	// Create lê o histórico do destino e do IP, chama check com ele e, se
	// check não devolver erro, grava v com estado StatusSending. Tudo numa
	// transação travada por destino e por IP, para dois pedidos ao mesmo
	// tempo não passarem juntos do limite. Devolve v com CreatedAt e
	// ExpiresAt (CreatedAt + validity) pelo relógio do banco.
	Create(ctx context.Context, v Verification, validity time.Duration, check func(History) error) (Verification, error)
	// MarkSent passa v para StatusSent e as anteriores ainda válidas do
	// mesmo destino e finalidade para StatusReplaced.
	MarkSent(ctx context.Context, v Verification) error
	// MarkFailed passa a verificação para StatusFailed.
	MarkFailed(ctx context.Context, id uuid.UUID) error
	// ConfirmAppLogin trava a verificação id, chama decide com ela e o
	// relógio do banco e grava a tentativa. Se decide não devolver erro,
	// encontra ou cria a conta do destino e grava newSession, tudo na mesma
	// transação. O erro de decide volta como está, com a tentativa gravada.
	// Uma verificação que não existe dá ErrVerificationNotFound.
	ConfirmAppLogin(
		ctx context.Context,
		id uuid.UUID,
		decide func(v Verification, now time.Time) (Verification, error),
		newSession session.NewApp,
	) (session.Account, session.Expiry, error)
}

// SMSSender manda um SMS. Implementações em internal/sms.
type SMSSender interface {
	Send(ctx context.Context, to, text string) error
}

// EmailSender manda um e-mail. Implementação em internal/email.
type EmailSender interface {
	Send(ctx context.Context, m email.Message) error
}

// Tempos do envio.
const (
	// createTimeout limita a transação de checagem de limites e gravação inicial.
	createTimeout = 5 * time.Second
	// sendTimeout limita a espera pelo provedor de SMS ou e-mail (seção 4.4).
	sendTimeout = 10 * time.Second
	// markTimeout limita a gravação do resultado do envio.
	markTimeout = 5 * time.Second
	// confirmTimeout limita a transação da confirmação.
	confirmTimeout = 5 * time.Second
)

// Service pede e confere os códigos.
type Service struct {
	repo     Repository
	sms      SMSSender
	email    EmailSender
	hasher   Hasher
	limits   Limits
	sessions session.Policy
	log      *slog.Logger
	// generate sorteia o código. Nos testes devolve um código fixo.
	generate func() (string, error)
}

// NewService cria o serviço com os limites da especificação.
func NewService(repo Repository, sms SMSSender, email EmailSender, hasher Hasher, log *slog.Logger) *Service {
	return &Service{
		repo:     repo,
		sms:      sms,
		email:    email,
		hasher:   hasher,
		limits:   DefaultLimits,
		sessions: session.DefaultAppPolicy,
		log:      log,
		generate: GenerateCode,
	}
}

// RequestCode valida o destino, confere os limites, gera um código novo e
// envia por SMS ou e-mail. Serve também para reenviar: o código novo anula o
// anterior.
//
// Erros: ErrInvalidRequest, ErrInvalidPhone, ErrInvalidAreaCode,
// ErrInvalidEmail, *TooManyCodesError, *ResendTooSoonError e ErrSendFailed.
// Qualquer outro é falha interna.
func (s *Service) RequestCode(ctx context.Context, req Request) (Sent, error) {
	if !req.Purpose.valid() {
		return Sent{}, ErrInvalidRequest
	}
	dest, err := NormalizeDestination(req.Channel, req.Destination)
	if err != nil {
		return Sent{}, err
	}

	code, err := s.generate()
	if err != nil {
		return Sent{}, err
	}
	// history guarda o que o banco leu, para o aviso do orçamento de SMS.
	var history History
	check := func(h History) error {
		history = h
		return s.limits.Check(h)
	}
	id := uuid.NewV4()
	createCtx, cancelCreate := context.WithTimeout(ctx, createTimeout)
	v, err := s.repo.Create(createCtx, Verification{
		ID:          id,
		PanelUserID: req.PanelUserID,
		Channel:     dest.Channel,
		Destination: dest.Value,
		Purpose:     req.Purpose,
		CodeHash:    s.hasher.Hash(id, code),
		Status:      StatusSending,
		IP:          req.IP,
	}, s.limits.Validity, check)
	cancelCreate()
	if err != nil {
		return Sent{}, err
	}
	if dest.Channel == ChannelSMS {
		s.logSMSBudget(ctx, history)
	}

	// Daqui em diante o pedido já está gravado: se o app desistir no meio
	// (sinal fraco na estrada), o envio e o registro do resultado vão até o
	// fim para o banco não ficar com a verificação em "sending".
	ctx = context.WithoutCancel(ctx)
	log := s.log.With(slog.String("verification_id", id.String()), slog.String("channel", string(dest.Channel)))

	if err := s.send(ctx, dest, newMessageData(code, req.Purpose, s.limits.Validity)); err != nil {
		log.ErrorContext(ctx, "falha ao enviar o código", slog.Any("error", err))
		markCtx, cancel := context.WithTimeout(ctx, markTimeout)
		defer cancel()
		if markErr := s.repo.MarkFailed(markCtx, id); markErr != nil {
			log.ErrorContext(ctx, "falha ao marcar a verificação como falhou", slog.Any("error", markErr))
		}
		return Sent{}, fmt.Errorf("%w: %w", ErrSendFailed, err)
	}

	markCtx, cancel := context.WithTimeout(ctx, markTimeout)
	defer cancel()
	if err := s.repo.MarkSent(markCtx, v); err != nil {
		return Sent{}, fmt.Errorf("verificação: código enviado, mas não foi marcado como enviado: %w", err)
	}
	log.InfoContext(ctx, "código enviado")

	return Sent{
		ID:                id,
		Channel:           dest.Channel,
		MaskedDestination: dest.Masked(),
		ExpiresAt:         v.ExpiresAt,
		ResendAt:          v.CreatedAt.Add(s.limits.ResendWait),
	}, nil
}

// logSMSBudget avisa no log quando o orçamento de SMS passa de 80% numa
// janela, e dá erro quando chega a 100% (decisão 0022). Avisa a cada envio
// acima da marca, e não só no que a cruza: dois pedidos simultâneos podem
// pular o número exato. São no máximo 20% do orçamento em avisos.
func (s *Service) logSMSBudget(ctx context.Context, h History) {
	for _, use := range s.limits.SMSBudgetUse(h) {
		attrs := []any{slog.String("window", use.Window), slog.Int("used", use.Used), slog.Int("budget", use.Budget)}
		switch {
		case use.Exhausted():
			s.log.ErrorContext(ctx, "orçamento de SMS esgotado", attrs...)
		case use.High():
			s.log.WarnContext(ctx, "orçamento de SMS acima de 80%", attrs...)
		}
	}
}

func (s *Service) send(ctx context.Context, dest Destination, data messageData) error {
	ctx, cancel := context.WithTimeout(ctx, sendTimeout)
	defer cancel()

	switch dest.Channel {
	case ChannelSMS:
		return s.sms.Send(ctx, dest.Value, smsText(data))
	case ChannelEmail:
		msg, err := codeEmail(dest.Value, data)
		if err != nil {
			return err
		}
		return s.email.Send(ctx, msg)
	default:
		return errors.New("verificação: canal sem enviador")
	}
}

// ConfirmRequest é uma tentativa de confirmar o código, como chega da rota
// HTTP.
type ConfirmRequest struct {
	ID        uuid.UUID
	Code      string
	IP        netip.Addr
	UserAgent string
}

// ConfirmAppLogin confere o código de uma verificação do app e, se estiver
// certo, abre uma sessão para a conta do destino (criando a conta se for a
// primeira vez).
//
// Erros: ErrInvalidCode, ErrVerificationNotFound, ErrCodeExpired,
// ErrCodeBlocked, ErrCodeReplaced, ErrCodeUsed e *WrongCodeError. Qualquer
// outro é falha interna.
func (s *Service) ConfirmAppLogin(ctx context.Context, req ConfirmRequest) (session.Issued, error) {
	if !validCodeFormat(req.Code) {
		return session.Issued{}, ErrInvalidCode
	}
	newSession, tokens := session.NewAppSession(req.IP, req.UserAgent, s.sessions)
	decide := func(v Verification, now time.Time) (Verification, error) {
		return s.limits.Decide(v, PurposeAppLogin, now, func(v Verification) bool {
			return s.hasher.Check(v.CodeHash, v.ID, req.Code)
		})
	}

	// A transação vai até o fim mesmo se o app desistir no meio: uma
	// tentativa errada não pode sumir porque a conexão caiu.
	ctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), confirmTimeout)
	defer cancel()
	account, expiry, err := s.repo.ConfirmAppLogin(ctx, req.ID, decide, newSession)
	if err != nil {
		return session.Issued{}, err
	}

	s.log.InfoContext(ctx, "sessão do app aberta",
		slog.String("verification_id", req.ID.String()),
		slog.String("account_id", account.ID.String()),
		slog.String("session_id", newSession.ID.String()))
	return session.Issued{Tokens: tokens, Expiry: expiry, Account: account}, nil
}
