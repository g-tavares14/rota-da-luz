package incident

import (
	"encoding/json"
	"testing"
	"time"
	"uuid"
)

func TestReading(t *testing.T) {
	now := time.Date(2026, 12, 13, 12, 0, 0, 0, time.UTC)
	for _, tc := range []struct {
		position, battery string
		gps, power        bool
	}{
		{`{"lat":0,"lon":0,"accuracy_m":4,"recorded_at":"2026-12-13T11:55:00Z"}`, "0", true, true},
		{`{"lat":90,"lon":-180,"accuracy_m":4,"recorded_at":"2026-12-13T12:00:00Z"}`, "101", true, false},
		{`{"lat":0,"lon":0,"accuracy_m":4,"recorded_at":"2026-12-13T11:54:59Z"}`, "100", false, true},
		{`{"lat":0,"lon":0,"accuracy_m":4,"recorded_at":"2026-12-13T12:00:01Z"}`, "null", false, false},
		{`{"lat":91,"lon":0,"accuracy_m":4,"recorded_at":"2026-12-13T12:00:00Z"}`, "-1", false, false},
		{`{"lat":0,"accuracy_m":4,"recorded_at":"2026-12-13T12:00:00Z"}`, "12.5", false, false},
		{`{"lat":0,"lon":0,"accuracy_m":0,"recorded_at":"2026-12-13T12:00:00Z"}`, "32", false, true},
		{`"sem GPS"`, `"sem carga"`, false, false},
	} {
		r := Request{Position: json.RawMessage(tc.position), Battery: json.RawMessage(tc.battery)}.Reading(now)
		if (r.At != nil) != tc.gps || (r.Battery != nil) != tc.power {
			t.Fatalf("medidas: %+v", tc)
		}
	}
	if _, ok := ParseID(uuid.NewV4().String()); ok {
		t.Fatal("aceitou UUID v4")
	}
	if _, ok := ParseID(uuid.NewV7().String()); !ok {
		t.Fatal("recusou UUID v7")
	}
}
