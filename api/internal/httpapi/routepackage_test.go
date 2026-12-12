package httpapi

import (
	"bytes"
	"compress/gzip"
	"context"
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strconv"
	"strings"
	"testing"

	"github.com/g-tavares14/rota-da-luz/api/internal/route"
)

// fakePackages cumpre RoutePackages.
type fakePackages struct {
	pkg *route.BuiltPackage
	err error
}

func (f *fakePackages) Current(context.Context) (*route.BuiltPackage, error) {
	return f.pkg, f.err
}

func testBuiltPackage(t *testing.T) *route.BuiltPackage {
	t.Helper()
	built, err := route.BuildPackage(route.Package{
		Route: route.PackageRoute{
			Slug: route.MainSlug, Name: "Rota da Luz", Version: 12, Provisional: true, LengthM: 1000, OffRouteM: 300,
			Points: []route.Point{{Lat: -23.5229, Lon: -46.1881, Ele: 742}, {Lat: -23.52, Lon: -46.185, Ele: 745}},
		},
		Stages: []route.PackageStage{{Number: 1, StartTown: "Mogi das Cruzes", EndTown: "Guararema", EndM: 1000}},
	})
	if err != nil {
		t.Fatal(err)
	}
	return built
}

func getPackage(t *testing.T, packages RoutePackages, log *slog.Logger, method string, header map[string]string) *httptest.ResponseRecorder {
	t.Helper()
	router := NewRouter(fakeDB{}, nil, nil, nil, packages, log)
	req := httptest.NewRequest(method, "/v1/route/package", nil)
	for k, v := range header {
		req.Header.Set(k, v)
	}
	rec := httptest.NewRecorder()
	router.ServeHTTP(rec, req)
	return rec
}

func TestRoutePackagePlainJSON(t *testing.T) {
	built := testBuiltPackage(t)
	// Sem Authorization: a rota é pública.
	rec := getPackage(t, &fakePackages{pkg: built}, discardLog, http.MethodGet, nil)

	if rec.Code != http.StatusOK {
		t.Fatalf("status %d, quer 200: %s", rec.Code, rec.Body)
	}
	h := rec.Header()
	want := map[string]string{
		"ETag":             built.ETag,
		"Cache-Control":    "public, no-cache",
		"Vary":             "Accept-Encoding",
		"Content-Type":     "application/json; charset=utf-8",
		"Content-Length":   strconv.Itoa(len(built.JSON)),
		"Content-Encoding": "",
	}
	for k, v := range want {
		if got := h.Get(k); got != v {
			t.Errorf("%s = %q, quer %q", k, got, v)
		}
	}
	var body struct {
		Format int `json:"format"`
		Route  struct {
			Slug    string `json:"slug"`
			Version int    `json:"version"`
			Line    string `json:"line"`
		} `json:"route"`
		Stages      []json.RawMessage `json:"stages"`
		StampPoints []json.RawMessage `json:"stamp_points"`
		POIs        []json.RawMessage `json:"pois"`
	}
	if err := json.Unmarshal(rec.Body.Bytes(), &body); err != nil {
		t.Fatal(err)
	}
	if body.Format != route.PackageFormat || body.Route.Slug != route.MainSlug || body.Route.Version != 12 ||
		body.Route.Line == "" || len(body.Stages) != 1 || body.StampPoints == nil || body.POIs == nil {
		t.Errorf("corpo: %s", rec.Body)
	}
}

func TestRoutePackageGzip(t *testing.T) {
	built := testBuiltPackage(t)
	for _, accept := range []string{"gzip", "deflate, gzip;q=1.0", "br, *", "X-GZIP"} {
		rec := getPackage(t, &fakePackages{pkg: built}, discardLog, http.MethodGet, map[string]string{"Accept-Encoding": accept})
		if rec.Code != http.StatusOK || rec.Header().Get("Content-Encoding") != "gzip" {
			t.Errorf("Accept-Encoding %q: status %d, Content-Encoding %q", accept, rec.Code, rec.Header().Get("Content-Encoding"))
			continue
		}
		if rec.Header().Get("Content-Length") != strconv.Itoa(len(built.Gzip)) {
			t.Errorf("Accept-Encoding %q: Content-Length %s, gzip tem %d", accept, rec.Header().Get("Content-Length"), len(built.Gzip))
		}
		r, err := gzip.NewReader(rec.Body)
		if err != nil {
			t.Fatal(err)
		}
		plain, err := io.ReadAll(r)
		if err != nil {
			t.Fatal(err)
		}
		if !bytes.Equal(plain, built.JSON) {
			t.Errorf("Accept-Encoding %q: gzip descomprimido diferente do JSON", accept)
		}
	}

	// Sem aceitar gzip, ou recusando com q=0, vai o JSON puro.
	for _, accept := range []string{"br", "gzip;q=0", "identity", "*; q=0.0"} {
		rec := getPackage(t, &fakePackages{pkg: built}, discardLog, http.MethodGet, map[string]string{"Accept-Encoding": accept})
		if rec.Header().Get("Content-Encoding") != "" || !bytes.Equal(rec.Body.Bytes(), built.JSON) {
			t.Errorf("Accept-Encoding %q: Content-Encoding %q", accept, rec.Header().Get("Content-Encoding"))
		}
	}
}

