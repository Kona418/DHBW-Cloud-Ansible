# Rolle: students

> **Zweck:** Erstellt pro VM einen dedizierten Linux-Benutzer fuer den zugeordneten Studenten, mit Docker-Gruppenrechten, sudo-Konfiguration und generierten Passwoertern. Setzt Facts, die von allen nachfolgenden Rollen konsumiert werden.

---

## Dateistruktur

```
roles/students/
└── tasks/
    └── main.yml    # Student-User erstellen, Gruppen, sudo, Facts setzen
```

Keine `vars/`, `handlers/` oder `templates/` — die Rolle ist komplett self-contained.

---

## Funktionsweise

### Ablauf

1. **Student identifizieren**
   - Mapped die aktuelle VM (Index in `new_nodes` Gruppe) zum entsprechenden Student-Objekt aus `students_info`
   - Setzt `current_vm_index` und `current_student` Facts

2. **Root-Passwort setzen**
   - Setzt das generierte `root_password` fuer den `root`-User (Redundanz zur common-Rolle, stellt Konsistenz sicher)

3. **Student-User erstellen**
   - Username aus `current_student.username` (z.B. `muemacs1`)
   - Home-Verzeichnis unter `/home/<username>/`
   - Gruppen: `docker` (falls Docker aktiv) + `sudo`
   - Passwort: Individuell pro Student generiert (SHA-512 Hash)

4. **NSS-Cache & Docker**
   - `getent passwd` erzwingt NSS-Cache-Refresh
   - 2 Sekunden Pause fuer System-Propagation
   - Extrahiert Student-UID aus getent-Ausgabe
   - Docker-Daemon Restart (flusht Gruppen-Cache)

5. **Sudoers-Konfiguration**
   - Erstellt `/etc/sudoers.d/student_docker`
   - Erlaubt `%sudo` Gruppe: `NOPASSWD: /usr/bin/docker`

6. **Facts fuer Downstream-Rollen**
   - `current_student_user` — Username
   - `current_student_password` — Klartext-Passwort
   - `current_student_uid` — Numerische UID
   - `current_student_data` — Gesamtes Student-Objekt (Vorname, Nachname, Kurs, etc.)
   - `vm_root_password` — Root-Passwort (Convenience-Copy)

7. **VS Code Extensions fuer Student**
   - Installiert VS Code Extensions fuer Remote-SSH (`--extensions-dir ~/.vscode-server/extensions`) fuer den Student-User
   - Installiert VS Code Extensions fuer Desktop-Nutzung (`--force`) fuer den Student-User
   - Extensions werden aus `vscode_extensions` (definiert in `group_vars/all.yml`) geladen

---

## Verwendung

### Bedingung in `deploy.yml`

```yaml
- role: students
  when: hostvars['localhost']['student_mode'] | default('0') in ['1', '2']
```

Wird nur ausgefuehrt wenn ein Student-Modus aktiv ist (1 = Generisch, 2 = CSV).

### Benoetigte Variablen

| Variable | Quelle | Beschreibung |
|----------|--------|--------------|
| `student_mode` | `hostvars['localhost']` | `0`, `1` oder `2` |
| `students_info` | `hostvars['localhost']` | Liste der Student-Objekte mit Username + Passwort |
| `root_password` | `hostvars['localhost']` | Root-Passwort |
| `install_docker` | `hostvars['localhost']` | Bool: Docker installiert? |
| `vscode_extensions` | `group_vars/all.yml` | Liste der VS Code Extensions (6 Stueck) |

### Student-Objekt Struktur

Jedes Element in `students_info` hat:

```yaml
{
  "vorname": "Max",
  "nachname": "Mueller",
  "kurs": "CS1",
  "username": "muemacs1",     # nachname[:2] + vorname[:2] + kurs (lowercase)
  "password": "xY7kL9..."     # 16-Zeichen Zufallspasswort
}
```

### Produzierte Facts (pro VM)

