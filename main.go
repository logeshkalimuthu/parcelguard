package main

import (
	"context"
	"embed"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"log/slog"
	"mime"
	"net"
	"net/http"
	"net/http/httptest"
	"os"
	"os/signal"
	"sync/atomic"
	"syscall"
	"time"

	"github.com/logeshkalimuthu/parcelguard/gate"
	"github.com/logeshkalimuthu/parcelguard/pricing"
	"github.com/prometheus/client_golang/prometheus"
	"github.com/prometheus/client_golang/prometheus/promhttp"
)

//go:embed web
var pages embed.FS

var version = "local"
var logger = slog.New(slog.NewJSONHandler(os.Stdout, nil))

type app struct {
	release, fault string
	lab            bool
	ready, busy    atomic.Bool
	count          *prometheus.CounterVec
	duration       prometheus.Histogram
	decisions      *prometheus.CounterVec
	metrics        http.Handler
}

func newApp(release, fault string, lab bool) *app {
	a := &app{release: release, fault: fault, lab: lab}
	reg := prometheus.NewRegistry()
	labels := prometheus.Labels{"release": release}
	a.count = prometheus.NewCounterVec(prometheus.CounterOpts{Name: "parcel_quotes_total", Help: "Quote requests by outcome.", ConstLabels: labels}, []string{"outcome"})
	a.duration = prometheus.NewHistogram(prometheus.HistogramOpts{Name: "parcel_quote_seconds", Help: "Time spent serving quotes.", ConstLabels: labels, Buckets: []float64{.001, .005, .01, .025, .05, .1, .25, .5, .75, 1, 2}})
	a.decisions = prometheus.NewCounterVec(prometheus.CounterOpts{Name: "parcel_rehearsals_total", Help: "Local release rehearsals by verdict."}, []string{"verdict"})
	for _, s := range []string{"ok", "invalid", "error"} {
		a.count.WithLabelValues(s)
	}
	reg.MustRegister(a.count, a.duration, a.decisions, prometheus.NewGoCollector())
	a.metrics = promhttp.HandlerFor(reg, promhttp.HandlerOpts{})
	a.ready.Store(true)
	return a
}
func respond(w http.ResponseWriter, status int, v any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(v)
}
func decode(w http.ResponseWriter, r *http.Request, out any) bool {
	t, _, _ := mime.ParseMediaType(r.Header.Get("Content-Type"))
	if t != "application/json" {
		respond(w, 415, "use application/json")
		return false
	}
	d := json.NewDecoder(http.MaxBytesReader(w, r.Body, 2048))
	d.DisallowUnknownFields()
	if d.Decode(out) != nil || d.Decode(new(any)) != io.EOF {
		respond(w, 400, "invalid JSON payload")
		return false
	}
	return true
}
func (a *app) quote(w http.ResponseWriter, r *http.Request) {
	start := time.Now()
	outcome := "invalid"
	defer func() {
		duration := time.Since(start)
		a.count.WithLabelValues(outcome).Inc()
		a.duration.Observe(duration.Seconds())
		logger.Info("quote", "release", a.release, "outcome", outcome, "us", duration.Microseconds())
	}()
	var p pricing.Parcel
	if !decode(w, r, &p) {
		return
	}
	q, err := pricing.Price(p)
	if err != nil {
		respond(w, 422, err.Error())
		return
	}
	switch a.fault {
	case "overcharge":
		q.Total += 1000
	case "heavy":
		if p.Grams > 20000 && p.Service == "express" {
			q.Total += 1000
		}
	case "slow":
		time.Sleep(850 * time.Millisecond)
	case "outage":
		outcome = "error"
		respond(w, 503, "unavailable")
		return
	}
	outcome = "ok"
	respond(w, 200, q)
}

type report struct {
	Preview   []gate.Result `json:"preview"`
	Active    []gate.Result `json:"active"`
	Verdict   string        `json:"verdict"`
	Serving   string        `json:"serving"`
	Recovered bool          `json:"recovered"`
}

