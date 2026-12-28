#!/usr/bin/env bash
set -euo pipefail

CHART_DIR="${1:-charts/mailwoman}"
VALUES_DIR="${2:-tests/values}"

echo "==> Running helm lint --strict on default values"
helm lint --strict "$CHART_DIR"

for vf in "$VALUES_DIR"/*.yaml; do
  name="$(basename "$vf" .yaml)"
  echo "==> Linting and rendering scenario: $name"
  helm lint --strict "$CHART_DIR" -f "$vf"
  rendered="$(helm template "mw-$name" "$CHART_DIR" -f "$vf")"

  case "$name" in
    default)
      grep -q 'image: "ghcr.io/sister-software/mailwoman:14.0.1"' <<<"$rendered"
      grep -q 'containerPort: 9895' <<<"$rendered"
      grep -q 'path: "/health"' <<<"$rendered"
      grep -q 'runAsUser: 1000' <<<"$rendered"
      grep -q 'readOnlyRootFilesystem: true' <<<"$rendered"
      grep -q 'enableServiceLinks: false' <<<"$rendered"
      grep -q 'mountPath: /tmp' <<<"$rendered"
      grep -q 'app.kubernetes.io/component: server' <<<"$rendered"
      grep -q 'app.kubernetes.io/component: test' <<<"$rendered"
      if grep -q 'kind: PersistentVolumeClaim' <<<"$rendered"; then
        echo "FAIL: default values must not create a PersistentVolumeClaim" >&2
        exit 1
      fi
      if grep -q 'MAILWOMAN_CANDIDATE_DB' <<<"$rendered"; then
        echo "FAIL: default values must not emit MAILWOMAN_CANDIDATE_DB" >&2
        exit 1
      fi
      ;;
    pvc-new)
      grep -q 'kind: PersistentVolumeClaim' <<<"$rendered"
      grep -q 'storage: "16Gi"' <<<"$rendered"
      grep -q 'readOnly: true' <<<"$rendered"
      grep -q 'value: "/data/wof/candidate.db"' <<<"$rendered"
      grep -q 'value: "no-share-alike"' <<<"$rendered"
      ;;
    pvc-existing)
      if grep -q 'kind: PersistentVolumeClaim' <<<"$rendered"; then
        echo "FAIL: pvc-existing must not create a new PersistentVolumeClaim" >&2
        exit 1
      fi
      grep -q 'claimName: mailwoman-gazetteer-ro' <<<"$rendered"
      grep -q 'replicas: 3' <<<"$rendered"
      ;;
    airgap)
      grep -q 'image: "registry.internal.example/mailwoman/mailwoman@sha256:ee173e114f94ccbf3b2a5e9f5aea600d1774109e9a545c8d9baed89841b10c3e"' <<<"$rendered"
      grep -q 'kind: NetworkPolicy' <<<"$rendered"
      grep -q 'egress: \[\]' <<<"$rendered"
      grep -q 'name: MAILWOMAN_LICENSE_KEY' <<<"$rendered"
      grep -q 'name: "mailwoman-commercial-license"' <<<"$rendered"
      ;;
    nominatim)
      grep -q 'containerPort: 8080' <<<"$rendered"
      grep -q 'path: "/status"' <<<"$rendered"
      grep -q 'node_modules/@mailwoman/nominatim/out/cli/main.js' <<<"$rendered"
      ;;
    photon)
      grep -q 'containerPort: 2322' <<<"$rendered"
      grep -q 'path: "/api?q=berlin"' <<<"$rendered"
      grep -q 'node_modules/@mailwoman/photon/out/cli/main.js' <<<"$rendered"
      ;;
    libpostal)
      grep -q 'containerPort: 8081' <<<"$rendered"
      grep -q 'path: "/parse?address=1+main+st"' <<<"$rendered"
      grep -q 'node_modules/@mailwoman/libpostal/out/cli/main.js' <<<"$rendered"
      ;;
    distroless)
      grep -q 'image: "ghcr.io/sister-software/mailwoman:14.0.1-distroless"' <<<"$rendered"
      grep -q 'runAsUser: 65532' <<<"$rendered"
      grep -q 'fsGroup: 65532' <<<"$rendered"
      ;;
    full-production)
      grep -q 'kind: Ingress' <<<"$rendered"
      grep -q 'kind: HorizontalPodAutoscaler' <<<"$rendered"
      grep -q 'kind: PodDisruptionBudget' <<<"$rendered"
      grep -q 'kind: NetworkPolicy' <<<"$rendered"
      grep -q 'key: "license-key"' <<<"$rendered"
      if grep -q '^  replicas:' <<<"$rendered"; then
        echo "FAIL: Deployment must omit spec.replicas when autoscaling.enabled is true" >&2
        exit 1
      fi
      ;;
  esac
done

expect_fail() {
  local label="$1"
  shift
  echo "==> Verifying rejection: $label"
  if helm template invalid-test "$CHART_DIR" "$@" >/dev/null 2>&1; then
    echo "FAIL: expected failure for '$label' but template succeeded" >&2
    exit 1
  fi
}

expect_fail "plaintext license.key" --set license.key=mwl1.fake.sig
expect_fail "plaintext MAILWOMAN_LICENSE_KEY in env" --set env.MAILWOMAN_LICENSE_KEY=mwl1.fake.sig
expect_fail "plaintext MAILWOMAN_LICENSE_KEY in extraEnv" --set 'extraEnv[0].name=MAILWOMAN_LICENSE_KEY' --set 'extraEnv[0].value=mwl1.fake.sig'
expect_fail "invalid mode" --set mode=invalid
expect_fail "invalid image.digest" --set image.digest=md5:1234
expect_fail "invalid MAILWOMAN_DATA_POLICY" --set env.MAILWOMAN_DATA_POLICY=bogus-policy
expect_fail "mutually exclusive PDB fields" --set podDisruptionBudget.enabled=true --set podDisruptionBudget.minAvailable=1 --set podDisruptionBudget.maxUnavailable=1
expect_fail "root runAsUser" --set podSecurityContext.runAsUser=0

echo "==> All lint, template, and schema checks passed."
