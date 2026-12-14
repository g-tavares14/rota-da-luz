package httpapi

import (
	"context"
	"errors"
	"log/slog"
	"mime"
	"net/http"
	"net/url"
	"regexp"
	"time"
	"uuid"

	"github.com/jackc/pgx/v5"

	"github.com/g-tavares14/rota-da-luz/api/internal/postgres"
	"github.com/g-tavares14/rota-da-luz/api/internal/session"
	"github.com/g-tavares14/rota-da-luz/api/internal/verification"
)

type panelAPI struct {
	store      postgres.Panel
	codes      Codes
	hasher     verification.Hasher
	origin     string
	hostPrefix bool
	log        *slog.Logger
}

// WithPanel exige uma origem HTTPS explícita no servidor.
func WithPanel(store postgres.Panel, codes Codes, hasher verification.Hasher, origin string, production bool, log *slog.Logger) (Option, error) {
	if !production && origin == "" {
		origin = "http://localhost:5173"
	}
	u, err := url.Parse(origin)
	if err != nil || u.Hostname() == "" || u.Scheme+"://"+u.Host != origin || u.Scheme != "https" && (production || u.Scheme != "http") {
		return nil, errors.New("PANEL_ORIGIN inválida")
	}
	if u.Scheme == "http" && u.Hostname() != "localhost" {
		return nil, errors.New("use HTTPS fora do computador local")
	}
	hostPrefix := u.Scheme == "https"
	return func(o *routerOptions) { o.panel = &panelAPI{store, codes, hasher, origin, hostPrefix, log} }, nil
}

func (p *panelAPI) register(m *http.ServeMux, fast *concurrencyLimiter) {
	p.dataRoutes(m, fast)
	p.incidentRoutes(m, fast)
	p.noticeRoutes(m, fast)
	// Limita a memória usada em paralelo pelo Argon2id.
	login := newLimiter(4, p.log)
	m.HandleFunc("POST /v1/panel/login", p.originCheck(login.wrap(p.login)))
	m.HandleFunc("POST /v1/panel/login/confirmation", p.originCheck(fast.wrap(p.confirm)))
	m.HandleFunc("POST /v1/panel/logout", fast.wrap(p.protect(p.logout)))
	m.HandleFunc("GET /v1/panel/me", fast.wrap(p.protect(func(w http.ResponseWriter, _ *http.Request, u postgres.PanelUser) { p.user(w, u) })))
}

func (p *panelAPI) originCheck(next http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Cache-Control", "no-store")
		if r.Method != http.MethodGet && r.Method != http.MethodHead {
			if len(r.Header.Values("Origin")) != 1 || r.Header.Get("Origin") != p.origin {
				writeError(w, p.log, 403, "forbidden_origin", "Pedido recusado.")
				return
			}
			if media, _, _ := mime.ParseMediaType(r.Header.Get("Content-Type")); media != "application/json" {
				writeError(w, p.log, 415, "unsupported_media_type", msgNotJSON)
				return
			}
		}
		next(w, r)
	}
}

type protectedPanel func(http.ResponseWriter, *http.Request, postgres.PanelUser)

func (p *panelAPI) protect(next protectedPanel) http.HandlerFunc {
	return p.authorize(next, p.store.Current)
}

func (p *panelAPI) authorize(next protectedPanel, current func(context.Context, string) (postgres.PanelUser, error)) http.HandlerFunc {
	return p.originCheck(func(w http.ResponseWriter, r *http.Request) {
		cookie, err := r.Cookie(p.cookieName())
		if err != nil || !session.ValidPanelToken(cookie.Value) {
			writeUnauthorized(w, p.log)
			return
		}
		user, err := current(r.Context(), cookie.Value)
		if errors.Is(err, pgx.ErrNoRows) {
			writeUnauthorized(w, p.log)
			return
		}
		if err != nil {
			writeInternalError(w, r, p.log, "falha ao verificar sessão", err)
			return
		}
		next(w, r, user)
	})
}

func (p *panelAPI) cookieName() string {
	if p.hostPrefix {
		return "__Host-rdl_session"
	}
	return "rdl_session"
}

func (p *panelAPI) setCookie(w http.ResponseWriter, token string, maxAge int) {
	// WithPanel exige HTTPS em produção e fora do computador local.
	http.SetCookie(w, &http.Cookie{Name: p.cookieName(), Value: token, Path: "/", MaxAge: maxAge, HttpOnly: true, Secure: true, SameSite: http.SameSiteStrictMode})
}

func (p *panelAPI) login(w http.ResponseWriter, r *http.Request) {
	var body struct{ Email, Password string }
	if !decodeJSONBody(w, r, p.log, &body) {
		return
	}
	if len(body.Email) > 254 || len(body.Password) > 1024 {
		writeError(w, p.log, 400, "invalid_request", msgInvalidRequest)
		return
	}
	ip := clientIP(r)
	c, err := p.store.Password(r.Context(), body.Email, body.Password, ip)
	if err != nil {
		writeInternalError(w, r, p.log, "falha no login", err)
		return
	}
	if c.RetryAt != nil {
		setRetryAfter(w, time.Until(*c.RetryAt))
		writeJSON(w, p.log, 429, errorResponse{Error: "too_many_logins", Message: "Muitas tentativas. Aguarde antes de tentar de novo.", RetryAt: c.RetryAt})
		return
	}
	if c.Phone == "" {
		writeError(w, p.log, 401, "invalid_credentials", "E-mail ou senha incorretos.")
		return
	}
	sent, err := p.codes.RequestCode(r.Context(), verification.Request{Channel: verification.ChannelSMS, Destination: c.Phone, Purpose: verification.PurposePanelLogin, PanelUserID: &c.ID, IP: ip})
	if err != nil {
		writeRequestCodeError(w, r, p.log, verification.ChannelSMS, err)
		return
	}
	writeJSON(w, p.log, 200, map[string]any{"verification_id": sent.ID.String(), "masked_destination": sent.MaskedDestination, "expires_at": sent.ExpiresAt, "resend_at": sent.ResendAt})
}

var panelCode = regexp.MustCompile("^[0-9]{6}$")

func (p *panelAPI) confirm(w http.ResponseWriter, r *http.Request) {
	var body struct {
		ID   string `json:"verification_id"`
		Code string `json:"code"`
	}
	if !decodeJSONBody(w, r, p.log, &body) {
		return
	}
	id, err := uuid.Parse(body.ID)
	if err != nil || !panelCode.MatchString(body.Code) {
		writeError(w, p.log, 400, "invalid_request", msgInvalidRequest)
		return
	}
	token := session.NewPanelToken()
	user, err := p.store.Confirm(r.Context(), verification.ConfirmRequest{ID: id, Code: body.Code, IP: clientIP(r), UserAgent: r.UserAgent()}, p.hasher, token)
	if err != nil {
		writeConfirmCodeError(w, r, p.log, err)
		return
	}
	p.setCookie(w, token, 0)
	p.user(w, user)
}

func (p *panelAPI) user(w http.ResponseWriter, user postgres.PanelUser) {
	writeJSON(w, p.log, 200, map[string]any{"user": map[string]string{"id": user.ID.String(), "name": user.Name}})
}

func (p *panelAPI) logout(w http.ResponseWriter, r *http.Request, _ postgres.PanelUser) {
	cookie, _ := r.Cookie(p.cookieName())
	if err := p.store.Logout(r.Context(), cookie.Value); err != nil {
		writeInternalError(w, r, p.log, "falha ao encerrar sessão", err)
		return
	}
	p.setCookie(w, "", -1)
	w.WriteHeader(http.StatusNoContent)
}
