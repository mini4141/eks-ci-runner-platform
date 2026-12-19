// Command sample-app is the tiny HTTP service the platform builds and delivers to both clusters.
package main

import (
	"encoding/json"
	"fmt"
	"log/slog"
	"net/http"
	"os"
	"sync/atomic"
)

// version is set at build time with -ldflags "-X main.version=...", VERSION overrides it.
var version = "dev"

var requests atomic.Int64

func handler() http.Handler {
	v := version
	if env := os.Getenv("VERSION"); env != "" {
		v = env
	}
	cluster := os.Getenv("CLUSTER_NAME")
	mux := http.NewServeMux()
	mux.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
		requests.Add(1)
		w.Header().Set("Content-Type", "application/json")
		json.NewEncoder(w).Encode(map[string]string{"app": "sample-app", "version": v, "cluster": cluster})
	})
	mux.HandleFunc("/healthz", func(w http.ResponseWriter, r *http.Request) { w.Write([]byte("ok")) })
	mux.HandleFunc("/metrics", func(w http.ResponseWriter, r *http.Request) {
		fmt.Fprintf(w, "# TYPE sample_app_requests_total counter\nsample_app_requests_total %d\n", requests.Load())
		fmt.Fprintf(w, "# TYPE sample_app_info gauge\nsample_app_info{version=%q} 1\n", v)
	})
	return mux
}

func main() {
	logger := slog.New(slog.NewJSONHandler(os.Stdout, nil))
	addr := ":8080"
	logger.Info("listening", "addr", addr, "version", version)
	if err := http.ListenAndServe(addr, handler()); err != nil {
		logger.Error("server stopped", "err", err)
		os.Exit(1)
	}
}
