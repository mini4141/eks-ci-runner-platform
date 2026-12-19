#!/usr/bin/env bash
# Shared environment for every script: repo-local caches, project names, AWS profile.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export ROOT
[ -f "$ROOT/.env" ] && set -a && . "$ROOT/.env" && set +a
export PROJECT="${PROJECT:-eks-ci-runner-platform}"
export SLUG=ecrp
export AWS_PROFILE="${AWS_PROFILE:-deployer}"
export AWS_REGION="${AWS_REGION:-ap-southeast-2}"
export GITHUB_OWNER="${GITHUB_OWNER:-mini4141}"
export GITHUB_REPO="${GITHUB_REPO:-eks-ci-runner-platform}"
export KIND_CLUSTER="${KIND_CLUSTER:-ecrp}"
export LOCAL="$ROOT/.local"
mkdir -p "$LOCAL"
# Keep every cache inside the repo so cleanup removes exactly what this project made.
export GOTOOLCHAIN="${GOTOOLCHAIN:-go1.23.12}"
export GOMODCACHE="$LOCAL/gomod" GOCACHE="$LOCAL/gocache" GOPATH="$LOCAL/gopath"
export HELM_CACHE_HOME="$LOCAL/helm/cache" HELM_CONFIG_HOME="$LOCAL/helm/config" HELM_DATA_HOME="$LOCAL/helm/data"
export TF_PLUGIN_CACHE_DIR="$LOCAL/tf-plugins" TF_PLUGIN_CACHE_MAY_BREAK_DEPENDENCY_LOCK_FILE=true
mkdir -p "$TF_PLUGIN_CACHE_DIR"
export KUBECONFIG_LOCAL="$LOCAL/kubeconfig-kind"
export KUBECONFIG_EKS="$LOCAL/kubeconfig-eks"
export KUBECONFIG_K3S="$LOCAL/kubeconfig-k3s"
# Windows tools need Windows paths for file arguments.
winpath() { if command -v cygpath >/dev/null 2>&1; then cygpath -m "$1"; else echo "$1"; fi; }
log() { printf '[%s] %s\n' "$(date -u +%H:%M:%S)" "$*" >&2; }
