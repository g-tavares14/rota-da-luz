package postgres

import (
	"errors"
	"fmt"
	"testing"
)

func TestPilgrimExportSnapshot(t *testing.T) {
	ctx := t.Context()
	pool := testPool(t)
	panel := Panel{Pool: pool}
	_, err := pool.Exec(ctx, `WITH users AS (
 INSERT INTO accounts(id,email) SELECT gen_random_uuid(),i||'@example.org' FROM generate_series(1,205) i RETURNING id,email)
 INSERT INTO profiles (account_id, full_name, cpf_encrypted, cpf_masked, emergency_name, emergency_phone, travel_mode)
 SELECT id, 'Ana%_'||lpad(split_part(email,'@',1),3,'0'), repeat('0',40)::bytea,
 '•••.000.000-••','Contato','+5512998765432','walk' FROM users`)
	if err != nil {
		t.Fatal(err)
	}
	n := 0
	err = panel.ExportPilgrims(ctx, "aNA%_", func(p PilgrimExport) error {
		n++
		if p.Name != fmt.Sprintf("Ana%%_%03d", n) || p.Mode != "walk" || p.Official != 0 || p.Tests != 0 {
			t.Fatalf("linha %d: %+v", n, p)
		}
		if n == 1 {
			// Outra conexão altera o conjunto após a primeira linha da exportação.
			_, err := pool.Exec(ctx, "UPDATE profiles SET full_name='Nome novo' WHERE full_name='Ana%_200'")
			return err
		}
		return nil
	})
	if err != nil || n != 205 {
		t.Fatalf("exportação: %d linhas, erro %v", n, err)
	}
	stop := errors.New("leitor encerrou")
	n = 0
	err = panel.ExportPilgrims(ctx, "novo", func(p PilgrimExport) error { n++; return stop })
	if !errors.Is(err, stop) || n != 1 {
		t.Fatalf("parada: %d linhas, erro %v", n, err)
	}
}
