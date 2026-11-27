package verification

import (
	"errors"
	"strconv"
	"time"
)

// Erros da confirmação (seção 5). A rota HTTP traduz cada um para a
// resposta da especificação.
var (
	// ErrInvalidCode: o código não tem 6 números. Não gasta tentativa.
	ErrInvalidCode = errors.New("verificação: o código precisa ter 6 números")
	// ErrVerificationNotFound: a verificação não existe, é de outra
	// finalidade ou o código nunca chegou (envio falhou ou ainda está
	// saindo).
	ErrVerificationNotFound = errors.New("verificação: não encontrada")
	ErrCodeExpired          = errors.New("verificação: código vencido")
	ErrCodeBlocked          = errors.New("verificação: código bloqueado depois de errar demais")
	ErrCodeReplaced         = errors.New("verificação: código substituído por um mais novo")
	ErrCodeUsed             = errors.New("verificação: código já usado")
)

// WrongCodeError indica um código errado que ainda deixa tentar de novo.
type WrongCodeError struct {
	// Remaining é quantas tentativas sobram.
	Remaining int
}

func (e *WrongCodeError) Error() string {
	return "verificação: código errado, restam " + strconv.Itoa(e.Remaining) + " tentativas"
}

// codeLength é quantos números o código tem.
const codeLength = 6

// validCodeFormat confere se code tem exatamente 6 números de 0 a 9.
func validCodeFormat(code string) bool {
	if len(code) != codeLength {
		return false
	}
	for _, c := range code {
		if c < '0' || c > '9' {
			return false
		}
	}
	return true
}

// Decide aplica uma tentativa de confirmação a v (seções 3.2, 3.3 e 3.6).
// now é o relógio do banco, e matches confere o código (HMAC em tempo
// constante). Só é chamada quando o código pode valer, então uma tentativa
// só conta se a verificação ainda está esperando o código.
//
// Devolve v com Attempts e Status novos e nil se o código está certo, ou o
// motivo: ErrVerificationNotFound, ErrCodeUsed, ErrCodeBlocked,
// ErrCodeReplaced, ErrCodeExpired ou *WrongCodeError. Quem chama grava v
// quando Attempts mudou, mesmo com erro: a tentativa errada conta.
func (l Limits) Decide(v Verification, purpose Purpose, now time.Time, matches func(Verification) bool) (Verification, error) {
	if v.Purpose != purpose {
		return v, ErrVerificationNotFound
	}
	switch v.Status {
	case StatusSent:
	case StatusConfirmed:
		return v, ErrCodeUsed
	case StatusBlocked:
		return v, ErrCodeBlocked
	case StatusReplaced:
		return v, ErrCodeReplaced
	default:
		// sending ou failed: o código ainda não chegou ou nunca vai chegar.
		return v, ErrVerificationNotFound
	}
	if !now.Before(v.ExpiresAt) {
		return v, ErrCodeExpired
	}

	v.Attempts++
	if matches(v) {
		v.Status = StatusConfirmed
		return v, nil
	}
	if v.Attempts >= l.MaxAttempts {
		v.Status = StatusBlocked
		return v, ErrCodeBlocked
	}
	return v, &WrongCodeError{Remaining: l.MaxAttempts - v.Attempts}
}
