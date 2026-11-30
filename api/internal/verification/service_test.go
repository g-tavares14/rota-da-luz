package verification

import (
	"bytes"
	"context"
	"errors"
	"io"
	"log/slog"
	"net/netip"
	"strings"
	"testing"
	"time"
	"uuid"

	"github.com/g-tavares14/rota-da-luz/api/internal/email"
	"github.com/g-tavares14/rota-da-luz/api/internal/session"
)

// fakeRepo guarda as verificações na memória, com um relógio fixo.
type fakeRepo struct {
	now       time.Time
	history   History
	created   []Verification
	sent      []uuid.UUID
	failed    []uuid.UUID
	createErr error

	// Para a confirmação: as verificações por id, a conta que a
	// confirmação devolve e as sessões gravadas.
	byID     map[uuid.UUID]Verification
	account  session.Account
	sessions []session.NewApp
}

func (r *fakeRepo) Create(_ context.Context, v Verification, validity time.Duration, check func(History) error) (Verification, error) {
	if r.createErr != nil {
		return Verification{}, r.createErr
	}
	h := r.history
	h.Now = r.now
	if err := check(h); err != nil {
		return Verification{}, err
	}
	v.CreatedAt = r.now
	v.ExpiresAt = r.now.Add(validity)
	r.created = append(r.created, v)
	return v, nil
}

func (r *fakeRepo) MarkSent(_ context.Context, v Verification) error {
	r.sent = append(r.sent, v.ID)
	return nil
}

func (r *fakeRepo) MarkFailed(_ context.Context, id uuid.UUID) error {
	r.failed = append(r.failed, id)
	return nil
}

func (r *fakeRepo) ConfirmAppLogin(
	_ context.Context,
	id uuid.UUID,
	decide func(Verification, time.Time) (Verification, error),
	newSession session.NewApp,
) (session.Account, session.Expiry, error) {
	v, ok := r.byID[id]
	if !ok {
		return session.Account{}, session.Expiry{}, ErrVerificationNotFound
	}
	decided, err := decide(v, r.now)
	r.byID[id] = decided
	if err != nil {
		return session.Account{}, session.Expiry{}, err
	}
	r.sessions = append(r.sessions, newSession)
	return r.account, session.Expiry{
		AccessExpiresAt:  r.now.Add(newSession.Policy.AccessTTL),
		RefreshExpiresAt: r.now.Add(newSession.Policy.RefreshIdle),
	}, nil
}

// fakeSMS guarda os SMS enviados.
type fakeSMS struct {
	to, text []string
	err      error
}

func (s *fakeSMS) Send(_ context.Context, to, text string) error {
	if s.err != nil {
		return s.err
	}
	s.to = append(s.to, to)
	s.text = append(s.text, text)
	return nil
}

// fakeEmail guarda os e-mails enviados.
type fakeEmail struct {
	sent []email.Message
	err  error
}

func (e *fakeEmail) Send(_ context.Context, m email.Message) error {
	if e.err != nil {
		return e.err
	}
	e.sent = append(e.sent, m)
	return nil
}

type serviceFixture struct {
	svc    *Service
	repo   *fakeRepo
	sms    *fakeSMS
	email  *fakeEmail
	hasher Hasher
	now    time.Time
}

func newFixture() serviceFixture {
	now := time.Date(2027, 3, 10, 9, 0, 0, 0, time.UTC)
	f := serviceFixture{
		repo:   &fakeRepo{now: now},
		sms:    &fakeSMS{},
		email:  &fakeEmail{},
		hasher: NewHasher([]byte("chave-de-teste")),
		now:    now,
	}
	f.svc = NewService(f.repo, f.sms, f.email, f.hasher, slog.New(slog.NewTextHandler(io.Discard, nil)))
	f.svc.generate = func() (string, error) { return "004512", nil }
	return f
}

var testIP = netip.MustParseAddr("203.0.113.7")

