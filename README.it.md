<p align="center">
  <a href="./README.md"><img src="https://img.shields.io/badge/lang-English-334155?style=flat-square" alt="English"></a>
  <a href="./README.de.md"><img src="https://img.shields.io/badge/lang-Deutsch-334155?style=flat-square" alt="Deutsch"></a>
  <a href="./README.es.md"><img src="https://img.shields.io/badge/lang-Espa%C3%B1ol-334155?style=flat-square" alt="Español"></a>
  <a href="./README.fr.md"><img src="https://img.shields.io/badge/lang-Fran%C3%A7ais-334155?style=flat-square" alt="Français"></a>
  <a href="./README.it.md"><img src="https://img.shields.io/badge/lang-Italiano-1d40bc?style=flat-square" alt="Italiano"></a>
  <a href="./README.pt-BR.md"><img src="https://img.shields.io/badge/lang-Portugu%C3%AAs%20(BR)-334155?style=flat-square" alt="Português (Brasil)"></a>
  <a href="./README.ar.md"><img src="https://img.shields.io/badge/lang-%D8%A7%D9%84%D8%B9%D8%B1%D8%A8%D9%8A%D8%A9-334155?style=flat-square" alt="العربية"></a>
  <a href="./README.zh-Hans.md"><img src="https://img.shields.io/badge/lang-%E7%AE%80%E4%BD%93%E4%B8%AD%E6%96%87-334155?style=flat-square" alt="简体中文"></a>
  <a href="./README.zh-Hant.md"><img src="https://img.shields.io/badge/lang-%E7%B9%81%E9%AB%94%E4%B8%AD%E6%96%87-334155?style=flat-square" alt="繁體中文"></a>
  <a href="./README.ja.md"><img src="https://img.shields.io/badge/lang-%E6%97%A5%E6%9C%AC%E8%AA%9E-334155?style=flat-square" alt="日本語"></a>
  <a href="./README.ko.md"><img src="https://img.shields.io/badge/lang-%ED%95%9C%EA%B5%AD%EC%96%B4-334155?style=flat-square" alt="한국어"></a>
</p>

# Chart Helm per Mailwoman

