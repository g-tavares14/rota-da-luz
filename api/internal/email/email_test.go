package email

import (
	"bufio"
	"context"
	"encoding/base64"
	"net"
	"strings"
	"sync"
	"testing"
	"time"
)

// fakeSMTP é um servidor SMTP mínimo, só para os testes: aceita uma
// mensagem por conexão e guarda o que recebeu. Não oferece STARTTLS, como o
// Mailpit. Com authMechs, anuncia esses mecanismos de login e aceita
// qualquer credencial.
type fakeSMTP struct {
	ln        net.Listener
	authMechs string

	mu       sync.Mutex
	commands []string
	data     string
}

func startFakeSMTP(t *testing.T, authMechs string) *fakeSMTP {
	t.Helper()
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("abrir porta: %v", err)
	}
	s := &fakeSMTP{ln: ln, authMechs: authMechs}
	t.Cleanup(func() { _ = ln.Close() })
	go s.serve()
	return s
}

func (s *fakeSMTP) port() int {
	return s.ln.Addr().(*net.TCPAddr).Port
}

func (s *fakeSMTP) serve() {
	for {
		conn, err := s.ln.Accept()
		if err != nil {
			return
		}
		go s.handle(conn)
	}
}

func (s *fakeSMTP) handle(conn net.Conn) {
	defer conn.Close()
	_ = conn.SetDeadline(time.Now().Add(5 * time.Second))
	r := bufio.NewReader(conn)
	reply := func(lines ...string) {
		for _, l := range lines {
			_, _ = conn.Write([]byte(l + "\r\n"))
		}
	}

	reply("220 fake ESMTP")
	for {
		line, err := r.ReadString('\n')
		if err != nil {
			return
		}
		line = strings.TrimRight(line, "\r\n")
		cmd := strings.ToUpper(line)
		s.mu.Lock()
		s.commands = append(s.commands, line)
		s.mu.Unlock()

		switch {
		case strings.HasPrefix(cmd, "EHLO"):
			if s.authMechs != "" {
				reply("250-fake", "250 AUTH "+s.authMechs)
			} else {
				reply("250 fake")
			}
		case strings.HasPrefix(cmd, "AUTH CRAM-MD5"):
			// Desafio fixo; a resposta do cliente não é conferida.
			reply("334 " + base64.StdEncoding.EncodeToString([]byte("<1.2@fake>")))
			if _, err := r.ReadString('\n'); err != nil {
				return
			}
			reply("235 2.7.0 ok")
		case strings.HasPrefix(cmd, "AUTH"):
			reply("235 2.7.0 ok")
		case strings.HasPrefix(cmd, "MAIL FROM"), strings.HasPrefix(cmd, "RCPT TO"), cmd == "RSET", cmd == "NOOP":
			reply("250 ok")
		case cmd == "DATA":
			reply("354 manda")
			var b strings.Builder
			for {
				l, err := r.ReadString('\n')
				if err != nil {
					return
				}
				if l == ".\r\n" {
					break
				}
				b.WriteString(l)
			}
			s.mu.Lock()
			s.data = b.String()
			s.mu.Unlock()
			reply("250 ok")
		case cmd == "QUIT":
			reply("221 tchau")
			return
		default:
			reply("502 não sei")
		}
	}
}

func (s *fakeSMTP) received() (commands []string, data string) {
	s.mu.Lock()
	defer s.mu.Unlock()
	return append([]string(nil), s.commands...), s.data
}

func hasCommand(commands []string, prefix string) bool {
	for _, c := range commands {
		if strings.HasPrefix(strings.ToUpper(c), prefix) {
			return true
		}
	}
	return false
}

func TestNewSMTPRequiresHostPortAndFrom(t *testing.T) {
	valid := SMTPConfig{Host: "localhost", Port: 1025, From: "a@b.c"}
	if _, err := NewSMTP(valid); err != nil {
		t.Fatalf("config válida recusada: %v", err)
	}

	cases := map[string]func(*SMTPConfig){
		"sem host":      func(c *SMTPConfig) { c.Host = "" },
		"sem porta":     func(c *SMTPConfig) { c.Port = 0 },
		"sem remetente": func(c *SMTPConfig) { c.From = "" },
	}
	for name, change := range cases {
		t.Run(name, func(t *testing.T) {
			cfg := valid
			change(&cfg)
			if _, err := NewSMTP(cfg); err == nil {
				t.Fatal("esperava erro")
			}
		})
	}
}

func TestSendDeliversTextAndHTML(t *testing.T) {
	srv := startFakeSMTP(t, "")
	mailer, err := NewSMTP(SMTPConfig{
		Host: "127.0.0.1",
		Port: srv.port(),
		From: "Rota da Luz <nao-responda@rotadaluz.local>",
	})
	if err != nil {
		t.Fatal(err)
	}

	err = mailer.Send(context.Background(), Message{
		To:      "peregrina@example.com",
		Subject: "Seu código",
		Text:    "Código: 123456",
		HTML:    "<p>Código: <b>123456</b></p>",
	})
	if err != nil {
		t.Fatalf("Send: %v", err)
	}

	commands, data := srv.received()
	if !hasCommand(commands, "MAIL FROM:<NAO-RESPONDA@ROTADALUZ.LOCAL>") {
		t.Errorf("remetente não foi para o SMTP: %v", commands)
	}
	if !hasCommand(commands, "RCPT TO:<PEREGRINA@EXAMPLE.COM>") {
		t.Errorf("destinatário não foi para o SMTP: %v", commands)
	}
	if hasCommand(commands, "AUTH") {
		t.Errorf("sem usuário não deveria fazer login: %v", commands)
	}
	for _, want := range []string{"text/plain", "text/html", "multipart/alternative"} {
		if !strings.Contains(data, want) {
			t.Errorf("mensagem sem %q:\n%s", want, data)
		}
	}
}

