package httpapi

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"math"
	"mime"
	"net/http"
	"net/netip"
	"strconv"
	"time"

	"github.com/g-tavares14/rota-da-luz/api/internal/session"
	"github.com/g-tavares14/rota-da-luz/api/internal/verification"
)

// Codes é o que as rotas de verificações precisam do serviço.
// O *verification.Service cumpre esta interface; nos testes entra um falso.
type Codes interface {
	RequestCode(ctx context.Context, req verification.Request) (verification.Sent, error)
	ConfirmAppLogin(ctx context.Context, req verification.ConfirmRequest) (session.Issued, error)
}

// maxRequestBody limita o corpo dos pedidos JSON.
const maxRequestBody = 4 << 10

// requestCodeBody é o corpo de POST /v1/verifications.
type requestCodeBody struct {
	Channel     string `json:"channel"`
	Destination string `json:"destination"`
	Purpose     string `json:"purpose"`
}

// requestCodeResponse é a resposta 201 de POST /v1/verifications.
type requestCodeResponse struct {
	ID                string    `json:"id"`
	Channel           string    `json:"channel"`
	MaskedDestination string    `json:"masked_destination"`
	ExpiresAt         time.Time `json:"expires_at"`
	ResendAt          time.Time `json:"resend_at"`
}

// errorResponse é o corpo de todas as respostas de erro. Message vem pronta
// para a tela.
type errorResponse struct {
	Error             string     `json:"error"`
	Message           string     `json:"message"`
	ResendAt          *time.Time `json:"resend_at,omitempty"`
	RetryAt           *time.Time `json:"retry_at,omitempty"`
	AttemptsRemaining *int       `json:"attempts_remaining,omitempty"`
	// Fields tem uma mensagem para cada campo errado do cadastro, pelo nome
	// do campo no JSON.
	Fields map[string]string `json:"fields,omitempty"`
}

// Mensagens de erro (seções 2.3 e 5 da especificação).
const (
	msgInvalidRequest  = "Não entendemos o pedido. Atualize o app e tente de novo."
	msgNotJSON         = "O pedido precisa ser JSON (Content-Type: application/json)."
	msgInvalidPhone    = "Confira o número: o DDD e mais 9 números, começando com 9."
	msgInvalidAreaCode = "Este DDD não existe. Confira os 2 primeiros números."
	msgInvalidEmail    = "Confira o e-mail, ex.: nome@email.com"
	msgSendFailedSMS   = "Não conseguimos enviar o código agora. Tente de novo ou use o e-mail."
	msgSendFailedEmail = "Não conseguimos enviar o código agora. Tente de novo daqui a pouco."
	msgInternal        = "Algo deu errado do nosso lado. Tente de novo daqui a pouco."
)

// requestCode atende POST /v1/verifications: pede (ou reenvia) um código.
func requestCode(codes Codes, log *slog.Logger) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var body requestCodeBody
		if !decodeJSONBody(w, r, log, &body) {
			return
		}

		// Esta rota é pública e só pede códigos do app. O código do painel
		// só nasce depois da senha certa, pelas rotas do painel (decisão
		// 0014); aceitá-lo aqui deixaria qualquer um mandar códigos para o
		// celular da equipe e gastar o limite de envios dele.
		purpose := verification.Purpose(body.Purpose)
		if purpose != verification.PurposeAppLogin {
			writeJSON(w, log, http.StatusBadRequest, errorResponse{Error: "invalid_request", Message: msgInvalidRequest})
			return
		}

		channel := verification.Channel(body.Channel)
		sent, err := codes.RequestCode(r.Context(), verification.Request{
			Channel:     channel,
			Destination: body.Destination,
			Purpose:     purpose,
			IP:          clientIP(r),
		})
		if err != nil {
			writeRequestCodeError(w, r, log, channel, err)
			return
		}

		writeJSON(w, log, http.StatusCreated, requestCodeResponse{
			ID:                sent.ID.String(),
			Channel:           string(sent.Channel),
			MaskedDestination: sent.MaskedDestination,
			ExpiresAt:         sent.ExpiresAt.UTC(),
			ResendAt:          sent.ResendAt.UTC(),
		})
	}
}

// decodeJSONBody lê o corpo JSON do pedido em dst. Se não der, responde o
// erro e devolve false.
func decodeJSONBody(w http.ResponseWriter, r *http.Request, log *slog.Logger, dst any) bool {
	// Só JSON. Com text/plain ou formulário, uma página de outro site
	// conseguiria fazer o POST do navegador dos visitantes sem o preflight
	// de CORS, de milhares de IPs, passando por cima do limite por IP.
	if mediaType, _, err := mime.ParseMediaType(r.Header.Get("Content-Type")); err != nil || mediaType != "application/json" {
		writeJSON(w, log, http.StatusUnsupportedMediaType, errorResponse{Error: "unsupported_media_type", Message: msgNotJSON})
		return false
	}
	r.Body = http.MaxBytesReader(w, r.Body, maxRequestBody)
	if err := json.NewDecoder(r.Body).Decode(dst); err != nil {
		writeJSON(w, log, http.StatusBadRequest, errorResponse{Error: "invalid_request", Message: msgInvalidRequest})
		return false
	}
	return true
}

