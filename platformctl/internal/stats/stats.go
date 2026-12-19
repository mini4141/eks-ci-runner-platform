// Package stats consumes build events from Kafka through the Strimzi HTTP bridge and aggregates them.
package stats

import (
	"bytes"
	"encoding/json"
	"fmt"
	"net/http"
	"sort"
	"strings"
	"time"
)

// Event is one record on the build-events topic.
type Event struct {
	Repo      string  `json:"repo"`
	RunID     int64   `json:"run_id"`
	Job       string  `json:"job"`
	Status    string  `json:"status"`
	QueuedS   float64 `json:"queued_s"`
	DurationS float64 `json:"duration_s"`
	TS        string  `json:"ts"`
}

// Bridge points at a Strimzi Kafka Bridge.
type Bridge struct {
	URL   string
	Group string
	HTTP  *http.Client
}

// Summary is the aggregate over all consumed events.
type Summary struct {
	Jobs        int
	ByStatus    map[string]int
	QueuedAvg   float64
	QueuedP95   float64
	QueuedMax   float64
	DurationAvg float64
	DurationP95 float64
}

const kafkaJSON = "application/vnd.kafka.json.v2+json"
const kafkaV2 = "application/vnd.kafka.v2+json"

func (b Bridge) do(method, url string, body any, accept string, out any) error {
	var rd *bytes.Reader
	if body != nil {
		raw, _ := json.Marshal(body)
		rd = bytes.NewReader(raw)
	} else {
		rd = bytes.NewReader(nil)
	}
	req, err := http.NewRequest(method, url, rd)
	if err != nil {
		return err
	}
	if body != nil {
		req.Header.Set("Content-Type", kafkaV2)
	}
	if accept != "" {
		req.Header.Set("Accept", accept)
	}
	resp, err := b.HTTP.Do(req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	if resp.StatusCode >= 300 {
		return fmt.Errorf("%s %s: %s", method, url, resp.Status)
	}
	if out != nil {
		return json.NewDecoder(resp.Body).Decode(out)
	}
	return nil
}

// Consume reads the topic from the earliest offset until it is drained, then aggregates.
func Consume(b Bridge, topic string) (Summary, error) {
	base := strings.TrimRight(b.URL, "/")
	name := fmt.Sprintf("platformctl-%d", time.Now().UnixNano())
	var inst struct {
		InstanceID string `json:"instance_id"`
	}
	cfg := map[string]string{"name": name, "format": "json", "auto.offset.reset": "earliest"}
	if err := b.do(http.MethodPost, base+"/consumers/"+b.Group, cfg, kafkaV2, &inst); err != nil {
		return Summary{}, err
	}
	ib := base + "/consumers/" + b.Group + "/instances/" + inst.InstanceID
	defer b.do(http.MethodDelete, ib, nil, "", nil)
	if err := b.do(http.MethodPost, ib+"/subscription", map[string][]string{"topics": {topic}}, "", nil); err != nil {
		return Summary{}, err
	}
	var events []Event
	// The bridge returns nothing until the consumer group has joined: allow more empty polls before the first record.
	empty, limit := 0, 15
	for empty < limit {
		var recs []struct {
			Value Event `json:"value"`
		}
		if err := b.do(http.MethodGet, ib+"/records?timeout=2000", nil, kafkaJSON, &recs); err != nil {
			return Summary{}, err
		}
		if len(recs) == 0 {
			empty++
			continue
		}
		empty, limit = 0, 2
		for _, r := range recs {
			events = append(events, r.Value)
		}
	}
	return Aggregate(events), nil
}

// Aggregate computes counts and timing statistics.
func Aggregate(events []Event) Summary {
	s := Summary{Jobs: len(events), ByStatus: map[string]int{}}
	if len(events) == 0 {
		return s
	}
	var q, d []float64
	for _, e := range events {
		s.ByStatus[e.Status]++
		q = append(q, e.QueuedS)
		d = append(d, e.DurationS)
	}
	s.QueuedAvg, s.QueuedP95, s.QueuedMax = describe(q)
	s.DurationAvg, s.DurationP95, _ = describe(d)
	return s
}

func describe(v []float64) (avg, p95, max float64) {
	sort.Float64s(v)
	var sum float64
	for _, x := range v {
		sum += x
	}
	idx := int(float64(len(v))*0.95+0.5) - 1
	if idx < 0 {
		idx = 0
	}
	if idx >= len(v) {
		idx = len(v) - 1
	}
	return sum / float64(len(v)), v[idx], v[len(v)-1]
}

// Report renders the summary for a terminal.
func (s Summary) Report() string {
	var b strings.Builder
	fmt.Fprintf(&b, "jobs: %d\n", s.Jobs)
	keys := make([]string, 0, len(s.ByStatus))
	for k := range s.ByStatus {
		keys = append(keys, k)
	}
	sort.Strings(keys)
	for _, k := range keys {
		fmt.Fprintf(&b, "  %-10s %d\n", k, s.ByStatus[k])
	}
	fmt.Fprintf(&b, "queue time  avg %.1fs  p95 %.1fs  max %.1fs\n", s.QueuedAvg, s.QueuedP95, s.QueuedMax)
	fmt.Fprintf(&b, "duration    avg %.1fs  p95 %.1fs\n", s.DurationAvg, s.DurationP95)
	return b.String()
}
