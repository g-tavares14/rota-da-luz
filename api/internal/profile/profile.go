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
//
// As tags JSON deste arquivo são os nomes dos campos em GET /v1/me e em
// PUT /v1/me/profile (os mesmos de Field).
type Contact struct {
	Name string `json:"name"`
	// Phone é um celular do Brasil; depois de normalizado, em E.164.
	Phone string `json:"phone"`
}

// Input é o que o peregrino preenche no cadastro. Todos os campos são
// obrigatórios.
type Input struct {
	// FullName sai igual no certificado.
	FullName string `json:"full_name"`
	// CPF, depois de normalizado, tem só os 11 números. Só entra: nenhuma
	// resposta usa Input (decisão 0021).
	CPF              string     `json:"cpf"`
	EmergencyContact Contact    `json:"emergency_contact"`
	TravelMode       TravelMode `json:"travel_mode"`
}

// Profile é o perfil como volta para o dono da conta. Do CPF, só a forma
// mascarada: o inteiro não sai da API (decisão 0021).
type Profile struct {
	FullName         string     `json:"full_name"`
	CPFMasked        string     `json:"cpf_masked"`
	EmergencyContact Contact    `json:"emergency_contact"`
	TravelMode       TravelMode `json:"travel_mode"`
	// UpdatedAt é a hora da última gravação, pelo relógio do banco.
	UpdatedAt time.Time `json:"updated_at"`
}

// Stored é o perfil como fica no banco: o mesmo Profile, mais o CPF
// cifrado, que nunca sai da API.
type Stored struct {
	Profile
	// CPFEncrypted é o que CPFCipher.Encrypt devolveu para a conta.
	CPFEncrypted []byte `json:"-"`
}

// ErrNotFound é uma conta que ainda não tem perfil.
var ErrNotFound = errors.New("profile: a conta não tem perfil")
