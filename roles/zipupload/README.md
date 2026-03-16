# Rolle: zipupload

> **Zweck:** Kopiert eine lokale ZIP-Datei auf die VMs und entpackt sie in die Home-Verzeichnisse des Studenten und des Administrators. Gedacht fuer Vorlesungsmaterialien, Aufgabenblaetter oder Starter-Code.

---

## Dateistruktur

```
roles/zipupload/
└── tasks/
    └── main.yml    # ZIP kopieren, entpacken, aufraeumen
```

Keine `vars/`, `handlers/` oder `templates/`.

---

## Funktionsweise

### Ablauf

1. **Temp-Verzeichnis erstellen** — `/tmp/zipupload/`
2. **ZIP auf VM kopieren** — `ansible.builtin.copy` von lokalem Pfad nach `/tmp/zipupload/upload.zip`
3. **unzip installieren** — Sicherstellen, dass `unzip` verfuegbar ist
4. **In Student-Home entpacken** (falls Student existiert)
   - Erstellt `~/upload/` im Student-Home
   - Entpackt ZIP dorthin
5. **In Admin-Home entpacken** (immer)
   - Erstellt `~/upload/` im `ansible_user`-Home
   - Entpackt ZIP dorthin
6. **Aufraeumen** — Loescht `/tmp/zipupload/`

### Ergebnis auf der VM

```
/home/<student>/upload/
├── datei1.txt
├── datei2.pdf
└── ordner/
    └── ...

/home/ubuntu/upload/         # Admin hat auch eine Kopie
├── datei1.txt
├── datei2.pdf
└── ordner/
    └── ...
```

---

## Verwendung

### Bedingung in `deploy.yml`

```yaml
- role: zipupload
  when: hostvars['localhost']['install_zipupload'] | default(false) | bool
```

### Interaktiver Prompt

Im Deploy-Prompt wird nach einer ZIP-Datei gefragt:
- Falls `Archive.zip` im Projektordner existiert, ist das der Default
- Beliebiger Pfad kann angegeben werden
- Leere Eingabe = keine ZIP-Datei

### Benoetigte Variablen

| Variable | Quelle | Beschreibung |
|----------|--------|--------------|
| `zip_file_path` | `hostvars['localhost']` | Lokaler Pfad zur ZIP-Datei |
| `current_student` | Per-VM Fact (optional) | Student-Objekt mit `username` |
| `ansible_user` | Ansible-Fakt | Admin-User (`ubuntu`) |

### Produzierte Ergebnisse

- ZIP-Inhalt in `~/upload/` des Studenten (falls vorhanden)
- ZIP-Inhalt in `~/upload/` des Admins (immer)
- Keine temporaeren Dateien auf der VM

---

## Design-Entscheidungen

### Doppelte Extraktion (Student + Admin)
Die ZIP wird sowohl ins Student-Home als auch ins Admin-Home entpackt. Gruende:
- **Student:** Hat seine eigene Arbeitskopie
- **Admin/Dozent:** Hat Zugriff auf die gleichen Materialien fuer Support und Kontrolle
- Falls kein Student-Modus aktiv ist: Nur Admin-Home

### `failed_when: false` auf unarchive
Das Entpacken nutzt `failed_when: false`. Gruende:
- Fehlertoleranz bei beschaedigten oder unerwarteten ZIP-Formaten
- Soll den gesamten Lauf nicht blockieren
- Warnung ist ausreichend (Dozent kann manuell pruefen)

### Temp-Verzeichnis `/tmp/zipupload/`
Die ZIP wird erst nach `/tmp/zipupload/upload.zip` kopiert und von dort entpackt (mit `remote_src: yes`). Das ist effizienter als direktes Remote-Entpacken, da die Datei nur einmal uebertragen wird und dann lokal entpackt werden kann.

### Aufraeumen nach Upload
Das Temp-Verzeichnis wird am Ende explizit geloescht. Vermeidet Disk-Verschwendung auf kleinen VMs.

---

## Erweiterungsmoeglichkeiten

### Mehrere ZIP-Dateien
Aktuell wird nur eine ZIP unterstuetzt. Erweiterung:
```yaml
# In deploy.yml: Komma-getrennte Pfade abfragen
zip_file_paths: ["datei1.zip", "datei2.zip"]
```
Dann in der Rolle ueber die Liste iterieren.

### Zielverzeichnis konfigurierbar
Statt hardcoded `~/upload/` eine Variable nutzen:
```yaml
zip_target_dir: "upload"  # oder "materialien", "aufgaben", etc.
```

### tar.gz / tar.bz2 Support
`ansible.builtin.unarchive` unterstuetzt auch tar-Formate. Erweiterung:
- Dateiendung pruefen
- Entsprechendes Entpack-Kommando waehlen

### Entpacken ohne Unterordner
Manche ZIP-Dateien haben einen Root-Ordner (z.B. `Archive/datei1.txt`). Option zum "Flach-Entpacken" ergaenzen.

---

## Bekannte Einschraenkungen

- **Nur eine ZIP-Datei:** Kein Support fuer mehrere Uploads pro Lauf
- **Nur ZIP-Format:** Kein tar, tar.gz, 7z etc.
- **Keine Validierung:** Der ZIP-Inhalt wird nicht geprueft — es wird alles entpackt
- **Groessenlimit:** Grosse ZIP-Dateien (>1 GB) koennen bei langsamer Verbindung timeout-Probleme verursachen
- **Kein Update-Mechanismus:** Bei erneutem Lauf wird die ZIP erneut entpackt (ueberschreibt Student-Aenderungen)
