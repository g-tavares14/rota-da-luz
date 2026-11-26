package verification

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"time"
	"uuid"

	"github.com/g-tavares14/rota-da-luz/api/internal/email"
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
	// sendTimeout limita a espera pelo provedor de SMS ou e-mail (seção 4.4).
	sendTimeout = 10 * time.Second
	// markTimeout limita a gravação do resultado do envio.
	markTimeout = 5 * time.Second
)

// Service pede e (numa próxima entrega) confere os códigos.
type Service struct {
	repo   Repository
	sms    SMSSender
	email  EmailSender
	hasher Hasher
	limits Limits
	log    *slog.Logger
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
	id := uuid.NewV4()
	v, err := s.repo.Create(ctx, Verification{
		ID:          id,
		Channel:     dest.Channel,
		Destination: dest.Value,
		Purpose:     req.Purpose,
		CodeHash:    s.hasher.Hash(id, code),
		Status:      StatusSending,
		IP:          req.IP,
	}, s.limits.Validity, s.limits.Check)
	if err != nil {
		return Sent{}, err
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
