package certificate

import (
	"os"
	"slices"
	"testing"
	"uuid"

	"github.com/g-tavares14/rota-da-luz/api/internal/route"
)

// Só os identificadores e o marcador de chegada vêm do manifesto de teste.
// Os carimbos são sintéticos, sem importar a rota nem usar sua geometria.
func fixture(t *testing.T, owner uuid.UUID) []Passage {
	t.Helper()
	f, err := os.Open("../../data/rota-provisoria/rota.json")
	if err != nil {
		t.Fatal(err)
	}
	defer f.Close()
	m, err := route.ParseManifest(f)
	if err != nil {
		t.Fatal(err)
	}
	var passages []Passage
	for _, p := range m.StampPoints {
		passages = append(passages, Passage{
			AccountID: owner, RouteSlug: m.Slug, PointSlug: p.Slug, IsFinal: p.IsFinal, Method: "gps",
		})
	}
	return passages
}

func TestEvaluate(t *testing.T) {
	owner := uuid.NewV7()
	all := fixture(t, owner)
	if got := Evaluate(owner, all); len(got) != 0 {
		t.Fatalf("nove cidades sem pendências: %v", got)
	}
	for _, tc := range []struct {
		name   string
		change func(*Passage)
		want   string
	}{
		{"QR sem GPS", func(p *Passage) { p.Method = "qr" }, ""},
		{"manual", func(p *Passage) { p.Method = "manual" }, "código digitado aguardando conferência"},
		{"sinais", func(p *Passage) { p.NeedsReview = true }, "sinais combinados aguardando revisão"},
		{"revisão prevalece", func(p *Passage) { p.Method, p.NeedsReview, p.Decision = "manual", true, "approved" }, ""},
		{"recusa prevalece sem sinal", func(p *Passage) { p.Decision = "rejected" }, "carimbo recusado pela associação"},
		{"outra conta", func(p *Passage) { p.AccountID = uuid.NewV7() }, "falta o carimbo oficial"},
		{"outra rota", func(p *Passage) { p.RouteSlug = "outra" }, "falta o carimbo oficial"},
		{"rota de teste", func(p *Passage) { p.RouteProvisional = true }, "falta o carimbo oficial"},
		{"ponto de teste", func(p *Passage) { p.PointProvisional = true }, "falta o carimbo oficial"},
		{"teste aprovado", func(p *Passage) { p.Provisional, p.Decision = true, "approved" }, "falta o carimbo oficial"},
		{"outra cidade", func(p *Passage) { p.PointSlug = "outra" }, "falta o carimbo oficial"},
		{"sem chegada", func(p *Passage) { p.IsFinal = false }, "conferir ponto de chegada"},
		{"decisão desconhecida", func(p *Passage) { p.Decision = "?" }, "conferir decisão do carimbo"},
		{"método desconhecido", func(p *Passage) { p.Method = "?" }, "conferir método do carimbo"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			stamps := slices.Clone(all)
			tc.change(&stamps[len(stamps)-1])
			var want []Issue
			if tc.want != "" {
				want = []Issue{{"aparecida", tc.want}}
			}
			if got := Evaluate(owner, stamps); !slices.Equal(got, want) {
				t.Errorf("recebeu %v, esperava %v", got, want)
			}
		})
	}
}

func TestEvaluateLateAndRepeated(t *testing.T) {
	owner := uuid.NewV7()
	all := fixture(t, owner)
	// Nove linhas não bastam: um teste e uma repetição não substituem
	// Roseira e Aparecida.
	test := all[0]
	test.Provisional, test.NeedsReview = true, true
	batch := append(slices.Clone(all[:7]), test, all[1])
	want := []Issue{{"roseira", "falta o carimbo oficial"}, {"aparecida", "falta o carimbo oficial"}}
	if got := Evaluate(owner, batch); !slices.Equal(got, want) {
		t.Fatal(got)
	}
	batch = append(batch, all[7:]...)
	slices.Reverse(batch)
	if got := Evaluate(owner, batch); len(got) > 0 {
		t.Fatalf("lote com carimbos atrasados: %v", got)
	}
	conflict := all[0]
	conflict.Decision = "rejected"
	batch = append(batch, conflict)
	for range 2 {
		if got := Evaluate(owner, batch); !slices.Equal(got, []Issue{{"mogi-das-cruzes", "passagens oficiais divergentes"}}) {
			t.Fatal(got)
		}
		slices.Reverse(batch)
	}
}

func TestEvaluateNoOwnerOrEvidence(t *testing.T) {
	if got := Evaluate(uuid.UUID{}, fixture(t, uuid.UUID{})); len(got) != 9 {
		t.Fatalf("conta sem identificador: %v", got)
	}
	if got := Evaluate(uuid.NewV7(), nil); len(got) != 9 {
		t.Fatalf("pedido antes dos carimbos: %v", got)
	}
}
