# Rolle: devcontainers

> **Zweck:** Kopiert lokale DevContainer-Projektverzeichnisse per rsync auf die VMs, sodass Studenten in VS Code "Reopen in Container" nutzen koennen.

---

## Dateistruktur

```
roles/devcontainers/
├── tasks/
│   └── main.yml        # Projekte finden, synchronisieren, Ownership setzen
└── templates/           # (leer — keine Templates)

# Quell-Projekte (im Projektroot, nicht in der Rolle):
devcontainers/
├── java/
│   └── .devcontainer/
│       └── devcontainer.json    # Java 21 + Maven + Gradle
└── python/
    └── .devcontainer/
        └── devcontainer.json    # Python 3.12 + Pylance
```

---

## Funktionsweise

### Ablauf

1. **Benutzer ermitteln** — `current_student_user` oder `ansible_user`
2. **Projekte finden** — `ansible.builtin.find` listet Unterverzeichnisse im Quellordner
3. **Basisverzeichnis erstellen** — `~/devcontainers/` auf der VM
4. **Projekte synchronisieren** — `ansible.posix.synchronize` (rsync) kopiert jedes Projekt
5. **Ownership setzen** — Rekursives `chown` auf den Ziel-User

### Ergebnis auf der VM

```
/home/<user>/devcontainers/
├── java/
│   └── .devcontainer/
│       └── devcontainer.json
└── python/
    └── .devcontainer/
        └── devcontainer.json
```

### Nutzung durch Studenten

1. VS Code / code-server oeffnen
2. Ordner `~/devcontainers/java/` oeffnen
3. VS Code erkennt `.devcontainer/devcontainer.json`
4. Klick auf "Reopen in Container"
5. Docker baut und startet den DevContainer automatisch

---

## Verwendung

### Bedingung in `deploy.yml`

```yaml
- role: devcontainers
  when: hostvars['localhost']['install_devcontainers'] | default(false) | bool
```

### Abhaengigkeiten

DevContainers erfordern Docker. In `deploy.yml` wird Docker automatisch erzwungen:
```yaml
- name: Erzwinge Docker fuer DevContainers
  set_fact:
    install_docker: "yes"
  when: install_devcontainers | default(false) | bool
```

### Benoetigte Variablen

| Variable | Quelle | Beschreibung |
|----------|--------|--------------|
| `devcontainer_source_dir` | `hostvars['localhost']` | Lokaler Pfad zum Quellverzeichnis |
| `current_student_user` | Per-VM Fact (optional) | Ziel-User auf der VM |

### Mitgelieferte DevContainer-Profile

| Projekt | Image | Features | Extensions |
|---------|-------|----------|-----------|
| `java` | `mcr.microsoft.com/devcontainers/java:1-21-bookworm` | Maven, Gradle | Java Pack |
| `python` | `mcr.microsoft.com/devcontainers/python:1-3.12-bookworm` | — | Python, Pylance |

---

## Design-Entscheidungen

### `ansible.posix.synchronize` statt `ansible.builtin.copy`
Die Rolle nutzt rsync (`synchronize`) statt `copy`. Gruende:
- **Performance:** rsync uebertraegt nur geaenderte Dateien (Delta-Transfer)
- **Effizienz:** Bei grossen Projekten oder vielen VMs deutlich schneller
- **Optionen:** `delete: no` stellt sicher, dass Studenten eigene Dateien hinzufuegen koennen ohne dass sie beim naechsten Lauf geloescht werden

### Dynamische Projekt-Erkennung
Die Rolle scannt den Quellordner automatisch nach Unterverzeichnissen:
```yaml
- name: Finde DevContainer-Projekte
  find:
    paths: "{{ devcontainer_source_dir }}"
    file_type: directory
    recurse: no
```
Neue Projekte werden automatisch erkannt — kein manuelles Eintragen noetig.

### Quellverzeichnis ausserhalb der Rolle
Die DevContainer-Projekte liegen unter `devcontainers/` im **Projektroot**, nicht in der Rolle. Grund: Dozenten sollen Projekte hinzufuegen/aendern koennen ohne die Rollen-Struktur zu verstehen.

---

## Neues DevContainer-Projekt hinzufuegen

### Schritt 1: Verzeichnis erstellen

```bash
mkdir -p devcontainers/meinprojekt/.devcontainer
```

### Schritt 2: `devcontainer.json` erstellen

```json
{
  "name": "Mein Projekt",
  "image": "mcr.microsoft.com/devcontainers/base:bookworm",
  "customizations": {
    "vscode": {
      "extensions": [
        "ms-python.python"
      ]
    }
  }
}
```

### Schritt 3: Optionale Projekt-Dateien

Beliebige Dateien im Projektordner werden mit-kopiert (z.B. Starter-Code, README, Aufgabenblatt).

Beim naechsten Playbook-Lauf wird das Projekt automatisch erkannt und auf alle VMs kopiert.

---

## Erweiterungsmoeglichkeiten

### Vorkonfigurierte Starter-Projekte
Neben `.devcontainer/` koennen komplette Starter-Projekte bereitgestellt werden:
```
devcontainers/springboot-demo/
├── .devcontainer/
│   └── devcontainer.json
├── pom.xml
├── src/
│   └── main/java/...
└── README.md
```

### Post-Create-Commands
In `devcontainer.json`:
```json
{
  "postCreateCommand": "pip install -r requirements.txt"
}
```
Wird automatisch nach Container-Erstellung ausgefuehrt.

### Docker-Compose-basierte DevContainers
Fuer komplexere Setups (z.B. App + Datenbank):
```json
{
  "dockerComposeFile": "docker-compose.yml",
  "service": "app",
  "workspaceFolder": "/workspace"
}
```

---

## Bekannte Einschraenkungen

- **Nur mit Docker:** DevContainers benoetigen Docker auf der VM
- **Nur mit VS Code Desktop:** code-server (Browser) unterstuetzt Dev Containers Extension **nicht** — nur VS Code Desktop in der desktop-Rolle
- **Erster Start langsam:** Docker muss das DevContainer-Image beim ersten "Reopen in Container" herunterladen
- **rsync benoetigt SSH-Zugang:** `synchronize` nutzt SSH — der SSH-Zugang muss funktionieren (wird durch common-Rolle sichergestellt)
- **Kein automatisches Rebuild:** Aenderungen an `devcontainer.json` nach dem Kopieren erfordern manuelles "Rebuild Container" in VS Code
