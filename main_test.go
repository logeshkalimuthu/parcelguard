package main

import (
	"github.com/logeshkalimuthu/parcelguard/gate"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

func init() { logger = slog.New(slog.NewJSONHandler(io.Discard, nil)) }
func TestRehearsal(t *testing.T) {
	for _, tc := range []struct{ fault, verdict, serving string }{
		{"clean", "promoted", "green"}, {"heavy", "rolled back", "blue"},
		{"overcharge", "blocked", "blue"}, {"outage", "blocked", "blue"}, {"slow", "blocked", "blue"},
	} {
		t.Run(tc.fault, func(t *testing.T) {
			r := rehearse(tc.fault)
			if r.Verdict != tc.verdict || r.Serving != tc.serving || (r.Serving == "blue" && !r.Recovered) {
				t.Fatalf("%+v", r)
			}
		})
	}
}
func TestProbeFailsClosed(t *testing.T) {
	good := httptest.NewServer(newApp("blue", "", false).routes())
	defer good.Close()
	if _, ok := gate.CheckRevision(good.URL, "preview", "green"); ok {
		t.Fatal("wrong revision passed")
	}
	s := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) { w.Write([]byte("oops")) }))
	if _, ok := gate.Check(s.URL, "preview"); ok {
		t.Fatal("invalid JSON passed")
	}
	s.Close()
	if _, ok := gate.Check(s.URL, "active"); ok {
		t.Fatal("unreachable host passed")
	}
}
func TestAPI(t *testing.T) {
	a := newApp("unit", "", false)
	router := a.routes()
	post := func(path, body, content string) int {
		r := httptest.NewRequest("POST", path, strings.NewReader(body))
		r.Header.Set("Content-Type", content)
		w := httptest.NewRecorder()
		router.ServeHTTP(w, r)
		return w.Code
	}
	for _, tc := range []struct {
		body   string
		status int
	}{
		{`{"to":"BLR","grams":1,"service":"standard"}`, 200},
		{`{"to":"DEL","grams":0,"service":"express"}`, 422},
		{`{"grams":1.1}`, 400}, {`{}{}`, 400}, {`{"x":5}`, 400}, {strings.Repeat(" ", 2200) + "{}", 400},
	} {
		if got := post("/api/quote", tc.body, "application/json"); got != tc.status {
			t.Errorf("status %d want %d", got, tc.status)
		}
	}
	if post("/api/quote", "{}", "text/plain") != 415 {
		t.Fatal("wrong content type accepted")
	}
	if post("/api/rehearse", "{}", "application/json") == 200 {
		t.Fatal("public lab enabled")
	}
	a.ready.Store(false)
	for path, status := range map[string]int{"/healthz": 200, "/readyz": 503, "/metrics": 200, "/": 200} {
		w := httptest.NewRecorder()
		router.ServeHTTP(w, httptest.NewRequest("GET", path, nil))
		if w.Code != status || w.Header().Get("Content-Security-Policy") == "" {
			t.Error(path, w.Code)
		}
		if path == "/metrics" && !strings.Contains(w.Body.String(), `parcel_quotes_total{outcome="ok",release="unit"} 1`) {
			t.Error("missing metric")
		}
	}
}
