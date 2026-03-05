# Ajustements Réseau pour la Fédération X-Road Docker

Ce document décrit les ajustements spécifiques à apporter aux fichiers `docker-compose.yml` des Serveurs 1 et 2 pour permettre la fédération X-Road dans un environnement Docker déployé sur deux machines hôtes (51.195.11.201 et 51.195.11.202).

## Problématique du réseau Docker
Par défaut, le conteneur Central Server (`cs`) expose l'URL de sa configuration globale via une URL interne (souvent `http://cs/` ou générée dynamiquement). Or, pour la fédération, le Serveur Central 1 doit exposer sa configuration globale d'une manière accessible publiquement au Serveur Central 2 via Internet.

Il faut donc s'assurer que les serveurs web intégrés aux conteneurs `cs1` et `cs2` peuvent être atteints de l'extérieur via les IPs publiques.

## Serveur 1 (51.195.11.201)

### Modification du Fichier env ou configuration
Le conteneur Central Server `cs1` doit exposer ses ports de configuration (classiquement le port 80 pour HTTP).
Dans le fichier `Test/server1/docker-compose.yml`, mettez à jour la définition du `cs1` pour mapper le HTTP.

```yaml
  cs1:
    image: niis/xroad-central-server:jammy-7.4.2
    container_name: cs1
    environment:
      XROAD_TOKEN_PIN: 123456xrd!
      # Définir l'adresse de configuration globale pour utiliser l'IP externe
      XROAD_CENTRAL_SERVER_URL: "http://51.195.11.201"
    ports:
      - "4000:4000" # UI d'administration
      - "8888:8888" # OCSP Test
      - "8899:8899" # TSP (Timestamping) Test
      - "80:80"     # Port HTTP nécessaire pour distribuer la conf globale
      - "443:443"   # Port HTTPS pour sécuriser
```

### Paramétrage du Security Server `ss1`
Le serveur de sécurité doit également être joignable par l'autre environnement pour le routage des messages (port standard 5558).

```yaml
  ss1:
    image: niis/xroad-security-server-sidecar:7.4.2
    # ...
    ports:
      - "1000:4000"
      - "1080:8080"
      - "1443:8443"
      # Ajouter le routage pour les messages via Internet
      - "5558:5558"
```

## Serveur 2 (51.195.11.202)

### Mise à jour de `cs2`
Mêmes exigences pour le Serveur Central hôte 2 :

```yaml
  cs2:
    image: niis/xroad-central-server:jammy-7.4.2
    container_name: cs2
    environment:
      XROAD_TOKEN_PIN: 123456xrd!
      XROAD_CENTRAL_SERVER_URL: "http://51.195.11.202"
    ports:
      - "5000:4000"  # UI d'administration (5000 selon docker-compose2)
      - "9888:8888"  # OCSP test (port ajusté)
      - "9899:8899"  # TSP (Timestamping) test (port ajusté)
      - "80:80"      # Global Config HTTP
      - "443:443"    # Global Config HTTPS
```

### Paramétrage du Security Server `ss2`
Pour que `ss2` puisse recevoir les messages de `ss1` :

```yaml
  ss2:
    image: niis/xroad-security-server-sidecar:7.4.2
    # ...
    ports:
      - "2000:4000"
      - "2080:8080"
      - "2443:8443"
      - "5558:5558"  # Routage
```

## Étapes de Validation
1. Une fois les conteneurs redémarrés (`docker-compose up -d`), sur un navigateur externe, vérifiez que l'URL http://51.195.11.201/ et http://51.195.11.202/ distribuent bien un fichier de configuration globale interne (téléchargement ou réponse API).
2. Dans l'interface d'administration de CS1 (port 4000), lors de la définition de la « Global Configuration », assurez-vous que l'**External configuration** et l'**Internal configuration** pointent bien vers des URLs résolvables publiquement (ex: `http://51.195.11.201/internalconf` et `http://51.195.11.201/externalconf`). Sans cela, CS2 ne pourra pas y accéder pour terminer la fédération.

## Dépannage: Erreur "has no suitable certificates" (Serveur de Sécurité)
Lors de la tentative d'enregistrement d'un certificat d'authentification (AUTH) ou de signature (SIGN) sur un Security Server (ex: `ss2`), une erreur interne peut survenir :
`Signer.InternalError: Member '...' has no suitable certificates`

**Cause :**
Le Security Server n'arrive pas à valider le statut du certificat auprès de l'autorité OCSP (Online Certificate Status Protocol) du Central Server. Sans un statut OCSP validé ("Good"), X-Road refuse d'utiliser le certificat.
Dans un environnement Dockerisé, cela est souvent dû à un problème de résolution d'URL ou de port interne.

**Solution :**
1. Sur le **Central Server** (`cs2`), allez dans **Trust Services** > **Votre CA de Test**.
2. Dans **OCSP Responders**, l'URL configurée doit pointer vers l'adresse résolvable en **interne** par le Security Server (`ss2`), c'est-à-dire le nom DNS du conteneur et son port natif.
   - **Incorrect** (depuis `ss2`): `http://cs:9888` (erreur `UnknownHostException: cs`) ou `http://cs2:9888` (`Connection refused` car le port externe 9888 n'est pas le port d'écoute interne de cs2).
   - **Correct** : **`http://cs2:8888`**
3. Appliquez la même logique dans l'onglet **Timestamping Services** :
   - **Correct** : **`http://cs2:8899`**
4. Patientez ~1 minute le temps que la configuration globale ("Global Configuration") soit téléchargée par le Security Server.
5. Vérifiez dans **Keys and Certificates** sur le Security Server que le certificat a bien une coche de validation (statut OCSP Good), puis réessayez l'enregistrement.
