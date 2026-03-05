#!/bin/bash

# Configuration
BASE_DIR=$(pwd)
BACKUP_DATE=$(date +%Y%m%d_%H%M%S)
BACKUP_ROOT="$BASE_DIR/backups_all_$BACKUP_DATE"

mkdir -p "$BACKUP_ROOT"

# Liste des projets et leurs répertoires
PROJECTS=(
    "server1"
    "server2"
)

# Liste exhaustive des volumes à sauvegarder
VOLUMES=(
    "server1_cs1-db-volume"
    "server1_cs1-conf-volume"
    "server1_ss1-db-volume"
    "server1_ss1-conf-volume"
    "server1_ss1-archive-volume"
    "server1_ss3-db-volume"
    "server1_ss3-conf-volume"
    "server1_ss3-archive-volume"
    "server2_cs2-db-volume"
    "server2_cs2-conf-volume"
    "server2_ss2-db-volume"
    "server2_ss2-conf-volume"
    "server2_ss2-archive-volume"
)

echo "--- Démarrage de la sauvegarde Globale X-Road ($BACKUP_DATE) ---"

# 1. Arrêt de tous les conteneurs
echo "Arrêt de tous les conteneurs (Server 1 & Server 2)..."
for PROJECT in "${PROJECTS[@]}"; do
    cd "$BASE_DIR/$PROJECT" && docker compose stop
done

cd "$BASE_DIR"

# 2. Sauvegarde de chaque volume
echo "Archivage des volumes..."
for VOL in "${VOLUMES[@]}"; do
    # On vérifie si le volume existe
    if docker volume inspect "$VOL" >/dev/null 2>&1; then
        echo "[OK] Sauvegarde du volume : $VOL..."
        docker run --rm -v "$VOL:/data" ubuntu tar cz -C /data . > "$BACKUP_ROOT/${VOL}.tar.gz"
    else
        echo "[SKIP] Le volume $VOL n'existe pas, saut..."
    fi
done

# 3. Redémarrage de tous les services
echo "Redémarrage de tous les services..."
for PROJECT in "${PROJECTS[@]}"; do
    cd "$BASE_DIR/$PROJECT" && docker compose start
done

cd "$BASE_DIR"

echo "--- Sauvegarde globale terminée ! ---"
echo "Répertoire de sauvegarde : $BACKUP_ROOT"
ls -lh "$BACKUP_ROOT"
