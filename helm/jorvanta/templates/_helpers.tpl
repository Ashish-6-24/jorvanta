{{/*
Expand the name of the chart.
*/}}
{{- define "jorvanta.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Create chart name and version label value.
*/}}
{{- define "jorvanta.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Common chart metadata labels (never inject mutable labels such as helm.sh/chart into selectors).
*/}}
{{- define "jorvanta.labels" -}}
helm.sh/chart: {{ include "jorvanta.chart" . }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/part-of: {{ include "jorvanta.name" . }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end -}}
