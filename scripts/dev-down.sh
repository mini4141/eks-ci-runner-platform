#!/usr/bin/env bash
# Stop and remove the local environment (cluster, on-prem stand-in and their volumes). Source, proof and docs stay.
. "$(dirname "$0")/env.sh"
kind delete cluster --name "$KIND_CLUSTER" 2>/dev/null || true
docker rm -f ecrp-onprem 2>/dev/null || true
docker volume rm ecrp-onprem-k3s 2>/dev/null || true
log "local environment removed"
