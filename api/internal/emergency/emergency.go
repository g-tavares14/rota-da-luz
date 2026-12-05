// Package emergency guarda os números de emergência e os primeiros socorros
// que vão no pacote offline (docs/pacote-offline/README.md, seção 3.2). O
// conteúdo fica em content.json, embutido no binário: mudar um texto é um PR
// nesse arquivo.
package emergency

import (
	"bytes"
	_ "embed"
	"encoding/json"
	"errors"
	"fmt"
	"regexp"
	"slices"
	"strings"
	"unicode/utf8"
)

//go:embed content.json
var contentJSON []byte

// Limites dos textos, em caracteres, para caberem na tela do app.
const (
	maxTitleLen = 60
	maxStepLen  = 140
	maxHelpLen  = 160
	maxSteps    = 5
)

// Numbers são os únicos números de emergência aceitos, nesta ordem
// (decisão 0009).
var Numbers = []Number{
	{Number: "193", Name: "Bombeiros"},
	{Number: "192", Name: "SAMU"},
	{Number: "190", Name: "Polícia"},
}

// Icons são os ícones que o app sabe mostrar. alert é o genérico.
var Icons = []string{"sun", "bandage", "walk", "bite", "alert"}

var idPattern = regexp.MustCompile(`^[a-z0-9]+(-[a-z0-9]+)*$`)

// Content é o que vai no pacote: os números de emergência e os assuntos de
// primeiros socorros, na ordem em que o app mostra.
type Content struct {
	Numbers  []Number `json:"emergency_numbers"`
	FirstAid []Topic  `json:"first_aid"`
}

// Number é um número de emergência.
type Number struct {
	Number string `json:"number"`
	Name   string `json:"name"`
}

// Topic é um assunto dos primeiros socorros: passos curtos e, no fim,
// quando pedir ajuda. Call é nil ou um dos números de emergência; com ele, o
// app mostra o último passo em vermelho com o botão de ligar.
type Topic struct {
	ID            string   `json:"id"`
	Icon          string   `json:"icon"`
	Title         string   `json:"title"`
	Steps         []string `json:"steps"`
	WhenToGetHelp string   `json:"when_to_get_help"`
	Call          *string  `json:"call"`
}

// Load lê e confere o conteúdo embutido na API.
func Load() (Content, error) {
	return Parse(contentJSON)
}

// Parse lê o conteúdo em JSON, recusa campos desconhecidos e confere as
// regras da seção 3.2 da especificação do pacote.
func Parse(data []byte) (Content, error) {
	var c Content
	dec := json.NewDecoder(bytes.NewReader(data))
	dec.DisallowUnknownFields()
	if err := dec.Decode(&c); err != nil {
		return Content{}, fmt.Errorf("emergency: ler o conteúdo: %w", err)
	}
	if err := c.Validate(); err != nil {
		return Content{}, err
	}
	return c, nil
}

// Validate confere o conteúdo e devolve todos os problemas juntos.
func (c Content) Validate() error {
	var errs []error
	if !slices.Equal(c.Numbers, Numbers) {
		errs = append(errs, errors.New("os números de emergência precisam ser 193 (Bombeiros), 192 (SAMU) e 190 (Polícia), nessa ordem (decisão 0009)"))
	}
	if len(c.FirstAid) == 0 {
		errs = append(errs, errors.New("sem nenhum assunto de primeiros socorros"))
	}
	seen := map[string]bool{}
	for i, t := range c.FirstAid {
		name := fmt.Sprintf("assunto %d (%q)", i+1, t.ID)
		if !idPattern.MatchString(t.ID) {
			errs = append(errs, fmt.Errorf("%s: id precisa ser minúsculo, com hífens", name))
		}
		if seen[t.ID] {
			errs = append(errs, fmt.Errorf("%s: id repetido", name))
		}
		seen[t.ID] = true
		if !slices.Contains(Icons, t.Icon) {
			errs = append(errs, fmt.Errorf("%s: ícone %q desconhecido; use um de %s", name, t.Icon, strings.Join(Icons, ", ")))
		}
		errs = append(errs, checkText(name+": title", t.Title, maxTitleLen))
		if len(t.Steps) == 0 || len(t.Steps) > maxSteps {
			errs = append(errs, fmt.Errorf("%s: precisa de 1 a %d passos, tem %d", name, maxSteps, len(t.Steps)))
		}
		for j, step := range t.Steps {
			errs = append(errs, checkText(fmt.Sprintf("%s: passo %d", name, j+1), step, maxStepLen))
		}
		errs = append(errs, checkText(name+": when_to_get_help", t.WhenToGetHelp, maxHelpLen))
		if t.Call != nil && !slices.ContainsFunc(c.Numbers, func(n Number) bool { return n.Number == *t.Call }) {
			errs = append(errs, fmt.Errorf("%s: call %q não é um dos números de emergência", name, *t.Call))
		}
	}
	if err := errors.Join(errs...); err != nil {
		return fmt.Errorf("emergency: conteúdo inválido: %w", err)
	}
	return nil
}

// checkText recusa texto vazio ou com mais de max caracteres.
func checkText(what, text string, maxLen int) error {
	if strings.TrimSpace(text) == "" {
		return fmt.Errorf("%s vazio", what)
	}
	if n := utf8.RuneCountInString(text); n > maxLen {
		return fmt.Errorf("%s com %d caracteres; o máximo é %d", what, n, maxLen)
	}
	return nil
}
