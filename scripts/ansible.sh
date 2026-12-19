#!/usr/bin/env bash
# Run ansible-playbook from the project's control-node image. Usage: scripts/ansible.sh <inventory> <playbook> [args]
. "$(dirname "$0")/env.sh"
INV="$1"; PB="$2"; shift 2
EXTRA=()
[ -n "${AWS_PROFILE:-}" ] && [ -d "$HOME/.aws" ] && EXTRA+=(-v "$(winpath "$HOME/.aws"):/root/.aws:ro" -e AWS_PROFILE -e AWS_REGION)
MSYS_NO_PATHCONV=1 docker run --rm --network kind \
  -v /var/run/docker.sock:/var/run/docker.sock \
  -v "$(winpath "$ROOT/ansible"):/work" -v "$(winpath "$LOCAL"):/local" "${EXTRA[@]}" \
  ecrp-ansible:1 ansible-playbook -i "$INV" "$PB" "$@"
