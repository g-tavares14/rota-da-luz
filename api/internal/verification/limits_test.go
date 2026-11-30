package verification

import (
	"errors"
	"net/netip"
	"slices"
	"testing"
	"time"
)

func TestLimitsCheck(t *testing.T) {
	now := time.Date(2027, 3, 10, 9, 0, 0, 0, time.UTC)
	ago := func(d time.Duration) time.Time { return now.Add(-d) }
	// times devolve n datas, a primeira há "first" e as outras a cada "step".
	times := func(n int, first, step time.Duration) []time.Time {
		out := make([]time.Time, n)
		for i := range out {
			out[i] = ago(first + time.Duration(i)*step)
		}
		return out
	}

	cases := []struct {
		name        string
		history     History
		wantTooSoon time.Time // ResendAt esperado
		wantTooMany time.Time // RetryAt esperado
	}{
		{
			name:    "primeiro pedido",
			history: History{Now: now},
		},
		{
			name: "reenvio antes de 60 s",
			history: History{
				Now:                 now,
				DestinationRequests: []time.Time{ago(18 * time.Second)},
				LastSentAt:          ago(18 * time.Second),
			},
			wantTooSoon: now.Add(42 * time.Second),
		},
		{
			name: "reenvio depois de 60 s",
			history: History{
				Now:                 now,
				DestinationRequests: []time.Time{ago(60 * time.Second)},
				LastSentAt:          ago(60 * time.Second),
			},
		},
		{
			name: "o último falhou: pode tentar de novo na hora",
			history: History{
				Now:                 now,
				DestinationRequests: []time.Time{ago(5 * time.Second), ago(3 * time.Minute)},
				LastSentAt:          ago(3 * time.Minute),
			},
		},
		{
			name: "4 na última hora",
			history: History{
				Now:                 now,
				DestinationRequests: times(4, 2*time.Minute, 5*time.Minute),
			},
		},
		{
			name: "5 na última hora",
			history: History{
				Now:                 now,
				DestinationRequests: times(5, 2*time.Minute, 5*time.Minute),
			},
			// O 5º mais novo foi há 22 min: sai da janela daqui a 38 min.
			wantTooMany: now.Add(38 * time.Minute),
		},
		{
			name: "5 na hora, mas o mais velho já saiu da janela",
			history: History{
				Now:                 now,
				DestinationRequests: times(5, 2*time.Minute, 15*time.Minute), // o último há 62 min
			},
		},
		{
			name: "10 no dia",
			history: History{
				Now:                 now,
				DestinationRequests: times(10, 2*time.Hour, time.Hour),
			},
			// O 10º mais novo foi há 11 h: sai da janela de 24 h daqui a 13 h.
			wantTooMany: now.Add(13 * time.Hour),
		},
		{
			name: "20 da mesma rede /64 na hora",
			history: History{
				Now:        now,
				IP:         netip.MustParseAddr("2001:db8:1:2::"),
				IPRequests: times(20, time.Minute, 2*time.Minute),
			},
			wantTooMany: now.Add(time.Hour - 39*time.Minute),
		},
		{
			name: "20 do mesmo IPv4 na hora: pode ser CGNAT",
			history: History{
				Now:        now,
				IP:         netip.MustParseAddr("203.0.113.7"),
				IPRequests: times(20, time.Minute, 2*time.Minute),
			},
		},
		{
			name: "100 do mesmo IPv4 na hora",
			history: History{
				Now:        now,
				IP:         netip.MustParseAddr("203.0.113.7"),
				IPRequests: times(100, 10*time.Second, 30*time.Second),
			},
			// O 100º mais novo foi há 10 s + 99 × 30 s = 49 min 40 s.
			wantTooMany: now.Add(time.Hour - 49*time.Minute - 40*time.Second),
		},
		{
			name: "100 da mesma rede /48 na hora, de /64 diferentes",
			history: History{
				Now:             now,
				IP:              netip.MustParseAddr("2001:db8:1:2::"),
				NetworkRequests: times(100, 10*time.Second, 30*time.Second),
			},
			wantTooMany: now.Add(time.Hour - 49*time.Minute - 40*time.Second),
		},
		{
			name: "limite passa na frente da espera de reenvio",
			history: History{
				Now:                 now,
				DestinationRequests: times(5, 10*time.Second, time.Minute),
				LastSentAt:          ago(10 * time.Second),
			},
			wantTooMany: now.Add(time.Hour - 4*time.Minute - 10*time.Second),
		},
	}

	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			err := DefaultLimits.Check(c.history)

			var tooSoon *ResendTooSoonError
			var tooMany *TooManyCodesError
			switch {
			case !c.wantTooSoon.IsZero():
				if !errors.As(err, &tooSoon) {
					t.Fatalf("erro = %v, esperado ResendTooSoonError", err)
				}
				if !tooSoon.ResendAt.Equal(c.wantTooSoon) || tooSoon.Wait != c.wantTooSoon.Sub(now) {
					t.Errorf("ResendAt = %v (espera %v), esperado %v", tooSoon.ResendAt, tooSoon.Wait, c.wantTooSoon)
				}
			case !c.wantTooMany.IsZero():
				if !errors.As(err, &tooMany) {
					t.Fatalf("erro = %v, esperado TooManyCodesError", err)
				}
				if !tooMany.RetryAt.Equal(c.wantTooMany) || tooMany.Wait != c.wantTooMany.Sub(now) {
					t.Errorf("RetryAt = %v (espera %v), esperado %v", tooMany.RetryAt, tooMany.Wait, c.wantTooMany)
				}
			default:
				if err != nil {
					t.Errorf("erro inesperado: %v", err)
				}
			}
		})
	}
}

