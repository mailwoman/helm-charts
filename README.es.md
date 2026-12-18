<p align="center">
  <a href="./README.md"><img src="https://img.shields.io/badge/lang-English-334155?style=flat-square" alt="English"></a>
  <a href="./README.de.md"><img src="https://img.shields.io/badge/lang-Deutsch-334155?style=flat-square" alt="Deutsch"></a>
  <a href="./README.es.md"><img src="https://img.shields.io/badge/lang-Espa%C3%B1ol-1d40bc?style=flat-square" alt="Español"></a>
  <a href="./README.fr.md"><img src="https://img.shields.io/badge/lang-Fran%C3%A7ais-334155?style=flat-square" alt="Français"></a>
  <a href="./README.it.md"><img src="https://img.shields.io/badge/lang-Italiano-334155?style=flat-square" alt="Italiano"></a>
  <a href="./README.pt-BR.md"><img src="https://img.shields.io/badge/lang-Portugu%C3%AAs%20(BR)-334155?style=flat-square" alt="Português (Brasil)"></a>
  <a href="./README.ar.md"><img src="https://img.shields.io/badge/lang-%D8%A7%D9%84%D8%B9%D8%B1%D8%A8%D9%8A%D8%A9-334155?style=flat-square" alt="العربية"></a>
  <a href="./README.zh-Hans.md"><img src="https://img.shields.io/badge/lang-%E7%AE%80%E4%BD%93%E4%B8%AD%E6%96%87-334155?style=flat-square" alt="简体中文"></a>
  <a href="./README.zh-Hant.md"><img src="https://img.shields.io/badge/lang-%E7%B9%81%E9%AB%94%E4%B8%AD%E6%96%87-334155?style=flat-square" alt="繁體中文"></a>
  <a href="./README.ja.md"><img src="https://img.shields.io/badge/lang-%E6%97%A5%E6%9C%AC%E8%AA%9E-334155?style=flat-square" alt="日本語"></a>
  <a href="./README.ko.md"><img src="https://img.shields.io/badge/lang-%ED%95%9C%EA%B5%AD%EC%96%B4-334155?style=flat-square" alt="한국어"></a>
</p>

# Charts de Helm para Mailwoman

