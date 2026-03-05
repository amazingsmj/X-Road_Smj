# Configuration du Chiffrement des Archives (Message Log Archive Encryption)

Cette documentation explique comment activer le chiffrement et le groupement des archives du journal des messages (Message Log) pour le Security Server (ex: `ss1` ou `ss2`).

Contrairement au chiffrement des sauvegardes, les archives peuvent être groupées par "Membre" et chaque membre peut avoir sa propre clé de chiffrement GPG.

---

## Étape 1 : Générer une paire de clés GPG pour les archives

*Note : Comme pour les backups, générez cette clé sur une machine sûre.*

Exécutez la commande suivante pour générer une clé dédiée à l'archivage (remplacez les valeurs par celles de votre organisation) :

```bash
gpg --quick-generate-key archiveadmin@monorganisation.com default default never
```

## Étape 2 : Exporter la clé publique

Exportez la clé publique vers un fichier :

```bash
gpg --export archiveadmin@monorganisation.com > archiveadmin.pub
```

## Étape 3 : Copier la clé vers le conteneur du Security Server

Transférez le fichier vers le conteneur (`ss2` par exemple) :

```bash
docker cp archiveadmin.pub ss2:/tmp/archiveadmin.pub
```

## Étape 4 : Importer la clé dans le trousseau d'archivage X-Road

Contrairement aux sauvegardes qui utilisent le trousseau par défaut, la documentation recommande (bien que ce soit optionnel si non défini) d'utiliser le même dossier `/etc/xroad/gpghome` par défaut.

```bash
docker exec ss2 gpg --homedir /etc/xroad/gpghome --import /tmp/archiveadmin.pub
```

### 💡 Trouver l'ID de la clé

Listez les clés pour trouver l'ID (40 caractères) de votre nouvelle clé `archiveadmin` :

```bash
docker exec ss2 gpg --homedir /etc/xroad/gpghome --list-keys
```
**Copiez l'ID de la clé.**

## Étape 5 : Faire confiance à la clé

Accordez la confiance "Ultime" à cette clé pour permettre le chiffrement automatique :

1. Ouvrez l'éditeur (remplacez `<VOTRE_ID_DE_CLE_ARCHIVE>` par l'ID copié) :
   ```bash
   docker exec -it ss2 gpg --homedir /etc/xroad/gpghome/ --edit-key <VOTRE_ID_DE_CLE_ARCHIVE>
   ```
2. Dans le prompt `gpg>`, tapez : `trust` et appuyez sur Entrée.
3. Tapez : `5` (I trust ultimately) et appuyez sur Entrée.
4. Tapez : `y` (pour confirmer) et appuyez sur Entrée.
5. Tapez : `quit` et appuyez sur Entrée.

## Étape 6 : Créer le fichier de mapping (Routage des clés)

X-Road a besoin de savoir quelle clé utiliser pour quel membre. Il faut créer un fichier de "mapping".
Dans cet exemple, nous allons mapper le membre `pooltpv/COM/1234` de l'instance X-Road à cette clé. 

*Adaptez l'identifiant du membre (`INSTANCE/classe/code`) à votre configuration exacte !*

Créez le fichier de mapping dans le conteneur en l'écrivant directement. **Assurez-vous de remplacer `<VOTRE_ID_DE_CLE_ARCHIVE>` par le vrai ID.**

```bash
docker exec ss2 bash -c 'echo "MEMBER_INSTANCE/MEMBER_CLASS/MEMBER_CODE = <VOTRE_ID_DE_CLE_ARCHIVE>" > /etc/xroad/messagelog/archive-encryption-mapping.ini'
```
## Expemple
```bash
docker exec ss2 bash -c 'echo "pooltpv/COM/1234 = <VOTRE_ID_DE_CLE_ARCHIVE>" > /etc/xroad/messagelog/archive-encryption-mapping.ini'
```

Appliquez les bons droits sur ce fichier pour qu'X-Road puisse le lire :
```bash
docker exec ss2 chown -R xroad:xroad /etc/xroad/messagelog
docker exec ss2 chmod 644 /etc/xroad/messagelog/archive-encryption-mapping.ini
```

## Étape 7 : Activer le chiffrement et le groupement dans local.ini

Modifiez maintenant la configuration globale du Message Log pour activer l'option et indiquer le fichier de mapping.

```bash
docker exec ss2 bash -c 'echo -e "\n[message-log]\narchive-encryption-enabled = true\narchive-grouping = member\narchive-encryption-keys-config = /etc/xroad/messagelog/archive-encryption-mapping.ini" >> /etc/xroad/conf.d/local.ini'
```

## Étape 8 : Redémarrer les services

Redémarrez le conteneur du Security Server pour appliquer la nouvelle configuration :

```bash
docker restart ss2
```

## Étape 9 : Vérification

Pour vérifier que le chiffrement des archives est bien activé :
1. Connectez-vous à l'interface d'administration du Security Server (`https://<IP>:2000`).
2. Allez dans l'onglet **Diagnostics**.
3. Dans la section **Message log archive encryption**, le statut doit être vert "**Enabled**".
4. Le paramètre **Grouping rule** doit afficher "**MEMBER**".
5. Vous devriez voir votre membre listé en dessous avec l'ID de clé configuré en face (sans icône d'alerte jaune).

---

## Étape 10 : Comment l'exploiter (Déchiffrer une archive)

Périodiquement, X-Road extrait de vieux logs compressés et les chiffre avec votre clé publique (`.zip.gpg` formés de containers *ASiC-E*). Ils sont d'abord placés dans `/var/lib/xroad/`. 

Si lors d'un audit ou litige vous devez récupérer et lire le contenu d'une transaction datant de plusieurs années :

1. Récupérez le vieux fichier `mlog-pooltpv-....zip.gpg` depuis votre stockage longue durée.
2. Déchiffrez-le sur la machine sécurisée contenant votre clé **PRIVÉE** `archiveadmin` :
   ```bash
   gpg --decrypt mlog-pooltpv-....zip.gpg > archive_decryptee.zip
   ```
3. Décompressez le `.zip`. Vous y trouverez les requêtes et réponses XML d'origine avec leurs signatures mathématiques probantes prêtes à être inspectées.