func TestRoutePackageNotModified(t *testing.T) {
	built := testBuiltPackage(t)
	strong := strings.TrimPrefix(built.ETag, "W/")
	matching := []string{
		built.ETag,
		strong,
		`W/"rota-da-luz-v11-0b5e2d7c41aa", ` + built.ETag,
		`*`,
	}
	for _, inm := range matching {
		rec := getPackage(t, &fakePackages{pkg: built}, discardLog, http.MethodGet,
			map[string]string{"If-None-Match": inm, "Accept-Encoding": "gzip"})
		if rec.Code != http.StatusNotModified || rec.Body.Len() != 0 {
			t.Errorf("If-None-Match %s: status %d, corpo de %d bytes; quer 304 sem corpo", inm, rec.Code, rec.Body.Len())
		}
		if rec.Header().Get("ETag") != built.ETag || rec.Header().Get("Cache-Control") != "public, no-cache" {
			t.Errorf("If-None-Match %s: cabeçalhos do 304 %v", inm, rec.Header())
		}
	}

	for _, inm := range []string{`W/"rota-da-luz-v11-0b5e2d7c41aa"`, `W/"rota-da-luz-v12-000000000000"`, strings.Trim(strong, `"`)} {
		rec := getPackage(t, &fakePackages{pkg: built}, discardLog, http.MethodGet, map[string]string{"If-None-Match": inm})
		if rec.Code != http.StatusOK {
			t.Errorf("If-None-Match %s: status %d, quer 200", inm, rec.Code)
		}
	}
}

func TestRoutePackageHead(t *testing.T) {
	built := testBuiltPackage(t)
	router := NewRouter(fakeDB{}, nil, nil, nil, &fakePackages{pkg: built}, discardLog)
	server := httptest.NewServer(router)
	defer server.Close()

	req, err := http.NewRequestWithContext(context.Background(), http.MethodHead, server.URL+"/v1/route/package", nil)
	if err != nil {
		t.Fatal(err)
	}
	req.Header.Set("Accept-Encoding", "gzip")
	resp, err := server.Client().Do(req)
	if err != nil {
		t.Fatal(err)
	}
	defer resp.Body.Close()
	body, _ := io.ReadAll(resp.Body)
	if resp.StatusCode != http.StatusOK || len(body) != 0 || resp.Header.Get("ETag") != built.ETag ||
		resp.Header.Get("Content-Length") != strconv.Itoa(len(built.Gzip)) {
		t.Errorf("HEAD: status %d, %d bytes de corpo, cabeçalhos %v", resp.StatusCode, len(body), resp.Header)
	}
}

func TestRoutePackageErrors(t *testing.T) {
	rec := getPackage(t, &fakePackages{err: route.ErrRouteNotFound}, discardLog, http.MethodGet, nil)
	if rec.Code != http.StatusNotFound {
		t.Errorf("sem rota: status %d, quer 404", rec.Code)
	}
	var got errorResponse
	if err := json.Unmarshal(rec.Body.Bytes(), &got); err != nil {
		t.Fatal(err)
	}
	if got.Error != "route_not_found" || got.Message != msgRouteNotFound {
		t.Errorf("sem rota: %+v", got)
	}

	logs := &bytes.Buffer{}
	rec = getPackage(t, &fakePackages{err: errors.New("banco fora")}, slog.New(slog.NewJSONHandler(logs, nil)), http.MethodGet, nil)
	if rec.Code != http.StatusInternalServerError || !strings.Contains(rec.Body.String(), "internal_error") {
		t.Errorf("erro do banco: status %d, %s", rec.Code, rec.Body)
	}
	if !strings.Contains(logs.String(), "falha ao montar o pacote offline") || !strings.Contains(logs.String(), "banco fora") {
		t.Errorf("erro do banco sem registro no log: %s", logs)
	}
}

// brokenWriter falha ao escrever o corpo, como quando o app cai no meio do
// download.
type brokenWriter struct {
	*httptest.ResponseRecorder
}

func (brokenWriter) Write([]byte) (int, error) { return 0, errors.New("conexão caiu") }

func TestRoutePackageClientGone(t *testing.T) {
	handler := routePackage(&fakePackages{pkg: testBuiltPackage(t)}, discardLog)
	w := brokenWriter{httptest.NewRecorder()}
	handler(w, httptest.NewRequest(http.MethodGet, "/v1/route/package", nil))
	if w.Code != http.StatusOK {
		t.Errorf("status %d, quer 200", w.Code)
	}
}
