package postgres

import (
	"context"
	"io"
	"log/slog"
	"os"
	"strings"
	"testing"
	"time"
	"uuid"

	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/g-tavares14/rota-da-luz/api/internal/session"
	"github.com/g-tavares14/rota-da-luz/api/internal/verification"
	"github.com/g-tavares14/rota-da-luz/api/migrations"
)

func TestConnect(t *testing.T) {
	ctx := context.Background()

	t.Run("URL inválida", func(t *testing.T) {
		if _, err := Connect(ctx, "://invalida"); err == nil || !strings.Contains(err.Error(), "configuração inválida") {
			t.Errorf("err = %v", err)
		}
	})

	t.Run("banco fora do ar", func(t *testing.T) {
		_, err := Connect(ctx, "postgres://ninguem@127.0.0.1:1/nada?connect_timeout=1")
		if err == nil || !strings.Contains(err.Error(), "banco não respondeu") {
			t.Errorf("err = %v", err)
		}
	})

	t.Run("banco no ar", func(t *testing.T) {
		url := os.Getenv("TEST_DATABASE_URL")
		if url == "" {
			t.Skip("TEST_DATABASE_URL não definida")
		}
		pool, err := Connect(ctx, url)
		if err != nil {
			t.Fatalf("Connect: %v", err)
		}
		defer pool.Close()
		if got := pool.Config().MaxConns; got != defaultPoolMaxConns {
			t.Errorf("MaxConns = %d, esperado o padrão %d", got, defaultPoolMaxConns)
		}
	})
}

// TestClosedPoolReturnsErrors confere que cada operação devolve o erro do
// banco em vez de engolir ou entrar em pânico, quando o banco cai.
func TestClosedPoolReturnsErrors(t *testing.T) {
	pool := testPool(t)
	pool.Close()
	ctx := context.Background()
	verifications := NewVerifications(pool)
	sessions := NewSessions(pool)
	discard := slog.New(slog.NewTextHandler(io.Discard, nil))

	calls := map[string]func() error{
		"Verifications.Create": func() error {
			_, err := verifications.Create(ctx, newVerification("+5512991234567"), time.Minute, allow)
			return err
		},
		"Verifications.MarkSent": func() error {
			return verifications.MarkSent(ctx, newVerification("+5512991234567"))
		},
		"Verifications.MarkFailed": func() error { return verifications.MarkFailed(ctx, uuid.NewV4()) },
		"Verifications.SMSConversion": func() error {
			_, err := verifications.SMSConversion(ctx)
			return err
		},
		"Verifications.DeleteOld": func() error {
			_, err := verifications.DeleteOld(ctx)
			return err
		},
		"Verifications.ConfirmAppLogin": func() error {
			_, _, err := verifications.ConfirmAppLogin(ctx, uuid.NewV4(), decideWith(true), newAppSession())
			return err
		},
		"Sessions.AppSessionByAccessHash": func() error {
			_, err := sessions.AppSessionByAccessHash(ctx, []byte("x"))
			return err
		},
		"Sessions.RefreshApp": func() error {
			next, _ := newRotation()
			_, _, err := sessions.RefreshApp(ctx, []byte("x"), session.DefaultAppPolicy.DecideRefresh, next)
			return err
		},
		"Sessions.RevokeApp": func() error {
			return sessions.RevokeApp(ctx, uuid.NewV4(), session.RevokedLogout)
		},
		"Sessions.DeleteOld": func() error {
			_, err := sessions.DeleteOld(ctx)
			return err
		},
		"Accounts.DeleteOld": func() error {
			_, err := NewAccounts(pool).DeleteOld(ctx)
			return err
		},
		"Profiles.ByAccount": func() error {
			_, err := NewProfiles(pool).ByAccount(ctx, uuid.NewV4())
			return err
		},
		"TryWithLock": func() error {
			_, err := TryWithLock(ctx, pool, LockCleanup, func(context.Context) error { return nil })
			return err
		},
		"Migrate": func() error { return Migrate(ctx, pool, migrations.FS, discard) },
	}
	for name, call := range calls {
		t.Run(name, func(t *testing.T) {
			if err := call(); err == nil {
				t.Error("esperava erro com o pool fechado")
			}
		})
	}
}

// breakTable faz todo INSERT ou UPDATE novo na tabela falhar, como uma
// queda do banco no meio da transação. NOT VALID deixa as linhas que já
// estão lá em paz.
func breakTable(t *testing.T, pool *pgxpool.Pool, table string) (fix func()) {
	t.Helper()
	ctx := context.Background()
	if _, err := pool.Exec(ctx, "ALTER TABLE "+table+" ADD CONSTRAINT quebrada CHECK (false) NOT VALID"); err != nil {
		t.Fatalf("quebrar %s: %v", table, err)
	}
	return func() {
		if _, err := pool.Exec(ctx, "ALTER TABLE "+table+" DROP CONSTRAINT quebrada"); err != nil {
			t.Fatalf("consertar %s: %v", table, err)
		}
	}
}

