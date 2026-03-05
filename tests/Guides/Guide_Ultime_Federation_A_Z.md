# Guide Ultime : Fédération X-Road de A à Z 🏆
## (Conception, Mise en œuvre et Dépannage)

Ce guide est le document de référence unique pour établir une fédération entre deux instances X-Road, en tenant compte des particularités des environnements de test et des pièges cryptographiques courants.

---

## 1. Comprendre le Défi : Pourquoi la fédération échoue-t-elle souvent ?

Avant de commencer, il faut comprendre deux contraintes majeures de X-Road (souvent invisibles) :

1.  **La Collision de Nom de CA** :
    *   **Le Pourquoi** : X-Road utilise le *Nom* de l'autorité de certification (CA) comme identifiant dans sa configuration. Si deux instances utilisent "Test CA", les Security Servers confondent les répondeurs OCSP.
    *   **L'Effet** : Un serveur tente de valider un certificat de l'Instance A en interrogeant le répondeur de l'Instance B. Échec garanti.
2.  **L'Ambiguïté du Subject DN** :
    *   **Le Pourquoi** : Le composant `xroad-signer` identifie les certificats et les clés par leur Subject Distinguished Name (ex: `O=Test, CN=Test CA`).
    *   **L'Effet** : Si les deux serveurs ont le même DN, le Signer ne sait plus quelle clé de signature utiliser pour les réponses OCSP.

---

## Phase 00 : Prérequis de configuration initiale

Avant de tenter une fédération, chaque instance (catis et pooltpv) doit être déjà opérationnelle de manière autonome. Assurez-vous que les points suivants sont validés sur les deux serveurs :

1.  **Central Server (CS) initialisé** :
    *   Les **Management Services** sont configurés (`Security Server` -> `Management Services`).
    *   Au moins une **Autorité de Certification (CA)** est approuvée.
    *   Au moins une **Autorité d'Horodatage (TSA)** est configurée.
2.  **Security Server (SS) opérationnel** :
    *   Le SS est enregistré auprès de son Central Server respectif.
    *   Le jeton logiciel (**Software Token**) est déverrouillé.
    *   Une **clé d'Authentification** est générée et signée.
    *   Une **clé de Signature** est générée et signée.
3.  **Identité des membres** :
    *   Un membre (Member) et un sous-système (Subsystem) sont créés pour porter les services.

---

## Phase 0 : Préparation des Identités (CRITIQUE)

Pour éviter les problèmes cités plus haut, il faut s'assurer de l'unicité **avant** d'échanger les ancres.

### A. Renommer les CA (Si déjà créées)
Si vous utilisez les installations par défaut, vous devez renommer les CA en base de données. Vous pouvez le faire directement depuis votre machine hôte via ces commandes Docker :

```bash
# Sur le serveur 1 (instance catis)
docker exec -u postgres cs1 psql -d centerui_production -c "SET search_path TO centerui, public; UPDATE approved_cas SET name = 'Test CA CATIS' WHERE name = 'Test CA';"

# Sur le serveur 2 (instance pooltpv)
docker exec -u postgres cs2 psql -d centerui_production -c "SET search_path TO centerui, public; UPDATE approved_cas SET name = 'Test CA POOLTPV' WHERE name = 'Test CA';"
```
> [!IMPORTANT]
> L'ajout de `SET search_path TO centerui, public;` est indispensable pour éviter que le moteur PostgreSQL ne trouve pas les types personnalisés utilisés par les triggers X-Road.

### B. Assurer l'unicité des Certificats (Subject DN)
Assurez-vous que l'une des deux instances a été initialisée avec un nom d'Organisation différent.
*   **Action** : Modifiez le script `init.sh` de la CA pour refléter une identité propre (ex: `DN_CA_O="POOLTPV"` au lieu de `"Test"`).

---

## 3. Phase 1 : Connectivité Réseau (Docker)