func TestRequestCodeBySMS(t *testing.T) {
	f := newFixture()

	sent, err := f.svc.RequestCode(context.Background(), Request{
		Channel: ChannelSMS, Destination: "(12) 99123-4567", Purpose: PurposeAppLogin, IP: testIP,
	})
	if err != nil {
		t.Fatalf("erro inesperado: %v", err)
	}

	want := Sent{
		ID:                sent.ID,
		Channel:           ChannelSMS,
		MaskedDestination: "(12) 9****-4567",
		ExpiresAt:         f.now.Add(10 * time.Minute),
		ResendAt:          f.now.Add(60 * time.Second),
	}
	if sent != want {
		t.Errorf("resposta = %+v, esperado %+v", sent, want)
	}

	if len(f.sms.to) != 1 || f.sms.to[0] != "+5512991234567" {
		t.Fatalf("SMS para %v, esperado um para +5512991234567", f.sms.to)
	}
	wantText := "Rota da Luz: seu codigo e 004512. Vale por 10 min. Nao passe para ninguem."
	if f.sms.text[0] != wantText {
		t.Errorf("texto = %q, esperado %q", f.sms.text[0], wantText)
	}
	if len(f.email.sent) != 0 {
		t.Errorf("mandou %d e-mails por engano", len(f.email.sent))
	}

	v := f.repo.created[0]
	if v.ID != sent.ID || v.Destination != "+5512991234567" || v.Status != StatusSending || v.IP != testIP {
		t.Errorf("gravou %+v", v)
	}
	if !f.hasher.Check(v.CodeHash, v.ID, "004512") {
		t.Error("o hash gravado não confere com o código enviado")
	}
	if len(f.repo.sent) != 1 || f.repo.sent[0] != sent.ID {
		t.Errorf("MarkSent = %v, esperado [%v]", f.repo.sent, sent.ID)
	}
}

func TestRequestCodeByEmail(t *testing.T) {
	f := newFixture()

	sent, err := f.svc.RequestCode(context.Background(), Request{
		Channel: ChannelEmail, Destination: " Ana@Email.com ", Purpose: PurposePanelLogin, IP: testIP,
	})
	if err != nil {
		t.Fatalf("erro inesperado: %v", err)
	}

	if sent.MaskedDestination != "a***@email.com" {
		t.Errorf("destino mascarado = %q", sent.MaskedDestination)
	}
	if len(f.email.sent) != 1 {
		t.Fatalf("mandou %d e-mails, esperado 1", len(f.email.sent))
	}
	m := f.email.sent[0]
	if m.To != "ana@email.com" {
		t.Errorf("para = %q", m.To)
	}
	if m.Subject != "Seu código da Rota da Luz: 004512" {
		t.Errorf("assunto = %q", m.Subject)
	}
	for _, part := range []string{m.Text, m.HTML} {
		if !strings.Contains(part, "004512") || !strings.Contains(part, "10 minutos") || !strings.Contains(part, "no painel") {
			t.Errorf("corpo sem o código, a validade ou a finalidade:\n%s", part)
		}
	}
	if len(f.sms.to) != 0 {
		t.Errorf("mandou %d SMS por engano", len(f.sms.to))
	}
}

func TestRequestCodeRejectsBeforeSaving(t *testing.T) {
	cases := []struct {
		name    string
		req     Request
		wantErr error
	}{
		{"canal desconhecido", Request{Channel: "pombo", Destination: "x", Purpose: PurposeAppLogin}, ErrInvalidRequest},
		{"finalidade desconhecida", Request{Channel: ChannelSMS, Destination: "12991234567", Purpose: "outra"}, ErrInvalidRequest},
		{"sem finalidade", Request{Channel: ChannelSMS, Destination: "12991234567"}, ErrInvalidRequest},
		{"celular inválido", Request{Channel: ChannelSMS, Destination: "123", Purpose: PurposeAppLogin}, ErrInvalidPhone},
		{"DDD inválido", Request{Channel: ChannelSMS, Destination: "20991234567", Purpose: PurposeAppLogin}, ErrInvalidAreaCode},
		{"e-mail inválido", Request{Channel: ChannelEmail, Destination: "ana@", Purpose: PurposeAppLogin}, ErrInvalidEmail},
	}

	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			f := newFixture()
			_, err := f.svc.RequestCode(context.Background(), c.req)
			if !errors.Is(err, c.wantErr) {
				t.Errorf("erro = %v, esperado %v", err, c.wantErr)
			}
			if len(f.repo.created) != 0 || len(f.sms.to) != 0 || len(f.email.sent) != 0 {
				t.Error("gravou ou enviou um pedido inválido")
			}
		})
	}
}

func TestRequestCodeRespectsLimits(t *testing.T) {
	f := newFixture()
	f.repo.history = History{
		DestinationRequests: []time.Time{f.now.Add(-20 * time.Second)},
		LastSentAt:          f.now.Add(-20 * time.Second),
	}

	_, err := f.svc.RequestCode(context.Background(), Request{
		Channel: ChannelSMS, Destination: "12991234567", Purpose: PurposeAppLogin, IP: testIP,
	})

	var tooSoon *ResendTooSoonError
	if !errors.As(err, &tooSoon) {
		t.Fatalf("erro = %v, esperado ResendTooSoonError", err)
	}
	if tooSoon.Wait != 40*time.Second {
		t.Errorf("espera = %v, esperado 40s", tooSoon.Wait)
	}
	if len(f.sms.to) != 0 {
		t.Error("enviou SMS mesmo fora do limite")
	}
}

