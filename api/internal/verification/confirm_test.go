package verification

import (
	"errors"
	"testing"
	"time"
)

func TestValidCodeFormat(t *testing.T) {
	for code, want := range map[string]bool{
		"123456":  true,
		"004512":  true,
		"12345":   false,
		"1234567": false,
		"12345a":  false,
		"12 456":  false,
		"１２３４５６":  false, // números largos (Unicode) não valem
		"":        false,
	} {
		if got := validCodeFormat(code); got != want {
			t.Errorf("validCodeFormat(%q) = %v, esperado %v", code, got, want)
		}
	}
}

func TestDecide(t *testing.T) {
	now := time.Date(2027, 3, 10, 9, 5, 0, 0, time.UTC)
	sent := Verification{
		Purpose:   PurposeAppLogin,
		Status:    StatusSent,
		ExpiresAt: now.Add(5 * time.Minute),
	}
	with := func(change func(*Verification)) Verification {
		v := sent
		change(&v)
		return v
	}
	right := func(Verification) bool { return true }
	wrong := func(Verification) bool { return false }

	cases := []struct {
		name         string
		v            Verification
		purpose      Purpose
		matches      func(Verification) bool
		wantErr      error
		wantLeft     int // tentativas restantes, com *WrongCodeError
		wantStatus   Status
		wantAttempts int
	}{
		{
			name: "código certo", v: sent, matches: right,
			wantStatus: StatusConfirmed, wantAttempts: 1,
		},
		{
			name: "certo na 5ª tentativa", v: with(func(v *Verification) { v.Attempts = 4 }), matches: right,
			wantStatus: StatusConfirmed, wantAttempts: 5,
		},
		{
			name: "errado na 1ª", v: sent, matches: wrong,
			wantLeft: 4, wantStatus: StatusSent, wantAttempts: 1,
		},
		{
			name: "errado na 4ª", v: with(func(v *Verification) { v.Attempts = 3 }), matches: wrong,
			wantLeft: 1, wantStatus: StatusSent, wantAttempts: 4,
		},
		{
			name: "errado na 5ª bloqueia", v: with(func(v *Verification) { v.Attempts = 4 }), matches: wrong,
			wantErr: ErrCodeBlocked, wantStatus: StatusBlocked, wantAttempts: 5,
		},
		{
			name: "vencido não gasta tentativa", v: with(func(v *Verification) { v.ExpiresAt = now }), matches: right,
			wantErr: ErrCodeExpired, wantStatus: StatusSent,
		},
		{
			name: "já usado", v: with(func(v *Verification) { v.Status = StatusConfirmed; v.Attempts = 1 }), matches: right,
			wantErr: ErrCodeUsed, wantStatus: StatusConfirmed, wantAttempts: 1,
		},
		{
			name: "bloqueado", v: with(func(v *Verification) { v.Status = StatusBlocked; v.Attempts = 5 }), matches: right,
			wantErr: ErrCodeBlocked, wantStatus: StatusBlocked, wantAttempts: 5,
		},
		{
			name: "substituído", v: with(func(v *Verification) { v.Status = StatusReplaced }), matches: right,
			wantErr: ErrCodeReplaced, wantStatus: StatusReplaced,
		},
		{
			name: "envio falhou", v: with(func(v *Verification) { v.Status = StatusFailed }), matches: right,
			wantErr: ErrVerificationNotFound, wantStatus: StatusFailed,
		},
		{
			name: "ainda enviando", v: with(func(v *Verification) { v.Status = StatusSending }), matches: right,
			wantErr: ErrVerificationNotFound, wantStatus: StatusSending,
		},
		{
			name: "outra finalidade", v: sent, purpose: PurposePanelLogin, matches: right,
			wantErr: ErrVerificationNotFound, wantStatus: StatusSent,
		},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			purpose := tc.purpose
			if purpose == "" {
				purpose = PurposeAppLogin
			}
			got, err := DefaultLimits.Decide(tc.v, purpose, now, tc.matches)

			var wrongErr *WrongCodeError
			switch {
			case tc.wantLeft > 0:
				if !errors.As(err, &wrongErr) || wrongErr.Remaining != tc.wantLeft {
					t.Errorf("erro = %v, esperado código errado com %d restantes", err, tc.wantLeft)
				}
			case !errors.Is(err, tc.wantErr):
				t.Errorf("erro = %v, esperado %v", err, tc.wantErr)
			}
			if got.Status != tc.wantStatus || got.Attempts != tc.wantAttempts {
				t.Errorf("estado = %s com %d tentativas, esperado %s com %d",
					got.Status, got.Attempts, tc.wantStatus, tc.wantAttempts)
			}
		})
	}
}
