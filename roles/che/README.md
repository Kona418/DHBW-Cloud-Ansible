# Rolle: che

> **Zweck:** Vollautomatisches Eclipse-Che Setup auf K3s mit Ingress-Nginx, ACME (DHBW), Keycloak und OIDC-Integration.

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
