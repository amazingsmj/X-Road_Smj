# Comprendre les Management Services (WSDL) dans X-Road

## Introduction

Dans l'architecture X-Road, le Serveur Central (CS) agit comme le chef d'orchestre du réseau. Cependant, pour communiquer de manière sécurisée avec les autres instances (Serveurs de Sécurité), il doit lui-même utiliser un Serveur de Sécurité (généralement son propre "Security Server" local).

L'interface du sous-système de gestion (ex: `catis1`) affiche un fichier WSDL contenant plusieurs **Service Codes**. 

Un **WSDL** (Web Services Description Language) est un fichier XML décrivant à tous les participants du réseau *comment* interagir avec un service spécifique. 
Un **Service Code** est simplement le nom unique d'une fonction (une API) à l'intérieur de ce fichier WSDL.

Dans ce cas précis, ce WSDL expose les **Management Services** (Services de Gestion). Ce sont des API internes publiées par le Serveur Central pour permettre aux autres serveurs du réseau de lui envoyer automatiquement des requêtes administratives.

---

## 3 Cas d'Utilisation Pratiques (Use Cases)

Voici trois scénarios concrets expliquant comment et pourquoi ces Service Codes sont appelés de manière transparente par l'écosystème X-Road.

### ⚙️ 1. Enregistrement d'un sous-système (Service Code : `clientReg`)

* **Le Contexte :** Une instance partenaire (ex: `pooltpv`) installe son propre serveur de sécurité (`ss2`) et crée un nouveau sous-système (ex: "Base de données Véhicules").
* **Comment le WSDL est utilisé :** Lorsque l'administrateur de `pooltpv` ajoute ce sous-système dans l'interface de son serveur `ss2`, ce dernier consomme automatiquement le WSDL du Serveur Central et effectue un appel SOAP vers le Service Code **`clientReg`**.
* **Le Résultat :** Le Serveur Central reçoit la demande d'enregistrement (visible dans son onglet *Management Requests*). Une fois que l'administrateur du Serveur Central clique sur "Approuver", le nouveau sous-système devient un membre officiel et propagé à tout le réseau.

### 🚨 2. Changement d'adresse IP ou d'URL (Service Code : `addressChange`)

* **Le Contexte :** Le serveur de sécurité d'un partenaire (ex: `ss2`) change de fournisseur d'hébergement. Son adresse IP publique ou son nom de domaine est modifié.
* **Comment le WSDL est utilisé :** L'administrateur modifie la nouvelle adresse dans les paramètres de son serveur `ss2`. Le serveur génère instantanément un appel automatisé et chiffré vers le Service Code **`addressChange`** du Serveur Central.
* **Le Résultat :** Le Serveur Central valide la demande et met à jour le registre central (la *Global Configuration*). Dans la minute qui suit, tous les serveurs X-Road téléchargent cette mise à jour et savent où envoyer leurs requêtes, garantissant une transition sans interruption de service.

### 🗑️ 3. Révocation ou Suppression de Certificat (Service Code : `authCertDeletion`)

* **Le Contexte :** Le certificat d'authentification (AUTH) d'un serveur partenaire expire, ou pire, le serveur a été compromis (la clé privée a été exposée).
* **Comment le WSDL est utilisé :** L'administrateur du serveur compromis supprime le certificat depuis son interface locale (`ss2`). Le serveur lance alors une requête d'urgence au Service Code **`authCertDeletion`** du Serveur Central.
* **Le Résultat :** Le Serveur Central supprime immédiatement le certificat de la *Global Configuration*. Les autres serveurs du réseau (comme `ss1`) téléchargent cette mise à jour et refuseront instantanément toute connexion TLS tentant d'utiliser l'ancien certificat compromis, assurant ainsi la sécurité globale du réseau.

---

## Configuration Requise des Droits d'Accès

Pour que ces automatismes fonctionnent, le Serveur Central doit autoriser les autres serveurs à appeler ces services.

1. Allez dans les paramètres du sous-système de gestion (ex: `catis1` sur `ss1`).
2. Cliquez sur l'un des Service Codes (ex: `clientReg`).
3. Cliquez sur **Add Subjects** ou **Access Rights**.
4. Attribuez les droits au groupe global **`Security-Server-Owners`** (Propriétaires de serveurs de sécurité) ou manuellement aux instances membres (comme `catis` et `pooltpv`).
5. Assurez-vous d'activer le module WSDL (interrupteur/slider en position active) pour exposer ces services.
