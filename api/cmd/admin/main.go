// Comando admin gerencia usuários do painel. A senha chega pela entrada padrão.
package main

import (
	"bufio"
	"context"
	"errors"
	"fmt"
	"os"
	"time"

	"github.com/g-tavares14/rota-da-luz/api/internal/postgres"
)

func main() {
	if err := run(os.Args[1:]); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
	fmt.Println("Usuário atualizado.")
}

func run(args []string) error {
	valid := len(args) == 4 && args[0] == "create" || len(args) == 2 && (args[0] == "disable" || args[0] == "password")
	if !valid {
		return errors.New("uso: admin create EMAIL NOME CELULAR | password EMAIL | disable EMAIL")
	}
	var name, phone, password string
	if len(args) == 4 {
		name, phone = args[2], args[3]
	}
	if args[0] != "disable" {
		info, err := os.Stdin.Stat()
		if err != nil || info.Mode()&os.ModeCharDevice != 0 {
			return errors.New("forneça a senha por um pipe seguro")
		}
		scanner := bufio.NewScanner(os.Stdin)
		if !scanner.Scan() {
			return errors.New("faltou a senha na entrada padrão")
		}
		password = scanner.Text()
	}
	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()
	url := os.Getenv("DATABASE_URL")
	if url == "" {
		return errors.New("defina DATABASE_URL")
	}
	db, err := postgres.Connect(ctx, url)
	if err != nil {
		return err
	}
	defer db.Close()
	return postgres.Panel{Pool: db}.ManageUser(ctx, args[0], args[1], name, phone, password)
}
