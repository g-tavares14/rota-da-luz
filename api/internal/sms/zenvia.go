package sms

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"strings"
)

const (
	zenviaURL     = "https://api.zenvia.com/v2/channels/sms/messages"
	maxReplyBytes = 16 << 10
)

// Zenvia envia os códigos de verificação. A API do provedor é assíncrona:
// o aceite não comprova que a mensagem chegou ao celular.
type Zenvia struct {
	token, from string
	transport   http.RoundTripper
}

// NewZenvia usa o token e o identificador já conferidos pela configuração.
func NewZenvia(token, from string, transport http.RoundTripper) *Zenvia {
	return &Zenvia{token: token, from: from, transport: transport}
}

type zenviaMessage struct {
	From     string          `json:"from"`
	To       string          `json:"to"`
	Contents []zenviaContent `json:"contents"`
}

type zenviaContent struct {
	Type string `json:"type"`
	Text string `json:"text"`
}

// Send recebe o celular normalizado (+55...) e o prazo do serviço de
// verificação. Nem o erro de rede nem a resposta podem vazar para o log.
func (z *Zenvia) Send(ctx context.Context, to, text string) error {
	msg := zenviaMessage{
		From:     z.from,
		To:       strings.TrimPrefix(to, "+"),
		Contents: []zenviaContent{{Type: "text", Text: text}},
	}
	body, err := json.Marshal(msg)
	if err != nil {
		return errors.New("sms: falha ao montar mensagem da Zenvia")
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, zenviaURL, bytes.NewReader(body))
	if err != nil {
		return errors.New("sms: falha ao criar pedido da Zenvia")
	}
	req.Header.Set("X-API-TOKEN", z.token)
	req.Header.Set("Content-Type", "application/json")
	// Uma só tentativa: RoundTrip não segue redirecionamentos e o
	// transporte não pode recriar o corpo para repetir o pedido.
	req.GetBody = nil
	res, err := z.transport.RoundTrip(req)
	if err != nil {
		return errors.New("sms: falha de comunicação com a Zenvia")
	}
	defer res.Body.Close()
	if res.StatusCode != http.StatusOK {
		return fmt.Errorf("sms: Zenvia não confirmou o envio (HTTP %d)", res.StatusCode)
	}
	data, err := io.ReadAll(io.LimitReader(res.Body, maxReplyBytes+1))
	var created zenviaMessage
	if err != nil || len(data) > maxReplyBytes || json.Unmarshal(data, &created) != nil ||
		created.From != msg.From || strings.TrimPrefix(created.To, "+") != msg.To ||
		len(created.Contents) != 1 || created.Contents[0] != msg.Contents[0] {
		return errors.New("sms: resposta inválida da Zenvia")
	}
	return nil
}
