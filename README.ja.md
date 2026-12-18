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
  <a href="./README.ja.md"><img src="https://img.shields.io/badge/lang-%E6%97%A5%E6%9C%AC%E8%AA%9E-1d40bc?style=flat-square" alt="日本語"></a>
  <a href="./README.ko.md"><img src="https://img.shields.io/badge/lang-%ED%95%9C%EA%B5%AD%EC%96%B4-334155?style=flat-square" alt="한국어"></a>
</p>

# Mailwoman Helm Charts

[Mailwoman](https://mailwoman.post) の公式 Helm v3 チャートリポジトリです。Mailwoman はキャリブレーション済みの郵便住所パーサー、ジオコーダー、および Nominatim・Photon・libpostal 互換ドロップインサーバーを提供します。

- チャートソース: [`charts/mailwoman/`](./charts/mailwoman/)
- コンテナーイメージ: `ghcr.io/sister-software/mailwoman`
- OCI チャートレジストリ: `oci://ghcr.io/mailwoman/charts/mailwoman`
- アプリケーションソース: [github.com/sister-software/mailwoman](https://github.com/sister-software/mailwoman)

## クイックスタート（デフォルトのパース専用モード）

GitHub Container Registry（OCI）からチャートをインストールします。

```bash
helm install mailwoman oci://ghcr.io/mailwoman/charts/mailwoman \
  --version 0.1.0 \
  --namespace mailwoman \
  --create-namespace \
  --wait
```

Helm 組み込みのスモークテストでデプロイを検証します（`"350 5th Ave, New York, NY 10118"` を使って `GET /health` と `POST /parse` を確認します）。

```bash
helm test mailwoman --namespace mailwoman --logs
```

### クラウドマーケットプレイス対応のパース専用デフォルト設定

デフォルト値（`data.enabled: false`、`env.MAILWOMAN_CANDIDATE_DB: ""`、`env.MAILWOMAN_DATA_POLICY: ""`）では、イメージに組み込まれたウェイトを使用して Mailwoman がパース専用モードで起動します。起動時に 5 GB のガゼティアダウンロードや外部インターネットへの送信通信は発生しないため、自動認定ランナー（GCP `mpdev`、Azure CNAB、AWS EKS）は `/health` と `/parse` を即座に通過します。

ガゼティア PVC が `/data` にマウントされるまで、`/geocode`、`/batch`、および `/reverse` は HTTP `503` を返します。

すべてのデフォルト Pod およびコンテナーのセキュリティコンテキストは Kubernetes の `restricted` Pod Security Standard（`runAsNonRoot: true`、`runAsUser: 1000`、`fsGroup: 1000`、`seccompProfile.type: RuntimeDefault`、`readOnlyRootFilesystem: true`、`allowPrivilegeEscalation: false`、`capabilities.drop: ["ALL"]`、`automountServiceAccountToken: false`）を満たし、`/tmp` に一時的な `emptyDir` をマウントします。

## 読み取り専用 `/data` PVC を使った完全なジオコーディング

Mailwoman は SQLite ガゼティアデータベースを読み取り専用で開きます。ガゼティアバンドルを PersistentVolumeClaim に一度ステージングし（書き込み可能なマウントに対して `node node_modules/mailwoman/out/cli/main.js data pull places` を実行するワンショット Job を用いるか、エアギャップ環境で事前準備済みファイルをコピーします）、本番環境ではその PVC を読み取り専用でマウントしてください。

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

共有ストレージ（EFS、NFS、CephFS）上のマルチレプリカ構成では、PVC を `accessModes: ["ReadOnlyMany"]`（初期投入時は `ReadWriteMany`）でプロビジョニングしてください。

## ソブリン・エアギャップクラスター（外部送信ゼロ）

外部インターネットへの送信アクセスが一切ないクラスターの場合：

1. `ghcr.io/sister-software/mailwoman` を内部レジストリへミラーリングし、不変の SHA-256 ダイジェスト（`image.digest`）で固定します。
2. 事前投入済みの読み取り専用ガゼティア PVC（`data.enabled: true`、`data.existingClaim`）をマウントします。
3. `networkPolicy.airGapDenyAllEgress: true` を有効にして `policyTypes: [Ingress, Egress]` と `egress: []` を持つ `NetworkPolicy` を適用し、Mailwoman Pod からのすべての送信トラフィックを遮断します。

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

`helm test` スモークテスト Pod はデフォルトで同じ Mailwoman コンテナーイメージを使用するため、エアギャップクラスターに追加のテストイメージは不要です。

## 商用ライセンスキー（Kubernetes Secret 専用）

商用ライセンスキー（`mwl1.*`）は、`secretKeyRef` 経由でのみ `MAILWOMAN_LICENSE_KEY` に注入されます。`values.yaml`、`env`、または `extraEnv` に記載された平文のライセンスキーは `values.schema.json` により拒否されます。

リリース用 Namespace に Secret を作成します。

```bash
kubectl create secret generic mailwoman-license \
  --namespace mailwoman \
  --from-literal=MAILWOMAN_LICENSE_KEY='mwl1.<payload>.<signature>'
```

values ファイルからその Secret を参照します。

```yaml
license:
  existingSecret: mailwoman-license
  secretKey: MAILWOMAN_LICENSE_KEY
```

## ドロップインサーバーモード

`mode` を設定することで、同じコンテナーイメージから同梱のいずれかのドロップインサーバーを起動できます。チャートは各モードに応じてコンテナーコマンド、コンテナーおよび Service ポート、HTTP プローブパス、`helm test` チェックを自動的に構成します。

| モード | ポート | デフォルトプローブパス | `/data` の要否 | エンドポイント |
| --- | --- | --- | --- | --- |
| `unified`（デフォルト） | `9895` | `/health` | 不要（パース専用）/ 必要（`/geocode`） | `/parse`, `/parse/batch`, `/geocode`, `/batch`, `/reverse`, `/format`, `/health`, `/metrics`, OGC API |
| `nominatim` | `8080` | `/status` | 必要 | `/search`, `/reverse`, `/lookup`, `/status` |
| `photon` | `2322` | `/api?q=berlin` | 必要 | `/api`, `/reverse` |
| `libpostal` | `8081` | `/parse?address=1+main+st` | 不要 | `/parse`, `/expand` |

Nominatim 互換サーバーのインストール例：

```bash
helm install mailwoman-nominatim oci://ghcr.io/mailwoman/charts/mailwoman \
  --version 0.1.0 \
  --set mode=nominatim \
  --set data.enabled=true \
  --set data.existingClaim=mailwoman-gazetteer-ro \
  --set env.MAILWOMAN_CANDIDATE_DB=/data/wof/candidate.db
```

ウェイトのみの libpostal 互換サーバーのインストール例：

```bash
helm install mailwoman-libpostal oci://ghcr.io/mailwoman/charts/mailwoman \
  --version 0.1.0 \
  --set mode=libpostal
```

## イメージバリアント（`slim` と `-distroless`）

- **`slim`（デフォルト）**: `ghcr.io/sister-software/mailwoman:<version>` は Debian の `node` ユーザー（UID `1000`、GID `1000`）で動作します。デフォルトの `podSecurityContext` と一致します。
- **`-distroless`（オプション）**: `ghcr.io/sister-software/mailwoman:<version>-distroless` は `nonroot`（UID `65532`、GID `65532`）で動作します。distroless タグを選択する場合は `podSecurityContext` を上書きしてください。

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

## Artifact Hub と OCI 署名検証

タグ付きチャートリリース（`mailwoman-chart-<version>`）は OCI アーティファクトとして `oci://ghcr.io/mailwoman/charts/mailwoman` に公開され、GitHub Actions OIDC 経由で Sigstore Cosign によりキーレス署名されます。デプロイ前に公開チャートのダイジェストを検証してください。

```bash
cosign verify \
  --certificate-identity-regexp='^https://github\.com/mailwoman/helm-charts/\.github/workflows/release\.yml@refs/tags/mailwoman-chart-.*$' \
  --certificate-oidc-issuer='https://token.actions.githubusercontent.com' \
  ghcr.io/mailwoman/charts/mailwoman:<chart-version>
```

[`artifacthub-repo.yml`](./artifacthub-repo.yml) と [`charts/mailwoman/Chart.yaml`](./charts/mailwoman/Chart.yaml) の Artifact Hub アノテーションにより、本リポジトリは Artifact Hub のインデックス登録および Verified Publisher 所有権検証に対応しています。

## ライセンス

このチャートリポジトリは GNU Affero General Public License v3.0（[`LICENSE`](./LICENSE)）の下でライセンスされています。

Mailwoman 本体は、オープンソース利用向けの `AGPL-3.0-only`、またはプロプライエタリおよびクローズドソース展開向けの Sister Software（`hello@sister.software`）との個別商用ライセンス契約によるデュアルライセンスで提供されます。
