package httpapi

import (
	"bytes"
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/g-tavares14/rota-da-luz/api/internal/route"
)

// testMapBytes faz as vezes do arquivo PMTiles.
var testMapBytes = []byte("PMTiles\x03" + strings.Repeat("tiles do corredor ", 100))

const testMapETag = `"97a2e4cdafc4e527"`

// fakeMap cumpre RouteMap com o arquivo na memória.
type fakeMap struct {
	data []byte
}

func (f fakeMap) ETag() string { return testMapETag }

func (f fakeMap) Content() io.ReadSeeker { return bytes.NewReader(f.data) }

func getMap(t *testing.T, m RouteMap, method string, header map[string]string) *httptest.ResponseRecorder {
	t.Helper()
	var opts []Option
	if m != nil {
		opts = append(opts, WithRouteMap(m))
	}
	router := NewRouter(fakeDB{}, nil, nil, nil, nil, discardLog, opts...)
	req := httptest.NewRequest(method, route.MapURL, nil)
	for k, v := range header {
		req.Header.Set(k, v)
	}
	rec := httptest.NewRecorder()
	router.ServeHTTP(rec, req)
	return rec
}

func TestRouteMapWholeFile(t *testing.T) {
	// Sem Authorization: a rota é pública. Com Accept-Encoding: gzip, o
	// arquivo sai como está, porque os tiles já vêm comprimidos.
	rec := getMap(t, fakeMap{testMapBytes}, http.MethodGet, map[string]string{"Accept-Encoding": "gzip"})
	if rec.Code != http.StatusOK {
		t.Fatalf("status %d, quer 200: %s", rec.Code, rec.Body)
	}
	want := map[string]string{
		"ETag":             testMapETag,
		"Cache-Control":    "public, no-cache",
		"Content-Type":     "application/vnd.pmtiles",
		"Accept-Ranges":    "bytes",
		"Content-Length":   strconv.Itoa(len(testMapBytes)),
		"Content-Encoding": "",
		"Last-Modified":    "",
	}
	for k, v := range want {
		if got := rec.Header().Get(k); got != v {
			t.Errorf("%s = %q, quer %q", k, got, v)
		}
	}
	if !bytes.Equal(rec.Body.Bytes(), testMapBytes) {
		t.Errorf("corpo com %d bytes, quer o arquivo inteiro (%d)", rec.Body.Len(), len(testMapBytes))
	}
}

func TestRouteMapRange(t *testing.T) {
	// O app retoma o download que caiu a partir do byte 1000.
	rec := getMap(t, fakeMap{testMapBytes}, http.MethodGet, map[string]string{
		"Range":    "bytes=1000-",
		"If-Range": testMapETag,
	})
	if rec.Code != http.StatusPartialContent {
		t.Fatalf("status %d, quer 206", rec.Code)
	}
	wantRange := "bytes 1000-" + strconv.Itoa(len(testMapBytes)-1) + "/" + strconv.Itoa(len(testMapBytes))
	if got := rec.Header().Get("Content-Range"); got != wantRange {
		t.Errorf("Content-Range = %q, quer %q", got, wantRange)
	}
	if !bytes.Equal(rec.Body.Bytes(), testMapBytes[1000:]) {
		t.Errorf("corpo com %d bytes, quer o resto do arquivo", rec.Body.Len())
	}

	// If-Range com o ETag de outro arquivo: o mapa mudou, vai o arquivo
	// inteiro de novo.
	rec = getMap(t, fakeMap{testMapBytes}, http.MethodGet, map[string]string{
		"Range":    "bytes=1000-",
		"If-Range": `"0000000000000000"`,
	})
	if rec.Code != http.StatusOK || rec.Body.Len() != len(testMapBytes) {
		t.Errorf("If-Range de outro arquivo: status %d com %d bytes, quer 200 inteiro", rec.Code, rec.Body.Len())
	}

	rec = getMap(t, fakeMap{testMapBytes}, http.MethodGet, map[string]string{"Range": "bytes=999999-"})
	if rec.Code != http.StatusRequestedRangeNotSatisfiable {
		t.Errorf("Range fora do arquivo: status %d, quer 416", rec.Code)
	}
}

func TestRouteMapNotModified(t *testing.T) {
	for _, inm := range []string{testMapETag, `"outro", ` + testMapETag, "*"} {
		rec := getMap(t, fakeMap{testMapBytes}, http.MethodGet, map[string]string{"If-None-Match": inm})
		if rec.Code != http.StatusNotModified || rec.Body.Len() != 0 {
			t.Errorf("If-None-Match %s: status %d com %d bytes, quer 304 vazio", inm, rec.Code, rec.Body.Len())
		}
		if rec.Header().Get("ETag") != testMapETag {
			t.Errorf("304 sem o ETag: %q", rec.Header().Get("ETag"))
		}
	}

	rec := getMap(t, fakeMap{testMapBytes}, http.MethodGet, map[string]string{"If-None-Match": `"0000000000000000"`})
	if rec.Code != http.StatusOK {
		t.Errorf("If-None-Match de outro arquivo: status %d, quer 200", rec.Code)
	}
}

