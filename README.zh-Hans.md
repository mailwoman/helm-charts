<p align="center">
  <a href="./README.md"><img src="https://img.shields.io/badge/lang-English-334155?style=flat-square" alt="English"></a>
  <a href="./README.de.md"><img src="https://img.shields.io/badge/lang-Deutsch-334155?style=flat-square" alt="Deutsch"></a>
  <a href="./README.es.md"><img src="https://img.shields.io/badge/lang-Espa%C3%B1ol-334155?style=flat-square" alt="Español"></a>
  <a href="./README.fr.md"><img src="https://img.shields.io/badge/lang-Fran%C3%A7ais-334155?style=flat-square" alt="Français"></a>
  <a href="./README.it.md"><img src="https://img.shields.io/badge/lang-Italiano-334155?style=flat-square" alt="Italiano"></a>
  <a href="./README.pt-BR.md"><img src="https://img.shields.io/badge/lang-Portugu%C3%AAs%20(BR)-334155?style=flat-square" alt="Português (Brasil)"></a>
  <a href="./README.ar.md"><img src="https://img.shields.io/badge/lang-%D8%A7%D9%84%D8%B9%D8%B1%D8%A8%D9%8A%D8%A9-334155?style=flat-square" alt="العربية"></a>
  <a href="./README.zh-Hans.md"><img src="https://img.shields.io/badge/lang-%E7%AE%80%E4%BD%93%E4%B8%AD%E6%96%87-1d40bc?style=flat-square" alt="简体中文"></a>
  <a href="./README.zh-Hant.md"><img src="https://img.shields.io/badge/lang-%E7%B9%81%E9%AB%94%E4%B8%AD%E6%96%87-334155?style=flat-square" alt="繁體中文"></a>
  <a href="./README.ja.md"><img src="https://img.shields.io/badge/lang-%E6%97%A5%E6%9C%AC%E8%AA%9E-334155?style=flat-square" alt="日本語"></a>
  <a href="./README.ko.md"><img src="https://img.shields.io/badge/lang-%ED%95%9C%EA%B5%AD%EC%96%B4-334155?style=flat-square" alt="한국어"></a>
</p>

# Mailwoman Helm Charts

