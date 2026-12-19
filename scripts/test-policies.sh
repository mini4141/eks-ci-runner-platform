#!/usr/bin/env bash
# One pass and one fail fixture per policy; the fail fixture must be denied, the pass fixture must not.
. "$(dirname "$0")/env.sh"
cd "$ROOT"
rc=0
check() { # ns file expect(pass|fail)
  if bash scripts/conftest.sh test --no-color -p policies/"$1" --namespace "$1" "$2" >/tmp/ct.$$ 2>&1; then got=pass; else got=fail; fi
  if [ "$got" = "$3" ]; then echo "ok   $1 $(basename "$2") -> $got"; else echo "FAIL $1 $(basename "$2") -> $got (want $3)"; cat /tmp/ct.$$; rc=1; fi
  [ "$3" = fail ] && sed 's/^/       /' /tmp/ct.$$ | grep FAIL || true
  rm -f /tmp/ct.$$
}
for p in tags s3 ssh; do
  check terraform policies/terraform/fixtures/${p}_pass.json pass
  check terraform policies/terraform/fixtures/${p}_fail.json fail
done
check kubernetes policies/kubernetes/fixtures/pod_pass.yaml pass
check kubernetes policies/kubernetes/fixtures/pod_fail.yaml fail
exit $rc