Les Central Servers et les Security Servers doivent pouvoir se "voir" sur le réseau.

1.  **Lier les réseaux Docker** :
    ```bash
    docker network connect server2_xroad-net2 cs1
    docker network connect server1_xroad-net1 cs2
    ```
2.  **Vérification** :
    CS1 doit pouvoir atteindre l'URL de l'ancre de CS2 :
    `docker exec cs1 curl -k https://cs2/externalconf`

---

## 4. Phase 2 : Échange des Ancres de Confiance

C'est l'étape qui établit la **confiance globale**.

1.  **Téléchargement** :
    *   Sur CS1, téléchargez l'ancre **externe** (`Global Configuration` -> `External Configuration`).
    *   Sur CS2, faites de même.
2.  **Importation** :
    *   Sur CS1, ajoutez l'ancre de CS2 dans `Trusted Anchors`.
    *   Sur CS2, ajoutez l'ancre de CS1.
3.  **Pourquoi ?** : Cela permet à chaque instance de connaître les certificats racines et les répondeurs OCSP de l'autre instance.

---

## 5. Phase 3 : Ouverture des Security Servers (Opt-In)

Par défaut, un Security Server ignore les instances fédérées pour se protéger.

1.  **Configuration locale** (`/etc/xroad/conf.d/local.ini`) :
    Ajoutez l'instance distante à la liste blanche :
    ```ini
    [configuration-client]
    allowed-federations=catis, pooltpv
    ```
2.  **Redémarrage** :
    `supervisorctl restart xroad-confclient xroad-proxy`
3.  **Effet** : Le serveur va commencer à télécharger les fichiers `shared-params.xml` de l'instance fédérée.

---

## 6. Phase 4 : Droits d'Accès et Publication

1.  **Sur le Serveur Fournisseur** :
    *   Allez dans le client possédant le service.
    *   Dans **Access Rights**, cliquez sur **Add Subjects**.
    *   X-Road vous proposera désormais de chercher dans les membres de l'instance distante. Sélectionnez le client autorisé.
2.  **Pourquoi ?** : Sans autorisation explicite, même la fédération établie, les requêtes seront rejetées avec une erreur `AccessDenied`.

---

## 7. Phase 5 : Test et Vérification

Utilisez une commande `curl` depuis le client pour tester le tunnel de bout en bout.

**Exemple de test (listMethods) :**
```bash
curl -H "accept: application/json" \
     -H "X-Road-Client: pooltpv/COM/123/tpv1" \
     "http://localhost:8080/r1/catis/GOV/123/catis1/listMethods"
```

---

## 8. Dépannage Avancé : Le "Guide de Survie"

| Erreur | Cause Probable | Solution |
| :--- | :--- | :--- |
| **SslAuthenticationFailed** | Le serveur distant ne vous connaît pas ou ne peut pas vous valider. | Vérifiez l'échange des ancres et si votre certificat est bien publié. |
| **Signature on OCSP not valid** | Écart entre le certificat CA en base et celui sur disque. | Synchronisez les certificats DER via SQL (`UPDATE ca_infos SET cert = ...`). |
| **malformed response (OCSP)** | Le répondeur OCSP renvoie une erreur HTTP (403/502). | Redémarrez le service `ocsp` sur le Central Server et videz le cache cache OCSP du SS (`rm /var/cache/xroad/*.ocsp`). |
| **Signer.KeyNotFound** | Le Signer ne trouve pas la clé d'authentification active. | Souvent dû à un échec OCSP qui a invalidé la clé. Résoudre l'OCSP d'abord. |

---

## 9. Commandes de Maintenance Utiles

*   **Vider le cache OCSP** (sur SS) : `rm -f /var/cache/xroad/*.ocsp`
*   **Vérifier les clés** (sur SS) : `signer-console list-keys`
*   **Logs Proxy** (en temps réel) : `tail -f /var/log/xroad/proxy.log`