[Mailwoman](https://mailwoman.post) 的官方 Helm v3 Chart 仓库。Mailwoman 是一款经过校准的邮政地址解析器、地理编码器，并可作为 Nominatim、Photon 和 libpostal 的即插即用兼容服务器运行。

- Chart 源码：[`charts/mailwoman/`](./charts/mailwoman/)
- 容器镜像：`ghcr.io/sister-software/mailwoman`
- OCI Chart 仓库：`oci://ghcr.io/mailwoman/charts/mailwoman`
- 应用源码：[github.com/sister-software/mailwoman](https://github.com/sister-software/mailwoman)

## 快速开始（默认仅解析模式）

从 GitHub Container Registry（OCI）安装该 Chart：

```bash
helm install mailwoman oci://ghcr.io/mailwoman/charts/mailwoman \
  --version 0.1.0 \
  --namespace mailwoman \
  --create-namespace \
  --wait
```

使用 Helm 内置冒烟测试验证部署（使用 `"350 5th Ave, New York, NY 10118"` 检查 `GET /health` 和 `POST /parse`）：

```bash
helm test mailwoman --namespace mailwoman --logs
```

### 面向云市场的默认仅解析配置

默认配置（`data.enabled: false`、`env.MAILWOMAN_CANDIDATE_DB: ""`、`env.MAILWOMAN_DATA_POLICY: ""`）使用内置于镜像中的模型权重以仅解析模式启动 Mailwoman。启动时不会执行 5 GB 地名录下载，也不会产生任何外部互联网出站流量，因此自动化认证运行器（GCP `mpdev`、Azure CNAB、AWS EKS）可立即通过 `/health` 与 `/parse` 检查。

在将地名录 PVC 挂载到 `/data` 之前，`/geocode`、`/batch` 和 `/reverse` 会返回 HTTP `503`。

所有默认的 Pod 和容器安全上下文均满足 Kubernetes `restricted` Pod Security Standard（`runAsNonRoot: true`、`runAsUser: 1000`、`fsGroup: 1000`、`seccompProfile.type: RuntimeDefault`、`readOnlyRootFilesystem: true`、`allowPrivilegeEscalation: false`、`capabilities.drop: ["ALL"]`、`automountServiceAccountToken: false`），并在 `/tmp` 挂载了临时 `emptyDir`。

## 使用只读 `/data` PVC 实现完整地理编码

Mailwoman 以只读方式打开其 SQLite 地名录数据库。先将地名录数据包一次性暂存到 PersistentVolumeClaim（既可通过一次性 Job 在可写挂载上运行 `node node_modules/mailwoman/out/cli/main.js data pull places`，也可在离线隔离环境中复制预先准备的文件），然后在生产环境中将该 PVC 以只读方式挂载：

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

对于共享存储（EFS、NFS、CephFS）上的多副本部署，请使用 `accessModes: ["ReadOnlyMany"]`（或在初始写入数据时使用 `ReadWriteMany`）配置 PVC。

## 主权隔离集群（零出站流量）

对于完全禁止出站互联网访问的集群：

1. 将 `ghcr.io/sister-software/mailwoman` 镜像同步到您的内部仓库，并通过不可变的 SHA-256 摘要（`image.digest`）进行固定。
2. 以只读方式挂载预先填充好的地名录 PVC（`data.enabled: true`、`data.existingClaim`）。
3. 启用 `networkPolicy.airGapDenyAllEgress: true`，附加包含 `policyTypes: [Ingress, Egress]` 和 `egress: []` 的 `NetworkPolicy`，阻断 Mailwoman Pod 的所有出站流量。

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

`helm test` 冒烟测试 Pod 默认使用同一个 Mailwoman 容器镜像，因此隔离集群无需准备额外的测试镜像。

## 商业许可证密钥（仅限 Kubernetes Secret）

商业许可证密钥（`mwl1.*`）严格通过 `secretKeyRef` 注入到 `MAILWOMAN_LICENSE_KEY`。在 `values.yaml`、`env` 或 `extraEnv` 中以明文提供的许可证密钥将被 `values.schema.json` 拒绝。

在发布所在的命名空间中创建 Secret：

```bash
kubectl create secret generic mailwoman-license \
  --namespace mailwoman \
  --from-literal=MAILWOMAN_LICENSE_KEY='mwl1.<payload>.<signature>'
```

在 values 文件中引用该 Secret：

```yaml
license:
  existingSecret: mailwoman-license
  secretKey: MAILWOMAN_LICENSE_KEY
```

## 即插即用服务器模式

通过设置 `mode`，即可从同一个容器镜像启动内置的任一兼容服务器。Chart 会针对每种模式自动配置容器启动命令、容器与 Service 端口、HTTP 探针路径以及 `helm test` 检查项：

| 模式 | 端口 | 默认探针路径 | 是否需要 `/data` | 端点 |
| --- | --- | --- | --- | --- |
| `unified`（默认） | `9895` | `/health` | 否（仅解析）/ 是（`/geocode`） | `/parse`, `/parse/batch`, `/geocode`, `/batch`, `/reverse`, `/format`, `/health`, `/metrics`, OGC API |
| `nominatim` | `8080` | `/status` | 是 | `/search`, `/reverse`, `/lookup`, `/status` |
| `photon` | `2322` | `/api?q=berlin` | 是 | `/api`, `/reverse` |
| `libpostal` | `8081` | `/parse?address=1+main+st` | 否 | `/parse`, `/expand` |

安装 Nominatim 兼容服务器的示例：

```bash
helm install mailwoman-nominatim oci://ghcr.io/mailwoman/charts/mailwoman \
  --version 0.1.0 \
  --set mode=nominatim \
  --set data.enabled=true \
  --set data.existingClaim=mailwoman-gazetteer-ro \
  --set env.MAILWOMAN_CANDIDATE_DB=/data/wof/candidate.db
```

安装仅含权重的 libpostal 兼容服务器的示例：

```bash
helm install mailwoman-libpostal oci://ghcr.io/mailwoman/charts/mailwoman \
  --version 0.1.0 \
  --set mode=libpostal
```

## 镜像变体（`slim` 与 `-distroless`）

- **`slim`（默认）**：`ghcr.io/sister-software/mailwoman:<version>` 以 Debian `node` 用户运行（UID `1000`，GID `1000`），与默认的 `podSecurityContext` 一致。
- **`-distroless`（可选）**：`ghcr.io/sister-software/mailwoman:<version>-distroless` 以 `nonroot` 用户运行（UID `65532`，GID `65532`）。选择 distroless 标签时请覆盖 `podSecurityContext`：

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

## Artifact Hub 与 OCI 签名验证

带标签的 Chart 发布版本（`mailwoman-chart-<version>`）作为 OCI 制品发布至 `oci://ghcr.io/mailwoman/charts/mailwoman`，并通过 GitHub Actions OIDC 使用 Sigstore Cosign 进行无密钥签名。部署前可验证已发布 Chart 的摘要：

```bash
cosign verify \
  --certificate-identity-regexp='^https://github\.com/mailwoman/helm-charts/\.github/workflows/release\.yml@refs/tags/mailwoman-chart-.*$' \
  --certificate-oidc-issuer='https://token.actions.githubusercontent.com' \
  ghcr.io/mailwoman/charts/mailwoman:<chart-version>
```

[`artifacthub-repo.yml`](./artifacthub-repo.yml) 与 [`charts/mailwoman/Chart.yaml`](./charts/mailwoman/Chart.yaml) 中的 Artifact Hub 注解为本仓库做好了 Artifact Hub 索引与 Verified Publisher 所有权验证的准备。

## 许可证

本 Chart 仓库基于 GNU Affero General Public License v3.0（[`LICENSE`](./LICENSE)）许可发布。

Mailwoman 本身采用双重许可：开源使用适用 `AGPL-3.0-only`，专有和闭源部署则需与 Sister Software（`hello@sister.software`）另行签订商业许可协议。
