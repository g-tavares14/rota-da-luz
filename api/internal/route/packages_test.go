package route

import (
	"context"
	"errors"
	"io"
	"log/slog"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"
)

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
	p := NewPackages(store, MainSlug, discardLog)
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
	p := NewPackages(store, MainSlug, discardLog)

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
	if _, err := NewPackages(store, MainSlug, discardLog).Current(ctx); !errors.Is(err, ErrRouteNotFound) {
		t.Errorf("sem rota: erro %v", err)
	}

	boom := errors.New("banco fora")
	store = &fakePackageStore{packageErr: boom}
	store.version.Store(1)
	p := NewPackages(store, MainSlug, discardLog)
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
