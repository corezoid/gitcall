{{- define "common.Name" -}}
{{- printf "%s" .Chart.Name | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/* Define PostgreSQL secret name */}}
{{- define "gitcall.postgresSecretName" -}}
{{ .Release.Name }}-gitcall-{{ .Values.global.db.secret.name }}
{{- end }}

{{/* Define RabbitMQ secret name */}}
{{- define "gitcall.mqSecretName" -}}
{{ .Release.Name }}-gitcall-{{ .Values.global.mq.secret.name }}
{{- end }}

{{/* Define ValKey secret name */}}
{{- define "gitcall.valkeySecretName" -}}
{{ .Release.Name }}-gitcall-{{ .Values.global.valkey.secret.name }}
{{- end }}

{{- define "gitcall.affinity" -}}
{{- if .Values.global.gitcall.affinity -}}
affinity:
{{ .Values.global.gitcall.affinity | toYaml | nindent 8 | trim }}
{{- end -}}
{{- end -}}

{{- define "common.ServiceMonitor.apiVersion" -}}
monitoring.coreos.com/v1
{{- end -}}

{{- define "common.ServiceMonitor.metadata.labes" -}}
simulator.observability/scrape: "true"
{{- end -}}

{{- define "common.imagePullSecrets" -}}
{{- if not (eq .Values.global.repotype "public") }}
imagePullSecrets:
- name: {{ .Values.global.imagePullSecrets.name }}
{{- end }}
{{- end -}}

{{- define "common.spec.strategy.type" -}}
{{ .Values.global.deploymentStrategy.type }}
{{- end -}}

{{- define "common.initContainers.image" -}}
{{ .Values.global.imageInit.repository }}:{{ .Values.global.imageInit.tag }}
{{- end }}

{{- define "common.initWait.image" -}}
{{ .Values.global.imageInit.repository }}:{{ .Values.global.imageInit.tag }}
{{- end -}}

{{- define "gitcall.postgresSecretAnnotations" -}}
{{ if .Values.global.gitcall.secret.postgres.annotations -}}
{{ toYaml .Values.global.gitcall.secret.postgres.annotations }}
{{ end -}}
{{- end }}

{{- /*
docker-guard (KG-740): shared token between GitCall and the docker-guard proxy
in front of the Docker daemon. Used by the docker and gitcall sub-charts.
global.gitcall.docker.guard.token when set; otherwise derived from the
registry password and the namespace (stable across renders, no lookup).
Empty when neither is set.
*/ -}}
{{- define "gitcall.dockerGuard.token" -}}
{{- $g := ((.Values.global.gitcall.docker | default dict).guard | default dict) -}}
{{- $sec := (.Values.global.gitcall.secret | default dict) -}}
{{- if $g.token -}}
{{- if not (regexMatch "^[A-Za-z0-9._~-]{32,}$" $g.token) -}}
{{- fail "global.gitcall.docker.guard.token: use at least 32 characters from [A-Za-z0-9._~-]" -}}
{{- end -}}
{{- $g.token -}}
{{- else if $sec.password -}}
{{- printf "gitcall-docker-guard/%s/%s" .Release.Namespace $sec.password | sha256sum -}}
{{- end -}}
{{- end }}
