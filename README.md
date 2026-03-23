# DHBW Cloud Ansible Lab

Ein automatisiertes Framework zur Bereitstellung von konfigurierbaren Entwicklungsumgebungen in der OpenStack-Cloud der Hochschule.  
Dieses semesterübergreifende Projekt ermöglicht es Studierenden und Dozenten, komplexe Infrastrukturen (Git, Datenbanken, Desktops, Kubernetes-Cluster) mit einem einzigen Befehl bereitzustellen.

---

## Motivation

In Vorlesungen wie _Data Engineering_, _Cloud-Computing_, _Fortgeschrittene Informatik_ oder _Programmierung_ verbringen Studierende oft viel Zeit mit der manuellen Installation und Konfiguration von Basis-Tools.  
Dieses Projekt löst das Problem durch **Infrastructure as Code (IaC)**:

- **Schnelligkeit:** Eine komplette Umgebung steht in unter 10 Minuten.
- **Reproduzierbarkeit:** Jeder Student hat exakt die gleiche Ausgangslage.
- **Flexibilität:** Modularer Aufbau erlaubt das An- und Abwählen von Komponenten je nach Vorlesungsbedarf.

---

## Features & Module

Das Skript unterstützt **Ubuntu 24.04 LTS** (Ubuntu 26.04 wird als Placeholder angeboten, nutzt aktuell das 24.04-Image).  
Es gibt **zwei Deployment-Modi**:

### Modus 1: 1zu1 (Einzelne VMs pro Student)

| Modul              | Beschreibung                                                                                           | Zugriff / Ports             |
| ------------------ | ------------------------------------------------------------------------------------------------------ | --------------------------- |
| **Docker**         | Installiert Docker Engine & Docker Compose Plugin. Fügt den User zur docker-Gruppe hinzu.              | CLI                         |
| **Compose-Stacks** | Portainer, PostgreSQL, Gitea, Keycloak, Mattermost — automatisch per File-Discovery bereitgestellt.    | Siehe Ports unten           |
| **VS Code**        | VS Code Server für Entwicklung direkt im Browser. Inklusive Extensions für Java, Python, Docker, YAML, GitLens & Dev Containers. | `http://<IP>:8080`          |
| **Jupyter**        | JupyterLab Data Science Umgebung (Python, Pandas, NumPy) als Container.                                | `http://<IP>:8888`          |
| **Desktop**        | Grafische Oberfläche (XFCE, GNOME, KDE) via noVNC. Inkl. Firefox (Native), IntelliJ & VS Code Desktop. | `http://<IP>:6080/vnc.html` |

### Modus 2: 1zuN (Cluster)

| Modul           | Beschreibung                                                                                              | Zugriff / Ports  |
| --------------- | --------------------------------------------------------------------------------------------------------- | ---------------- |
| **K3s**         | Lightweight Kubernetes Cluster. Automatische Master/Worker-Erkennung & lokaler `kubectl` Config-Download. | Port `6443`      |
| **Eclipse CHE** | Cloud IDE auf Kubernetes mit Ingress-Nginx, ACME, Keycloak und OIDC Setup via Ansible.                    | HTTPS via Domain |

> **Hinweis:** Das automatische CHE-Deployment ist experimentell. In der DHBW Cloud kam es wiederholt zu Problemen, die manuelle Eingriffe erforderten.

### Immer installiert

| Komponente | Beschreibung                                                           |
| ---------- | ---------------------------------------------------------------------- |
| **Java**   | OpenJDK (Version 11, 17 oder 21 wählbar, Default: 21) + Maven + Gradle |
| **Python** | Python 3 + pip + venv                                                  |
| **Tools**  | curl, git, htop, unzip, tldr, lsd, bat, nextcloud-desktop-cmd           |

---

## Docker Compose Stacks (File-Discovery)

Im 1zu1-Modus werden alle Docker Compose Templates unter `roles/docker/templates/compose/` automatisch erkannt und bereitgestellt.  
**Neue Stacks hinzufügen:** Einfach eine neue `*.yml.j2`-Datei in den compose-Ordner legen. Der Dateiname bestimmt die Reihenfolge:

| Prefix | Reihenfolge            | Beispiel                                                        |
| ------ | ---------------------- | --------------------------------------------------------------- |
| `00-`  | Infrastruktur (zuerst) | `00-portainer.yml.j2`                                           |
| `10-`  | Basis-Dienste          | `10-postgres.yml.j2`                                            |
| `20-`  | Applikationen          | `20-gitea.yml.j2`, `20-keycloak.yml.j2`, `20-mattermost.yml.j2` |

