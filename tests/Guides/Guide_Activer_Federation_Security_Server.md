# Guide complet : Activer et Tester la Fédération sur les Security Servers

*Ce guide s'appuie sur la documentation officielle d'architecture X-Road (doc/UseCases).*

## Introduction : Les Rôles dans une Fédération

Dans une fédération X-Road, deux instances indépendantes (ex: `catis` et `pooltpv`) décident de se faire confiance. Une fois la confiance technique établie au niveau des serveurs centraux (via l'échange d'ancres), la fédération opérationnelle se configure au niveau des **Serveurs de Sécurité (Security Servers)** hébergeant les services.

Il existe deux rôles distincts lors d'un échange fédéré :
1. **Le Fournisseur de Service (Service Provider)** : Le serveur de sécurité (ex: `ss2`) qui héberge et publie l'API (le WSDL/REST). Il est maître de ses données et **doit accorder des droits d'accès explicites**.
2. **Le Consommateur de Service (Service Client)** : Le serveur de sécurité (ex: `ss1` d'une autre instance) qui envoie la requête pour consommer l'API.

---

## Les 3 Cas d'Utilisation Fondamentaux de la Fédération

L'activation et l'utilisation d'une fédération reposent sur trois cas d'utilisation (Use Cases) principaux décrits dans la documentation source X-Road :

### 🤝 Cas 1 : Établissement de la Confiance (UC FED_02 : Upload a Trusted Anchor)
* **La Théorie :** Avant que des serveurs de sécurité puissent communiquer, les administrateurs des Central Servers doivent s'échanger et uploader une *Configuration Anchor* externe (le fichier XML contenant les clés de l'autre instance).
* **Impact sur le Security Server :** Une fois le "Trusted Anchor" ajouté au Central Server, ce dernier le distribue. Le Security Server télécharge cette configuration et **apprend l'existence de l'instance partenaire**. Sans cette étape, la connexion TLS externe est impossible.
* **L'Opt-in :** Par sécurité (même avec l'ancre en place), le Security Server exige qu'on déclare explicitement quelles instances distantes il a le droit d'interroger via son fichier local (`local.ini`).

