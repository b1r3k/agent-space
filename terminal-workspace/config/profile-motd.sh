case "$-" in
  *i*) ;;
  *) return 0 2>/dev/null || exit 0 ;;
esac

if [ "${TERMINAL_WORKSPACE_MOTD:-true}" = "false" ]; then
  return 0 2>/dev/null || exit 0
fi

if [ "${TERMINAL_WORKSPACE_MOTD_SHOWN:-false}" = "true" ]; then
  return 0 2>/dev/null || exit 0
fi
export TERMINAL_WORKSPACE_MOTD_SHOWN=true

terminal_workspace_version="unknown"
if [ -r /opt/terminal-workspace/version ]; then
  terminal_workspace_version="$(cat /opt/terminal-workspace/version)"
fi

printf '\nTerminal Workspace %s\n' "${terminal_workspace_version}"

if command -v tmux >/dev/null 2>&1; then
  tmux -V 2>/dev/null || true
fi

if command -v terminal-workspace-tool-status >/dev/null 2>&1; then
  terminal-workspace-tool-status 2>/dev/null | awk -F '\t' '
    $1 == "codex" || $1 == "opencode" {
      source = "unknown"
      version = "unknown"
      for (i = 2; i <= NF; i++) {
        if ($i ~ /^source=/) {
          source = substr($i, 8)
        } else if ($i ~ /^version=/) {
          version = substr($i, 9)
        }
      }
      printf "%-8s source=%s version=%s\n", $1, source, version
    }
  '
fi

printf '\n'
