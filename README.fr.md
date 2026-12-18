<p align="center">
  <a href="./README.md"><img src="https://img.shields.io/badge/lang-English-334155?style=flat-square" alt="English"></a>
  <a href="./README.de.md"><img src="https://img.shields.io/badge/lang-Deutsch-334155?style=flat-square" alt="Deutsch"></a>
  <a href="./README.es.md"><img src="https://img.shields.io/badge/lang-Espa%C3%B1ol-334155?style=flat-square" alt="Español"></a>
  <a href="./README.fr.md"><img src="https://img.shields.io/badge/lang-Fran%C3%A7ais-1d40bc?style=flat-square" alt="Français"></a>
  <a href="./README.it.md"><img src="https://img.shields.io/badge/lang-Italiano-334155?style=flat-square" alt="Italiano"></a>
  <a href="./README.pt-BR.md"><img src="https://img.shields.io/badge/lang-Portugu%C3%AAs%20(BR)-334155?style=flat-square" alt="Português (Brasil)"></a>
  <a href="./README.ar.md"><img src="https://img.shields.io/badge/lang-%D8%A7%D9%84%D8%B9%D8%B1%D8%A8%D9%8A%D8%A9-334155?style=flat-square" alt="العربية"></a>
  <a href="./README.zh-Hans.md"><img src="https://img.shields.io/badge/lang-%E7%AE%80%E4%BD%93%E4%B8%AD%E6%96%87-334155?style=flat-square" alt="简体中文"></a>
  <a href="./README.zh-Hant.md"><img src="https://img.shields.io/badge/lang-%E7%B9%81%E9%AB%94%E4%B8%AD%E6%96%87-334155?style=flat-square" alt="繁體中文"></a>
  <a href="./README.ja.md"><img src="https://img.shields.io/badge/lang-%E6%97%A5%E6%9C%AC%E8%AA%9E-334155?style=flat-square" alt="日本語"></a>
  <a href="./README.ko.md"><img src="https://img.shields.io/badge/lang-%ED%95%9C%EA%B5%AD%EC%96%B4-334155?style=flat-square" alt="한국어"></a>
</p>

# Charts Helm Mailwoman

