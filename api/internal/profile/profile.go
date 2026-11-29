// Package profile tem o cadastro do peregrino: as regras dos campos e como o
// CPF fica guardado.
//
// Especificação: docs/cadastro/README.md. O CPF inteiro nunca vai para o log
// nem para o banco em texto (decisão 0019).
package profile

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
