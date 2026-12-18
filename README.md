<p align="center">
  <a href="./README.md"><img src="https://img.shields.io/badge/lang-English-1d40bc?style=flat-square" alt="English"></a>
  <a href="./README.de.md"><img src="https://img.shields.io/badge/lang-Deutsch-334155?style=flat-square" alt="Deutsch"></a>
  <a href="./README.es.md"><img src="https://img.shields.io/badge/lang-Espa%C3%B1ol-334155?style=flat-square" alt="Español"></a>
  <a href="./README.fr.md"><img src="https://img.shields.io/badge/lang-Fran%C3%A7ais-334155?style=flat-square" alt="Français"></a>
  <a href="./README.it.md"><img src="https://img.shields.io/badge/lang-Italiano-334155?style=flat-square" alt="Italiano"></a>
  <a href="./README.pt-BR.md"><img src="https://img.shields.io/badge/lang-Portugu%C3%AAs%20(BR)-334155?style=flat-square" alt="Português (Brasil)"></a>
  <a href="./README.ar.md"><img src="https://img.shields.io/badge/lang-%D8%A7%D9%84%D8%B9%D8%B1%D8%A8%D9%8A%D8%A9-334155?style=flat-square" alt="العربية"></a>
  <a href="./README.zh-Hans.md"><img src="https://img.shields.io/badge/lang-%E7%AE%80%E4%BD%93%E4%B8%AD%E6%96%87-334155?style=flat-square" alt="简体中文"></a>
  <a href="./README.zh-Hant.md"><img src="https://img.shields.io/badge/lang-%E7%B9%81%E9%AB%94%E4%B8%AD%E6%96%87-334155?style=flat-square" alt="繁體中文"></a>
  <a href="./README.ja.md"><img src="https://img.shields.io/badge/lang-%E6%97%A5%E6%9C%AC%E8%AA%9E-334155?style=flat-square" alt="日本語"></a>
  <a href="./README.ko.md"><img src="https://img.shields.io/badge/lang-%ED%95%9C%EA%B5%AD%EC%96%B4-334155?style=flat-square" alt="한국어"></a>
</p>

# Mailwoman Helm Charts

