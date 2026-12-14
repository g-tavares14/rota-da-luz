package postgres

import (
	"errors"
	"testing"
	"time"
	"uuid"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/g-tavares14/rota-da-luz/api/internal/certificate"
	"github.com/g-tavares14/rota-da-luz/api/internal/stamp"
)

func certificateFixture(t *testing.T) (*pgxpool.Pool, uuid.UUID, uuid.UUID, *Certificates, []stamp.Item) {
	t.Helper()
	db := testPool(t)
	owner := openAccount(t, db, "+5512999990001")
	ctx := t.Context()
	if _, err := NewProfiles(db).Save(ctx, owner, storedProfile(t, owner)); err != nil {
		t.Fatal(err)
	}
	staff := uuid.NewV4()
	if _, err := db.Exec(ctx, `INSERT INTO panel_users(id,name,email,phone,password_hash,certificate_reviewer) VALUES($1,'Equipe','teste@example.invalid','+5512999990002','teste',true)`, staff); err != nil {
		t.Fatal(err)
	}
	if _, err := db.Exec(ctx, `INSERT INTO routes(slug,name,geog,length_m,off_route_m,provisional,source_file,source_sha256)
 VALUES ('rota-da-luz','Teste',ST_GeogFromText('LINESTRING Z(0 0 1,0 0.01 2)'),1100,80,false,'teste.gpx',repeat('a',64))`); err != nil {
		t.Fatal(err)
	}
	points := certificate.Points()
	if _, err := db.Exec(ctx, `INSERT INTO stamp_points(id,route_id,slug,town,name,geog,radius_m,route_m,is_final,provisional)
 SELECT gen_random_uuid(),r.id,s,s,s,ST_GeogFromText('POINT(0 0)'),100,n*50,s='aparecida',false
 FROM routes r,unnest($1::text[]) WITH ORDINALITY AS points(s,n)`, points[:]); err != nil {
		t.Fatal(err)
	}
	stamps := make([]stamp.Item, len(points))
	for n, p := range points {
		stamps[n] = stamp.Item{ID: uuid.NewV7().String(), Type: "stamp", RecordedAt: time.Now().UTC().Add(time.Duration(n-9) * time.Hour), Data: stamp.Evidence{Method: "gps", Version: 1, Provisional: ptr(false), Point: p, Distance: ptr(8.0), Accuracy: ptr(4.0)}}
	}
	return db, owner, staff, NewCertificates(db, "Emissor de teste", "https://teste.invalid", "../../../app/assets/fontes"), stamps
}

func newRequest() stamp.Item {
	return stamp.Item{ID: uuid.NewV7().String(), Type: stamp.CertificateRequest, RecordedAt: time.Now().UTC(), Data: stamp.Evidence{Route: "rota-da-luz", Version: 1}}
}

func TestCertificateOutbox(t *testing.T) {
	db, owner, staff, c, items := certificateFixture(t)
	store := Stamps{Pool: db, Certificates: c}
	ctx := t.Context()
	other := openAccount(t, db, "+5512999990003")
	save := func(account uuid.UUID, batch ...stamp.Item) []stamp.Result {
		t.Helper()
		results, err := store.Save(ctx, account, batch)
		if err != nil {
			t.Fatal(err)
		}
		return results
	}
	req, alias, old := newRequest(), newRequest(), newRequest()
	old.RecordedAt = old.RecordedAt.Add(-31 * 24 * time.Hour)
	if got := save(other, req); got[0].Error != "invalid_item" {
		t.Fatal("conta sem perfil", got)
	}
	if _, err := NewProfiles(db).Save(ctx, other, storedProfile(t, other)); err != nil {
		t.Fatal(err)
	}
	got := save(owner, old, req, req, alias)
	if got[0].Error != "invalid_recorded_at" || got[1].Status != "accepted" || got[2].Status != "duplicate" || got[3].Status != "duplicate" {
		t.Fatal(got)
	}
	if got := save(other, alias); got[0].Error != "invalid_item" {
		t.Fatal("evento de outra conta", got)
	}
	event, _ := uuid.Parse(req.ID)
	second, _ := uuid.Parse(alias.ID)
	if _, err := c.Status(ctx, other, event); !errors.Is(err, pgx.ErrNoRows) {
		t.Fatal(err)
	}
	if _, err := c.Status(ctx, owner, uuid.NewV7()); !errors.Is(err, pgx.ErrNoRows) {
		t.Fatal(err)
	}
	if status, err := c.Status(ctx, owner, event); err != nil || status != "in_review" {
		t.Fatal(status, err)
	}
	last := items[8]
	last.ID = uuid.NewV7().String()
	last.Data.Provisional = ptr(true)
	save(owner, append(items[:8:8], last)...)
	queue, err := c.List(ctx, staff)
	if err != nil || len(queue) != 1 || queue[0].CanApprove || queue[0].Cities[8].Status != "missing" || len(queue[0].Reasons) != 1 {
		t.Fatal(queue, err)
	}
	id, _ := uuid.Parse(queue[0].ID)
	if err := c.Decide(ctx, id, staff, "approved", "teste"); !errors.Is(err, ErrCertificateConflict) {
		t.Fatal("dispensou chegada", err)
	}
	save(owner, items[8])
	if status, err := c.Status(ctx, owner, second); err != nil || status != "issued" {
		t.Fatal(status, err)
	}
	if status, err := c.Status(ctx, owner, event); err != nil || status != "issued" {
		t.Fatal(status, err)
	}
	if err := c.Decide(ctx, id, staff, "rejected", "teste"); !errors.Is(err, ErrCertificateConflict) {
		t.Fatal("sobrescreveu decisão", err)
	}
	if _, err := db.Exec(ctx, "DELETE FROM accounts WHERE id=$1", owner); err != nil {
		t.Fatal(err)
	}
	var left int
	if err := db.QueryRow(ctx, "SELECT (SELECT count(*) FROM certificate_events)+(SELECT count(*) FROM certificate_requests)").Scan(&left); err != nil || left != 0 {
		t.Fatal("pedido sem titular", left, err)
	}
}

