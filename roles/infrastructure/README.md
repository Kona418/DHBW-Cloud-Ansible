# Rolle: infrastructure

> **Zweck:** Provisioniert OpenStack-VMs (Volumes + Server) mit automatischer Retry-Logik und registriert sie im dynamischen Ansible-Inventory.

---

## Dateistruktur

```
roles/infrastructure/
├── tasks/
│   ├── main.yml            # Orchestrierung: VM-Namen, Loop, Inventory-Registrierung
│   └── provision_vm.yml    # Einzelner Provisioning-Versuch (Volume + Server)
├── vars/                   # (leer — alle Variablen kommen aus deploy.yml)
└── templates/              # (nicht vorhanden)
```

---

## Funktionsweise

### Ablauf

1. **VM-Namen berechnen** (`main.yml`, Schritt 0)
   - Generiert `vm_name_mapping` Dict basierend auf Student-Modus:
     - Ohne Studenten: `<prefix>-1`, `<prefix>-2`, ...
     - Mit Studenten: `<prefix>-<nachname2><vorname2><kurs>-1`, z.B. `dhbw-lab-muemacs1-1`
   - Kurzform: Erste 2 Buchstaben Nachname + Vorname + Kurs (lowercase)

2. **Provisioning-Loop** (`main.yml`, Schritt 1+2)
   - Flacher Loop ueber `vm_count * 6` Iterationen
   - Fuer jede VM: Maximal 6 Versuche (1 initial + 5 Retries)
   - Inkludiert `provision_vm.yml` pro Iteration

3. **Inventory-Registrierung** (`main.yml`, Schritt 3)
   - Erfolgreich erstellte VMs werden zur Gruppe `new_nodes` hinzugefuegt
   - Wartet auf SSH-Erreichbarkeit (Port 22, Timeout 300s)

### Einzelner Provisioning-Versuch (`provision_vm.yml`)

1. **Skip-Check:** Ueberspringt die VM wenn `_vm_provision_done[vm_idx]` existiert
2. **Volume erstellen:** OpenStack-Volume mit Boot-Image (Timeout: 600s)
3. **Server erstellen:** OpenStack-Server von Volume booten (Timeout: 300s)
4. **Erfolg:** Speichert Server-Info in `_provisioned_servers` und `_vm_provision_done`
5. **Fehler + Retry:** Wartet 5 Minuten, naechster Versuch mit `-retry-N` Suffix
6. **Endgueltiger Fehler:** Nach 6 Versuchen: Playbook bricht ab mit Hinweis auf manuelle Bereinigung

---

## Verwendung

Die Rolle wird automatisch in Play 1 von `deploy.yml` aufgerufen. Sie ist **nicht** fuer den direkten Aufruf gedacht.

### Benoetigte Variablen (von deploy.yml uebergeben)

| Variable | Quelle | Beschreibung |
|----------|--------|--------------|
| `vm_name_prefix` | Prompt | Prefix fuer VM-Namen |
| `vm_flavor` | Prompt → Mapping | OpenStack Flavor (z.B. `gp1.small`) |
| `vm_image` | Hardcoded | OS-Image (z.B. `Ubuntu 24.04 2025-01`) |
| `vm_user` | Hardcoded | SSH-User (`ubuntu`) |
| `vm_volume_size` | Prompt | Festplattengroesse in GB |
| `vm_count` | Prompt / CSV | Anzahl der VMs |
| `student_mode` | Prompt | Steuert VM-Namensgebung |
| `students_info` | Berechnet | Liste der Student-Objekte (fuer Namens-Suffix) |

### Benoetigte Umgebungsvariablen (OpenStack)

| Variable | Beschreibung |
|----------|--------------|
| `OS_AUTH_URL` | OpenStack Auth Endpoint |
| `OS_USERNAME` | OpenStack Benutzername |
| `OS_PASSWORD` | OpenStack Passwort |
| `OS_PROJECT_NAME` | OpenStack Projektname |
| `OS_USER_DOMAIN_NAME` | Domain (default: `Default`) |
| `OS_PROJECT_DOMAIN_ID` | Domain ID (default: `default`) |

Diese werden durch das Sourcen der OpenRC-Datei in `start.sh` gesetzt.

### Benoetigte Variablen aus `group_vars/all.yml`

| Variable | Standard | Beschreibung |
|----------|----------|--------------|
| `network_name` | `DHBW` | OpenStack Netzwerk |
| `keypair_name` | `Jannes_3` | SSH-Keypair Name |
| `security_group` | `default` | OpenStack Security Group |

