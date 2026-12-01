package sms

import (
	"bytes"
	"context"
	"errors"
	"log/slog"
	"strings"
	"testing"

	"github.com/g-tavares14/rota-da-luz/api/internal/email"
)

type fakeEmail struct {
	sent []email.Message
	err  error
}

func (f *fakeEmail) Send(_ context.Context, m email.Message) error {
	f.sent = append(f.sent, m)
	return f.err
}

func TestConsoleWritesToLog(t *testing.T) {
	var buf bytes.Buffer
	c := NewConsole(slog.New(slog.NewTextHandler(&buf, nil)))

	if err := c.Send(context.Background(), "+5512991234567", "seu codigo e 123456"); err != nil {
		t.Fatalf("erro inesperado: %v", err)
	}

	out := buf.String()
	if !strings.Contains(out, "+55 12 9****-4567") || !strings.Contains(out, "123456") {
		t.Errorf("log sem o número mascarado ou o texto: %s", out)
	}
	if strings.Contains(out, "991234567") {
		t.Errorf("log com o número inteiro: %s", out)
	}
}

func TestMailpitWritesLogAndEmail(t *testing.T) {
	var buf bytes.Buffer
	mail := &fakeEmail{}
	m := NewMailpit(slog.New(slog.NewTextHandler(&buf, nil)), mail)

	if err := m.Send(context.Background(), "+5512991234567", "seu codigo e 123456"); err != nil {
		t.Fatalf("erro inesperado: %v", err)
	}

	if !strings.Contains(buf.String(), "123456") {
		t.Error("não escreveu no log")
	}
	want := email.Message{
		To:      "sms-5512991234567@sms.local",
		Subject: "SMS para +5512991234567",
		Text:    "seu codigo e 123456",
	}
	if len(mail.sent) != 1 || mail.sent[0] != want {
		t.Errorf("e-mails = %+v, esperado [%+v]", mail.sent, want)
	}
}

func TestMailpitReportsEmailFailure(t *testing.T) {
	var buf bytes.Buffer
	m := NewMailpit(slog.New(slog.NewTextHandler(&buf, nil)), &fakeEmail{err: errors.New("Mailpit fora do ar")})

	if err := m.Send(context.Background(), "+5512991234567", "texto"); err == nil {
		t.Error("esperava erro com o Mailpit fora do ar")
	}
}

func TestMaskPhoneHidesUnexpectedFormats(t *testing.T) {
	// Fora do formato +55 com 11 números, nada do número vai para o log.
	for _, phone := range []string{"", "+551299123456", "+5512991234567890"} {
		if got := maskPhone(phone); got != "****" {
			t.Errorf("maskPhone(%q) = %q", phone, got)
		}
	}
}
