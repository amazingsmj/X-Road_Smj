# Guide de Sauvegarde et Restauration Docker (Cas Pratique : X-Road ss2)

Oui ✅ **on peut sauvegarder un conteneur Docker**, mais il faut bien comprendre **ce que l'on veut sauvegarder exactement** pour ne pas perdre la base de données d'X-Road (PostgreSQL) en route.

Un conteneur Docker comme votre `ss2` contient :

1. 🔹 Une **image** (Fournie par NIIS/X-Road)
2. 🔹 Un **système de fichiers modifié** (Ce que vous avez installé dedans)
3. 🔹 Des **données (volumes)** (La configuration locale `local.ini`, les certificats, le vrai PostgreSQL)
4. 🔹 Une **configuration (ports, variables, réseau)** (Votre `docker-compose.yml`)

Selon le besoin, la méthode change 👇

---

# 🥇 1️⃣ Sauvegarder l’état d’un conteneur (snapshot)

Si tu veux sauvegarder les modifications faites "en dur" dans un conteneur (par exemple, si vous avez installé `nano` ou `curl` manuellement dedans, **mais cela ne sauvegarde pas la base de données PostgreSQL ni `/etc/xroad` qui sont des volumes**) :

```bash
docker commit ss2 ss2_snapshot
```

Ensuite tu peux exporter l’image pour la transférer ailleurs :

```bash
docker save -o ss2_snapshot.tar ss2_snapshot
```

👉 Cela sauvegarde l’image sous forme de fichier `.tar`.

Pour restaurer sur une autre machine :

```bash
docker load -i ss2_snapshot.tar
```
*(Attention : Ne suffit pas du tout pour restaurer un X-Road fonctionnel)*

---

# 🥈 2️⃣ Sauvegarder un conteneur complet (export brut)

```bash
docker export ss2 -o ss2_backup.tar
```

Pour restaurer :

```bash
docker import ss2_backup.tar ss2_custom_image
```

⚠️ Attention :
* `export` ne garde pas l’historique.
* **Ne sauvegarde pas les volumes** (Donc pas de base de données, pas de clés GPG !).
* Ne garde pas la config réseau/ports.
* Inutile pour X-Road.

---

# 🥉 3️⃣ Sauvegarder les données (le plus important en pratique)

**C'est cette méthode qu'il faut utiliser pour X-Road.**
Votre conteneur `ss2` utilise des **volumes Docker** ou des **bind mounts** pour stocker PostgreSQL et `/etc/xroad`. C’est ça qu’il faut sauvegarder pour survivre à un `docker compose down -v`.

Lister les volumes utilisés par ss2 :

```bash
docker inspect -f '{{ json .Mounts }}' ss2
```

**Script pour sauvegarder tous vos volumes X-Road d'un coup propre :**

```bash
# Arrêter ss2 pour que la base PostgreSQL ne soit pas corrompue pendant la copie
docker stop ss2

# Utiliser un conteneur jetable alpine pour zipper les volumes
docker run --rm \
  --volumes-from ss2 \
  -v $(pwd):/backup \
  alpine \
  tar czf /backup/ss2_volumes_backup_complet.tar.gz /var/lib/xroad /etc/xroad /var/lib/postgresql/data

# Relancer ss2
docker start ss2
```

Pour restaurer (après avoir recréé un conteneur vierge ou les volumes vides) :

```bash
docker run --rm \
  --volumes-from ss2 \
  -v $(pwd):/backup \
  alpine \
  tar xzf /backup/ss2_volumes_backup_complet.tar.gz -C /
```

👉 En production, c’est **la sauvegarde des volumes** qui garantit que vous ne perdrez aucun logs, aucune base, et aucun membre X-Road.

---

# 🛡️ 4️⃣ L'Alternative X-Road Native (Le meilleur des deux mondes)

Plutôt que de manipuler brutalement les volumes Docker, la méthode 100% "X-Road certifiée" consiste simplement à copier le fichier `.tar.gpg` (le backup crypté natif que nous avons configuré tout l'heure) **en dehors de Docker**.

```bash
# Sauvegarder "X-Road" sans se soucier de l'architecture Docker
docker cp ss2:/var/lib/xroad/backup/ /root/xroad_backups/
```

Pour restaurer : 
On installe un conteneur X-Road 100% neuf, on déchiffre ce fichier (`gpg --decrypt`), et on l'upload via l'interface web Admin. X-Road s'occupe de repeupler PostgreSQL et les configurations tout seul !

---

# 🧠 Bonne pratique DevOps (Résumé pour votre X-Road)

En réalité, on ne sauvegarde presque jamais un conteneur directement.

On sauvegarde (et on met sur un serveur NAS ou un Cloud) :

* ✅ Le dossier contenant votre `docker-compose.yml`
* ✅ Le fichier `.env` si vous en avez un.
* ✅ Les clés privées GPG (Générées aujourd'hui : `backupadmin`, `archiveadmin`)
* ✅ **MÉTHODE A :** Le fichier natif `conf_backup_xxxx.tar.gpg` généré toutes les nuits.
* ✅ **MÉTHODE B :** Les volumes Docker bruts (pour une restauration instantanée).

Puis on reconstruit avec un simple :

```bash
docker compose up -d
```
