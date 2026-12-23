#!/usr/bin/env python3
"""Collect recent CI workflow runs and failed job log tails for diagnostics."""
import json
import os
import urllib.request

REPO = os.environ["GITHUB_REPOSITORY"]
TOKEN = os.environ.get("GH_TOKEN", "")


def api(url, raw=False):
    req = urllib.request.Request(
        url,
        headers={
            "Authorization": f"Bearer {TOKEN}",
            "Accept": "application/vnd.github+json",
            "User-Agent": "eve-legion-ci-diagnose",
        },
    )
    with urllib.request.urlopen(req, timeout=40) as response:
        data = response.read()
    return data if raw else json.loads(data)


out = []
runs = api(
    f"https://api.github.com/repos/{REPO}/actions/workflows/ci.yml/runs?per_page=5"
)["workflow_runs"]
out.append("runs:")
for run in runs:
    out.append(
        f"  {run['id']} {run['head_sha'][:7]} {run['status']} "
        f"{run['conclusion']} {run['created_at']}"
    )
completed = [run for run in runs if run["status"] == "completed"]
if completed:
    run = completed[0]
    out.append(
        f"diagnosing run {run['id']} sha {run['head_sha'][:7]} "
        f"conclusion {run['conclusion']}"
    )
    jobs = api(
        f"https://api.github.com/repos/{REPO}/actions/runs/{run['id']}/jobs?per_page=50"
    )["jobs"]
    for job in jobs:
        out.append(
            f"JOB {job['id']} {job['name']} {job['status']} {job['conclusion']}"
        )
        if job["conclusion"] not in ("success", "skipped", None):
            try:
                raw = api(
                    f"https://api.github.com/repos/{REPO}/actions/jobs/{job['id']}/logs",
                    raw=True,
                ).decode("utf-8", "replace")
            except Exception as error:  # noqa: BLE001
                raw = f"could not download log: {error}"
            out.append(f"--- {job['name']} failed log tail ---")
            out.extend(raw.splitlines()[-120:])
else:
    out.append("no completed CI run yet")
text = "\n".join(out)
with open("/var/tmp/ci-failed-jobs.txt", "w", encoding="utf-8") as handle:
    handle.write(text)
print(text[-14000:])
