package postgres

import (
	"errors"
	"sync"
	"testing"
	"time"
	"uuid"

	"github.com/jackc/pgx/v5"

	"github.com/g-tavares14/rota-da-luz/api/internal/incident"
)

func TestIncidentLifecycle(t *testing.T) {
	pool := testPool(t)
	store := Incidents{Pool: pool}
	ctx := t.Context()
	owner := openAccount(t, pool, "+5511999990001")
	other := openAccount(t, pool, "+5511999990002")
	if _, err := NewProfiles(pool).Save(ctx, owner, storedProfile(t, owner)); err != nil {
		t.Fatal(err)
	}
	id := uuid.NewV7()
	now := time.Now().UTC().Truncate(time.Second)
	var wg sync.WaitGroup
	created := make(chan bool, 4)
	for range 4 {
		wg.Go(func() {
			s, phone, newRow, err := store.Open(ctx, owner, id, now, incident.Reading{})
			if err != nil || s.Status != "open" || s.ContactStatus != "pending" || newRow != (phone != "") {
				t.Errorf("abertura: %v %v", s, err)
			}
			created <- newRow
		})
	}
	wg.Wait()
	close(created)
	n := 0
	for ok := range created {
		if ok {
			n++
		}
	}
	if n != 1 {
		t.Fatalf("%d criadores", n)
	}
	if _, _, _, err := store.Open(ctx, other, id, now, incident.Reading{}); !errors.Is(err, pgx.ErrNoRows) {
		t.Fatal(err)
	}
	if err := store.Contact(ctx, owner, id, "failed"); err != nil {
		t.Fatal(err)
	}
	if s, err := store.Get(ctx, owner, id); err != nil || s.ContactStatus != "failed" {
		t.Fatal(s, err)
	}
	r := incident.Reading{Lat: ptr(-23.0), Lon: ptr(-46.0), Accuracy: ptr(8.0), At: &now, Battery: ptr(45)}
	if err := store.Update(ctx, other, id, r); !errors.Is(err, pgx.ErrNoRows) {
		t.Fatal(err)
	}
	if err := store.Update(ctx, owner, id, r); err != nil {
		t.Fatal(err)
	}
	for _, age := range []time.Duration{0, time.Second} {
		earlier := now.Add(-age)
		r.At = &earlier
		r.Lat = ptr(0.0)
		r.Battery = ptr(9)
		if err := store.Update(ctx, owner, id, r); err != nil {
			t.Fatal(err)
		}
	}
	var ok bool
	if err := pool.QueryRow(ctx, "SELECT ST_Y(position::geometry)=-23 AND ST_X(position::geometry)=-46 AND battery_pct=45 FROM incidents WHERE id=$1", id).Scan(&ok); err != nil || !ok {
		t.Fatal("leitura antiga substituiu a atual", err)
	}
	if _, err := pool.Exec(ctx, "UPDATE incidents SET status='closed',closed_at=now()-interval '25 hours' WHERE id=$1", id); err != nil {
		t.Fatal(err)
	}
	if err := store.Update(ctx, owner, id, r); !errors.Is(err, incident.ErrClosed) {
		t.Fatal(err)
	}
	if s, _, fresh, err := store.Open(ctx, owner, id, now, r); err != nil || fresh || s.Status != "closed" {
		t.Fatal(s, err)
	}
	if _, err := store.DeleteOld(ctx); err != nil {
		t.Fatal(err)
	}
	if err := pool.QueryRow(ctx, "SELECT position IS NULL AND position_at IS NULL AND battery_pct IS NULL AND accuracy_m IS NULL FROM incidents WHERE id=$1", id).Scan(&ok); err != nil || !ok {
		t.Fatal("limpeza", err)
	}
	if _, err := pool.Exec(ctx, "UPDATE incidents SET closed_at=now()-interval '31 days' WHERE id=$1", id); err != nil {
		t.Fatal(err)
	}
	if deleted, err := store.DeleteOld(ctx); err != nil || deleted != 1 {
		t.Fatal(deleted, err)
	}
}
