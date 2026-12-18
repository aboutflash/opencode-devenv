# opencode-devenv

Persönliche Container-Entwicklungsumgebung mit OpenCode, RTK, codebase-memory-mcp, GitHub-MCP, Node.js 24, Python (uv). Läuft rootless mit Podman auf Ubuntu, macOS und Windows.

## 1. Voraussetzungen

- Podman mit Compose-Unterstützung
- GitHub-Konto mit Zugriff auf deine Repos
- Requesty-API-Key
- Für den Zugriff auf die Weboberfläche von deinem Rechner: SSH-Zugang zum Server (siehe Abschnitt 9)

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
mkdir -p ~/IdeaProjects
```

In `.env` trägst du ein:

| Variable | Wert |
|---|---|
| `AI_BASE_URL` | bereits gesetzt, nicht ändern |
| `AI_MODEL` | Standardmodell, im Projekt überschreibbar |
| `REQUESTY_API_KEY` | dein Requesty-Key |
| `GITHUB_MCP_PAT` | GitHub-Token, siehe Abschnitt 4 |
| `GIT_USER_NAME`, `GIT_USER_EMAIL` | für deine Commits |
| `OPENCODE_PASSWORD` | Passwort der Weboberfläche, mindestens 16 Zeichen, z. B. `openssl rand -base64 24` |
| `WEB_PORT` | Hostport der Weboberfläche, pro Person eindeutig, mit dem Team abstimmen |
| `PROJECTS_DIR` | Host-Ordner für deine Projekte, Standard `~/IdeaProjects`. Muss existieren, am sichersten als absoluter Pfad. Im Container heißt er `~/projects` |

`.env` ist in `.gitignore` eingetragen und darf nie committet werden.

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

Das Skript prüft GitHub-Token, Requesty-Key, das Passwort der Weboberfläche, den Projektordner, die Werkzeuge und die Dateien `guidance.md` und `CBM.md`. Bei Fehlern die `.env` anpassen, dann `podman compose -p anna up -d --force-recreate` und das Skript erneut ausführen.

## 8. Mit OpenCode arbeiten

**Im Terminal:**
```bash
podman compose -p anna exec dev opencode
```

Der Befehl startet OpenCode automatisch als Nutzer `node`. Dafür sorgt ein Wrapper im Image, sodass du kein `-u node` angeben musst.

**Shell im Container** (als `node`, nicht als root):
```bash
podman compose -p anna exec -u node dev bash
```

**Weboberfläche:** siehe Abschnitt 9.

Projekte klonst du nach `~/projects`. Der Ordner liegt auf dem Host (`PROJECTS_DIR`) und bleibt auch erhalten, wenn der Container neu gebaut wird. Du kannst die Dateien dort direkt vom Host aus bearbeiten oder sichern, auch mit einer IDE, die auf dem Server läuft.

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

## 9. Weboberfläche über SSH-Tunnel

Der OpenCode-Dienst im Container bietet eine Weboberfläche an, geschützt durch `OPENCODE_PASSWORD`. Der Container veröffentlicht sie ausschließlich auf dem Loopback des Servers (`127.0.0.1:<WEB_PORT>`). Von deinem Rechner erreichst du sie über einen SSH-Tunnel. Verschlüsselung und Zertifikate übernimmt SSH.

**Wichtig: Der Port darf nie von außen erreichbar sein.** Nach jedem Start oder Neuerstellen des Containers auf dem Server prüfen:

```bash
ss -tlnp | grep <WEB_PORT>
```

Die Zeile muss `127.0.0.1:<WEB_PORT>` zeigen. Steht dort `0.0.0.0`, `*` oder `[::]`, ist der Port offen: Container sofort mit `podman compose -p anna down` stoppen und den Admin informieren. Zusätzlich von einem anderen Rechner aus:

```bash
curl -m 5 http://<server-adresse>:<WEB_PORT>/
```

Das muss in einen Timeout oder eine Ablehnung laufen.

**Tunnel von deinem Rechner aus aufbauen:**
```bash
ssh -N -L 4096:127.0.0.1:<WEB_PORT> <benutzer>@<server-adresse>
```
Das Fenster bleibt offen, solange der Tunnel läuft. Beenden mit `Strg+C`. Danach im Browser **http://127.0.0.1:4096** öffnen und mit dem `OPENCODE_PASSWORD` aus deiner `.env` anmelden. Fragt der Browser nach einem Benutzernamen, ist es laut OpenCode-Doku `opencode`.

**Linux und macOS:** `ssh` ist vorhanden, der Befehl läuft im Terminal.

**Windows:** Windows 10 und 11 bringen einen OpenSSH-Client mit. Der gleiche Befehl läuft in PowerShell oder im Windows Terminal. Prüfen mit `ssh -V`. Alternativ in PuTTY unter *Connection → SSH → Tunnels* den Source port `4096` und die Destination `127.0.0.1:<WEB_PORT>` eintragen, dann *Add*.

**Tipps:**
- Ist lokaler Port 4096 belegt, nimm einen anderen, z. B. `-L 4097:…`.
- Läuft Podman lokal auf deinem Rechner (macOS, Windows, Linux-Desktop), brauchst du keinen Tunnel. Öffne `http://127.0.0.1:<WEB_PORT>` direkt.
- Auf einem gemeinsam genutzten Server erreichen andere Benutzer deinen Loopback-Port. Sie scheitern am Passwort, halte es deshalb geheim und lang.
- Ändert sich das Passwort in der `.env`, Container neu erstellen (`up -d --force-recreate`).

## 10. Projektspezifische Konfiguration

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

## 11. Updates

```bash
git pull
podman compose -p anna up -d --build
```

Projekte, Sitzungen und Datenbank liegen in benannten Volumes und bleiben erhalten.

Ändert sich ein Key oder Token in der `.env`, erstelle den Container neu:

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

## 12. Hintergrundbetrieb (Ubuntu)

```bash
loginctl enable-linger $USER
```

## 13. Fehlerbehebung

| Problem | Lösung |
|---|---|
| Weboberfläche nicht erreichbar | Tunnel läuft? `WEB_PORT` stimmt? Läuft der Dienst: `podman compose -p anna exec dev opencode service status` |
| `port is already allocated` oder `address already in use` | `WEB_PORT` ist belegt. Anderen Port wählen, mit dem Team abstimmen, Container neu erstellen |
| GitHub-Token abgelehnt | Rechte und Repo-Auswahl prüfen, Token neu erzeugen |
| Modell wird nicht gefunden | `AI_MODEL` prüfen, dann `devenv-onboard` ausführen |
| Container startet nicht | `podman compose -p anna logs dev` |
| „Cannot connect to the Docker daemon … podman.sock" | Podman-Socket aktivieren, siehe Voraussetzungen |
| `mcp list` zeigt keine Server | Container neu starten, dann erneut prüfen. Falls weiter leer: `podman compose -p anna exec dev opencode debug config` |
| `rtk` zeigt Hook oder Konfiguration als fehlend | Mit `-u node` ausführen, sonst prüft RTK das Root-Home |
| Git meldet „dubious ownership" im Home | Befehl als `node` ausführen (`-u node`) |

## Sicherheit

- Token und API-Key liegen nur in deiner lokalen `.env`. Im Container liegen sie als Umgebungsvariablen vor.
- Tokens mit wenigen Rechten und Ablauf erzeugen.
- Der Container hat keinen Zugriff auf einen Docker-Daemon des Hosts und läuft rootless.