// writeRequestCodeError traduz os erros do serviço para HTTP.
func writeRequestCodeError(w http.ResponseWriter, r *http.Request, log *slog.Logger, channel verification.Channel, err error) {
	var tooSoon *verification.ResendTooSoonError
	var tooMany *verification.TooManyCodesError

	switch {
	case errors.Is(err, verification.ErrInvalidRequest):
		writeJSON(w, log, http.StatusBadRequest, errorResponse{Error: "invalid_request", Message: msgInvalidRequest})
	case errors.Is(err, verification.ErrInvalidPhone):
		writeJSON(w, log, http.StatusUnprocessableEntity, errorResponse{Error: "invalid_phone", Message: msgInvalidPhone})
	case errors.Is(err, verification.ErrInvalidAreaCode):
		writeJSON(w, log, http.StatusUnprocessableEntity, errorResponse{Error: "invalid_area_code", Message: msgInvalidAreaCode})
	case errors.Is(err, verification.ErrInvalidEmail):
		writeJSON(w, log, http.StatusUnprocessableEntity, errorResponse{Error: "invalid_email", Message: msgInvalidEmail})
	case errors.As(err, &tooSoon):
		resendAt := tooSoon.ResendAt.UTC()
		setRetryAfter(w, tooSoon.Wait)
		writeJSON(w, log, http.StatusTooManyRequests, errorResponse{
			Error:    "resend_too_soon",
			Message:  "Espere " + formatClock(tooSoon.Wait) + " para pedir outro código.",
			ResendAt: &resendAt,
		})
	case errors.As(err, &tooMany):
		retryAt := tooMany.RetryAt.UTC()
		setRetryAfter(w, tooMany.Wait)
		writeJSON(w, log, http.StatusTooManyRequests, errorResponse{
			Error:   "too_many_codes",
			Message: "Você pediu muitos códigos. Tente de novo em " + formatWait(tooMany.Wait) + ".",
			RetryAt: &retryAt,
		})
	case errors.Is(err, verification.ErrSendFailed):
		// O serviço já registrou o erro do provedor no log.
		msg := msgSendFailedSMS
		if channel == verification.ChannelEmail {
			msg = msgSendFailedEmail
		}
		writeJSON(w, log, http.StatusServiceUnavailable, errorResponse{Error: "send_failed", Message: msg})
	default:
		log.ErrorContext(r.Context(), "falha ao pedir código", slog.Any("error", err))
		writeJSON(w, log, http.StatusInternalServerError, errorResponse{Error: "internal_error", Message: msgInternal})
	}
}

// ipv6ClientBits é o tamanho da rede IPv6 que conta como um cliente só.
// Provedores e servidores entregam um /64 inteiro para cada cliente, e
// trocar de endereço dentro dele é trivial.
const ipv6ClientBits = 64

// clientIP devolve o IP de quem fez o pedido, para o limite por IP. Em IPv6
// devolve o começo do /64 (2001:db8:1:2::), assim o limite vale para a rede
// do cliente e não para cada endereço.
//
// Usa só o endereço da conexão. Cabeçalhos como X-Forwarded-For não entram:
// qualquer um pode inventá-los e fugir do limite. Quando a API ficar atrás
// de um proxy, isto muda para confiar só no cabeçalho do proxy.
func clientIP(r *http.Request) netip.Addr {
	addrPort, err := netip.ParseAddrPort(r.RemoteAddr)
	if err != nil {
		return netip.IPv6Unspecified()
	}
	addr := addrPort.Addr().Unmap().WithZone("")
	if addr.Is6() {
		if network, err := addr.Prefix(ipv6ClientBits); err == nil {
			return network.Addr()
		}
	}
	return addr
}

func setRetryAfter(w http.ResponseWriter, wait time.Duration) {
	w.Header().Set("Retry-After", strconv.Itoa(int(math.Ceil(wait.Seconds()))))
}

// formatClock mostra a espera como o relógio da tela: "0:42".
func formatClock(wait time.Duration) string {
	secs := int(math.Ceil(wait.Seconds()))
	return fmt.Sprintf("%d:%02d", secs/60, secs%60)
}

// formatWait mostra uma espera longa: "40 minutos", "1 hora", "3 horas".
func formatWait(wait time.Duration) string {
	minutes := int(math.Ceil(wait.Minutes()))
	switch {
	case minutes <= 1:
		return "1 minuto"
	case minutes < 60:
		return fmt.Sprintf("%d minutos", minutes)
	}
	hours := int(math.Ceil(wait.Hours()))
	if hours == 1 {
		return "1 hora"
	}
	return fmt.Sprintf("%d horas", hours)
}
