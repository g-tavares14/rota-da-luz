// Package sms tem os enviadores de SMS.
//
// Por enquanto só existem os falsos, para desenvolvimento: Console escreve o
// SMS no log e Mailpit também manda uma cópia para a caixa do Mailpit. Um
// provedor de verdade (Zenvia ou Twilio) entra aqui com o mesmo método Send.
package sms

import (
	"context"
	"fmt"
	"log/slog"
	"strings"

	"github.com/g-tavares14/rota-da-luz/api/internal/email"
)

// Console escreve o SMS no log da API em vez de enviar. O texto do SMS, com
// o código, vai para o log de propósito: só serve para desenvolvimento, e a
// config não deixa usar em produção.
type Console struct {
	log *slog.Logger
}

// NewConsole cria o enviador falso que escreve no log.
func NewConsole(log *slog.Logger) Console {
	return Console{log: log}
}

// Send escreve o SMS no log.
func (c Console) Send(ctx context.Context, to, text string) error {
	c.log.InfoContext(ctx, "SMS falso (não enviado)",
		slog.String("to", maskPhone(to)),
		slog.String("text", text),
	)
	return nil
}

// emailSender é o que o Mailpit precisa do pacote email.
type emailSender interface {
	Send(ctx context.Context, m email.Message) error
}

// Mailpit escreve o SMS no log e manda uma cópia como e-mail para o Mailpit
// (sms-5512991234567@sms.local), assim os códigos por SMS e por e-mail ficam
// na mesma página (http://localhost:8025).
type Mailpit struct {
	console Console
	email   emailSender
}

// NewMailpit cria o enviador falso que escreve no log e no Mailpit.
func NewMailpit(log *slog.Logger, sender emailSender) Mailpit {
	return Mailpit{console: NewConsole(log), email: sender}
}

// Send escreve o SMS no log e manda a cópia para o Mailpit.
func (m Mailpit) Send(ctx context.Context, to, text string) error {
	if err := m.console.Send(ctx, to, text); err != nil {
		return err
	}
	err := m.email.Send(ctx, email.Message{
		To:      "sms-" + strings.TrimPrefix(to, "+") + "@sms.local",
		Subject: "SMS para " + to,
		Text:    text,
	})
	if err != nil {
		return fmt.Errorf("sms: cópia no Mailpit: %w", err)
	}
	return nil
}

// maskPhone esconde o meio do número no log: +55 12 9****-4567.
func maskPhone(e164 string) string {
	if len(e164) != 14 {
		return "****"
	}
	return e164[:3] + " " + e164[3:5] + " " + e164[5:6] + "****-" + e164[10:]
}
