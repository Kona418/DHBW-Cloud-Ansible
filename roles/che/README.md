# Rolle: che

> **Zweck:** Eclipse CHE (Cloud Development Environment) auf dem K3s-Cluster. **Status: Skeleton — noch nicht implementiert.**

---

## Dateistruktur

```
roles/che/
├── tasks/
│   └── main.yml        # Nur Debug-Message (Platzhalter)
├── handlers/
│   └── main.yml        # Leer (Platzhalter)
└── vars/
    └── main.yml        # Platzhalter-Variablen
```

---

## Aktueller Status

Die Rolle ist ein **Skeleton** und fuehrt aktuell nur eine Debug-Nachricht aus:

```
Eclipse CHE Installation ist noch nicht implementiert.
Voraussetzung: K3s Cluster muss laufen.
Geplant: Helm-basiertes Deployment auf K3s.
```

### Vorhandene Variablen (`vars/main.yml`)

```yaml
che_version: "latest"
che_namespace: "eclipse-che"
```

Diese Variablen sind vorbereitet, werden aber noch nicht genutzt.

---

## Verwendung

### Bedingung in `deploy.yml`

```yaml
- role: che
  when: hostvars['localhost']['install_che'] | default(false) | bool
```

### Abhaengigkeiten

CHE erfordert K3s. In `deploy.yml` wird K3s automatisch erzwungen:
```yaml
- name: CHE erfordert K3s
  set_fact:
    install_k3s: "yes"
  when: install_che | bool
```

---

## Geplante Implementierung (aus den TODOs im Code)

Die vollstaendige Implementierung sollte folgende Schritte umfassen:

### 1. Helm installieren
```yaml
- name: Installiere Helm
  ansible.builtin.shell: |
    curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash
  args:
    creates: /usr/local/bin/helm
  when: is_master
```

### 2. CHE Helm Repository hinzufuegen
```yaml
- name: Fuege Eclipse CHE Helm Repo hinzu
  ansible.builtin.shell: |
    export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
    helm repo add eclipse-che https://eclipse-che.github.io/che-operator/
    helm repo update
  when: is_master
```

### 3. CHE Namespace erstellen
```yaml
- name: Erstelle CHE Namespace
  ansible.builtin.shell: |
    export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
    kubectl create namespace {{ che_namespace }} --dry-run=client -o yaml | kubectl apply -f -
  when: is_master
```

### 4. CHE via Helm Chart installieren
```yaml
- name: Installiere Eclipse CHE
  ansible.builtin.shell: |
    export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
    helm upgrade --install che eclipse-che/eclipse-che \
      --namespace {{ che_namespace }} \
      --set cheServer.cheHost=che.{{ k3s_master_public_ip }}.nip.io \
      --version {{ che_version }}
  when: is_master
```

### 5. Ingress/Route konfigurieren
K3s bringt Traefik als Ingress-Controller mit. CHE-Ingress-Ressourcen muessen entsprechend konfiguriert werden.

### 6. Admin-Zugang einrichten
CHE nutzt standardmaessig Keycloak fuer Authentifizierung. Entweder:
- Bestehende Keycloak-Instanz (aus der docker-Rolle) anbinden
- CHE-interne Authentifizierung konfigurieren

---

## Design-Entscheidungen (fuer die Implementierung)

### Helm-basiertes Deployment
Eclipse CHE wird offiziell via Helm Chart bereitgestellt. Alternativen (Operator, chectl) waeren moeglich, aber Helm ist:
- Bereits in K3s-Umgebungen etabliert
- Versionierbar und reproduzierbar
- Einfach zu deinstallieren (`helm uninstall`)

### Eigener Namespace
CHE wird in einem dedizierten Namespace (`eclipse-che`) deployed. Das isoliert CHE-Ressourcen vom Rest des Clusters und erleichtert Debugging und Cleanup.

### `is_master`-Guard
Alle Kubernetes-Operationen laufen nur auf dem Master-Node. Worker-Nodes benoetigen keinen kubectl-Zugang.

---

## Herausforderungen bei der Implementierung

### DNS und Ingress
Eclipse CHE benoetigt hostname-basiertes Routing. Im Uni-Netz ohne DNS:
- **nip.io** nutzen: `che.<ip>.nip.io` mapped automatisch auf die IP
- Oder: NodePort statt Ingress (weniger elegant)

### Ressourcen-Bedarf
CHE ist ressourcenhungrig. Empfohlene Cluster-Groesse:
- Mindestens `gp1.medium` Flavor (4 CPU, 8 GB RAM)
- Mindestens 3 Worker-Nodes

### Authentifizierung
CHE bringt standardmaessig einen eigenen Keycloak mit. Das koennte mit einer eventuell vorhandenen Keycloak-Instanz (aus der docker-Rolle) kollidieren.

---

## Bekannte Einschraenkungen

- **Nicht implementiert:** Die Rolle ist aktuell nur ein Platzhalter
- **Komplexitaet:** CHE-Deployment erfordert erheblich mehr Konfiguration als andere Rollen
- **Ressourcen:** CHE benoetigt deutlich mehr RAM/CPU als K3s allein
- **Wartung:** CHE hat haeufige Releases und kann bei Updates Breaking Changes haben
