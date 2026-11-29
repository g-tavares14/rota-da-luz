package httpapi

import (
	"bytes"
	"context"
	"errors"
	"net/http"
	"net/http/httptest"
	"net/netip"
	"reflect"
	"testing"
	"time"
	"uuid"

	"github.com/g-tavares14/rota-da-luz/api/internal/profile"
	"github.com/g-tavares14/rota-da-luz/api/internal/session"
)

// fakeSessions cumpre AppSessions e guarda o que recebeu.
type fakeSessions struct {
	current session.Current
	err     error

	calls   int
	gotHash []byte

	issued     session.Issued
	refreshErr error
	gotRefresh string

	logoutErr   error
	logoutCalls int
	gotLogout   session.Current
}

func (f *fakeSessions) Logout(_ context.Context, current session.Current) error {
	f.logoutCalls++
	f.gotLogout = current
	return f.logoutErr
}

func (f *fakeSessions) Refresh(_ context.Context, refreshToken string) (session.Issued, error) {
	f.gotRefresh = refreshToken
	return f.issued, f.refreshErr
}

func (f *fakeSessions) AppSessionByAccessHash(_ context.Context, accessHash []byte) (session.Current, error) {
	f.calls++
	f.gotHash = accessHash
	return f.current, f.err
}

// fakeProfiles cumpre Profiles e guarda o que recebeu.
type fakeProfiles struct {
	profile profile.Profile
	err     error

	calls      int
	gotAccount uuid.UUID

	saves        int
	gotSaveOwner session.AccountDetails
	gotInput     profile.Input
}

func (f *fakeProfiles) SaveProfile(_ context.Context, account session.AccountDetails, in profile.Input) (session.AccountDetails, profile.Profile, error) {
	f.saves++
	f.gotSaveOwner = account
	f.gotInput = in
	account.ProfileComplete = f.err == nil
	return account, f.profile, f.err
}

func (f *fakeProfiles) ProfileByAccount(_ context.Context, accountID uuid.UUID) (profile.Profile, error) {
	f.calls++
	f.gotAccount = accountID
	return f.profile, f.err
}

// testProfile é o perfil da especificação do cadastro (seção 7).
var testProfile = profile.Profile{
	Input: profile.Input{
		FullName:         "Ana Paula Ribeiro",
		CPF:              "52998224725",
		EmergencyContact: profile.Contact{Name: "Marcos (irmão)", Phone: "+5512998765432"},
		TravelMode:       profile.TravelWalk,
	},
	CPFMasked: "•••.982.247-••",
	// A hora sai em UTC mesmo que o banco devolva em outro fuso.
	UpdatedAt: time.Date(2027, 3, 10, 6, 5, 0, 0, time.FixedZone("-03", -3*60*60)),
}

// testProfileJSON é o testProfile como a API devolve.
var testProfileJSON = map[string]any{
	"full_name":         "Ana Paula Ribeiro",
	"cpf":               "52998224725",
	"cpf_masked":        "•••.982.247-••",
	"emergency_contact": map[string]any{"name": "Marcos (irmão)", "phone": "+5512998765432"},
	"travel_mode":       "walk",
	"updated_at":        "2027-03-10T09:05:00Z",
}

// testTokens são tokens com o formato de verdade.
func testTokens(t *testing.T) session.Tokens {
	t.Helper()
	_, tokens := session.NewAppSession(netip.MustParseAddr("203.0.113.7"), "teste", session.DefaultAppPolicy)
	return tokens
}

func getMe(t *testing.T, sessions AppSessions, profiles Profiles, authorization string) *httptest.ResponseRecorder {
	t.Helper()
	router := NewRouter(fakeDB{}, nil, sessions, profiles, discardLog)
	req := httptest.NewRequest(http.MethodGet, "/v1/me", nil)
	if authorization != "" {
		req.Header.Set("Authorization", authorization)
	}
	rec := httptest.NewRecorder()
	router.ServeHTTP(rec, req)
	return rec
}

func TestMeOK(t *testing.T) {
	tokens := testTokens(t)
	accountID := uuid.MustParse("5f1c2a3b-4c5d-4e6f-8a9b-0c1d2e3f4a5b")
	sessions := &fakeSessions{current: session.Current{
		ID:      uuid.NewV4(),
		Account: session.AccountDetails{ID: accountID, Phone: "+5512991234567", ProfileComplete: true},
	}}
	profiles := &fakeProfiles{profile: testProfile}

	for _, scheme := range []string{"Bearer", "bearer"} {
		rec := getMe(t, sessions, profiles, scheme+" "+tokens.Access)
		if rec.Code != http.StatusOK {
			t.Fatalf("%s: status = %d, esperado 200; corpo: %s", scheme, rec.Code, rec.Body)
		}
		if got := rec.Header().Get("Cache-Control"); got != "no-store" {
			t.Errorf("Cache-Control = %q, esperado no-store", got)
		}
		want := map[string]any{
			"account": map[string]any{
				"id":               accountID.String(),
				"phone":            "+5512991234567",
				"email":            nil,
				"profile_complete": true,
			},
			"profile": testProfileJSON,
		}
		if body := decode[map[string]any](t, rec); !reflect.DeepEqual(body, want) {
			t.Errorf("corpo = %v, esperado %v", body, want)
		}
	}
	if profiles.gotAccount != accountID {
		t.Errorf("leu o perfil da conta %v, esperado %v", profiles.gotAccount, accountID)
	}
	if !bytes.Equal(sessions.gotHash, session.Hash(tokens.Access)) {
		t.Error("o banco não recebeu o SHA-256 do token de acesso")
	}
}