func TestSendTextOnly(t *testing.T) {
	srv := startFakeSMTP(t, "")
	mailer, _ := NewSMTP(SMTPConfig{Host: "127.0.0.1", Port: srv.port(), From: "a@rotadaluz.local"})

	if err := mailer.Send(context.Background(), Message{To: "b@example.com", Subject: "Oi", Text: "só texto"}); err != nil {
		t.Fatalf("Send: %v", err)
	}
	_, data := srv.received()
	if strings.Contains(data, "text/html") {
		t.Errorf("sem HTML, a mensagem não deveria ter parte HTML:\n%s", data)
	}
}

func TestSendLogsInWhenUsernameIsSet(t *testing.T) {
	srv := startFakeSMTP(t, "CRAM-MD5")
	mailer, _ := NewSMTP(SMTPConfig{
		Host:     "127.0.0.1",
		Port:     srv.port(),
		From:     "a@rotadaluz.local",
		Username: "usuario",
		Password: "senha-de-teste",
	})

	if err := mailer.Send(context.Background(), Message{To: "b@example.com", Subject: "Oi", Text: "oi"}); err != nil {
		t.Fatalf("Send: %v", err)
	}
	commands, _ := srv.received()
	if !hasCommand(commands, "AUTH CRAM-MD5") {
		t.Errorf("com usuário deveria fazer login: %v", commands)
	}
}

func TestSendNeverSendsPlainPasswordWithoutTLS(t *testing.T) {
	// Sem TLS, o go-mail não escolhe PLAIN nem LOGIN, que mandariam a senha
	// às claras. O envio falha antes de a senha sair.
	srv := startFakeSMTP(t, "PLAIN LOGIN")
	mailer, _ := NewSMTP(SMTPConfig{
		Host:     "127.0.0.1",
		Port:     srv.port(),
		From:     "a@rotadaluz.local",
		Username: "usuario",
		Password: "senha-de-teste",
	})

	if err := mailer.Send(context.Background(), Message{To: "b@example.com", Subject: "Oi", Text: "oi"}); err == nil {
		t.Fatal("esperava erro: o servidor só oferece login às claras")
	}
	commands, _ := srv.received()
	if hasCommand(commands, "AUTH") {
		t.Errorf("a senha foi mandada sem TLS: %v", commands)
	}
}

func TestSendRequireTLSRefusesServerWithoutSTARTTLS(t *testing.T) {
	srv := startFakeSMTP(t, "")
	mailer, _ := NewSMTP(SMTPConfig{Host: "127.0.0.1", Port: srv.port(), From: "a@rotadaluz.local", RequireTLS: true})

	err := mailer.Send(context.Background(), Message{To: "b@example.com", Subject: "Oi", Text: "oi"})
	if err == nil {
		t.Fatal("com RequireTLS, não deveria mandar sem STARTTLS")
	}
	_, data := srv.received()
	if data != "" {
		t.Error("a mensagem chegou ao servidor sem TLS")
	}
}

func TestSendInvalidAddresses(t *testing.T) {
	mailer, _ := NewSMTP(SMTPConfig{Host: "127.0.0.1", Port: 1, From: "não é e-mail"})
	if err := mailer.Send(context.Background(), Message{To: "b@example.com"}); err == nil || !strings.Contains(err.Error(), "remetente") {
		t.Errorf("remetente inválido: err = %v", err)
	}

	mailer, _ = NewSMTP(SMTPConfig{Host: "127.0.0.1", Port: 1, From: "a@rotadaluz.local"})
	if err := mailer.Send(context.Background(), Message{To: "também não"}); err == nil || !strings.Contains(err.Error(), "destinatário") {
		t.Errorf("destinatário inválido: err = %v", err)
	}
}

func TestSendServerDown(t *testing.T) {
	// Abre e fecha uma porta para ter uma em que ninguém escuta.
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	port := ln.Addr().(*net.TCPAddr).Port
	_ = ln.Close()

	mailer, _ := NewSMTP(SMTPConfig{Host: "127.0.0.1", Port: port, From: "a@rotadaluz.local"})
	err = mailer.Send(context.Background(), Message{To: "b@example.com", Subject: "Oi", Text: "oi"})
	if err == nil || !strings.Contains(err.Error(), "127.0.0.1") {
		t.Errorf("SMTP fora do ar: err = %v", err)
	}
}

func TestSendEmptyHost(t *testing.T) {
	// NewSMTP recusa host vazio, mas o mail.NewClient também confere; aqui o
	// SMTP é montado à mão para cobrir esse caminho.
	mailer := &SMTP{cfg: SMTPConfig{Port: 25, From: "a@rotadaluz.local"}}
	err := mailer.Send(context.Background(), Message{To: "b@example.com", Subject: "Oi", Text: "oi"})
	if err == nil || !strings.Contains(err.Error(), "cliente SMTP") {
		t.Errorf("host vazio: err = %v", err)
	}
}
