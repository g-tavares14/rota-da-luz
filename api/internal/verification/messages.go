package verification

import (
	"bytes"
	"fmt"
	htmltemplate "html/template"
	"text/template"
	"time"

	"github.com/g-tavares14/rota-da-luz/api/internal/email"
)

// messageData são os campos que os textos usam.
type messageData struct {
	Code    string
	Minutes int
	// Where completa "para entrar ...": "no app Rota da Luz" ou
	// "no painel da Rota da Luz".
	Where string
}

func newMessageData(code string, purpose Purpose, validity time.Duration) messageData {
	where := "no app Rota da Luz"
	if purpose == PurposePanelLogin {
		where = "no painel da Rota da Luz"
	}
	return messageData{Code: code, Minutes: int(validity.Minutes()), Where: where}
}

// smsText fica sem acento de propósito: com acento o limite cai de 160 para
// 70 caracteres por SMS (seção 4.2).
func smsText(d messageData) string {
	return fmt.Sprintf("Rota da Luz: seu codigo e %s. Vale por %d min. Nao passe para ninguem.", d.Code, d.Minutes)
}

var (
	emailSubject = template.Must(template.New("subject").Parse(
		`Seu código da Rota da Luz: {{.Code}}`))

	emailText = template.Must(template.New("text").Parse(
		`Seu código para entrar {{.Where}} é {{.Code}}.

Ele vale por {{.Minutes}} minutos. Se você não pediu, pode ignorar este e-mail.
`))

	emailHTML = htmltemplate.Must(htmltemplate.New("html").Parse(`<!doctype html>
<html lang="pt-BR">
<body style="font-family: Arial, sans-serif; font-size: 18px; color: #1a1a1a;">
<p>Seu código para entrar {{.Where}} é</p>
<p style="font-size: 32px; font-weight: bold; letter-spacing: 6px;">{{.Code}}</p>
<p>Ele vale por {{.Minutes}} minutos. Se você não pediu, pode ignorar este e-mail.</p>
</body>
</html>
`))
)

func codeEmail(to string, d messageData) (email.Message, error) {
	var subject, text, html bytes.Buffer
	if err := emailSubject.Execute(&subject, d); err != nil {
		return email.Message{}, err
	}
	if err := emailText.Execute(&text, d); err != nil {
		return email.Message{}, err
	}
	if err := emailHTML.Execute(&html, d); err != nil {
		return email.Message{}, err
	}
	return email.Message{To: to, Subject: subject.String(), Text: text.String(), HTML: html.String()}, nil
}
