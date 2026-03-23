# Rolle: vscode

> **Zweck:** Installiert code-server (VS Code im Browser) auf Port 8080 mit Passwort-Authentifizierung und vorinstallierten Extensions fuer Java, Python, Docker, YAML, GitLens und Dev Containers.

---

## Dateistruktur

```
roles/vscode/
├── tasks/
│   └── main.yml            # Installation, Konfiguration, Extensions
├── handlers/
│   └── main.yml            # code-server Restart-Handler
└── templates/
    └── config.yaml.j2      # code-server Konfigurationsdatei
```

---

## Funktionsweise

### Ablauf

1. **Benutzer ermitteln** — `current_student_user` (falls vorhanden) oder `ansible_user`
2. **code-server installieren** — Offizielles Install-Skript (`https://code-server.dev/install.sh`)
3. **Config-Verzeichnis erstellen** — `~/.config/code-server/` fuer den jeweiligen User
4. **Konfiguration rendern** — `config.yaml.j2` mit Passwort und Bind-Adresse
5. **Service starten** — `code-server@<user>` Systemd-Service aktivieren
6. **Auf Port 8080 warten** — Health-Check vor Extension-Installation
7. **Extensions installieren** — Java Pack, Python, Docker, YAML, GitLens, Dev Containers
8. **Service neustarten** — Damit Extensions geladen werden

### Zugriff

```
Browser → http://<IP>:8080 → code-server Login → VS Code IDE
```

- Passwort: Generiertes `vscode_pass` (wird in `created_vms_info.txt` ausgegeben)

---

## Template: `config.yaml.j2`

```yaml
bind-addr: 0.0.0.0:8080
auth: password
password: {{ hostvars['localhost']['vscode_pass'] }}
cert: false
user-data-dir: /home/{{ codeserver_user }}/.local/share/code-server
```

| Feld | Wert | Beschreibung |
|------|------|--------------|
| `bind-addr` | `0.0.0.0:8080` | Hoert auf allen Interfaces, Port 8080 |
| `auth` | `password` | Passwort-Authentifizierung |
| `password` | Generiert | Aus `vscode_pass` (Play 1) |
| `cert` | `false` | Kein SSL (HTTP) |
| `user-data-dir` | `~/.local/share/code-server` | Persistent Storage fuer Settings/Extensions |

---

## Verwendung

### Bedingung in `deploy.yml`

```yaml
- role: vscode
  when: hostvars['localhost']['install_vscode'] | default(false) | bool
```

### Benoetigte Variablen

| Variable | Quelle | Beschreibung |
|----------|--------|--------------|
| `vscode_pass` | `hostvars['localhost']` | Generiertes Passwort fuer code-server |
| `student_mode` | `hostvars['localhost']` | Steuert Config-Verzeichnis-Erstellung |
| `current_student_user` | Per-VM Fact (optional) | User fuer code-server |

### Installierte Extensions

| Extension ID | Beschreibung |
|-------------|--------------|
| `vscjava.vscode-java-pack` | Java Extension Pack (Debugger, IntelliSense, Maven) |
| `ms-python.python` | Python Extension (Linting, Debugging, IntelliSense) |
| `ms-azuretools.vscode-docker` | Docker Extension (Dockerfile, Compose, Container-Management) |
| `ms-vscode-remote.remote-containers` | Dev Containers (Remote Container-Entwicklung) |
| `redhat.vscode-yaml` | YAML Language Support |
| `eamodio.gitlens` | Git Supercharged (Blame, History, Diff) |

Die Extensions werden aus der Variable `vscode_extensions` in `group_vars/all.yml` geladen.

### Produzierte Ergebnisse

- code-server laeuft als Systemd-Service
- Erreichbar unter `http://<IP>:8080`
- Extensions vorinstalliert und nutzbar

---

## Design-Entscheidungen

### Offizielles Install-Skript statt manueller Installation
`curl -fsSL https://code-server.dev/install.sh | sh` wird genutzt statt manueller .deb-Installation. Gruende:
- Automatische Erkennung der richtigen Architektur und OS-Version
- Erstellt den Systemd-Service automatisch (`code-server@`)
- `creates: /usr/bin/code-server` macht den Task idempotent

