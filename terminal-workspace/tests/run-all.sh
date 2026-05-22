#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

"${ROOT_DIR}/terminal-workspace/tests/docs-smoke.sh"
"${ROOT_DIR}/terminal-workspace/tests/makefile-smoke.sh"
"${ROOT_DIR}/terminal-workspace/tests/k8s-manifests.sh"
"${ROOT_DIR}/terminal-workspace/tests/image-smoke.sh"
"${ROOT_DIR}/terminal-workspace/tests/cli-update-smoke.sh"
"${ROOT_DIR}/terminal-workspace/tests/runtime-smoke.sh"
"${ROOT_DIR}/terminal-workspace/tests/persistence-smoke.sh"