---

## Design-Entscheidungen

### Flacher Loop statt Rekursion
Die Retry-Logik nutzt einen **flachen Loop** (`vm_count * 6` Iterationen) statt rekursiver Task-Inkludierung. Grund: Ansible unterstuetzt keine echte Rekursion in `include_tasks`. Der Index wird mathematisch berechnet:
- `_vm_idx = item // 6` (welche VM)
- `_attempt = item % 6` (welcher Versuch)

### Skip-Mechanismus mit `_vm_provision_done`
Ein Dictionary trackt fertige VMs. Sobald eine VM erfolgreich erstellt wurde, werden alle weiteren Retries fuer diese VM uebersprungen. Das vermeidet unnoetige OpenStack-API-Aufrufe.

### Retry-Suffix `-retry-N`
Bei Fehlschlaegen wird `-retry-N` an Volume- und Server-Namen angehaengt. Grund: OpenStack kann verwaiste Ressourcen mit dem Originalnamen hinterlassen. Der neue Name vermeidet Namenskonflikte. **Achtung:** Diese verwaisten Ressourcen muessen manuell im OpenStack-Dashboard geloescht werden.

### Separate Volume- und Server-Erstellung
Volume und Server werden in zwei getrennten Tasks erstellt (statt `boot_from_volume` im Server-Task). Gruende:
- Bessere Fehlerbehandlung (Volume-Fehler vs. Server-Fehler unterscheidbar)
- `terminate_volume: true` sorgt fuer automatisches Loeschen des Volumes beim Server-Loeschen
- Laengere Timeouts fuer Volume-Erstellung moeglich (600s vs. 300s)

### Cloud-Init mit Python3
Der `userdata`-Block installiert `python3` und `python3-pip` via cloud-init. Das ist notwendig, damit Ansible nach dem Boot sofort auf die VM zugreifen kann (Python ist Voraussetzung fuer Ansible-Module).

### Dynamisches Inventory statt statisches `hosts`-File
VMs werden via `add_host` zur Laufzeit registriert. Das `inventory/`-Verzeichnis bleibt leer. Vorteil: Kein manuelles Pflegen von IP-Adressen, alles wird dynamisch aus OpenStack bezogen.

---

## Eingebaute Fixes & Workarounds

### 5-Minuten-Pause zwischen Retries
OpenStack-Fehler (z.B. "No valid host found") sind oft transient und loesen sich nach kurzer Zeit. Die Pause gibt OpenStack Zeit, Ressourcen freizugeben.

### `ignore_errors: true` auf Volume und Server
Beide Tasks nutzen `ignore_errors: true`, damit ein Fehlschlag nicht sofort das Playbook abbricht, sondern die Retry-Logik greifen kann.

### Endgueltiger Fehler mit Hinweis
Nach 6 Fehlversuchen bricht das Playbook mit einer Meldung ab, die explizit auf manuelle Bereinigung verwaister Ressourcen hinweist.

---

## Erweiterungsmoeglichkeiten

### Anderen Cloud-Provider unterstuetzen
- Den `auth:`-Block in `provision_vm.yml` durch den entsprechenden Provider ersetzen
- `openstack.cloud.volume` und `openstack.cloud.server` durch Provider-Module ersetzen
- Umgebungsvariablen anpassen

### Multi-Image-Support
- `vm_image` als Prompt oder Mapping konfigurierbar machen
- Verschiedene Images pro VM oder pro Rolle

### Post-Provisioning Health Checks
- Nach SSH-Wait: Basis-Healthcheck (z.B. `uptime`, Disk-Space) ausfuehren
- Bei Fehler: VM als "unhealthy" markieren und ggf. neu erstellen

### Parallele Provisioning
- Aktuell sequentiell wegen Retry-Logik
- Fuer grosse Deployments: `async` + `poll` auf den OpenStack-Tasks erwaegen

---

## Bekannte Einschraenkungen

- **Nur OpenStack:** Kein Support fuer AWS, Azure, GCP etc.
- **Nur ein Netzwerk:** Alle VMs landen im gleichen Netzwerk (`network_name`)
- **Keine Floating IPs:** VMs nutzen die interne IP direkt (funktioniert nur im Uni-Netz)
- **Verwaiste Ressourcen:** Bei Retry-Fehlern bleiben `-retry-N` Volumes/Server in OpenStack zurueck
