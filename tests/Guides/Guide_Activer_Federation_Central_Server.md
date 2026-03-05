# Guide : Activer la Fédération sur les Central Servers (Couche de Confiance)

*Ce guide s'appuie sur la documentation officielle d'architecture X-Road (doc/UseCases/uc-fed).*

## Introduction : La Couche de Confiance

Dans X-Road, la fédération est divisée en deux couches :
1. **La Couche d'Accès (Security Servers)** : Où l'on configure les droits d'accès aux API (Opérationnel).
2. **La Couche de Confiance (Central Servers)** : Où l'on établit que les deux écosystèmes entiers se reconnaissent comme légitimes (Légal et Cryptographique).

L'activation de la fédération débute **obligatoirement** par les Central Servers. L'administrateur du Central Server est le seul acteur habilité à créer ce pont de confiance.

---

## Les 3 Cas d'Utilisation Fondamentaux (Use Cases)

La gestion de la fédération au niveau central repose sur trois cas d'utilisation précis :

### 📥 1. Récupération de l'Ancre Externe (UC FED_06 : Download a Trusted Anchor)
* **La Théorie :** Pour qu'un partenaire A reconnaisse un partenaire B, le partenaire B doit générer une "carte d'identité cryptographique" appelée **Configuration Anchor**. Ce petit fichier XML contient l'URL de téléchargement de sa configuration globale et le certificat permettant de vérifier sa signature.
* **L'Action :** L'administrateur du Central Server clique sur `Download` pour récupérer l'ancre externe ("External Configuration Anchor") de son instance.
* **L'échange (Out of band) :** Le guide officiel stipule que ce fichier doit être transmis au partenaire par des "moyens hors bande" (email sécurisé, clé USB en main propre, etc.) pour garantir qu'il n'a pas été altéré pendant le transport.

### 🤝 2. Établissement de la Confiance (UC FED_02 : Upload a Trusted Anchor)
* **La Théorie :** C'est le cœur de la fédération. En chargeant l'ancre du partenaire B dans son propre Central Server A, l'administrateur de A déclare officiellement : "Je fais confiance à tout ce qui est signé par les clés contenues dans ce fichier".
* **Le Contrôle d'Intégrité :** Au moment de l'upload, le Central Server A effectue de lourdes vérifications en arrière-plan (UC FED_03 et FED_04) :
  1. Il se connecte en temps réel à l'URL contenue dans l'ancre du partenaire B.
  2. Il télécharge la configuration de B.
  3. Il vérifie cryptographiquement que la signature correspond au certificat présent dans l'ancre. Si ce test échoue, l'ajout est rejeté.
* **La Distribution :** Une fois validée, l'ancre du partenaire B est incluse dans la configuration interne du Central Server A. Dans la minute qui suit, tous les Security Servers du pays (rattachés à A) téléchargent cette mise à jour et apprennent l'existence de l'instance B.

### 🗑️ 3. Rompre la Fédération (UC FED_07 : Delete a Trusted Anchor)
* **La Théorie :** En cas d'incident diplomatique ou technique, une fédération peut être rompue instantanément.
* **L'Action :** L'administrateur supprime l'ancre de confiance du partenaire depuis son tableau de bord.
* **L'Effet :** Le Central Server "oublie" les clés du partenaire. À la prochaine mise à jour (toutes les minutes par défaut), tous les Security Servers du pays suppriment les clés du partenaire B, brisant instantanément tout tunnel mTLS fédéré existant.

---

## 🛠️ Configuration Technique Étape par Étape

Pour fédérer deux instances (ex: `catis` sur CS1 et `pooltpv` sur CS2), voici la procédure d'échange symétrique :

### Phase 0 : Prérequis technique (Environnements Docker isolés)

Dans une architecture basée sur des conteneurs isolés (ex: déploiements `docker-compose` distincts), les serveurs centraux ne peuvent souvent pas se contacter par défaut. Or, la validation d'une ancre d'autorité nécessite une connexion HTTP en temps réel entre CS1 et CS2.