Repositorio oficial de charts de Helm v3 para [Mailwoman](https://mailwoman.post), un analizador calibrado de direcciones postales, geocodificador y servidor compatible (drop-in) para Nominatim, Photon y libpostal.

- Código fuente del chart: [`charts/mailwoman/`](./charts/mailwoman/)
- Imagen de contenedor: `ghcr.io/sister-software/mailwoman`
- Registro OCI de charts: `oci://ghcr.io/mailwoman/charts/mailwoman`
- Código fuente de la aplicación: [github.com/sister-software/mailwoman](https://github.com/sister-software/mailwoman)

## Inicio rápido (valor predeterminado de solo análisis)

Instala el chart desde GitHub Container Registry (OCI):

```bash
helm install mailwoman oci://ghcr.io/mailwoman/charts/mailwoman \
  --version 0.1.0 \
  --namespace mailwoman \
  --create-namespace \
  --wait
```

Verifica el despliegue con la prueba de humo integrada de Helm (comprueba `GET /health` y `POST /parse` con `"350 5th Ave, New York, NY 10118"`):

```bash
helm test mailwoman --namespace mailwoman --logs
```

### Valores predeterminados de solo análisis listos para mercados en la nube

Los valores predeterminados (`data.enabled: false`, `env.MAILWOMAN_CANDIDATE_DB: ""`, `env.MAILWOMAN_DATA_POLICY: ""`) inician Mailwoman en modo de solo análisis utilizando los pesos integrados en la imagen. No se produce ninguna descarga de diccionario geográfico de 5 GB ni tráfico saliente a Internet al arrancar, de modo que los ejecutores automatizados de certificación (GCP `mpdev`, Azure CNAB, AWS EKS) superan `/health` y `/parse` de inmediato.

Hasta que se monte un PVC con el diccionario geográfico en `/data`, `/geocode`, `/batch` y `/reverse` devuelven HTTP `503`.

Todos los contextos de seguridad predeterminados de pod y contenedor cumplen el estándar `restricted` de Pod Security Standard de Kubernetes (`runAsNonRoot: true`, `runAsUser: 1000`, `fsGroup: 1000`, `seccompProfile.type: RuntimeDefault`, `readOnlyRootFilesystem: true`, `allowPrivilegeEscalation: false`, `capabilities.drop: ["ALL"]`, `automountServiceAccountToken: false`) con un volumen efímero `emptyDir` montado en `/tmp`.

## Geocodificación completa con un PVC `/data` de solo lectura

Mailwoman abre sus bases de datos SQLite de diccionario geográfico en modo de solo lectura. Prepara el paquete de diccionario geográfico una sola vez en un PersistentVolumeClaim (ya sea mediante un Job de ejecución única que ejecute `node node_modules/mailwoman/out/cli/main.js data pull places` sobre un montaje de escritura, o copiando archivos preparados previamente en un entorno aislado) y luego monta el PVC en modo de solo lectura en producción:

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

Para despliegues con múltiples réplicas en almacenamiento compartido (EFS, NFS, CephFS), aprovisiona el PVC con `accessModes: ["ReadOnlyMany"]` (o `ReadWriteMany` durante la carga inicial).

## Clústeres soberanos aislados (cero tráfico saliente)

Para clústeres sin acceso saliente a Internet:

1. Replica `ghcr.io/sister-software/mailwoman` en tu registro interno y fíjala mediante su digest SHA-256 inmutable (`image.digest`).
2. Monta un PVC de diccionario geográfico precargado en modo de solo lectura (`data.enabled: true`, `data.existingClaim`).
3. Habilita `networkPolicy.airGapDenyAllEgress: true` para adjuntar una `NetworkPolicy` con `policyTypes: [Ingress, Egress]` y `egress: []`, bloqueando todo el tráfico saliente desde los pods de Mailwoman.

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

El pod de prueba de humo de `helm test` usa por defecto la misma imagen de contenedor de Mailwoman, por lo que los clústeres aislados no requieren ninguna imagen de prueba secundaria.

## Clave de licencia comercial (solo mediante Kubernetes Secret)

Las claves de licencia comercial (`mwl1.*`) se inyectan estrictamente a través de `secretKeyRef` en `MAILWOMAN_LICENSE_KEY`. Las claves de licencia en texto plano dentro de `values.yaml`, `env` o `extraEnv` son rechazadas por `values.schema.json`.

Crea el Secret en el espacio de nombres del release:

```bash
kubectl create secret generic mailwoman-license \
  --namespace mailwoman \
  --from-literal=MAILWOMAN_LICENSE_KEY='mwl1.<payload>.<signature>'
```

Referencia el Secret en tu archivo de valores:

```yaml
license:
  existingSecret: mailwoman-license
  secretKey: MAILWOMAN_LICENSE_KEY
```

## Modos de servidor drop-in

Configura `mode` para ejecutar uno de los servidores drop-in incluidos desde la misma imagen de contenedor. El chart configura automáticamente el comando del contenedor, el puerto del contenedor y del Service, la ruta de sonda HTTP y la comprobación de `helm test` para cada modo:

| Modo | Puerto | Ruta de sonda predeterminada | Requiere `/data` | Endpoints |
| --- | --- | --- | --- | --- |
| `unified` (predeterminado) | `9895` | `/health` | No (solo análisis) / Sí (`/geocode`) | `/parse`, `/parse/batch`, `/geocode`, `/batch`, `/reverse`, `/format`, `/health`, `/metrics`, OGC API |
| `nominatim` | `8080` | `/status` | Sí | `/search`, `/reverse`, `/lookup`, `/status` |
| `photon` | `2322` | `/api?q=berlin` | Sí | `/api`, `/reverse` |
| `libpostal` | `8081` | `/parse?address=1+main+st` | No | `/parse`, `/expand` |

Ejemplo de instalación del servidor compatible con Nominatim:

```bash
helm install mailwoman-nominatim oci://ghcr.io/mailwoman/charts/mailwoman \
  --version 0.1.0 \
  --set mode=nominatim \
  --set data.enabled=true \
  --set data.existingClaim=mailwoman-gazetteer-ro \
  --set env.MAILWOMAN_CANDIDATE_DB=/data/wof/candidate.db
```

Ejemplo de instalación del servidor compatible con libpostal (solo pesos):

```bash
helm install mailwoman-libpostal oci://ghcr.io/mailwoman/charts/mailwoman \
  --version 0.1.0 \
  --set mode=libpostal
```

## Variantes de imagen (`slim` frente a `-distroless`)

- **`slim` (predeterminada)**: `ghcr.io/sister-software/mailwoman:<version>` se ejecuta como el usuario Debian `node` (UID `1000`, GID `1000`). Esto coincide con el `podSecurityContext` predeterminado.
- **`-distroless` (opcional)**: `ghcr.io/sister-software/mailwoman:<version>-distroless` se ejecuta como `nonroot` (UID `65532`, GID `65532`). Sobrescribe `podSecurityContext` al seleccionar la etiqueta distroless:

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

## Artifact Hub y verificación de firma OCI

Las versiones etiquetadas del chart (`mailwoman-chart-<version>`) se publican como artefactos OCI en `oci://ghcr.io/mailwoman/charts/mailwoman` y se firman sin claves con Sigstore Cosign mediante GitHub Actions OIDC. Verifica el digest de un chart publicado antes del despliegue:

```bash
cosign verify \
  --certificate-identity-regexp='^https://github\.com/mailwoman/helm-charts/\.github/workflows/release\.yml@refs/tags/mailwoman-chart-.*$' \
  --certificate-oidc-issuer='https://token.actions.githubusercontent.com' \
  ghcr.io/mailwoman/charts/mailwoman:<chart-version>
```

[`artifacthub-repo.yml`](./artifacthub-repo.yml) y las anotaciones de Artifact Hub en [`charts/mailwoman/Chart.yaml`](./charts/mailwoman/Chart.yaml) preparan el repositorio para la indexación en Artifact Hub y la verificación de propiedad de Verified Publisher.

## Licencia

Este repositorio de charts está licenciado bajo la GNU Affero General Public License v3.0 ([`LICENSE`](./LICENSE)).

Mailwoman en sí tiene licencia dual bajo `AGPL-3.0-only` para uso de código abierto o un acuerdo de licencia comercial independiente con Sister Software (`hello@sister.software`) para despliegues propietarios y de código cerrado.
