#!/bin/bash

# Farben
GREEN='\033[0;32m'
BLUE='\033[0;34m'
RED='\033[0;31m'
NC='\033[0m'

# --- KONFIGURATION DER FLAVORS ---
# Format: "Name|VCPU|RAM|Disk"
KNOWN_FLAVORS=(
    "m1.extra_tiny|1|256 MB|0 GB"
    "cb1.small|1|1 GB|10 GB"
    "cb1.medium|2|2 GB|10 GB"
    "gp1.small|1|2 GB|10 GB"
    "mb1.small|1|3 GB|10 GB"
    "gp1.medium|2|4 GB|10 GB"
    "cb1.large|4|4 GB|10 GB"
    "l4-gpu-flavor|2|4 GB|40 GB"
    "mb1.medium|2|6 GB|10 GB"
    "l4-passthrough|4|8 GB|40 GB"
    "gp1.large|4|8 GB|10 GB"
    "mb1.large|4|12 GB|10 GB"
    "win.largedisk|8|15.6 GB|120 GB"
    "m1.extra_large|8|16 GB|40 GB"
)

# Funktion: Tabelle anzeigen
print_flavor_table() {
    echo -e "${BLUE}Verfügbare Flavors:${NC}"
    printf "${BLUE}%-20s %-10s %-10s %-10s${NC}\n" "NAME" "VCPU" "RAM" "DISK"
    echo "--------------------------------------------------------"
    for flavor in "${KNOWN_FLAVORS[@]}"; do
        IFS="|" read -r name vcpu ram disk <<< "$flavor"
        printf "%-20s %-10s %-10s %-10s\n" "$name" "$vcpu" "$ram" "$disk"
    done
    echo "--------------------------------------------------------"
    echo ""
}

# Funktion: Validierung der Eingabe
get_valid_flavor() {
    local prompt_text=$1
    local default_val=$2
    
    while true; do
        read -p "$prompt_text [$default_val]: " user_input
        user_input=${user_input:-$default_val}

        # Prüfen ob input in der Liste ist
        local found=0
        for flavor in "${KNOWN_FLAVORS[@]}"; do
            IFS="|" read -r name rest <<< "$flavor"
            if [[ "$name" == "$user_input" ]]; then
                found=1
                break
            fi
        done

        if [[ $found -eq 1 ]]; then
            echo "$user_input"
            return 0
        else
            echo -e "${RED}Fehler: Flavor '$user_input' existiert nicht. Bitte wähle einen aus der Liste.${NC}"
        fi
    done
}

# --- START DES SKRIPTS ---

echo -e "${BLUE}=== DHBW Cloud Ansible - Environment Setup ===${NC}"
echo "Konfiguriere deine Umgebungsvariablen für 'group_vars/all.yml'."
echo ""

# 1. Basis-Infos (Profil-Abfrage entfernt)

read -p "Netzwerk Name [public-net]: " NET_NAME
NET_NAME=${NET_NAME:-public-net}

read -p "SSH Keypair Name: " KEY_NAME
if [ -z "$KEY_NAME" ]; then
    echo -e "${RED}SSH Keypair Name darf nicht leer sein!${NC}"
    exit 1
fi

read -p "VM Namens-Prefix [dhbw-lab]: " VM_PREFIX
VM_PREFIX=${VM_PREFIX:-dhbw-lab}

read -p "Security Group [default]: " SEC_GROUP
SEC_GROUP=${SEC_GROUP:-default}

# 2. Flavor Auswahl mit Tabelle und Check
echo ""
echo "--- Flavor Konfiguration ---"
print_flavor_table

echo "Bitte definiere deine Standard-Größen:"
# Wir nutzen gp1.small als Default
FLAVOR_SMALL=$(get_valid_flavor "Flavor für 'Small' (min 2GB RAM empfohlen)" "gp1.small")

# Wir nutzen gp1.medium als Default
FLAVOR_MEDIUM=$(get_valid_flavor "Flavor für 'Medium'" "gp1.medium")

# Wir nutzen gp1.large als Default
FLAVOR_LARGE=$(get_valid_flavor "Flavor für 'Large'" "gp1.large")


# 3. Datei schreiben
mkdir -p group_vars
cat > group_vars/all.yml <<EOF
---
# Environment Konfiguration
# Generiert am $(date)

# Hinweis: Authentifizierung erfolgt über Umgebungsvariablen (openrc Datei)
network_name: "$NET_NAME"
keypair_name: "$KEY_NAME"
security_group: "$SEC_GROUP"
vm_name_prefix: "$VM_PREFIX"

# Definierte Flavors
flavor_small: "$FLAVOR_SMALL"
flavor_medium: "$FLAVOR_MEDIUM"
flavor_large: "$FLAVOR_LARGE"

# VS Code Extensions
vscode_extensions:
  - vscjava.vscode-java-pack
  - ms-python.python
  - ms-azuretools.vscode-docker
  - ms-vscode-remote.remote-containers
  - redhat.vscode-yaml
  - eamodio.gitlens
EOF

echo ""
echo -e "${GREEN}Setup erfolgreich! Konfiguration gespeichert in 'group_vars/all.yml'.${NC}"