Passwoerter für Datenbanken und Services werden **automatisch zufällig generiert**.  
Companion-Dateien (z.B. `10-postgres-init.sql.j2`) werden als `init-databases.sql` im jeweiligen Stack-Verzeichnis abgelegt.

---

## Voraussetzungen

- **OpenStack Account:** Zugang zur Hochschul-Cloud erforderlich.
- **OpenRC Datei:** Lade deine Projekt-Konfigurationsdatei (`*-openrc.sh`) aus dem OpenStack Dashboard herunter  
  _(oben rechts → User → OpenStack RC File)_.
- **Lokale Tools:**
  - Linux/WSL oder macOS Umgebung
  - Python 3 installiert
  - Ansible inklusive OpenStack SDK:  
    `pip install ansible openstacksdk`

---

## Installation & Nutzung

### 1. Umgebung vorbereiten

Führe beim ersten Mal das Setup-Skript aus. Es fragt dich nach deinen Standardwerten (Keypair-Name, Flavors, Netzwerke) und speichert sie lokal.

`./setup_env.sh`

### 2. Deployment starten

Starte die VM-Erstellung über das Startskript mit deiner OpenRC-Datei.  
Du wirst interaktiv gefragt, welche Module installiert werden sollen.

**Syntax:**
`./start.sh <deine-openrc-datei.sh>`

**Beispiel:**
`./start.sh rv_dski_data_eng_sj_25_26_1-openrc.sh`

### 3. Zugriff & Infos

Nach erfolgreichem Durchlauf erstellt das Skript folgende Dateien im Projektordner:

- `created_vms_info.txt` – Enthält alle Details, URLs, Passwörter und Wiki-Hinweise
- `created_vms_ips.txt` – Enthält nur IP-Adressen (für Skripte oder Copy-Paste)
- `created_vms_students.txt` – Enthält Login-Daten pro Student (nur bei Student-Modus 1 oder 2)

---

## Konfiguration (Advanced)

### Passwörter & User

| Komponente        | Benutzername | Passwort                            | Hinweise                                         |
| ----------------- | ------------ | ----------------------------------- | ------------------------------------------------ |
| Linux (Ubuntu)    | `ubuntu`     | Zufällig generiert (root_password)  | Gilt für sudo & Lockscreen, auf allen VMs gleich |
| VS Code / Jupyter | —            | Zufällig generiert                  | Wird in `created_vms_info.txt` ausgegeben        |
| VNC Desktop       | —            | Student-Passwort oder root_password | Je nach Student-Modus                            |
| Keycloak Admin    | `admin`      | Zufällig generiert                  | Wird in `created_vms_info.txt` ausgegeben        |
| PostgreSQL        | `postgres`   | Zufällig generiert                  | Interne Nutzung durch Services                   |
| Compose Services  | je Service   | Zufällig generiert                  | Alle Passwörter in `created_vms_info.txt`        |

### VS Code Desktop & Extensions

VS Code Desktop wird auf **allen** VMs automatisch installiert (über die `common`-Rolle), inklusive Extensions für Java, Python, Docker, YAML, GitLens und Dev Containers. Die Extensions werden sowohl für Remote-SSH als auch für Desktop-Nutzung bereitgestellt.

---

## Firewall (Wichtig!)

Das Skript öffnet **keine Ports automatisch** in der OpenStack-Cloudfirewall.  
Bitte stelle im Dashboard sicher, dass unter  
**Network → Security Groups → default → Ingress / TCP** folgende Regeln existieren:

| Port     | Zweck           |
| -------- | --------------- |
| 22       | SSH             |
| 80 / 443 | HTTP / HTTPS    |
| 3000     | Gitea           |
| 5432     | PostgreSQL      |
| 8065     | Mattermost      |
| 8080     | VS Code Server  |
| 8081     | Keycloak        |
| 8888     | JupyterLab      |
| 6080     | Desktop / VNC   |
| 6443     | Kubernetes API  |
| 9443     | Portainer HTTPS |

---

## Roadmap / Ideen

- [ ] Eclipse CHE Hardening (Produktivbetrieb, Monitoring, Backup)
- [ ] Monitoring Stack (Prometheus / Grafana)
- [ ] Backup-Strategie für Volumes
- [ ] Ubuntu 26.04 LTS Image Support (sobald verfügbar)

---

**Erstellt vom DHBW Cloud RV Team**
