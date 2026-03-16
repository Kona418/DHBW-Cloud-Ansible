# Rolle: k3s

> **Zweck:** Installiert einen leichtgewichtigen Kubernetes-Cluster mit K3s (1 Master + N Worker). Erstellt eine lokale Kubeconfig-Datei und deployed optional das Kubernetes Dashboard. Nur im 1zuN-Cluster-Modus verwendet.

---

## Dateistruktur

```
roles/k3s/
└── tasks/
    └── main.yml    # Master-/Worker-Setup, Kubeconfig, Dashboard
```

Keine `vars/`, `handlers/` oder `templates/` — alles in einem Task-File.

---

## Funktionsweise

### Ablauf

1. **Master/Worker identifizieren**
   - Erste VM in `new_nodes` = Master
   - Alle anderen = Worker
   - Interne IP fuer Cluster-Kommunikation, Public IP fuer Kubeconfig

2. **Master Setup**
   - K3s Server installieren mit `--tls-san <public_ip>`
   - Auf Node-Token warten (`/var/lib/rancher/k3s/server/node-token`)
   - Token auslesen und via `delegate_to: localhost` global verfuegbar machen

3. **Worker Setup**
   - K3s Agent installieren mit `K3S_URL` (Master interne IP) und `K3S_TOKEN`
   - Jeder Worker verbindet sich automatisch mit dem Master

4. **Kubeconfig erstellen**
   - Originale Kubeconfig vom Master lesen (`/etc/rancher/k3s/k3s.yaml`)
   - `127.0.0.1` durch Public IP ersetzen (Jinja2 `regex_replace`)
   - Als `./kubeconfig_dhbw` lokal speichern (Mode 0600)

5. **Kubernetes Dashboard** (optional)
   - Dashboard v2.7.0 deployen
   - Insecure-Login aktivieren (HTTP)
   - Service auf NodePort 30080 patchen
   - `admin-user` ServiceAccount mit `cluster-admin` Rolle erstellen

### Cluster-Architektur

```
                    ┌─────────────────────┐
                    │   Master (Node 0)   │
                    │   K3s Server        │
                    │   Port 6443 (API)   │
                    │   Port 30080 (Dash) │
                    └──────┬──────────────┘
                           │ Interne IP
                ┌──────────┼──────────┐
                │                     │
        ┌───────┴─────┐      ┌───────┴─────┐
        │ Worker (1)  │      │ Worker (2)  │
        │ K3s Agent   │      │ K3s Agent   │
        └─────────────┘      └─────────────┘
```

---

## Verwendung

### Bedingung in `deploy.yml`

```yaml
- role: k3s
  when: hostvars['localhost']['install_k3s'] | default(false) | bool
```

### Voraussetzungen

- Mindestens 3 VMs (wird in `deploy.yml` erzwungen)
- Kein Docker noetig (K3s bringt eigenes containerd mit)

### Benoetigte Variablen

| Variable | Quelle | Beschreibung |
|----------|--------|--------------|
| `install_k3s` | `hostvars['localhost']` | Bool: K3s installieren? |
| `install_k8s_dashboard` | `hostvars['localhost']` | Bool: Dashboard deployen? |

### Produzierte Ergebnisse

- K3s Cluster laeuft (1 Master + N Worker)
- `./kubeconfig_dhbw` lokal gespeichert (fuer `kubectl` von ausserhalb)
- Dashboard auf `https://<master_ip>:30080` (falls aktiviert)
- `admin-user` ServiceAccount fuer Dashboard-Login

### Kubeconfig nutzen (lokal)

```bash
export KUBECONFIG=$(pwd)/kubeconfig_dhbw
kubectl get nodes
kubectl get pods -A
```

### Dashboard-Token generieren (auf der VM)

```bash
ssh ubuntu@<master_ip>
sudo kubectl -n kubernetes-dashboard create token admin-user
```

---

## Design-Entscheidungen

### Master-Identifikation ueber Index
Der erste Node in der `new_nodes`-Gruppe ist immer der Master. Das ist deterministisch, da die VMs in fester Reihenfolge erstellt werden. Vorteil: Kein separates Label-System noetig.

### `--tls-san` fuer Public IP
K3s generiert ein SSL-Zertifikat fuer den API-Server. Standardmaessig gilt dieses nur fuer `localhost` und die interne IP. `--tls-san <public_ip>` fuegt die oeffentliche IP hinzu, damit `kubectl` auch von ausserhalb den Cluster ansprechen kann ohne Zertifikatfehler.

### Interne IP fuer Cluster-Kommunikation
Worker verbinden sich ueber die **interne** IP zum Master (`ansible_default_ipv4.address`). Die Public IP wird nur fuer externen Zugriff (Kubeconfig) genutzt. Vorteil: Cluster-Traffic bleibt im internen Netzwerk.

