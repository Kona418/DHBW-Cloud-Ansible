# Rolle: docker

> **Zweck:** Installiert Docker Engine + Compose Plugin, deployt Portainer (immer) als Management-UI und orchestriert konfigurierbare Compose-Stacks aus einem deklarativen Service-Katalog.

---

## Dateistruktur

```
roles/docker/
├── tasks/
│   └── main.yml                        # Docker-Installation + Stack-Orchestrator
├── vars/
│   └── services.yml                    # Deklarativer Service-Katalog
└── templates/
    └── compose/
        ├── 00-portainer.yml.j2         # Portainer CE (immer deployed)
        ├── 10-postgres.yml.j2          # PostgreSQL 16
        ├── 10-postgres-init.sql.j2     # SQL-Init fuer Datenbanken/User
        ├── 20-gitea.yml.j2             # Gitea Git Server
        ├── 20-keycloak.yml.j2          # Keycloak Identity Management
        └── 20-mattermost.yml.j2        # Mattermost Team Chat
```

---

## Funktionsweise

### Ablauf

1. **Service-Katalog laden** — `services.yml` wird eingelesen
2. **Docker Engine installieren**
   - Docker CE, CLI, containerd, buildx, compose plugin aus offiziellem Docker-Repo
   - User zur `docker`-Gruppe hinzufuegen
3. **Portainer deployen** (immer)
   - Docker-Netzwerk `app-network` erstellen
   - Compose-Template rendern und starten
   - Auf Port 9000 warten, Admin-Account via API erstellen
4. **Compose-Stack-Orchestrator** (optional, nur bei ausgewaehlten Services)
   - Filtert Services nach Benutzerauswahl (ohne `always: true`)
   - Erstellt Verzeichnisse, rendert Templates + Companion-Dateien
   - Startet jeden Stack mit `docker compose up -d`

---

## Service-Katalog (`vars/services.yml`)

Der Katalog ist das zentrale Konfigurationsfile fuer alle Docker-Services:

| ID | Name | Port | Template | Default | Always | Abhaengigkeiten |
|----|------|------|----------|---------|--------|-----------------|
| `portainer` | Portainer (Docker Management UI) | 9443/9000 | `00-portainer.yml.j2` | ja | **ja** | — |
| `postgres` | PostgreSQL 16 | 5432 | `10-postgres.yml.j2` | ja | nein | — |
| `gitea` | Gitea (Git Server) | 3000 | `20-gitea.yml.j2` | ja | nein | postgres |
| `keycloak` | Keycloak (Identity Management) | 8081 | `20-keycloak.yml.j2` | nein | nein | postgres |
| `mattermost` | Mattermost (Team Chat) | 8065 | `20-mattermost.yml.j2` | nein | nein | postgres |

### Felder-Erklaerung

| Feld | Typ | Beschreibung |
|------|-----|--------------|
| `id` | String | Eindeutiger Bezeichner (auch als Verzeichnisname genutzt) |
| `name` | String | Anzeigename im interaktiven Prompt |
| `template` | String | Dateiname des Compose-Templates unter `templates/compose/` |
| `companions` | Liste | Zusaetzliche Templates (z.B. SQL-Init-Dateien), werden neben `docker-compose.yml` abgelegt |
| `requires` | Liste | Service-IDs, die als Abhaengigkeit automatisch mit-ausgewaehlt werden |
| `default` | Bool | Vorauswahl im Prompt (bei Eingabe "default") |
| `always` | Bool | Wird immer deployed, taucht nicht im Auswahlprompt auf |

---

## Verwendung

### Bedingung in `deploy.yml`

```yaml
- role: docker
  when: >-
    hostvars['localhost']['install_docker'] | default(false) | bool or
    hostvars['localhost']['install_jupyter'] | default(false) | bool
```

Die Rolle wird auch dann ausgefuehrt, wenn nur Jupyter ausgewaehlt wurde (Jupyter braucht Docker).

### Benoetigte Variablen

| Variable | Quelle | Beschreibung |
|----------|--------|--------------|
| `root_password` | `hostvars['localhost']` | Portainer Admin-Passwort |
| `db_root_password` | `hostvars['localhost']` | PostgreSQL Root-Passwort |
| `db_gitea_password` | `hostvars['localhost']` | Gitea DB-Passwort |
| `db_keycloak_password` | `hostvars['localhost']` | Keycloak DB-Passwort |
| `db_mattermost_password` | `hostvars['localhost']` | Mattermost DB-Passwort |
| `keycloak_admin_user` | `hostvars['localhost']` | Keycloak Admin-User (`admin`) |
| `keycloak_admin_password` | `hostvars['localhost']` | Keycloak Admin-Passwort |
| `selected_services` | `hostvars['localhost']` | Liste der ausgewaehlten Service-IDs |
| `deploy_compose_stacks` | `hostvars['localhost']` | Bool: Compose-Stacks deployen? |
| `current_student_user` | Per-VM Fact | Falls gesetzt: Stacks in Student-Home |

### Produzierte Ergebnisse

- Docker Engine laeuft und ist aktiviert
- User ist in der `docker`-Gruppe
- Portainer erreichbar unter `https://<IP>:9443` (Admin-Account angelegt)
- Ausgewaehlte Compose-Stacks laufen
- Stack-Verzeichnisse unter `/opt/docker-stacks/<service>/` (oder `~/docker-stacks/` bei Studenten)