func TestRouteMapHead(t *testing.T) {
	rec := getMap(t, fakeMap{testMapBytes}, http.MethodHead, nil)
	if rec.Code != http.StatusOK || rec.Body.Len() != 0 {
		t.Errorf("HEAD: status %d com %d bytes, quer 200 vazio", rec.Code, rec.Body.Len())
	}
	if rec.Header().Get("Content-Length") != strconv.Itoa(len(testMapBytes)) || rec.Header().Get("ETag") != testMapETag {
		t.Errorf("HEAD sem os cabeçalhos do GET: %v", rec.Header())
	}
}

func TestRouteMapNotFound(t *testing.T) {
	rec := getMap(t, nil, http.MethodGet, nil)
	if rec.Code != http.StatusNotFound {
		t.Fatalf("status %d, quer 404", rec.Code)
	}
	var body errorResponse
	if err := json.Unmarshal(rec.Body.Bytes(), &body); err != nil {
		t.Fatal(err)
	}
	if body.Error != "map_not_found" || body.Message != msgMapNotFound {
		t.Errorf("corpo do 404: %+v", body)
	}
}

// deadlineRecorder guarda o prazo de escrita pedido pelo handler, como o
// ResponseWriter do servidor de verdade.
type deadlineRecorder struct {
	*httptest.ResponseRecorder
	deadline time.Time
	err      error
}

func (d *deadlineRecorder) SetWriteDeadline(t time.Time) error {
	d.deadline = t
	return d.err
}

func TestRouteMapExtendsWriteDeadline(t *testing.T) {
	router := NewRouter(fakeDB{}, nil, nil, nil, nil, discardLog, WithRouteMap(fakeMap{testMapBytes}))
	rec := &deadlineRecorder{ResponseRecorder: httptest.NewRecorder()}
	before := time.Now()
	router.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, route.MapURL, nil))

	if rec.Code != http.StatusOK {
		t.Fatalf("status %d", rec.Code)
	}
	if rec.deadline.Before(before.Add(mapWriteTimeout)) || rec.deadline.After(time.Now().Add(mapWriteTimeout)) {
		t.Errorf("prazo de escrita %v, quer daqui a %v", rec.deadline.Sub(before), mapWriteTimeout)
	}
}

func TestRouteMapDeadlineFailureStillServes(t *testing.T) {
	var buf bytes.Buffer
	log := slog.New(slog.NewTextHandler(&buf, nil))
	router := NewRouter(fakeDB{}, nil, nil, nil, nil, log, WithRouteMap(fakeMap{testMapBytes}))
	rec := &deadlineRecorder{ResponseRecorder: httptest.NewRecorder(), err: errors.New("conexão fechada")}
	router.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, route.MapURL, nil))

	if rec.Code != http.StatusOK || rec.Body.Len() != len(testMapBytes) {
		t.Errorf("status %d com %d bytes", rec.Code, rec.Body.Len())
	}
	if !strings.Contains(buf.String(), "não deu para estender o prazo") {
		t.Errorf("log sem o aviso: %s", buf.String())
	}
}

// blockingReader segura a primeira leitura até release fechar, como um
// download lento.
type blockingReader struct {
	*bytes.Reader
	started chan struct{}
	release chan struct{}
}

func (b *blockingReader) Read(p []byte) (int, error) {
	select {
	case b.started <- struct{}{}:
		<-b.release
	default:
	}
	return b.Reader.Read(p)
}

type blockingMap struct {
	started chan struct{}
	release chan struct{}
}

func (b *blockingMap) ETag() string { return testMapETag }

func (b *blockingMap) Content() io.ReadSeeker {
	return &blockingReader{Reader: bytes.NewReader(testMapBytes), started: b.started, release: b.release}
}

func TestRouteMapLimitIsolated(t *testing.T) {
	m := &blockingMap{started: make(chan struct{}, 1), release: make(chan struct{})}
	router := NewRouter(fakeDB{}, nil, nil, nil, &fakePackages{pkg: testBuiltPackage(t)}, discardLog,
		WithRouteMap(m), withMapLimit(1))

	done := make(chan struct{})
	go func() {
		router.ServeHTTP(httptest.NewRecorder(), httptest.NewRequest(http.MethodGet, route.MapURL, nil))
		close(done)
	}()
	<-m.started

	// Um download lento ocupa a única vaga: o segundo recebe 503.
	rec := httptest.NewRecorder()
	router.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, route.MapURL, nil))
	if rec.Code != http.StatusServiceUnavailable || rec.Header().Get("Retry-After") != strconv.Itoa(overloadRetryAfter) {
		t.Errorf("segundo download: status %d, Retry-After %q, quer 503", rec.Code, rec.Header().Get("Retry-After"))
	}

	// O pacote, nas rotas rápidas, segue atendendo.
	rec = httptest.NewRecorder()
	router.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/v1/route/package", nil))
	if rec.Code != http.StatusOK {
		t.Errorf("pacote com os downloads do mapa lotados: status %d, quer 200", rec.Code)
	}

	close(m.release)
	<-done
}
