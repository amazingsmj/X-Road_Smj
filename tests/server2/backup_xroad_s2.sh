#!/bin/bash

# Configuration
BACKUP_DIR="./backups_s2_$(date +%Y%m%d_%H%M%S)"
mkdir -p "$BACKUP_DIR"

VOLUMES=(
    "server2_cs2-db-volume"
    "server2_cs2-conf-volume"
    "server2_ss2-db-volume"
    "server2_ss2-conf-volume"
    "server2_ss2-archive-volume"
)

echo "--- Démarrage de la sauvegarde X-Road Server 2 ---"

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

echo "--- Sauvegarde Server 2 terminée ! ---"
echo "Les archives se trouvent dans : $BACKUP_DIR"
ls -lh "$BACKUP_DIR"
