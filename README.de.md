<p align="center">
  <a href="./README.md"><img src="https://img.shields.io/badge/lang-English-334155?style=flat-square" alt="English"></a>
  <a href="./README.de.md"><img src="https://img.shields.io/badge/lang-Deutsch-1d40bc?style=flat-square" alt="Deutsch"></a>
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

Offizielles Helm-v3-Chart-Repository für [Mailwoman](https://mailwoman.post), einen kalibrierten Postadressen-Parser, Geocoder sowie Drop-in-Server für Nominatim, Photon und libpostal.

- Chart-Quellcode: [`charts/mailwoman/`](./charts/mailwoman/)
- Container-Image: `ghcr.io/sister-software/mailwoman`
- OCI-Chart-Registry: `oci://ghcr.io/mailwoman/charts/mailwoman`
- Anwendungs-Quellcode: [github.com/sister-software/mailwoman](https://github.com/sister-software/mailwoman)

## Schnellstart (Standardmodus: nur Parsen)

Installieren Sie das Chart aus der GitHub Container Registry (OCI):

```bash
helm install mailwoman oci://ghcr.io/mailwoman/charts/mailwoman \
  --version 0.1.0 \
  --namespace mailwoman \
  --create-namespace \
  --wait
```

Überprüfen Sie die Bereitstellung mit dem integrierten Helm-Smoke-Test (prüft `GET /health` und `POST /parse` mit `"350 5th Ave, New York, NY 10118"`):

```bash
helm test mailwoman --namespace mailwoman --logs
```

### Cloud-Marketplace-fähige Standardwerte für den reinen Parse-Modus

Die Standardwerte (`data.enabled: false`, `env.MAILWOMAN_CANDIDATE_DB: ""`, `env.MAILWOMAN_DATA_POLICY: ""`) starten Mailwoman im reinen Parse-Modus mit den im Image enthaltenen Gewichten. Beim Start erfolgen weder ein 5-GB-Gazetteer-Download noch ausgehender Internetverkehr, sodass automatisierte Zertifizierungs-Runner (GCP `mpdev`, Azure CNAB, AWS EKS) `/health` und `/parse` sofort bestehen.

Bis ein Gazetteer-PVC unter `/data` eingebunden ist, geben `/geocode`, `/batch` und `/reverse` den HTTP-Status `503` zurück.

Alle standardmäßigen Pod- und Container-Sicherheitskontexte erfüllen den Kubernetes-Standard `restricted` Pod Security Standard (`runAsNonRoot: true`, `runAsUser: 1000`, `fsGroup: 1000`, `seccompProfile.type: RuntimeDefault`, `readOnlyRootFilesystem: true`, `allowPrivilegeEscalation: false`, `capabilities.drop: ["ALL"]`, `automountServiceAccountToken: false`) mit einem flüchtigen `emptyDir`, das unter `/tmp` eingebunden ist.

## Vollständige Geokodierung mit einem schreibgeschützten `/data`-PVC

Mailwoman öffnet seine SQLite-Gazetteer-Datenbanken schreibgeschützt. Stellen Sie das Gazetteer-Paket einmalig auf einem PersistentVolumeClaim bereit (entweder über einen einmaligen Job, der `node node_modules/mailwoman/out/cli/main.js data pull places` auf einem beschreibbaren Mount ausführt, oder durch Kopieren vorab bereitgestellter Dateien in einer Air-Gap-Umgebung) und binden Sie den PVC in der Produktion schreibgeschützt ein:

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

Für Bereitstellungen mit mehreren Replikaten auf gemeinsam genutztem Speicher (EFS, NFS, CephFS) stellen Sie den PVC mit `accessModes: ["ReadOnlyMany"]` bereit (oder `ReadWriteMany` während der Erstbefüllung).

## Souveräne Air-Gap-Cluster (ohne ausgehenden Datenverkehr)

Für Cluster ohne ausgehenden Internetzugang:

1. Spiegeln Sie `ghcr.io/sister-software/mailwoman` in Ihre interne Registry und fixieren Sie das Image über seinen unveränderlichen SHA-256-Digest (`image.digest`).
2. Binden Sie einen vorab befüllten, schreibgeschützten Gazetteer-PVC ein (`data.enabled: true`, `data.existingClaim`).
3. Aktivieren Sie `networkPolicy.airGapDenyAllEgress: true`, um eine `NetworkPolicy` mit `policyTypes: [Ingress, Egress]` und `egress: []` anzuhängen, die jeglichen ausgehenden Datenverkehr von Mailwoman-Pods blockiert.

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

Der `helm test`-Smoke-Test-Pod verwendet standardmäßig dasselbe Mailwoman-Container-Image, sodass Air-Gap-Cluster kein separates Test-Image benötigen.

## Kommerzieller Lizenzschlüssel (nur über Kubernetes Secret)

Kommerzielle Lizenzschlüssel (`mwl1.*`) werden ausschließlich über `secretKeyRef` in `MAILWOMAN_LICENSE_KEY` injiziert. Klartext-Lizenzschlüssel in `values.yaml`, `env` oder `extraEnv` werden von `values.schema.json` abgelehnt.

Erstellen Sie das Secret im Release-Namespace:

```bash
kubectl create secret generic mailwoman-license \
  --namespace mailwoman \
  --from-literal=MAILWOMAN_LICENSE_KEY='mwl1.<payload>.<signature>'
```

Referenzieren Sie das Secret in Ihrer Values-Datei:

```yaml
license:
  existingSecret: mailwoman-license
  secretKey: MAILWOMAN_LICENSE_KEY
```

## Drop-in-Server-Modi

Setzen Sie `mode`, um einen der gebündelten Drop-in-Server aus demselben Container-Image auszuführen. Das Chart konfiguriert für jeden Modus automatisch den Container-Befehl, den Container- und Service-Port, den HTTP-Probe-Pfad sowie die `helm test`-Prüfung:

| Modus | Port | Standard-Probe-Pfad | Benötigt `/data` | Endpunkte |
| --- | --- | --- | --- | --- |
| `unified` (Standard) | `9895` | `/health` | Nein (nur Parsen) / Ja (`/geocode`) | `/parse`, `/parse/batch`, `/geocode`, `/batch`, `/reverse`, `/format`, `/health`, `/metrics`, OGC API |
| `nominatim` | `8080` | `/status` | Ja | `/search`, `/reverse`, `/lookup`, `/status` |
| `photon` | `2322` | `/api?q=berlin` | Ja | `/api`, `/reverse` |
| `libpostal` | `8081` | `/parse?address=1+main+st` | Nein | `/parse`, `/expand` |

Beispiel für die Installation des Nominatim-kompatiblen Servers:

```bash
helm install mailwoman-nominatim oci://ghcr.io/mailwoman/charts/mailwoman \
  --version 0.1.0 \
  --set mode=nominatim \
  --set data.enabled=true \
  --set data.existingClaim=mailwoman-gazetteer-ro \
  --set env.MAILWOMAN_CANDIDATE_DB=/data/wof/candidate.db
```

Beispiel für die Installation des libpostal-kompatiblen Servers (nur Gewichte):

```bash
helm install mailwoman-libpostal oci://ghcr.io/mailwoman/charts/mailwoman \
  --version 0.1.0 \
  --set mode=libpostal
```

## Image-Varianten (`slim` vs. `-distroless`)

- **`slim` (Standard)**: `ghcr.io/sister-software/mailwoman:<version>` läuft als Debian-Benutzer `node` (UID `1000`, GID `1000`). Dies entspricht dem standardmäßigen `podSecurityContext`.
- **`-distroless` (optional)**: `ghcr.io/sister-software/mailwoman:<version>-distroless` läuft als `nonroot` (UID `65532`, GID `65532`). Überschreiben Sie `podSecurityContext`, wenn Sie das Distroless-Tag auswählen:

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

## Artifact Hub und OCI-Signaturprüfung

Getaggte Chart-Releases (`mailwoman-chart-<version>`) werden als OCI-Artefakte unter `oci://ghcr.io/mailwoman/charts/mailwoman` veröffentlicht und schlüssellos mit Sigstore Cosign über GitHub Actions OIDC signiert. Überprüfen Sie den Digest eines veröffentlichten Charts vor der Bereitstellung:

```bash
cosign verify \
  --certificate-identity-regexp='^https://github\.com/mailwoman/helm-charts/\.github/workflows/release\.yml@refs/tags/mailwoman-chart-.*$' \
  --certificate-oidc-issuer='https://token.actions.githubusercontent.com' \
  ghcr.io/mailwoman/charts/mailwoman:<chart-version>
```

[`artifacthub-repo.yml`](./artifacthub-repo.yml) und die Artifact-Hub-Annotationen in [`charts/mailwoman/Chart.yaml`](./charts/mailwoman/Chart.yaml) bereiten das Repository auf die Indexierung in Artifact Hub und die Verified-Publisher-Eigentumsprüfung vor.

## Lizenz

Dieses Chart-Repository steht unter der GNU Affero General Public License v3.0 ([`LICENSE`](./LICENSE)).

Mailwoman selbst ist dual lizenziert unter `AGPL-3.0-only` für Open-Source-Nutzung oder einer separaten kommerziellen Lizenzvereinbarung mit Sister Software (`hello@sister.software`) für proprietäre und Closed-Source-Bereitstellungen.
