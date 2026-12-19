package main

import (
	"net/http/httptest"
	"strings"
	"testing"
)

func TestRootReportsVersion(t *testing.T) {
	t.Setenv("VERSION", "v9.9.9")
	rec := httptest.NewRecorder()
	handler().ServeHTTP(rec, httptest.NewRequest("GET", "/", nil))
	if !strings.Contains(rec.Body.String(), `"version":"v9.9.9"`) {
		t.Fatalf("body %s", rec.Body.String())
	}
}
