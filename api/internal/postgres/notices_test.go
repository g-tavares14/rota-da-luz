package postgres

import (
	"context"
	"encoding/json"
	"errors"
	"strings"
	"testing"
	"time"
	"uuid"

	"github.com/jackc/pgx/v5"

	"github.com/g-tavares14/rota-da-luz/api/internal/route"
)

func setupNotices(t *testing.T) (Notices, Notice, route.Import) {
	t.Helper()
	pool := testPool(t)
	in := testImport(false)
	in.Manifest.Slug = route.MainSlug
	res := mustImport(t, pool, in)
	n := Notice{ID: uuid.NewV4(), RouteVersion: res.Version, Stages: []int{2, 1}, Kind: "weather",
		Title: " Chuva à tarde ", Message: " Procure abrigo. "}
	if err := pool.QueryRow(t.Context(), "SELECT clock_timestamp() + interval '1 hour'").Scan(&n.ExpiresAt); err != nil {
		t.Fatal(err)
	}
	return Notices{Pool: pool}, n, in
}

func checkPublished(t *testing.T, s Notices, n Notice, created, active bool) {
	t.Helper()
	got, err := s.Publish(t.Context(), n)
	if err != nil || got != (Publication{Created: created, Active: active}) {
		t.Fatalf("publicação: %+v, erro %v; esperado criação=%t e ativo=%t", got, err, created, active)
	}
}

func checkActive(t *testing.T, s Notices, version int, ids ...uuid.UUID) {
	t.Helper()
	raw, err := s.Active(t.Context())
	var list struct {
		Version int `json:"route_version"`
		Notices []struct{ ID uuid.UUID }
	}
	if err != nil || json.Unmarshal(raw, &list) != nil || list.Version != version ||
		list.Notices == nil || len(list.Notices) != len(ids) {
		t.Fatalf("lista de avisos da rota: %s, %v", raw, err)
	}
	for i, id := range ids {
		if list.Notices[i].ID != id {
			t.Fatalf("aviso %d: %s, esperado %s", i, list.Notices[i].ID, id)
		}
	}
}

func TestNoticeValidation(t *testing.T) {
	s, n, _ := setupNotices(t)
	ctx := t.Context()
	for name, change := range map[string]func(*Notice){
		"sem id":            func(a *Notice) { a.ID = uuid.Nil() },
		"sem versão":        func(a *Notice) { a.RouteVersion = 0 },
		"sem etapas":        func(a *Notice) { a.Stages = nil },
		"etapa repetida":    func(a *Notice) { a.Stages = []int{1, 2, 1} },
		"etapa inválida":    func(a *Notice) { a.Stages = []int{0} },
		"etapa inexistente": func(a *Notice) { a.Stages = []int{1, 3} },
		"tipo desconhecido": func(a *Notice) { a.Kind = "sms" },
		"título em branco":  func(a *Notice) { a.Title = "    " },
		"título longo":      func(a *Notice) { a.Title = strings.Repeat("á", 81) },
		"mensagem longa":    func(a *Notice) { a.Message = strings.Repeat("ê", 161) },
		"byte zero":         func(a *Notice) { a.Message = "aviso\x00" },
		"vencido":           func(a *Notice) { a.ExpiresAt = n.ExpiresAt.Add(-time.Hour) },
		"mais de sete dias": func(a *Notice) { a.ExpiresAt = n.ExpiresAt.Add(7 * 24 * time.Hour) },
	} {
		a := n
		change(&a)
		if _, err := s.Publish(ctx, a); !errors.Is(err, ErrInvalidNotice) {
			t.Errorf("%s: %v", name, err)
		}
	}
	// Nem a tentativa com uma das etapas válida deixa um aviso parcial.
	checkActive(t, s, 1)
	n.Title = strings.Repeat("á", 80)
	n.Message = strings.Repeat("ê", 160)
	checkPublished(t, s, n, true, true)
}

func TestNoticeConcurrentReplay(t *testing.T) {
	s, n, _ := setupNotices(t)
	ctx := t.Context()
	same := n
	same.Title, same.Message = "Chuva à tarde", "Procure abrigo."
	same.Stages = []int{1, 2}
	same.ExpiresAt = n.ExpiresAt.In(time.FixedZone("Brasília", -3*3600))
	type result struct {
		pub Publication
		err error
	}
	done := make(chan result, 2)
	for _, request := range []Notice{n, same} {
		go func() {
			pub, err := s.Publish(ctx, request)
			done <- result{pub, err}
		}()
	}
	a, b := <-done, <-done
	if a.err != nil || b.err != nil || a.pub.Created == b.pub.Created || !a.pub.Active || !b.pub.Active {
		t.Fatalf("esperada uma criação e uma repetição ativa: %+v, %+v", a, b)
	}
	checkActive(t, s, 1, n.ID)
	for _, change := range []func(*Notice){
		func(a *Notice) { a.Kind = "closure" }, func(a *Notice) { a.Title = "Outro" },
		func(a *Notice) { a.Message = "Outro" }, func(a *Notice) { a.Stages = []int{1} },
		func(a *Notice) { a.RouteVersion++ }, func(a *Notice) { a.ExpiresAt = a.ExpiresAt.Add(time.Second) },
	} {
		other := n
		change(&other)
		if _, err := s.Publish(ctx, other); !errors.Is(err, ErrNoticeConflict) {
			t.Errorf("o mesmo UUID com outros dados deveria dar conflito: %v", err)
		}
	}
	for range 2 {
		if err := s.Close(ctx, n.ID); err != nil {
			t.Fatal(err)
		}
	}
	checkPublished(t, s, n, false, false)
	checkActive(t, s, 1)
}

