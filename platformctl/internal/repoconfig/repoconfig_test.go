package repoconfig

import (
	"strings"
	"testing"
)

func TestRenderProducesModuleInputs(t *testing.T) {
	out, err := Render(Request{Repo: "payments-api", Team: "payments", MaxRunners: 4, RequiredChecks: []string{"ci"}})
	if err != nil {
		t.Fatal(err)
	}
	for _, want := range []string{`repository = "payments-api"`, `max_runners = 4`, `"ci"`, `Team = "payments"`} {
		if !strings.Contains(out, want) {
			t.Fatalf("missing %q in:\n%s", want, out)
		}
	}
	if _, err := Render(Request{Repo: "", MaxRunners: 4}); err == nil {
		t.Fatal("expected an error for an empty repo name")
	}
}
