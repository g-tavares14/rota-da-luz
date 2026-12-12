package route

import (
	"context"
	"errors"
	"log/slog"
	"sync"
	"sync/atomic"

	"github.com/g-tavares14/rota-da-luz/api/internal/emergency"
)

// ErrRouteNotFound é devolvido quando o banco não tem a rota (o import-route
// ainda não rodou).
var ErrRouteNotFound = errors.New("route: rota não encontrada")

// PackageStore lê do banco o que o pacote offline precisa. O
// *postgres.Routes cumpre esta interface; nos testes entra um falso.
type PackageStore interface {
	// PackageVersion devolve a versão atual da rota, ou ErrRouteNotFound.
	PackageVersion(ctx context.Context, slug string) (int, error)
	// Package lê a rota, as etapas, os pontos de carimbo e os apoios de uma
	// versão só, ou devolve ErrRouteNotFound.
	Package(ctx context.Context, slug string) (Package, error)
}

// Packages guarda na memória o pacote offline da última versão montada
// (docs/pacote-offline/README.md, seção 5). Cada pedido lê só a versão no
// banco; o pacote é montado de novo quando ela muda, um por vez. O conteúdo
// de emergência e o mapa offline não mudam com a API no ar: entram em todo
// pacote montado.
type Packages struct {
	store     PackageStore
	slug      string
	emergency emergency.Content
	tiles     *PackageMap
	log       *slog.Logger

	// mu deixa uma montagem por vez; cached é lido sem trava.
	mu     sync.Mutex
	cached atomic.Pointer[BuiltPackage]
}

// NewPackages cria o cache do pacote da rota slug, com os números de
// emergência e os primeiros socorros de content e o mapa offline tiles (nil
// quando a API subiu sem o arquivo: o pacote sai com map null).
func NewPackages(store PackageStore, slug string, content emergency.Content, tiles *PackageMap, log *slog.Logger) *Packages {
	return &Packages{store: store, slug: slug, emergency: content, tiles: tiles, log: log}
}

// Current devolve o pacote da versão atual da rota, montando se a versão
// guardada for outra (para cima ou para baixo: um banco recriado volta à
// versão 1). Quem chega durante uma montagem espera por ela.
func (p *Packages) Current(ctx context.Context) (*BuiltPackage, error) {
	version, err := p.store.PackageVersion(ctx, p.slug)
	if err != nil {
		return nil, err
	}
	if b := p.cached.Load(); b != nil && b.Version == version {
		return b, nil
	}

	p.mu.Lock()
	defer p.mu.Unlock()
	if b := p.cached.Load(); b != nil && b.Version == version {
		return b, nil
	}
	pkg, err := p.store.Package(ctx, p.slug)
	if err != nil {
		return nil, err
	}
	pkg.EmergencyNumbers = p.emergency.Numbers
	pkg.FirstAid = p.emergency.FirstAid
	pkg.Map = p.tiles
	built, err := BuildPackage(pkg)
	if err != nil {
		return nil, err
	}
	p.cached.Store(built)
	p.log.InfoContext(ctx, "pacote offline montado",
		slog.String("route", p.slug),
		slog.Int("version", built.Version),
		slog.Int("json_bytes", len(built.JSON)),
		slog.Int("gzip_bytes", len(built.Gzip)),
	)
	return built, nil
}
