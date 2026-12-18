<p align="center">
  <a href="./README.md"><img src="https://img.shields.io/badge/lang-English-334155?style=flat-square" alt="English"></a>
  <a href="./README.de.md"><img src="https://img.shields.io/badge/lang-Deutsch-334155?style=flat-square" alt="Deutsch"></a>
  <a href="./README.es.md"><img src="https://img.shields.io/badge/lang-Espa%C3%B1ol-334155?style=flat-square" alt="Español"></a>
  <a href="./README.fr.md"><img src="https://img.shields.io/badge/lang-Fran%C3%A7ais-334155?style=flat-square" alt="Français"></a>
  <a href="./README.it.md"><img src="https://img.shields.io/badge/lang-Italiano-334155?style=flat-square" alt="Italiano"></a>
  <a href="./README.pt-BR.md"><img src="https://img.shields.io/badge/lang-Portugu%C3%AAs%20(BR)-334155?style=flat-square" alt="Português (Brasil)"></a>
  <a href="./README.ar.md"><img src="https://img.shields.io/badge/lang-%D8%A7%D9%84%D8%B9%D8%B1%D8%A8%D9%8A%D8%A9-1d40bc?style=flat-square" alt="العربية"></a>
  <a href="./README.zh-Hans.md"><img src="https://img.shields.io/badge/lang-%E7%AE%80%E4%BD%93%E4%B8%AD%E6%96%87-334155?style=flat-square" alt="简体中文"></a>
  <a href="./README.zh-Hant.md"><img src="https://img.shields.io/badge/lang-%E7%B9%81%E9%AB%94%E4%B8%AD%E6%96%87-334155?style=flat-square" alt="繁體中文"></a>
  <a href="./README.ja.md"><img src="https://img.shields.io/badge/lang-%E6%97%A5%E6%9C%AC%E8%AA%9E-334155?style=flat-square" alt="日本語"></a>
  <a href="./README.ko.md"><img src="https://img.shields.io/badge/lang-%ED%95%9C%EA%B5%AD%EC%96%B4-334155?style=flat-square" alt="한국어"></a>
</p>

<div dir="rtl">

# مخططات Helm لـ Mailwoman

