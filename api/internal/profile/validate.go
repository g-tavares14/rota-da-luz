package profile

import (
	"errors"
	"maps"
	"slices"
	"strings"
	"unicode"
	"unicode/utf8"

	"github.com/g-tavares14/rota-da-luz/api/internal/verification"
)

// Field é um campo do cadastro, com o nome que ele tem no JSON.
type Field string

// Campos do cadastro.
const (
	FieldFullName       Field = "full_name"
	FieldCPF            Field = "cpf"
	FieldEmergencyName  Field = "emergency_contact.name"
	FieldEmergencyPhone Field = "emergency_contact.phone"
	FieldTravelMode     Field = "travel_mode"
)

// Problemas dos campos. Cada um tem a sua mensagem na tela (seção 7); os do
// CPF estão em cpf.go.
var (
	ErrFullNameIncomplete = errors.New("profile: nome vazio ou com uma palavra só")
	ErrFullNameInvalid    = errors.New("profile: nome com número ou símbolo, ou comprido demais")

	ErrEmergencyNameMissing = errors.New("profile: nome do contato vazio")
	ErrEmergencyNameInvalid = errors.New("profile: nome do contato com número ou fora do tamanho")

	ErrEmergencyPhoneMissing  = errors.New("profile: celular do contato vazio")
	ErrEmergencyPhoneInvalid  = errors.New("profile: celular do contato inválido")
	ErrEmergencyPhoneAreaCode = errors.New("profile: DDD do contato não existe")
	ErrEmergencyPhoneOwn      = errors.New("profile: celular do contato é o da conta")

	ErrTravelModeInvalid = errors.New("profile: modo vazio ou desconhecido")
)

// Tamanhos dos nomes, em caracteres (seção 1). O mínimo de 3 do nome
// completo já vem das duas palavras.
const (
	minFullNameWords = 2
	maxFullName      = 100
	minEmergencyName = 2
	maxEmergencyName = 60
)

// InvalidError junta os problemas do cadastro, um por campo. O texto dele
// tem só os nomes dos campos, nunca o que a pessoa digitou.
type InvalidError struct {
	Fields map[Field]error
}

func (e *InvalidError) Error() string {
	var names []string
	for _, field := range slices.Sorted(maps.Keys(e.Fields)) {
		names = append(names, string(field))
	}
	return "profile: campos inválidos: " + strings.Join(names, ", ")
}

// Normalize confere todos os campos e devolve o cadastro pronto para
// guardar. ownPhone é o celular da conta em E.164, ou vazio se ela nasceu do
// e-mail. Com um ou mais campos errados, o erro é um *InvalidError com todos
// eles.
func (in Input) Normalize(ownPhone string) (Input, error) {
	invalid := map[Field]error{}
	out := Input{TravelMode: in.TravelMode}
	out.FullName, invalid[FieldFullName] = normalizeFullName(in.FullName)
	out.CPF, invalid[FieldCPF] = NormalizeCPF(in.CPF)
	out.EmergencyContact.Name, invalid[FieldEmergencyName] = normalizeEmergencyName(in.EmergencyContact.Name)
	out.EmergencyContact.Phone, invalid[FieldEmergencyPhone] = normalizeEmergencyPhone(in.EmergencyContact.Phone, ownPhone)
	if in.TravelMode != TravelWalk && in.TravelMode != TravelBike {
		invalid[FieldTravelMode] = ErrTravelModeInvalid
	}

	// Sobram só os campos com problema.
	maps.DeleteFunc(invalid, func(_ Field, err error) bool { return err == nil })
	if len(invalid) > 0 {
		return Input{}, &InvalidError{Fields: invalid}
	}
	return out, nil
}

// normalizeFullName confere o nome completo. Ele fica como a pessoa
// digitou, sem mexer nas maiúsculas, porque sai igual no certificado.
func normalizeFullName(text string) (string, error) {
	name := collapseSpaces(text)
	if name == "" {
		return "", ErrFullNameIncomplete
	}
	if utf8.RuneCountInString(name) > maxFullName || strings.ContainsFunc(name, notInFullName) {
		return "", ErrFullNameInvalid
	}
	words := 0
	for word := range strings.SplitSeq(name, " ") {
		// Um hífen ou ponto solto não é sobrenome.
		if strings.ContainsFunc(word, unicode.IsLetter) {
			words++
		}
	}
	if words < minFullNameWords {
		return "", ErrFullNameIncomplete
	}
	return name, nil
}

// notInFullName diz se r não pode estar num nome: só letras de qualquer
// alfabeto, espaço, hífen, apóstrofo e ponto.
func notInFullName(r rune) bool {
	switch r {
	case ' ', '-', '\'', '.':
		return false
	case '’':
		// O apóstrofo que o teclado do iPhone escreve sozinho.
		return false
	}
	// As marcas são os acentos escritos separados da letra ("a" + "~").
	return !unicode.IsLetter(r) && !unicode.IsMark(r)
}

// normalizeEmergencyName confere o nome do contato, que costuma vir com o
// parentesco: "Marcos (irmão)".
func normalizeEmergencyName(text string) (string, error) {
	name := collapseSpaces(text)
	if name == "" {
		return "", ErrEmergencyNameMissing
	}
	size := utf8.RuneCountInString(name)
	if size < minEmergencyName || size > maxEmergencyName || strings.ContainsFunc(name, notInEmergencyName) {
		return "", ErrEmergencyNameInvalid
	}
	return name, nil
}

// notInEmergencyName recusa números e caracteres invisíveis. O PostgreSQL
// nem guarda o caractere zero.
func notInEmergencyName(r rune) bool {
	return unicode.IsNumber(r) || !unicode.IsPrint(r)
}

// normalizeEmergencyPhone confere o celular do contato com as regras do
// celular do login. Precisa ser de outra pessoa (seção 3).
func normalizeEmergencyPhone(text, ownPhone string) (string, error) {
	if strings.TrimSpace(text) == "" {
		return "", ErrEmergencyPhoneMissing
	}
	destination, err := verification.NormalizePhone(text)
	switch {
	case errors.Is(err, verification.ErrInvalidAreaCode):
		return "", ErrEmergencyPhoneAreaCode
	case err != nil:
		return "", ErrEmergencyPhoneInvalid
	case destination.Value == ownPhone:
		return "", ErrEmergencyPhoneOwn
	}
	return destination.Value, nil
}

// collapseSpaces tira os espaços das pontas e troca os repetidos por um.
func collapseSpaces(text string) string {
	return strings.Join(strings.Fields(text), " ")
}
