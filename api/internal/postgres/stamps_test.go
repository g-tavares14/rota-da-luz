package postgres

import (
	"testing"
	"time"
	"uuid"

	"github.com/g-tavares14/rota-da-luz/api/internal/route"
	"github.com/g-tavares14/rota-da-luz/api/internal/stamp"
)

func TestStampBatch(t *testing.T) {
	pool := testPool(t)
	in := testImport(false)
	in.Manifest.Slug = route.MainSlug
	mustImport(t, pool, in)
	owner := openAccount(t, pool, "+5511999990001")
	other := openAccount(t, pool, "+5511999990002")
	store := Stamps{Pool: pool}
	now := time.Now().UTC().Truncate(time.Second)
	item := func(point string, offset time.Duration) stamp.Item {
		return stamp.Item{ID: uuid.NewV7().String(), Type: "stamp", RecordedAt: now.Add(offset), Data: stamp.Evidence{Point: point, Version: 1, Method: "gps", Distance: ptr(1.0), Accuracy: ptr(4.0), Provisional: ptr(false)}}
	}
	first := item("gama", -time.Minute)
	second := item("alfa", 0)
	save := func(account uuid.UUID, items ...stamp.Item) []stamp.Result {
		t.Helper()
		results, err := store.Save(t.Context(), account, items)
		if err != nil {
			t.Fatal(err)
		}
		return results
	}
	results := save(owner, first, first, item("gama", 0), item("sem-ponto", 0), item("alfa", time.Hour))
	if results[0].Status != "accepted" || results[1].Status != "duplicate" || results[2].Status != "duplicate" || results[3].Error != "invalid_point" || results[4].Error != "invalid_recorded_at" {
		t.Fatal(results)
	}
	if save(other, first)[0].Status != "rejected" || save(owner, first)[0].Status != "duplicate" {
		t.Fatal("idempotência")
	}
	if save(owner, second)[0].Status != "accepted" {
		t.Fatal("suspeita não pode recusar carimbo")
	}
	review := func(want bool) {
		t.Helper()
		var got bool
		if err := pool.QueryRow(t.Context(), "SELECT needs_review FROM stamps WHERE id=$1", second.ID).Scan(&got); err != nil || got != want {
			t.Fatalf("revisão %v: %v", got, err)
		}
	}
	review(true)
	// Um pedido manual exige revisão mesmo sem outros sinais.
	middle := item("beta", -time.Hour)
	middle.Data.Method = "manual"
	middle.Data.Code = "123456"
	if save(owner, middle)[0].Status != "accepted" {
		t.Fatal("manual")
	}
	var manual bool
	if err := pool.QueryRow(t.Context(), "SELECT needs_review FROM stamps WHERE id=$1", middle.ID).Scan(&manual); err != nil || !manual {
		t.Fatal("faltou revisão manual", err)
	}
	test := item("alfa", 0)
	test.Data.Provisional = ptr(true)
	if save(owner, test)[0].Status != "accepted" {
		t.Fatal("misturou teste com oficial")
	}
	far := item("beta", 0)
	far.Data.Distance = ptr(501.0)
	if save(other, far)[0].Error != "outside_radius" {
		t.Fatal("fora do raio")
	}
}

// As duas tentativas representam aparelhos distintos da mesma conta.
func TestStampConcurrentAndLate(t *testing.T) {
	pool := testPool(t)
	in := testImport(false)
	in.Manifest.Slug = route.MainSlug
	mustImport(t, pool, in)
	owner := openAccount(t, pool, "+5511999990001")
	store := Stamps{Pool: pool}
	now := time.Now().UTC().Truncate(time.Second)
	item := func(point string, at time.Time) stamp.Item {
		return stamp.Item{ID: uuid.NewV7().String(), Type: "stamp", RecordedAt: at, Data: stamp.Evidence{Point: point, Version: 1, Method: "gps", Distance: ptr(1.0), Accuracy: ptr(4.0), Provisional: ptr(false)}}
	}
	start := make(chan struct{})
	statuses := make(chan string, 2)
	for range 2 {
		go func() {
			<-start
			results, err := store.Save(t.Context(), owner, []stamp.Item{item("alfa", now)})
			if err != nil {
				statuses <- err.Error()
				return
			}
			statuses <- results[0].Status
		}()
	}
	close(start)
	counts := map[string]int{}
	for range 2 {
		counts[<-statuses]++
	}
	if counts["accepted"] != 1 || counts["duplicate"] != 1 {
		t.Fatal(counts)
	}
	check := func(want bool) {
		t.Helper()
		var review bool
		err := pool.QueryRow(t.Context(), "SELECT needs_review FROM stamps WHERE account_id=$1 AND recorded_at=$2", owner, now).Scan(&review)
		if err != nil || review != want {
			t.Fatalf("revisão após sincronização = %v, esperava %v, erro %v", review, want, err)
		}
	}
	check(false)
	// A passagem anterior chega por último e muda a avaliação do carimbo já salvo.
	results, err := store.Save(t.Context(), owner, []stamp.Item{item("gama", now.Add(-time.Minute))})
	if err != nil || results[0].Status != "accepted" {
		t.Fatalf("lote atrasado %v, erro %v", results, err)
	}
	check(true)
}
