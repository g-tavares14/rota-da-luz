package main

import (
	"bytes"
	"encoding/json"
	"io"
	"net/http"
	"net/http/httptest"
	"regexp"
	"strings"
	"testing"
	"time"

	"github.com/g-tavares14/rota-da-luz/api/internal/httpapi"
	"github.com/g-tavares14/rota-da-luz/api/internal/postgres"
	"github.com/g-tavares14/rota-da-luz/api/internal/sms"
	"github.com/g-tavares14/rota-da-luz/api/internal/verification"
	"github.com/g-tavares14/rota-da-luz/api/migrations"
)

// A primeira tentativa é recusada. A seguinte devolve a mensagem criada.
// Nenhum pedido sai do processo.
type localZenvia struct {
	t     *testing.T
	calls int
	code  string
}

func (z *localZenvia) RoundTrip(r *http.Request) (*http.Response, error) {
	defer r.Body.Close()
	z.calls++
	deadline, ok := r.Context().Deadline()
	if !ok || time.Until(deadline) > 10*time.Second {
		z.t.Fatal("envio sem o prazo do serviço")
	}
	body, err := io.ReadAll(r.Body)
	if err != nil {
		return nil, err
	}
	if z.calls == 1 {
		return &http.Response{StatusCode: 429, Body: io.NopCloser(strings.NewReader("detalhe-privado"))}, nil
	}
	match := regexp.MustCompile(`codigo e ([0-9]{6})`).FindSubmatch(body)
	if len(match) != 2 {
		z.t.Fatal("mensagem sem código")
	}
	z.code = string(match[1])
	return &http.Response{StatusCode: 200, Body: io.NopCloser(bytes.NewReader(body))}, nil
}

// TestZenviaLocal passa pelas rotas do app e pelo banco, com o transporte
// HTTP simulado no lugar da Zenvia.
func TestZenviaLocal(t *testing.T) {
	ctx := t.Context()
	db, err := postgres.Connect(ctx, testSchemaURL(t))
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	log, logs := newTestLog()
	if err = postgres.Migrate(ctx, db, migrations.FS, log); err != nil {
		t.Fatal(err)
	}
	provider := &localZenvia{t: t}
	sender := sms.NewZenvia("teste-privado", "conta", provider)
	codes := verification.NewService(postgres.NewVerifications(db), sender, nil, verification.NewHasher([]byte("teste")), log)
	router := httpapi.NewRouter(db, codes, nil, nil, nil, log)
	post := func(path, body string, want int) string {
		t.Helper()
		r := httptest.NewRequest(http.MethodPost, "/v1/verifications"+path, strings.NewReader(body))
		r.Header.Set("Content-Type", "application/json")
		w := httptest.NewRecorder()
		router.ServeHTTP(w, r)
		if w.Code != want {
			t.Fatalf("HTTP %d, esperado %d", w.Code, want)
		}
		return w.Body.String()
	}
	const req = `{"channel":"sms","purpose":"app_login","destination":"(12) 99123-4567"}`
	if body := post("", req, 503); !strings.Contains(body, `"send_failed"`) || strings.Contains(body, "detalhe-privado") {
		t.Fatal("a falha não virou send_failed ou expôs dados da Zenvia")
	}
	var result struct{ ID string }
	if json.Unmarshal([]byte(post("", req, 201)), &result) != nil || result.ID == "" || provider.code == "" {
		t.Fatal("não recebeu a verificação")
	}
	post("/"+result.ID+"/confirmation", `{"code":"`+provider.code+`"}`, 200)
	// Completa o orçamento a partir da recusa gravada, sem atingir os
	// limites do outro celular e do IP do pedido seguinte.
	if _, err := db.Exec(ctx, `INSERT INTO verifications
		(id,channel,destination,limit_key,purpose,code_hash,status,ip,expires_at)
		SELECT gen_random_uuid(),channel,destination,limit_key,purpose,code_hash,status,'198.51.100.1',expires_at
		FROM verifications, generate_series(1,$1::int) WHERE status='failed'`, verification.DefaultLimits.SMSPerHour-2); err != nil {
		t.Fatal(err)
	}
	post("", strings.Replace(req, "4567", "8888", 1), 503)
	if provider.calls != 2 {
		t.Fatal("repetiu um envio ou ignorou o orçamento")
	}
	for _, data := range []string{"5512991234567", "codigo e ", "teste-privado", "detalhe-privado"} {
		if strings.Contains(logs.String(), data) {
			t.Fatal("dados do envio no log")
		}
	}
}
