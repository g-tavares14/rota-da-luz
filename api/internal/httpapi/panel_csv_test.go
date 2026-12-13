package httpapi

import (
	"context"
	"errors"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/g-tavares14/rota-da-luz/api/internal/postgres"
)

func TestPilgrimCSV(t *testing.T) {
	p := &panelAPI{log: discardLog}
	mux := http.NewServeMux()
	p.dataRoutes(mux, newLimiter(4, discardLog))
	w := httptest.NewRecorder()
	r := httptest.NewRequest("GET", "/v1/panel/pilgrims.csv?q=+a%25_+", nil)
	mux.ServeHTTP(w, r)
	if w.Code != 401 || w.Header().Get("Cache-Control") != "no-store" {
		t.Fatal("CSV sem proteção", w.Code)
	}
	w = httptest.NewRecorder()
	read := func(ctx context.Context, q string, emit func(postgres.PilgrimExport) error) error {
		if _, ok := ctx.Deadline(); !ok || q != "a%_" {
			t.Fatal("filtro literal ou prazo incorreto", q)
		}
		item := postgres.PilgrimExport{Name: "\t=Ana \"Luz\";", Mode: "bike", CreatedAt: time.Date(2026, 12, 10, 2, 3, 2, 0, time.UTC), Official: 2, Tests: 1}
		if err := emit(item); err != nil {
			return err
		}
		item.Name = "João"
		item.Mode = "walk"
		return emit(item)
	}
	pilgrimCSV(read, discardLog)(w, r, postgres.PanelUser{})
	want := "\ufeffPeregrino;Modalidade;Cadastro;Carimbos oficiais;Registros de teste\r\n\"'\t=Ana \"\"Luz\"\";\";Bicicleta;09/12/2026, 23:03;2;1\r\n\"João\";A pé;09/12/2026, 23:03;2;1"
	if w.Code != 200 || w.Header().Get("Content-Disposition") != `attachment; filename="peregrinos.csv"` || w.Header().Get("Content-Type") != "text/csv; charset=utf-8" || w.Body.String() != want {
		t.Fatalf("CSV inesperado: %q", w.Body.String())
	}
}

func TestPilgrimCSVEmptyAndErrors(t *testing.T) {
	for _, tt := range []struct {
		q    string
		code int
	}{
		{strings.Repeat("x", 401), 400}, {"", 200}, {"erro", 500},
	} {
		r := httptest.NewRequest("GET", "/v1/panel/pilgrims.csv?q="+tt.q, nil)
		w := httptest.NewRecorder()
		pilgrimCSV(func(_ context.Context, q string, _ func(postgres.PilgrimExport) error) error {
			if q == "erro" {
				return errors.New("indisponível")
			}
			return nil
		}, discardLog)(w, r, postgres.PanelUser{})
		if w.Code != tt.code || (tt.code == 200) != (w.Body.String() == csvHeader) {
			t.Fatalf("HTTP %d: %q", w.Code, w.Body.String())
		}
	}
}

func TestPilgrimCSVInterruptsStream(t *testing.T) {
	read := func(_ context.Context, _ string, emit func(postgres.PilgrimExport) error) error {
		for range 200 {
			if err := emit(postgres.PilgrimExport{Name: "Fulano de Tal"}); err != nil {
				return err
			}
		}
		return errors.New("conexão interrompida")
	}
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		pilgrimCSV(read, discardLog)(w, r, postgres.PanelUser{})
	}))
	defer server.Close()
	resp, err := server.Client().Get(server.URL)
	if err != nil {
		t.Fatal(err)
	}
	defer resp.Body.Close()
	body, err := io.ReadAll(resp.Body)
	if err == nil || !strings.HasPrefix(string(body), csvHeader) {
		t.Fatalf("arquivo parcial aceito: corpo=%d erro=%v", len(body), err)
	}
}
