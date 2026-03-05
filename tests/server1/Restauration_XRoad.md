# Guide de Restauration de l'Infrastructure X-Road

Ce document explique comment restaurer vos serveurs X-Road à partir des sauvegardes effectuées avec `backup_xroad.sh`.

## Prérequis
- Les archives `.tar.gz` créées lors de la sauvegarde.
- Docker et Docker Compose installés.

## Procédure de Restauration

### 1. Arrêter les conteneurs existants
```bash
docker compose down
```

### 2. Supprimer les volumes corrompus (ATTENTION : Action destructive)
Si vous voulez repartir sur une base propre :
```bash
docker volume rm server1_cs1-db-volume server1_cs1-conf-volume server1_ss1-db-volume server1_ss1-conf-volume server1_ss1-archive-volume server1_ss3-db-volume server1_ss3-conf-volume server1_ss3-archive-volume
```

### 3. Recréer les volumes et extraire les données
Placez-vous dans le dossier contenant vos archives et exécutez ces commandes pour chaque volume :

```bash
# Exemple pour cs1-db-volume
docker volume create server1_cs1-db-volume
cat server1_cs1-db-volume.tar.gz | docker run --rm -i -v server1_cs1-db-volume:/data ubuntu tar xz -C /data
```

**Répétez l'opération pour tous les volumes :**
- `server1_cs1-conf-volume`
- `server1_ss1-db-volume`
- `server1_ss1-conf-volume`
- `server1_ss1-archive-volume`
- `server1_ss3-db-volume`
- `server1_ss3-conf-volume`
- `server1_ss3-archive-volume`

### 4. Redémarrer l'infrastructure
```bash
docker compose up -d
```

## Vérification
Après le redémarrage, vérifiez les interfaces web :
- CS1 : `https://localhost:4000`
- SS1 : `https://localhost:1000`
- SS3 : `https://localhost:3000`

Toutes vos configurations (PIN, clients, services, droits) doivent être présentes.
