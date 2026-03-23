# Rolle: common

> **Zweck:** Ubuntu-Basis-Setup, das auf **allen** VMs ausgefuehrt wird — unabhaengig vom Deployment-Modus. Installiert grundlegende Pakete, konfiguriert SSH, Swap, Timezone und setzt Passwoerter.

---

## Dateistruktur

```
roles/common/
├── tasks/
│   └── main.yml        # Alle Setup-Tasks (User, Pakete, Swap, SSH)
└── vars/
    └── main.yml        # Paketliste (aktuell nicht aktiv genutzt — siehe Hinweis)
```

---

## Funktionsweise

### Ablauf (in Reihenfolge)

1. **User & Passwort**
   - Setzt Passwort fuer `ubuntu` User (generiertes `root_password`)
   - Setzt Root-Passwort (identisch)
   - Fuegt `ubuntu` zur `sudo`-Gruppe hinzu

2. **Paketverwaltung**
   - Wartet auf Cloud-Init-Fertigstellung (`/var/lib/cloud/instance/boot-finished`)
   - Aktiviert das `universe` Repository
   - Installiert Basispakete: `curl`, `git`, `htop`, `unzip`, `zip`, `software-properties-common`, `acl`, `tldr`, `lsd`, `bat`, `lsd`, `bat`
   - Installiert Python-Stack: `python3-full`, `python3-pip`, `python3-venv`, `build-essential`
   - Installiert Java (OpenJDK 11/17/21) + Maven + Gradle (optional, abhaengig von `java_version`)
   - Installiert `nextcloud-desktop-cmd` (BWSynch&Share CLI)
   - Aktualisiert `tldr` Cache

3. **Swap-Konfiguration**
   - Erstellt 4 GB Swap-Datei (`/swapfile`)
   - Aktiviert Swap dauerhaft via `/etc/fstab`

4. **System**
   - Setzt Timezone auf `Europe/Berlin`

5. **SSH-Konfiguration**
   - Aktiviert Passwort-Authentifizierung (3 Stellen — siehe Fixes)
   - Erlaubt Root-Login via SSH
   - Deaktiviert `ChallengeResponseAuthentication`
   - Neustart des SSH-Dienstes

6. **VS Code Desktop & Extensions**
   - Installiert Microsoft GPG Key und VS Code Repository
   - Installiert VS Code Desktop (`code`) Paket via apt
   - Installiert VS Code Extensions fuer Remote-SSH (`--extensions-dir ~/.vscode-server/extensions`) fuer `ansible_user`
   - Installiert VS Code Extensions fuer Desktop-Nutzung (`--force`) fuer `ansible_user`
   - Extensions werden aus `vscode_extensions` (definiert in `group_vars/all.yml`) geladen

---

## Verwendung

Die Rolle wird **immer** in Play 2 von `deploy.yml` ausgefuehrt — sie hat keine `when:`-Bedingung.

### Benoetigte Variablen

| Variable | Quelle | Beschreibung |
|----------|--------|--------------|
| `root_password` | `hostvars['localhost']` | Generiertes Passwort fuer alle User |
| `java_version` | `hostvars['localhost']` | `11`, `17`, `21` oder `none` |
| `ansible_user` | Ansible-Fakt | Standard SSH-User (`ubuntu`) |
| `vscode_extensions` | `group_vars/all.yml` | Liste der VS Code Extensions (6 Stueck) |

### Produzierte Ergebnisse

- Alle Basis-Tools installiert und nutzbar
- SSH-Zugang mit Passwort moeglich (fuer `ubuntu` und `root`)
- 4 GB Swap aktiv
- Timezone auf Berlin gesetzt
- VS Code Desktop installiert und Extensions fuer Remote-SSH + Desktop vorinstalliert

---

## Design-Entscheidungen

### Retry-Logik auf allen apt-Tasks
Jeder `apt`-Task hat `retries` (10-20) und `delay` (10-15s). Grund: Auf frisch erstellten Cloud-VMs gibt es eine Race-Condition zwischen cloud-init (das ebenfalls `apt` nutzt) und Ansible. Die Retries fangen `dpkg lock`-Fehler ab.

