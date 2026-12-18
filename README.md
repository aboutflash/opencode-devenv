# opencode-devenv

Persönliche Container-Entwicklungsumgebung mit OpenCode, RTK, codebase-memory-mcp, GitHub-MCP, Node.js 24, Python (uv) und Postgres. Läuft rootless mit Podman auf Ubuntu, macOS und Windows.

## 1. Voraussetzungen

- Podman mit Compose-Unterstützung
- GitHub-Konto mit Zugriff auf deine Repos
- Requesty-API-Key
- SSH-Schlüsselpaar (`ssh-keygen -t ed25519`), falls noch nicht vorhanden

**Ubuntu / Debian:**
```bash
sudo apt update
sudo apt install -y podman podman-compose
```

**macOS:**
```bash
brew install podman
podman machine init
podman machine start
```

**Windows:** Podman Desktop installieren oder `winget install RedHat.Podman`, danach `podman machine init` und `podman machine start`.

Prüfen: `podman compose version`

**Nur Ubuntu-Server mit installiertem Docker-Compose-Plugin:** Meldet `podman compose` den Fehler „Cannot connect to the Docker daemon … podman.sock", aktiviere den Podman-Socket für deinen Benutzer:

```bash
systemctl --user enable --now podman.socket
loginctl enable-linger $USER
```

Auf macOS und Windows ist dieser Schritt nicht nötig, dort stellt `podman machine` den Socket bereit.

## 2. Repository klonen

```bash
git clone https://github.com/aboutflash/opencode-devenv.git
cd opencode-devenv
```

## 3. Persönliche Dateien anlegen

```bash
cp .env.example .env
mkdir -p ssh ~/IdeaProjects
cat ~/.ssh/id_ed25519.pub > ssh/authorized_keys
```

In `.env` trägst du ein:

| Variable | Wert |
|---|---|
| `AI_BASE_URL` | bereits gesetzt, nicht ändern |
| `AI_MODEL` | Standardmodell, im Projekt überschreibbar |
| `REQUESTY_API_KEY` | dein Requesty-Key |
| `GITHUB_MCP_PAT` | GitHub-Token, siehe Abschnitt 4 |
| `GIT_USER_NAME`, `GIT_USER_EMAIL` | für deine Commits |
| `PG_PASSWORD` | z. B. mit `openssl rand -hex 24` erzeugen |
| `SSH_PORT` | eindeutiger Port, vom Admin zuweisen |
| `PROJECTS_DIR` | Host-Ordner für deine Projekte, Standard `~/IdeaProjects`. Muss existieren, am sichersten als absoluter Pfad. Im Container heißt er `~/projects` |

`.env` und `ssh/` sind in `.gitignore` eingetragen und dürfen nie committet werden.

## 4. GitHub-Token erzeugen

1. **https://github.com/settings/personal-access-tokens** öffnen, "Generate new token" wählen.
2. Namen vergeben, Ablauf setzen (z. B. 90 Tage).
3. **Resource owner:** dein Konto oder die Organisation. **Repository access:** "Only select repositories", nur die benötigten Repos.
4. **Repository permissions:** Contents = Read and write, Metadata = Read-only, Pull requests = Read and write (falls benötigt).
5. Token in `.env` bei `GITHUB_MCP_PAT` eintragen.

Falls Fine-grained Tokens nicht erlaubt sind: klassischer Token unter **https://github.com/settings/tokens** mit Scope `repo`.

## 5. Dateien für OpenCode

`guidance.md` und `CBM.md` liegen im Repository-Root und werden in den Container eingebunden. Nicht umbenennen oder verschieben.

## 6. Container starten

```bash
podman compose -p anna up -d --build
```

`-p` ist der Projektname und sollte deinem Namen entsprechen. Er verhindert Kollisionen mit anderen Stacks auf dem Server. Beim ersten Start wird das Image gebaut, das dauert einige Minuten.

## 7. Onboarding-Prüfung

```bash
podman compose -p anna exec dev devenv-onboard
```

Das Skript prüft GitHub-Token, Requesty-Key, die Werkzeuge und die Dateien `guidance.md` und `CBM.md`. Bei Fehlern die `.env` anpassen, dann `podman compose -p anna up -d --force-recreate` und das Skript erneut ausführen.

## 8. Mit OpenCode arbeiten

```bash
podman compose -p anna exec dev opencode
```

Der Befehl startet OpenCode automatisch als Nutzer `node`. Dafür sorgt ein Wrapper im Image, sodass du kein `-u node` angeben musst.

Oder per SSH, sofern der Port im Netz erreichbar ist:
```bash
ssh -p <SSH_PORT> node@<server-adresse>
opencode
```

Projekte klonst du nach `~/projects`. Der Ordner liegt auf dem Host (`PROJECTS_DIR`) und bleibt auch erhalten, wenn der Container neu gebaut wird. Du kannst die Dateien dort direkt vom Host aus bearbeiten oder sichern.

Keys und `DATABASE_URL` stehen auch in SSH-Sitzungen bereit. Sie werden beim Container-Start aus der `.env` in Dateien unter `~/.config/devenv/` und `~/.devenv_env` geschrieben.

### Datenbank (Postgres)

Jeder hat eine eigene Postgres-Instanz, die nur im Container erreichbar ist. Benutzer `dev`, Datenbank `dev`, Passwort aus `PG_PASSWORD`. Die Verbindungs-URL steht in der Variable `DATABASE_URL`.

