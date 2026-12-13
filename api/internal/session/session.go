// Package session tem os tokens e os prazos das sessões do app.
//
// Especificação: docs/sessao/README.md. Os tokens são opacos: só números
// sorteados, sem assinatura. O banco guarda o SHA-256 deles, e a API
// procura a sessão pelo hash.
package session

import (
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"errors"
	"net/netip"
	"strings"
	"time"
	"unicode/utf8"
	"uuid"
)

// Prefixos dos tokens (seção 1). Ajudam a achar um token vazado num log e a
// recusar na hora um token do tipo errado.
const (
	PrefixAccess  = "rdl_at_"
	PrefixRefresh = "rdl_rt_"
)

// tokenBytes é quanto de aleatório cada token tem: 256 bits.
const tokenBytes = 32

// maxUserAgent limita o User-Agent guardado na sessão, em bytes.
const maxUserAgent = 256

// Policy são os prazos das sessões do app (seções 3.1 e 3.5).
type Policy struct {
	// AccessTTL é quanto tempo vale o token de acesso.
	AccessTTL time.Duration
	// RefreshIdle é quanto tempo o token de renovação vale sem ser usado.
	RefreshIdle time.Duration
	// MaxAge é o prazo máximo da sessão, mesmo sendo renovada.
	MaxAge time.Duration
	// MaxPerAccount é quantas sessões ativas uma conta pode ter. A mais
	// nova derruba a usada há mais tempo.
	MaxPerAccount int
	// RefreshGrace é por quanto tempo o token de renovação anterior ainda
	// vale depois de uma troca, mesmo com o par novo já usado, para dois
	// pedidos do app que se cruzam. Enquanto o par novo não é usado, o
	// anterior vale sem prazo (seção 3.2).
	RefreshGrace time.Duration
}

// DefaultAppPolicy são os valores da especificação.
var DefaultAppPolicy = Policy{
	AccessTTL:     time.Hour,
	RefreshIdle:   90 * 24 * time.Hour,
	MaxAge:        365 * 24 * time.Hour,
	MaxPerAccount: 5,
	RefreshGrace:  2 * time.Minute,
}

// Retention é quanto tempo uma sessão vencida ou revogada fica no banco
// antes da limpeza (seção 6).
const Retention = 30 * 24 * time.Hour

// AccountRetentionYears é quantos anos uma conta sem uso (nenhum código
// confirmado e nenhuma renovação) fica no banco antes da limpeza, que apaga
// junto o perfil e as sessões. Dois anos cobrem quem faz a rota uma vez por
// ano (seção 5 da especificação do cadastro).
const AccountRetentionYears = 2

// RevokedReason é por que uma sessão foi derrubada (seção 5).
type RevokedReason string

// Motivos de revogação usados até agora.
const (
	RevokedLogout          RevokedReason = "logout"
	RevokedTooManySessions RevokedReason = "too_many_sessions"
	RevokedRefreshReuse    RevokedReason = "refresh_reuse"
)

// Tokens é o par de tokens em texto. Só o app vê: a API guarda os hashes e
// nunca escreve os tokens no log.
type Tokens struct {
	Access  string
	Refresh string
}

// NewApp é a sessão do app que o repositório grava, já sem os tokens em
// texto.
type NewApp struct {
	ID          uuid.UUID
	AccessHash  []byte
	RefreshHash []byte
	IP          netip.Addr
	UserAgent   string
	Policy      Policy
}

// NewAppSession sorteia os tokens de uma sessão nova do app. Devolve a
// sessão para gravar e os tokens para entregar ao app.
func NewAppSession(ip netip.Addr, userAgent string, policy Policy) (NewApp, Tokens) {
	tokens := newTokens()
	return NewApp{
		ID:          uuid.NewV4(),
		AccessHash:  Hash(tokens.Access),
		RefreshHash: Hash(tokens.Refresh),
		IP:          ip,
		UserAgent:   truncate(userAgent, maxUserAgent),
		Policy:      policy,
	}, tokens
}

// Expiry são os prazos de uma sessão gravada, pelo relógio do banco.
type Expiry struct {
	AccessExpiresAt  time.Time
	RefreshExpiresAt time.Time
}

// Issued é o que a API devolve ao abrir uma sessão do app.
type Issued struct {
	Tokens
	Expiry
	Account Account
}

// ErrNotFound é um token de acesso que não abre nenhuma sessão: vencido,
// revogado, de outro tipo ou desconhecido. As rotas protegidas respondem
// sempre o mesmo 401, sem dizer qual dos casos foi.
var ErrNotFound = errors.New("session: sessão não encontrada")

// Current é a sessão do app achada pelo token de acesso, com a conta dona.
type Current struct {
	ID      uuid.UUID
	Account Account
}

// Account é a conta do app dona da sessão. Phone ou Email fica vazio: a
// conta nasce de um destino só (seção 2). Na confirmação do código e na
// renovação, só ID e ProfileComplete vêm preenchidos.
type Account struct {
	ID              uuid.UUID
	Phone           string
	Email           string
	ProfileComplete bool
}

// tokenChars é o tamanho de um token depois do prefixo: 32 bytes em
// base64url sem "=" dão 43 caracteres.
var tokenChars = base64.RawURLEncoding.EncodedLen(tokenBytes)

// ValidAccessToken diz se token tem o formato de um token de acesso do app.
// Serve para recusar sem ir ao banco um token de renovação, um do painel ou
// lixo. Não diz se a sessão existe.
func ValidAccessToken(token string) bool {
	return validToken(token, PrefixAccess)
}

// ValidRefreshToken diz se token tem o formato de um token de renovação do
// app. Como ValidAccessToken, recusa sem ir ao banco o que nem tem o formato.
func ValidRefreshToken(token string) bool {
	return validToken(token, PrefixRefresh)
}

func validToken(token, prefix string) bool {
	rest, ok := strings.CutPrefix(token, prefix)
	if !ok || len(rest) != tokenChars {
		return false
	}
	_, err := base64.RawURLEncoding.Strict().DecodeString(rest)
	return err == nil
}

// Hash devolve o SHA-256 do token. O token tem 256 bits aleatórios, então
// não dá para descobri-lo pelo hash e não precisa de chave (seção 1).
func Hash(token string) []byte {
	sum := sha256.Sum256([]byte(token))
	return sum[:]
}

// newTokens sorteia um par novo de tokens do app.
func newTokens() Tokens {
	return Tokens{
		Access:  newToken(PrefixAccess),
		Refresh: newToken(PrefixRefresh),
	}
}

func newToken(prefix string) string {
	b := make([]byte, tokenBytes)
	// crypto/rand.Read nunca falha: se o sistema não tiver aleatoriedade, o
	// programa para.
	_, _ = rand.Read(b)
	return prefix + base64.RawURLEncoding.EncodeToString(b)
}

// truncate corta s em até n bytes sem quebrar um caractere UTF-8 no meio, e
// troca bytes inválidos (o User-Agent vem de qualquer um).
func truncate(s string, n int) string {
	s = strings.ToValidUTF8(s, "")
	if len(s) <= n {
		return s
	}
	s = s[:n]
	for len(s) > 0 && !utf8.ValidString(s) {
		s = s[:len(s)-1]
	}
	return s
}

// NewPanelToken gera um segredo independente dos tokens do app.
func NewPanelToken() string { return newToken("rdl_ps_") }

// ValidPanelToken recusa outros tipos de credencial antes da consulta.
func ValidPanelToken(token string) bool { return validToken(token, "rdl_ps_") }
