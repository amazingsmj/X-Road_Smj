#!/bin/bash

# Configuration
BACKUP_DIR="./backups_$(date +%Y%m%d_%H%M%S)"
mkdir -p "$BACKUP_DIR"

VOLUMES=(
    "server1_cs1-db-volume"
    "server1_cs1-conf-volume"
    "server1_ss1-db-volume"
    "server1_ss1-conf-volume"
    "server1_ss1-archive-volume"
    "server1_ss3-db-volume"
    "server1_ss3-conf-volume"
    "server1_ss3-archive-volume"
)

echo "--- Démarrage de la sauvegarde X-Road ---"

# 1. Arrêt des conteneurs
echo "Arrêt des conteneurs..."
docker compose stop

# 2. Sauvegarde de chaque volume
for VOL in "${VOLUMES[@]}"; do
    echo "Sauvegarde du volume : $VOL..."
    docker run --rm -v "$VOL:/data" ubuntu tar cz -C /data . > "$BACKUP_DIR/${VOL}.tar.gz"
done

# 3. Redémarrage des conteneurs
echo "Redémarrage des conteneurs..."
docker compose start

echo "--- Sauvegarde terminée ! ---"
echo "Les archives se trouvent dans : $BACKUP_DIR"
ls -lh "$BACKUP_DIR"
