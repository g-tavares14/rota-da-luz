package postgres

import (
	"context"
	"errors"
	"uuid"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/g-tavares14/rota-da-luz/api/internal/certificate"
)

// Certificates reúne os pedidos do laboratório local. Nunca criar em produção.
type Certificates struct {
	db                       *pgxpool.Pool
	issuer, baseURL, fontDir string
}

// NewCertificates recebe os parâmetros já validados ao subir a API.
func NewCertificates(db *pgxpool.Pool, issuer, baseURL, fontDir string) *Certificates {
	return &Certificates{db: db, issuer: issuer, baseURL: baseURL, fontDir: fontDir}
}

// ErrCertificateForbidden é a ausência da permissão específica no painel.
var ErrCertificateForbidden = errors.New("sem permissão para conferir certificados")

// ErrCertificateConflict sinaliza evidência insuficiente ou decisão já tomada.
var ErrCertificateConflict = errors.New("recarregue o pedido de certificado")

// A trava da conta protege o pedido único; o PK dos eventos protege UUIDs
// concorrentes em contas diferentes. Todos os aliases próprios permitem
// consultar o mesmo pedido, inclusive após perder a confirmação do lote.
const insertCertificateRequests = `
WITH incoming AS (
 SELECT n,(j->>'id')::uuid id,(j->>'recorded_at')::timestamptz at_time,
 (j->'data'->>'version')::integer version
 FROM jsonb_array_elements($2::jsonb) WITH ORDINALITY AS batch(j,n)
), target AS (
 SELECT coalesce(c.id,$4::uuid) id, a.profile_complete AS complete
 FROM accounts a JOIN profiles f ON f.account_id=a.id
 LEFT JOIN certificate_requests c ON c.account_id=a.id WHERE a.id=$1
), checked AS (
 SELECT i.*,t.id request_id, CASE
 WHEN prev.request_id=t.id THEN 'duplicate'
 WHEN prev.request_id IS NOT NULL OR t.complete IS NOT TRUE THEN 'invalid_item'
 WHEN at_time < $3::timestamptz - interval '30 days' OR at_time > $3::timestamptz + interval '10 minutes' THEN 'invalid_recorded_at'
 END reason
 FROM incoming i LEFT JOIN target t ON true LEFT JOIN certificate_events prev ON prev.id=i.id
), saved AS (
 INSERT INTO certificate_events(id,request_id)
 SELECT id,request_id FROM checked WHERE reason IS NULL ORDER BY id
 ON CONFLICT DO NOTHING RETURNING id
), opened AS (
 INSERT INTO certificate_requests(id,account_id,route_version)
 SELECT c.request_id,$1,c.version FROM checked c JOIN saved USING (id)
 WHERE c.reason IS NULL ORDER BY n LIMIT 1
 ON CONFLICT (account_id) DO NOTHING RETURNING id
)
SELECT n,coalesce(reason,CASE WHEN s.id IS NULL THEN 'invalid_item'
 WHEN EXISTS (SELECT 1 FROM opened) AND n=min(n) FILTER (WHERE reason IS NULL AND s.id IS NOT NULL) OVER () THEN 'accepted'
 ELSE 'duplicate' END)
FROM checked c LEFT JOIN saved s USING (id) ORDER BY n`

// CertificateReview é o recorte mínimo para o revisor. Os motivos vêm
// da triagem, nunca do texto livre informado por outro usuário.
type CertificateReview struct {
	ID         string            `json:"id"`
	Name       string            `json:"name"`
	Mode       string            `json:"mode"`
	Status     string            `json:"status"`
	Cities     []CertificateCity `json:"cities"`
	Reasons    []string          `json:"reasons"`
	CanApprove bool              `json:"can_approve"`
}

// CertificateCity mostra a situação de um dos nove pontos do itinerário.
type CertificateCity struct {
	City   string `json:"city"`
	Status string `json:"status"`
}

type certificateRow struct {
	CertificateReview
	account  uuid.UUID
	manual   bool
	reviewed bool
	eligible bool
}

// Seleção única para a fila e para a revalidação na transação. A consulta
// ignora todo registro provisório, mesmo se o carimbo foi aprovado à mão.
const certificateEvidence = `
 SELECT c.id::text, c.account_id,c.status,c.manual_review,c.reviewer_id IS NOT NULL,f.full_name,f.travel_mode,
 coalesce((SELECT jsonb_agg(jsonb_build_object(
    'PointSlug',p.slug,'IsFinal',p.is_final,'Method',s.method,
    'NeedsReview',s.needs_review,'Decision',coalesce(d.decision,'')))
   FROM stamps s JOIN stamp_points p ON p.id=s.point_id
   JOIN routes r ON r.id=p.route_id LEFT JOIN stamp_reviews d ON d.stamp_id=s.id
   WHERE s.account_id=c.account_id AND r.slug='rota-da-luz'
     AND NOT r.provisional AND NOT p.provisional AND NOT s.provisional),'[]')
 FROM certificate_requests c JOIN profiles f ON f.account_id=c.account_id `

