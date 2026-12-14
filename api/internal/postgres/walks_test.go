package postgres

import (
	"encoding/json"
	"errors"
	"strings"
	"testing"
	"time"
	"uuid"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/g-tavares14/rota-da-luz/api/internal/incident"
	"github.com/g-tavares14/rota-da-luz/api/internal/route"
	"github.com/g-tavares14/rota-da-luz/api/internal/stamp"
)

func walkSetup(t *testing.T) (*pgxpool.Pool, uuid.UUID, time.Time) {
	t.Helper()
	db := testPool(t)
	in := testImport(false)
	in.Manifest.Slug = route.MainSlug
	mustImport(t, db, in)
	owner := openAccount(t, db, "+5511999990061")
	if _, err := NewProfiles(db).Save(t.Context(), owner, storedProfile(t, owner)); err != nil {
		t.Fatal(err)
	}
	var now time.Time
	if err := db.QueryRow(t.Context(), "SELECT date_trunc('second',now())").Scan(&now); err != nil {
		t.Fatal(err)
	}
	return db, owner, now.UTC()
}

func sample(walk uuid.UUID, at time.Time) stamp.Item {
	return stamp.Item{Type: "position", ID: uuid.NewV7().String(), RecordedAt: at, Position: &stamp.Position{WalkID: walk.String(), Lat: ptr(0.0), Lon: ptr(0.015), Accuracy: 8}}
}

func TestWalkOutbox(t *testing.T) {
	db, owner, now := walkSetup(t)
	ctx := t.Context()
	walk := uuid.NewV7()
	store := Stamps{Pool: db}
	save := func(who uuid.UUID, items ...stamp.Item) []stamp.Result {
		t.Helper()
		results, err := store.Save(ctx, who, items)
		if err != nil {
			t.Fatal(err)
		}
		return results
	}
	other := openAccount(t, db, "+5511999990062")
	first := sample(walk, now.Add(-6*time.Minute))
	if save(other, first)[0].Error != "invalid_item" {
		t.Fatal("perfil incompleto")
	}
	if _, err := db.Exec(ctx, "UPDATE accounts SET profile_complete=true WHERE id=$1", other); err != nil {
		t.Fatal(err)
	}
	ticket := stamp.Item{Type: "stamp", ID: uuid.NewV7().String(), RecordedAt: now, Data: stamp.Evidence{
		Point: "alfa", Version: 1, Method: "gps", Distance: ptr(2.0), Accuracy: ptr(4.0), Provisional: ptr(false)}}
	poor := sample(walk, now)
	poor.Position.Accuracy = 41
	results := save(owner, first, ticket, poor, first, sample(walk, now.Add(-10*time.Minute)), sample(walk, now.Add(time.Hour)))
	if results[0].Status != "accepted" || results[1].Status != "accepted" || results[2].Error != "invalid_item" ||
		results[3].Status != "duplicate" || results[4].Error != "invalid_recorded_at" || results[5].Error != "invalid_recorded_at" {
		t.Fatal(results)
	}
	if save(other, first)[0].Status != "rejected" {
		t.Fatal("id de outra conta")
	}
	if save(owner, sample(walk, now.Add(-2*time.Minute)))[0].Error != "invalid_recorded_at" {
		t.Fatal("intervalo curto")
	}
	last := sample(walk, now.Add(-time.Minute))
	last.Position.Lat = ptr(0.002)
	if save(owner, last)[0].Status != "accepted" {
		t.Fatal("intervalo de cinco minutos")
	}
	if save(owner, sample(walk, now.Add(-3*time.Minute)))[0].Error != "invalid_recorded_at" {
		t.Fatal("leitura anterior indevida")
	}
	first.RecordedAt = now
	if save(owner, first)[0].Status != "duplicate" {
		t.Fatal("repetição com horário alterado")
	}
	if countRows(t, db, "SELECT count(*) FROM walk_positions") != 1 || countRows(t, db, "SELECT count(*) FROM walk_positions WHERE ST_Y(position::geometry)=0.002") != 1 {
		t.Fatal("não preservou só a última leitura")
	}
	if _, err := db.Exec(ctx, "UPDATE routes SET provisional=true"); err != nil {
		t.Fatal(err)
	}
	if save(owner, sample(uuid.NewV7(), now))[0].Error != "invalid_item" {
		t.Fatal("rota provisória")
	}
	if _, err := db.Exec(ctx, "DELETE FROM accounts WHERE id=$1", owner); err != nil {
		t.Fatal(err)
	}
	if countRows(t, db, "SELECT count(*) FROM walk_positions") != 0 || countRows(t, db, "SELECT count(*) FROM walk_receipts") != 0 {
		t.Fatal("exclusão incompleta")
	}
}

