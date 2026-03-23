# Rolle: che

> **Zweck:** Vollautomatisches Eclipse-Che Setup auf K3s mit Ingress-Nginx, ACME (DHBW), Keycloak und OIDC-Integration.

> **⚠ Experimentell:** Das automatische CHE-Deployment wurde noch nicht ausführlich getestet. In der DHBW Cloud traten zahlreiche Probleme auf, die manuelle Schritte erforderten. Bitte mit entsprechender Vorsicht einsetzen.

---

## Dateistruktur

```
roles/che/
├── handlers/
│   └── main.yml
├── tasks/
│   └── main.yml
├── templates/
│   ├── che-patch.yaml.j2
│   ├── che-realm.json.j2
│   ├── che-tls-certificate.yaml.j2
│   ├── clusterissuer-acme2certifier.yaml.j2
│   └── keycloak-app.yaml.j2
└── vars/
    └── main.yml
```

---

## Reihenfolge (implementiert)

Die Rolle fuehrt die Schritte exakt in dieser Reihenfolge aus:

1. **Ingress-Nginx installieren** (Helm, NodePort)
2. **ACME Zertifikat vorbereiten**
   - Fragt nach Domains fuer Keycloak und Che
   - Fragt nach DHBW E-Mail
   - Fragt ob Domains bereits im self-service fuer die K3s Master-IP eingetragen sind
   - Installiert cert-manager
   - Deaktiviert Traefik
   - Erstellt `ClusterIssuer` `acme2certifier`
3. **Keycloak auf K3s aufsetzen**
   - Fragt nach Anzahl zusaetzlicher Che-User
   - Rendert `che-realm.json` dynamisch
   - Deployt Namespace, ConfigMap, Service, Deployment, Ingress (TLS)
4. **Eclipse Che einrichten**
   - Prueft RAM / Disk
   - Konfiguriert K3s OIDC Parameter in `k3s.service`
   - Restarte K3s
   - Erstellt Che Namespace + TLS Certificate
   - Deployt/aktualisiert Che via `chectl`

---

## Verwendung

In `deploy.yml` wird die Rolle nur ausgefuehrt, wenn Che aktiviert wurde:

```yaml
- role: che
  when: hostvars['localhost']['install_che'] | default(false) | bool
```

Che setzt K3s voraus. Das wird bereits in `deploy.yml` erzwungen.

---

## Variablen

Die wichtigsten Defaults aus `vars/main.yml`:

```yaml
che_namespace: "eclipse-che"
che_keycloak_namespace: "keycloak"
che_clusterissuer_name: "acme2certifier"
che_cert_manager_manifest_url: "https://github.com/cert-manager/cert-manager/releases/download/v1.19.2/cert-manager.yaml"
che_keycloak_image: "quay.io/keycloak/keycloak:26.4.7"
che_keycloak_admin_user: "admin"
che_keycloak_admin_password: "admin"
che_oidc_client_id: "che-private"
che_oidc_client_secret: "DHBW-Cloud-2026"
```

Interaktive Eingaben werden zur Laufzeit abgefragt und als Facts auf `localhost` gespeichert.

---

## Ergebnisdateien

Nach dem Keycloak Setup wird lokal erzeugt:

- `created_keycloak_che_users.txt`

Diese Datei enthaelt:

- Master-IP
- Keycloak/Che URL
- Admin/Basisuser Login
- Generierte zusaetzliche Che-User mit Passwoertern

---

## Hinweise

- Die Rolle arbeitet nur auf dem K3s-Master (`groups['new_nodes'][0]`).
- Fuer ACME muessen die Domains bereits auf die Master-IP zeigen.
- Die OpenStack Security Group muss HTTP/HTTPS Verkehr erlauben.

---

## Design-Entscheidungen

### Nur auf dem Master
Alle CHE-Tasks laufen nur auf dem ersten Node (`che_is_master`). Worker-Nodes werden uebersprungen, da Kubernetes-Deployments zentral ueber die API gesteuert werden.

### ACME via DHBW self-service
Statt Let's Encrypt wird der DHBW-eigene ACME-Endpunkt (acme2certifier) verwendet. Domains muessen vorab im [self-service](https://self-service.dhbw.cloud/) auf die Master-IP eingetragen werden — das wird interaktiv abgefragt und validiert.

### Traefik deaktivieren
K3s bringt standardmaessig Traefik mit. Die Rolle deaktiviert Traefik und installiert stattdessen Ingress-Nginx, da Eclipse Che spezifische Ingress-Annotationen erfordert.

### OIDC-Integration in k3s.service
Die OIDC-Parameter werden direkt in die `k3s.service` Systemd-Unit geschrieben (`--kube-apiserver-arg`). Das ist robuster als eine separate Konfigurationsdatei und ueberlebt K3s-Updates.

### Keycloak Realm als Template
Der `che-realm.json` wird dynamisch generiert (mit konfigurierbaren zusaetzlichen Usern). Das vermeidet manuelles Anlegen von Benutzern in der Keycloak-UI.

---

## Eingebaute Fixes & Workarounds

### Rollout-Waits mit Retries
Jeder Kubernetes-Deployment-Schritt (cert-manager, Ingress-Nginx, Keycloak) wartet mit `retries` und `delay` auf den Rollout. Grund: In einem frisch erstellten K3s-Cluster koennen Deployments anfangs langsamer sein (Image-Downloads, Resource-Scheduling).

### TLS-Secret nicht-blockierend
Der Wait auf das Keycloak TLS-Secret nutzt `failed_when: false`. Grund: ACME-Zertifikate koennen je nach DNS-Propagation laenger dauern. Statt den Lauf abzubrechen, wird ein Hinweis ausgegeben.

### k3s Handler mit flush_handlers
Nach dem OIDC-Patch wird `meta: flush_handlers` aufgerufen, damit der K3s-Restart sofort erfolgt (nicht erst am Ende der Rolle). Nachfolgende Tasks benoetigen die OIDC-Konfiguration.

---

## Erweiterungsmoeglichkeiten

### Monitoring
Prometheus/Grafana Stack auf K3s deployen fuer CHE-Monitoring.

### Backup-Strategie
Keycloak-Realm und CHE-Workspaces regelmaessig sichern (z.B. via CronJob + Volume Snapshots).

### Custom DevFiles
Vorkonfigurierte DevFile-Repositories fuer Vorlesungsinhalte bereitstellen.

---

## Bekannte Einschraenkungen

- **Nur auf K3s:** Kein Support fuer andere Kubernetes-Distributionen
- **Keycloak Admin-Passwort hardcoded:** Default ist `admin/admin` — fuer Produktivbetrieb aendern
- **OIDC Client Secret statisch:** `DHBW-Cloud-2026` ist fest konfiguriert
- **Keine HA:** Keycloak laeuft als einzelne Instanz (kein Cluster-Modus)
- **DNS-Abhaengigkeit:** ACME-Zertifikate erfordern funktionierende DNS-Aufloesung der konfigurierten Domains
- **RAM-Minimum:** Eclipse Che benoetigt mindestens 4 GB RAM auf dem Master-Node
