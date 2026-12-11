{{- define "gitcall.name" -}}
{{- .Chart.Name | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "gitcall.fullname" -}}
{{- printf "%s-%s" .Release.Name .Chart.Name | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "gitcall.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "gitcall.selectorLabels" -}}
app.kubernetes.io/name: {{ .Chart.Name | trunc 63 | trimSuffix "-" | quote }}
app.kubernetes.io/instance: {{ .Release.Name | quote }}
{{- end }}

{{- define "gitcall.labels" -}}
app: gitcall
helm.sh/chart: {{ include "gitcall.chart" . | quote }}
{{ include "gitcall.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service | quote }}
{{- end }}
{{- end }}

{{- define "gitcall.config.mq.vhost" -}}
{{- if .Values.global.mq.secret.data.vhost -}}
{{ .Values.global.mq.secret.data.vhost }}
{{- else -}}
{{ .Values.config.mq_vhost }}
{{- end -}}
{{- end -}}

{{- define "gitcall.config.mq.task_vhost" -}}
{{- if .Values.global.gitcall.dunder_mq_vhost -}}
{{ .Values.global.gitcall.dunder_mq_vhost }}
{{- else -}}
{{ .Values.config.mq.task_vhost }}
{{- end -}}
{{- end -}}

{{- define "gitcall.gitcall.imagePullPolicy" -}}
{{- if .Values.global.gitcall.imagePullPolicy -}}
{{ .Values.global.gitcall.imagePullPolicy }}
{{- else if .Values.global.imagePullPolicy -}}
{{ .Values.global.imagePullPolicy }}
{{- else -}}
{{ .Values.image.pullPolicy }}
{{- end -}}
{{- end }}

{{- define "gitcall.gitcall.imageUrl" -}}
{{- /* global.gitcall.image.repository: the full image name (e.g. a release registry); otherwise
       global.imageRegistry/<repotype>/gitcall, where imageRegistry also serves as the build proxy */ -}}
{{- $img := (.Values.global.gitcall.image | default dict) -}}
{{- if $img.repository -}}
{{ $img.repository }}:{{ .Values.global.gitcall.tag | default .Chart.AppVersion }}
{{- else -}}
{{ .Values.global.imageRegistry }}/{{ .Values.global.repotype | default "public" }}/gitcall:{{ .Values.global.gitcall.tag | default .Chart.AppVersion }}
{{- end }}
{{- end }}

{{/*
gitcall.gitcall.livenessEnabled: non-empty when the gitcall container gets a
livenessProbe on /health/liveness (port 8060, the metrics server of
config.tpl.yaml). global.gitcall.livenessProbe.enabled: true / false forces
it; unset ("auto") enables it for GitCall >= 2.11.0 (the endpoint exists
since 2.11.0) and for non-semver tags (dev builds by commit SHA).
*/}}
{{- define "gitcall.gitcall.livenessEnabled" -}}
{{- $lp := (.Values.global.gitcall.livenessProbe | default dict) -}}
{{- if hasKey $lp "enabled" -}}
{{- if $lp.enabled }}true{{ end -}}
{{- else -}}
{{- $tag := toString (.Values.global.gitcall.tag | default .Chart.AppVersion) -}}
{{- if regexMatch "^v?[0-9]+\\.[0-9]+\\.[0-9]+" $tag -}}
{{- if semverCompare ">=2.11.0-0" $tag }}true{{ end -}}
{{- else -}}
true
{{- end -}}
{{- end -}}
{{- end -}}