### Passwort-Auth statt Token
code-server unterstuetzt Token- und Passwort-Auth. Die Rolle nutzt Passwort-Auth, da es benutzerfreundlicher ist (Passwort wird in Info-Datei ausgegeben und ist leicht zu merken).

### Student-aware Konfiguration
Die Rolle prueft, ob ein Student-User existiert (`current_student_user`) und erstellt die Konfiguration im entsprechenden Home-Verzeichnis. Ohne Student wird `ansible_user` verwendet.

### Extension-Installation nach Service-Start
Extensions werden erst installiert, nachdem code-server laeuft und Port 8080 antwortet. Grund: `code-server --install-extension` benoetigt eine laufende Instanz fuer korrekte Extension-Registrierung.

---

## Eingebaute Fixes & Workarounds

### Restart nach Extension-Installation
Nach der Extension-Installation wird code-server explizit neugestartet. Ohne Restart werden neu installierte Extensions erst nach einem manuellen Reload in der Web-UI sichtbar.

### `failed_when: false` auf Extension-Tasks
Extension-Installation kann fehlschlagen (z.B. bei Netzwerkproblemen oder inkompatiblen Versionen). Das soll den gesamten Lauf nicht blockieren — Studenten koennen Extensions auch manuell in der Web-UI nachinstallieren.

### Separate Config-Verzeichnis-Tasks
Es gibt zwei separate Tasks fuer die Config-Verzeichnis-Erstellung (Student vs. Standard-User), jeweils mit eigenem `when:`-Guard. Grund: Sicherstellen, dass Ownership und Pfad zum korrekten User passen.

---

## Erweiterungsmoeglichkeiten

### Weitere Extensions
Einfach zur Variable `vscode_extensions` in `group_vars/all.yml` hinzufuegen:
```yaml
vscode_extensions:
  - vscjava.vscode-java-pack
  - ms-python.python
  - meine-neue.extension    # ← hier hinzufuegen
```

Alternativ direkt zur `loop`-Liste im Extension-Installations-Task:
```yaml
- name: Installiere code-server Extensions
  ansible.builtin.command:
    cmd: "code-server --install-extension {{ item }}"
  loop:
    - vscjava.vscode-java-pack
    - ms-python.python
    - meine-neue.extension    # ← hier hinzufuegen
```

### SSL/TLS aktivieren
In `config.yaml.j2`:
```yaml
cert: true
```
code-server generiert dann ein selbstsigniertes Zertifikat. Fuer eigene Zertifikate:
```yaml
cert: /pfad/zum/cert.pem
cert-key: /pfad/zum/key.pem
```

### Port konfigurierbar machen
Port 8080 ist aktuell hardcoded in `config.yaml.j2`. Koennte als Variable ausgelagert werden.

### Vorkonfigurierte Settings
`settings.json` per Template deployen fuer einheitliche Editor-Konfiguration (z.B. Schriftgroesse, Theme, Formatierung).

---

## Abgrenzung: code-server vs. VS Code Desktop

| Merkmal | code-server (diese Rolle) | VS Code Desktop (desktop-Rolle) |
|---------|--------------------------|--------------------------------|
| Zugriff | Browser (`http://<IP>:8080`) | VNC Desktop |
| Port | 8080 | — (Desktop-App) |
| Extensions | code-server Marketplace | Microsoft Marketplace |
| Dev Containers | Nicht unterstuetzt | Unterstuetzt |
| Einschraenkungen | Einige Extensions nicht verfuegbar | Braucht Desktop-Umgebung |

**Empfehlung:** Fuer reine Code-Arbeit ist code-server effizienter. Fuer Dev Containers oder Desktop-Apps wird die desktop-Rolle mit VS Code Desktop benoetigt.

---

## Bekannte Einschraenkungen

- **Kein SSL standardmaessig:** Port 8080 ist unverschluesseltes HTTP
- **Extension-Kompatibilitaet:** Nicht alle VS Code Extensions sind mit code-server kompatibel (z.B. Dev Containers funktioniert nicht)
- **Einheitliches Passwort:** Alle VMs teilen dasselbe `vscode_pass`
- **Kein Multi-User:** code-server unterstuetzt nur einen aktiven User pro Instanz