Repository ufficiale dei chart Helm v3 per [Mailwoman](https://mailwoman.post), un parser calibrato di indirizzi postali, geocoder e server drop-in compatibile con Nominatim, Photon e libpostal.

- Sorgente del chart: [`charts/mailwoman/`](./charts/mailwoman/)
- Immagine container: `ghcr.io/sister-software/mailwoman`
- Registro chart OCI: `oci://ghcr.io/mailwoman/charts/mailwoman`
- Sorgente dell'applicazione: [github.com/sister-software/mailwoman](https://github.com/sister-software/mailwoman)

## Avvio rapido (predefinito solo parsing)

Installa il chart da GitHub Container Registry (OCI):

```bash
helm install mailwoman oci://ghcr.io/mailwoman/charts/mailwoman \
  --version 0.1.0 \
  --namespace mailwoman \
  --create-namespace \
  --wait
```

Verifica la distribuzione con il test smoke integrato di Helm (controlla `GET /health` e `POST /parse` con `"350 5th Ave, New York, NY 10118"`):

```bash
helm test mailwoman --namespace mailwoman --logs
```

### Valori predefiniti solo parsing pronti per i marketplace cloud

I valori predefiniti (`data.enabled: false`, `env.MAILWOMAN_CANDIDATE_DB: ""`, `env.MAILWOMAN_DATA_POLICY: ""`) avviano Mailwoman in modalità solo parsing utilizzando i pesi inclusi nell'immagine. All'avvio non viene effettuato alcun download di gazetteer da 5 GB né traffico esterno verso Internet, quindi i runner automatici di certificazione (GCP `mpdev`, Azure CNAB, AWS EKS) superano immediatamente `/health` e `/parse`.

Finché un PVC del gazetteer non viene montato in `/data`, `/geocode`, `/batch` e `/reverse` restituiscono HTTP `503`.

Tutti i contesti di sicurezza predefiniti per pod e container soddisfano il Kubernetes `restricted` Pod Security Standard (`runAsNonRoot: true`, `runAsUser: 1000`, `fsGroup: 1000`, `seccompProfile.type: RuntimeDefault`, `readOnlyRootFilesystem: true`, `allowPrivilegeEscalation: false`, `capabilities.drop: ["ALL"]`, `automountServiceAccountToken: false`) con un volume effimero `emptyDir` montato in `/tmp`.

## Geocodifica completa con un PVC `/data` in sola lettura

Mailwoman apre i propri database SQLite del gazetteer in sola lettura. Prepara il pacchetto del gazetteer una sola volta su un PersistentVolumeClaim (tramite un Job una tantum che esegue `node node_modules/mailwoman/out/cli/main.js data pull places` su un mount scrivibile, oppure copiando file già preparati in un ambiente air-gapped), quindi monta il PVC in sola lettura in produzione:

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

Per distribuzioni multi-replica su storage condiviso (EFS, NFS, CephFS), esegui il provisioning del PVC con `accessModes: ["ReadOnlyMany"]` (oppure `ReadWriteMany` durante il popolamento iniziale).

## Cluster sovrani air-gapped (zero egress)

Per cluster senza alcun accesso Internet in uscita:

1. Replica `ghcr.io/sister-software/mailwoman` nel tuo registro interno e fissala mediante il digest SHA-256 immutabile (`image.digest`).
2. Monta un PVC di gazetteer pre-popolato in sola lettura (`data.enabled: true`, `data.existingClaim`).
3. Abilita `networkPolicy.airGapDenyAllEgress: true` per associare una `NetworkPolicy` con `policyTypes: [Ingress, Egress]` e `egress: []`, bloccando tutto il traffico in uscita dai pod Mailwoman.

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

Il pod di smoke test `helm test` utilizza per impostazione predefinita la stessa immagine container Mailwoman, quindi i cluster air-gapped non richiedono alcuna immagine di test secondaria.

## Chiave di licenza commerciale (solo Kubernetes Secret)

Le chiavi di licenza commerciale (`mwl1.*`) vengono iniettate esclusivamente tramite `secretKeyRef` in `MAILWOMAN_LICENSE_KEY`. Le chiavi di licenza in chiaro in `values.yaml`, `env` o `extraEnv` sono rifiutate da `values.schema.json`.

Crea il Secret nel namespace della release:

```bash
kubectl create secret generic mailwoman-license \
  --namespace mailwoman \
  --from-literal=MAILWOMAN_LICENSE_KEY='mwl1.<payload>.<signature>'
```

Fai riferimento al Secret nel tuo file values:

```yaml
license:
  existingSecret: mailwoman-license
  secretKey: MAILWOMAN_LICENSE_KEY
```

## Modalità server drop-in

Imposta `mode` per eseguire uno dei server drop-in inclusi dalla stessa immagine container. Il chart configura automaticamente il comando del container, la porta del container e del Service, il percorso della sonda HTTP e il controllo `helm test` per ciascuna modalità:

| Modalità | Porta | Percorso sonda predefinito | Richiede `/data` | Endpoint |
| --- | --- | --- | --- | --- |
| `unified` (predefinita) | `9895` | `/health` | No (solo parsing) / Sì (`/geocode`) | `/parse`, `/parse/batch`, `/geocode`, `/batch`, `/reverse`, `/format`, `/health`, `/metrics`, OGC API |
| `nominatim` | `8080` | `/status` | Sì | `/search`, `/reverse`, `/lookup`, `/status` |
| `photon` | `2322` | `/api?q=berlin` | Sì | `/api`, `/reverse` |
| `libpostal` | `8081` | `/parse?address=1+main+st` | No | `/parse`, `/expand` |

Esempio di installazione del server compatibile con Nominatim:

```bash
helm install mailwoman-nominatim oci://ghcr.io/mailwoman/charts/mailwoman \
  --version 0.1.0 \
  --set mode=nominatim \
  --set data.enabled=true \
  --set data.existingClaim=mailwoman-gazetteer-ro \
  --set env.MAILWOMAN_CANDIDATE_DB=/data/wof/candidate.db
```

Esempio di installazione del server compatibile con libpostal (solo pesi):

```bash
helm install mailwoman-libpostal oci://ghcr.io/mailwoman/charts/mailwoman \
  --version 0.1.0 \
  --set mode=libpostal
```

## Varianti di immagine (`slim` vs `-distroless`)

- **`slim` (predefinita)**: `ghcr.io/sister-software/mailwoman:<version>` gira come utente Debian `node` (UID `1000`, GID `1000`). Corrisponde al `podSecurityContext` predefinito.
- **`-distroless` (opzionale)**: `ghcr.io/sister-software/mailwoman:<version>-distroless` gira come `nonroot` (UID `65532`, GID `65532`). Sovrascrivi `podSecurityContext` quando selezioni il tag distroless:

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

## Artifact Hub e verifica della firma OCI

Le release taggate del chart (`mailwoman-chart-<version>`) sono pubblicate come artefatti OCI su `oci://ghcr.io/mailwoman/charts/mailwoman` e firmate senza chiave con Sigstore Cosign tramite GitHub Actions OIDC. Verifica il digest di un chart pubblicato prima della distribuzione:

```bash
cosign verify \
  --certificate-identity-regexp='^https://github\.com/mailwoman/helm-charts/\.github/workflows/release\.yml@refs/tags/mailwoman-chart-.*$' \
  --certificate-oidc-issuer='https://token.actions.githubusercontent.com' \
  ghcr.io/mailwoman/charts/mailwoman:<chart-version>
```

[`artifacthub-repo.yml`](./artifacthub-repo.yml) e le annotazioni di Artifact Hub in [`charts/mailwoman/Chart.yaml`](./charts/mailwoman/Chart.yaml) preparano il repository per l'indicizzazione su Artifact Hub e la verifica di proprietà Verified Publisher.

## Licenza

Questo repository di chart è distribuito sotto la GNU Affero General Public License v3.0 ([`LICENSE`](./LICENSE)).

Mailwoman stesso è distribuito con doppia licenza sotto `AGPL-3.0-only` per uso open source oppure con un contratto di licenza commerciale separato con Sister Software (`hello@sister.software`) per distribuzioni proprietarie e closed-source.