Dépôt officiel de charts Helm v3 pour [Mailwoman](https://mailwoman.post), un analyseur d'adresses postales calibré, géocodeur et serveur drop-in compatible Nominatim, Photon et libpostal.

- Source du chart : [`charts/mailwoman/`](./charts/mailwoman/)
- Image de conteneur : `ghcr.io/sister-software/mailwoman`
- Registre de charts OCI : `oci://ghcr.io/mailwoman/charts/mailwoman`
- Code source de l'application : [github.com/sister-software/mailwoman](https://github.com/sister-software/mailwoman)

## Démarrage rapide (mode analyse seule par défaut)

Installez le chart depuis GitHub Container Registry (OCI) :

```bash
helm install mailwoman oci://ghcr.io/mailwoman/charts/mailwoman \
  --version 0.1.0 \
  --namespace mailwoman \
  --create-namespace \
  --wait
```

Vérifiez le déploiement à l'aide du test de fumée intégré de Helm (vérifie `GET /health` et `POST /parse` avec `"350 5th Ave, New York, NY 10118"`) :

```bash
helm test mailwoman --namespace mailwoman --logs
```

### Valeurs par défaut analyse seule prêtes pour les places de marché cloud

Les valeurs par défaut (`data.enabled: false`, `env.MAILWOMAN_CANDIDATE_DB: ""`, `env.MAILWOMAN_DATA_POLICY: ""`) démarrent Mailwoman en mode analyse seule à l'aide des poids embarqués dans l'image. Aucun téléchargement de gazetteer de 5 Go ni trafic Internet sortant ne se produit au démarrage, permettant aux exécuteurs de certification automatisés (GCP `mpdev`, Azure CNAB, AWS EKS) de valider immédiatement `/health` et `/parse`.

Tant qu'un PVC de gazetteer n'est pas monté sur `/data`, `/geocode`, `/batch` et `/reverse` renvoient le code HTTP `503`.

Tous les contextes de sécurité par défaut des pods et conteneurs satisfont le standard Kubernetes `restricted` Pod Security Standard (`runAsNonRoot: true`, `runAsUser: 1000`, `fsGroup: 1000`, `seccompProfile.type: RuntimeDefault`, `readOnlyRootFilesystem: true`, `allowPrivilegeEscalation: false`, `capabilities.drop: ["ALL"]`, `automountServiceAccountToken: false`) avec un volume éphémère `emptyDir` monté sur `/tmp`.

## Géocodage complet avec un PVC `/data` en lecture seule

Mailwoman ouvre ses bases SQLite de gazetteer en lecture seule. Déposez le lot de gazetteer une seule fois sur un PersistentVolumeClaim (soit via un Job ponctuel exécutant `node node_modules/mailwoman/out/cli/main.js data pull places` sur un montage en écriture, soit en copiant des fichiers préparés dans un environnement isolé), puis montez le PVC en lecture seule en production :

```yaml
# values-geocoding.yaml
replicaCount: 3

data:
  enabled: true
  existingClaim: mailwoman-gazetteer-ro
  readOnly: true

env:
  MAILWOMAN_CANDIDATE_DB: /data/wof/candidate.db
  # Optional standing data-license policy (e.g. standard, strict, no-share-alike)
  MAILWOMAN_DATA_POLICY: no-share-alike
```

```bash
helm upgrade --install mailwoman oci://ghcr.io/mailwoman/charts/mailwoman \
  --version 0.1.0 \
  --namespace mailwoman \
  --create-namespace \
  -f values-geocoding.yaml \
  --wait
```

Pour les déploiements multi-réplicas sur stockage partagé (EFS, NFS, CephFS), provisionnez le PVC avec `accessModes: ["ReadOnlyMany"]` (ou `ReadWriteMany` lors du remplissage initial).

## Clusters souverains isolés (zéro trafic sortant)

Pour les clusters sans aucun accès Internet sortant :

1. Répliquez `ghcr.io/sister-software/mailwoman` vers votre registre interne et figez-le par son condensat SHA-256 immuable (`image.digest`).
2. Montez un PVC de gazetteer prérempli en lecture seule (`data.enabled: true`, `data.existingClaim`).
3. Activez `networkPolicy.airGapDenyAllEgress: true` pour attacher une `NetworkPolicy` avec `policyTypes: [Ingress, Egress]` et `egress: []`, bloquant tout trafic sortant depuis les pods Mailwoman.

```yaml
# values-airgap.yaml
image:
  repository: registry.internal.example/mailwoman/mailwoman
  digest: sha256:ee173e114f94ccbf3b2a5e9f5aea600d1774109e9a545c8d9baed89841b10c3e

imagePullSecrets:
  - name: internal-registry-creds

data:
  enabled: true
  existingClaim: airgap-gazetteer
  readOnly: true

env:
  MAILWOMAN_CANDIDATE_DB: /data/wof/candidate.db
  MAILWOMAN_DATA_POLICY: strict

networkPolicy:
  enabled: true
  airGapDenyAllEgress: true
```

Le pod de test de fumée `helm test` utilise par défaut la même image de conteneur Mailwoman ; les clusters isolés n'ont donc besoin d'aucune image de test secondaire.

## Clé de licence commerciale (Kubernetes Secret uniquement)

Les clés de licence commerciale (`mwl1.*`) sont injectées strictement via `secretKeyRef` dans `MAILWOMAN_LICENSE_KEY`. Les clés en clair dans `values.yaml`, `env` ou `extraEnv` sont rejetées par `values.schema.json`.

Créez le Secret dans l'espace de noms de la release :

```bash
kubectl create secret generic mailwoman-license \
  --namespace mailwoman \
  --from-literal=MAILWOMAN_LICENSE_KEY='mwl1.<payload>.<signature>'
```

Référencez le Secret dans votre fichier de valeurs :

```yaml
license:
  existingSecret: mailwoman-license
  secretKey: MAILWOMAN_LICENSE_KEY
```

## Modes de serveur drop-in

Définissez `mode` pour exécuter l'un des serveurs drop-in intégrés depuis la même image de conteneur. Le chart configure automatiquement la commande du conteneur, le port du conteneur et du Service, le chemin de sonde HTTP ainsi que le contrôle `helm test` pour chaque mode :

| Mode | Port | Chemin de sonde par défaut | Nécessite `/data` | Points de terminaison |
| --- | --- | --- | --- | --- |
| `unified` (par défaut) | `9895` | `/health` | Non (analyse seule) / Oui (`/geocode`) | `/parse`, `/parse/batch`, `/geocode`, `/batch`, `/reverse`, `/format`, `/health`, `/metrics`, OGC API |
| `nominatim` | `8080` | `/status` | Oui | `/search`, `/reverse`, `/lookup`, `/status` |
| `photon` | `2322` | `/api?q=berlin` | Oui | `/api`, `/reverse` |
| `libpostal` | `8081` | `/parse?address=1+main+st` | Non | `/parse`, `/expand` |

Exemple d'installation du serveur compatible Nominatim :

```bash
helm install mailwoman-nominatim oci://ghcr.io/mailwoman/charts/mailwoman \
  --version 0.1.0 \
  --set mode=nominatim \
  --set data.enabled=true \
  --set data.existingClaim=mailwoman-gazetteer-ro \
  --set env.MAILWOMAN_CANDIDATE_DB=/data/wof/candidate.db
```

Exemple d'installation du serveur compatible libpostal (poids uniquement) :

```bash
helm install mailwoman-libpostal oci://ghcr.io/mailwoman/charts/mailwoman \
  --version 0.1.0 \
  --set mode=libpostal
```

## Variantes d'image (`slim` vs `-distroless`)

- **`slim` (par défaut)** : `ghcr.io/sister-software/mailwoman:<version>` s'exécute sous l'utilisateur Debian `node` (UID `1000`, GID `1000`). Cela correspond au `podSecurityContext` par défaut.
- **`-distroless` (optionnel)** : `ghcr.io/sister-software/mailwoman:<version>-distroless` s'exécute sous `nonroot` (UID `65532`, GID `65532`). Surchargez `podSecurityContext` lorsque vous sélectionnez le tag distroless :

```yaml
image:
  tag: 13.0.0-distroless

podSecurityContext:
  runAsNonRoot: true
  runAsUser: 65532
  runAsGroup: 65532
  fsGroup: 65532
  fsGroupChangePolicy: OnRootMismatch
  seccompProfile:
    type: RuntimeDefault
```

## Artifact Hub et vérification de signature OCI

Les versions taguées du chart (`mailwoman-chart-<version>`) sont publiées en tant qu'artefacts OCI vers `oci://ghcr.io/mailwoman/charts/mailwoman` et signées sans clé avec Sigstore Cosign via GitHub Actions OIDC. Vérifiez le condensat d'un chart publié avant déploiement :

```bash
cosign verify \
  --certificate-identity-regexp='^https://github\.com/mailwoman/helm-charts/\.github/workflows/release\.yml@refs/tags/mailwoman-chart-.*$' \
  --certificate-oidc-issuer='https://token.actions.githubusercontent.com' \
  ghcr.io/mailwoman/charts/mailwoman:<chart-version>
```

[`artifacthub-repo.yml`](./artifacthub-repo.yml) et les annotations Artifact Hub dans [`charts/mailwoman/Chart.yaml`](./charts/mailwoman/Chart.yaml) préparent le dépôt pour l'indexation Artifact Hub et la vérification de propriété Verified Publisher.

## Licence

Ce dépôt de charts est sous licence GNU Affero General Public License v3.0 ([`LICENSE`](./LICENSE)).

Mailwoman lui-même est proposé sous double licence : `AGPL-3.0-only` pour un usage open source ou un contrat de licence commerciale distinct avec Sister Software (`hello@sister.software`) pour les déploiements propriétaires et à code source fermé.
