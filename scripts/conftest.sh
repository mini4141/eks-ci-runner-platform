#!/usr/bin/env bash
# Run conftest from PATH when installed (CI), otherwise from the official container (local PC).
. "$(dirname "$0")/env.sh"
if command -v conftest >/dev/null 2>&1; then
  exec conftest "$@"
fi
MSYS_NO_PATHCONV=1 exec docker run --rm -v "$(winpath "$ROOT"):/project" -w /project openpolicyagent/conftest:v0.71.1 "$@"
