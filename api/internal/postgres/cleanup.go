package postgres

import (
	"context"
	"fmt"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"
)

// Chaves das travas das tarefas periódicas (pg_try_advisory_lock).
// lockMaintenance fica separado de lockDestination (1) para não cruzar com
// as travas de destino da verificação por código.
const (
	lockMaintenance int32 = 2
	// LockCleanup garante que só uma instância da API rode a limpeza horária.
	LockCleanup int32 = 1
	// LockSMSConversion garante que só uma instância cheque a conversão dos SMS.
	LockSMSConversion int32 = 2
)

// deleteBatchSize limita quantas linhas cada DELETE da limpeza apaga por vez,
// para não segurar travas longas nem gerar picos de WAL.
const deleteBatchSize = 1000

const unlockTimeout = 5 * time.Second

// TryWithLock tenta pegar uma trava de sessão no PostgreSQL (sem esperar) e
// roda fn se conseguir. Quando outra instância já está com a trava, devolve
// (false, nil) na hora. A trava é solta na mesma conexão antes de devolvê-la
// ao pool; se o unlock falhar, a conexão é fechada para a trava não ficar
// presa nela.
func TryWithLock(ctx context.Context, pool *pgxpool.Pool, key int32, fn func(context.Context) error) (bool, error) {
	conn, err := pool.Acquire(ctx)
	if err != nil {
		return false, fmt.Errorf("postgres: adquirir conexão para trava: %w", err)
	}
	defer conn.Release()

	var acquired bool
	if err := conn.QueryRow(ctx, `SELECT pg_try_advisory_lock($1, $2)`, lockMaintenance, key).Scan(&acquired); err != nil {
		return false, fmt.Errorf("postgres: tentar trava %d: %w", key, err)
	}
	if !acquired {
		return false, nil
	}
	defer func() {
		unlockCtx, cancel := context.WithTimeout(context.WithoutCancel(ctx), unlockTimeout)
		defer cancel()
		if _, err := conn.Exec(unlockCtx, `SELECT pg_advisory_unlock($1, $2)`, lockMaintenance, key); err != nil {
			// Sem o unlock, a conexão voltaria ao pool ainda com a trava, e
			// nenhuma instância rodaria a tarefa até ela ser reciclada.
			// Fechar a conexão solta a trava no PostgreSQL.
			_ = conn.Conn().Close(unlockCtx)
		}
	}()

	return true, fn(ctx)
}

// deleteInBatches executa um DELETE limitado a batchSize linhas repetidamente
// até apagar menos que um lote inteiro, devolvendo o total apagado.
func deleteInBatches(ctx context.Context, pool *pgxpool.Pool, batchSize int, query string, args ...any) (int64, error) {
	var total int64
	batchArgs := append(append([]any{}, args...), batchSize)
	for {
		tag, err := pool.Exec(ctx, query, batchArgs...)
		if err != nil {
			return total, err
		}
		n := tag.RowsAffected()
		total += n
		if n < int64(batchSize) {
			return total, nil
		}
	}
}