func TestCertificateConcurrentDecisions(t *testing.T) {
	db, owner, staff, c, items := certificateFixture(t)
	ctx := t.Context()
	store := Stamps{Pool: db, Certificates: c}
	items[0].Data.Method = "manual"
	items[0].Data.Code = "123456"
	items = append(items, newRequest())
	if _, err := store.Save(ctx, owner, items); err != nil {
		t.Fatal(err)
	}
	queue, err := c.List(ctx, staff)
	if err != nil || len(queue) != 1 || queue[0].CanApprove || queue[0].Cities[0].Status != "pending" {
		t.Fatal(queue, err)
	}
	stampID, _ := uuid.Parse(items[0].ID)
	if err := (Panel{Pool: db}).Decide(ctx, stampID, staff, "approved", "Confere"); err != nil {
		t.Fatal(err)
	}
	if _, err := store.Save(ctx, owner, items); err != nil {
		t.Fatal(err)
	}
	queue, err = c.List(ctx, staff)
	if err != nil || len(queue) != 1 || !queue[0].CanApprove || queue[0].Status != "in_review" {
		t.Fatal(queue, err)
	}
	id, _ := uuid.Parse(queue[0].ID)
	start := make(chan struct{})
	replies := make(chan error, 2)
	for range 2 {
		go func() { <-start; replies <- c.Decide(ctx, id, staff, "approved", "Decisão manual do ensaio") }()
	}
	close(start)
	a, b := <-replies, <-replies
	if a != nil {
		a, b = b, a
	}
	if a != nil || !errors.Is(b, ErrCertificateConflict) {
		t.Fatal(a, b)
	}
	var ok bool
	if err := db.QueryRow(ctx, `SELECT status='issued' AND reviewer_id=$1 AND reason='Decisão manual do ensaio' AND reviewed_at IS NOT NULL AND pdf IS NOT NULL
 FROM certificate_requests WHERE id=$2`, staff, id).Scan(&ok); err != nil || !ok {
		t.Fatal(ok, err)
	}
}

func TestCertificateConcurrentRequests(t *testing.T) {
	db, owner, staff, c, items := certificateFixture(t)
	ctx := t.Context()
	store := Stamps{Pool: db, Certificates: c}
	start := make(chan struct{})
	replies := make(chan string, 2)
	for range 2 {
		go func() {
			<-start
			result, err := store.Save(ctx, owner, []stamp.Item{newRequest()})
			if err != nil {
				replies <- err.Error()
				return
			}
			replies <- result[0].Status
		}()
	}
	close(start)
	counts := map[string]int{}
	for range 2 {
		counts[<-replies]++
	}
	if counts["accepted"] != 1 || counts["duplicate"] != 1 {
		t.Fatal(counts)
	}
	queue, err := c.List(ctx, staff)
	if err != nil || len(queue) != 1 {
		t.Fatal(queue, err)
	}
	id, _ := uuid.Parse(queue[0].ID)
	if err := c.Decide(ctx, id, staff, "rejected", "Conferência manual"); err != nil {
		t.Fatal(err)
	}
	if _, err := store.Save(ctx, owner, items); err != nil {
		t.Fatal(err)
	}
	queue, err = c.List(ctx, staff)
	if err != nil || len(queue) != 1 || queue[0].Status != "rejected" || queue[0].CanApprove {
		t.Fatal(queue, err)
	}
}
