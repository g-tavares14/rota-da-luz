// Package migrations embute os arquivos SQL de migração no binário da API.
package migrations

import "embed"

// FS tem os arquivos .sql desta pasta.
//
//go:embed *.sql
var FS embed.FS