⚠️ **L'erreur classique :** Si vous tentez d'importer une ancre et obtenez l'erreur `Trusted anchor file verification failed`, cela signifie (cas *UC FED_02*) que le serveur n'a pas pu joindre l'adresse IP de l'autre serveur pour valider la signature de l'ancre.

Pour corriger ce cloisonnement réseau, exécutez ces commandes magiques sur votre hôte Docker avant de commencer :

```bash
# Permettre aux conteneurs du serveur 1 d'accéder au réseau du serveur 2
docker network connect server1_xroad-net1 cs2
docker network connect server1_xroad-net1 ss2

# Permettre aux conteneurs du serveur 2 d'accéder au réseau du serveur 1
docker network connect server2_xroad-net2 cs1
docker network connect server2_xroad-net2 ss1
```

### Phase 1 : Échange des Ancres de Confiance (UC FED_06)

1. Connectez-vous à l'interface de **CS1 (catis)** (ex: `https://localhost:4000`).
2. Allez dans **Settings** → **System Parameters**.
3. Dans la section **Configuration Anchor**, assurez-vous de bien télécharger l'Ancre **Externe** (Bouton *Download*). C'est le fichier qui contient la clé publique de CS1.
4. Connectez-vous à l'interface de **CS2 (pooltpv)** (ex: `https://localhost:5000`).
5. Faites de même : Allez dans **Settings** → **System Parameters** et téléchargez l'Ancre **Externe** de CS2.