func scanCertificate(row pgx.Row) (certificateRow, error) {
	var r certificateRow
	var passages []certificate.Passage
	err := row.Scan(&r.ID, &r.account, &r.Status, &r.manual, &r.reviewed, &r.Name, &r.Mode, &passages)
	if err != nil {
		return r, err
	}
	for i, p := range passages {
		passages[i].RouteSlug = "rota-da-luz"
		passages[i].AccountID = r.account
		if p.Method == "manual" || p.NeedsReview || p.Decision != "" {
			r.manual = true
		}
	}
	problems := certificate.Evaluate(r.account, passages)
	r.eligible = len(problems) == 0
	r.CanApprove = r.eligible && r.Status == "in_review"
	r.Reasons = []string{}
	states := map[string]string{}
	for _, p := range problems {
		states[p.Point] = "pending"
		switch p.Reason {
		case "falta o carimbo oficial":
			states[p.Point] = "missing"
		case "carimbo recusado pela associação":
			states[p.Point] = "rejected"
		}
		r.Reasons = append(r.Reasons, p.Point+": "+p.Reason)
	}
	for _, point := range certificate.Points() {
		status := states[point]
		if status == "" {
			status = "approved"
		}
		r.Cities = append(r.Cities, CertificateCity{City: point, Status: status})
	}
	if r.CanApprove {
		r.Reasons = append(r.Reasons, "Passagens conferidas. A liberação do certificado exige decisão da associação.")
	}
	return r, nil
}

// Conta travada por Save. Uma pendência de sincronização pode desaparecer
// sozinha. Uma suspeita, mesmo resolvida, exige decisão sobre o certificado.
func refreshCertificate(ctx context.Context, tx pgx.Tx, account uuid.UUID) (string, error) {
	row, err := scanCertificate(tx.QueryRow(ctx, certificateEvidence+` WHERE c.account_id=$1 AND c.status IN ('received','in_review','approved') AND c.reviewer_id IS NULL FOR UPDATE OF c`, account))
	if errors.Is(err, pgx.ErrNoRows) {
		return "", nil
	}
	if err != nil {
		return "", err
	}
	status := "in_review"
	if row.eligible && !row.manual {
		status = "approved"
	}
	_, err = tx.Exec(ctx, "UPDATE certificate_requests SET status=$2,manual_review=$3 WHERE id=$1", row.ID, status, row.manual)
	if status == "approved" {
		return row.ID, err
	}
	return "", err
}

func certificateReady(ctx context.Context, tx pgx.Tx, id uuid.UUID) error {
	row, err := scanCertificate(tx.QueryRow(ctx, certificateEvidence+" WHERE c.id=$1", id))
	if err != nil {
		return err
	}
	if row.Status != "approved" || !row.eligible || (row.manual && !row.reviewed) {
		return ErrCertificateConflict
	}
	return nil
}

// Status só procura eventos da própria conta. Uma falha na montagem do
// PDF não desfaz a aprovação: a próxima consulta pode tentar de novo.
func (c *Certificates) Status(ctx context.Context, account, event uuid.UUID) (string, error) {
	var id uuid.UUID
	var status string
	err := c.db.QueryRow(ctx, `SELECT c.id,c.status FROM certificate_requests c JOIN certificate_events e ON e.request_id=c.id
 WHERE c.account_id=$1 AND e.id=$2`, account, event).Scan(&id, &status)
	if err == nil && status == "approved" && c.Issue(ctx, id) == nil {
		return "issued", nil
	}
	return status, err
}

func reviewer(ctx context.Context, tx pgx.Tx, user uuid.UUID) error {
	var allowed bool
	err := tx.QueryRow(ctx, `SELECT certificate_reviewer FROM panel_users WHERE id=$1 AND disabled_at IS NULL FOR SHARE`, user).Scan(&allowed)
	if errors.Is(err, pgx.ErrNoRows) || (err == nil && !allowed) {
		return ErrCertificateForbidden
	}
	return err
}

// List mostra primeiro as pendências. Identidade e autoridade são conferidas
// de novo em toda leitura e decisão; não confiar em papéis enviados pelo app.
func (c *Certificates) List(ctx context.Context, user uuid.UUID) ([]CertificateReview, error) {
	out := []CertificateReview{}
	err := pgx.BeginFunc(ctx, c.db, func(tx pgx.Tx) error {
		if err := reviewer(ctx, tx, user); err != nil {
			return err
		}
		rows, err := tx.Query(ctx, certificateEvidence+` ORDER BY (c.status='in_review') DESC,c.created_at,c.id LIMIT 100`)
		if err != nil {
			return err
		}
		defer rows.Close()
		for rows.Next() {
			row, err := scanCertificate(rows)
			if err != nil {
				return err
			}
			out = append(out, row.CertificateReview)
		}
		return rows.Err()
	})
	return out, err
}

// Decide exige evidências oficiais, autoria e revalidação após tomar a
// trava da conta. Liberar um carimbo isolado nunca libera o certificado.
func (c *Certificates) Decide(ctx context.Context, id, user uuid.UUID, decision, reason string) error {
	err := pgx.BeginFunc(ctx, c.db, func(tx pgx.Tx) error {
		if err := reviewer(ctx, tx, user); err != nil {
			return err
		}
		var owner uuid.UUID
		if err := tx.QueryRow(ctx, `SELECT a.id FROM accounts a JOIN certificate_requests c ON c.account_id=a.id WHERE c.id=$1 FOR UPDATE OF a`, id).Scan(&owner); err != nil {
			return err
		}
		row, err := scanCertificate(tx.QueryRow(ctx, certificateEvidence+" WHERE c.account_id=$1 FOR UPDATE OF c", owner))
		if err != nil {
			return err
		}
		if row.Status != "in_review" || (decision == "approved" && !row.CanApprove) {
			return ErrCertificateConflict
		}
		_, err = tx.Exec(ctx, `UPDATE certificate_requests SET status=$2,reviewer_id=$3,reason=$4,reviewed_at=clock_timestamp() WHERE id=$1`, id, decision, user, reason)
		return err
	})
	if err == nil && decision == "approved" {
		_ = c.Issue(ctx, id)
	}
	return err
}