Official Helm v3 chart repository for [Mailwoman](https://mailwoman.post), a calibrated postal-address parser, geocoder, and drop-in Nominatim, Photon, and libpostal server.

- Chart source: [`charts/mailwoman/`](./charts/mailwoman/)
- Container image: `ghcr.io/sister-software/mailwoman`
- OCI chart registry: `oci://ghcr.io/mailwoman/charts/mailwoman`
- Application source: [github.com/sister-software/mailwoman](https://github.com/sister-software/mailwoman)

## Quickstart (parse-only default)

Install the chart from GitHub Container Registry (OCI):

```bash
helm install mailwoman oci://ghcr.io/mailwoman/charts/mailwoman \
  --version 0.1.0 \
  --namespace mailwoman \
  --create-namespace \
  --wait
```

Verify the deployment with Helm's built-in smoke test (checks `GET /health` and `POST /parse` with `"350 5th Ave, New York, NY 10118"`):

```bash
helm test mailwoman --namespace mailwoman --logs
```

### Cloud-marketplace-ready parse-only defaults

Default values (`data.enabled: false`, `env.MAILWOMAN_CANDIDATE_DB: ""`, `env.MAILWOMAN_DATA_POLICY: ""`) boot Mailwoman in parse-only mode using the weights baked into the image. No 5 GB gazetteer download or external internet egress occurs at startup, so automated certification runners (GCP `mpdev`, Azure CNAB, AWS EKS) pass `/health` and `/parse` immediately.

Until a gazetteer PVC is mounted at `/data`, `/geocode`, `/batch`, and `/reverse` return HTTP `503`.

All default pod and container security contexts satisfy the Kubernetes `restricted` Pod Security Standard (`runAsNonRoot: true`, `runAsUser: 1000`, `fsGroup: 1000`, `seccompProfile.type: RuntimeDefault`, `readOnlyRootFilesystem: true`, `allowPrivilegeEscalation: false`, `capabilities.drop: ["ALL"]`, `automountServiceAccountToken: false`) with an ephemeral `emptyDir` mounted at `/tmp`.

## Full geocoding with a read-only `/data` PVC

Mailwoman opens its SQLite gazetteer databases read-only. Stage the gazetteer bundle once onto a PersistentVolumeClaim (either via a one-shot Job running `node node_modules/mailwoman/out/cli/main.js data pull places` against a writable mount, or by copying pre-staged files in an air-gapped environment), then mount the PVC read-only in production:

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

For multi-replica deployments on shared storage (EFS, NFS, CephFS), provision the PVC with `accessModes: ["ReadOnlyMany"]` (or `ReadWriteMany` during initial population).

## Sovereign air-gapped clusters (zero egress)

For clusters with zero outbound internet access:

1. Mirror `ghcr.io/sister-software/mailwoman` to your internal registry and pin it by immutable SHA-256 digest (`image.digest`).
2. Mount a pre-populated read-only gazetteer PVC (`data.enabled: true`, `data.existingClaim`).
3. Enable `networkPolicy.airGapDenyAllEgress: true` to attach a `NetworkPolicy` with `policyTypes: [Ingress, Egress]` and `egress: []`, blocking all outbound traffic from Mailwoman pods.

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

The `helm test` smoke-test pod defaults to the same Mailwoman container image, so air-gapped clusters require no secondary test image.

## Commercial license key (Kubernetes Secret only)

Commercial license keys (`mwl1.*`) are injected strictly through `secretKeyRef` into `MAILWOMAN_LICENSE_KEY`. Plaintext license keys in `values.yaml`, `env`, or `extraEnv` are rejected by `values.schema.json`.

Create the Secret in the release namespace:

```bash
kubectl create secret generic mailwoman-license \
  --namespace mailwoman \
  --from-literal=MAILWOMAN_LICENSE_KEY='mwl1.<payload>.<signature>'
```

Reference the Secret in your values file:

```yaml
license:
  existingSecret: mailwoman-license
  secretKey: MAILWOMAN_LICENSE_KEY
```

## Drop-in server modes

Set `mode` to run one of the bundled drop-in servers from the same container image. The chart automatically configures the container command, container and Service port, HTTP probe path, and `helm test` check for each mode:

| Mode | Port | Default probe path | Requires `/data` | Endpoints |
| --- | --- | --- | --- | --- |
| `unified` (default) | `9895` | `/health` | No (parse-only) / Yes (`/geocode`) | `/parse`, `/parse/batch`, `/geocode`, `/batch`, `/reverse`, `/format`, `/health`, `/metrics`, OGC API |
| `nominatim` | `8080` | `/status` | Yes | `/search`, `/reverse`, `/lookup`, `/status` |
| `photon` | `2322` | `/api?q=berlin` | Yes | `/api`, `/reverse` |
| `libpostal` | `8081` | `/parse?address=1+main+st` | No | `/parse`, `/expand` |

Example installing the Nominatim-compatible server:

```bash
helm install mailwoman-nominatim oci://ghcr.io/mailwoman/charts/mailwoman \
  --version 0.1.0 \
  --set mode=nominatim \
  --set data.enabled=true \
  --set data.existingClaim=mailwoman-gazetteer-ro \
  --set env.MAILWOMAN_CANDIDATE_DB=/data/wof/candidate.db
```

Example installing the weights-only libpostal-compatible server:

```bash
helm install mailwoman-libpostal oci://ghcr.io/mailwoman/charts/mailwoman \
  --version 0.1.0 \
  --set mode=libpostal
```

## Image variants (`slim` vs `-distroless`)

- **`slim` (default)**: `ghcr.io/sister-software/mailwoman:<version>` runs as Debian `node` user (UID `1000`, GID `1000`). This matches the default `podSecurityContext`.
- **`-distroless` (optional)**: `ghcr.io/sister-software/mailwoman:<version>-distroless` runs as `nonroot` (UID `65532`, GID `65532`). Override `podSecurityContext` when selecting the distroless tag:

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

## Artifact Hub and OCI signature verification

Tagged chart releases (`mailwoman-chart-<version>`) are published as OCI artifacts to `oci://ghcr.io/mailwoman/charts/mailwoman` and signed keyless with Sigstore Cosign via GitHub Actions OIDC. Verify a published chart digest before deployment:

```bash
cosign verify \
  --certificate-identity-regexp='^https://github\.com/mailwoman/helm-charts/\.github/workflows/release\.yml@refs/tags/mailwoman-chart-.*$' \
  --certificate-oidc-issuer='https://token.actions.githubusercontent.com' \
  ghcr.io/mailwoman/charts/mailwoman:<chart-version>
```

[`artifacthub-repo.yml`](./artifacthub-repo.yml) and Artifact Hub annotations in [`charts/mailwoman/Chart.yaml`](./charts/mailwoman/Chart.yaml) prepare the repository for Artifact Hub indexing and Verified Publisher ownership verification.

## License

This chart repository is licensed under the GNU Affero General Public License v3.0 ([`LICENSE`](./LICENSE)).

Mailwoman itself is dual-licensed under `AGPL-3.0-only` for open-source use or a separate commercial license agreement with Sister Software (`hello@sister.software`) for proprietary and closed-source deployments.
