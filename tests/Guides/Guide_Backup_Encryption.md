# Configuration du Chiffrement des Sauvegardes (Backup Encryption)

Cette documentation explique comment activer le chiffrement des sauvegardes système pour le Security Server (ex: `ss1` ou `ss2`) basé sur l'image Docker `xroad-security-server-sidecar`.

Par défaut, les sauvegardes sont signées mais le chiffrement est **désactivé**. L'activation du chiffrement nécessite la création d'une paire de clés GPG externe, l'importation de la clé publique sur le serveur, et la modification du fichier `local.ini`.

---

## Étape 1 : Générer une paire de clés GPG (Si vous n'en avez pas déjà une)

*Note : Cette étape peut être réalisée sur votre machine hôte locale ( Serveur .201 ou .202) ou sur une machine d'administration sécurisée. Il est déconseillé de générer ou stocker la clé privée à l'intérieur du conteneur X-Road lui-même, car si le serveur est compromis, les sauvegardes le seront aussi.*

Si `gpg` est installé sur votre hôte Ubuntu, exécutez la commande suivante :

```bash
gpg --quick-generate-key backupadmin@monorganisation.com default default never
```
*(Remplacez `backupadmin@monorganisation.com` par un identifiant de votre choix).*

## Étape 2 : Exporter la clé publique

Exportez votre nouvelle clé publique dans un fichier pour pouvoir l'importer dans X-Road :

```bash
gpg --export backupadmin@monorganisation.com > backupadmin.pub
```

## Étape 3 : Copier la clé GPG vers le conteneur du Security Server

Il faut ensuite transférer ce fichier vers le conteneur (`ss2` par exemple) pour pouvoir l'importer dans le trousseau GPG natif d'X-Road.

```bash
docker cp backupadmin.pub ss2:/tmp/backupadmin.pub
```

## Étape 4 : Importer la clé GPG dans le trousseau X-Road

Exécutez cette commande pour importer la clé dans le trousseau GPG interne utilisé par X-Road (situé dans `/etc/xroad/gpghome`) :

```bash
docker exec ss2 gpg --homedir /etc/xroad/gpghome --import /tmp/backupadmin.pub
```

### 💡 Comment trouver l'ID de votre clé
Pour configurer la suite, vous avez besoin de l'**ID de clé**. Exécutez cette commande pour lister toutes les clés :

```bash
docker exec ss2 gpg --homedir /etc/xroad/gpghome --list-keys
```

Le résultat ressemblera à ceci :
```text
pub   rsa3072 2026-02-25 [SC]
      96F20FF6578A5EF90DFBA18D8C003019508B5637
uid           [ unknown] backupadmin@monorganisation.com
```
L'ID de votre clé est la **longue suite de 40 caractères alphanumériques** sur la deuxième ligne (ici `96F20FF6578A5EF9...`). **Copiez cet ID**.

## Étape 5 : Faire confiance à la clé

Pour que les sauvegardes automatiques nocturnes d'X-Road puissent s'exécuter silencieusement sans que GPG demande une confirmation manuelle à chaque fois, vous devez accorder une confiance "Ultime" (Ultimate trust) à cette clé.

1. Ouvrez l'éditeur GPG interactif pour cette clé en remplaçant `<VOTRE_ID_DE_CLE>` par les 40 caractères copiés précédemment :
   ```bash
   docker exec -it ss2 gpg --homedir /etc/xroad/gpghome/ --edit-key <VOTRE_ID_DE_CLE>
   ```
2. Dans le prompt `gpg>`, tapez : `trust` et appuyez sur Entrée.
3. Tapez : `5` (I trust ultimately) et appuyez sur Entrée.
4. Tapez : `y` (pour confirmer) et appuyez sur Entrée.
5. Tapez : `quit` et appuyez sur Entrée pour sortir.

## Étape 6 : Activer le chiffrement dans le Security Server

Il faut maintenant modifier la configuration locale (fichier `local.ini`) pour indiquer à X-Road d'utiliser cette clé.

1. Ajoutez la configuration au fichier `/etc/xroad/conf.d/local.ini` dans le conteneur `ss2` :

   ```bash
   docker exec ss2 bash -c 'echo -e "\n[proxy]\nbackup-encryption-enabled = true\nbackup-encryption-keyids = <VOTRE_ID_DE_CLE>" >> /etc/xroad/conf.d/local.ini'
   ```
   *(N'oubliez pas de remplacer `<VOTRE_ID_DE_CLE>` par l'ID hexadécimal copié plus haut).*

2. Redémarrez le conteneur du Security Server pour appliquer la nouvelle configuration :

   ```bash
   docker restart ss2
   ```

## Étape 7 : Vérification

Pour vérifier que le chiffrement des sauvegardes est bien activé :
1. Connectez-vous à l'interface d'administration de votre Security Server (`https://51.195.11.202:2000`).
2. Allez dans l'onglet **Diagnostics**.
3. Dans la section **Security Server encryption configuration**, la ligne **Backup encryption** devrait maintenant avoir le statut vert "Enabled", et l'ID de votre clé devrait y être listé !

---

## Étape 8 : Comment l'exploiter (Restaurer un backup chiffré)

Au quotidien, les sauvegardes (`/var/lib/xroad/backup/*.tar`) sont automatiquement chiffrées en `.tar.gpg` avec votre clé publique.

Pour restaurer une telle sauvegarde (en cas de crash) sur un **nouveau** serveur, vous devez d'abord la déchiffrer avec votre clé **PRIVÉE** :

1. Transférez le fichier de backup `.gpg` sur votre machine sécurisée contenant la clé privée générée à l'Étape 1.
2. Déchiffrez le fichier :
   ```bash
   gpg --decrypt conf_backup_xxxxx.tar.gpg > conf_backup_restaure.tar
   ```
3. Chargez le fichier `.tar` déchiffré dans l'interface du Security Server (*Settings > Backup and Restore*) pour lancer la restauration.
