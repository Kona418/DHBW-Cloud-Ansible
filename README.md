================================================================================
DHBW CLOUD ANSIBLE LAB
================================================================================

Ein automatisiertes Framework zur Bereitstellung von konfigurierbaren
Entwicklungsumgebungen in der OpenStack-Cloud der Hochschule. Dieses
semesterübergreifende Projekt ermöglicht es Studenten und Dozenten, komplexe
Infrastrukturen (Git, Datenbanken, Desktops, IDEs) mit einem einzigen Befehl
hochzuziehen.

--- MOTIVATION ---

In Vorlesungen wie Data Engineering, Cloud-Computing, Fortgeschrittene
Informatik oder Programmierung 1 & 2 verbringen Studenten oft viel Zeit mit
der manuellen Installation und Konfiguration von Basis-Tools. Dieses Projekt
löst das Problem durch Infrastructure as Code (IaC).

* Schnelligkeit: Eine komplette Umgebung steht in unter 5 Minuten.
* Reproduzierbarkeit: Jeder Student hat exakt die gleiche Ausgangslage.
* Flexibilität: Modularer Aufbau erlaubt das An- und Abwählen von Komponenten.

--- FEATURES & MODULE ---

Das Skript unterstützt Ubuntu 24.04 LTS und Rocky Linux 9.

1. Docker
   - Installiert Docker Engine & Docker Compose Plugin.
   - Fügt User zur Docker-Gruppe hinzu.
   - Zugriff: CLI

2. VS Code
   - VS Code Server (code-server) für Entwicklung direkt im Browser.
   - Zugriff: http://IP:8080

3. Desktop
   - Grafische Oberfläche (XFCE, GNOME oder KDE) im Browser via noVNC.
   - Zugriff: http://IP:6080/vnc.html

4. Database
   - PostgreSQL Datenbankserver.
   - Wird automatisch installiert, wenn Gitea oder Keycloak gewählt werden.
   - Zugriff: Port 5432

5. Gitea
   - Selbstgehosteter Git-Service (GitHub-Alternative).
   - Zero-Touch Config (kein Setup-Screen).
   - Zugriff: http://IP:3000

6. Keycloak
   - Identity & Access Management (IAM).
   - Vorkonfiguriert für HTTP Zugriff.
   - Zugriff: http://IP:8081

--- VORAUSSETZUNGEN ---

1. OpenStack Account: Zugang zur Hochschul-Cloud.
2. OpenRC Datei: Projekt-Konfigurationsdatei (*-openrc.sh) aus dem
   OpenStack Dashboard herunterladen (Oben rechts auf User -> OpenStack RC File).
3. Lokale Tools:
   - Linux/WSL oder macOS Umgebung.
   - Python 3 installiert.
   - Ansible installiert.

--- INSTALLATION & NUTZUNG ---

1. Umgebung vorbereiten
   Führe beim ersten Mal das Setup-Skript aus. Es fragt dich nach deinen
   Standard-Werten (Keypair-Name, Flavors, Netzwerke) und speichert diese.

   Befehl:
   ./setup_env.sh

2. Deployment starten
   Um VMs zu erstellen, nutze das Start-Skript zusammen mit deiner
   OpenRC-Datei. Du wirst interaktiv gefragt, welche Module du installieren
   möchtest.

   Befehl:
   ./start.sh <deine-openrc-datei.sh>

   Beispiel:
   ./start.sh rv_dski_data_eng_sj_25_26_1-openrc.sh

3. Zugriff
   Nach erfolgreichem Durchlauf erstellt das Skript eine Datei
   'created_vms.txt' mit allen Zugangsdaten und Links.

   Beispielinhalt der created_vms.txt:
   --------------------------------------------------
   VM Name: dhbw-lab-1
   IP:      141.72.176.xx
   SSH:     ssh ubuntu@141.72.176.xx
   VS Code: http://141.72.176.xx:8080
   Gitea:   http://141.72.176.xx:3000
   --------------------------------------------------

--- KONFIGURATION (ADVANCED) ---

Passwörter:
* VS Code: Wird während des Skripts abgefragt (Default: dhbw-code).
* VNC Desktop: Standardmäßig 'dhbw2025'.
* Keycloak Admin: User 'admin', Passwort 'admin'.

Firewall (WICHTIG):
Die Security Groups werden NICHT automatisch angepasst. Bitte stelle sicher,
dass im OpenStack Dashboard (unter Network -> Security Groups -> default)
folgende Eingehende Regeln (Ingress / TCP) existieren:

* Port 22   (SSH)
* Port 3000 (Gitea)
* Port 8080 (VS Code)
* Port 8081 (Keycloak)
* Port 6080 (Desktop / VNC)

--- ROADMAP / GEPLANTE FEATURES ---

[ ] Modul 07: K3s (Kubernetes) - Leichtgewichtiger K8s Cluster.

--------------------------------------------------------------------------------
Erstellt vom DHBW Cloud RV Team.