func TestLimitsCheckSMSBudget(t *testing.T) {
	now := time.Date(2027, 3, 10, 9, 0, 0, 0, time.UTC)
	full := DefaultLimits.PerDestinationHour
	cases := []struct {
		name        string
		history     History
		wantBudget  bool
		wantTooMany bool
	}{
		{"e-mail não conta", History{Now: now}, false, false},
		{"um lugar na hora", History{Now: now, SMSLastHour: 199, SMSLastDay: 199}, false, false},
		{"hora esgotada", History{Now: now, SMSLastHour: 200, SMSLastDay: 200}, true, false},
		{"um lugar no dia", History{Now: now, SMSLastHour: 10, SMSLastDay: 999}, false, false},
		{"dia esgotado", History{Now: now, SMSLastHour: 10, SMSLastDay: 1000}, true, false},
		{"passou do orçamento com pedidos simultâneos", History{Now: now, SMSLastHour: 203, SMSLastDay: 203}, true, false},
		// Quem passou do limite do destino recebe o tempo de espera, e não
		// a sugestão do e-mail.
		{"limite do destino vem antes", History{
			Now:                 now,
			DestinationRequests: slices.Repeat([]time.Time{now.Add(-time.Minute)}, full),
			SMSLastHour:         200,
		}, false, true},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			err := DefaultLimits.Check(c.history)
			var tooMany *TooManyCodesError
			switch {
			case c.wantBudget:
				if !errors.Is(err, ErrSMSBudgetExhausted) || !errors.Is(err, ErrSendFailed) {
					t.Errorf("erro = %v, esperado o orçamento esgotado junto com a falha no envio", err)
				}
			case c.wantTooMany:
				if !errors.As(err, &tooMany) {
					t.Errorf("erro = %v, esperado TooManyCodesError", err)
				}
			default:
				if err != nil {
					t.Errorf("erro inesperado: %v", err)
				}
			}
		})
	}
}