| Fact | Typ | Beispiel | Genutzt von |
|------|-----|----------|-------------|
| `current_student_user` | String | `muemacs1` | desktop, vscode, jupyter, devcontainers, zipupload |
| `current_student_password` | String | `xY7kL9...` | desktop (VNC-Passwort) |
| `current_student_uid` | String | `1001` | jupyter (NB_UID Mapping) |
| `current_student_data` | Dict | `{vorname: Max, ...}` | deploy.yml (Info-Datei) |

---

## Design-Entscheidungen

### VM-zu-Student-Mapping ueber Index
Der Student wird ueber den Index der VM in der `new_nodes`-Gruppe zugeordnet:
```
VM 0 (erste IP) → students_info[0]
VM 1 (zweite IP) → students_info[1]
...
```
Das funktioniert, weil VMs und Studenten in der gleichen Reihenfolge erstellt werden.

### Separate Facts statt direkter Zugriff
Die Rolle setzt `current_student_user` etc. als eigene Facts auf der VM. Das entkoppelt downstream-Rollen von der `students_info`-Struktur. Falls sich die Datenstruktur aendert, muss nur die students-Rolle angepasst werden.

### NOPASSWD nur fuer `/usr/bin/docker`
Studenten bekommen kein vollstaendiges NOPASSWD-sudo. Nur der `docker`-Befehl ist ohne Passwort ausfuehrbar. Fuer alle anderen sudo-Befehle wird das Student-Passwort benoetigt.

### Docker-Daemon Restart nach User-Erstellung
Docker cached Gruppen-Mitgliedschaften. Ohne Daemon-Restart erkennt Docker den neuen User nicht in der `docker`-Gruppe. Bereits laufende Container sind davon nicht betroffen.

---

## Eingebaute Fixes & Workarounds

### NSS-Cache-Refresh via `getent passwd`
Nach der User-Erstellung fuehrt die Rolle `getent passwd <username>` aus. Das erzwingt einen NSS-Cache-Refresh, der sicherstellt, dass der User fuer alle Systemdienste sichtbar ist (insbesondere Docker und systemd).

### 2-Sekunden-Pause nach User-Erstellung
Gibt dem System Zeit, den neuen User vollstaendig zu propagieren. Ohne diese Pause koennen nachfolgende Tasks (z.B. Docker-Restart) den User noch nicht "sehen".

### UID-Extraktion aus getent-Ausgabe
Die UID wird aus dem `getent`-Output geparsed (`split(':')[2]`). Das ist zuverlaessiger als `ansible.builtin.user`-Register, da es den tatsaechlichen System-Zustand widerspiegelt.

---

## Erweiterungsmoeglichkeiten

### SSH-Key-Deployment
Pro Student einen SSH-Public-Key deployen:
```yaml
- name: Deploy Student SSH Key
  authorized_key:
    user: "{{ current_student.username }}"
    key: "{{ current_student.ssh_key }}"
```
Erfordert Erweiterung des Student-Objekts um ein `ssh_key`-Feld.

### Home-Verzeichnis-Customization
Vorgefertigte Konfigurationsdateien (z.B. `.bashrc`, `.gitconfig`) ins Home kopieren.

### Weitere Gruppen
Studenten in zusaetzliche Gruppen aufnehmen (z.B. `www-data`, `adm`).

### Passwort-Policy
Aktuell: 16 Zeichen, Buchstaben + Ziffern. Koennte erweitert werden um Sonderzeichen oder laengere Passwoerter.

---

## Bekannte Einschraenkungen

- **Ein Student pro VM:** Kein Multi-User-Support auf einer einzelnen VM
- **Kein LDAP/SSO:** Lokale Linux-User, keine zentrale Authentifizierung
- **Username-Kollisionen moeglich:** Bei Studenten mit gleichen ersten 2 Buchstaben von Vor- und Nachname im gleichen Kurs (z.B. "Mueller, Max" und "Mueller, Maria" in CS1)
- **Passwort nicht aenderbar durch Student:** Kein Self-Service-Passwort-Reset
