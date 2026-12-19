#!/usr/bin/env bash
# Every local test layer. Usage: scripts/test-all.sh [--ci] [--skip-headline]
#   --ci             cloud-free and cluster-free layers only (what GitHub Actions runs)
#   --skip-headline  skip the 20-job burst (it needs the kind cluster and takes minutes)
. "$(dirname "$0")/env.sh"
cd "$ROOT"
CI_ONLY=0; HEADLINE=1
for a in "$@"; do case "$a" in --ci) CI_ONLY=1; HEADLINE=0;; --skip-headline) HEADLINE=0;; esac; done
[ "$CI_ONLY" = 1 ] && unset GOTOOLCHAIN GOMODCACHE GOCACHE GOPATH
R="$ROOT/.local/reports"; mkdir -p "$R"
declare -a RESULTS; FAILED=0
layer() { # name command...
  local name="$1"; shift
  log "layer: $name"
  if "$@" > "$R/$name.txt" 2>&1; then RESULTS+=("PASS  $name"); else RESULTS+=("FAIL  $name"); FAILED=1; tail -30 "$R/$name.txt"; fi
}

go_tests() { (cd platformctl && go vet ./... && go test -v -count=1 ./...) && (cd sample-app && go test -v -count=1 ./...); }
py_tests() { (cd runner-health && python -m unittest -v test_health); }
tf_tests() {
  local rc=0
  for m in infra/modules/*/; do
    echo "== $m"; (cd "$m" && terraform init -backend=false -input=false >/dev/null && terraform validate && terraform test) || rc=1
  done
  return $rc
}
tf_lint() {
  local rc=0 cfg; cfg="$ROOT/.tflint.hcl"; command -v cygpath >/dev/null && cfg="$(cygpath -m "$cfg")"
  for d in infra/modules/*/ infra/live infra/github infra/examples/guardrail-demo; do
    echo "== $d"; (cd "$d" && terraform init -backend=false -input=false >/dev/null && terraform validate >/dev/null && tflint --config "$cfg" && echo ok) || rc=1
  done
  return $rc
}
conftest_tests() {
  bash scripts/test-policies.sh || return 1
  (cd infra/examples/guardrail-demo && terraform init -input=false >/dev/null && env -u AWS_PROFILE terraform plan -refresh=false -input=false -out=tfplan >/dev/null \
    && terraform show -json tfplan > plan.json) || return 1
  echo "== guardrail-demo plan"; bash scripts/conftest.sh test --no-color -p policies/terraform --namespace terraform infra/examples/guardrail-demo/plan.json || return 1
  mkdir -p .local/rendered
  helm template sample-app sample-app/chart > .local/rendered/sample-app.yaml
  helm template eks-ephemeral oci://ghcr.io/actions/actions-runner-controller-charts/gha-runner-scale-set --version 0.15.1 \
    -n arc-runners -f platform/arc/scale-set-values.yaml --set githubConfigUrl=https://github.com/o/r \
    > .local/rendered/runner-scale-set.yaml
  echo "== rendered and platform manifests"
  bash scripts/conftest.sh test --no-color -p policies/kubernetes --namespace kubernetes .local/rendered/sample-app.yaml \
    .local/rendered/runner-scale-set.yaml platform/artifactory/artifactory.yaml platform/monitoring/arc-monitoring.yaml runner-health/cronjob.yaml
}
helm_lint() { helm lint sample-app/chart && helm lint sample-app/chart -f deploy/sample-app/values.yaml; }
ansible_check() { bash scripts/ansible.sh inventories/local.yml site.yml --check -e k3s_registry_password=check; }

layer go-test go_tests
layer python-test py_tests
layer terraform-test tf_tests
layer tflint tf_lint
layer conftest conftest_tests
layer helm-lint helm_lint
if [ "$CI_ONLY" = 0 ]; then
  layer ansible-check ansible_check
fi
if [ "$HEADLINE" = 1 ]; then
  layer headline-burst bash scripts/burst-test.sh local 20
fi
printf '%s\n' "${RESULTS[@]}" | tee "$R/summary.txt"
exit $FAILED