func TestWalkVisibility(t *testing.T) {
	db, owner, now := walkSetup(t)
	ctx := t.Context()
	walk, assigned, other := uuid.NewV7(), uuid.NewV4(), uuid.NewV4()
	store := Stamps{Pool: db}
	panel, incidents := Panel{Pool: db}, Incidents{Pool: db}
	if _, err := db.Exec(ctx, `INSERT INTO panel_users(id,name,email,phone,password_hash)
 VALUES ($1,'Teste','teste@example.org','+5511999990099','teste')`, assigned); err != nil {
		t.Fatal(err)
	}
	open := func(account uuid.UUID, link *uuid.UUID) uuid.UUID {
		t.Helper()
		id := uuid.NewV7()
		if _, _, _, err := incidents.Open(ctx, account, id, now, incident.Reading{WalkID: link}); err != nil {
			t.Fatal(err)
		}
		return id
	}
	visible := func(id, user uuid.UUID, want bool) {
		t.Helper()
		raw, err := panel.ActiveIncident(ctx, id, user)
		var data struct {
			GPS  *float64 `json:"lat"`
			Walk *struct {
				Lon float64 `json:"lon"`
				Age int     `json:"age_s"`
			} `json:"walk_position"`
		}
		if err != nil || json.Unmarshal(raw, &data) != nil || strings.Contains(string(raw), walk.String()) ||
			data.GPS != nil || (data.Walk != nil) != want {
			t.Fatal("visibilidade da leitura ou origem indevida", err)
		}
		if want && (data.Walk.Lon != 0.015 || data.Walk.Age < 0 || data.Walk.Age > 600) {
			t.Fatal("coordenada ou idade incorreta")
		}
	}
	id := open(owner, &walk)
	if results, err := store.Save(ctx, owner, []stamp.Item{sample(walk, now.Add(-time.Minute))}); err != nil || results[0].Status != "accepted" {
		t.Fatal(err, results)
	}
	visible(id, assigned, false)
	if err := panel.AcknowledgeIncident(ctx, id, assigned); err != nil {
		t.Fatal(err)
	}
	visible(id, assigned, true)
	if _, err := db.Exec(ctx, "UPDATE routes SET provisional=true"); err != nil {
		t.Fatal(err)
	}
	visible(id, assigned, false)
	if _, err := db.Exec(ctx, "UPDATE routes SET provisional=false"); err != nil {
		t.Fatal(err)
	}
	visible(id, other, false)
	list, err := panel.ActiveIncidents(ctx)
	if err != nil || strings.Contains(string(list), "walk") {
		t.Fatal("posição na lista de alertas", err)
	}
	unrelated := uuid.NewV7()
	different := openAccount(t, db, "+5511999990063")
	for _, i := range []uuid.UUID{open(owner, nil), open(owner, &unrelated), open(different, &walk)} {
		if _, _, created, err := incidents.Open(ctx, owner, i, now, incident.Reading{WalkID: &walk}); created || err != nil && !errors.Is(err, pgx.ErrNoRows) {
			t.Fatal("repetição do SOS", err)
		}
		if err := panel.AcknowledgeIncident(ctx, i, assigned); err != nil {
			t.Fatal(err)
		}
		visible(i, assigned, false)
	}
	if _, err := db.Exec(ctx, "UPDATE walk_positions SET recorded_at=now()-interval '10 minutes'"); err != nil {
		t.Fatal(err)
	}
	visible(id, assigned, false)
	if _, err := db.Exec(ctx, "UPDATE walk_positions SET recorded_at=now()-interval '1 minute'"); err != nil {
		t.Fatal(err)
	}
	if err := store.EndWalk(ctx, different, walk); err != nil {
		t.Fatal(err)
	}
	visible(id, assigned, true)
	for range 2 {
		if err := store.EndWalk(ctx, owner, walk); err != nil {
			t.Fatal(err)
		}
	}
	visible(id, assigned, false)
	if countRows(t, db, "SELECT count(*) FROM walk_positions") != 1 {
		t.Fatal("esperava limpeza horária")
	}
	if _, err := (Walks{Pool: db}).DeleteOld(ctx); err != nil {
		t.Fatal(err)
	}
	if countRows(t, db, "SELECT count(*) FROM walk_positions") != 0 || countRows(t, db, "SELECT count(*) FROM incidents WHERE id=$1 AND walk_id IS NOT NULL", id) != 0 {
		t.Fatal("a limpeza não removeu a leitura e o vínculo")
	}
	if r, err := store.Save(ctx, owner, []stamp.Item{sample(walk, now)}); err != nil || r[0].Error != "walk_closed" {
		t.Fatal("lote após o fim", err, r)
	}
	if err := panel.CloseIncident(ctx, id, assigned, "Resolvido"); err != nil {
		t.Fatal(err)
	}
	if _, err := panel.ActiveIncident(ctx, id, assigned); !errors.Is(err, pgx.ErrNoRows) {
		t.Fatal("encerramento não bloqueou o acesso", err)
	}
}

