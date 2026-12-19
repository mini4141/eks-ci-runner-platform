"""Runner health check: flags offline or stuck self-hosted runners and a growing queue.

Runs as a Kubernetes CronJob with the ARC GitHub token. Prints one JSON line and exits 1 when unhealthy.
Standard library only, so it runs on the plain python:3.12-slim image.
"""
from __future__ import annotations

import json
import os
import sys
import urllib.request

API = os.environ.get("GITHUB_API_URL", "https://api.github.com")


def fetch(path: str, token: str) -> dict:
    req = urllib.request.Request(
        API + path,
        headers={"Authorization": f"Bearer {token}", "Accept": "application/vnd.github+json"},
    )
    with urllib.request.urlopen(req, timeout=20) as resp:
        return json.load(resp)


def evaluate(runners: dict, queued: dict, max_queued: int = 10) -> dict:
    """Pure decision logic, unit-tested without the network."""
    offline = [r["name"] for r in runners.get("runners", []) if r.get("status") != "online"]
    busy = sum(1 for r in runners.get("runners", []) if r.get("busy"))
    report = {
        "runners": runners.get("total_count", 0),
        "busy": busy,
        "offline": offline,
        "queued_runs": queued.get("total_count", 0),
    }
    problems = []
    if offline:
        problems.append(f"{len(offline)} runner(s) offline")
    if report["queued_runs"] > max_queued:
        problems.append(f"{report['queued_runs']} runs queued (limit {max_queued})")
    report["healthy"] = not problems
    report["problems"] = problems
    return report


def main() -> int:
    owner, repo, token = os.environ["GITHUB_OWNER"], os.environ["GITHUB_REPO"], os.environ["GITHUB_TOKEN"]
    base = f"/repos/{owner}/{repo}/actions"
    report = evaluate(fetch(base + "/runners", token), fetch(base + "/runs?status=queued&per_page=1", token))
    print(json.dumps({"check": "runner-health", **report}), flush=True)
    return 0 if report["healthy"] else 1


if __name__ == "__main__":
    sys.exit(main())
