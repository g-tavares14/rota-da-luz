package profile

import (
	"errors"
	"strings"
	"testing"
)

// validInput é um cadastro certo. Os testes trocam um campo de cada vez.
func validInput() Input {
	return Input{
		FullName:         "Ana Paula Ribeiro",
		CPF:              "529.982.247-25",
		EmergencyContact: Contact{Name: "Marcos (irmão)", Phone: "(12) 99876-5432"},
		TravelMode:       TravelWalk,
	}
}

const testOwnPhone = "+5512991234567"

func TestNormalize(t *testing.T) {
	got, err := validInput().Normalize(testOwnPhone)
	if err != nil {
		t.Fatalf("Normalize: %v", err)
	}
	want := Input{
		FullName:         "Ana Paula Ribeiro",
		CPF:              "52998224725",
		EmergencyContact: Contact{Name: "Marcos (irmão)", Phone: "+5512998765432"},
		TravelMode:       TravelWalk,
	}
	if got != want {
		t.Errorf("cadastro = %+v, esperado %+v", got, want)
	}
}

func TestNormalizeAcceptsNames(t *testing.T) {
	for _, tc := range []struct {
		name string
		text string
		want string
	}{
		{"acento, apóstrofo, hífen e ponto", "João D'Ávila Sá-Carneiro Jr.", "João D'Ávila Sá-Carneiro Jr."},
		{"apóstrofo do iPhone", "Joana D’Arc", "Joana D’Arc"},
		{"acento separado da letra", "João Silva", "João Silva"},
		{"outro alfabeto", "Анна Иванова", "Анна Иванова"},
		{"maiúsculas como digitou", "ana PAULA de souza", "ana PAULA de souza"},
		{"espaços repetidos viram um", "  Ana \t Paula  Ribeiro\n", "Ana Paula Ribeiro"},
		{"3 caracteres", "A B", "A B"},
		{"100 caracteres", "Ana " + strings.Repeat("á", 96), "Ana " + strings.Repeat("á", 96)},
	} {
		t.Run(tc.name, func(t *testing.T) {
			in := validInput()
			in.FullName = tc.text
			got, err := in.Normalize(testOwnPhone)
			if err != nil {
				t.Fatalf("Normalize: %v", err)
			}
			if got.FullName != tc.want {
				t.Errorf("nome = %q, esperado %q", got.FullName, tc.want)
			}
		})
	}
}