مستودع مخططات Helm v3 الرسمي لـ [Mailwoman](https://mailwoman.post)، وهو محلّل عناوين بريدية مُعاير ومُرمّز جغرافي وخادم بديل متوافق مع Nominatim وPhoton وlibpostal.

- مصدر المخطط: [`charts/mailwoman/`](./charts/mailwoman/)
- صورة الحاوية: `ghcr.io/sister-software/mailwoman`
- سجل مخططات OCI: `oci://ghcr.io/mailwoman/charts/mailwoman`
- مصدر التطبيق: [github.com/sister-software/mailwoman](https://github.com/sister-software/mailwoman)

## البدء السريع (وضع التحليل فقط افتراضياً)

ثبّت المخطط من GitHub Container Registry (OCI):

```bash
helm install mailwoman oci://ghcr.io/mailwoman/charts/mailwoman \
  --version 0.1.0 \
  --namespace mailwoman \
  --create-namespace \
  --wait
```

تحقق من النشر باستخدام اختبار التشغيل السريع المدمج في Helm (يفحص `GET /health` و`POST /parse` باستخدام `"350 5th Ave, New York, NY 10118"`):

```bash
helm test mailwoman --namespace mailwoman --logs
```

### إعدادات افتراضية لوضع التحليل فقط جاهزة لأسواق السحابة

تُشغّل القيم الافتراضية (`data.enabled: false` و`env.MAILWOMAN_CANDIDATE_DB: ""` و`env.MAILWOMAN_DATA_POLICY: ""`) خدمة Mailwoman في وضع التحليل فقط باستخدام الأوزان المدمجة داخل الصورة. لا يحدث أي تنزيل لمعجم جغرافي بحجم 5 غيغابايت ولا أي اتصال خارجي بالإنترنت عند بدء التشغيل، مما يمكّن أدوات الاعتماد الآلية (GCP `mpdev` وAzure CNAB وAWS EKS) من اجتياز `/health` و`/parse` فوراً.

إلى أن يُربط وحدة تخزين PVC خاصة بالمعجم الجغرافي على المسار `/data`، تُرجع المسارات `/geocode` و`/batch` و`/reverse` رمز HTTP `503`.

تستوفي جميع سياقات الأمان الافتراضية للوحدات والحاويات معيار `restricted` Pod Security Standard في Kubernetes (`runAsNonRoot: true` و`runAsUser: 1000` و`fsGroup: 1000` و`seccompProfile.type: RuntimeDefault` و`readOnlyRootFilesystem: true` و`allowPrivilegeEscalation: false` و`capabilities.drop: ["ALL"]` و`automountServiceAccountToken: false`) مع وحدة `emptyDir` مؤقتة مربوطة على `/tmp`.

## الترميز الجغرافي الكامل باستخدام PVC `/data` للقراءة فقط

يفتح Mailwoman قواعد بيانات SQLite للمعجم الجغرافي بوضع القراءة فقط. جهّز حزمة المعجم الجغرافي مرة واحدة على PersistentVolumeClaim (إما عبر مهمة Job لمرة واحدة تشغّل `node node_modules/mailwoman/out/cli/main.js data pull places` على مسار قابل للكتابة، أو بنسخ ملفات مُجهّزة مسبقاً في بيئة معزولة)، ثم اربط الـ PVC للقراءة فقط في الإنتاج:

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

لعمليات النشر متعددة النسخ على تخزين مشترك (EFS أو NFS أو CephFS)، أنشئ وحدة الـ PVC مع `accessModes: ["ReadOnlyMany"]` (أو `ReadWriteMany` أثناء التهيئة الأولية).

## العناقيد السيادية المعزولة (دون أي خروج شبكي)

للعناقيد التي لا تملك أي وصول صادر إلى الإنترنت:

1. انسخ `ghcr.io/sister-software/mailwoman` إلى سجلك الداخلي وثبّتها عبر بصمة SHA-256 غير القابلة للتغيير (`image.digest`).
2. اربط وحدة PVC للمعجم الجغرافي مُجهّزة مسبقاً للقراءة فقط (`data.enabled: true` و`data.existingClaim`).
3. فعّل `networkPolicy.airGapDenyAllEgress: true` لإرفاق سياسة `NetworkPolicy` تتضمن `policyTypes: [Ingress, Egress]` و`egress: []` لحظر كل حركة المرور الصادرة من وحدات Mailwoman.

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

تستخدم وحدة اختبار التشغيل السريع `helm test` افتراضياً صورة حاوية Mailwoman نفسها، لذا لا تتطلب العناقيد المعزولة أي صورة اختبار ثانوية.

## مفتاح الترخيص التجاري (عبر Kubernetes Secret فقط)

تُحقن مفاتيح الترخيص التجاري (`mwl1.*`) حصراً عبر `secretKeyRef` داخل `MAILWOMAN_LICENSE_KEY`. يرفض مخطط `values.schema.json` مفاتيح الترخيص المكتوبة بنص عادي في `values.yaml` أو `env` أو `extraEnv`.

أنشئ الـ Secret في مساحة أسماء الإصدار:

```bash
kubectl create secret generic mailwoman-license \
  --namespace mailwoman \
  --from-literal=MAILWOMAN_LICENSE_KEY='mwl1.<payload>.<signature>'
```

أشر إلى الـ Secret في ملف القيم الخاص بك:

```yaml
license:
  existingSecret: mailwoman-license
  secretKey: MAILWOMAN_LICENSE_KEY
```

## أوضاع الخوادم البديلة المتوافقة

عيّن `mode` لتشغيل أحد الخوادم البديلة المضمّنة من صورة الحاوية نفسها. يضبط المخطط تلقائياً أمر الحاوية ومنفذ الحاوية والخدمة ومسار فحص HTTP واختبار `helm test` لكل وضع:

| الوضع | المنفذ | مسار الفحص الافتراضي | يتطلب `/data` | نقاط النهاية |
| --- | --- | --- | --- | --- |
| `unified` (افتراضي) | `9895` | `/health` | لا (للتحليل فقط) / نعم (`/geocode`) | `/parse`, `/parse/batch`, `/geocode`, `/batch`, `/reverse`, `/format`, `/health`, `/metrics`, OGC API |
| `nominatim` | `8080` | `/status` | نعم | `/search`, `/reverse`, `/lookup`, `/status` |
| `photon` | `2322` | `/api?q=berlin` | نعم | `/api`, `/reverse` |
| `libpostal` | `8081` | `/parse?address=1+main+st` | لا | `/parse`, `/expand` |

مثال لتثبيت الخادم المتوافق مع Nominatim:

```bash
helm install mailwoman-nominatim oci://ghcr.io/mailwoman/charts/mailwoman \
  --version 0.1.0 \
  --set mode=nominatim \
  --set data.enabled=true \
  --set data.existingClaim=mailwoman-gazetteer-ro \
  --set env.MAILWOMAN_CANDIDATE_DB=/data/wof/candidate.db
```

مثال لتثبيت الخادم المتوافق مع libpostal (الأوزان فقط):

```bash
helm install mailwoman-libpostal oci://ghcr.io/mailwoman/charts/mailwoman \
  --version 0.1.0 \
  --set mode=libpostal
```

## متغيرات الصورة (`slim` مقابل `-distroless`)

- **`slim` (افتراضي)**: تعمل `ghcr.io/sister-software/mailwoman:<version>` كمستخدم Debian `node` (المعرّف UID `1000` وGID `1000`)، وهو ما يطابق `podSecurityContext` الافتراضي.
- **`-distroless` (اختياري)**: تعمل `ghcr.io/sister-software/mailwoman:<version>-distroless` كمستخدم `nonroot` (المعرّف UID `65532` وGID `65532`). تجاوز `podSecurityContext` عند اختيار وسم distroless:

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

## Artifact Hub والتحقق من توقيع OCI

تُنشر إصدارات المخطط الموسومة (`mailwoman-chart-<version>`) كحزم OCI في `oci://ghcr.io/mailwoman/charts/mailwoman` وتُوقّع دون مفاتيح باستخدام Sigstore Cosign عبر GitHub Actions OIDC. تحقق من بصمة أي مخطط منشور قبل النشر:

```bash
cosign verify \
  --certificate-identity-regexp='^https://github\.com/mailwoman/helm-charts/\.github/workflows/release\.yml@refs/tags/mailwoman-chart-.*$' \
  --certificate-oidc-issuer='https://token.actions.githubusercontent.com' \
  ghcr.io/mailwoman/charts/mailwoman:<chart-version>
```

يُهيّئ ملف [`artifacthub-repo.yml`](./artifacthub-repo.yml) وتعليقات Artifact Hub في [`charts/mailwoman/Chart.yaml`](./charts/mailwoman/Chart.yaml) المستودع للفهرسة على Artifact Hub والتحقق من ملكية Verified Publisher.

## الترخيص

يخضع مستودع المخططات هذا لترخيص GNU Affero General Public License v3.0 ([`LICENSE`](./LICENSE)).

أما Mailwoman نفسه فمرخّص بترخيص مزدوج بموجب `AGPL-3.0-only` للاستخدام مفتوح المصدر أو بموجب اتفاقية ترخيص تجاري منفصلة مع Sister Software (`hello@sister.software`) لعمليات النشر المملوكة ومغلقة المصدر.

</div>
