#!/usr/bin/env bash
set -euo pipefail

# Der Container läuft rootless. Container-Root entspricht auf dem Host deinem eigenen Benutzer,
# deshalb gehören Dateien im gemounteten Projektordner dir.
export HOME=/root

: "${AI_BASE_URL:?AI_BASE_URL fehlt in der .env}"
: "${AI_MODEL:?AI_MODEL fehlt in der .env}"
: "${OPENCODE_PASSWORD:?OPENCODE_PASSWORD fehlt in der .env}"

# 1) Verzeichnisse
mkdir -p "$HOME/.config/opencode" "$HOME/.config/rtk" "$HOME/.claude" "$HOME/projects"

# 2) Git-Identität
if [ -n "${GIT_USER_NAME:-}" ] && [ -n "${GIT_USER_EMAIL:-}" ]; then
  git config --global user.name  "$GIT_USER_NAME"
  git config --global user.email "$GIT_USER_EMAIL"
  git config --global init.defaultBranch main
  git config --global pull.rebase true
fi

# 3) Systemkonfiguration: hat in OpenCode Vorrang vor Projekt-Konfigurationen (Endpunkt und Key)
install -d -m 755 /etc/opencode
envsubst '$AI_BASE_URL' \
  < /etc/devenv/opencode.system.json.tmpl \
  > /etc/opencode/opencode.json
chmod 644 /etc/opencode/opencode.json

# 4) Globale Team-Konfiguration
envsubst '$AI_MODEL' \
  < /etc/devenv/opencode.json.tmpl \
  > "$HOME/.config/opencode/opencode.json"

# 5) RTK für OpenCode registrieren (idempotent)
rtk init -g --opencode --auto-patch || true

# 6) OpenCode-Dienst (Weboberfläche) auf allen Interfaces des Containers starten.
#    Erreichbar ist er nur über den Loopback-Port des Hosts (siehe compose.yaml).
#    Anschließend einmal MCP abfragen: der erste Aufruf nach dem Start zeigt sonst noch keine Server.
#    Läuft im Hintergrund, Fehler werden ignoriert.
(
  opencode service set hostname 0.0.0.0 \
    && opencode service set port 49374 \
    && opencode service set password "$OPENCODE_PASSWORD" \
    && opencode service start
  opencode mcp list >/dev/null 2>&1
) >/dev/null 2>&1 || true &

# 7) Hauptprozess
exec "$@"
