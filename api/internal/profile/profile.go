// Package profile tem o cadastro do peregrino: as regras dos campos e como o
// CPF fica guardado.
//
// Especificação: docs/cadastro/README.md. O CPF inteiro nunca vai para o log
// nem para o banco em texto, e não sai da API (decisão 0021).
package profile

import (
	"errors"
	"time"
)

// TravelMode é como a pessoa faz a rota.
type TravelMode string

// Modos aceitos no cadastro.
const (
	TravelWalk TravelMode = "walk"
	TravelBike TravelMode = "bike"
)

// Contact é quem a equipe procura numa emergência.
type Contact struct {
	Name string
	// Phone é um celular do Brasil; depois de normalizado, em E.164.
	Phone string
}

// Input é o que o peregrino preenche no cadastro. Todos os campos são
// obrigatórios.
type Input struct {
	// FullName sai igual no certificado.
	FullName string
	// CPF, depois de normalizado, tem só os 11 números.
	CPF              string
	EmergencyContact Contact
	TravelMode       TravelMode
}

// Profile é o perfil como volta para o dono da conta. Do CPF, só a forma
// mascarada: o inteiro não sai da API (decisão 0021).
type Profile struct {
	FullName         string
	CPFMasked        string
	EmergencyContact Contact
	TravelMode       TravelMode
	// UpdatedAt é a hora da última gravação, pelo relógio do banco.
	UpdatedAt time.Time
}

// Stored é o perfil como fica no banco, com o CPF só cifrado e mascarado.
type Stored struct {
	FullName string
	// CPFEncrypted é o que CPFCipher.Encrypt devolveu para a conta.
	CPFEncrypted []byte
	// CPFMasked é a única forma do CPF que sai da API.
	CPFMasked        string
	EmergencyContact Contact
	TravelMode       TravelMode
	// UpdatedAt é a hora da última gravação, pelo relógio do banco.
	UpdatedAt time.Time
}

// ErrNotFound é uma conta que ainda não tem perfil.
var ErrNotFound = errors.New("profile: a conta não tem perfil")