func TestNoticeStageIdentity(t *testing.T) {
	s, n, in := setupNotices(t)
	ctx := t.Context()
	checkPublished(t, s, n, true, true)
	other := n
	other.ID, other.Stages = uuid.NewV4(), []int{1}
	checkPublished(t, s, other, true, true)

	// Mudar só o raio ou uma nota não invalida a identidade.
	pkg, err := NewRoutes(s.Pool).Package(ctx, route.MainSlug)
	if err != nil {
		t.Fatal(err)
	}
	p := pkg.StampPoints[0]
	if err = Panel(s).EditPoint(ctx, uuid.MustParse(p.ID), 1, p.RadiusM+1, p.Lat, p.Lon); err != nil {
		t.Fatal(err)
	}
	in.Manifest.Stages[0].Note = ptr("Nota atualizada.")
	mustImport(t, s.Pool, in)
	checkActive(t, s, 3, other.ID, n.ID)
	// Com o mesmo instante de publicação, o desempate é pelo UUID.
	if _, err := s.Pool.Exec(ctx, "UPDATE stage_notices SET published_at=now()"); err != nil {
		t.Fatal(err)
	}
	first, second := n.ID, other.ID
	if first.String() > second.String() {
		first, second = second, first
	}
	checkActive(t, s, 3, first, second)
	checkPublished(t, s, n, false, true)
	stale := n
	stale.ID = uuid.NewV4()
	if _, err = s.Publish(ctx, stale); !errors.Is(err, ErrNoticeConflict) {
		t.Fatal("aceitou versão antiga", err)
	}

	// Trocar o destino da etapa 2 encerra todo o aviso 1+2, não o da 1.
	in.ReplaceStampPoints = true
	for _, town := range []string{"Delta", "Gama"} {
		in.Manifest.Stages[1].EndTown = town
		in.Manifest.StampPoints[2].Town = town
		res := mustImport(t, s.Pool, in)
		checkActive(t, s, res.Version, other.ID)
		checkPublished(t, s, n, false, false)
	}
}

func TestNoticeExpirationAndRetention(t *testing.T) {
	s, n, _ := setupNotices(t)
	ctx := t.Context()
	ids := make([]uuid.UUID, 5)
	for i := range ids {
		n.ID = uuid.NewV4()
		ids[i] = n.ID
		checkPublished(t, s, n, true, true)
	}
	// Simula encerramento e vencimento há oito e seis dias.
	for i, days := range []int{8, 6, 8, 6} {
		if _, err := s.Pool.Exec(ctx, `UPDATE stage_notices SET
			published_at=now()-make_interval(days=>$2)-interval '1 hour',
			expires_at=now()-make_interval(days=>$2)+CASE WHEN $3 THEN interval '4 days' ELSE interval '0' END,
			closed_at=CASE WHEN $3 THEN now()-make_interval(days=>$2) END
			WHERE id=$1`, ids[i], days, i < 2); err != nil {
			t.Fatal(err)
		}
		if err := s.Close(ctx, ids[i]); err != nil {
			t.Fatal(err)
		}
	}
	checkActive(t, s, 1, ids[4])
	if deleted, err := s.DeleteOld(ctx); err != nil || deleted != 2 {
		t.Fatal("expurgo:", deleted, err)
	}
	for _, i := range []int{0, 2} {
		if err := s.Close(ctx, ids[i]); !errors.Is(err, pgx.ErrNoRows) {
			t.Fatal("aviso antigo preservado", err)
		}
	}
	if countRows(t, s.Pool, "SELECT count(*) FROM notice_stages") != 6 {
		t.Fatal("etapas órfãs ou apagadas cedo")
	}
	n.ID = ids[3]
	if err := s.Pool.QueryRow(ctx, "SELECT expires_at FROM stage_notices WHERE id=$1", n.ID).Scan(&n.ExpiresAt); err != nil {
		t.Fatal(err)
	}
	checkPublished(t, s, n, false, false)
	checkActive(t, s, 1, ids[4])
}

func TestNoticeWaitsForRoute(t *testing.T) {
	s, n, _ := setupNotices(t)
	ctx, cancel := context.WithTimeout(t.Context(), 10*time.Second)
	defer cancel()
	tx, err := s.Pool.Begin(ctx)
	if err != nil {
		t.Fatal(err)
	}
	defer tx.Rollback(t.Context())
	if _, err = tx.Exec(ctx, "UPDATE routes SET version=version+1"); err != nil {
		t.Fatal(err)
	}
	done := make(chan error, 1)
	go func() { _, err := s.Publish(ctx, n); done <- err }()
	for countRows(t, s.Pool, `SELECT count(*) FROM pg_stat_activity
		WHERE $1=ANY(pg_blocking_pids(pid))`, tx.Conn().PgConn().PID()) == 0 {
		if ctx.Err() != nil {
			t.Fatal("a publicação não aguardou a alteração da rota")
		}
		time.Sleep(10 * time.Millisecond)
	}
	if err := tx.Commit(ctx); err != nil {
		t.Fatal(err)
	}
	if err := <-done; !errors.Is(err, ErrNoticeConflict) {
		t.Fatal("gravou sobre a rota alterada", err)
	}
	checkActive(t, s, 2)
}

func TestNoticeExpiryBoundary(t *testing.T) {
	now := time.Date(2026, 12, 14, 10, 0, 0, 0, time.UTC)
	limit := now.Add(7 * 24 * time.Hour)
	if validNoticeExpiry(now, now) || !validNoticeExpiry(now, limit) || validNoticeExpiry(now, limit.Add(time.Second)) {
		t.Fatal("o prazo deve ser futuro e de no máximo sete dias")
	}
}