func TestNormalizeRejectsOneField(t *testing.T) {
	fullName := func(s string) func(*Input) { return func(in *Input) { in.FullName = s } }
	cpf := func(s string) func(*Input) { return func(in *Input) { in.CPF = s } }
	contactName := func(s string) func(*Input) { return func(in *Input) { in.EmergencyContact.Name = s } }
	contactPhone := func(s string) func(*Input) { return func(in *Input) { in.EmergencyContact.Phone = s } }
	mode := func(m TravelMode) func(*Input) { return func(in *Input) { in.TravelMode = m } }

	for _, tc := range []struct {
		name   string
		change func(*Input)
		field  Field
		want   error
	}{
		{"nome vazio", fullName("  "), FieldFullName, ErrFullNameIncomplete},
		{"nome com uma palavra", fullName("Ana"), FieldFullName, ErrFullNameIncomplete},
		{"sobrenome que é só um hífen", fullName("Ana -"), FieldFullName, ErrFullNameIncomplete},
		{"nome com número", fullName("Ana Paula 2"), FieldFullName, ErrFullNameInvalid},
		{"nome com símbolo", fullName("Ana @Paula"), FieldFullName, ErrFullNameInvalid},
		{"nome com emoji", fullName("Ana Paula 🙏"), FieldFullName, ErrFullNameInvalid},
		{"nome com caractere zero", fullName("Ana Pau\x00la"), FieldFullName, ErrFullNameInvalid},
		{"nome com 101 caracteres", fullName("Ana " + strings.Repeat("á", 97)), FieldFullName, ErrFullNameInvalid},

		{"CPF vazio", cpf(""), FieldCPF, ErrCPFMissing},
		{"CPF curto", cpf("529"), FieldCPF, ErrCPFLength},
		{"CPF que não existe", cpf("529.982.247-26"), FieldCPF, ErrCPFInvalid},

		{"contato vazio", contactName(" "), FieldEmergencyName, ErrEmergencyNameMissing},
		{"contato com 1 caractere", contactName("M"), FieldEmergencyName, ErrEmergencyNameInvalid},
		{"contato com 61 caracteres", contactName(strings.Repeat("ã", 61)), FieldEmergencyName, ErrEmergencyNameInvalid},
		{"contato com número", contactName("Marcos 2"), FieldEmergencyName, ErrEmergencyNameInvalid},
		{"contato com caractere zero", contactName("Mar\x00cos"), FieldEmergencyName, ErrEmergencyNameInvalid},

		{"celular vazio", contactPhone(" "), FieldEmergencyPhone, ErrEmergencyPhoneMissing},
		{"telefone fixo", contactPhone("(12) 3876-5432"), FieldEmergencyPhone, ErrEmergencyPhoneInvalid},
		{"celular sem o 9", contactPhone("(12) 89876-5432"), FieldEmergencyPhone, ErrEmergencyPhoneInvalid},
		{"celular de fora do Brasil", contactPhone("+351 912 345 678"), FieldEmergencyPhone, ErrEmergencyPhoneInvalid},
		{"DDD que não existe", contactPhone("(20) 99876-5432"), FieldEmergencyPhone, ErrEmergencyPhoneAreaCode},
		{"celular da própria conta", contactPhone("(12) 99123-4567"), FieldEmergencyPhone, ErrEmergencyPhoneOwn},

		{"modo vazio", mode(""), FieldTravelMode, ErrTravelModeInvalid},
		{"modo desconhecido", mode("car"), FieldTravelMode, ErrTravelModeInvalid},
	} {
		t.Run(tc.name, func(t *testing.T) {
			in := validInput()
			tc.change(&in)

			_, err := in.Normalize(testOwnPhone)
			var invalid *InvalidError
			if !errors.As(err, &invalid) {
				t.Fatalf("erro = %v, esperado *InvalidError", err)
			}
			if len(invalid.Fields) != 1 || !errors.Is(invalid.Fields[tc.field], tc.want) {
				t.Errorf("campos = %v, esperado só %s: %v", invalid.Fields, tc.field, tc.want)
			}
		})
	}
}

func TestNormalizeReportsAllFields(t *testing.T) {
	_, err := Input{}.Normalize(testOwnPhone)
	var invalid *InvalidError
	if !errors.As(err, &invalid) {
		t.Fatalf("erro = %v, esperado *InvalidError", err)
	}
	for field, want := range map[Field]error{
		FieldFullName:       ErrFullNameIncomplete,
		FieldCPF:            ErrCPFMissing,
		FieldEmergencyName:  ErrEmergencyNameMissing,
		FieldEmergencyPhone: ErrEmergencyPhoneMissing,
		FieldTravelMode:     ErrTravelModeInvalid,
	} {
		if !errors.Is(invalid.Fields[field], want) {
			t.Errorf("%s = %v, esperado %v", field, invalid.Fields[field], want)
		}
	}
	want := "profile: campos inválidos: cpf, emergency_contact.name, emergency_contact.phone, full_name, travel_mode"
	if got := err.Error(); got != want {
		t.Errorf("erro = %q, esperado %q", got, want)
	}
}

func TestNormalizeErrorHidesValues(t *testing.T) {
	in := validInput()
	in.FullName = "Fulana9 Secreta"
	in.CPF = "529.982.247-26"
	in.EmergencyContact.Phone = "(20) 99876-5432"

	_, err := in.Normalize(testOwnPhone)
	if err == nil {
		t.Fatal("esperava erro")
	}
	for _, secret := range []string{"Secreta", "982", "99876"} {
		if strings.Contains(err.Error(), secret) {
			t.Errorf("o erro mostra o que a pessoa digitou: %q", err)
		}
	}
}

func TestNormalizeEmailAccountAcceptsAnyContact(t *testing.T) {
	// A conta que nasceu do e-mail não tem celular para comparar.
	in := validInput()
	in.EmergencyContact.Phone = testOwnPhone
	if _, err := in.Normalize(""); err != nil {
		t.Errorf("Normalize: %v", err)
	}
}
