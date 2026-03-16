# Rolle: jupyter

> **Zweck:** Startet JupyterLab (Data Science Notebook) als Docker-Container auf Port 8888. Enthaelt Python, R, Julia sowie Pandas, NumPy, SciPy und Matplotlib — fertig konfiguriert fuer Data-Science-Vorlesungen.

---

## Dateistruktur

```
roles/jupyter/
└── tasks/
    └── main.yml    # Container-Start mit Token-Auth und Volume-Mount
```

Keine `vars/`, `handlers/` oder `templates/` — alles in einem Task-File.

---

## Funktionsweise

### Ablauf

1. **Benutzer ermitteln** — `current_student_user` oder `ansible_user`
2. **Arbeitsverzeichnis erstellen** — `~/jupyter_data/` im Home des Users
3. **Container starten** — `jupyter/datascience-notebook:latest`
   - **Mit Student:** Container laeuft als root, UID-Mapping via `NB_UID`, `CHOWN_HOME`
   - **Ohne Student:** Simpler Container ohne UID-Mapping

### Zugriff

```
Browser → http://<IP>:8888?token=<jupyter_pass>
```

- Token: Generiertes `jupyter_pass` (wird in `created_vms_info.txt` ausgegeben)
- Arbeitsverzeichnis im Browser: `/home/jovyan/work/`
- Persistentes Verzeichnis auf der VM: `~/jupyter_data/`

---

## Verwendung

### Bedingung in `deploy.yml`

```yaml
- role: jupyter
  when: hostvars['localhost']['install_jupyter'] | default(false) | bool
```

### Abhaengigkeiten

Die Jupyter-Rolle erfordert Docker. In `deploy.yml` wird Docker automatisch erzwungen:
```yaml
- name: Erzwinge Docker fuer Jupyter
  set_fact:
    install_docker: "yes"
  when: install_jupyter | bool
```

### Benoetigte Variablen

| Variable | Quelle | Beschreibung |
|----------|--------|--------------|
| `jupyter_pass` | `hostvars['localhost']` | Token fuer JupyterLab-Zugang |
| `student_mode` | `hostvars['localhost']` | Bestimmt Container-Startmodus |
| `current_student_user` | Per-VM Fact (optional) | User fuer Volume-Ownership |
| `current_student_uid` | Per-VM Fact (optional) | UID fuer NB_UID-Mapping |

### Produzierte Ergebnisse

- JupyterLab Container laeuft und ist neustart-persistent (`restart: always`)
- Port 8888 erreichbar
- `~/jupyter_data/` persistiert Notebooks und Daten

---

## Design-Entscheidungen

### `jupyter/datascience-notebook` Image
Das offizielle Jupyter Data Science Notebook wird verwendet. Es enthaelt:
- Python 3 mit Pandas, NumPy, SciPy, Matplotlib, Scikit-learn
- R mit ggplot2, tidyverse
- Julia
- JupyterLab UI

Vorteil: Kein eigenes Image noetig, umfangreicher Paket-Stack out-of-the-box.

### Zwei Container-Varianten (Student / Non-Student)
Es gibt zwei separate `docker_container`-Tasks statt eines parametrisierten. Grund:

**Student-Modus:**
```yaml
env:
  NB_UID: "{{ current_student_uid }}"
  CHOWN_HOME: "yes"
  CHOWN_HOME_OPTS: "-R"
user: root
```
Der Container laeuft als root, setzt aber `NB_UID` damit Dateien im Volume dem Student gehoeren. `CHOWN_HOME` korrigiert Berechtigungen.

**Non-Student-Modus:**
Simpler Container ohne UID-Mapping. Dateien gehoeren dem Standard-User (`jovyan`, UID 1000).

### Token-Auth statt Passwort
JupyterLab nutzt `JUPYTER_TOKEN` statt Passwort. Das Token wird als URL-Parameter uebergeben (`?token=...`). Vorteil: Einfacher Zugriff per Link aus der Info-Datei.

### Persistentes Volume statt Container-Storage
`~/jupyter_data/` wird als Volume nach `/home/jovyan/work/` gemountet. Dadurch ueberleben Notebooks und Daten einen Container-Neustart oder -Update.

---

## Eingebaute Fixes & Workarounds

### UID-Mapping mit `user: root`
Das Jupyter-Image laeuft normalerweise als User `jovyan` (UID 1000). Wenn ein Student eine andere UID hat (z.B. 1001), stimmen die Volume-Berechtigungen nicht. Die Loesung: Container startet als `root`, setzt `NB_UID` auf die Student-UID und `CHOWN_HOME=yes` korrigiert alle Berechtigungen.

### `GRANT_SUDO: "yes"`
Erlaubt dem Notebook-User `sudo` im Container. Nuetzlich fuer `pip install` von zusaetzlichen Paketen aus Notebooks heraus.

---

## Erweiterungsmoeglichkeiten

### Eigenes Docker-Image
Fuer spezifische Vorlesungsinhalte ein Custom-Image bauen:
```dockerfile
FROM jupyter/datascience-notebook:latest
RUN pip install keras tensorflow torch
```
Dann in `main.yml` den Image-Namen aendern.

### Weitere Python-Pakete via requirements.txt
Eine `requirements.txt` per Volume oder `COPY` in den Container einbinden:
```yaml
volumes:
  - "{{ jupyter_home }}/jupyter_data:/home/jovyan/work"
  - "./requirements.txt:/tmp/requirements.txt"
env:
  JUPYTER_ENABLE_LAB: "yes"
```

### GPU-Support
Fuer Machine-Learning-Vorlesungen: NVIDIA Container Toolkit installieren und Container mit `--gpus all` starten (erfordert GPU-faehige OpenStack-Flavor).

### Mehrere Notebooks
Aktuell laeuft nur eine JupyterLab-Instanz. Fuer Multi-User: JupyterHub als Container deployen.

---

## Bekannte Einschraenkungen

- **Kein SSL:** Port 8888 ist unverschluesseltes HTTP
- **Einheitlicher Token:** Alle VMs teilen denselben `jupyter_pass`
- **Image-Download:** `datascience-notebook` ist ~6 GB gross — erster Start dauert entsprechend
- **Kein automatisches Paket-Update:** Container nutzt die im Image enthaltenen Paket-Versionen
- **Nur ein Notebook-Server:** Kein JupyterHub / Multi-User in dieser Konfiguration
