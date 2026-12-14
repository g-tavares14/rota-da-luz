package main

import (
	"bytes"
	"encoding/json"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/netip"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"syscall"
	"testing"
	"time"
	"uuid"

	"github.com/g-tavares14/rota-da-luz/api/internal/certificate"
	"github.com/g-tavares14/rota-da-luz/api/internal/postgres"
	"github.com/g-tavares14/rota-da-luz/api/internal/session"
)

func TestCertificateLabThroughServer(t *testing.T) {
	dbURL := testSchemaURL(t)
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	port := strconv.Itoa(ln.Addr().(*net.TCPAddr).Port)
	_ = ln.Close()
	setEnv(t, map[string]string{
		"APP_ENV": "development", "PORT": port, "DATABASE_URL": dbURL,
		"SMS_PROVIDER": "console",
	})
	t.Setenv("PANEL_ORIGIN", "http://localhost:5173")
	t.Setenv("CERTIFICATES_DEV", "true")
	t.Setenv("CERTIFICATE_ISSUER", "Organização fictícia do ensaio")
	t.Setenv("CERTIFICATE_BASE_URL", "https://ensaio.invalid")
	fontDir, err := filepath.Abs("../../../app/assets/fontes")
	if err != nil {
		t.Fatal(err)
	}
	t.Setenv("CERTIFICATE_FONT_DIR", fontDir)

	log, buf := newTestLog()
	done := make(chan struct{})
	var runErr error
	go func() { defer close(done); runErr = run(log) }()
	var stop sync.Once
	t.Cleanup(func() {
		stop.Do(func() {
			select {
			case <-done:
			default:
				if err := syscall.Kill(os.Getpid(), syscall.SIGINT); err != nil {
					t.Error(err)
				}
			}
			waitDone(t, done)
			if runErr != nil {
				t.Errorf("encerrar API: %v", runErr)
			}
		})
	})
	client := &http.Client{Timeout: 3 * time.Second}
	base := "http://127.0.0.1:" + port
	eventuallyWithin(t, time.Minute, "API de ensaio", func() bool {
		select {
		case <-done:
			t.Fatalf("a API parou: %v\n%s", runErr, buf.String())
		default:
		}
		res, err := client.Get(base + "/health")
		if err != nil {
			return false
		}
		defer res.Body.Close()
		return res.StatusCode == 200
	})

	ctx := t.Context()
	db, err := postgres.Connect(ctx, dbURL)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	exec := func(query string, args ...any) {
		t.Helper()
		if _, err := db.Exec(ctx, query, args...); err != nil {
			t.Fatal(err)
		}
	}
	exec(`INSERT INTO routes(slug,name,geog,length_m,off_route_m,provisional,source_file,source_sha256)
 VALUES ('rota-da-luz','Rota fictícia',ST_GeogFromText('LINESTRING Z(0 0 1,0 0.1 2)'),11000,80,false,'fixture.gpx',repeat('a',64))`)
	makeAccount := func(name, email string) (uuid.UUID, string) {
		t.Helper()
		account := uuid.NewV4()
		exec("INSERT INTO accounts(id,email,profile_complete) VALUES($1,$2,true)", account, email)
		exec(`INSERT INTO profiles(account_id,full_name,cpf_encrypted,cpf_masked,emergency_name,emergency_phone,travel_mode)
 VALUES($1,$2,decode(repeat('0',80),'hex'),'•••.000.000-••','Contato fictício','+10000000000','walk')`, account, name)
		record, tokens := session.NewAppSession(netip.MustParseAddr("127.0.0.1"), "ensaio", session.Policy{})
		exec(`INSERT INTO sessions (id,audience,account_id,token_hash,token_expires_at,refresh_hash,refresh_expires_at,expires_at,ip)
 VALUES($1,'app',$2,$3,now()+'1 hour',$4,now()+'1 hour',now()+'1 hour','127.0.0.1')`, record.ID, account, record.AccessHash, record.RefreshHash)
		return account, tokens.Access
	}
	account, token := makeAccount("Pessoa Fictícia de Açucena", "pessoa@ensaio.invalid")
	_, other := makeAccount("Outra Pessoa Fictícia", "outra@ensaio.invalid")
	for i, city := range certificate.Points() {
		point := uuid.NewV4()
		exec(`INSERT INTO stamp_points(id,route_id,slug,town,name,geog,radius_m,route_m,is_final,provisional)
 SELECT $1,id,$2,$2,$2,ST_GeogFromText('POINT(0 0)'),100,$3,$4,false FROM routes`, point, city, i*1000, city == "aparecida")
		exec(`INSERT INTO stamps(id,account_id,point_id,route_version,provisional,method,recorded_at)
 VALUES($1,$2,$3,1,false,'qr',now()-interval '9 days'+$4*interval '1 day')`, uuid.NewV7(), account, point, i)
	}
	call := func(method, path, bearer, body string, status int) ([]byte, http.Header) {
		t.Helper()
		req, err := http.NewRequestWithContext(ctx, method, base+path, strings.NewReader(body))
		if err != nil {
			t.Fatal(err)
		}
		if bearer != "" {
			req.Header.Set("Authorization", "Bearer "+bearer)
		}
		if body != "" {
			req.Header.Set("Content-Type", "application/json")
		}
		res, err := client.Do(req)
		if err != nil {
			t.Fatal(err)
		}
		defer res.Body.Close()
		raw, err := io.ReadAll(io.LimitReader(res.Body, 2<<20))
		if err != nil || res.StatusCode != status {
			t.Fatalf("%s %s: status %d, esperado %d; %q (%v)", method, path, res.StatusCode, status, raw[:min(len(raw), 250)], err)
		}
		return raw, res.Header
	}
	event := uuid.NewV7().String()
	payload := fmt.Sprintf(`{"items":[{"id":"%s","type":"certificate_request","recorded_at":"%s","data":{"route":"rota-da-luz","version":1}}]}`, event, time.Now().UTC().Format(time.RFC3339))
	for _, expected := range []string{"accepted", "duplicate"} {
		result, _ := call(http.MethodPost, "/v1/outbox", token, payload, 200)
		if !bytes.Contains(result, []byte(`"`+expected+`"`)) {
			t.Fatalf("esperado %s: %s", expected, result)
		}
	}
	path := "/v1/certificates/" + event
	result, _ := call(http.MethodGet, path, token, "", 200)
	var state struct{ ID, Status string }
	if err := json.Unmarshal(result, &state); err != nil || state.ID != event || state.Status != "issued" {
		t.Fatalf("pedido: %s (%v)", result, err)
	}
	call(http.MethodGet, path, other, "", 404)
	call(http.MethodGet, path+"/pdf", other, "", 404)
	pdf, hdr := call(http.MethodGet, path+"/pdf", token, "", 200)
	if !bytes.HasPrefix(pdf, []byte("%PDF-")) || !strings.Contains(hdr.Get("Cache-Control"), "no-store") {
		t.Fatalf("o titular não recebeu o PDF privado")
	}
	pdfAgain, _ := call(http.MethodGet, path+"/pdf", token, "", 200)
	if !bytes.Equal(pdfAgain, pdf) {
		t.Fatal("a repetição não preservou o PDF")
	}
	var code string
	if err := db.QueryRow(ctx, "SELECT code FROM certificate_requests WHERE account_id=$1 AND status='issued'", account).Scan(&code); err != nil {
		t.Fatal(err)
	}
	public, hdr := call(http.MethodGet, "/v/"+code, "", "", 200)
	if !bytes.Contains(public, []byte("AMOSTRA SEM VALIDADE")) ||
		!bytes.Contains(public, []byte("Organização fictícia do ensaio")) ||
		bytes.Contains(public, []byte("Açucena")) || bytes.Contains(public, []byte(event)) ||
		!strings.Contains(hdr.Get("Cache-Control"), "no-store") {
		t.Fatalf("a consulta pública expôs dados ou omitiu a amostra: %s", public)
	}
	call(http.MethodGet, "/v/"+strings.Repeat("0", 32), "", "", 404)
	if strings.Contains(buf.String(), code) {
		t.Fatal("a consulta não deve registrar o código no log")
	}
}
