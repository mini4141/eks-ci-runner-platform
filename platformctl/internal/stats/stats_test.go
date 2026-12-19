package stats

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

func TestConsumeAggregatesBuildEventsFromBridge(t *testing.T) {
	polls := 0
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch {
		case r.Method == http.MethodPost && r.URL.Path == "/consumers/g":
			json.NewEncoder(w).Encode(map[string]string{"instance_id": "c1", "base_uri": "http://" + r.Host + "/consumers/g/instances/c1"})
		case r.Method == http.MethodPost && r.URL.Path == "/consumers/g/instances/c1/subscription":
			w.WriteHeader(http.StatusNoContent)
		case r.Method == http.MethodGet && r.URL.Path == "/consumers/g/instances/c1/records":
			polls++
			if polls == 1 {
				w.Write([]byte(`[
				 {"topic":"build-events","value":{"repo":"o/r","run_id":1,"job":"burst-1","status":"success","queued_s":10,"duration_s":40,"ts":"2026-12-19T06:00:00Z"}},
				 {"topic":"build-events","value":{"repo":"o/r","run_id":1,"job":"burst-2","status":"success","queued_s":30,"duration_s":50,"ts":"2026-12-19T06:00:01Z"}},
				 {"topic":"build-events","value":{"repo":"o/r","run_id":2,"job":"build","status":"failure","queued_s":20,"duration_s":90,"ts":"2026-12-19T06:00:02Z"}}]`))
				return
			}
			w.Write([]byte(`[]`))
		case r.Method == http.MethodDelete && r.URL.Path == "/consumers/g/instances/c1":
			w.WriteHeader(http.StatusNoContent)
		default:
			http.NotFound(w, r)
		}
	}))
	defer srv.Close()

	s, err := Consume(Bridge{URL: srv.URL, Group: "g", HTTP: srv.Client()}, "build-events")
	if err != nil {
		t.Fatal(err)
	}
	if s.Jobs != 3 || s.ByStatus["success"] != 2 || s.ByStatus["failure"] != 1 {
		t.Fatalf("unexpected counts %+v", s)
	}
	if s.QueuedAvg != 20 || s.QueuedMax != 30 || s.DurationAvg != 60 {
		t.Fatalf("unexpected timings %+v", s)
	}
	if !strings.Contains(s.Report(), "jobs: 3") {
		t.Fatalf("report:\n%s", s.Report())
	}
}

func TestConsumeWaitsForTheGroupToJoin(t *testing.T) {
	polls := 0
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch {
		case r.Method == http.MethodPost && r.URL.Path == "/consumers/g":
			json.NewEncoder(w).Encode(map[string]string{"instance_id": "c1"})
		case r.URL.Path == "/consumers/g/instances/c1/records":
			polls++
			if polls == 4 { // the bridge returns nothing until the consumer group has joined
				w.Write([]byte(`[{"value":{"job":"burst-1","status":"success","queued_s":5,"duration_s":10}}]`))
				return
			}
			w.Write([]byte(`[]`))
		default:
			w.WriteHeader(http.StatusNoContent)
		}
	}))
	defer srv.Close()
	s, err := Consume(Bridge{URL: srv.URL, Group: "g", HTTP: srv.Client()}, "build-events")
	if err != nil {
		t.Fatal(err)
	}
	if s.Jobs != 1 {
		t.Fatalf("expected the record after three empty polls, got %+v", s)
	}
}