*(Dans un scénario réel, c'est à ce moment-là que vous envoyez le fichier par email sécurisé à l'administrateur de l'autre pays).*

### Phase 2 : Importation Croisée (UC FED_02)

1. Retournez sur l'interface de **CS1 (catis)**.
2. Allez dans l'onglet principal **Trusted Anchors**.
3. Cliquez sur **Upload**.
4. Sélectionnez le fichier `anchor.xml` généré précédemment par **CS2 (pooltpv)**.
5. Une fenêtre contextuelle affichera le `Hash` du fichier. Confirmez. (Le système va alors se connecter à CS2 en tâche de fond pour valider cryptographiquement l'ancre).
6. Le nom de l'instance étrangère (`pooltpv`) apparaîtra dans la liste des ancres de confiance avec la date d'ajout.

*(Il est obligatoire de faire la même chose sur l'autre serveur pour que la communication soit bidirectionnelle).*

7. Allez sur l'interface de **CS2 (pooltpv)**.
8. Dans l'onglet **Trusted Anchors**, uploadez le fichier `anchor.xml` généré par **CS1 (catis)**.
9. Confirmez l'ajout.

### Phase 3 : L'Échange Complet des Services de Confiance (CA, OCSP, TSA)

Dans un environnement de production mondial, les deux instances X-Road feraient appel à des Autorités de Certification (CA) nationales, des services OCSP et des autorités d'horodatage (TSA) publics et reconnus par tous (ex: Globalsign, Verisign, etc.).

Mais dans votre environnement Docker de **Test**, chaque instance (`catis` et `pooltpv`) génère et utilise ses propres CA, OCSP et TSA locaux. 
Pour que la connexion fédérée ne soit pas rejetée pour cause de clés inconnues ou de certificats révoqués, **les Central Servers doivent échanger physiquement ces 3 éléments de confiance**.

#### Étape 3.1 : Importer la Root CA de l'autre instance
Le Central Server refusera l'ancre de confiance de base s'il ne reconnaît pas la Root CA qui l'a signée.
1. Allez sur l'interface de **CS1 (catis)** → **Trust Services**.
2. Cliquez sur **Add** (en haut à droite pour importer un nouveau *Certification Service*).
3. Sélectionnez le fichier du certificat racine de l'autre instance (le `ca.cert.pem` ou le certificat du *Test CA* de CS2).
4. *(Faites l'inverse sur CS2)*.

#### Étape 3.2 : Configurer le Répondeur OCSP (⚠️ Point Critique)
La CA seule ne suffit pas. Le Security Server refusera les requêtes s'il ne peut pas vérifier le statut de révocation (OCSP) du certificat AUTH de l'autre instance. Le répondeur OCSP de l'autre instance a son propre certificat qu'il faut importer.
1. Sur **CS1**, cliquez sur la nouvelle CA importée de l'instance étrangère.
2. Allez dans l'onglet **OCSP Responders**, puis cliquez sur **Add**.
3. Renseignez l'URL OCSP (ex: `http://172.x.x.x:8888` ou l'IP/port correct du conteneur CA étranger).
4. Uploadez le certificat OCSP de votre partenaire (`ocsp.cert.der`).
   
   🚨 **ATTENTION - Bug X-Road** : Ne chargez **jamais** un fichier `.pem` dans cette interface sous peine de corruption (double base64). Convertissez toujours le certificat OCSP de votre partenaire en `.der` avant de l'uploader.

   **Comment convertir le fichier PEM en DER ?**
   Si vous avez le fichier `ocsp_cs2.pem` sur votre machine Linux, vous pouvez le convertir très simplement via cette commande OpenSSL :
   ```bash
   openssl x509 -in ocsp_cs2.pem -outform der -out ocsp_cs2.der
   ```
   *(Si vous n'avez pas OpenSSL sur votre machine hôte, vous pouvez utiliser un conteneur docker, ex: `docker exec -it ca1 openssl x509 -in /home/ca/CA/certs/ocsp.cert.pem -outform der -out /home/ca/CA/certs/ocsp.cert.der` puis récupérer le fichier).*

5. *(Faites l'inverse sur CS2 pour déclarer l'OCSP de CS1).*

> [!WARNING]
> **Dépannage : Le piège de la "Test CA" Docker et l'erreur SslAuthenticationFailed**
> Si vos environnements de test sont recréés via `docker-compose down/up` sans volumes persistants, les "Test CA" vont générer de nouvelles clés à chaque démarrage !
> Les anciens certificats .pem sur votre ordinateur seront obsolètes. Si vous uploadez ces vieux de fichiers dans les étapes 3.1 et 3.2, l'interface de X-Road l'acceptera, mais la connexion SSL/fédération **plantera complètement** avec un de ces messages d'erreur dans les logs :
> - `SslAuthenticationFailed: Security server has no valid authentication certificate`
> - `IncorrectValidationInfo: OCSP responder is not authorized for given CA`
> - `InvalidCertPath.IncorrectValidationInfo: Signature on OCSP response is not valid`
>
> Pour résoudre ce problème :
> 1. Extrayez les clés **en direct de vos conteneurs** : `docker cp cs1:/home/ca/CA/certs/ca.cert.pem ./ca.pem`
> 2. Re-configurez cette Trusted CA (Étape 3.1 et 3.2) sur les serveurs centraux avec ces fichiers récents.
> 3. Consultez le fichier détaillé **`Resolution_Erreur_SslAuthenticationFailed.md`** pour la suite de la procédure de réparation cryptographique (renouvellement sur les Security Servers).


#### Étape 3.3 : Approuver le Time-Stamping Authority (TSA)
X-Road horodate (timestamp) cryptographiquement tous les messages archivés pour garantir leur non-répudiation. Un message envoyé par `pooltpv` sera horodaté par son propre TSA local. Par conséquent, `catis` doit "approuver" ce TSA étranger pour que ses messages soient acceptés.
1. Toujours sur l'interface de **CS1** → **Trust Services**, allez dans l'onglet **Timestamping Services** (ou **Approved Timestamping Services** sur l'écran d'accueil).
2. Cliquez sur **Add**.
3. Renseignez l'URL du TSA du partenaire (ex: `http://tsa:8899` selon l'architecture Docker).
4. Uploadez le certificat public du TSA de votre partenaire (`tsa.cert.pem` du CS2).
5. *(Faites l'inverse sur CS2).*

**Résultat :** En échangeant l'Ancre, la Root CA, l'OCSP Responder et le TSA de manière croisée, vous venez d'établir une **Confiance Cryptographique Absolue et Totale** entre vos deux écosystèmes distants.

**Étape suivante :** Exploiter cette confiance sur le terrain opérationnel via la configuration des *Security Servers* (Opt-in et ajout de clients. Voir le `Guide_Activer_Federation_Security_Server.md`).
