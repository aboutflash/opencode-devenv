#!/usr/bin/env bash
set -euo pipefail

export HOME=/home/node

# Befehl als Nutzer node ausführen. Als Array, damit auch exec funktioniert.
NODE_RUN=(setpriv --reuid=node --regid=node --init-groups env HOME="$HOME" USER=node LOGNAME=node)
run_as_node() { "${NODE_RUN[@]}" "$@"; }

: "${AI_BASE_URL:?AI_BASE_URL fehlt in der .env}"
: "${AI_MODEL:?AI_MODEL fehlt in der .env}"
: "${OPENCODE_PASSWORD:?OPENCODE_PASSWORD fehlt in der .env}"

# 2) Verzeichnisse als node anlegen, inklusive aller Zwischenordner.
#    install -d legt nur das letzte Verzeichnis mit Owner an, deshalb jedes einzeln.
install -d -m 755 -o node -g node \
  "$HOME" \
  "$HOME/.config" \
  "$HOME/.config/opencode" \
  "$HOME/.config/rtk" \
  "$HOME/.claude" \
  "$HOME/projects"

# 4) Git-Identität
if [ -n "${GIT_USER_NAME:-}" ] && [ -n "${GIT_USER_EMAIL:-}" ]; then
  run_as_node git config --global user.name  "$GIT_USER_NAME"
  run_as_node git config --global user.email "$GIT_USER_EMAIL"
  run_as_node git config --global init.defaultBranch main
  run_as_node git config --global pull.rebase true
fi

# 5) Systemkonfiguration: gesperrt, root-eigen
install -d -m 755 /etc/opencode
envsubst '$AI_BASE_URL' \
  < /etc/devenv/opencode.system.json.tmpl \
  > /etc/opencode/opencode.json
chmod 644 /etc/opencode/opencode.json

# 6) Globale Team-Konfiguration
run_as_node bash -c "envsubst '\$AI_MODEL' \
  < /etc/devenv/opencode.json.tmpl \
  > $HOME/.config/opencode/opencode.json"

# 7) RTK für OpenCode registrieren (idempotent)
run_as_node rtk init -g --opencode --auto-patch || true

# 8) OpenCode-Dienst (Weboberfläche) auf allen Interfaces des Containers starten.
#    Erreichbar ist er nur über den Loopback-Port des Hosts (siehe compose.yaml).
#    Anschließend einmal MCP abfragen: der erste Aufruf nach dem Start zeigt sonst noch keine Server.
#    Läuft im Hintergrund, Fehler werden ignoriert.
(
  OC=/usr/local/bin/opencode-bin
  run_as_node "$OC" service set hostname 0.0.0.0 \
    && run_as_node "$OC" service set port 49374 \
    && run_as_node "$OC" service set password "$OPENCODE_PASSWORD" \
    && run_as_node "$OC" service start
  run_as_node "$OC" mcp list >/dev/null 2>&1
) >/dev/null 2>&1 || true &

# 9) Als node weiterlaufen
exec "${NODE_RUN[@]}" "$@"
