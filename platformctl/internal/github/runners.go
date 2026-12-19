// Package github reads runner and workflow-run state from the GitHub REST API.
package github

import (
	"encoding/json"
	"fmt"
	"net/http"
	"sort"
	"strings"
	"text/tabwriter"
)

// Client is a minimal GitHub REST client.
type Client struct {
	BaseURL string
	Token   string
	HTTP    *http.Client
}

// Runner is one self-hosted runner registered to a repository.
type Runner struct {
	Name   string `json:"name"`
	Status string `json:"status"`
	Busy   bool   `json:"busy"`
	Labels []struct {
		Name string `json:"name"`
	} `json:"labels"`
}

// Status summarises the runners and the run queue of one repository.
type Status struct {
	Repo           string
	Total          int
	Online         int
	Busy           int
	QueuedRuns     int
	InProgressRuns int
	Runners        []Runner
}

func (c Client) get(path string, v any) error {
	req, err := http.NewRequest(http.MethodGet, strings.TrimRight(c.BaseURL, "/")+path, nil)
	if err != nil {
		return err
	}
	req.Header.Set("Accept", "application/vnd.github+json")
	req.Header.Set("X-GitHub-Api-Version", "2022-11-28")
	if c.Token != "" {
		req.Header.Set("Authorization", "Bearer "+c.Token)
	}
	resp, err := c.HTTP.Do(req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return fmt.Errorf("GET %s: %s", path, resp.Status)
	}
	return json.NewDecoder(resp.Body).Decode(v)
}

// RunnerStatus lists the repository's runners and counts queued and running workflow runs.
func (c Client) RunnerStatus(owner, repo string) (Status, error) {
	base := fmt.Sprintf("/repos/%s/%s/actions", owner, repo)
	var rs struct {
		TotalCount int      `json:"total_count"`
		Runners    []Runner `json:"runners"`
	}
	if err := c.get(base+"/runners?per_page=100", &rs); err != nil {
		return Status{}, err
	}
	st := Status{Repo: owner + "/" + repo, Total: rs.TotalCount, Runners: rs.Runners}
	for _, r := range rs.Runners {
		if r.Status == "online" {
			st.Online++
		}
		if r.Busy {
			st.Busy++
		}
	}
	var count struct {
		TotalCount int `json:"total_count"`
	}
	if err := c.get(base+"/runs?status=queued&per_page=1", &count); err != nil {
		return Status{}, err
	}
	st.QueuedRuns = count.TotalCount
	if err := c.get(base+"/runs?status=in_progress&per_page=1", &count); err != nil {
		return Status{}, err
	}
	st.InProgressRuns = count.TotalCount
	return st, nil
}

// Table renders the status for a terminal.
func (s Status) Table() string {
	var b strings.Builder
	fmt.Fprintf(&b, "repo %s: %d runners (%d online, %d busy), runs queued %d, in progress %d\n",
		s.Repo, s.Total, s.Online, s.Busy, s.QueuedRuns, s.InProgressRuns)
	rs := append([]Runner(nil), s.Runners...)
	sort.Slice(rs, func(i, j int) bool { return rs[i].Name < rs[j].Name })
	w := tabwriter.NewWriter(&b, 0, 0, 2, ' ', 0)
	fmt.Fprintln(w, "NAME\tSTATUS\tBUSY\tLABELS")
	for _, r := range rs {
		var labels []string
		for _, l := range r.Labels {
			labels = append(labels, l.Name)
		}
		fmt.Fprintf(w, "%s\t%s\t%t\t%s\n", r.Name, r.Status, r.Busy, strings.Join(labels, ","))
	}
	w.Flush()
	return b.String()
}
