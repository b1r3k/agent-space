#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

test -f "${ROOT_DIR}/Makefile"
test "$(cat "${ROOT_DIR}/terminal-workspace/VERSION")" = "v1.0.0-rc.1"

build_plan="$(make -n -C "${ROOT_DIR}" build-docker-image)"
grep -q "terminal-workspace:v1.0.0-rc.1" <<< "${build_plan}"
grep -q "registry.cx-lab.com/muxsture/terminal-workspace:v1.0.0-rc.1" <<< "${build_plan}"

publish_plan="$(make -n -C "${ROOT_DIR}" publish-docker-image)"
grep -q 'docker push "registry.cx-lab.com/muxsture/terminal-workspace:v1.0.0-rc.1"' <<< "${publish_plan}"
