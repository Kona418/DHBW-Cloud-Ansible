# Rolle: desktop

> **Zweck:** Installiert eine vollstaendige grafische Desktop-Umgebung (XFCE, GNOME oder KDE) mit Fernzugriff via TigerVNC + noVNC. Ermoeglicht Studenten das Arbeiten ueber den Browser — inklusive Firefox, IntelliJ, VS Code Desktop und LibreOffice.

---

## Dateistruktur

```
roles/desktop/
├── tasks/
│   └── main.yml                        # 408 Zeilen — groesste Rolle im Projekt
├── handlers/
│   └── main.yml                        # VNC + noVNC Restart-Handler
└── templates/
    ├── xstartup.j2                     # VNC Desktop-Start-Skript
    ├── vncserver.user.service.j2       # Systemd User-Service fuer TigerVNC
    └── novnc.service.j2               # Systemd System-Service fuer noVNC
```

---

## Funktionsweise

### Ablauf (in Reihenfolge)

1. **Benutzer ermitteln** — Student-User oder `ansible_user` als Desktop-User
2. **Repositories & Updates** — Universe-Repo, Full Dist-Upgrade
3. **Lokalisierung** — Deutsche Sprachpakete, `de_DE.UTF-8` Locale, deutsches Keyboard-Layout
4. **Cleanup** — Entfernt stoerende Pakete (`gnome-initial-setup`, `update-notifier`)
5. **Firefox** — Snap-Version entfernen, native .deb aus Mozilla PPA (Pin-Priority 1001)
6. **Desktop-Basis** — TigerVNC, noVNC, websockify, LibreOffice, Evince
7. **Desktop-Umgebung** — XFCE, GNOME oder KDE installieren
8. **GNOME-Tweaks** — Privacy-Settings, Notifications, Location deaktivieren; Setup-Done-Marker
6. **VS Code Desktop** — GPG-Key, Repo und Paketinstallation erfolgen bereits in der **common-Rolle**. Die desktop-Rolle konfiguriert nur den Keyring-Fix (`--password-store="basic"`)
10. **IntelliJ** — Community Edition via Snap (classic)
11. **Nextcloud Desktop GUI** — BWSynch&Share Integration
12. **Polkit-Regeln** — Colord + NetworkManager Auth-Popups unterdruecken
13. **VS Code Extensions** — Java Pack, Python, Docker, YAML, GitLens, Dev Containers
14. **VNC-Konfiguration** — Passwort setzen, xstartup erstellen
15. **Service-Management** — Systemd Linger, VNC User-Service, noVNC System-Service

### Desktop-Zugriff

```
Browser → http://<IP>:6080/vnc.html → noVNC (websockify) → TigerVNC (:5901)
```

- **noVNC** lauscht auf Port 6080 (HTTP) und proxied WebSocket-Verkehr
- **TigerVNC** lauscht auf Port 5901 (Display :1) mit 1920x1080 Aufloesung
- **Passwort:** Student-Passwort (bei Student-Modus) oder Root-Passwort

---

## Templates

### `xstartup.j2`
VNC-Startskript das die gewaehlte Desktop-Umgebung startet:
- XFCE → `startxfce4`
- GNOME → `gnome-session` (mit `XDG_CURRENT_DESKTOP=GNOME`)
- KDE → `startplasma-x11`
- Fallback → simples xterm

Enthaelt einen **Snap-Menu-Fix**: Fuegt `/var/lib/snapd/desktop` zu `XDG_DATA_DIRS` hinzu, damit Snap-Apps (IntelliJ, Firefox) im Anwendungsmenue erscheinen.

### `vncserver.user.service.j2`
Systemd **User-Scope** Service fuer TigerVNC:
- Display `:1`, Aufloesung 1920x1080, 24-Bit Farbtiefe
- Laeuft im Vordergrund (`-fg`) fuer Systemd-Monitoring
- **Crash-Recovery:** `ExecStartPre` killt alte Sessions und loescht Lock-Dateien
- `Restart=always` mit 5 Sekunden Verzoegerung

### `novnc.service.j2`
Systemd **System-Scope** Service:
- Startet `websockify` auf Port 6080, proxied zu `localhost:5901`
- Laeuft als `nobody:nogroup` (minimale Rechte)
- `Restart=always`

---

## Verwendung

### Bedingung in `deploy.yml`

```yaml
- role: desktop
  when: hostvars['localhost']['desktop_env'] | default('none') != 'none'
```

### Benoetigte Variablen

| Variable | Quelle | Beschreibung |
|----------|--------|--------------|
| `desktop_env` | `hostvars['localhost']` | `xfce`, `gnome`, `kde` oder `none` |
| `student_mode` | `hostvars['localhost']` | Student-Modus (fuer VNC-Passwort) |
| `root_password` | `hostvars['localhost']` | Fallback VNC-Passwort |
| `current_student_user` | Per-VM Fact | Desktop-User (falls Student) |
| `current_student_password` | Per-VM Fact | VNC-Passwort (falls Student) |

### Produzierte Ergebnisse

- Desktop-Umgebung installiert und konfiguriert
- VNC-Server laeuft auf Display :1 (Port 5901)
- noVNC erreichbar unter `http://<IP>:6080/vnc.html`
- Firefox, IntelliJ, VS Code Desktop, LibreOffice installiert
- Deutsche Locale und Keyboard-Layout

---

## Design-Entscheidungen

