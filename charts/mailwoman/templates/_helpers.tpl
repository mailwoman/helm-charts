{{/*
Expand the name of the chart.
*/}}
{{- define "mailwoman.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
*/}}
{{- define "mailwoman.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{/*
Create chart name and version as used by the chart label.
*/}}
{{- define "mailwoman.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels.
*/}}
{{- define "mailwoman.labels" -}}
helm.sh/chart: {{ include "mailwoman.chart" . }}
{{ include "mailwoman.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Selector labels for Mailwoman server pods.
*/}}
{{- define "mailwoman.selectorLabels" -}}
app.kubernetes.io/name: {{ include "mailwoman.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/component: server
{{- end }}

{{/*
Create the name of the ServiceAccount to use.
*/}}
{{- define "mailwoman.serviceAccountName" -}}
{{- if .Values.serviceAccount.create }}
{{- default (include "mailwoman.fullname" .) .Values.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.serviceAccount.name }}
{{- end }}
{{- end }}

{{/*
Resolve the container image reference (digest pin overrides tag; tag defaults to Chart.appVersion).
*/}}
{{- define "mailwoman.image" -}}
{{- if .Values.image.digest }}
{{- printf "%s@%s" .Values.image.repository .Values.image.digest }}
{{- else }}
{{- printf "%s:%s" .Values.image.repository (default .Chart.AppVersion .Values.image.tag) }}
{{- end }}
{{- end }}

{{/*
Resolve the Helm test pod image reference (defaults to the Mailwoman image for air-gap compatibility).
*/}}
{{- define "mailwoman.testImage" -}}
{{- if .Values.test.image.repository }}
{{- if .Values.test.image.digest }}
{{- printf "%s@%s" .Values.test.image.repository .Values.test.image.digest }}
{{- else }}
{{- printf "%s:%s" .Values.test.image.repository (default .Chart.AppVersion .Values.test.image.tag) }}
{{- end }}
{{- else }}
{{- include "mailwoman.image" . }}
{{- end }}
{{- end }}

{{/*
Resolve the container listen port for the configured server mode.
*/}}
{{- define "mailwoman.containerPort" -}}
{{- if eq .Values.mode "unified" -}}
9895
{{- else if eq .Values.mode "nominatim" -}}
8080
{{- else if eq .Values.mode "photon" -}}
2322
{{- else if eq .Values.mode "libpostal" -}}
8081
{{- else -}}
{{- fail (printf "unsupported mode %q: expected one of unified, nominatim, photon, libpostal" .Values.mode) -}}
{{- end -}}
{{- end }}

{{/*
Resolve the Service port (defaults to containerPort when service.port is null).
*/}}
{{- define "mailwoman.servicePort" -}}
{{- if .Values.service.port -}}
{{ .Values.service.port }}
{{- else -}}
{{ include "mailwoman.containerPort" . }}
{{- end -}}
{{- end }}

{{/*
Resolve the default HTTP health probe path for the configured server mode.
*/}}
{{- define "mailwoman.probePath" -}}
{{- if eq .Values.mode "unified" -}}
/health
{{- else if eq .Values.mode "nominatim" -}}
/status
{{- else if eq .Values.mode "photon" -}}
/api?q=berlin
{{- else if eq .Values.mode "libpostal" -}}
/parse?address=1+main+st
{{- else -}}
{{- fail (printf "unsupported mode %q" .Values.mode) -}}
{{- end -}}
{{- end }}

{{/*
Resolve the container command for the configured server mode.
Returns empty for `unified` so the container image's default CMD/ENTRYPOINT runs.
*/}}
{{- define "mailwoman.modeCommand" -}}
{{- if .Values.command -}}
{{ toYaml .Values.command }}
{{- else if eq .Values.mode "nominatim" -}}
- node
- node_modules/@mailwoman/nominatim/out/cli/main.js
- serve
{{- else if eq .Values.mode "photon" -}}
- node
- node_modules/@mailwoman/photon/out/cli/main.js
- serve
{{- else if eq .Values.mode "libpostal" -}}
- node
- node_modules/@mailwoman/libpostal/out/cli/main.js
- serve
{{- end -}}
{{- end }}

{{/*
Resolve the gazetteer PersistentVolumeClaim name.
*/}}
{{- define "mailwoman.dataClaimName" -}}
{{- if .Values.data.existingClaim -}}
{{ .Values.data.existingClaim }}
{{- else -}}
{{ printf "%s-data" (include "mailwoman.fullname" .) }}
{{- end -}}
{{- end }}
