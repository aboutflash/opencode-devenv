#!/usr/bin/env bash
set -euo pipefail

export HOME=/home/node

# Befehl als Nutzer node ausführen. Als Array, damit auch exec funktioniert.
NODE_RUN=(setpriv --reuid=node --regid=node --init-groups env HOME="$HOME" USER=node LOGNAME=node)
run_as_node() { "${NODE_RUN[@]}" "$@"; }

: "${AI_BASE_URL:?AI_BASE_URL fehlt in der .env}"
: "${AI_MODEL:?AI_MODEL fehlt in der .env}"

# 1) Host-Keys pro Container erzeugen
ssh-keygen -A >/dev/null

# 2) Verzeichnisse als node anlegen, inklusive aller Zwischenordner.
#    install -d legt nur das letzte Verzeichnis mit Owner an, deshalb jedes einzeln.
install -d -m 755 -o node -g node \
  "$HOME" \
  "$HOME/.config" \
  "$HOME/.config/opencode" \
  "$HOME/.config/rtk" \
  "$HOME/.claude" \
  "$HOME/IdeaProjects"

# 3) Public Keys des Nutzers übernehmen
if [ -f /run/devenv/authorized_keys ]; then
  install -d -m 700 -o node -g node "$HOME/.ssh"
  install -m 600 -o node -g node /run/devenv/authorized_keys "$HOME/.ssh/authorized_keys"
fi

# 3b) Secrets und DATABASE_URL dauerhaft bereitstellen. Bei jedem Start aus der .env neu geschrieben,
#     damit sie auch in SSH-Sitzungen verfügbar sind (dort gibt es keine Container-Umgebung).
SECRETS_DIR="$HOME/.config/devenv"
install -d -m 700 -o node -g node "$SECRETS_DIR"
(umask 077; printf '%s' "${REQUESTY_API_KEY:-}" > "$SECRETS_DIR/requesty_api_key")
(umask 077; printf '%s' "${GITHUB_MCP_PAT:-}"   > "$SECRETS_DIR/github_mcp_pat")
chown node:node "$SECRETS_DIR/requesty_api_key" "$SECRETS_DIR/github_mcp_pat"
chmod 600 "$SECRETS_DIR/requesty_api_key" "$SECRETS_DIR/github_mcp_pat"

ENV_FILE="$HOME/.devenv_env"
(umask 077; printf 'export DATABASE_URL=%s\n' "$(printf '%q' "${DATABASE_URL:-}")" > "$ENV_FILE")
chown node:node "$ENV_FILE"
for rc in "$HOME/.profile" "$HOME/.bashrc"; do
  grep -qs 'devenv_env' "$rc" || printf '\n[ -f ~/.devenv_env ] && . ~/.devenv_env\n' >> "$rc"
  chown node:node "$rc"
done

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

# 8) sshd starten
/usr/sbin/sshd

# 9) OpenCode-Dienst aufwärmen: der erste Aufruf nach dem Start zeigt sonst noch keine MCP-Server.
#    Läuft im Hintergrund, Fehler werden ignoriert.
( run_as_node /usr/local/bin/opencode-bin mcp list >/dev/null 2>&1 || true ) &

# 10) Als node weiterlaufen
exec "${NODE_RUN[@]}" "$@"
