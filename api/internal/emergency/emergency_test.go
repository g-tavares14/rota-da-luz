package emergency

import (
	"strings"
	"testing"
)

func TestLoadEmbeddedContent(t *testing.T) {
	c, err := Load()
	if err != nil {
		t.Fatal(err)
	}
	var numbers []string
	for _, n := range c.Numbers {
		numbers = append(numbers, n.Number)
	}
	if got := strings.Join(numbers, ","); got != "193,192,190" {
		t.Errorf("números %s, quer 193,192,190", got)
	}
	var ids []string
	for _, topic := range c.FirstAid {
		ids = append(ids, topic.ID)
	}
	if got := strings.Join(ids, ","); got != "heatstroke,blisters,sprain,venomous-bite" {
		t.Errorf("assuntos %s", got)
	}
	if c.FirstAid[1].Call != nil || c.FirstAid[0].Call == nil || *c.FirstAid[0].Call != "192" {
		t.Errorf("call dos assuntos: %v, %v", c.FirstAid[0].Call, c.FirstAid[1].Call)
	}
}

// validJSON é um conteúdo mínimo válido; os casos abaixo estragam uma parte.
const validJSON = `{
  "emergency_numbers": [
    {"number": "193", "name": "Bombeiros"},
    {"number": "192", "name": "SAMU"},
    {"number": "190", "name": "Polícia"}
  ],
  "first_aid": [
    {"id": "heatstroke", "icon": "sun", "title": "Insolação", "steps": ["Sombra."],
     "when_to_get_help": "Ligue 192.", "call": "192"}
  ]
}`

func TestParseRejects(t *testing.T) {
	if _, err := Parse([]byte(validJSON)); err != nil {
		t.Fatalf("conteúdo válido recusado: %v", err)
	}
	long := strings.Repeat("a", 141)
	cases := []struct {
		name, from, to, want string
	}{
		{"outro número", `"190"`, `"911"`, "decisão 0009"},
		{"ordem trocada", `{"number": "193", "name": "Bombeiros"},
    {"number": "192", "name": "SAMU"}`, `{"number": "192", "name": "SAMU"},
    {"number": "193", "name": "Bombeiros"}`, "nessa ordem"},
		{"id inválido", `"heatstroke"`, `"Insolação"`, "id precisa"},
		{"ícone desconhecido", `"sun"`, `"sol"`, "ícone \"sol\""},
		{"sem passos", `["Sombra."]`, `[]`, "1 a 5 passos"},
		{"passos demais", `["Sombra."]`, `["a","b","c","d","e","f"]`, "1 a 5 passos"},
		{"passo vazio", `["Sombra."]`, `["  "]`, "passo 1 vazio"},
		{"passo longo", `["Sombra."]`, `["` + long + `"]`, "141 caracteres"},
		{"título vazio", `"Insolação"`, `""`, "title vazio"},
		{"sem quando pedir ajuda", `"Ligue 192."`, `""`, "when_to_get_help vazio"},
		{"call desconhecido", `"call": "192"`, `"call": "911"`, "call \"911\""},
		{"campo desconhecido", `"call": "192"`, `"call": "192", "phone": "192"`, "unknown field"},
		{"campo desconhecido no topo", `"first_aid": [`, `"first_aid": [], "x": [`, "unknown field"},
		{"JSON quebrado", `}`, ``, "ler o conteúdo"},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			data := strings.Replace(validJSON, c.from, c.to, 1)
			if data == validJSON {
				t.Fatal("o caso não mudou nada")
			}
			_, err := Parse([]byte(data))
			if err == nil || !strings.Contains(err.Error(), c.want) {
				t.Errorf("erro %v, quer com %q", err, c.want)
			}
		})
	}
}

func TestValidateRepeatedIDAndEmptyList(t *testing.T) {
	c, err := Parse([]byte(validJSON))
	if err != nil {
		t.Fatal(err)
	}
	c.FirstAid = append(c.FirstAid, c.FirstAid[0])
	if err := c.Validate(); err == nil || !strings.Contains(err.Error(), "id repetido") {
		t.Errorf("id repetido: %v", err)
	}
	c.FirstAid = nil
	if err := c.Validate(); err == nil || !strings.Contains(err.Error(), "nenhum assunto") {
		t.Errorf("sem assuntos: %v", err)
	}
}
