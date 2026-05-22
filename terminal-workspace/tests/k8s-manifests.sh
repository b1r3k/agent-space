#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
BASE_DIR="${ROOT_DIR}/terminal-workspace/k8s/base"

for file in kustomization.yaml configmap.yaml secret.example.yaml service.yaml statefulset.yaml; do
  test -f "${BASE_DIR}/${file}"
done

if ! command -v kubectl >/dev/null 2>&1; then
  echo "kubectl is required for Kubernetes manifest smoke tests" >&2
  exit 127
fi

rendered="$(mktemp)"
trap 'rm -f "${rendered}"' EXIT

kubectl kustomize "${BASE_DIR}" > "${rendered}"

if command -v kubeconform >/dev/null 2>&1; then
  kubeconform -strict -kubernetes-version 1.33.0 "${rendered}"
fi

python3 - "${rendered}" <<'PY'
import sys

try:
    import yaml
except ImportError as exc:
    raise SystemExit("PyYAML is required for Kubernetes manifest smoke tests") from exc

with open(sys.argv[1], "r", encoding="utf-8") as handle:
    docs = [doc for doc in yaml.safe_load_all(handle) if doc]

by_kind = {doc["kind"]: doc for doc in docs}
required = {"ConfigMap", "Service", "StatefulSet"}
missing = required.difference(by_kind)
if missing:
    raise SystemExit(f"missing rendered resources: {sorted(missing)}")
if "Secret" in by_kind:
    raise SystemExit("example Secret must not be part of the default base kustomization")

service = by_kind["Service"]
assert service["spec"]["type"] == "ClusterIP"
assert service["spec"]["ports"][0]["port"] == 2222

configmap = by_kind["ConfigMap"]
config = configmap["data"]
assert config["TERMINAL_WORKSPACE_EXPORT_ENV"] == "BROWSERLESS_WS_ENDPOINT GITHUB_PAT GH_TOKEN GITHUB_TOKEN"
assert config["TERMINAL_WORKSPACE_CLI_UPDATE_POLICY"] == "auto"
assert config["TERMINAL_WORKSPACE_CLI_BIN_DIR"] == "/usr/local/share/terminal-workspace/bin"
assert config["TERMINAL_WORKSPACE_CLI_INSTALL_ROOT"] == "/usr/local/share/terminal-workspace/clis"
assert config["TERMINAL_WORKSPACE_CODEX_VERSION"] == "latest"
assert config["TERMINAL_WORKSPACE_OPENCODE_VERSION"] == "latest"

statefulset = by_kind["StatefulSet"]
assert statefulset["spec"]["replicas"] == 1
assert len(statefulset["spec"]["volumeClaimTemplates"]) == 2

container = statefulset["spec"]["template"]["spec"]["containers"][0]
assert container["ports"][0]["containerPort"] == 2222
env_secret_refs = {
    item["name"]: item["valueFrom"]["secretKeyRef"]
    for item in container["env"]
    if "valueFrom" in item and "secretKeyRef" in item["valueFrom"]
}
assert env_secret_refs["GH_TOKEN"]["key"] == "GH_TOKEN"
assert env_secret_refs["GITHUB_TOKEN"]["key"] == "GITHUB_TOKEN"
assert env_secret_refs["GITHUB_PAT"]["key"] == "GITHUB_PAT"
assert container["securityContext"]["allowPrivilegeEscalation"] is False
assert statefulset["spec"]["template"]["spec"]["securityContext"]["seccompProfile"]["type"] == "RuntimeDefault"
assert {mount["mountPath"] for mount in container["volumeMounts"]} >= {
    "/home/agent",
    "/workspace",
    "/run/secrets/terminal-workspace",
}
assert "readinessProbe" in container
assert "livenessProbe" in container
assert container["resources"]["requests"]["memory"] == "2Gi"

def walk(value):
    if isinstance(value, dict):
        for key, item in value.items():
            yield key, item
            yield from walk(item)
    elif isinstance(value, list):
        for item in value:
            yield from walk(item)

for key, value in walk(statefulset):
    if key == "privileged" and value is True:
        raise SystemExit("statefulset must not request privileged mode")
    if key == "add" and "SYS_ADMIN" in value:
        raise SystemExit("statefulset must not request SYS_ADMIN")
PY

if grep -E "SYS_ADMIN|seccomp=unconfined|LoadBalancer|nodePort:" "${rendered}" >/dev/null; then
  echo "manifest includes forbidden browser-era privilege or public exposure setting" >&2
  exit 1
fi

if [[ "${TERMINAL_WORKSPACE_K8S_SERVER_DRY_RUN:-false}" == "true" ]]; then
  kubectl apply --dry-run=server -k "${BASE_DIR}" >/dev/null
fi
