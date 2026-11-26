// Package email manda e-mails por SMTP com o go-mail.
//
// No computador o SMTP é o Mailpit do docker compose (nada sai para a
// internet); em produção é só trocar o host e as credenciais para o provedor.
package email

import (
	"context"
	"fmt"

	"github.com/wneessen/go-mail"
)

// Message é um e-mail pronto para enviar, com texto e HTML.
type Message struct {
	To      string
	Subject string
	Text    string
	// HTML é opcional. Quando existe, vai como alternativa ao texto.
	HTML string
}

// SMTPConfig diz como falar com o servidor SMTP.
type SMTPConfig struct {
	Host     string
	Port     int
	Username string // vazio: sem login (Mailpit)
	Password string
	From     string
	// RequireTLS exige STARTTLS. Sem ele, usa TLS só se o servidor oferecer
	// (o Mailpit não oferece).
	RequireTLS bool
}

// SMTP manda e-mails por um servidor SMTP.
type SMTP struct {
	cfg SMTPConfig
}

// NewSMTP cria o enviador. Não conecta ainda: a conexão é aberta a cada
// envio, assim uma queda do servidor não deixa uma conexão velha para trás.
func NewSMTP(cfg SMTPConfig) (*SMTP, error) {
	if cfg.Host == "" || cfg.Port == 0 || cfg.From == "" {
		return nil, fmt.Errorf("email: host, porta e remetente são obrigatórios")
	}
	return &SMTP{cfg: cfg}, nil
}

// Send monta e envia a mensagem. O ctx limita o tempo do envio.
func (s *SMTP) Send(ctx context.Context, m Message) error {
	msg := mail.NewMsg()
	if err := msg.From(s.cfg.From); err != nil {
		return fmt.Errorf("email: remetente inválido: %w", err)
	}
	if err := msg.To(m.To); err != nil {
		return fmt.Errorf("email: destinatário inválido: %w", err)
	}
	msg.Subject(m.Subject)
	msg.SetBodyString(mail.TypeTextPlain, m.Text)
	if m.HTML != "" {
		msg.AddAlternativeString(mail.TypeTextHTML, m.HTML)
	}

	client, err := mail.NewClient(s.cfg.Host, s.clientOptions()...)
	if err != nil {
		return fmt.Errorf("email: cliente SMTP: %w", err)
	}
	if err := client.DialAndSendWithContext(ctx, msg); err != nil {
		return fmt.Errorf("email: envio para o SMTP %s: %w", s.cfg.Host, err)
	}
	return nil
}

func (s *SMTP) clientOptions() []mail.Option {
	policy := mail.TLSOpportunistic
	if s.cfg.RequireTLS {
		policy = mail.TLSMandatory
	}
	// A porta vem depois da política de TLS para não ser trocada por ela.
	opts := []mail.Option{mail.WithTLSPolicy(policy), mail.WithPort(s.cfg.Port)}
	if s.cfg.Username != "" {
		opts = append(opts,
			mail.WithSMTPAuth(mail.SMTPAuthAutoDiscover),
			mail.WithUsername(s.cfg.Username),
			mail.WithPassword(s.cfg.Password),
		)
	}
	return opts
}
