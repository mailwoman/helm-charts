<p align="center">
  <a href="./README.md"><img src="https://img.shields.io/badge/lang-English-334155?style=flat-square" alt="English"></a>
  <a href="./README.de.md"><img src="https://img.shields.io/badge/lang-Deutsch-334155?style=flat-square" alt="Deutsch"></a>
  <a href="./README.es.md"><img src="https://img.shields.io/badge/lang-Espa%C3%B1ol-334155?style=flat-square" alt="Español"></a>
  <a href="./README.fr.md"><img src="https://img.shields.io/badge/lang-Fran%C3%A7ais-334155?style=flat-square" alt="Français"></a>
  <a href="./README.it.md"><img src="https://img.shields.io/badge/lang-Italiano-334155?style=flat-square" alt="Italiano"></a>
  <a href="./README.pt-BR.md"><img src="https://img.shields.io/badge/lang-Portugu%C3%AAs%20(BR)-334155?style=flat-square" alt="Português (Brasil)"></a>
  <a href="./README.ar.md"><img src="https://img.shields.io/badge/lang-%D8%A7%D9%84%D8%B9%D8%B1%D8%A8%D9%8A%D8%A9-334155?style=flat-square" alt="العربية"></a>
  <a href="./README.zh-Hans.md"><img src="https://img.shields.io/badge/lang-%E7%AE%80%E4%BD%93%E4%B8%AD%E6%96%87-334155?style=flat-square" alt="简体中文"></a>
  <a href="./README.zh-Hant.md"><img src="https://img.shields.io/badge/lang-%E7%B9%81%E9%AB%94%E4%B8%AD%E6%96%87-334155?style=flat-square" alt="繁體中文"></a>
  <a href="./README.ja.md"><img src="https://img.shields.io/badge/lang-%E6%97%A5%E6%9C%AC%E8%AA%9E-334155?style=flat-square" alt="日本語"></a>
  <a href="./README.ko.md"><img src="https://img.shields.io/badge/lang-%ED%95%9C%EA%B5%AD%EC%96%B4-1d40bc?style=flat-square" alt="한국어"></a>
</p>

# Mailwoman Helm 차트

