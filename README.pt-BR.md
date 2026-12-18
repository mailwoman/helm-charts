<p align="center">
  <a href="./README.md"><img src="https://img.shields.io/badge/lang-English-334155?style=flat-square" alt="English"></a>
  <a href="./README.de.md"><img src="https://img.shields.io/badge/lang-Deutsch-334155?style=flat-square" alt="Deutsch"></a>
  <a href="./README.es.md"><img src="https://img.shields.io/badge/lang-Espa%C3%B1ol-334155?style=flat-square" alt="Español"></a>
  <a href="./README.fr.md"><img src="https://img.shields.io/badge/lang-Fran%C3%A7ais-334155?style=flat-square" alt="Français"></a>
  <a href="./README.it.md"><img src="https://img.shields.io/badge/lang-Italiano-334155?style=flat-square" alt="Italiano"></a>
  <a href="./README.pt-BR.md"><img src="https://img.shields.io/badge/lang-Portugu%C3%AAs%20(BR)-1d40bc?style=flat-square" alt="Português (Brasil)"></a>
  <a href="./README.ar.md"><img src="https://img.shields.io/badge/lang-%D8%A7%D9%84%D8%B9%D8%B1%D8%A8%D9%8A%D8%A9-334155?style=flat-square" alt="العربية"></a>
  <a href="./README.zh-Hans.md"><img src="https://img.shields.io/badge/lang-%E7%AE%80%E4%BD%93%E4%B8%AD%E6%96%87-334155?style=flat-square" alt="简体中文"></a>
  <a href="./README.zh-Hant.md"><img src="https://img.shields.io/badge/lang-%E7%B9%81%E9%AB%94%E4%B8%AD%E6%96%87-334155?style=flat-square" alt="繁體中文"></a>
  <a href="./README.ja.md"><img src="https://img.shields.io/badge/lang-%E6%97%A5%E6%9C%AC%E8%AA%9E-334155?style=flat-square" alt="日本語"></a>
  <a href="./README.ko.md"><img src="https://img.shields.io/badge/lang-%ED%95%9C%EA%B5%AD%EC%96%B4-334155?style=flat-square" alt="한국어"></a>
</p>

# Helm Charts do Mailwoman

