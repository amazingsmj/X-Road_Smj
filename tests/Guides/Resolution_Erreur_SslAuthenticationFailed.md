# Cas d'étude : Résolution de l'erreur SslAuthenticationFailed & OCSP Responder Not Authorized

Ce document détaille pas à pas l'identification et la résolution de l'erreur la plus commune et bloquante lors de l'établissement d'une fédération X-Road dans un environnement Docker de développement (avec la `testca`).

---

## 1. Symptômes du problème

Lorsqu'un Security Server A tente une requête fédérée (`curl` ou Postman) vers un Security Server B, la requête est brutalement rejetée :

```json
{
    "type": "Server.ClientProxy.SslAuthenticationFailed",
    "message": "Security server has no valid authentication certificate",
    "detail": "c6b87a1d-c71b-412b-ab66-2e0f5e715854"
}
```

En activant le niveau **TRACE** dans les logs du proxy et du signer (`/etc/xroad/conf.d/proxy-logback.xml` et `signer-logback.xml`), on observe les causes exactes dans `/var/log/xroad/signer.log` :

**Variante 1 : L'OCSP de la CA ne reconnaît pas le certificat**
`IncorrectValidationInfo: OCSP responder is not authorized for given CA`

**Variante 2 : La signature OCSP est cryptographiquement fausse**
`InvalidCertPath.IncorrectValidationInfo: Signature on OCSP response is not valid`

**Variante 3 : Le certificat local est inconnu ou ancien**
`Signer.KeyNotFound: Could not find active authentication key for security server`

---

## 2. L'Origine (La faille architecturale de "Test CA" sous Docker)

La `Test CA` fournie dans les images Docker (`niis/xroad-central-server`) **recrée de toutes pièces une nouvelle Autorité de Certification (de nouvelles paires de clés privées/publiques pour la CA et l'OCSP) à CHAQUE démarrage du conteneur** si le volume `/home/ca/CA` n'est pas persistant dans le `docker-compose.yml`.

### L'Erreur Typique
1. Vous lancez vos `docker-compose`. Les bases de CA sont générées.
2. Lors de la configuration du **Central Server**, au lieu d'utiliser les clés *actuellement en mémoire* dans le conteneur, l'opérateur upload souvent d'anciens fichiers `ca.pem` et `ocsp.pem` stockés sur son disque dur (issus d'une session précédente).
3. **Conséquence :** Le Central Server dit "Ayez confiance en cette vieille clé CA morte". Mais lorsque SS1 et SS2 se connectent, le *vrai* serveur OCSP sur le port 8888 signe ses messages avec la **nouvelle** clé éphémère !
4. La vérification cryptographique (mTLS) de X-Road plante misérablement (erreur de signature ou d'autorisation).

### L'Erreur d'inversion (Le Croisement)
Si l'on extrait les clés avec un script `bash cat` hasardeux, le système de fichiers local peut facilement écraser le fichier `ca.pem` du serveur 1 avec le `ca.pem` du serveur 2. 
Uploader le fichier du "Serveur 2" sur la configuration d'Autorité de Confiance du "Serveur 1" rend impossible toute vérification, déclenchant l'erreur `Signature on OCSP response is not valid`.

---

## 3. La Solution Étape par Étape (La réparation cryptographique)

Pour vaincre l'erreur, la source de vérité absolue est le conteneur lui-même. Il faut extraire les clés dynamiques de la session courante et écraser toutes les anciennes configurations.

### Étape 1 : Extraction propre des certificats natifs via `docker cp`

Sur la machine hôte hébergeant les conteneurs Docker (ex: `cs1` et `cs2`), supprimez tous les anciens fichiers douteux, et utilisez obligatoirement `docker cp` (plus fiable que bash/cat pour l'encodage) :

```bash
# Pour extraire les clés valides de CS1 (Server 1)
docker cp cs1:/home/ca/CA/certs/ca.cert.pem ./server1/certs/ca.pem
docker cp cs1:/home/ca/CA/certs/ocsp.cert.pem ./server1/certs/ocsp.pem

# Pour extraire les clés valides de CS2 (Server 2)
docker cp cs2:/home/ca/CA/certs/ca.cert.pem ./server2/certs/ca.pem
docker cp cs2:/home/ca/CA/certs/ocsp.cert.pem ./server2/certs/ocsp.pem
```

### Étape 2 : Purge et Recréation des Authorities sur les Central Servers

1. Connectez-vous à l'Administration UI de **CS1**. Allez dans **Trust Services**.
2. **Supprimez** (Delete) la `Test CA` configurée.
3. Cliquez sur **ADD** pour recréer la Certification Service :
   * Nom : `Test CA`
   * **CA Certificate :** Uploadez **strictement** le nouveau `./server1/certs/ca.pem`
   * **OCSP Certificate :** Uploadez **strictement** le nouveau `./server1/certs/ocsp.pem`
   * *Attention : Ne croisez surtout pas avec server2 !!*
   * *Settings :* "X-Road Authentication" + InfoProvider = `FiVRKCertificateProfileInfoProvider`
4. Répétez l'opération de suppression/recréation dans l'UI de **CS2**, en uploadant **exclusivement** les fichiers nouvellement extraits du dossier `./server2/certs/`.

### Étape 3 : Obligatoire : Régénérer les clés AUTH sur les Security Servers (SS1 et SS2)

Puisque la Test CA "fantôme" qui a signé les jetons des serveurs SS1 et SS2 n'existe plus, ces Security Servers doivent obtenir de **nouveaux jetons d'Authentification signés par la nouvelle CA en cours !**

1. Sur l'UI de **SS1** (ex: port 10000) et **SS2** (ex: port 10001), allez dans **Keys and Certificates**.
2. **Supprimez** les certificats actuels (AUTH et SIGN) et leurs requêtes associées qui proviennent des anciennes sessions.
3. Cliquez sur les "clés" orphelines (Key) et générez une nouvelle CSR (Certificate Request) pour `AUTH` et `SIGN`.
4. Faite signer ces requêtes CSR via l'API de votre Test CA sur CS1 et CS2 (Le port 8888 ou 9888).
5. **Importez** et enregistrez les nouveaux certificats signés dans SS1 et SS2.

### Étape 4 : Forcer la mise à jour (Bonus)

La propagation de la configuration depuis les Central Servers prend environ 1 à 2 minutes. Pour gagner du temps et purger le mauvais cache OCSP, redémarrez les démons sur les Security Servers :

```bash
docker exec ss1 bash -c 'rm -f /var/cache/xroad/*.ocsp && supervisorctl restart xroad-signer xroad-proxy'
docker exec ss2 bash -c 'rm -f /var/cache/xroad/*.ocsp && supervisorctl restart xroad-signer xroad-proxy'
```

**Dès que ces 4 étapes sont exécutées à la lettre de manière symétrique sur les Infrastructures 1 et 2, l'erreur TLS saute.** La requête retournera un 500 Service Error "UnknownMember", signifiant que la couche réseau est passée à la phase Métier !
