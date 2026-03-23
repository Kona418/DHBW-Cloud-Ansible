# Rollen-Uebersicht — DHBW Cloud Ansible

Dieses Dokument gibt einen Ueberblick ueber alle Ansible-Rollen im Projekt, ihre Ausfuehrungsreihenfolge und Abhaengigkeiten.  
Fuer Details zu einer einzelnen Rolle siehe die jeweilige `README.md` im Rollen-Verzeichnis.

---

## Architektur

Das Projekt nutzt ein dreistufiges Playbook (`deploy.yml`):

```
start.sh → sources OpenRC → ansible-playbook deploy.yml
  │
  ├── PLAY 1 (localhost): Interaktive Prompts → infrastructure Rolle → VMs erstellen
  │
  ├── PLAY 2 (new_nodes): Konfiguration der VMs mit Rollen:
  │   ├── common          (IMMER)
  │   ├── docker          (1zu1 + Docker/Jupyter ausgewaehlt)
  │   ├── students        (1zu1 + Student-Modus 1 oder 2)
  │   ├── desktop         (1zu1 + Desktop ausgewaehlt)
  │   ├── vscode          (1zu1 + VS Code ausgewaehlt)
  │   ├── jupyter         (1zu1 + Jupyter ausgewaehlt)
  │   ├── devcontainers   (1zu1 + DevContainer-Verzeichnis vorhanden)
  │   ├── zipupload       (1zu1 + ZIP-Datei vorhanden)
  │   ├── k3s             (1zuN + K3s ausgewaehlt)
  │   └── che             (1zuN + CHE ausgewaehlt)
  │
  └── PLAY 3 (localhost): Generiert Info-Dateien (IPs, Passwoerter, Wiki)
```

---

## Rollenkatalog

| Rolle              | Modus | Bedingung                               | Abhaengigkeiten    | Beschreibung                                                    |
| ------------------ | ----- | --------------------------------------- | ------------------ | --------------------------------------------------------------- |
| **infrastructure** | Beide | Immer (Play 1)                          | OpenStack SDK      | OpenStack-VM-Provisioning mit Retry-Logik                       |
| **common**         | Beide | Immer                                   | —                  | Ubuntu-Basis-Setup (Pakete, Swap, SSH, Timezone, VS Code Desktop + Extensions) |
| **docker**         | 1zu1  | `install_docker` oder `install_jupyter` | common             | Docker Engine + Compose + Service-Katalog                       |
| **students**       | 1zu1  | `student_mode` in [1, 2]                | common             | Linux-User pro Student anlegen                                  |
| **desktop**        | 1zu1  | `desktop_env` != none                   | common, (students) | GUI-Desktop via TigerVNC + noVNC                                |
| **vscode**         | 1zu1  | `install_vscode`                        | common, (students) | code-server (VS Code im Browser)                                |
| **jupyter**        | 1zu1  | `install_jupyter`                       | docker, (students) | JupyterLab als Docker-Container                                 |
| **devcontainers**  | 1zu1  | `install_devcontainers`                 | docker, (students) | DevContainer-Projekte per rsync kopieren                        |
| **zipupload**      | 1zu1  | `install_zipupload`                     | common, (students) | ZIP-Datei auf VMs entpacken                                     |
| **k3s**            | 1zuN  | `install_k3s`                           | common             | K3s Kubernetes-Cluster                                          |
| **che**            | 1zuN  | `install_che`                           | k3s                | Eclipse CHE auf K3s (inkl. Ingress-Nginx, ACME, Keycloak, OIDC) |

> **Hinweis:** Rollen in Klammern `(students)` sind optionale Abhaengigkeiten. Die Rolle funktioniert auch ohne Studenten — sie nutzt dann `ansible_user` als Fallback.

---

## Ausfuehrungsreihenfolge

Die Reihenfolge in `deploy.yml` (Play 2) ist bewusst gewaehlt:

1. **common** — Basis muss zuerst stehen (Pakete, SSH, User, VS Code Desktop + Extensions)
2. **docker** — Vor students, da students den Docker-Daemon neustartet
3. **students** — Setzt `current_student_user` Fact fuer alle nachfolgenden Rollen
4. **desktop** — Nutzt `current_student_user` fuer VNC-User
5. **vscode** — Nutzt `current_student_user` fuer code-server
6. **jupyter** — Nutzt `current_student_uid` fuer UID-Mapping im Container
7. **devcontainers** — Kopiert in Student-Home
8. **zipupload** — Entpackt in Student-Home + Admin-Home
9. **k3s** — Eigenstaendiger Cluster-Setup (nur 1zuN)
10. **che** — Aufbauend auf K3s (nur 1zuN)

---

## Deployment-Modi

### 1zu1 (Einzelne VMs)

- Eine VM pro Student (oder ohne Studenten)
- Alle Desktop-, Docker-, VS-Code-, Jupyter-Rollen verfuegbar
- Jede VM ist eigenstaendig und hat alle Services lokal

### 1zuN (Cluster)

- N VMs als Kubernetes-Cluster (1 Master + N-1 Worker)
- Nutzt K3s mit eingebettetem containerd (kein Docker)
- Kein Desktop, VS Code, Jupyter, Docker auf den VMs
- Java-Version standardmaessig `none`

---

## Variablen-Fluss

Alle interaktiven Eingaben werden als Facts auf `localhost` gesetzt (Play 1).  
Rollen auf den Remote-VMs greifen darauf via `hostvars['localhost']` zu:

```
deploy.yml (Play 1)          deploy.yml (Play 2)           Rolle
─────────────────────         ─────────────────────         ──────────────────
set_fact: root_password  →    hostvars['localhost']    →    common nutzt es
set_fact: student_mode   →    hostvars['localhost']    →    students prueft Modus
set_fact: desktop_env    →    hostvars['localhost']    →    desktop waehlt DE
set_fact: install_docker →    hostvars['localhost']    →    docker Bedingung
```

Die `students`-Rolle setzt zusaetzlich per-VM Facts:

- `current_student_user` — Username des zugeordneten Studenten
- `current_student_password` — Passwort des Studenten
- `current_student_uid` — UID des Studenten
- `current_student_data` — Gesamtes Student-Objekt

Diese Facts werden von `desktop`, `vscode`, `jupyter`, `devcontainers` und `zipupload` konsumiert.

---

## Neuen Service / Rolle hinzufuegen

### Neue Docker-Compose-Service (einfach)

Siehe [docker/README.md](docker/README.md) — nur 3 Schritte noetig.

### Neue Ansible-Rolle (komplett)

1. Verzeichnis `roles/<name>/tasks/main.yml` anlegen
2. In `deploy.yml` Play 2 unter `roles:` hinzufuegen mit `when:`-Bedingung
3. Falls interaktive Auswahl: Prompt in Play 1 ergaenzen + `set_fact`
4. README.md in der Rolle dokumentieren
5. Reihenfolge beachten (nach Abhaengigkeiten einsortieren)
