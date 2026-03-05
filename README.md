# DHBW Cloud Ansible Lab

Ein automatisiertes Framework zur Bereitstellung von konfigurierbaren Entwicklungsumgebungen in der OpenStack-Cloud der Hochschule.  
Dieses semesterübergreifende Projekt ermöglicht es Studierenden und Dozenten, komplexe Infrastrukturen (Git, Datenbanken, Desktops, Kubernetes-Cluster) mit einem einzigen Befehl bereitzustellen.

---

## Motivation

In Vorlesungen wie *Data Engineering*, *Cloud-Computing*, *Fortgeschrittene Informatik* oder *Programmierung* verbringen Studierende oft viel Zeit mit der manuellen Installation und Konfiguration von Basis-Tools.  
Dieses Projekt löst das Problem durch **Infrastructure as Code (IaC)**:

- **Schnelligkeit:** Eine komplette Umgebung steht in unter 10 Minuten.  
- **Reproduzierbarkeit:** Jeder Student hat exakt die gleiche Ausgangslage.  
- **Flexibilität:** Modularer Aufbau erlaubt das An- und Abwählen von Komponenten je nach Vorlesungsbedarf.

---

## Features & Module

Das Skript unterstützt **Ubuntu 24.04 LTS** und **Rocky Linux 9**.  
Folgende Module können interaktiv ausgewählt werden:

| Modul | Beschreibung | Zugriff / Ports |
|--------|---------------|-----------------|
| **Docker** | Installiert Docker Engine & Docker Compose Plugin. Fügt den User zur docker-Gruppe hinzu. | CLI |
| **VS Code** | VS Code Server für Entwicklung direkt im Browser. Inklusive Extensions für Python, Java & Docker. | `http://<IP>:8080` |
| **Jupyter** | JupyterLab Data Science Umgebung (Python, Pandas, NumPy) als Container. | `http://<IP>:8888` |
| **Desktop** | Grafische Oberfläche (XFCE, GNOME, KDE) via noVNC. Inkl. Firefox (Native), IntelliJ & VS Code Desktop. | `http://<IP>:6080/vnc.html` |
| **Database** | PostgreSQL-Datenbankserver. Wird automatisch installiert, wenn Gitea oder Keycloak gewählt werden. | Port `5432` |
| **Gitea** | Selbstgehosteter Git-Service (GitHub-Alternative). Zero-Touch Config. | `http://<IP>:3000` |
| **Keycloak** | Identity & Access Management (IAM). Vorkonfiguriert für Dev-Mode. | `http://<IP>:8081` |
| **Kubernetes** | K3s Cluster (Lightweight Kubernetes). Automatische Master/Worker-Erkennung & lokaler `kubectl` Config-Download. | Port `6443` |
| **BWSynch&Share** | Hochschul-Cloud Sync-Client (Nextcloud Desktop/Client). `nextcloudcmd` steht zur Verfügung. | CLI |


---

## Voraussetzungen

- **OpenStack Account:** Zugang zur Hochschul-Cloud erforderlich.  
- **OpenRC Datei:** Lade deine Projekt-Konfigurationsdatei (`*-openrc.sh`) aus dem OpenStack Dashboard herunter  
  *(oben rechts → User → OpenStack RC File)*.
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
Nach erfolgreichem Durchlauf erstellt das Skript zwei Dateien im Projektordner:

- `created_vms_info.txt` – Enthält alle Details, URLs, Passwörter und Wiki-Hinweise  
- `created_vms_ips.txt` – Enthält nur IP-Adressen (für Skripte oder Copy-Paste)

---

## Konfiguration (Advanced)

### Passwörter & User
| Komponente | Benutzername | Standardpasswort | Hinweise |
|-------------|---------------|------------------|-----------|
| Linux (Ubuntu/Rocky) | `ubuntu` / `rocky` | Wird interaktiv gesetzt | Gilt für sudo & Lockscreen |
| VS Code / Jupyter | — | `dhbw-code` (Default) | Kann interaktiv geändert werden |
| VNC Desktop | — | `dhbw2025` | Standardwert |
| Keycloak Admin | `admin` | `admin` | Dev-Modus aktiviert |

### Branding (Wallpaper)
Lege ein Bild mit dem Namen `wallpaper.jpg` im Hauptordner ab.  
Fehlt die Datei, wird ein Standardbild automatisch heruntergeladen.

---

## Firewall (Wichtig!)

Das Skript öffnet **keine Ports automatisch** in der OpenStack-Cloudfirewall.  
Bitte stelle im Dashboard sicher, dass unter  
**Network → Security Groups → default → Ingress / TCP** folgende Regeln existieren:

| Port | Zweck |
|------|-------|
| 22 | SSH |
| 80 / 443 | HTTP / HTTPS |
| 3000 | Gitea |
| 8080 | VS Code Server |
| 8081 | Keycloak |
| 8888 | JupyterLab |
| 6080 | Desktop / VNC |
| 6443 | Kubernetes API |

---

## Roadmap / Ideen

- [ ] Eclipse Che Integration auf dem K3s Cluster  
- [ ] Monitoring Stack (Prometheus / Grafana)  
- [ ] Backup-Strategie für Volumes  

---

**Erstellt vom DHBW Cloud RV Team**
