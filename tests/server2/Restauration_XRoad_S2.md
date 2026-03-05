# Guide de Restauration de l'Infrastructure X-Road Server 2

Ce document explique comment restaurer vos serveurs X-Road Server 2 (CS2, SS2) à partir des sauvegardes effectuées avec `backup_xroad_s2.sh`.

## Prérequis
- Les archives `.tar.gz` créées lors de la sauvegarde du serveur 2.
- Docker et Docker Compose installés.

## Procédure de Restauration

### 1. Arrêter les conteneurs existants
```bash
docker compose down
```

### 2. Supprimer les volumes corrompus (ATTENTION : Action destructive)
```bash
docker volume rm server2_cs2-db-volume server2_cs2-conf-volume server2_ss2-db-volume server2_ss2-conf-volume server2_ss2-archive-volume
```

### 3. Recréer les volumes et extraire les données
Placez-vous dans le dossier contenant vos archives server 2 et exécutez ces commandes :

```bash
# Exemple pour cs2-db-volume
docker volume create server2_cs2-db-volume
cat server2_cs2-db-volume.tar.gz | docker run --rm -i -v server2_cs2-db-volume:/data ubuntu tar xz -C /data
```

**À répéter pour tous les volumes de server 2 :**
- `server2_cs2-conf-volume`
- `server2_ss2-db-volume`
- `server2_ss2-conf-volume`
- `server2_ss2-archive-volume`

### 4. Redémarrer l'infrastructure
```bash
docker compose up -d
```