---

## Design-Entscheidungen

### Service-Katalog-Pattern
Statt hartcodierter Compose-Stacks in den Tasks nutzt die Rolle einen deklarativen Katalog (`services.yml`). Vorteile:
- Neue Services hinzufuegen ohne Task-Code zu aendern
- Abhaengigkeiten werden automatisch aufgeloest
- Interaktiver Prompt wird dynamisch generiert
- `always: true` Services werden separat behandelt (keine Benutzer-Auswahl noetig)

### Nummeriertes Prefix-System
Compose-Templates beginnen mit einer Nummer (`00-`, `10-`, `20-`). Das definiert:
- **00-** Infrastruktur (zuerst, z.B. Portainer)
- **10-** Basis-Dienste (z.B. PostgreSQL)
- **20-** Applikationen (z.B. Gitea, Keycloak)

Die Reihenfolge stellt sicher, dass Abhaengigkeiten (z.B. PostgreSQL) vor abhaengigen Services gestartet werden.

### Gemeinsames Docker-Netzwerk `app-network`
Alle Compose-Stacks nutzen `app-network` als externes Netzwerk. Das erlaubt Container-uebergreifende Kommunikation per Container-Name (z.B. `postgres:5432` aus dem Gitea-Container).

### Portainer Admin via API
Der Admin-Account wird automatisch per REST-API erstellt (`/api/users/admin/init`). Das vermeidet den manuellen Erst-Setup ueber die Web-UI.

### Companion-Dateien
Fuer Services die Initialisierungs-Dateien brauchen (z.B. PostgreSQL Init-SQL), gibt es das `companions`-Feld. Die Companion-Datei wird im selben Stack-Verzeichnis abgelegt und per Volume in den Container gemountet.

---

## Eingebaute Fixes & Workarounds

### Portainer API-Init mit `status_code: [200, 409]`
Die Portainer Admin-Init akzeptiert sowohl HTTP 200 (Erfolg) als auch HTTP 409 (Admin existiert bereits). Das macht den Task idempotent — bei einem erneuten Playbook-Lauf schlaegt er nicht fehl.

### `changed_when` auf `docker compose up`
Ohne diese Anpassung wuerde Ansible bei jedem Lauf "changed" melden, Auch wenn die Container bereits laufen. Der Check auf "Started" oder "Created" in stderr gibt den korrekten Status zurueck.

### `failed_when: false` auf Portainer-Init
Falls Portainer nicht rechtzeitig antwortet oder ein anderer API-Fehler auftritt, soll das den gesamten Lauf nicht blockieren.

---

## Neuen Service hinzufuegen (3 Schritte)

### Schritt 1: Compose-Template erstellen

Erstelle eine Datei `roles/docker/templates/compose/20-meinservice.yml.j2`:

```yaml
services:
  meinservice:
    image: meinservice/meinservice:latest
    container_name: meinservice
    restart: always
    ports:
      - "8090:8090"
    environment:
      - DB_HOST=postgres
      - DB_PASSWORD={{ hostvars['localhost']['db_meinservice_password'] }}

networks:
  default:
    name: app-network
    external: true
```

### Schritt 2: Service-Katalog erweitern

In `vars/services.yml` hinzufuegen:

```yaml
  - id: meinservice
    name: "Mein Service (Beschreibung)"
    template: "20-meinservice.yml.j2"
    companions: []
    requires:
      - postgres      # falls DB benoetigt
    default: false
    always: false
```

### Schritt 3: Passwoerter generieren (falls noetig)

In `deploy.yml` Play 1 unter "Generiere Service-Passwoerter":

```yaml
db_meinservice_password: "{{ lookup('password', '/dev/null length=20 chars=ascii_letters,digits') }}"
```

**Optional:** Falls ein SQL-Init noetig ist, Companion-Datei erstellen und in der `10-postgres-init.sql.j2` eine neue Datenbank anlegen.

---

## Erweiterungsmoeglichkeiten

### Weitere Compose-Templates
Der Katalog ist beliebig erweiterbar. Ideen: Redis, MongoDB, MinIO, Grafana, Jenkins.

### Health-Checks fuer Services
Aktuell wird nur auf Portainer (Port 9000) gewartet. Fuer andere Services: `wait_for`-Tasks nach dem Stack-Start ergaenzen.

### SSL/TLS fuer alle Services
Aktuell laufen die meisten Services auf HTTP. Ein Reverse-Proxy (z.B. Traefik, Caddy) koennte als `00-`-Service ergaenzt werden.

### Backup-Mechanismus
Docker-Volumes haben aktuell kein Backup. Moeglich: Cron-Job der `docker run --volumes-from` nutzt.

---

## Bekannte Einschraenkungen

- **Kein Docker Swarm:** Nur Compose (Single-Node), kein Multi-Node-Orchestrierung
- **Passwoerter nicht persistent:** Bei erneutem Playbook-Lauf werden neue Passwoerter generiert, die nicht zu bestehenden Datenbanken passen
- **Keine Container-Updates:** `docker compose up -d` aktualisiert nur bei Image-Aenderung; kein `pull`-Mechanismus
- **Portainer ist einziger immer-deployed Service:** Andere Services sind optional
