#!/usr/bin/env bash
# Start the local on-prem stand-in: a plain Ubuntu container on the kind network that Ansible turns into a k3s server.
. "$(dirname "$0")/env.sh"
docker build -q -t ecrp-onprem:24.04 --label project=ecrp "$ROOT/ansible/onprem" >/dev/null
if ! docker ps --format '{{.Names}}' | grep -qx ecrp-onprem; then
  docker rm -f ecrp-onprem >/dev/null 2>&1 || true
  MSYS_NO_PATHCONV=1 docker run -d --init --name ecrp-onprem --hostname ecrp-onprem --network kind --privileged --cgroupns=private \
    --tmpfs /run --tmpfs /var/run -v ecrp-onprem-k3s:/var/lib/rancher -p 127.0.0.1:30081:30080 \
    --label project=ecrp ecrp-onprem:24.04 >/dev/null
fi
log "on-prem stand-in up at $(docker inspect -f '{{(index .NetworkSettings.Networks "kind").IPAddress}}' ecrp-onprem)"
