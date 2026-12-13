package postgres

import (
	"encoding/json"
	"errors"
	"strings"
	"testing"
	"time"
	"uuid"

	"github.com/jackc/pgx/v5"

	"github.com/g-tavares14/rota-da-luz/api/internal/route"
	"github.com/g-tavares14/rota-da-luz/api/internal/stamp"
)

func TestPanelData(t *testing.T) {
	ctx := t.Context()
	pool := testPool(t)
	p := Panel{Pool: pool}
	in := testImport(false)
	in.Manifest.Slug = route.MainSlug
	mustImport(t, pool, in)
	pkg, err := NewRoutes(pool).Package(ctx, route.MainSlug)
	if err != nil {
		t.Fatal(err)
	}
	point := pkg.StampPoints[1]
	id, err := uuid.Parse(point.ID)
	if err != nil {
		t.Fatal(err)
	}
	edit := func(lat float64) error { return p.EditPoint(ctx, id, pkg.Route.Version, 80, lat, point.Lon) }
	if !errors.Is(edit(0), pgx.ErrNoRows) {
		t.Fatal("aceitou ponto longe da rota")
	}
	if err = edit(point.Lat + 0.0001); err != nil {
		t.Fatal(err)
	}
	if !errors.Is(edit(point.Lat), pgx.ErrNoRows) {
		t.Fatal("sobrescreveu versão mais nova")
	}
	updated, err := NewRoutes(pool).Package(ctx, route.MainSlug)
	if err != nil || updated.Route.Version != pkg.Route.Version+1 || updated.StampPoints[1].RadiusM != 80 || updated.StampPoints[1].Lat == point.Lat {
		t.Fatal("pacote desatualizado", err)
	}
	points, err := p.Points(ctx)
	if err != nil || !strings.Contains(string(points), "Beta") {
		t.Fatal(string(points), err)
	}
	account := openAccount(t, pool, "+5511999990001")
	if _, err = NewProfiles(pool).Save(ctx, account, storedProfile(t, account)); err != nil {
		t.Fatal(err)
	}
	data, err := p.Pilgrims(ctx, "paula", 0)
	if err != nil || !strings.Contains(string(data), "Ana Paula") || strings.Contains(string(data), "Marcos") {
		t.Fatal(string(data), err)
	}
	data, err = p.Pilgrims(ctx, "%", 0)
	if err != nil || string(data) != "[]" {
		t.Fatal(string(data), err)
	}
	const email = "equipe@example.org"
	if err = p.ManageUser(ctx, "create", email, "Ana", "+5512991234567", "uma frase de teste"); err != nil {
		t.Fatal(err)
	}
	admin, err := p.Password(ctx, email, "uma frase de teste", testIP)
	if err != nil {
		t.Fatal(err)
	}
	sid := uuid.NewV7()
	items := []stamp.Item{{ID: sid.String(), Type: "stamp", RecordedAt: time.Now(), Data: stamp.Evidence{Method: "manual", Code: "123456", Version: int32(updated.Route.Version), Point: point.Slug, Provisional: ptr(false)}}}
	if _, err = (Stamps{Pool: pool}).Save(ctx, account, items); err != nil {
		t.Fatal(err)
	}
	reviews, err := p.Reviews(ctx)
	if err != nil || !strings.Contains(string(reviews), sid.String()) {
		t.Fatal(string(reviews), err)
	}
	if err = p.Decide(ctx, sid, admin.ID, "approved", "Registro conferido"); err != nil {
		t.Fatal(err)
	}
	if !errors.Is(p.Decide(ctx, sid, admin.ID, "rejected", "Outro revisor"), pgx.ErrNoRows) {
		t.Fatal("decisão duplicada")
	}
	reviews, err = p.Reviews(ctx)
	if err != nil || string(reviews) != "[]" {
		t.Fatal(string(reviews), err)
	}
	var exported []PilgrimExport
	if err := p.ExportPilgrims(ctx, "paula", func(row PilgrimExport) error {
		exported = append(exported, row)
		return nil
	}); err != nil || len(exported) != 1 || exported[0].Official != 1 || exported[0].Tests != 0 {
		t.Fatal("decisão da equipe ausente no CSV", exported, err)
	}
	stats, err := p.Overview(ctx)
	var totals map[string]int
	if err != nil || json.Unmarshal(stats, &totals) != nil || totals["approved"] != 1 || totals["official"] != 1 || totals["pending"] != 0 {
		t.Fatal(string(stats), err)
	}
}
