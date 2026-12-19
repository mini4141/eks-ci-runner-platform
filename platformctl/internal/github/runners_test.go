package github

import (
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

func TestRunnerStatusCountsOnlineBusyAndQueued(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Header.Get("Authorization") != "Bearer tok" {
			t.Errorf("missing token header")
		}
		switch {
		case r.URL.Path == "/repos/o/r/actions/runners":
			w.Write([]byte(`{"total_count":3,"runners":[
			 {"name":"eks-ephemeral-a","status":"online","busy":true,"labels":[{"name":"eks-ephemeral"}]},
			 {"name":"eks-ephemeral-b","status":"online","busy":false,"labels":[{"name":"eks-ephemeral"}]},
			 {"name":"old","status":"offline","busy":false,"labels":[]}]}`))
		case r.URL.Path == "/repos/o/r/actions/runs" && r.URL.Query().Get("status") == "queued":
			w.Write([]byte(`{"total_count":7}`))
		case r.URL.Path == "/repos/o/r/actions/runs" && r.URL.Query().Get("status") == "in_progress":
			w.Write([]byte(`{"total_count":2}`))
		default:
			http.NotFound(w, r)
		}
	}))
	defer srv.Close()

	c := Client{BaseURL: srv.URL, Token: "tok", HTTP: srv.Client()}
	st, err := c.RunnerStatus("o", "r")
	if err != nil {
		t.Fatal(err)
	}
	if st.Total != 3 || st.Online != 2 || st.Busy != 1 || st.QueuedRuns != 7 || st.InProgressRuns != 2 {
		t.Fatalf("unexpected status %+v", st)
	}
	out := st.Table()
	if !strings.Contains(out, "online") || !strings.Contains(out, "eks-ephemeral-a") {
		t.Fatalf("table missing rows:\n%s", out)
	}
}
