# Mailwoman Helm Chart

Official Helm v3 chart for [Mailwoman](https://mailwoman.post), the offline address intelligence platform for parsing, geocoding, record matching, and drop-in Nominatim, Photon, and libpostal APIs.

- **OCI chart:** `oci://ghcr.io/mailwoman/charts/mailwoman`
- **Container image:** `ghcr.io/sister-software/mailwoman`
- **Documentation:** [mailwoman.post/docs](https://mailwoman.post/docs/)
- **Application source:** [github.com/sister-software/mailwoman](https://github.com/sister-software/mailwoman)
- **Chart repository:** [github.com/mailwoman/helm-charts](https://github.com/mailwoman/helm-charts)

## Quickstart (parse-only default)

```bash
helm install mailwoman oci://ghcr.io/mailwoman/charts/mailwoman \
  --version 0.3.1 \
  --namespace mailwoman \
  --create-namespace \
  --wait
```

Verify the deployment with the built-in smoke test (checks `GET /health` and `POST /parse` with `"350 5th Ave, New York, NY 10118"`):

```bash
helm test mailwoman --namespace mailwoman --logs
```

Default values (`data.enabled: false`) boot Mailwoman in parse-only mode using the weights baked into the image, with zero external internet egress at startup. Until a gazetteer PVC is mounted at `/data`, `/geocode`, `/batch`, and `/reverse` return HTTP `503`.

All default pod and container security contexts satisfy the Kubernetes `restricted` Pod Security Standard (`runAsNonRoot: true`, `runAsUser: 1000`, `fsGroup: 1000`, `seccompProfile.type: RuntimeDefault`, `readOnlyRootFilesystem: true`, `allowPrivilegeEscalation: false`, `capabilities.drop: ["ALL"]`, `automountServiceAccountToken: false`) with an ephemeral `emptyDir` mounted at `/tmp`.

## Full geocoding with a read-only `/data` PVC

Mailwoman opens its SQLite gazetteer databases read-only. Mount a pre-populated gazetteer PersistentVolumeClaim at `/data`:

```yaml
replicaCount: 3

data:
  enabled: true
  existingClaim: mailwoman-gazetteer-ro
  readOnly: true

env:
  MAILWOMAN_CANDIDATE_DB: /data/wof/candidate.db
  MAILWOMAN_DATA_POLICY: no-share-alike
```

```bash
helm upgrade --install mailwoman oci://ghcr.io/mailwoman/charts/mailwoman \
  --version 0.3.1 \
  --namespace mailwoman \
  --create-namespace \
  -f values-geocoding.yaml \
  --wait
```

## Sovereign air-gapped clusters (zero egress)

Mirror `ghcr.io/sister-software/mailwoman` to your internal registry, pin `image.digest`, mount a read-only gazetteer PVC, and enable `networkPolicy.airGapDenyAllEgress: true` to attach a `NetworkPolicy` blocking all outbound pod traffic:

```yaml
image:
  repository: registry.internal.example/mailwoman/mailwoman
  digest: sha256:<immutable-digest>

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

## Commercial license key (Kubernetes Secret only)

Commercial license keys (`mwl1.*`) are injected strictly via `secretKeyRef` into `MAILWOMAN_LICENSE_KEY`. Plaintext keys in `values.yaml`, `env`, or `extraEnv` are rejected by `values.schema.json`.

```bash
kubectl create secret generic mailwoman-license \
  --namespace mailwoman \
  --from-literal=MAILWOMAN_LICENSE_KEY='mwl1.<payload>.<signature>'
```

```yaml
license:
  existingSecret: mailwoman-license
  secretKey: MAILWOMAN_LICENSE_KEY
```

## Drop-in server modes

Set `mode` to run one of the bundled drop-in servers from the same container image:

| Mode | Port | Default probe path | Requires `/data` | Endpoints |
| --- | --- | --- | --- | --- |
| `unified` (default) | `9895` | `/health` | No (parse-only) / Yes (`/geocode`) | `/parse`, `/parse/batch`, `/geocode`, `/batch`, `/reverse`, `/format`, `/health`, `/metrics`, OGC API |
| `nominatim` | `8080` | `/status` | Yes | `/search`, `/reverse`, `/lookup`, `/status` |
| `photon` | `2322` | `/api?q=berlin` | Yes | `/api`, `/reverse` |
| `libpostal` | `8081` | `/parse?address=1+main+st` | No | `/parse`, `/expand` |

## Image variants (`slim` vs `-distroless`)

- **`slim` (default):** `ghcr.io/sister-software/mailwoman:<version>` runs as UID `1000` / GID `1000` (matching the default `podSecurityContext`).
- **`-distroless` (optional):** `ghcr.io/sister-software/mailwoman:<version>-distroless` runs as `nonroot` (UID `65532` / GID `65532`); override `podSecurityContext.runAsUser`, `runAsGroup`, and `fsGroup` to `65532`.

## OCI signature verification

Tagged chart releases are signed keyless with Sigstore Cosign via GitHub Actions OIDC:

```bash
cosign verify \
  --certificate-identity-regexp='^https://github\.com/mailwoman/helm-charts/\.github/workflows/release\.yml@refs/tags/mailwoman-chart-.*$' \
  --certificate-oidc-issuer='https://token.actions.githubusercontent.com' \
  ghcr.io/mailwoman/charts/mailwoman:0.3.1
```

## License

This Helm chart is licensed under `Apache-2.0`. Mailwoman itself is dual-licensed under `AGPL-3.0-only` for open-source use or a separate commercial license agreement with Sister Software (`hello@sister.software`).