func TestRequestCodeSMSBudgetExhausted(t *testing.T) {
	f := newFixture()
	f.repo.history = History{SMSLastHour: 200, SMSLastDay: 200}

	_, err := f.svc.RequestCode(context.Background(), Request{
		Channel: ChannelSMS, Destination: "12991234567", Purpose: PurposeAppLogin, IP: testIP,
	})

	if !errors.Is(err, ErrSendFailed) || !errors.Is(err, ErrSMSBudgetExhausted) {
		t.Fatalf("erro = %v, esperado o orçamento esgotado junto com a falha no envio", err)
	}
	if len(f.sms.to) != 0 || len(f.repo.created) != 0 {
		t.Error("enviou ou gravou um SMS com o orçamento esgotado")
	}
}

func TestRequestCodeLogsSMSBudget(t *testing.T) {
	for _, c := range []struct {
		name    string
		channel Channel
		dest    string
		history History
		want    []string
		notWant []string
	}{
		{"longe dos 80%", ChannelSMS, "12991234567", History{SMSLastHour: 10, SMSLastDay: 10}, nil, []string{"orçamento"}},
		{"80% da hora", ChannelSMS, "12991234567", History{SMSLastHour: 159, SMSLastDay: 159},
			[]string{`"level":"WARN","msg":"orçamento de SMS acima de 80%","window":"hour","used":160,"budget":200`}, []string{`"window":"day"`}},
		{"último lugar do dia", ChannelSMS, "12991234567", History{SMSLastHour: 5, SMSLastDay: 999},
			[]string{`"level":"ERROR","msg":"orçamento de SMS esgotado","window":"day","used":1000,"budget":1000`}, []string{`"window":"hour"`}},
		{"e-mail não usa o orçamento", ChannelEmail, "ana@email.com", History{SMSLastHour: 199, SMSLastDay: 999}, nil, []string{"orçamento"}},
	} {
		t.Run(c.name, func(t *testing.T) {
			f := newFixture()
			var logs bytes.Buffer
			f.svc.log = slog.New(slog.NewJSONHandler(&logs, nil))
			f.repo.history = c.history

			if _, err := f.svc.RequestCode(context.Background(), Request{
				Channel: c.channel, Destination: c.dest, Purpose: PurposeAppLogin, IP: testIP,
			}); err != nil {
				t.Fatalf("RequestCode: %v", err)
			}
			for _, want := range c.want {
				if !strings.Contains(logs.String(), want) {
					t.Errorf("log sem %s:\n%s", want, logs.String())
				}
			}
			for _, notWant := range c.notWant {
				if strings.Contains(logs.String(), notWant) {
					t.Errorf("log com %s:\n%s", notWant, logs.String())
				}
			}
		})
	}
}

func TestRequestCodeSendFailure(t *testing.T) {
	f := newFixture()
	f.sms.err = errors.New("provedor fora do ar")

	_, err := f.svc.RequestCode(context.Background(), Request{
		Channel: ChannelSMS, Destination: "12991234567", Purpose: PurposeAppLogin, IP: testIP,
	})

	if !errors.Is(err, ErrSendFailed) {
		t.Fatalf("erro = %v, esperado ErrSendFailed", err)
	}
	if len(f.repo.failed) != 1 || f.repo.failed[0] != f.repo.created[0].ID {
		t.Errorf("MarkFailed = %v, esperado a verificação criada", f.repo.failed)
	}
	if len(f.repo.sent) != 0 {
		t.Error("marcou como enviada um código que não saiu")
	}
}

func TestRequestCodeRepositoryError(t *testing.T) {
	f := newFixture()
	f.repo.createErr = errors.New("banco fora do ar")

	_, err := f.svc.RequestCode(context.Background(), Request{
		Channel: ChannelEmail, Destination: "ana@email.com", Purpose: PurposeAppLogin, IP: testIP,
	})

	if err == nil || errors.Is(err, ErrSendFailed) {
		t.Fatalf("erro = %v, esperado o erro do banco", err)
	}
	if len(f.email.sent) != 0 {
		t.Error("enviou sem conseguir gravar")
	}
}

func TestSMSTextFitsOneMessage(t *testing.T) {
	text := smsText(newMessageData("999999", PurposeAppLogin, DefaultLimits.Validity))
	if len(text) > 160 {
		t.Errorf("SMS com %d caracteres, cabe 160", len(text))
	}
	for _, r := range text {
		if r > 127 {
			t.Errorf("SMS com %q: acento derruba o limite para 70 caracteres", r)
		}
	}
}
