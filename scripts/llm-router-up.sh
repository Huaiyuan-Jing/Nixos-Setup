#!/usr/bin/env bash
# Render the LiteLLM provider keys (OpenCode Go / DeepSeek / Gemini) into
# /run/llm-router.env and (re)start the proxy. See ADR 0007 and
# modules/llm-router/llm-router.nix.
#
# The proxy is loopback-only; its master key is a fixed non-secret. Only the
# provider keys are secrets, and they follow the repo rule: pass -> pipe ->
# file, never argv and never the repo. Mirrors scripts/vpn-up.sh.
#
# Usage: scripts/llm-router-up.sh   (idempotent; re-run after reboot)
set -euo pipefail

ENVFILE=/run/llm-router.env
OPENCODE_GO_PASS_ENTRY="litellm/opencode-go"
DEEPSEEK_PASS_ENTRY="litellm/deepseek"
GEMINI_PASS_ENTRY="litellm/gemini"

# ── 1. credentials (auto-setup on first use, like vpn-up.sh) ──────────────
ensure_key() {
  local entry="$1" label="$2"
  if ! pass show "$entry" >/dev/null 2>&1; then
    if [[ ! -e ~/.password-store/.gpg-id ]]; then
      echo "password store is not initialized" >&2
      echo "run scripts/security-wizard.sh once (pass + PGP setup), then re-run" >&2
      exit 1
    fi
    if [[ ! -t 0 ]]; then
      echo "missing pass entry '$entry'" >&2
      echo "create it on a terminal:  pass insert -m $entry" >&2
      echo "  (the single line is the $label API key)" >&2
      exit 1
    fi
    echo "pass entry '$entry' is not set — setting it up now."
    echo "  paste the $label API key (finish with Ctrl+D)"
    pass insert -m "$entry"
  fi
}

ensure_key "$OPENCODE_GO_PASS_ENTRY" "OpenCode Go"
ensure_key "$DEEPSEEK_PASS_ENTRY" "DeepSeek"
ensure_key "$GEMINI_PASS_ENTRY" "Gemini"

go_key=$(pass show "$OPENCODE_GO_PASS_ENTRY" | sed -n 1p)
deepseek_key=$(pass show "$DEEPSEEK_PASS_ENTRY" | sed -n 1p)
gemini_key=$(pass show "$GEMINI_PASS_ENTRY" | sed -n 1p)

if [[ -z "$go_key" || -z "$deepseek_key" || -z "$gemini_key" ]]; then
  echo "a pass entry is empty" >&2
  echo "fix with:  pass edit $OPENCODE_GO_PASS_ENTRY (line 1 = key)" >&2
  echo "            pass edit $DEEPSEEK_PASS_ENTRY  (line 1 = key)" >&2
  echo "            pass edit $GEMINI_PASS_ENTRY   (line 1 = key)" >&2
  exit 1
fi

# ── 2. write the env file (secrets over a pipe, never argv) ───────────────
# The proxy service is hardened (DynamicUser); systemd reads this file as the
# manager and passes the env vars in, so it must be root-readable only.
umask 077
printf 'OPENCODE_GO_API_KEY=%s\nDEEPSEEK_API_KEY=%s\nGEMINI_API_KEY=%s\n' \
  "$go_key" "$deepseek_key" "$gemini_key" \
  | sudo tee "$ENVFILE" >/dev/null
sudo chmod 600 "$ENVFILE"

# ── 3. (re)start the proxy ────────────────────────────────────────────────
sudo systemctl restart litellm
echo "litellm restarted with keys from pass" >&2