### Token-Delegation via `delegate_to: localhost`
Das K3s-Node-Token wird vom Master gelesen und als Fact auf `localhost` abgelegt (`global_k3s_token`). So koennen die Worker-Tasks darauf zugreifen, obwohl sie auf anderen Hosts laufen.

### Kubeconfig-Patch per Jinja2 statt `sed`
```yaml
content: "{{ kubeconfig | regex_replace('https://(127\\.0\\.0\\.1|localhost):6443', 'https://' + public_ip + ':6443') }}"
```
Jinja2 `regex_replace` statt `sed` oder `lineinfile`. Gruende:
- OS-agnostisch (kein sed-Syntax-Unterschied macOS/Linux)
- Laeuft komplett in Ansible (Python), kein Shell-Aufruf
- Sauberer und besser testbar

### Dashboard auf NodePort 30080
Das Dashboard wird per Patch auf NodePort 30080 gesetzt (statt dem Standard ClusterIP). Grund: Direkter Zugriff ueber den Browser ohne Ingress-Controller oder `kubectl port-forward`.

### Insecure Login aktiviert
Dashboard bekommt `--enable-insecure-login`. Grund: Im Uni-Netz ist HTTPS mit selbstsignierten Zertifikaten unpraktisch. Der NodePort erlaubt HTTP-Zugriff.

---

## Eingebaute Fixes & Workarounds

### K3s-API-Readiness-Check
Vor dem Dashboard-Deployment wird gewartet, bis die K3s-API antwortet:
```yaml
retries: 10
delay: 5
until: k3s_ready.rc == 0
```
Ohne diesen Check wuerden `kubectl apply`-Befehle fehlschlagen, weil der API-Server noch nicht bereit ist.

### `creates:`-Guard auf Installationsbefehle
Sowohl Master- als auch Worker-Installation nutzen `creates:`:
- Master: `creates: /usr/local/bin/k3s`
- Worker: `creates: /usr/local/bin/k3s-agent`

Das macht die Installation idempotent — bei erneutem Lauf wird K3s nicht neu installiert.

### Dashboard-Installations-Marker
`/var/lib/rancher/k3s/server/manifests/.dashboard-installed` wird als Marker-Datei erstellt. Den `creates:`-Guard auf dem Shell-Task stellt sicher, dass das Dashboard nur einmal deployed wird.

### Dashboard Rollout-Wait
Nach dem Insecure-Login-Patch wird auf den Rollout gewartet:
```yaml
kubectl rollout status deployment/kubernetes-dashboard --timeout=120s
```
Stellt sicher, dass das Dashboard nach dem Patch tatsaechlich laeuft, bevor der naechste Task startet.

---

## Erweiterungsmoeglichkeiten

### Multi-Master HA
Aktuell: 1 Master (Single Point of Failure). K3s unterstuetzt Multi-Master mit eingebetteter etcd-Datenbank:
```bash
curl -sfL https://get.k3s.io | sh -s - server --cluster-init
```
Erfordert Anpassungen an der Master-/Worker-Logik.

### Helm-Charts deployen
Nach K3s-Installation weitere Applikationen via Helm installieren:
```yaml
- name: Installiere Helm
  shell: curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash

- name: Deploye Prometheus Stack
  shell: |
    helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
    helm install monitoring prometheus-community/kube-prometheus-stack
```

### Ingress-Controller
K3s bringt Traefik als Standard-Ingress mit. Fuer Custom-Konfiguration:
```yaml
curl -sfL https://get.k3s.io | sh -s - server --disable traefik
# Dann eigenen Ingress installieren (z.B. NGINX)
```

### Monitoring-Stack
Prometheus + Grafana als Helm-Chart fuer Cluster-Monitoring.

### Persistent Volume Provisioner
K3s bringt `local-path-provisioner` mit. Fuer produktivere Setups: Longhorn oder NFS-Provisioner.

---

## Bekannte Einschraenkungen

- **Single Master:** Kein HA — wenn der Master ausfaellt, ist der Cluster nicht erreichbar
- **Kein persistenter Storage:** Nur `local-path` Provisioner (Daten nur auf einem Node)
- **Mindestens 3 VMs:** Wird in `deploy.yml` erzwungen (1 Master + 2 Worker)
- **Dashboard v2.7.0:** Aeltere Version, neuere Versionen haben andere Deployment-Methode
- **Kein automatisches Upgrade:** K3s-Version wird bei Installation festgelegt
- **NodePort-Bereich:** Standard ist 30000-32767, nicht konfiguriert