### Cloud-Init-Wait als erster Task
`wait_for: path=/var/lib/cloud/instance/boot-finished` blockiert, bis cloud-init komplett durchgelaufen ist. Ohne diesen Wait wuerden apt-Aufrufe intermittierend fehlschlagen.

### Swap per Shell statt Ansible-Modul
Die Swap-Erstellung nutzt ein Shell-Script (`fallocate`, `mkswap`, `swapon`) statt `community.general.filesystem`. Grund: Deutlich kompatibler und weniger fehleranfaellig auf verschiedenen Ubuntu-Versionen. Der `stat`-Check auf `/swapfile` macht den Task idempotent.

### Java als optionales Paket
Im 1zuN-Cluster-Modus ist `java_version` auf `none` gesetzt (K3s-Nodes brauchen kein Java). Der `when`-Guard verhindert unnoetige Paketinstallation auf Cluster-Nodes.

### `vars/main.yml` existiert, wird aber nicht genutzt
Die Datei definiert eine `system_packages`-Liste (aktuell 6 Basispakete: `curl`, `git`, `htop`, `unzip`, `python3-venv`, `software-properties-common`), aber die Tasks verwenden deutlich umfangreichere inline Paketlisten (inkl. `zip`, `acl`, `tldr`, `lsd`, `bat`, `python3-full`, `build-essential`). **Empfehlung fuer zukuenftige Ueberarbeitung:** Die Listen nach `vars/main.yml` migrieren fuer bessere Wartbarkeit.

---

## Eingebaute Fixes & Workarounds

### SSH-Passwort-Auth dreifach abgesichert
Ubuntu Cloud-Images haben eine aggressive SSH-Konfiguration, die Passwort-Auth deaktiviert. Die Rolle setzt `PasswordAuthentication yes` an **drei** Stellen:

1. `/etc/ssh/sshd_config` (Haupt-Konfiguration)
2. `/etc/ssh/sshd_config.d/60-cloudimg-settings.conf` (Ubuntu Cloud-Image Override)
3. `/etc/ssh/sshd_config.d/99-enable-password.conf` (eigenes Fallback-Snippet)

**Hintergrund:** Ubuntu Cloud-Images liefern `60-cloudimg-settings.conf` aus, die `PasswordAuthentication no` setzt und damit die Haupt-Konfiguration ueberschreibt. Snippet Nummer `99` stellt sicher, dass es als letztes geladen wird und die finale Entscheidung trifft.

### `cache_valid_time` auf apt update
Verhindert, dass `apt update` bei jedem Task-Run erneut ausgefuehrt wird. Reduziert Laufzeit erheblich bei mehrfachen Paket-Installationen.

### `ignore_errors` auf `tldr --update`
Der tldr-Cache-Update kann fehlschlagen, wenn kein Netzwerk verfuegbar ist oder der Server nicht erreichbar ist. Das ist unkritisch und sollte den gesamten Lauf nicht blockieren.

---

## Erweiterungsmoeglichkeiten

### `vars/main.yml` aktivieren
Die existierende Datei enthaelt bereits eine Paketliste. Migration:
1. Paketlisten aus `tasks/main.yml` in `vars/main.yml` verschieben
2. In Tasks auf `{{ system_packages }}` referenzieren
3. Vorteil: Paketlisten aenderbar ohne Task-Dateien anzufassen

### Weitere Pakete
Einfach zur inline-Liste in `tasks/main.yml` hinzufuegen (oder nach Migration zu `vars/main.yml`).

### Benutzerdefinierte Timezone
Aktuell hardcoded auf `Europe/Berlin`. Koennte als Variable in `group_vars/all.yml` oder als Prompt ausgelagert werden.

### SSH-Key-Deployment
Aktuell wird nur Passwort-Auth konfiguriert. Fuer Produktionsumgebungen: SSH-Public-Keys der Studenten deployen und Passwort-Auth optional deaktivieren.

---

## Bekannte Einschraenkungen

- **Nur Ubuntu:** Alle Tasks nutzen `apt` und Ubuntu-spezifische Pfade
- **Hardcoded Swap-Groesse:** 4 GB, nicht konfigurierbar
- **Einheitliches Passwort:** Alle VMs teilen sich dasselbe Root-Passwort
- **Kein Paket-Pinning:** Installiert immer die neueste Version aus den Repos
