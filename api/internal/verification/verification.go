// Package verification tem as regras da verificação por código (SMS e
// e-mail): validar o destino, gerar o código, conferir os limites de envio e
// mandar a mensagem.
//
// Especificação: docs/verificacao-por-codigo/README.md. As interfaces do
// banco e dos enviadores ficam aqui, no pacote que as usa; as implementações
// ficam em postgres, email e sms.
package verification

import (
	"errors"
	"net/netip"
	"time"
	"uuid"
)

// Channel é por onde o código chega.
type Channel string

// Canais aceitos.
const (
	ChannelSMS   Channel = "sms"
	ChannelEmail Channel = "email"
)

// Purpose diz para que serve o código.
type Purpose string

// Finalidades aceitas.
const (
	// PurposeAppLogin é entrar (ou criar a conta) no app do peregrino.
	PurposeAppLogin Purpose = "app_login"
	// PurposePanelLogin é o segundo passo do login no painel da associação.
	PurposePanelLogin Purpose = "panel_login"
)

func (p Purpose) valid() bool {
	return p == PurposeAppLogin || p == PurposePanelLogin
}

// Status é o estado de uma verificação no banco (diagrama 4 da especificação).
type Status string

// Estados. "Expirada" não é gravado: é StatusSent com ExpiresAt no passado.
const (
	StatusSending   Status = "sending"
	StatusSent      Status = "sent"
	StatusFailed    Status = "failed"
	StatusConfirmed Status = "confirmed"
	StatusBlocked   Status = "blocked"
	StatusReplaced  Status = "replaced"
)

// Verification é um código pedido para um destino.
type Verification struct {
	PanelUserID *uuid.UUID
	ID          uuid.UUID
	Channel     Channel
	Destination string // E.164 ou e-mail em minúsculas
	Purpose     Purpose
	CodeHash    []byte // HMAC-SHA256, nunca o código
	Status      Status
	Attempts    int // tentativas de confirmação, contando a certa
	IP          netip.Addr
	// Preenchidos pelo banco ao gravar, com o relógio dele.
	CreatedAt time.Time
	ExpiresAt time.Time
}

// Request é o pedido de um código, como chega da rota HTTP.
type Request struct {
	PanelUserID *uuid.UUID
	Channel     Channel
	Destination string // como a pessoa digitou
	Purpose     Purpose
	IP          netip.Addr
}

// Sent é o que a API devolve depois de enviar o código.
type Sent struct {
	ID                uuid.UUID
	Channel           Channel
	MaskedDestination string
	ExpiresAt         time.Time
	ResendAt          time.Time
}

// Erros de validação. A rota HTTP traduz cada um para a resposta da
// especificação (seção 2.3).
var (
	ErrInvalidRequest  = errors.New("verificação: canal ou finalidade desconhecidos")
	ErrInvalidPhone    = errors.New("verificação: celular inválido")
	ErrInvalidAreaCode = errors.New("verificação: DDD não existe")
	ErrInvalidEmail    = errors.New("verificação: e-mail inválido")
)

// ErrSendFailed indica que o provedor de SMS ou e-mail não aceitou a
// mensagem. O pedido conta no limite mesmo assim (seção 4.4).
var ErrSendFailed = errors.New("verificação: falha no envio")

// ErrSMSBudgetExhausted indica que o orçamento de SMS da API inteira acabou
// (decisão 0022). Vem sempre junto com ErrSendFailed, para a rota responder
// como a uma falha do provedor e sugerir o e-mail. Nada é gravado.
var ErrSMSBudgetExhausted = errors.New("verificação: orçamento de SMS esgotado")

// ResendTooSoonError indica que ainda não passou a espera de reenvio desde o
// último código enviado para o destino.
type ResendTooSoonError struct {
	ResendAt time.Time
	// Wait é quanto falta, medido pelo relógio do banco.
	Wait time.Duration
}

func (e *ResendTooSoonError) Error() string {
	return "verificação: espere " + e.Wait.Round(time.Second).String() + " para reenviar"
}

// TooManyCodesError indica que o destino ou o IP passou do limite de envios.
type TooManyCodesError struct {
	RetryAt time.Time
	// Wait é quanto falta, medido pelo relógio do banco.
	Wait time.Duration
}

func (e *TooManyCodesError) Error() string {
	return "verificação: limite de envios, tente em " + e.Wait.Round(time.Second).String()
}