### 🛡️ Cas 2 : Autoriser un partenaire distant (UC SERVICE_03 et UC SERVICE_04)
* **La Théorie :** Un fournisseur de service (`pooltpv`) a publié une API. Il veut qu'un sous-système partenaire (`catis/GOV/123/catis1`) puisse l'interroger.
* **L'Action :** L'administrateur de `pooltpv` va dans son Security Server, clique sur son API (**UC SERVICE_03 : Add a Service Client**), et sélectionne le sous-système distant `catis1` comme nouveau **Client**. L'interface de X-Road permet de chercher et sélectionner des membres dans toutes les instances fédérées connues ! Ensuite (**UC SERVICE_04 : Add Access Rights**), l'administrateur coche exactement quels *Service Codes* (Quelles routes d'API) ce client étranger a le droit d'appeler.

### 🚀 Cas 3 : La requête transfrontalière (UC MESS_01 : Send Request Message)
* **La Théorie :** Le système client (`catis1`) appelle son serveur de sécurité local pour interroger la base distante (`pooltpv`).
* **L'Action :** Le client HTTP local formate une requête spéciale et l'envoie à l'IP de son Security Server local (`ss1`). Ce serveur local consulte sa configuration, trouve l'IP du serveur distant (`ss2`), et monte le tunnel sécurisé (mTLS). Le serveur distant reçoit la requête, extrait l'identité du client (`catis/GOV/123/catis1`), vérifie de manière autonome s'il possède les droits d'accès (configurés dans le Cas 2), et si oui, transmet la requête à l'API backend finale.

---

## 🛠️ Configuration Technique Étape par Étape

Pour mettre en place ces cas d'utilisation, voici la procédure concrète :

### Étape 1 : Activer la Fédération dans les paramètres locaux (Opt-in)

Cette étape technique est **obligatoire** pour que le Serveur de Sécurité accepte de télécharger et d'utiliser la configuration de l'instance partenaire (Complète le *UC FED_02* côté SS).

1. Connectez-vous en SSH sur la machine hébergeant le **SS 1 (catis)**.
2. Exécutez la commande suivante pour autoriser la connexion avec `pooltpv` :
   ```bash
   docker exec ss1 crudini --set /etc/xroad/conf.d/local.ini configuration-client allowed-federations pooltpv
   docker exec ss1 supervisorctl restart xroad-confclient xroad-proxy
   ```

3. Répétez l'opération sur la machine hébergeant le **SS 2 (pooltpv)** pour autoriser `catis` :
   ```bash
   docker exec ss2 crudini --set /etc/xroad/conf.d/local.ini configuration-client allowed-federations catis
   docker exec ss2 supervisorctl restart xroad-confclient xroad-proxy
   ```

*(Le redémarrage du `confclient` force les serveurs à télécharger immédiatement l'arborescence de l'instance partenaire).*

### Étape 2 : Accorder les Droits d'Accès au Fournisseur (UC SERVICE_03 & 04)

Un service est bloqué par défaut. Pour qu'une entité de l'instance `catis` puisse consommer un service hébergé sur `pooltpv`, **`pooltpv` doit lui accorder l'autorisation explicitement**.

Imaginons que **`catis1`** (sur `catis`) veut consommer le service **`listMethods`** hébergé par **`tpv1`** (sur `pooltpv` via `ss2`).

**Sur l'interface de SS2 (le fournisseur, via `localhost:2000`) :**
1. Allez dans **Clients** → Cliquez sur le sous-système fournisseur (`pooltpv:ORG:1234:tpv1`).
2. Allez dans l'onglet **Services** et assurez-vous que votre REST ou WSDL est ajouté et activé.
3. Cliquez sur le nom du WSDL/REST, puis cliquez sur le *Service Code* spécifique (ex: `listMethods`).
4. Cliquez sur le bouton **Access Rights** (ou **Add Subjects**).
5. Dans la fenêtre de recherche de membres (Add Subjects) :
   - Changez la liste déroulante "Instance" de `pooltpv` à **`catis`** *(C'est la magie de la fédération !)*.
   - Cliquez sur **Search**. Vous verrez apparaître les membres de l'instance étrangère.
   - Sélectionnez le sous-système client : `catis:GOV:123:catis1`.
6. Cliquez sur **Add**. SS2 vient d'enregistrer de manière cryptographique qu'il autorise ce membre étranger spécifique à consommer son API.

### Étape 3 : Lancer la Requête Fédérée (UC MESS_01)

Règle fondamentale du routage X-Road : **Un système d'information interroge TOUJOURS son propre Security Server local (SS1)**.

1. **Serveur d'entrée :** `http://localhost:1080` (Le point d'entrée HTTP de SS1).
2. **Identification (Header X-Road-Client) :** Le système client s'identifie à SS1. Ex: `catis/GOV/123/catis1`.
3. **Le Routage (L'URL) :** L'URL HTTP indique la destination exacte sur l'instance **étrangère**. 
   - Format REST (r1) : `/r1/[Instance-Distante]/[MemberClass]/[MemberCode]/[SousSystème]/[ServiceCode]`

**Exemple de test curl complet à lancer depuis la machine client :**
```bash
# catis1 (local) interroge le service listMethods de tpv1 (distant, sur pooltpv)
curl -v -H "X-Road-Client: catis/GOV/123/catis1" "http://localhost:1080/r1/pooltpv/ORG/1234/tpv1/listMethods"
```

Si les étapes 1 et 2 sont correctes, et que la configuration cryptographique (certificats AUTH, signatures OCSP) est valide, la requête traversera le tunnel fédéré mTLS avec succès !

---

## 🛑 Dépannage des Erreurs Courantes

### 1. `SslAuthenticationFailed` ou blocage OCSP ("not authorized")
Si la requête `curl` explose immédiatement avec `Server.ClientProxy.SslAuthenticationFailed` (ou qu'un coup d'œil dans `/var/log/xroad/signer.log` mentionne `OCSP responder is not authorized for given CA` ou `Signature on OCSP response is not valid`), **la base de confiance CA est désynchronisée.**

**Dans un environnement Docker de test (`testca`)** : 
1. Ce problème survient presque toujours parce que les conteneurs `cs1/cs2` ont été redémarrés sans persistance de clés (ils ont regénéré la "Test CA").
2. Les serveurs de sécurité tentent de communiquer avec leurs **anciens certificats**.
3. **Réparation cruciale côté Security Server** : Dans l'interface de votre Security Server, vous devez **supprimer** puis **regénérer** les certificats (Request) pour la clé `AUTH` et `SIGN`. Vous devez ensuite faire signer ce Request vers le serveur CA distant actuel, puis l'importer, l'activer et l'enregistrer (Register). Vous pouvez également consulter le guide détaillé `Resolution_Erreur_SslAuthenticationFailed.md`.

### 2. `Server.ClientProxy.UnknownMember`
Si vous obtenez l'erreur `Could not find addresses for service provider "SERVICE:pooltpv/COM/1234/tpv1/listMethods"` :
* **C'est une très bonne nouvelle cryptographique !** Le tunnel TLS a réussi.
* Il s'agit d'une erreur de "routage" applicatif. Assurez-vous que l'URL passée dans le `curl` (le Subsystem) correspond de manière character-perfect au Subsystem fournisseur, et que vous lui avez bien ajouté les droits pour ce Client `catis1` dans l'étape 2.
