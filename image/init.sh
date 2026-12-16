#!/usr/bin/env bash
set -euo pipefail

export HOME=/home/node
run_as_node() {
  setpriv --reuid=node --regid=node --init-groups env HOME="$HOME" "$@"
}

: "${AI_BASE_URL:?AI_BASE_URL fehlt in der .env}"
: "${AI_MODEL:?AI_MODEL fehlt in der .env}"

# 1) Host-Keys pro Container erzeugen
ssh-keygen -A >/dev/null

# 2) Public Keys des Nutzers übernehmen
if [ -f /run/devenv/authorized_keys ]; then
  install -d -m 700 -o node -g node "$HOME/.ssh"
  install -m 600 -o node -g node /run/devenv/authorized_keys "$HOME/.ssh/authorized_keys"
fi

# 3) Git-Identität
if [ -n "${GIT_USER_NAME:-}" ] && [ -n "${GIT_USER_EMAIL:-}" ]; then
  run_as_node git config --global user.name  "$GIT_USER_NAME"
  run_as_node git config --global user.email "$GIT_USER_EMAIL"
  run_as_node git config --global init.defaultBranch main
  run_as_node git config --global pull.rebase true
fi

# 4) Systemkonfiguration: gesperrt, root-eigen, nur Provider-Endpunkt und Key
install -d -m 755 /etc/opencode
envsubst '$AI_BASE_URL' \
  < /etc/devenv/opencode.system.json.tmpl \
  > /etc/opencode/opencode.json
chmod 644 /etc/opencode/opencode.json

# 5) Globale Team-Konfiguration: Modell-Default, MCPs, Instructions
install -d -o node -g node "$HOME/.config/opencode"
run_as_node bash -c "envsubst '\$AI_MODEL' \
  < /etc/devenv/opencode.json.tmpl \
  > $HOME/.config/opencode/opencode.json"

# 6) RTK für OpenCode registrieren (idempotent)
run_as_node rtk init -g --opencode --auto-patch || true

# 7) sshd starten, danach als Nutzer node weiterlaufen
/usr/sbin/sshd
exec run_as_node "$@"
