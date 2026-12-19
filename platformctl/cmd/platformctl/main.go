// Command platformctl is the self-service CLI of the CI runner platform.
package main

import (
	"flag"
	"fmt"
	"net/http"
	"os"
	"strings"
	"time"

	"github.com/mini4141/eks-ci-runner-platform/platformctl/internal/github"
	"github.com/mini4141/eks-ci-runner-platform/platformctl/internal/repoconfig"
	"github.com/mini4141/eks-ci-runner-platform/platformctl/internal/stats"
)

const usage = `usage:
  platformctl runners status [--owner O] [--repo R]     (token from GITHUB_TOKEN)
  platformctl stats [--bridge URL] [--topic T]           (Kafka through the Strimzi bridge)
  platformctl new-repo-config --repo NAME [--team T] [--max-runners N] [--checks ci,lint]`

func env(k, def string) string {
	if v := os.Getenv(k); v != "" {
		return v
	}
	return def
}

func main() {
	if err := run(os.Args[1:]); err != nil {
		fmt.Fprintln(os.Stderr, "error:", err)
		os.Exit(1)
	}
}

func run(args []string) error {
	hc := &http.Client{Timeout: 30 * time.Second}
	switch {
	case len(args) >= 2 && args[0] == "runners" && args[1] == "status":
		fs := flag.NewFlagSet("runners status", flag.ContinueOnError)
		owner := fs.String("owner", env("GITHUB_OWNER", ""), "repository owner")
		repo := fs.String("repo", env("GITHUB_REPO", ""), "repository name")
		if err := fs.Parse(args[2:]); err != nil {
			return err
		}
		c := github.Client{BaseURL: env("GITHUB_API_URL", "https://api.github.com"), Token: os.Getenv("GITHUB_TOKEN"), HTTP: hc}
		st, err := c.RunnerStatus(*owner, *repo)
		if err != nil {
			return err
		}
		fmt.Print(st.Table())
	case len(args) >= 1 && args[0] == "stats":
		fs := flag.NewFlagSet("stats", flag.ContinueOnError)
		bridge := fs.String("bridge", env("KAFKA_BRIDGE_URL", "http://localhost:8080"), "Strimzi Kafka Bridge URL")
		topic := fs.String("topic", "build-events", "topic")
		group := fs.String("group", "platformctl", "consumer group")
		if err := fs.Parse(args[1:]); err != nil {
			return err
		}
		s, err := stats.Consume(stats.Bridge{URL: *bridge, Group: *group, HTTP: hc}, *topic)
		if err != nil {
			return err
		}
		fmt.Print(s.Report())
	case len(args) >= 1 && args[0] == "new-repo-config":
		fs := flag.NewFlagSet("new-repo-config", flag.ContinueOnError)
		repo := fs.String("repo", "", "repository name")
		team := fs.String("team", "platform", "owning team")
		max := fs.Int("max-runners", 6, "maximum runners")
		checks := fs.String("checks", "ci", "comma-separated required checks")
		if err := fs.Parse(args[1:]); err != nil {
			return err
		}
		out, err := repoconfig.Render(repoconfig.Request{Repo: *repo, Team: *team, MaxRunners: *max, RequiredChecks: strings.Split(*checks, ",")})
		if err != nil {
			return err
		}
		fmt.Print(out)
	default:
		return fmt.Errorf("unknown command\n%s", usage)
	}
	return nil
}
