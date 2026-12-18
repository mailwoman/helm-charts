<p align="center">
  <a href="./README.md"><img src="https://img.shields.io/badge/lang-English-334155?style=flat-square" alt="English"></a>
  <a href="./README.de.md"><img src="https://img.shields.io/badge/lang-Deutsch-334155?style=flat-square" alt="Deutsch"></a>
  <a href="./README.es.md"><img src="https://img.shields.io/badge/lang-Espa%C3%B1ol-334155?style=flat-square" alt="Español"></a>
  <a href="./README.fr.md"><img src="https://img.shields.io/badge/lang-Fran%C3%A7ais-334155?style=flat-square" alt="Français"></a>
  <a href="./README.it.md"><img src="https://img.shields.io/badge/lang-Italiano-334155?style=flat-square" alt="Italiano"></a>
  <a href="./README.pt-BR.md"><img src="https://img.shields.io/badge/lang-Portugu%C3%AAs%20(BR)-334155?style=flat-square" alt="Português (Brasil)"></a>
  <a href="./README.ar.md"><img src="https://img.shields.io/badge/lang-%D8%A7%D9%84%D8%B9%D8%B1%D8%A8%D9%8A%D8%A9-334155?style=flat-square" alt="العربية"></a>
  <a href="./README.zh-Hans.md"><img src="https://img.shields.io/badge/lang-%E7%AE%80%E4%BD%93%E4%B8%AD%E6%96%87-334155?style=flat-square" alt="简体中文"></a>
  <a href="./README.zh-Hant.md"><img src="https://img.shields.io/badge/lang-%E7%B9%81%E9%AB%94%E4%B8%AD%E6%96%87-1d40bc?style=flat-square" alt="繁體中文"></a>
  <a href="./README.ja.md"><img src="https://img.shields.io/badge/lang-%E6%97%A5%E6%9C%AC%E8%AA%9E-334155?style=flat-square" alt="日本語"></a>
  <a href="./README.ko.md"><img src="https://img.shields.io/badge/lang-%ED%95%9C%EA%B5%AD%EC%96%B4-334155?style=flat-square" alt="한국어"></a>
</p>

# Mailwoman Helm Charts

