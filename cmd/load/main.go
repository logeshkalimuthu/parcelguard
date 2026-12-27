// Command load sends bounded synthetic traffic to a fixed quote endpoint.
package main

import (
	"context"
	"flag"
	"fmt"
	"io"
	"net/http"
	"os"
	"sort"
	"strings"
	"sync"
	"time"
)

func main() {
	url := flag.String("url", "http://127.0.0.1:8080", "service URL")
	duration := flag.Duration("duration", 5*time.Second, "test duration (at most 3m)")
	workers := flag.Int("workers", 4, "concurrent clients (1-32)")
	flag.Parse()
	if *workers < 1 || *workers > 32 || *duration <= 0 || *duration > 3*time.Minute {
		flag.Usage()
		os.Exit(2)
	}
	ctx, cancel := context.WithTimeout(context.Background(), *duration)
	defer cancel()
	var wg sync.WaitGroup
	var mu sync.Mutex
	var times []time.Duration
	failed := 0
	transport := http.DefaultTransport.(*http.Transport).Clone()
	transport.MaxIdleConnsPerHost = *workers
	defer transport.CloseIdleConnections()
	c := &http.Client{Timeout: 2 * time.Second, Transport: transport}
	start := time.Now()
	for i := 0; i < *workers; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			for ctx.Err() == nil {
				t := time.Now()
				r, err := c.Post(*url+"/api/quote", "application/json", strings.NewReader(`{"to":"BLR","service":"standard","grams":500}`))
				ok := false
				if err == nil {
					b, e := io.ReadAll(io.LimitReader(r.Body, 4096))
					r.Body.Close()
					ok = e == nil && r.StatusCode == 200 && strings.Contains(string(b), `"totalPaise":5310,`)
				}
				mu.Lock()
				if !ok {
					failed++
				}
				times = append(times, time.Since(t))
				mu.Unlock()
			}
		}()
	}
	wg.Wait()
	elapsed := time.Since(start)
	sort.Slice(times, func(i, j int) bool { return times[i] < times[j] })
	n := len(times)
	if n == 0 {
		os.Exit(1)
	}
	fmt.Printf("requests=%d failed=%d rate=%.1f/s p95=%s p99=%s\n", n, failed, float64(n)/elapsed.Seconds(), times[(n-1)*95/100], times[(n-1)*99/100])
	if failed > 0 {
		os.Exit(1)
	}
}
