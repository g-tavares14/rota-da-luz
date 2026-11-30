package verification

import (
	"fmt"
	"time"
)

// Limits são os prazos e limites de envio (seções 3.2 a 3.4).
type Limits struct {
	// Validity é quanto tempo o código vale.
	Validity time.Duration
	// ResendWait é a espera para pedir outro código para o mesmo destino.
	ResendWait time.Duration
	// Quantos códigos cada destino pode pedir por hora e por dia.
	PerDestinationHour int
	PerDestinationDay  int
	// Quantos códigos cada IP pode pedir por hora.
	PerIPHour int
	// MaxAttempts é quantas vezes cada código pode ser tentado, contando a
	// certa (seção 3.3).
	MaxAttempts int
	// Orçamento de SMS da API inteira, por hora e por dia (seção 3.8,
	// decisão 0022).
	SMSPerHour int
	SMSPerDay  int
}

// DefaultLimits são os valores da especificação.
var DefaultLimits = Limits{
	Validity:           10 * time.Minute,
	ResendWait:         60 * time.Second,
	PerDestinationHour: 5,
	PerDestinationDay:  10,
	PerIPHour:          20,
	MaxAttempts:        5,
	SMSPerHour:         200,
	SMSPerDay:          1000,
}

// Retention é quanto tempo as verificações ficam no banco antes da limpeza
// (seção 3.7). Precisa ser pelo menos a janela do limite por dia.
const Retention = 24 * time.Hour

// History é o que o banco sabe dos pedidos recentes, lido dentro da mesma
// transação que grava o pedido novo.
type History struct {
	// Now é o relógio do banco.
	Now time.Time
	// DestinationRequests são as datas dos pedidos para o destino nas
	// últimas 24 horas, do mais novo para o mais antigo. Pedidos que
	// falharam contam também.
	DestinationRequests []time.Time
	// LastSentAt é a data do último pedido para o destino que não falhou
	// (zero se não houver).
	LastSentAt time.Time
	// IPRequests são as datas dos pedidos do IP na última hora, do mais
	// novo para o mais antigo.
	IPRequests []time.Time
	// SMSLastHour e SMSLastDay são quantos SMS a API inteira pediu na
	// última hora e nas últimas 24 horas. Só são lidos nos pedidos por SMS;
	// nos de e-mail ficam em zero.
	SMSLastHour int
	SMSLastDay  int
}

// Check decide se um pedido novo pode ser enviado. Devolve
// *TooManyCodesError, *ResendTooSoonError ou ErrSMSBudgetExhausted (junto
// com ErrSendFailed) quando não pode. Os limites do destino e do IP vêm
// antes do orçamento: quem passou deles recebe o tempo de espera.
func (l Limits) Check(h History) error {
	retryAt := latest(
		limitFreesAt(h.DestinationRequests, h.Now, time.Hour, l.PerDestinationHour),
		limitFreesAt(h.DestinationRequests, h.Now, 24*time.Hour, l.PerDestinationDay),
		limitFreesAt(h.IPRequests, h.Now, time.Hour, l.PerIPHour),
	)
	if !retryAt.IsZero() {
		return &TooManyCodesError{RetryAt: retryAt, Wait: retryAt.Sub(h.Now)}
	}

	if !h.LastSentAt.IsZero() {
		resendAt := h.LastSentAt.Add(l.ResendWait)
		if h.Now.Before(resendAt) {
			return &ResendTooSoonError{ResendAt: resendAt, Wait: resendAt.Sub(h.Now)}
		}
	}

	if h.SMSLastHour >= l.SMSPerHour || h.SMSLastDay >= l.SMSPerDay {
		return fmt.Errorf("%w: %w", ErrSendFailed, ErrSMSBudgetExhausted)
	}
	return nil
}

// smsBudgetAlertPercent é o uso do orçamento de SMS a partir do qual cada
// envio escreve um aviso no log (decisão 0022).
const smsBudgetAlertPercent = 80

// BudgetUse é o uso de uma janela do orçamento de SMS depois de um envio.
type BudgetUse struct {
	// Window é "hour" ou "day".
	Window string
	Used   int
	Budget int
}

// Exhausted diz se o envio usou o último lugar da janela (ou passou dele,
// com pedidos simultâneos).
func (u BudgetUse) Exhausted() bool { return u.Used >= u.Budget }

// High diz se o uso chegou a 80% da janela.
func (u BudgetUse) High() bool { return u.Used*100 >= u.Budget*smsBudgetAlertPercent }

// SMSBudgetUse devolve o uso de cada janela do orçamento contando o SMS que
// acabou de ser gravado, com o histórico lido antes de gravar.
func (l Limits) SMSBudgetUse(h History) []BudgetUse {
	return []BudgetUse{
		{Window: "hour", Used: h.SMSLastHour + 1, Budget: l.SMSPerHour},
		{Window: "day", Used: h.SMSLastDay + 1, Budget: l.SMSPerDay},
	}
}

// Conversion é quantos celulares receberam SMS numa janela e quantos deles
// confirmaram um código (seção 3.8).
type Conversion struct {
	Destinations int
	Confirmed    int
}

// Mínimo de celulares e de conversão do alerta de SMS pumping (decisão
// 0022).
const (
	conversionMinDestinations = 20
	conversionMinPercent      = 30
)

// Low diz se a conversão está baixa o bastante para ser SMS pumping: pelo
// menos 20 celulares e menos de 30% confirmados.
func (c Conversion) Low() bool {
	return c.Destinations >= conversionMinDestinations &&
		c.Confirmed*100 < c.Destinations*conversionMinPercent
}

// limitFreesAt devolve quando o limite de max pedidos na janela volta a ter
// vaga, ou zero se já tem. requests vem do mais novo para o mais antigo.
func limitFreesAt(requests []time.Time, now time.Time, window time.Duration, maxRequests int) time.Time {
	inWindow := 0
	for _, t := range requests {
		if now.Sub(t) < window {
			inWindow++
		}
	}
	if inWindow < maxRequests {
		return time.Time{}
	}
	// Abre vaga quando o max-ésimo pedido mais novo sair da janela.
	return requests[maxRequests-1].Add(window)
}

func latest(times ...time.Time) time.Time {
	var last time.Time
	for _, t := range times {
		if t.After(last) {
			last = t
		}
	}
	return last
}
