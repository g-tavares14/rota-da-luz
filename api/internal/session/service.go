package session

import (
	"context"
	"errors"
	"log/slog"
	"time"
	"uuid"
)

// Repository guarda as sessões do app. A implementação fica em
// internal/postgres.
type Repository interface {
	// AppSessionByAccessHash acha a sessão ativa pelo SHA-256 do token de
	// acesso, com a conta dona, e marca o primeiro uso do token (o que
	// Stored.AccessUsed lê na renovação). Sem sessão válida: ErrNotFound.
	AppSessionByAccessHash(ctx context.Context, accessHash []byte) (Current, error)
	// RefreshApp trava a sessão cujo token de renovação atual ou anterior
	// tem o hash refreshHash, chama decide com ela e o relógio do banco e
	// aplica a ação: grava next (RefreshRotate e RefreshRetry) ou revoga a
	// sessão (RefreshRevoke), numa transação só. O erro de decide volta
	// como está, depois do COMMIT. Nenhuma sessão com o hash dá
	// ErrInvalidRefreshToken.
	RefreshApp(
		ctx context.Context,
		refreshHash []byte,
		decide func(s Stored, now time.Time) (RefreshAction, error),
		next Rotation,
	) (Account, Expiry, error)
	// RevokeApp derruba a sessão do app com o motivo, pelo relógio do
	// banco. Uma sessão já derrubada fica como está, com o motivo e a hora
	// dela, e não é erro.
	RevokeApp(ctx context.Context, id uuid.UUID, reason RevokedReason) error
}

// Prazos das operações no banco.
const (
	// accessLookupTimeout limita a busca da sessão pelo token de acesso.
	accessLookupTimeout = 3 * time.Second
	// refreshTimeout limita a transação da renovação.
	refreshTimeout = 5 * time.Second
	// logoutTimeout limita a revogação na saída.
	logoutTimeout = 5 * time.Second
)

// Service cuida das sessões do app depois que elas abrem: conferir o token
// de acesso, renovar e sair.
type Service struct {
	repo   Repository
	policy Policy
	log    *slog.Logger
}

// NewService cria o serviço com os prazos da especificação.
func NewService(repo Repository, log *slog.Logger) *Service {
	return &Service{repo: repo, policy: DefaultAppPolicy, log: log}
}

// AppSessionByAccessHash acha a sessão do app pelo SHA-256 do token de
// acesso. Veja Repository.
func (s *Service) AppSessionByAccessHash(ctx context.Context, accessHash []byte) (Current, error) {
	ctx, cancel := context.WithTimeout(ctx, accessLookupTimeout)
	defer cancel()
	return s.repo.AppSessionByAccessHash(ctx, accessHash)
}

// Refresh troca o token de renovação por um par novo (seção 3.2). Os erros
// esperados são ErrInvalidRefreshToken, ErrSessionExpired e
// ErrSessionRevoked; qualquer outro é falha do banco.
func (s *Service) Refresh(ctx context.Context, refreshToken string) (Issued, error) {
	// Um token sem o formato não existe no banco.
	if !ValidRefreshToken(refreshToken) {
		return Issued{}, ErrInvalidRefreshToken
	}

	next, tokens := newRotation(s.policy)
	var sessionID uuid.UUID
	var action RefreshAction
	var orphaned bool
	decide := func(stored Stored, now time.Time) (RefreshAction, error) {
		sessionID = stored.ID
		orphaned = stored.Orphaned
		var err error
		action, err = s.policy.DecideRefresh(stored, now)
		return action, err
	}

	// A transação vai até o fim mesmo se o app desistir no meio: a troca e
	// a revogação por reuso não podem sumir porque a conexão caiu.
	ctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), refreshTimeout)
	defer cancel()
	account, expiry, err := s.repo.RefreshApp(ctx, Hash(refreshToken), decide, next)
	if errors.Is(err, ErrSessionRevoked) && action == RefreshRevoke {
		msg := "token de renovação anterior usado depois da folga, com o par atual já em uso; sessão revogada"
		if orphaned {
			msg = "token de renovação tirado do lugar por um pedido repetido com o anterior; sessão revogada"
		}
		s.log.WarnContext(ctx, msg, slog.String("session_id", sessionID.String()))
	}
	if err != nil {
		return Issued{}, err
	}

	s.log.InfoContext(ctx, "sessão do app renovada",
		slog.String("session_id", sessionID.String()),
		slog.String("account_id", account.ID.String()),
		slog.Bool("retry", action == RefreshRetry))
	return Issued{Tokens: tokens, Expiry: expiry, Account: account}, nil
}

// Logout encerra a sessão do app (seção 3.6): o token de acesso e o de
// renovação deixam de valer na hora. Qualquer erro é falha do banco.
func (s *Service) Logout(ctx context.Context, current Current) error {
	// A revogação vai até o fim mesmo se o app desistir no meio: ele apaga
	// os tokens de qualquer jeito, e a sessão não pode continuar valendo
	// porque a conexão caiu.
	ctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), logoutTimeout)
	defer cancel()
	if err := s.repo.RevokeApp(ctx, current.ID, RevokedLogout); err != nil {
		return err
	}

	s.log.InfoContext(ctx, "sessão do app encerrada",
		slog.String("session_id", current.ID.String()),
		slog.String("account_id", current.Account.ID.String()))
	return nil
}
