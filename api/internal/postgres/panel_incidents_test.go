package postgres

import (
	"encoding/json"
	"errors"
	"strings"
	"testing"
	"time"
	"uuid"

	"github.com/jackc/pgx/v5"

	"github.com/g-tavares14/rota-da-luz/api/internal/incident"
)

func TestPanelIncidentPrivacy(t *testing.T) {
	pool := testPool(t)
	ctx := t.Context()
	owner := openAccount(t, pool, "+5511999990023")
	panel, store := Panel{Pool: pool}, Incidents{Pool: pool}
	first, second := uuid.NewV7(), uuid.NewV7()
	now := time.Now().UTC().Truncate(time.Second)
	if _, _, _, err := store.Open(ctx, owner, first, now, incident.Reading{}); err != nil {
		t.Fatal(err)
	}
	raw, err := panel.ActiveIncident(ctx, first, uuid.UUID{})
	if err != nil || !strings.Contains(string(raw), `"name":null`) || !strings.Contains(string(raw), `"lat":null`) {
		t.Fatal("SOS sem cadastro ou GPS", err)
	}
	if _, err = NewProfiles(pool).Save(ctx, owner, storedProfile(t, owner)); err != nil {
		t.Fatal(err)
	}
	pos := incident.Reading{Lat: ptr(-22.9), Lon: ptr(-45.9), Accuracy: ptr(5.0), At: &now, Battery: ptr(0)}
	if _, _, _, err = store.Open(ctx, owner, second, now, pos); err != nil {
		t.Fatal(err)
	}
	list, err := panel.ActiveIncidents(ctx)
	if err != nil {
		t.Fatal(err)
	}
	var rows []map[string]any
	if json.Unmarshal(list, &rows) != nil || len(rows) != 2 || len(rows[0]) != 4 || rows[0]["id"] != first.String() || rows[1]["id"] != second.String() {
		t.Fatal("ordem ou quantidade de campos da lista")
	}
	for _, word := range []string{"Ana Paula", "Marcos", "5511", "position", "accuracy", "battery", "cpf", "contact", "account_id", "-22.9"} {
		if strings.Contains(string(list), word) {
			t.Fatalf("lista expôs %q", word)
		}
	}
	detail, err := panel.ActiveIncident(ctx, second, uuid.UUID{})
	if err != nil {
		t.Fatal(err)
	}
	var data map[string]any
	if json.Unmarshal(detail, &data) != nil || data["name"] != "Ana Paula Ribeiro" || data["phone"] != "+5511999990023" || data["emergency_phone"] != "+5512998765432" || data["battery_pct"] != float64(0) || data["lat"] != -22.9 || data["contact_status"] != "pending" || strings.Contains(string(detail), "cpf") {
		t.Fatal("campos do atendimento incorretos")
	}
}

func TestOnlyOneAttendantWins(t *testing.T) {
	pool := testPool(t)
	ctx := t.Context()
	owner := openAccount(t, pool, "+5511999990024")
	panel, store := Panel{Pool: pool}, Incidents{Pool: pool}
	id, first, second := uuid.NewV7(), uuid.NewV4(), uuid.NewV4()
	if _, err := pool.Exec(ctx, `INSERT INTO panel_users(id,name,email,phone,password_hash) VALUES
 ($1,'Equipe A','a@example.org','+5511999990088','teste'), ($2,'Equipe B','b@example.org','+5511999990089','teste')`, first, second); err != nil {
		t.Fatal(err)
	}
	if _, _, _, err := store.Open(ctx, owner, id, time.Now(), incident.Reading{}); err != nil {
		t.Fatal(err)
	}
	if err := panel.CloseIncident(ctx, id, first, "antes"); !errors.Is(err, pgx.ErrNoRows) {
		t.Fatal("encerramento antes do aceite", err)
	}
	results := make(chan error, 2)
	for _, user := range []uuid.UUID{first, second} {
		go func() { results <- panel.AcknowledgeIncident(ctx, id, user) }()
	}
	var accepted, conflicts int
	for range 2 {
		switch err := <-results; {
		case err == nil:
			accepted++
		case errors.Is(err, pgx.ErrNoRows):
			conflicts++
		default:
			t.Fatal(err)
		}
	}
	if accepted != 1 || conflicts != 1 {
		t.Fatal("aceite não foi atômico")
	}
	if err := panel.CloseIncident(ctx, id, second, "Resolvido"); err != nil {
		t.Fatal(err)
	}
	if err := panel.CloseIncident(ctx, id, first, "Outra resposta"); !errors.Is(err, pgx.ErrNoRows) {
		t.Fatal("motivo sobrescrito", err)
	}
	var ok bool
	if err := pool.QueryRow(ctx, `SELECT acknowledged_by IS NOT NULL AND acknowledged_at<=closed_at AND closed_by=$2 AND close_reason='Resolvido' FROM incidents WHERE id=$1`, id, second).Scan(&ok); err != nil || !ok {
		t.Fatal("auditoria incompleta", err)
	}
	if _, err := panel.ActiveIncident(ctx, id, uuid.UUID{}); !errors.Is(err, pgx.ErrNoRows) {
		t.Fatal("detalhe encerrado ainda visível", err)
	}
	if raw, err := panel.ActiveIncidents(ctx); err != nil || string(raw) != "[]" {
		t.Fatal("lista de ativos", err)
	}
	if err := store.Update(ctx, owner, id, incident.Reading{}); !errors.Is(err, incident.ErrClosed) {
		t.Fatal("posição após encerramento", err)
	}
}
