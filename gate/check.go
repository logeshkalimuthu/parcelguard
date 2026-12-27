// Package gate is deliberately independent of the implementation of Price.
// Golden responses are release policy. Review them separately from a rate change.
package gate

import (
	"bytes"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"time"
)

type Result struct {
	Name   string  `json:"name"`
	Pass   bool    `json:"pass"`
	Detail string  `json:"detail"`
	Millis float64 `json:"ms"`
}
type fixture struct {
	name, body  string
	total, days int
}

var cases = []fixture{
	{"Base fare", `{"to":"BLR","grams":500,"service":"standard"}`, 5310, 2},
	{"Weight boundary", `{"to":"HYD","grams":501,"service":"standard"}`, 8614, 3},
	{"Express delivery", `{"to":"BOM","grams":2000,"service":"express"}`, 21358, 2},
	{"Long-haul tariff", `{"to":"DEL","grams":2500,"service":"standard"}`, 21594, 5},
	{"Heavy express", `{"to":"DEL","grams":30000,"service":"express"}`, 170864, 3},
}

func Check(url, phase string) ([]Result, bool) {
	return CheckRevision(url, phase, "")
}

func CheckRevision(url, phase, revision string) ([]Result, bool) {
	client := &http.Client{Timeout: 2 * time.Second, CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }}
	defer client.CloseIdleConnections()
	// DNS and connection establishment have their own bounded readiness gate.
	// Reuse that connection for the independent quote latency checks.
	start := time.Now()
	ready, err := client.Get(url + "/readyz")
	if err == nil {
		_, err = io.Copy(io.Discard, io.LimitReader(ready.Body, 4096))
		ready.Body.Close()
	}
	if err != nil || ready.StatusCode != http.StatusOK || (revision != "" && ready.Header.Get("X-Parcel-Release") != revision) {
		return []Result{{Name: "Readiness", Detail: "Unreachable, draining or wrong revision", Millis: float64(time.Since(start).Microseconds()) / 1000}}, false
	}
	n := len(cases)
	if phase == "preview" {
		n--
	}
	results := make([]Result, 0, n)
	all := true
	for _, c := range cases[:n] {
		start := time.Now()
		r := Result{Name: c.name, Detail: "Request failed"}
		resp, err := client.Post(url+"/api/quote", "application/json", bytes.NewBufferString(c.body))
		if err == nil {
			var got struct {
				Total int `json:"totalPaise"`
				Days  int `json:"days"`
			}
			err = json.NewDecoder(io.LimitReader(resp.Body, 4096)).Decode(&got)
			resp.Body.Close()
			r.Detail = fmt.Sprintf("HTTP %d · expected %d paise / %dd, got %d / %dd", resp.StatusCode, c.total, c.days, got.Total, got.Days)
			r.Pass = err == nil && resp.StatusCode == 200 && got.Total == c.total && got.Days == c.days
			if revision != "" && resp.Header.Get("X-Parcel-Release") != revision {
				r.Pass = false
				r.Detail = "Wrong release"
			}
		}
		elapsed := time.Since(start)
		r.Millis = float64(elapsed.Microseconds()) / 1000
		if elapsed > 750*time.Millisecond {
			r.Pass = false
			r.Detail = "Over 750 ms · " + r.Detail
		}
		if r.Pass {
			r.Detail = fmt.Sprintf("₹%.2f · %d days", float64(c.total)/100, c.days)
		}
		results = append(results, r)
		all = all && r.Pass
	}
	return results, all
}