```bash
# In SSH-Sitzung oder per exec
psql "$DATABASE_URL"

# Direkt vom Server aus
podman compose -p anna exec dev sh -c 'psql "$DATABASE_URL"'
```

Für GUI-Clients (DBeaver, IntelliJ) ist der Port nicht veröffentlicht. Verbinde über einen SSH-Tunnel durch den Container:

```bash
ssh -N -L 5432:db:5432 -p <SSH_PORT> node@<server-adresse>
```

Danach verbindest du dich mit `localhost:5432`, Benutzer `dev`.

`PG_PASSWORD` wird nur beim ersten Anlegen der Datenbank gesetzt. Wenn du es später änderst, passe das Passwort in psql mit `ALTER USER dev PASSWORD '…';` an, oder lösche das Volume `pgdata` (dabei gehen alle Daten verloren).

### Werkzeuge prüfen

```bash
# MCP-Server: beide sollten "connected" zeigen
podman compose -p anna exec dev opencode mcp list

# RTK: Installation und Konfiguration (als node, daher -u node)
podman compose -p anna exec -u node dev rtk init --show

# RTK: bisher eingesparte Tokens (als node, daher -u node)
podman compose -p anna exec -u node dev rtk gain
```

Der Container startet den OpenCode-Dienst beim Start vor, daher zeigt `mcp list` direkt nach dem Start die Server an. Falls doch nichts erscheint, Container neu starten und erneut prüfen.

Befehle, die du nicht über `opencode` oder `devenv-onboard` startest, laufen standardmäßig als root. Für Arbeiten im Home-Verzeichnis deshalb immer `-u node` angeben.

## 9. Projektspezifische Konfiguration

Eine `opencode.json` im Projekt-Root wird mit der Team-Konfiguration zusammengeführt.

- **Modell:** im Projekt frei wählbar, z. B. `"model": "requesty/<anderes-modell>"`.
- **Zusätzliche Modelle:** unter `provider.requesty.models`.
- **Gesperrt:** Provider-Endpunkt und API-Key. Sie stehen in einer Systemdatei, die Vorrang hat.

```json
{
  "$schema": "https://opencode.ai/config.json",
  "model": "requesty/anderes-modell@eu"
}
```

Ob `instructions` ersetzt oder ergänzt wird, ist noch zu prüfen. Im Zweifel die Team-Instructions im Projekt mit aufführen.

## 10. Updates

```bash
git pull
podman compose -p anna up -d --build
```

Projekte, Sitzungen und Datenbank liegen in benannten Volumes und bleiben erhalten.

Ändert sich ein Key oder Token in der `.env`, schreibt der Container die Dateien beim nächsten Start neu:

```bash
podman compose -p anna up -d --force-recreate
```

**Achtung zu OpenCode:** OpenCode ist bewusst nicht auf eine Version festgelegt, damit du immer die aktuelle erhältst. Der Build nutzt jedoch den Cache. Solange sich das Dockerfile nicht ändert, bleibt der Schritt mit der installierten Version erhalten, und ein normales `--build` zieht keine neue Version. Für ein echtes Update daher ohne Cache bauen:

```bash
git pull
podman compose -p anna build --no-cache
podman compose -p anna up -d --force-recreate
```

Danach mit `podman compose -p anna exec dev opencode --version` die Version prüfen. Das Vollbuild dauert länger, deshalb regelmäßig statt bei jedem Update.

## 11. Hintergrundbetrieb (Ubuntu)

```bash
loginctl enable-linger $USER
```

## 12. Fehlerbehebung

| Problem | Lösung |
|---|---|
| `port is already allocated` | `SSH_PORT` in `.env` ändern, neu starten |
| SSH-Verbindung abgelehnt | Public Key in `ssh/authorized_keys` prüfen, `--force-recreate` |
| GitHub-Token abgelehnt | Rechte und Repo-Auswahl prüfen, Token neu erzeugen |
| Modell wird nicht gefunden | `AI_MODEL` prüfen, dann `devenv-onboard` ausführen |
| Container startet nicht | `podman compose -p anna logs dev` |
| „Cannot connect to the Docker daemon … podman.sock" | Podman-Socket aktivieren, siehe Voraussetzungen |
| `mcp list` zeigt keine Server | Container neu starten, dann erneut prüfen. Falls weiter leer: `podman compose -p anna exec dev opencode debug config` |
| `rtk` zeigt Hook oder Konfiguration als fehlend | Mit `-u node` ausführen, sonst prüft RTK das Root-Home |
| Git meldet „dubious ownership" im Home | Befehl als `node` ausführen (`-u node`) |
| `DATABASE_URL` in SSH-Sitzung leer | Neue SSH-Sitzung öffnen. Falls weiter leer, prüfen, ob `~/.devenv_env` existiert, und Container mit `--force-recreate` neu starten |
| OpenCode hat keinen Zugriff auf Requesty oder GitHub | `~/.config/devenv/` prüfen. Falls die Dateien fehlen, `podman compose -p anna up -d --build` ausführen |

## Sicherheit

- Token und API-Key liegen nur in deiner lokalen `.env`. Im Container werden sie als Dateien mit Modus 600 unter `~/.config/devenv/` abgelegt, nur für den Nutzer `node` lesbar.
- Tokens mit wenigen Rechten und Ablauf erzeugen.
- Der Container hat keinen Zugriff auf einen Docker-Daemon des Hosts und läuft rootless.
