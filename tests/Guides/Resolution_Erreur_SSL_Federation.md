# Résolution de l'erreur SslAuthenticationFailed (Signature OCSP)

Si vous recevez l'erreur `"Security server has no valid authentication certificate"` avec le détail `"Signature on OCSP response is not valid"`, c'est que la CA de votre Central Server a été régénérée au redémarrage des conteneurs.

## Procédure de Réparation Rapide

### 1. Extraction des nouveaux certificats
Exécutez cette commande sur votre machine hôte pour récupérer les certificats "frais" générés par les conteneurs :

```bash
# Pour Server 1 (INSTANCE1/catis)
docker cp cs1:/home/ca/CA/certs/ca.cert.pem ./server1/certs/ca.pem
docker cp cs1:/home/ca/CA/certs/ocsp.cert.pem ./server1/certs/ocsp.pem

# Pour Server 2 (INSTANCE2/pooltpv)
docker cp cs2:/home/ca/CA/certs/ca.cert.pem ./server2/certs/ca.pem
docker cp cs2:/home/ca/CA/certs/ocsp.cert.pem ./server2/certs/ocsp.pem
```

### 2. Mise à jour de l'interface du Central Server (CS)
1. Allez dans l'UI du CS correspondant (port 4000 pour CS1, 5000 pour CS2).
2. Allez dans **Trust Services**.
3. **Supprimez** la `Test CA` existante.
4. Cliquez sur **Add** :
   - Nom : `Test CA`
   - CA Certificate : Sélectionnez le fichier `ca.pem` précédemment extrait.
   - OCSP Certificate : Sélectionnez le fichier `ocsp.pem` précédemment extrait.
   - Profile : `FiVRKCertificateProfileInfoProvider` (ou celui par défaut).

### 3. Régénération sur le Security Server (SS)
1. Allez dans l'UI du SS (port 1000 pour SS1, 2000 pour SS2).
2. Allez dans **Keys and Certificates**.
3. Supprimez les certificats **AUTH** et **SIGN** qui sont en erreur.
4. Sur les clés (Key), générez de nouvelles requêtes de certificat (**Generate CSR**) pour `AUTH` et `SIGN`.
5. Faites-les signer par votre instance CA locale (port 8888 ou 9888).
6. **Importez** les nouveaux certificats.

### 4. Fédération (Confiance mutuelle)
Pour que la fédération fonctionne, chaque CS doit faire confiance à la CA de l'autre :
1. **Sur CS1** : Allez dans **Trust Services** -> **Add** et uploadez le **`ca.pem` du Server 2**.
2. **Sur CS2** : Allez dans **Trust Services** -> **Add** et uploadez le **`ca.pem` du Server 1**.

---
*Note : Cette procédure est nécessaire car les images Docker de Test CA ne persistent pas leurs clés privées entre les sessions sans volumes dédiés à `/home/ca/CA`.*
