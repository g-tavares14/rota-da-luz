package session

import (
	"errors"
	"time"
	"uuid"
)

// Erros da renovação (seção 7 da especificação). Os três viram 401 e a
// mesma mensagem para a pessoa; o nome diferente serve para o log do app e
// para os testes.
var (
	// ErrInvalidRefreshToken é um token que não é o atual nem o anterior de
	// nenhuma sessão: mais velho, inventado ou de uma sessão já apagada.
	ErrInvalidRefreshToken = errors.New("session: token de renovação inválido")
	// ErrSessionExpired é uma sessão que passou do prazo máximo ou ficou
	// tempo demais sem renovar.
	ErrSessionExpired = errors.New("session: sessão vencida")
	// ErrSessionRevoked é uma sessão derrubada: saída, reuso do token de
	// renovação, limite de sessões ou conta apagada.
	ErrSessionRevoked = errors.New("session: sessão revogada")
)

// Stored é a sessão do app como a renovação a encontra no banco, travada.
type Stored struct {
	ID               uuid.UUID
	Revoked          bool
	ExpiresAt        time.Time
	RefreshExpiresAt time.Time
	// RotatedAt é a hora da última troca; zero se nunca trocou.
	RotatedAt time.Time
	// Previous diz que o token que chegou é o anterior, não o atual.
	Previous bool
	// AccessUsed diz que o token de acesso do par atual já abriu alguma
	// rota: prova de que o app recebeu a resposta da última troca.
	AccessUsed bool
	// Orphaned diz que o token que chegou é o par que um pedido repetido
	// com o token anterior (RefreshRetry) tirou do lugar. Quem o tem
	// recebeu aquela troca, então o anterior foi usado por outra ponta
	// (decisão 0020).
	Orphaned bool
}

// RefreshAction é o que a renovação faz com a sessão travada.
type RefreshAction int

// Ações da renovação (seção 3.2).
const (
	// RefreshRotate é a troca normal: o token atual vira o anterior e entra
	// um par novo.
	RefreshRotate RefreshAction = iota + 1
	// RefreshRetry é o token anterior quando o par atual nunca foi usado,
	// ou dentro da folga: a resposta da troca se perdeu e o app pediu de
	// novo, talvez horas depois, quando o sinal voltou. Entra outro par; o
	// anterior e a hora da troca ficam como estão, para a folga não se
	// estender.
	RefreshRetry
	// RefreshRevoke é o token anterior depois da folga, com o par atual já
	// usado: o app recebeu a troca, então quem manda o anterior tem uma
	// cópia. Também é o par tirado do lugar por um RefreshRetry: duas
	// pontas renovaram com o mesmo token. A sessão é revogada.
	RefreshRevoke
)

// DecideRefresh decide a renovação de s no instante now, pelo relógio do
// banco. Devolve a ação e, quando a sessão não renova, o erro para o app:
// RefreshRevoke vem com ErrSessionRevoked, e uma sessão já revogada ou
// vencida dá só o erro.
//
// Falta de internet nunca derruba a sessão (seção 3.4): enquanto o par
// atual não foi usado, nada prova que o app o recebeu, e o anterior renova
// a qualquer hora. Mas, se depois disso chegar o par que esse pedido
// repetido tirou do lugar, as duas pontas tinham o token anterior, e a
// sessão é revogada (decisão 0020).
func (p Policy) DecideRefresh(s Stored, now time.Time) (RefreshAction, error) {
	switch {
	case s.Revoked:
		return 0, ErrSessionRevoked
	case !now.Before(s.ExpiresAt) || !now.Before(s.RefreshExpiresAt):
		return 0, ErrSessionExpired
	case s.Orphaned:
		return RefreshRevoke, ErrSessionRevoked
	case !s.Previous:
		return RefreshRotate, nil
	case !s.AccessUsed:
		return RefreshRetry, nil
	case !s.RotatedAt.IsZero() && now.Sub(s.RotatedAt) <= p.RefreshGrace:
		return RefreshRetry, nil
	default:
		return RefreshRevoke, ErrSessionRevoked
	}
}

// Rotation é o par novo que o repositório grava numa renovação, já sem os
// tokens em texto.
type Rotation struct {
	AccessHash  []byte
	RefreshHash []byte
	Policy      Policy
}

// newRotation sorteia o par novo de uma renovação. Devolve o que gravar e os
// tokens para entregar ao app.
func newRotation(policy Policy) (Rotation, Tokens) {
	tokens := newTokens()
	return Rotation{
		AccessHash:  Hash(tokens.Access),
		RefreshHash: Hash(tokens.Refresh),
		Policy:      policy,
	}, tokens
}