Repositório oficial de charts Helm v3 para o [Mailwoman](https://mailwoman.post), um analisador calibrado de endereços postais, geocodificador e servidor drop-in compatível com Nominatim, Photon e libpostal.

- Código-fonte do chart: [`charts/mailwoman/`](./charts/mailwoman/)
- Imagem de contêiner: `ghcr.io/sister-software/mailwoman`
- Registro OCI de charts: `oci://ghcr.io/mailwoman/charts/mailwoman`
- Código-fonte da aplicação: [github.com/sister-software/mailwoman](https://github.com/sister-software/mailwoman)

## Início rápido (padrão somente análise)

Instale o chart a partir do GitHub Container Registry (OCI):

```bash
helm install mailwoman oci://ghcr.io/mailwoman/charts/mailwoman \
  --version 0.1.0 \
  --namespace mailwoman \
  --create-namespace \
  --wait
```

Verifique a implantação com o teste de fumaça integrado do Helm (verifica `GET /health` e `POST /parse` com `"350 5th Ave, New York, NY 10118"`):

```bash
helm test mailwoman --namespace mailwoman --logs
```

### Padrões somente análise prontos para marketplaces de nuvem

Os valores padrão (`data.enabled: false`, `env.MAILWOMAN_CANDIDATE_DB: ""`, `env.MAILWOMAN_DATA_POLICY: ""`) inicializam o Mailwoman no modo somente análise usando os pesos incorporados à imagem. Não ocorre download de gazetteer de 5 GB nem saída para a Internet na inicialização, de modo que os executores automatizados de certificação (GCP `mpdev`, Azure CNAB, AWS EKS) passam em `/health` e `/parse` imediatamente.

Até que um PVC de gazetteer seja montado em `/data`, `/geocode`, `/batch` e `/reverse` retornam HTTP `503`.

Todos os contextos de segurança padrão de pod e contêiner atendem ao Kubernetes `restricted` Pod Security Standard (`runAsNonRoot: true`, `runAsUser: 1000`, `fsGroup: 1000`, `seccompProfile.type: RuntimeDefault`, `readOnlyRootFilesystem: true`, `allowPrivilegeEscalation: false`, `capabilities.drop: ["ALL"]`, `automountServiceAccountToken: false`) com um `emptyDir` efêmero montado em `/tmp`.

## Geocodificação completa com um PVC `/data` somente leitura

O Mailwoman abre seus bancos de dados SQLite de gazetteer em modo somente leitura. Prepare o pacote de gazetteer uma única vez em um PersistentVolumeClaim (seja por meio de um Job único executando `node node_modules/mailwoman/out/cli/main.js data pull places` em uma montagem gravável, ou copiando arquivos previamente preparados em um ambiente isolado) e, em seguida, monte o PVC como somente leitura em produção:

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

Para implantações com múltiplas réplicas em armazenamento compartilhado (EFS, NFS, CephFS), provisione o PVC com `accessModes: ["ReadOnlyMany"]` (ou `ReadWriteMany` durante a carga inicial).

## Clusters soberanos isolados (zero tráfego de saída)

Para clusters sem acesso de saída à Internet:

1. Espelhe `ghcr.io/sister-software/mailwoman` no seu registro interno e fixe-a pelo digest SHA-256 imutável (`image.digest`).
2. Monte um PVC de gazetteer pré-populado em modo somente leitura (`data.enabled: true`, `data.existingClaim`).
3. Ative `networkPolicy.airGapDenyAllEgress: true` para anexar uma `NetworkPolicy` com `policyTypes: [Ingress, Egress]` e `egress: []`, bloqueando todo o tráfego de saída dos pods do Mailwoman.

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

O pod de teste de fumaça do `helm test` usa por padrão a mesma imagem de contêiner do Mailwoman, portanto clusters isolados não precisam de nenhuma imagem de teste secundária.

## Chave de licença comercial (somente via Kubernetes Secret)

Chaves de licença comercial (`mwl1.*`) são injetadas estritamente via `secretKeyRef` em `MAILWOMAN_LICENSE_KEY`. Chaves de licença em texto simples em `values.yaml`, `env` ou `extraEnv` são rejeitadas por `values.schema.json`.

Crie o Secret no namespace da release:

```bash
kubectl create secret generic mailwoman-license \
  --namespace mailwoman \
  --from-literal=MAILWOMAN_LICENSE_KEY='mwl1.<payload>.<signature>'
```

Referencie o Secret no seu arquivo de valores:

```yaml
license:
  existingSecret: mailwoman-license
  secretKey: MAILWOMAN_LICENSE_KEY
```

## Modos de servidor drop-in

Defina `mode` para executar um dos servidores drop-in empacotados a partir da mesma imagem de contêiner. O chart configura automaticamente o comando do contêiner, a porta do contêiner e do Service, o caminho da sonda HTTP e a verificação do `helm test` para cada modo:

| Modo | Porta | Caminho de sonda padrão | Requer `/data` | Endpoints |
| --- | --- | --- | --- | --- |
| `unified` (padrão) | `9895` | `/health` | Não (somente análise) / Sim (`/geocode`) | `/parse`, `/parse/batch`, `/geocode`, `/batch`, `/reverse`, `/format`, `/health`, `/metrics`, OGC API |
| `nominatim` | `8080` | `/status` | Sim | `/search`, `/reverse`, `/lookup`, `/status` |
| `photon` | `2322` | `/api?q=berlin` | Sim | `/api`, `/reverse` |
| `libpostal` | `8081` | `/parse?address=1+main+st` | Não | `/parse`, `/expand` |

Exemplo de instalação do servidor compatível com Nominatim:

```bash
helm install mailwoman-nominatim oci://ghcr.io/mailwoman/charts/mailwoman \
  --version 0.1.0 \
  --set mode=nominatim \
  --set data.enabled=true \
  --set data.existingClaim=mailwoman-gazetteer-ro \
  --set env.MAILWOMAN_CANDIDATE_DB=/data/wof/candidate.db
```

Exemplo de instalação do servidor compatível com libpostal (somente pesos):

```bash
helm install mailwoman-libpostal oci://ghcr.io/mailwoman/charts/mailwoman \
  --version 0.1.0 \
  --set mode=libpostal
```

## Variantes de imagem (`slim` vs `-distroless`)

- **`slim` (padrão)**: `ghcr.io/sister-software/mailwoman:<version>` é executada como o usuário Debian `node` (UID `1000`, GID `1000`). Isso corresponde ao `podSecurityContext` padrão.
- **`-distroless` (opcional)**: `ghcr.io/sister-software/mailwoman:<version>-distroless` é executada como `nonroot` (UID `65532`, GID `65532`). Sobrescreva `podSecurityContext` ao selecionar a tag distroless:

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

## Artifact Hub e verificação de assinatura OCI

Releases com tag do chart (`mailwoman-chart-<version>`) são publicadas como artefatos OCI em `oci://ghcr.io/mailwoman/charts/mailwoman` e assinadas sem chave com Sigstore Cosign via GitHub Actions OIDC. Verifique o digest de um chart publicado antes da implantação:

```bash
cosign verify \
  --certificate-identity-regexp='^https://github\.com/mailwoman/helm-charts/\.github/workflows/release\.yml@refs/tags/mailwoman-chart-.*$' \
  --certificate-oidc-issuer='https://token.actions.githubusercontent.com' \
  ghcr.io/mailwoman/charts/mailwoman:<chart-version>
```

[`artifacthub-repo.yml`](./artifacthub-repo.yml) e as anotações do Artifact Hub em [`charts/mailwoman/Chart.yaml`](./charts/mailwoman/Chart.yaml) preparam o repositório para indexação no Artifact Hub e verificação de propriedade Verified Publisher.

## Licença

Este repositório de charts é licenciado sob a GNU Affero General Public License v3.0 ([`LICENSE`](./LICENSE)).

O Mailwoman em si possui licenciamento duplo sob `AGPL-3.0-only` para uso open-source ou um contrato de licença comercial separado com a Sister Software (`hello@sister.software`) para implantações proprietárias e de código fechado.