// TestConfirmAppLoginRollsBackWhenSessionFails: se a sessão não grava, nada
// da confirmação fica (nem a conta nem o código usado), e o mesmo código
// funciona depois.
func TestConfirmAppLoginRollsBackWhenSessionFails(t *testing.T) {
	pool := testPool(t)
	repo := NewVerifications(pool)
	v := sentVerification(t, repo, verification.ChannelSMS, "+5512991234567")

	fix := breakTable(t, pool, "sessions")
	if _, _, err := repo.ConfirmAppLogin(context.Background(), v.ID, decideWith(true), newAppSession()); err == nil {
		t.Fatal("esperava erro com a tabela de sessões quebrada")
	}
	if n := countRows(t, pool, "SELECT count(*) FROM accounts"); n != 0 {
		t.Errorf("%d contas ficaram de uma confirmação que falhou", n)
	}
	if got := statusOf(t, pool, v.ID); got != verification.StatusSent {
		t.Errorf("status = %s, esperado que o código continue valendo", got)
	}
	fix()

	if _, _, err := repo.ConfirmAppLogin(context.Background(), v.ID, decideWith(true), newAppSession()); err != nil {
		t.Errorf("o mesmo código deveria entrar depois do conserto: %v", err)
	}
}

// TestConfirmAppLoginFailsWhenAccountFails: sem conseguir criar a conta, a
// confirmação devolve o erro e não abre sessão.
func TestConfirmAppLoginFailsWhenAccountFails(t *testing.T) {
	pool := testPool(t)
	repo := NewVerifications(pool)
	v := sentVerification(t, repo, verification.ChannelSMS, "+5512991234567")

	breakTable(t, pool, "accounts")
	if _, _, err := repo.ConfirmAppLogin(context.Background(), v.ID, decideWith(true), newAppSession()); err == nil {
		t.Fatal("esperava erro com a tabela de contas quebrada")
	}
	if n := countRows(t, pool, "SELECT count(*) FROM sessions"); n != 0 {
		t.Errorf("%d sessões abertas sem conta", n)
	}
}

// TestConfirmAppLoginWrongCodeFailsToSave: com o código errado, a tentativa
// precisa ser gravada; se não grava, o erro do banco volta no lugar do
// "código errado", para a tentativa não sair de graça.
func TestConfirmAppLoginWrongCodeFailsToSave(t *testing.T) {
	pool := testPool(t)
	repo := NewVerifications(pool)
	v := sentVerification(t, repo, verification.ChannelSMS, "+5512991234567")

	breakTable(t, pool, "verifications")
	_, _, err := repo.ConfirmAppLogin(context.Background(), v.ID, decideWith(false), newAppSession())
	if err == nil {
		t.Fatal("esperava erro")
	}
	if !strings.Contains(err.Error(), "postgres: confirmar código") {
		t.Errorf("err = %v: a falha ao gravar não pode virar só \"código errado\"", err)
	}
}

// TestRefreshAppRollsBackWhenRotationFails: se a troca do par não grava, o
// refresh antigo continua valendo e o app pode tentar de novo.
func TestRefreshAppRollsBackWhenRotationFails(t *testing.T) {
	pool := testPool(t)
	sessions := NewSessions(pool)
	_, tokens := openAppSession(t, pool, "+5512991234567")

	fix := breakTable(t, pool, "sessions")
	if _, _, err := refresh(sessions, tokens.Refresh); err == nil {
		t.Fatal("esperava erro com a tabela de sessões quebrada")
	}
	fix()

	if !accessWorks(t, sessions, tokens.Access) {
		t.Error("o acesso antigo deveria continuar valendo depois da troca que falhou")
	}
	if _, _, err := refresh(sessions, tokens.Refresh); err != nil {
		t.Errorf("o refresh antigo deveria continuar valendo: %v", err)
	}
}

func TestVerificationsWritesFailWhenTableBroken(t *testing.T) {
	pool := testPool(t)
	repo := NewVerifications(pool)
	ctx := context.Background()
	created, err := repo.Create(ctx, newVerification("+5512991234567"), 10*time.Minute, allow)
	if err != nil {
		t.Fatal(err)
	}

	breakTable(t, pool, "verifications")
	if _, err := repo.Create(ctx, newVerification("+5512997654321"), 10*time.Minute, allow); err == nil {
		t.Error("Create deveria falhar")
	}
	if err := repo.MarkSent(ctx, created); err == nil {
		t.Error("MarkSent deveria falhar")
	}
	if n := countRows(t, pool, "SELECT count(*) FROM verifications"); n != 1 {
		t.Errorf("verificações = %d, esperado só a de antes", n)
	}
}

func TestRevokeAppFailsWhenTableBroken(t *testing.T) {
	pool := testPool(t)
	sessions := NewSessions(pool)
	_, tokens := openAppSession(t, pool, "+5512991234567")
	current, err := sessions.AppSessionByAccessHash(context.Background(), session.Hash(tokens.Access))
	if err != nil {
		t.Fatal(err)
	}

	breakTable(t, pool, "sessions")
	if err := sessions.RevokeApp(context.Background(), current.ID, session.RevokedLogout); err == nil {
		t.Error("RevokeApp deveria devolver o erro do banco")
	}
}