// The lab uses private, ephemeral loopback servers. The caller may select a
// known scenario, never a URL, image, shell command or deployment target.
func rehearse(fault string) report {
	stable := httptest.NewServer(newApp("blue", "", false).routes())
	defer stable.Close()
	green := httptest.NewServer(newApp("green", fault, false).routes())
	defer green.Close()
	var target atomic.Pointer[httptest.Server]
	target.Store(stable)
	router := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		target.Load().Config.Handler.ServeHTTP(w, r)
	}))
	defer router.Close()
	result := report{Serving: "blue", Verdict: "blocked"}
	var pass bool
	result.Preview, pass = gate.Check(green.URL, "preview")
	if pass {
		target.Store(green)
		result.Active, pass = gate.Check(router.URL, "active")
		if pass {
			result.Serving = "green"
			result.Verdict = "promoted"
			return result
		}
		target.Store(stable)
		result.Verdict = "rolled back"
	}
	_, result.Recovered = gate.Check(router.URL, "active")
	if !result.Recovered {
		result.Verdict = "recovery failed"
	}
	return result
}
func (a *app) drill(w http.ResponseWriter, r *http.Request) {
	var input struct {
		Scenario string `json:"scenario"`
	}
	if !decode(w, r, &input) {
		return
	}
	switch input.Scenario {
	case "clean", "overcharge", "heavy", "slow":
	default:
		respond(w, 422, "invalid scenario")
		return
	}
	if !a.busy.CompareAndSwap(false, true) {
		respond(w, 409, "A rehearsal is running")
		return
	}
	defer a.busy.Store(false)
	result := rehearse(input.Scenario)
	a.decisions.WithLabelValues(result.Verdict).Inc()
	respond(w, 200, result)
}
func (a *app) routes() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("GET /healthz", func(w http.ResponseWriter, r *http.Request) { fmt.Fprintln(w, "ok") })
	mux.HandleFunc("GET /readyz", func(w http.ResponseWriter, r *http.Request) {
		if !a.ready.Load() {
			http.Error(w, "draining", 503)
			return
		}
		fmt.Fprintln(w, "ready")
	})
	mux.HandleFunc("GET /api/info", func(w http.ResponseWriter, r *http.Request) {
		respond(w, 200, map[string]any{"release": a.release, "lab": a.lab})
	})
	mux.HandleFunc("POST /api/quote", a.quote)
	if a.lab {
		mux.HandleFunc("POST /api/rehearse", a.drill)
	}
	mux.Handle("GET /metrics", a.metrics)
	static, _ := fs.Sub(pages, "web")
	mux.Handle("GET /", http.FileServerFS(static))
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Security-Policy", "default-src 'self'; object-src 'none'; base-uri 'none'; frame-ancestors 'none'")
		w.Header().Set("X-Content-Type-Options", "nosniff")
		w.Header().Set("X-Parcel-Release", a.release)
		mux.ServeHTTP(w, r)
	})
}
func main() {
	if len(os.Args) > 1 && os.Args[1] == "verify" {
		if len(os.Args) != 4 || (os.Args[3] != "preview" && os.Args[3] != "active") {
			fmt.Fprintln(os.Stderr, "verify URL preview|active")
			os.Exit(2)
		}
		results, ok := gate.CheckRevision(os.Args[2], os.Args[3], os.Getenv("EXPECTED_RELEASE"))
		_ = json.NewEncoder(os.Stdout).Encode(results)
		if !ok {
			os.Exit(1)
		}
		return
	}
	addr := os.Getenv("LISTEN")
	if addr == "" {
		addr = "127.0.0.1:8080"
	}
	host, _, _ := net.SplitHostPort(addr)
	lab := net.ParseIP(host).IsLoopback()
	if v := os.Getenv("RELEASE"); v != "" {
		version = v
	}
	a := newApp(version, os.Getenv("DRILL_FAULT"), lab)
	srv := &http.Server{Addr: addr, Handler: a.routes(), ReadHeaderTimeout: 3 * time.Second, ReadTimeout: 5 * time.Second, WriteTimeout: 30 * time.Second, IdleTimeout: 60 * time.Second, MaxHeaderBytes: 16384}
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()
	done := make(chan struct{})
	go func() {
		<-ctx.Done()
		a.ready.Store(false)
		time.Sleep(3 * time.Second)
		timeout, cancel := context.WithTimeout(context.Background(), 10*time.Second)
		defer cancel()
		if err := srv.Shutdown(timeout); err != nil {
			logger.Error("drain", "error", err)
		}
		close(done)
	}()
	logger.Info("listen", "addr", addr, "release", version, "lab", lab)
	if err := srv.ListenAndServe(); !errors.Is(err, http.ErrServerClosed) {
		logger.Error("serve", "error", err)
		os.Exit(1)
	}
	<-done
}
