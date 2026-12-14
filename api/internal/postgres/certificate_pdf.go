package postgres

import (
	"context"
	"time"
	"uuid"

	"github.com/jackc/pgx/v5"

	"github.com/g-tavares14/rota-da-luz/api/internal/certificate"
)

// Issue só recebe o id canônico já aprovado. Reserva o código separadamente:
// uma falha no PDF não troca a referência, nem a expõe à consulta pública.
func (c *Certificates) Issue(ctx context.Context, requestID uuid.UUID) error {
	ctx, cancel := context.WithTimeout(ctx, 5*time.Second)
	defer cancel()
	reserved := false
	err := c.withApproval(ctx, requestID, func(tx pgx.Tx) error {
		_, err := tx.Exec(ctx, `UPDATE certificate_requests SET code=$2,issuer=$3 WHERE id=$1 AND code IS NULL`,
			requestID, certificate.NewCode(), c.issuer)
		reserved = err == nil
		return err
	})
	if err != nil || !reserved {
		return err
	}
	return c.withApproval(ctx, requestID, func(tx pgx.Tx) error {
		data := certificate.PDFData{BaseURL: c.baseURL, FontDir: c.fontDir}
		points := certificate.Points()
		err := tx.QueryRow(ctx, certificateFields, requestID, points[:]).Scan(&data.Name, &data.Modality, &data.Issuer,
			&data.Code, &data.Start, &data.End, &data.IssuedAt)
		if err != nil {
			return err
		}
		pdf, err := certificate.RenderPDF(data)
		if err != nil {
			return err
		}
		if err := certificateReady(ctx, tx, requestID); err != nil {
			return err
		}
		_, err = tx.Exec(ctx, `UPDATE certificate_requests SET status='issued',pdf=$2,issued_at=$3 WHERE id=$1`,
			requestID, pdf, data.IssuedAt)
		return err
	})
}

// Um único gerador por pedido; se a primeira resposta se perdeu, basta ler
// o PDF já gravado. Nunca chamar um serviço externo dentro da transação.
func (c *Certificates) withApproval(ctx context.Context, id uuid.UUID, fn func(pgx.Tx) error) error {
	return pgx.BeginFunc(ctx, c.db, func(tx pgx.Tx) error {
		var state string
		err := tx.QueryRow(ctx, `SELECT status FROM certificate_requests WHERE id=$1 FOR UPDATE`, id).Scan(&state)
		if err != nil || state == "issued" {
			return err
		}
		if err := certificateReady(ctx, tx, id); err != nil {
			return err
		}
		return fn(tx)
	})
}

const certificateFields = `
SELECT f.full_name,f.travel_mode,c.issuer,c.code,min(s.recorded_at),max(s.recorded_at),clock_timestamp()
FROM certificate_requests c JOIN profiles f ON f.account_id=c.account_id
JOIN stamps s ON s.account_id=c.account_id AND NOT s.provisional
JOIN stamp_points p ON p.id=s.point_id AND NOT p.provisional
JOIN routes r ON r.id=p.route_id AND r.slug='rota-da-luz' AND NOT r.provisional
WHERE c.id=$1 AND p.slug=ANY($2::text[])
GROUP BY c.id,f.account_id HAVING count(*)=cardinality($2::text[])`

// CertificatePDF aceita o id do evento de cada aparelho, mas só do titular.
func (c *Certificates) CertificatePDF(ctx context.Context, account, event uuid.UUID) ([]byte, error) {
	var pdf []byte
	err := c.db.QueryRow(ctx, `SELECT c.pdf FROM certificate_requests c
        JOIN certificate_events e ON e.request_id=c.id
        WHERE e.id=$1 AND c.account_id=$2 AND c.status='issued'`, event, account).Scan(&pdf)
	return pdf, err
}

// CheckCode não carrega nem a identidade nem o documento privado.
func (c *Certificates) CheckCode(ctx context.Context, code string) (string, time.Time, error) {
	var issuer string
	var at time.Time
	err := c.db.QueryRow(ctx, `SELECT issuer,issued_at FROM certificate_requests
        WHERE code=$1 AND status='issued'`, code).Scan(&issuer, &at)
	return issuer, at, err
}