### User-Scope VNC-Service statt System-Service
VNC laeuft als **User-Scope Systemd Service** (`~/.config/systemd/user/vncserver.service`). Gruende:
- VNC muss als der Desktop-User laufen (nicht als root)
- User-Scope erlaubt `loginctl enable-linger` fuer Start ohne aktive Login-Session
- Vermeidet `User=`-Direktive in System-Services (die bei einigen Systemd-Versionen problematisch ist)

### noVNC als System-Service
Im Gegensatz zu VNC laeuft noVNC als System-Service mit `nobody`-Rechten. Grund: Es handelt sich nur um einen WebSocket-Proxy, der keine User-Rechte braucht.

### Firefox: Native .deb statt Snap
Ubuntu 22.04+ liefert Firefox als Snap. Die Rolle entfernt den Snap und installiert die native .deb-Version aus dem Mozilla PPA. Gruende:
- Snap-Firefox hat Performance-Probleme in VNC-Sessions
- Snap-Dateisystem-Isolation verursacht Probleme mit Downloads
- Pin-Priority 1001 stellt sicher, dass apt immer die PPA-Version bevorzugt

### VS Code Desktop Installation in common-Rolle verschoben
Die Installation von VS Code Desktop (GPG-Key, Repo, Paket) wurde in die **common-Rolle** verlagert, da VS Code Desktop auch fuer Remote-SSH-Nutzer und Studenten relevant ist. Die desktop-Rolle kuemmert sich nur noch um die Desktop-spezifische Konfiguration (Keyring-Fix, `.desktop`-Datei-Patch, Bash-Alias).

### VS Code Keyring-Fix (`--password-store="basic"`)
VS Code Desktop nutzt standardmaessig den GNOME-Keyring, der in VNC-Sessions oft nicht funktioniert. Der Fix: `--password-store="basic"` wird sowohl in der `.desktop`-Datei als auch als bash-Alias gesetzt.

### GNOME Privacy-Settings vorab deaktivieren
Bei GNOME wuerden diverse Dialoge (Privacy, Location, Update-Notifier) beim ersten Login erscheinen. Die Rolle deaktiviert alles per `gsettings` und erstellt den `gnome-initial-setup-done` Marker.

### Polkit-Regeln
Zwei Polkit-Regeln verhindern Auth-Popups:
- `02-allow-colord.rules` — Farbverwaltung (GNOME/KDE zeigt sonst Auth-Dialog)
- `03-allow-network.rules` — NetworkManager (KDE zeigt sonst Auth-Dialog)

---

## Eingebaute Fixes & Workarounds

### D-Bus-Reparatur im VNC-Handler
Der "Restart VNC"-Handler fuehrt **zwei Schritte** aus:
1. **Root:** Startet `user@$uid.service` neu — das repariert die D-Bus-Verbindung
2. **User:** Startet `vncserver.service` im User-Scope neu

**Hintergrund:** Bei Aenderungen an der VNC-Konfiguration (z.B. xstartup) wuerde ein einfacher `systemctl --user restart` oft mit "D-Bus connection terminated" fehlschlagen. Der Workaround startet erst den gesamten User-Manager neu.

### VNC Crash-Recovery
Das Service-Template enthaelt `ExecStartPre`-Befehle:
- `vncserver -kill :1` — Beendet eventuelle Zombie-Sessions
- `rm -f /tmp/.X11-unix/X1 /tmp/.X1-lock` — Loescht verwaiste Lock-Dateien

Ohne diese Befehle wuerde VNC nach einem Absturz nicht mehr starten ("Display :1 already in use").

### Lock-Datei-Bereinigung vor Service-Start
Zusaetzlich zur `ExecStartPre`-Logik bereinigt die Rolle Lock-Dateien auch in den Tasks:
```
rm -f /tmp/.X1-lock /tmp/.X11-unix/X1 ~/.vnc/*.pid
```

### Snap-Menu-Fix in xstartup
Snap-Anwendungen (IntelliJ, Firefox) erscheinen nicht im Desktop-Menue, weil der VNC-Prozess `XDG_DATA_DIRS` nicht standardmaessig den Snap-Pfad enthaelt. Der Fix fuegt `/var/lib/snapd/desktop` explizit hinzu.

### Alte Systemd-Unit entfernen
Die Rolle entfernt `/etc/systemd/system/vncserver@.service` — ein Ueberbleibsel einer frueheren Implementierung, die einen System-Service statt User-Service nutzte.

---

## Erweiterungsmoeglichkeiten

### Aufloesung konfigurierbar
Aktuell hardcoded auf 1920x1080. Koennte als Variable ausgelagert werden:
```yaml
vnc_resolution: "1920x1080"
```

### Wallpaper-Customization
Ein benutzerdefiniertes Wallpaper koennte per Template oder File-Copy auf den Desktop gesetzt werden.

### Weitere Desktop-Environments
Theoretisch erweiterbar auf Cinnamon, MATE, etc. Erfordert:
1. Neues Paket in der Install-Task
2. Neuen Block in `xstartup.j2`
3. Neue Option im Prompt (`deploy.yml`)

### Multi-Monitor-Support
Mehrere VNC-Displays (`:1`, `:2`, ...) fuer verschiedene Aufloesungen.

---

## Bekannte Einschraenkungen

- **Nur ein Display:** `:1` ist hardcoded — kein Multi-Display-Support
- **Performance:** GNOME ist in VNC deutlich langsamer als XFCE
- **Audio:** Kein Audio-Support ueber noVNC/VNC
- **Clipboard:** Funktioniert nur ueber das noVNC-Seitenmenue (nicht native Tastenkuerzel)
- **GNOME/KDE Installationszeit:** 10-20 Minuten fuer die Desktop-Pakete
- **Kein SSL auf noVNC:** Port 6080 ist unverschluesseltes HTTP
