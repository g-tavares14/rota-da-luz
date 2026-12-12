package route

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/g-tavares14/rota-da-luz/api/internal/emergency"
)

func testEmergency(t *testing.T) emergency.Content {
	t.Helper()
	c, err := emergency.Load()
	if err != nil {
		t.Fatal(err)
	}
	return c
}

var discardLog = slog.New(slog.NewTextHandler(io.Discard, nil))

// fakePackageStore conta quantas vezes o pacote foi lido do banco.
type fakePackageStore struct {
	version    atomic.Int64
	versionErr error
	packageErr error
	reads      atomic.Int64
	// gate, se não for nil, segura a leitura do pacote até ser fechado.
	gate chan struct{}
}

func (f *fakePackageStore) PackageVersion(_ context.Context, _ string) (int, error) {
	return int(f.version.Load()), f.versionErr
}

func (f *fakePackageStore) Package(_ context.Context, slug string) (Package, error) {
	f.reads.Add(1)
	if f.gate != nil {
		<-f.gate
	}
	if f.packageErr != nil {
		return Package{}, f.packageErr
	}
	return Package{Route: PackageRoute{Slug: slug, Version: int(f.version.Load())}}, nil
}

func TestPackagesBuildsOncePerVersion(t *testing.T) {
	store := &fakePackageStore{}
	store.version.Store(3)
	p := NewPackages(store, MainSlug, testEmergency(t), nil, discardLog)
	ctx := context.Background()

	first, err := p.Current(ctx)
	if err != nil {
		t.Fatal(err)
	}
	second, err := p.Current(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if first != second || store.reads.Load() != 1 {
		t.Errorf("mesma versão montou %d vezes", store.reads.Load())
	}
	if !strings.HasPrefix(first.ETag, `W/"rota-da-luz-v3-`) {
		t.Errorf("ETag = %s", first.ETag)
	}

	// Versão nova e versão mais baixa (banco recriado) montam de novo.
	for _, v := range []int64{4, 1} {
		store.version.Store(v)
		b, err := p.Current(ctx)
		if err != nil {
			t.Fatal(err)
		}
		if b.Version != int(v) {
			t.Errorf("versão %d no banco, pacote da %d", v, b.Version)
		}
	}
	if store.reads.Load() != 3 {
		t.Errorf("montou %d vezes, quer 3", store.reads.Load())
	}
}

func TestPackagesConcurrentBuildOnce(t *testing.T) {
	store := &fakePackageStore{gate: make(chan struct{})}
	store.version.Store(1)
	p := NewPackages(store, MainSlug, testEmergency(t), nil, discardLog)

	var wg sync.WaitGroup
	results := make([]*BuiltPackage, 20)
	for i := range results {
		wg.Go(func() {
			b, err := p.Current(context.Background())
			if err != nil {
				t.Error(err)
			}
			results[i] = b
		})
	}
	// Dá tempo para todos chegarem na trava antes de liberar a leitura.
	time.Sleep(50 * time.Millisecond)
	close(store.gate)
	wg.Wait()

	if store.reads.Load() != 1 {
		t.Errorf("20 pedidos ao mesmo tempo montaram %d vezes", store.reads.Load())
	}
	for i, b := range results {
		if b != results[0] {
			t.Errorf("pedido %d recebeu outro pacote", i)
		}
	}
}

func TestPackagesErrors(t *testing.T) {
	ctx := context.Background()

	store := &fakePackageStore{versionErr: ErrRouteNotFound}
	if _, err := NewPackages(store, MainSlug, testEmergency(t), nil, discardLog).Current(ctx); !errors.Is(err, ErrRouteNotFound) {
		t.Errorf("sem rota: erro %v", err)
	}

	boom := errors.New("banco fora")
	store = &fakePackageStore{packageErr: boom}
	store.version.Store(1)
	p := NewPackages(store, MainSlug, testEmergency(t), nil, discardLog)
	if _, err := p.Current(ctx); !errors.Is(err, boom) {
		t.Errorf("erro do banco: %v", err)
	}
	// Depois do erro, o próximo pedido tenta de novo.
	store.packageErr = nil
	if _, err := p.Current(ctx); err != nil {
		t.Errorf("depois do erro: %v", err)
	}
	if store.reads.Load() != 2 {
		t.Errorf("leu %d vezes, quer 2", store.reads.Load())
	}
}

func TestPackagesIncludeEmergency(t *testing.T) {
	store := &fakePackageStore{}
	store.version.Store(5)
	ctx := context.Background()
	content := testEmergency(t)
	built, err := NewPackages(store, MainSlug, content, nil, discardLog).Current(ctx)
	if err != nil {
		t.Fatal(err)
	}
	var body struct {
		Format           int                `json:"format"`
		EmergencyNumbers []emergency.Number `json:"emergency_numbers"`
		FirstAid         []emergency.Topic  `json:"first_aid"`
	}
	if err := json.Unmarshal(built.JSON, &body); err != nil {
		t.Fatal(err)
	}
	if body.Format != PackageFormat || len(body.EmergencyNumbers) != 3 || body.EmergencyNumbers[0].Number != "193" ||
		len(body.FirstAid) != len(content.FirstAid) || body.FirstAid[0].ID != "heatstroke" {
		t.Errorf("pacote sem a emergência: %s", built.JSON)
	}
	if !strings.Contains(string(built.JSON), `"call":null`) {
		t.Error("call vazio precisa sair como null")
	}

	// Mesma versão da rota, outro texto de primeiros socorros: o ETag muda.
	changed := content
	changed.FirstAid = append([]emergency.Topic{}, content.FirstAid...)
	changed.FirstAid[0].Title = "Calor demais"
	other, err := NewPackages(store, MainSlug, changed, nil, discardLog).Current(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if other.Version != built.Version || other.ETag == built.ETag {
		t.Errorf("texto novo com a mesma versão: ETag %s e %s", built.ETag, other.ETag)
	}
}

func TestPackagesIncludeMap(t *testing.T) {
	store := &fakePackageStore{}
	store.version.Store(5)
	ctx := context.Background()

	// Sem o arquivo do mapa: map null, e o app mantém o mapa que já tem.
	without, err := NewPackages(store, MainSlug, testEmergency(t), nil, discardLog).Current(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(string(without.JSON), `"map":null`) {
		t.Errorf("pacote sem mapa precisa de map null: %s", without.JSON)
	}

	tiles := &PackageMap{
		URL: MapURL, Bytes: 9669029, SHA256: strings.Repeat("97a2e4cd", 8),
		MinZoom: 8, MaxZoom: 15, Attribution: "© colaboradores do OpenStreetMap",
	}
	with, err := NewPackages(store, MainSlug, testEmergency(t), tiles, discardLog).Current(ctx)
	if err != nil {
		t.Fatal(err)
	}
	var body struct {
		Format int         `json:"format"`
		Map    *PackageMap `json:"map"`
	}
	if err := json.Unmarshal(with.JSON, &body); err != nil {
		t.Fatal(err)
	}
	if body.Format != 3 || body.Map == nil || *body.Map != *tiles {
		t.Errorf("pacote com o mapa: format %d, map %+v", body.Format, body.Map)
	}
	for _, key := range []string{`"url":"/v1/route/map"`, `"bytes":9669029`, `"min_zoom":8`, `"max_zoom":15`} {
		if !strings.Contains(string(with.JSON), key) {
			t.Errorf("JSON sem %s: %s", key, with.JSON)
		}
	}

	// Mesma versão da rota, outro mapa: o ETag do pacote muda, e o app
	// fica sabendo que precisa baixar o mapa de novo.
	newer := *tiles
	newer.SHA256 = strings.Repeat("0123abcd", 8)
	other, err := NewPackages(store, MainSlug, testEmergency(t), &newer, discardLog).Current(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if other.Version != with.Version || other.ETag == with.ETag || with.ETag == without.ETag {
		t.Errorf("só o mapa mudou: ETags %s, %s e %s", without.ETag, with.ETag, other.ETag)
	}
}