func TestMeWithoutProfile(t *testing.T) {
	authorization := "Bearer " + testTokens(t).Access
	for _, tc := range []struct {
		name       string
		complete   bool
		err        error
		wantLookup bool
	}{
		// Sem cadastro, nem vai ao banco de novo.
		{"cadastro incompleto", false, errors.New("não devia ler o perfil"), false},
		{"perfil não encontrado", true, profile.ErrNotFound, true},
	} {
		t.Run(tc.name, func(t *testing.T) {
			account := session.AccountDetails{ID: uuid.NewV4(), Email: "ana@example.com", ProfileComplete: tc.complete}
			profiles := &fakeProfiles{err: tc.err}
			rec := getMe(t, &fakeSessions{current: session.Current{Account: account}}, profiles, authorization)
			if rec.Code != http.StatusOK {
				t.Fatalf("status = %d, esperado 200; corpo: %s", rec.Code, rec.Body)
			}
			body := decode[map[string]any](t, rec)
			if p, ok := body["profile"]; !ok || p != nil {
				t.Errorf("profile = %v (presente: %v), esperado null", p, ok)
			}
			if got := profiles.calls > 0; got != tc.wantLookup {
				t.Errorf("leu o perfil = %v, esperado %v", got, tc.wantLookup)
			}
		})
	}
}

func TestMeProfileError(t *testing.T) {
	// Um perfil que não abre não pode parecer um cadastro por fazer.
	account := session.AccountDetails{ID: uuid.NewV4(), ProfileComplete: true}
	rec := getMe(t, &fakeSessions{current: session.Current{Account: account}},
		&fakeProfiles{err: errors.New("banco fora")}, "Bearer "+testTokens(t).Access)
	if rec.Code != http.StatusInternalServerError {
		t.Fatalf("status = %d, esperado 500; corpo: %s", rec.Code, rec.Body)
	}
	if body := decode[errorResponse](t, rec); body.Error != "internal_error" {
		t.Errorf("error = %q, esperado internal_error", body.Error)
	}
}

func TestMeUnauthorized(t *testing.T) {
	tokens := testTokens(t)
	for _, tc := range []struct {
		name          string
		authorization string
		err           error
		wantLookup    bool
	}{
		{"sem cabeçalho", "", nil, false},
		{"sem esquema", tokens.Access, nil, false},
		{"outro esquema", "Basic " + tokens.Access, nil, false},
		{"esquema sem token", "Bearer ", nil, false},
		{"token de renovação", "Bearer " + tokens.Refresh, nil, false},
		{"token curto", "Bearer rdl_at_abc", nil, false},
		{"fora do base64url", "Bearer " + tokens.Access[:len(tokens.Access)-1] + "+", nil, false},
		{"sessão não encontrada", "Bearer " + tokens.Access, session.ErrNotFound, true},
	} {
		t.Run(tc.name, func(t *testing.T) {
			sessions := &fakeSessions{err: tc.err}
			rec := getMe(t, sessions, nil, tc.authorization)
			if rec.Code != http.StatusUnauthorized {
				t.Fatalf("status = %d, esperado 401; corpo: %s", rec.Code, rec.Body)
			}
			if got := rec.Header().Get("WWW-Authenticate"); got != "Bearer" {
				t.Errorf("WWW-Authenticate = %q, esperado Bearer", got)
			}
			body := decode[errorResponse](t, rec)
			if body.Error != "unauthorized" || body.Message != msgUnauthorized {
				t.Errorf("corpo = %+v, esperado unauthorized", body)
			}
			if got := sessions.calls > 0; got != tc.wantLookup {
				t.Errorf("foi ao banco = %v, esperado %v", got, tc.wantLookup)
			}
		})
	}
}

func TestMeDatabaseError(t *testing.T) {
	// O banco fora do ar não pode tirar o peregrino da conta: 500, não 401.
	sessions := &fakeSessions{err: errors.New("conexão recusada")}
	rec := getMe(t, sessions, nil, "Bearer "+testTokens(t).Access)
	if rec.Code != http.StatusInternalServerError {
		t.Fatalf("status = %d, esperado 500; corpo: %s", rec.Code, rec.Body)
	}
	if body := decode[errorResponse](t, rec); body.Error != "internal_error" {
		t.Errorf("error = %q, esperado internal_error", body.Error)
	}
}

func TestMeOnlyAcceptsGET(t *testing.T) {
	router := NewRouter(fakeDB{}, nil, &fakeSessions{}, nil, discardLog)
	req := httptest.NewRequest(http.MethodPost, "/v1/me", nil)
	rec := httptest.NewRecorder()
	router.ServeHTTP(rec, req)
	if rec.Code != http.StatusMethodNotAllowed {
		t.Errorf("status = %d, esperado 405", rec.Code)
	}
}
