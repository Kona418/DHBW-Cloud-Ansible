#!/bin/bash

# Farben
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m'

# 1. Argumente prüfen
RC_FILE="$1"
OPTION="$2"

if [ -z "$RC_FILE" ]; then
    echo -e "${RED}Fehler: Kein RC-File angegeben.${NC}"
    echo "Benutzung: ./start.sh <openrc-file> [--debug]"
    exit 1
fi

if [ ! -f "$RC_FILE" ]; then
    echo -e "${RED}Datei nicht gefunden: $RC_FILE${NC}"
    exit 1
fi

# 2. Debug Flag prüfen
ANSIBLE_FLAGS=""
if [[ "$OPTION" == "--debug" ]]; then
    echo -e "${YELLOW}Debug-Modus aktiviert (-vvv). Mach dich auf viel Text gefasst!${NC}"
    ANSIBLE_FLAGS="-vvv"
fi

# 3. Credentials laden
echo "Lade Credentials aus $RC_FILE ..."
source "$RC_FILE"

# Check ob Variablen da sind
if [ -z "$OS_AUTH_URL" ]; then
    echo -e "${RED}Fehler: RC-Datei scheint leer oder ungültig zu sein.${NC}"
    exit 1
fi

echo -e "${GREEN}Login bereit für Projekt: $OS_PROJECT_NAME${NC}"
echo "Starte Ansible..."
echo "--------------------------------------------------"

# 4. Ansible starten
# Wir übergeben die Flags dynamisch
ansible-playbook deploy.yml -e "use_env_auth=true" $ANSIBLE_FLAGS