[Mailwoman](https://mailwoman.post) 的官方 Helm v3 Chart 儲存庫。Mailwoman 是一款經校準的郵政地址解析器、地理編碼器，也是 Nominatim、Photon 與 libpostal 的無縫替代伺服器。

- Chart 原始碼：[`charts/mailwoman/`](./charts/mailwoman/)
- 容器映像檔：`ghcr.io/sister-software/mailwoman`
- OCI Chart 登錄檔：`oci://ghcr.io/mailwoman/charts/mailwoman`
- 應用程式原始碼：[github.com/sister-software/mailwoman](https://github.com/sister-software/mailwoman)

## 快速開始（預設僅解析模式）

從 GitHub Container Registry（OCI）安裝 Chart：

```bash
helm install mailwoman oci://ghcr.io/mailwoman/charts/mailwoman \
  --version 0.1.0 \
  --namespace mailwoman \
  --create-namespace \
  --wait
```

使用 Helm 內建的冒煙測試驗證部署（以 `"350 5th Ave, New York, NY 10118"` 檢查 `GET /health` 與 `POST /parse`）：

```bash
helm test mailwoman --namespace mailwoman --logs
```

### 適用雲端市集的預設僅解析組態

預設值（`data.enabled: false`、`env.MAILWOMAN_CANDIDATE_DB: ""`、`env.MAILWOMAN_DATA_POLICY: ""`）會以映像檔內建的權重啟動僅解析模式的 Mailwoman。啟動時不會進行 5 GB 地名錄下載或外部網際網路連出，因此自動化認證執行器（GCP `mpdev`、Azure CNAB、AWS EKS）可立即通過 `/health` 與 `/parse`。

在將地名錄 PVC 掛載至 `/data` 之前，`/geocode`、`/batch` 與 `/reverse` 會回傳 HTTP `503`。

所有預設的 Pod 與容器安全性內容均符合 Kubernetes `restricted` Pod Security Standard（`runAsNonRoot: true`、`runAsUser: 1000`、`fsGroup: 1000`、`seccompProfile.type: RuntimeDefault`、`readOnlyRootFilesystem: true`、`allowPrivilegeEscalation: false`、`capabilities.drop: ["ALL"]`、`automountServiceAccountToken: false`），並於 `/tmp` 掛載暫時性 `emptyDir`。

## 搭配唯讀 `/data` PVC 啟用完整地理編碼

Mailwoman 會以唯讀方式開啟其 SQLite 地名錄資料庫。請先將地名錄資料包一次性暫存至 PersistentVolumeClaim（透過在可寫掛載點執行 `node node_modules/mailwoman/out/cli/main.js data pull places` 的一次性 Job，或在離線隔離環境中複製預先備妥的檔案），接著於正式環境將該 PVC 以唯讀模式掛載：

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

若為共享儲存空間（EFS、NFS、CephFS）上的多複本部署，請以 `accessModes: ["ReadOnlyMany"]`（或在初始填入資料期間使用 `ReadWriteMany`）佈建 PVC。

## 主權隔離叢集（零連出流量）

針對無任何對外網際網路存取權限的叢集：

1. 將 `ghcr.io/sister-software/mailwoman` 鏡像至內部登錄檔，並以不可變的 SHA-256 摘要（`image.digest`）鎖定版本。
2. 以唯讀模式掛載預先填入資料的地名錄 PVC（`data.enabled: true`、`data.existingClaim`）。
3. 啟用 `networkPolicy.airGapDenyAllEgress: true` 以套用包含 `policyTypes: [Ingress, Egress]` 與 `egress: []` 的 `NetworkPolicy`，封鎖 Mailwoman Pod 的所有對外流量。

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

`helm test` 冒煙測試 Pod 預設使用同一個 Mailwoman 容器映像檔，因此隔離叢集不需要額外的測試映像檔。

## 商業授權金鑰（僅限 Kubernetes Secret）

商業授權金鑰（`mwl1.*`）僅能透過 `secretKeyRef` 注入至 `MAILWOMAN_LICENSE_KEY`。`values.schema.json` 會拒絕出現在 `values.yaml`、`env` 或 `extraEnv` 中的明文授權金鑰。

在發行命名空間中建立 Secret：

```bash
kubectl create secret generic mailwoman-license \
  --namespace mailwoman \
  --from-literal=MAILWOMAN_LICENSE_KEY='mwl1.<payload>.<signature>'
```

在 values 檔案中參照該 Secret：

```yaml
license:
  existingSecret: mailwoman-license
  secretKey: MAILWOMAN_LICENSE_KEY
```

## 無縫替代伺服器模式

設定 `mode` 即可從相同的容器映像檔執行任一款內建的無縫替代伺服器。Chart 會為每種模式自動設定容器命令、容器與 Service 連接埠、HTTP 探測路徑及 `helm test` 檢查：

| 模式 | 連接埠 | 預設探測路徑 | 需要 `/data` | 端點 |
| --- | --- | --- | --- | --- |
| `unified`（預設） | `9895` | `/health` | 否（僅解析）/ 是（`/geocode`） | `/parse`, `/parse/batch`, `/geocode`, `/batch`, `/reverse`, `/format`, `/health`, `/metrics`, OGC API |
| `nominatim` | `8080` | `/status` | 是 | `/search`, `/reverse`, `/lookup`, `/status` |
| `photon` | `2322` | `/api?q=berlin` | 是 | `/api`, `/reverse` |
| `libpostal` | `8081` | `/parse?address=1+main+st` | 否 | `/parse`, `/expand` |

安裝 Nominatim 相容伺服器的範例：

```bash
helm install mailwoman-nominatim oci://ghcr.io/mailwoman/charts/mailwoman \
  --version 0.1.0 \
  --set mode=nominatim \
  --set data.enabled=true \
  --set data.existingClaim=mailwoman-gazetteer-ro \
  --set env.MAILWOMAN_CANDIDATE_DB=/data/wof/candidate.db
```

安裝僅含權重的 libpostal 相容伺服器的範例：

```bash
helm install mailwoman-libpostal oci://ghcr.io/mailwoman/charts/mailwoman \
  --version 0.1.0 \
  --set mode=libpostal
```

## 映像檔變體（`slim` 與 `-distroless`）

- **`slim`（預設）**：`ghcr.io/sister-software/mailwoman:<version>` 以 Debian `node` 使用者（UID `1000`、GID `1000`）執行，與預設的 `podSecurityContext` 一致。
- **`-distroless`（選用）**：`ghcr.io/sister-software/mailwoman:<version>-distroless` 以 `nonroot`（UID `65532`、GID `65532`）執行。選擇 distroless 標籤時請覆寫 `podSecurityContext`：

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

## Artifact Hub 與 OCI 簽章驗證

已標記的 Chart 發行版本（`mailwoman-chart-<version>`）會作為 OCI 成品發布至 `oci://ghcr.io/mailwoman/charts/mailwoman`，並透過 GitHub Actions OIDC 以 Sigstore Cosign 進行無金鑰簽署。部署前請驗證已發布 Chart 的摘要：

```bash
cosign verify \
  --certificate-identity-regexp='^https://github\.com/mailwoman/helm-charts/\.github/workflows/release\.yml@refs/tags/mailwoman-chart-.*$' \
  --certificate-oidc-issuer='https://token.actions.githubusercontent.com' \
  ghcr.io/mailwoman/charts/mailwoman:<chart-version>
```

[`artifacthub-repo.yml`](./artifacthub-repo.yml) 與 [`charts/mailwoman/Chart.yaml`](./charts/mailwoman/Chart.yaml) 中的 Artifact Hub 註記已為本儲存庫做好 Artifact Hub 索引與 Verified Publisher 所有權驗證的準備。

## 授權

此 Chart 儲存庫採用 GNU Affero General Public License v3.0（[`LICENSE`](./LICENSE)）授權。

Mailwoman 本身採雙重授權：開源使用適用 `AGPL-3.0-only`，專有與閉源部署則需與 Sister Software（`hello@sister.software`）另行簽訂商業授權協議。
