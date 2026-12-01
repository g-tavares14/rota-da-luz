package verification

import (
	"testing"
	"time"
)

// As mensagens dos erros vão para o log: têm de dizer quanto falta, sem o
// código nem o destino.
func TestErrorMessages(t *testing.T) {
	cases := []struct {
		err  error
		want string
	}{
		{&WrongCodeError{Remaining: 2}, "verificação: código errado, restam 2 tentativas"},
		{&ResendTooSoonError{Wait: 42*time.Second + 300*time.Millisecond}, "verificação: espere 42s para reenviar"},
		{&TooManyCodesError{Wait: 15 * time.Minute}, "verificação: limite de envios, tente em 15m0s"},
	}
	for _, c := range cases {
		if got := c.err.Error(); got != c.want {
			t.Errorf("Error() = %q, esperado %q", got, c.want)
		}
	}
}
