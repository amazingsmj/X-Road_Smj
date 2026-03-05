# Ultimate Guide: X-Road Federation from A to Z 🏆
## (Design, Implementation, and Troubleshooting)

This guide is the single reference document for establishing a federation between two X-Road instances, taking into account the specifics of test environments and common cryptographic pitfalls.

---

## 1. Understanding the Challenge: Why Does Federation Often Fail?

Before starting, it is essential to understand two major X-Road constraints (often invisible):

1.  **CA Name Collision**:
    *   **The Why**: X-Road uses the *Name* of the Certificate Authority (CA) as an identifier in its configuration. If two instances use "Test CA", the Security Servers confuse the OCSP responders.
    *   **The Effect**: A server tries to validate a certificate from Instance A by querying the responder of Instance B. Guaranteed failure.
2.  **Subject DN Ambiguity**:
    *   **The Why**: The `xroad-signer` component identifies certificates and keys by their Subject Distinguished Name (e.g., `O=Test, CN=Test CA`).
    *   **The Effect**: If both servers have the same DN, the Signer no longer knows which signing key to use for OCSP responses.

---

## Phase 00: Initial Configuration Prerequisites

Before attempting a federation, each instance (catis and pooltpv) must already be operational independently. Ensure that the following points are validated on both servers:

1.  **Central Server (CS) initialized**:
    *   **Management Services** are configured (`Security Server` -> `Management Services`).
    *   At least one **Certificate Authority (CA)** is approved.
    *   At least one **Time-Stamping Authority (TSA)** is configured.
2.  **Security Server (SS) operational**:
    *   The SS is registered with its respective Central Server.
    *   The **Software Token** is unlocked.
    *   An **Authentication key** is generated and signed.
    *   A **Signing key** is generated and signed.
3.  **Member Identity**:
    *   A Member and a Subsystem are created to host the services.

---

## Phase 0: Identity Preparation (CRITICAL)

To avoid the problems mentioned above, uniqueness must be ensured **before** exchanging anchors.

### A. Rename CAs (If already created)
If you are using default installations, you must rename the CAs in the database. You can do this directly from your host machine using the following Docker commands:

```bash
# On server 1 (catis instance)
docker exec -u postgres cs1 psql -d centerui_production -c "SET search_path TO centerui, public; UPDATE approved_cas SET name = 'Test CA CATIS' WHERE name = 'Test CA';"

# On server 2 (pooltpv instance)
docker exec -u postgres cs2 psql -d centerui_production -c "SET search_path TO centerui, public; UPDATE approved_cas SET name = 'Test CA POOLTPV' WHERE name = 'Test CA';"
```
> [!IMPORTANT]
> The addition of `SET search_path TO centerui, public;` is mandatory. It ensures that the PostgreSQL engine can locate the custom types used by X-Road database triggers.

### B. Ensure Certificate Uniqueness (Subject DN)
Verify that one of the two instances has been initialized with a different Organization name.
*   **Action**: Modify the CA's `init.sh` script to reflect a unique identity (e.g., `DN_CA_O="POOLTPV"` instead of `"Test"`).

---

## 3. Phase 1: Network Connectivity (Docker)

Central Servers and Security Servers must be able to "see" each other on the network.

1.  **Link Docker Networks**:
    ```bash
    docker network connect server2_xroad-net2 cs1
    docker network connect server1_xroad-net1 cs2
    ```
2.  **Verification**:
    CS1 must be able to reach CS2's anchor URL:
    `docker exec cs1 curl -k https://cs2/externalconf`

---

## 4. Phase 2: Trusted Anchor Exchange

This is the step that establishes **global trust**.

1.  **Download**:
    *   On CS1, download the **external** anchor (`Global Configuration` -> `External Configuration`).
    *   On CS2, do the same.
2.  **Import**:
    *   On CS1, add CS2's anchor in `Trusted Anchors`.
    *   On CS2, add CS1's anchor.
3.  **Why?**: This allows each instance to know the root certificates and OCSP responders of the other instance.

---

## 5. Phase 3: Security Server Opening (Opt-In)

By default, a Security Server ignores federated instances for security reasons.

1.  **Local Configuration** (`/etc/xroad/conf.d/local.ini`):
    Add the remote instance to the whitelist:
    ```ini
    [configuration-client]
    allowed-federations=catis, pooltpv
    ```
2.  **Restart**:
    `supervisorctl restart xroad-confclient xroad-proxy`
3.  **Effect**: The server will start downloading the `shared-params.xml` files from the federated instance.

---

## 6. Phase 4: Access Rights and Publication

1.  **On the Service Provider Server**:
    *   Go to the client owning the service.
    *   In **Access Rights**, click **Add Subjects**.
    *   X-Road will now offer to search within the members of the remote instance. Select the authorized client.
2.  **Why?**: Without explicit authorization, even with a federation established, requests will be rejected with an `AccessDenied` error.

---

## 7. Phase 5: Testing and Verification

Use a `curl` command from the client to test the tunnel end-to-end.

**Test Example (listMethods):**
```bash
curl -H "accept: application/json" \
     -H "X-Road-Client: pooltpv/COM/123/tpv1" \
     "http://localhost:8080/r1/catis/GOV/123/catis1/listMethods"
```

---

## 8. Advanced Troubleshooting: The "Survival Guide"

| Error | Probable Cause | Solution |
| :--- | :--- | :--- |
| **SslAuthenticationFailed** | The remote server doesn't know you or cannot validate you. | Verify the anchor exchange and if your certificate is properly published. |
| **Signature on OCSP not valid** | Discrepancy between the CA certificate in the database and the one on disk. | Synchronize DER certificates via SQL (`UPDATE ca_infos SET cert = ...`). |
| **malformed response (OCSP)** | The OCSP responder returns an HTTP error (403/502). | Restart the `ocsp` service on the Central Server and clear the SS OCSP cache (`rm /var/cache/xroad/*.ocsp`). |
| **Signer.KeyNotFound** | The Signer cannot find the active authentication key. | Often due to an OCSP failure that invalidated the key. Resolve OCSP first. |

---

## 9. Useful Maintenance Commands

*   **Clear OCSP Cache** (on SS): `rm -f /var/cache/xroad/*.ocsp`
*   **Verify Keys** (on SS): `signer-console list-keys`
*   **Proxy Logs** (real-time): `tail -f /var/log/xroad/proxy.log`
