package httpapi

import (
	"context"
	"net/http/httptest"
	"strings"
	"testing"
	"uuid"

	"github.com/g-tavares14/rota-da-luz/api/internal/stamp"
)

type stampFake struct{}

func (stampFake) EndWalk(context.Context, uuid.UUID, uuid.UUID) error { return nil }

func (stampFake) Save(_ context.Context, _ uuid.UUID, items []stamp.Item) ([]stamp.Result, error) {
	return []stamp.Result{{ID: items[0].ID, Status: "accepted"}}, nil
}
func TestStamps(t *testing.T) {
	router := NewRouter(fakeDB{}, nil, &fakeSessions{}, nil, nil, discardLog, WithStamps(stampFake{}, nil))
	token := "Bearer " + testTokens(t).Access
	const body = `{"items":[{"id":"019372a4-1f0e-7c3a-9b1d-2f6e8a4c5d10","type":"stamp","recorded_at":"2026-12-12T12:00:00Z","data":{"point":"guararema","version":1,"provisional":true,"method":"gps","distance_m":23.5,"accuracy_m":8}},{}]}`
	for _, path := range []string{"/v1/outbox", "/v1/stamps"} {
		for _, tc := range []struct {
			auth, body string
			want       int
		}{{token, body, 200}, {"", body, 401}, {token, "{}", 400}, {token, strings.Repeat("a", 262145), 413}} {
			req := httptest.NewRequest("POST", path, strings.NewReader(tc.body))
			req.Header.Set("Content-Type", "application/json")
			req.Header.Set("Authorization", tc.auth)
			rec := httptest.NewRecorder()
			router.ServeHTTP(rec, req)
			if rec.Code != tc.want || (tc.want == 200 && (!strings.Contains(rec.Body.String(), "accepted") || !strings.Contains(rec.Body.String(), "rejected"))) {
				t.Fatal(rec.Code, rec.Body.String())
			}
		}
	}
}
