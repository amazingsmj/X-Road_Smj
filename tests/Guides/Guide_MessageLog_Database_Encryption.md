# Configuration du Chiffrement de la Base de Données (Message Log Database Encryption)

Cette documentation explique comment activer le chiffrement des corps de messages directement dans la base de données PostgreSQL du Security Server (ex: `ss2`).

C'est la méthode de chiffrement la plus simple car elle utilise un chiffrement **symétrique** géré par un fichier keystore Java (JCEKS), et non par GnuPG. Toutes les clés peuvent être générées automatiquement par un outil fourni par X-Road.

---

## Étape 1 : Créer le fichier Keystore et la clé de chiffrement

Puisque le script d'aide n'est pas inclus dans l'image Docker, nous allons utiliser l'utilitaire standard de Java (`keytool`) qui est inclus avec X-Road.

Exécutez cette commande dans le conteneur (`ss2`) pour créer le keystore. Cette commande va générer une clé AES de 128 bits nommée `default-key` et la protéger avec le mot de passe `VOTRE_MOT_DE_PASSE_SECRET` (remplacez-le par un vrai mot de passe robuste) :

```bash
docker exec ss2 keytool -genseckey -alias "default-key" -keyalg "AES" -keysize 128 -storetype "JCEKS" -keystore "/etc/xroad/messagelog/messagelog.jceks" -storepass "VOTRE_MOT_DE_PASSE_SECRET" -keypass "VOTRE_MOT_DE_PASSE_SECRET"
```

## Étape 2 : Appliquer les droits

Assurez-vous que le fichier généré appartient bien à l'utilisateur `xroad` :

```bash
docker exec ss2 chown xroad:xroad /etc/xroad/messagelog/messagelog.jceks
```

## Étape 3 : Ajouter la configuration à local.ini

Il faut maintenant ajouter la configuration dans notre fichier `/etc/xroad/conf.d/local.ini`, tout en indiquant à X-Road d'activer le chiffrement.

Ouvrez le fichier de configuration (vous pouvez utiliser la commande suivante pour ajouter le bloc complet, **mais remplacez `VOTRE_MOT_DE_PASSE_SECRET` par la valeur que vous venez de choisir à l'étape 1**) :

```bash
docker exec ss2 bash -c 'echo -e "\n[message-log]\nmessagelog-encryption-enabled = true\nmessagelog-keystore = /etc/xroad/messagelog/messagelog.jceks\nmessagelog-keystore-password = VOTRE_MOT_DE_PASSE_SECRET\nmessagelog-key-id = default-key" >> /etc/xroad/conf.d/local.ini'
```

*Remarque : Ne changez pas le nom `default-key`, c'est l'alias interne de la clé que la commande keytool a générée.*

## Étape 4 : Redémarrer le conteneur

Redémarrez le Security Server pour qu'il prenne en charge la base de données chiffrée :

```bash
docker restart ss2
```

## Étape 5 : Vérification

La configuration est terminée !

1. Connectez-vous à l'interface d'administration du Security Server.
2. Allez dans l'onglet **Diagnostics**.
3. Dans la dernière section au bas de la page **Message log database encryption**, le statut doit maintenant être vert "**Enabled**".

---

## Étape 6 : Comment l'exploiter au quotidien

L'avantage majestueux du Message Log Database Encryption par rapport aux autres méthodes est qu'il est totalement **transparent**.

- **Les données :** Tout message envoyé/reçu est chiffré instantanément avec la clé (Keystore) avant écriture sur le disque (PostgreSQL). Si la base SQL fuyait, un attaquant ne verrait que des données indéchiffrables.
- **La lecture :** Si vous devez lire ou exporter ces données pour un audit récent, vous le faites directement via l'API REST du Message Log d'X-Road. X-Road va lire la base, utiliser la clé JCEKS présente dans sa configuration pour déchiffrer le message "*à la volée*", et vous l'afficher en texte clair. Aucune commande de déchiffrement manuelle n'est requise de votre part !