func TestSMSBudgetUse(t *testing.T) {
	for _, c := range []struct {
		name          string
		history       History
		wantHigh      [2]bool
		wantExhausted [2]bool
	}{
		{"primeiro SMS", History{}, [2]bool{}, [2]bool{}},
		{"antes dos 80% da hora", History{SMSLastHour: 158, SMSLastDay: 158}, [2]bool{}, [2]bool{}},
		{"80% da hora", History{SMSLastHour: 159, SMSLastDay: 159}, [2]bool{true, false}, [2]bool{}},
		{"último lugar da hora", History{SMSLastHour: 199, SMSLastDay: 199}, [2]bool{true, false}, [2]bool{true, false}},
		{"80% do dia", History{SMSLastHour: 5, SMSLastDay: 799}, [2]bool{false, true}, [2]bool{}},
		{"passou do dia", History{SMSLastHour: 5, SMSLastDay: 1001}, [2]bool{false, true}, [2]bool{false, true}},
	} {
		t.Run(c.name, func(t *testing.T) {
			uses := DefaultLimits.SMSBudgetUse(c.history)
			if len(uses) != 2 || uses[0].Window != "hour" || uses[1].Window != "day" {
				t.Fatalf("janelas = %+v, esperado hour e day", uses)
			}
			for i, use := range uses {
				if use.High() != c.wantHigh[i] || use.Exhausted() != c.wantExhausted[i] {
					t.Errorf("%s: High = %v e Exhausted = %v, esperado %v e %v",
						use.Window, use.High(), use.Exhausted(), c.wantHigh[i], c.wantExhausted[i])
				}
			}
		})
	}
}

func TestConversionLow(t *testing.T) {
	for _, c := range []struct {
		conversion Conversion
		want       bool
	}{
		{Conversion{}, false},
		{Conversion{Destinations: 19, Confirmed: 0}, false},
		{Conversion{Destinations: 20, Confirmed: 5}, true},
		{Conversion{Destinations: 20, Confirmed: 6}, false},
		{Conversion{Destinations: 100, Confirmed: 29}, true},
		{Conversion{Destinations: 100, Confirmed: 80}, false},
	} {
		if got := c.conversion.Low(); got != c.want {
			t.Errorf("%+v: Low = %v, esperado %v", c.conversion, got, c.want)
		}
	}
}

func TestLimitsCheckWrongCodes(t *testing.T) {
	now := time.Date(2027, 3, 10, 9, 0, 0, 0, time.UTC)
	ago := func(d time.Duration) time.Time { return now.Add(-d) }
	cases := []struct {
		name      string
		wrong     []WrongCodes
		wantRetry time.Time
	}{
		{"nenhum erro", nil, time.Time{}},
		{"9 erros", []WrongCodes{{ago(time.Hour), 4}, {ago(3 * time.Hour), 5}}, time.Time{}},
		{"10 erros", []WrongCodes{{ago(time.Hour), 5}, {ago(3 * time.Hour), 5}}, ago(3 * time.Hour).Add(24 * time.Hour)},
		{"passa de 10 no meio", []WrongCodes{{ago(time.Hour), 2}, {ago(2 * time.Hour), 5}, {ago(3 * time.Hour), 5}, {ago(4 * time.Hour), 5}},
			ago(3 * time.Hour).Add(24 * time.Hour)},
		{"os de mais de 24 h não contam", []WrongCodes{{ago(time.Hour), 5}, {ago(24 * time.Hour), 5}}, time.Time{}},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			err := DefaultLimits.Check(History{Now: now, WrongCodes: c.wrong})
			var tooMany *TooManyCodesError
			if c.wantRetry.IsZero() {
				if err != nil {
					t.Errorf("erro inesperado: %v", err)
				}
				return
			}
			if !errors.As(err, &tooMany) {
				t.Fatalf("erro = %v, esperado TooManyCodesError", err)
			}
			if !tooMany.RetryAt.Equal(c.wantRetry) || tooMany.Wait != c.wantRetry.Sub(now) {
				t.Errorf("RetryAt = %v (espera %v), esperado %v", tooMany.RetryAt, tooMany.Wait, c.wantRetry)
			}
		})
	}
}