보정된 우편 주소 파서이자 지오코더이며 Nominatim, Photon 및 libpostal 호환 드롭인 서버인 [Mailwoman](https://mailwoman.post)의 공식 Helm v3 차트 저장소입니다.

- 차트 소스: [`charts/mailwoman/`](./charts/mailwoman/)
- 컨테이너 이미지: `ghcr.io/sister-software/mailwoman`
- OCI 차트 레지스트리: `oci://ghcr.io/mailwoman/charts/mailwoman`
- 애플리케이션 소스: [github.com/sister-software/mailwoman](https://github.com/sister-software/mailwoman)

## 빠른 시작 (파싱 전용 기본값)

GitHub Container Registry(OCI)에서 차트를 설치합니다.

```bash
helm install mailwoman oci://ghcr.io/mailwoman/charts/mailwoman \
  --version 0.1.0 \
  --namespace mailwoman \
  --create-namespace \
  --wait
```

Helm 기본 제공 스모크 테스트로 배포를 검증합니다(`"350 5th Ave, New York, NY 10118"`을 사용해 `GET /health`와 `POST /parse`를 확인합니다).

```bash
helm test mailwoman --namespace mailwoman --logs
```

### 클라우드 마켓플레이스 대응 파싱 전용 기본값

기본값(`data.enabled: false`, `env.MAILWOMAN_CANDIDATE_DB: ""`, `env.MAILWOMAN_DATA_POLICY: ""`)은 이미지에 내장된 가중치를 사용하여 Mailwoman을 파싱 전용 모드로 시작합니다. 시작 시 5 GB 지명 사전 다운로드나 외부 인터넷 아웃바운드 통신이 발생하지 않으므로 자동 인증 러너(GCP `mpdev`, Azure CNAB, AWS EKS)가 `/health`와 `/parse`를 즉시 통과합니다.

지명 사전 PVC가 `/data`에 마운트되기 전까지 `/geocode`, `/batch`, `/reverse`는 HTTP `503`을 반환합니다.

모든 기본 Pod 및 컨테이너 보안 컨텍스트는 Kubernetes `restricted` Pod Security Standard(`runAsNonRoot: true`, `runAsUser: 1000`, `fsGroup: 1000`, `seccompProfile.type: RuntimeDefault`, `readOnlyRootFilesystem: true`, `allowPrivilegeEscalation: false`, `capabilities.drop: ["ALL"]`, `automountServiceAccountToken: false`)를 충족하며 `/tmp`에 임시 `emptyDir`을 마운트합니다.

## 읽기 전용 `/data` PVC를 사용한 전체 지오코딩

Mailwoman은 SQLite 지명 사전 데이터베이스를 읽기 전용으로 엽니다. 지명 사전 번들을 PersistentVolumeClaim에 한 번 스테이징한 다음(쓰기 가능한 마운트에서 `node node_modules/mailwoman/out/cli/main.js data pull places`를 실행하는 일회성 Job을 사용하거나 에어갭 환경에서 사전 준비된 파일을 복사), 프로덕션에서 해당 PVC를 읽기 전용으로 마운트합니다.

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

공유 스토리지(EFS, NFS, CephFS)의 다중 레플리카 배포에서는 PVC를 `accessModes: ["ReadOnlyMany"]`(초기 데이터 적재 중에는 `ReadWriteMany`)로 프로비저닝합니다.

## 주권형 에어갭 클러스터 (아웃바운드 제로)

외부 인터넷 아웃바운드 접근이 전혀 없는 클러스터의 경우:

1. `ghcr.io/sister-software/mailwoman`을 내부 레지스트리로 미러링하고 불변 SHA-256 다이제스트(`image.digest`)로 고정합니다.
2. 사전 채워진 읽기 전용 지명 사전 PVC(`data.enabled: true`, `data.existingClaim`)를 마운트합니다.
3. `networkPolicy.airGapDenyAllEgress: true`를 활성화하여 `policyTypes: [Ingress, Egress]`와 `egress: []`가 설정된 `NetworkPolicy`를 적용함으로써 Mailwoman Pod의 모든 아웃바운드 트래픽을 차단합니다.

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

`helm test` 스모크 테스트 Pod는 기본적으로 동일한 Mailwoman 컨테이너 이미지를 사용하므로 에어갭 클러스터에 별도의 테스트 이미지가 필요하지 않습니다.

## 상용 라이선스 키 (Kubernetes Secret 전용)

상용 라이선스 키(`mwl1.*`)는 반드시 `secretKeyRef`를 통해서만 `MAILWOMAN_LICENSE_KEY`에 주입됩니다. `values.yaml`, `env` 또는 `extraEnv`에 평문으로 입력된 라이선스 키는 `values.schema.json`에 의해 거부됩니다.

릴리스 네임스페이스에 Secret을 생성합니다.

```bash
kubectl create secret generic mailwoman-license \
  --namespace mailwoman \
  --from-literal=MAILWOMAN_LICENSE_KEY='mwl1.<payload>.<signature>'
```

values 파일에서 해당 Secret을 참조합니다.

```yaml
license:
  existingSecret: mailwoman-license
  secretKey: MAILWOMAN_LICENSE_KEY
```

## 드롭인 서버 모드

`mode`를 설정하여 동일한 컨테이너 이미지에서 번들된 드롭인 서버 중 하나를 실행할 수 있습니다. 차트는 각 모드에 맞춰 컨테이너 명령, 컨테이너 및 Service 포트, HTTP 프로브 경로 및 `helm test` 검사를 자동으로 구성합니다.

| 모드 | 포트 | 기본 프로브 경로 | `/data` 필요 여부 | 엔드포인트 |
| --- | --- | --- | --- | --- |
| `unified` (기본값) | `9895` | `/health` | 아니오 (파싱 전용) / 예 (`/geocode`) | `/parse`, `/parse/batch`, `/geocode`, `/batch`, `/reverse`, `/format`, `/health`, `/metrics`, OGC API |
| `nominatim` | `8080` | `/status` | 예 | `/search`, `/reverse`, `/lookup`, `/status` |
| `photon` | `2322` | `/api?q=berlin` | 예 | `/api`, `/reverse` |
| `libpostal` | `8081` | `/parse?address=1+main+st` | 아니오 | `/parse`, `/expand` |

Nominatim 호환 서버 설치 예:

```bash
helm install mailwoman-nominatim oci://ghcr.io/mailwoman/charts/mailwoman \
  --version 0.1.0 \
  --set mode=nominatim \
  --set data.enabled=true \
  --set data.existingClaim=mailwoman-gazetteer-ro \
  --set env.MAILWOMAN_CANDIDATE_DB=/data/wof/candidate.db
```

가중치 전용 libpostal 호환 서버 설치 예:

```bash
helm install mailwoman-libpostal oci://ghcr.io/mailwoman/charts/mailwoman \
  --version 0.1.0 \
  --set mode=libpostal
```

## 이미지 변형 (`slim` vs `-distroless`)

- **`slim` (기본값)**: `ghcr.io/sister-software/mailwoman:<version>`은 Debian `node` 사용자(UID `1000`, GID `1000`)로 실행되며 기본 `podSecurityContext`와 일치합니다.
- **`-distroless` (선택 사항)**: `ghcr.io/sister-software/mailwoman:<version>-distroless`는 `nonroot`(UID `65532`, GID `65532`)로 실행됩니다. distroless 태그를 선택할 때는 `podSecurityContext`를 재정의하세요.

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

## Artifact Hub 및 OCI 서명 검증

태그가 지정된 차트 릴리스(`mailwoman-chart-<version>`)는 OCI 아티팩트로 `oci://ghcr.io/mailwoman/charts/mailwoman`에 게시되며 GitHub Actions OIDC를 통해 Sigstore Cosign으로 키리스 서명됩니다. 배포 전 게시된 차트 다이제스트를 검증하세요.

```bash
cosign verify \
  --certificate-identity-regexp='^https://github\.com/mailwoman/helm-charts/\.github/workflows/release\.yml@refs/tags/mailwoman-chart-.*$' \
  --certificate-oidc-issuer='https://token.actions.githubusercontent.com' \
  ghcr.io/mailwoman/charts/mailwoman:<chart-version>
```

[`artifacthub-repo.yml`](./artifacthub-repo.yml)과 [`charts/mailwoman/Chart.yaml`](./charts/mailwoman/Chart.yaml)의 Artifact Hub 어노테이션은 Artifact Hub 인덱싱 및 Verified Publisher 소유권 검증을 위해 저장소를 준비합니다.

## 라이선스

이 차트 저장소는 GNU Affero General Public License v3.0([`LICENSE`](./LICENSE))에 따라 라이선스가 부여됩니다.

Mailwoman 자체는 오픈 소스 용도를 위한 `AGPL-3.0-only` 또는 독점 및 비공개 소스 배포를 위한 Sister Software(`hello@sister.software`)와의 별도 상용 라이선스 계약으로 이중 라이선스됩니다.
