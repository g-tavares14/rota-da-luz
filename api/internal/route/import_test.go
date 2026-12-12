package route

import (
	"strings"
	"testing"
)

func TestTooFarErrorListsPlaces(t *testing.T) {
	err := &TooFarError{Places: []FarPlace{{"ponto de carimbo paraibuna", 812}, {`apoio "Bica"`, 640}}}
	msg := err.Error()
	for _, want := range []string{"500 m", "paraibuna (812 m)", `apoio "Bica" (640 m)`} {
		if !strings.Contains(msg, want) {
			t.Errorf("mensagem %q sem %q", msg, want)
		}
	}
}