func TestWalkExpiryAndStop(t *testing.T) {
	db, owner, now := walkSetup(t)
	ctx := t.Context()
	store, cleanup := Stamps{Pool: db}, Walks{Pool: db}
	stopped, walk := uuid.NewV7(), uuid.NewV7()
	if err := store.EndWalk(ctx, owner, stopped); err != nil {
		t.Fatal(err)
	}
	if r, err := store.Save(ctx, owner, []stamp.Item{sample(stopped, now), sample(walk, now)}); err != nil || r[0].Error != "walk_closed" || r[1].Status != "accepted" {
		t.Fatal(err, r)
	}
	if n, err := cleanup.DeleteOld(ctx); err != nil || n != 0 {
		t.Fatal("limpeza precoce", err, n)
	}
	if _, err := db.Exec(ctx, `UPDATE walk_positions SET recorded_at=now()-interval '10 minutes';
 UPDATE walk_receipts SET expires_at=now();
 UPDATE walk_ends SET ended_at=now()-interval '10 minutes'`); err != nil {
		t.Fatal(err)
	}
	if n, err := cleanup.DeleteOld(ctx); err != nil || n != 3 {
		t.Fatal("expiração das chaves e leitura", err, n)
	}
	if r, err := store.Save(ctx, owner, []stamp.Item{sample(stopped, now.Add(-10*time.Minute))}); err != nil || r[0].Error != "invalid_recorded_at" {
		t.Fatal("leitura ressuscitou", err, r)
	}
}

func TestWalkConcurrentRetry(t *testing.T) {
	db, owner, now := walkSetup(t)
	store := Stamps{Pool: db}
	ctx := t.Context()
	item := sample(uuid.NewV7(), now)
	done := make(chan string, 2)
	for range 2 {
		go func() {
			r, err := store.Save(ctx, owner, []stamp.Item{item})
			if err != nil {
				done <- err.Error()
				return
			}
			done <- r[0].Status
		}()
	}
	outcomes := map[string]int{}
	for range 2 {
		outcomes[<-done]++
	}
	if outcomes["accepted"] != 1 || outcomes["duplicate"] != 1 {
		t.Fatal(outcomes)
	}
}

func TestWalkBatchRollback(t *testing.T) {
	db, owner, now := walkSetup(t)
	ticket := stamp.Item{Type: "stamp", ID: uuid.NewV7().String(), RecordedAt: now, Data: stamp.Evidence{
		Point: "alfa", Version: 1, Method: "gps", Distance: ptr(2.0), Accuracy: ptr(4.0), Provisional: ptr(false)}}
	ctx := t.Context()
	if _, err := db.Exec(ctx, "ALTER TABLE walk_positions ADD CHECK (accuracy_m<1)"); err != nil {
		t.Fatal(err)
	}
	_, err := (Stamps{Pool: db}).Save(ctx, owner, []stamp.Item{ticket, sample(uuid.NewV7(), now)})
	if err == nil || countRows(t, db, "SELECT count(*) FROM stamps") != 0 || countRows(t, db, "SELECT count(*) FROM walk_receipts") != 0 {
		t.Fatal("lote parcialmente confirmado")
	}
}
