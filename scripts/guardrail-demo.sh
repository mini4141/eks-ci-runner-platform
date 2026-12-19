#!/usr/bin/env bash
# Show the policy gate: the team's change made non-compliant (untagged, public bucket, SSH open to the world) is blocked,
# the compliant version passes. Plans run offline, without any AWS credentials.
. "$(dirname "$0")/env.sh"
cd "$ROOT"
BAD="$LOCAL/guardrail-bad"; rm -rf "$BAD"; mkdir -p "$BAD"
cp infra/examples/guardrail-demo/main.tf infra/examples/guardrail-demo/.terraform.lock.hcl "$BAD/"
bash scripts/make-noncompliant.sh "$BAD/main.tf"
plan() { (cd "$1" && terraform init -input=false >/dev/null && env -u AWS_PROFILE terraform plan -refresh=false -input=false -out=tfplan >/dev/null && terraform show -json tfplan > plan.json); }
plan "$BAD"; plan infra/examples/guardrail-demo
cp "$BAD/plan.json" "$LOCAL/plan-bad.json"
echo "=== non-compliant change (blocked) ==="
echo "\$ conftest test -p policies/terraform --namespace terraform plan.json"
bad=0; bash scripts/conftest.sh test --no-color -p policies/terraform --namespace terraform .local/plan-bad.json || bad=$?
echo "exit code: $bad"
echo
echo "=== fixed change (passes) ==="
good=0; bash scripts/conftest.sh test --no-color -p policies/terraform --namespace terraform infra/examples/guardrail-demo/plan.json || good=$?
echo "exit code: $good"
[ "$bad" -ne 0 ] && [ "$good" -eq 0 ]
