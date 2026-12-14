package postgres

import (
	"bytes"
	"errors"
	"testing"
	"uuid"

	"github.com/jackc/pgx/v5"

	"github.com/g-tavares14/rota-da-luz/api/internal/certificate"
)

func TestIssueOnceAfterRenderFailure(t *testing.T) {
	db, owner, _, store, _ := certificateFixture(t)
	ctx := t.Context()
	exec := func(q string, args ...any) {
		t.Helper()
		if _, err := db.Exec(ctx, q, args...); err != nil {
			t.Fatal(err)
		}
	}
	req, event, other := uuid.NewV7(), uuid.NewV7(), uuid.NewV7()
	exec("INSERT INTO certificate_requests (id,account_id,route_version,status) VALUES ($1,$2,1,'approved')", req, owner)
	exec("INSERT INTO certificate_events(id,request_id) VALUES ($1,$2),($3,$2)", event, req, other)
	store.fontDir = t.TempDir()
	if err := store.Issue(ctx, req); !errors.Is(err, ErrCertificateConflict) {
		t.Fatalf("emissão sem as nove cidades: %v", err)
	}
	exec(`INSERT INTO stamps (id,account_id,point_id,route_version,provisional,method,recorded_at)
 SELECT gen_random_uuid(),$1,id,1,false,'gps',clock_timestamp() FROM stamp_points`, owner)
	if err := store.Issue(ctx, req); err == nil {
		t.Fatal("erro da fonte não foi propagado")
	}
	var code string
	if err := db.QueryRow(ctx, "SELECT code FROM certificate_requests WHERE status='approved' AND issued_at IS NULL").Scan(&code); err != nil || !certificate.ValidCode(code) {
		t.Fatalf("a reserva deve sobreviver à falha: %v", err)
	}
	if _, _, err := store.CheckCode(ctx, code); !errors.Is(err, pgx.ErrNoRows) {
		t.Fatal("código exposto antes da emissão")
	}
	if _, err := store.CertificatePDF(ctx, owner, event); !errors.Is(err, pgx.ErrNoRows) {
		t.Fatal("PDF exposto antes da emissão")
	}
	store.fontDir = "../../../app/assets/fontes"
	results := make(chan error, 4)
	for range cap(results) {
		go func() { results <- store.Issue(ctx, req) }()
	}
	for range cap(results) {
		if err := <-results; err != nil {
			t.Fatal(err)
		}
	}
	issuer, at, err := store.CheckCode(ctx, code)
	if err != nil || at.IsZero() || issuer != store.issuer {
		t.Fatal("código não ficou disponível ou mudou ao repetir")
	}
	pdf, err := store.CertificatePDF(ctx, owner, event)
	if err != nil || !bytes.HasPrefix(pdf, []byte("%PDF-")) {
		t.Fatal("faltou PDF")
	}
	if _, err := store.CertificatePDF(ctx, uuid.NewV7(), event); !errors.Is(err, pgx.ErrNoRows) {
		t.Fatal("PDF de outra conta")
	}
	exec("UPDATE profiles SET full_name='Outra grafia' WHERE account_id=$1", owner)
	if err := store.Issue(ctx, req); err != nil {
		t.Fatal(err)
	}
	alias, err := store.CertificatePDF(ctx, owner, other)
	if err != nil || !bytes.Equal(alias, pdf) {
		t.Fatal("regerou o PDF ou perdeu a associação do evento")
	}
	exec("DELETE FROM accounts WHERE id=$1", owner)
	if _, _, err := store.CheckCode(ctx, code); !errors.Is(err, pgx.ErrNoRows) {
		t.Fatal("a consulta sobreviveu à exclusão")
	}
}
