{{- /*
docker-guard (KG-740)

Incident 05-06.12.2026: an SSRF in another service of the cluster sent
requests to docker-service:2375 (Docker API, no TLS, no auth). The attacker
created privileged containers with host devices, read the node disk
(/dev/dm-0: kubelet client certificate) and moved on to the Kubernetes API
and the internal network. RUN steps of a user Dockerfile could do the same
through the bridge gateway (172.17.0.1:2375).

Now dockerd listens only on a unix socket in a volume shared with the
docker-guard container (nginx). docker-guard listens on 2375 and passes on
only the calls GitCall makes:
  GET|HEAD /_ping                (no token: API version negotiation, probe)
  GET      /version
  POST     /build                (classic builder; no host network, remote
                                  context, BuildKit, cgroup parent, outputs)
  POST     /images/<name>/push
  DELETE   /images/<name>
Everything else (containers, exec, images/create, volumes, networks, swarm,
plugins, session/grpc) gets 403. With a token, every call except _ping must
carry X-Gitcall-Docker-Token (GitCall >= 2.12.0 sends it).
*/ -}}

{{- define "docker.guard" -}}
{{- (.Values.global.gitcall.docker | default dict).guard | default dict | toYaml -}}
{{- end }}

{{- define "docker.guard.enabled" -}}
{{- $g := include "docker.guard" . | fromYaml -}}
{{- if (hasKey $g "enabled" | ternary $g.enabled true) }}true{{ end -}}
{{- end }}

{{- /* Require the token: guard.requireToken when set; otherwise when the
GitCall tag is a release >= 2.12.0 (or empty = the chart's GitCall 2.12.0). */ -}}
{{- define "docker.guard.requireToken" -}}
{{- $g := include "docker.guard" . | fromYaml -}}
{{- $tok := include "gitcall.dockerGuard.token" . -}}
{{- if $tok -}}
{{- if hasKey $g "requireToken" -}}
{{- if $g.requireToken }}true{{ end -}}
{{- else -}}
{{- $tag := (.Values.global.gitcall.tag | default "2.12.0") | toString | trimPrefix "v" -}}
{{- if regexMatch "^[0-9]+\\.[0-9]+\\.[0-9]+$" $tag -}}
{{- if semverCompare ">=2.12.0" $tag }}true{{ end -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- end }}

{{- define "docker.guard.socketDir" -}}/run/docker-guard{{- end }}

{{- define "docker.podSpec" -}}
{{- $g := include "docker.guard" . | fromYaml -}}
{{- $guard := include "docker.guard.enabled" . -}}
terminationGracePeriodSeconds: 40
{{- if not (eq .Values.global.repotype "public") }}
imagePullSecrets:
  - name: {{ .Values.global.imagePullSecrets.name }}
{{- end }}
containers:
  - name: {{ .Chart.Name }}
    image: {{ .Values.image.repository }}:{{ .Values.image.tag | default .Chart.AppVersion }}
    imagePullPolicy: {{ include "gitcall.docker.imagePullPolicy" . }}
    {{- if $guard }}
    # The daemon listens only on the unix socket shared with docker-guard.
    args:
      - dockerd
      - --host=unix://{{ include "docker.guard.socketDir" . }}/docker.sock
      - --group={{ $g.runAsGroup | default 101 }}
    {{- end }}
    ports:
      {{- if not $guard }}
      - name: docker
        containerPort: 2375
        protocol: TCP
      {{- end }}
      {{- if and .Values.global.serviceMonitor .Values.global.serviceMonitor.enabled }}
      - name: monitoring
        containerPort: 9323
        protocol: TCP
      {{- end }}
    env:
      - name: DOCKER_TLS_CERTDIR # make daemon use insecure connection
        value: ""
      {{- if $guard }}
      # docker CLI inside this container (kubectl exec ... docker ps)
      - name: DOCKER_HOST
        value: unix://{{ include "docker.guard.socketDir" . }}/docker.sock
      {{- end }}
      {{- if and (hasKey .Values.global "gitcall") (hasKey .Values.global.gitcall "podGlobalProxy") }}
      - name: HTTPS_PROXY
        value: {{ .Values.global.gitcall.podGlobalProxy.https | quote }}
      - name: HTTP_PROXY
        value: {{ .Values.global.gitcall.podGlobalProxy.http | quote }}
      - name: NO_PROXY
        value: {{ .Values.global.gitcall.podGlobalProxy.noproxy | quote }}
      {{- end }}
    resources:
      {{- toYaml .Values.resources | nindent 6 }}
    securityContext:
      privileged: true
    volumeMounts:
      - name: config
        mountPath: /etc/docker/daemon.json
        subPath: config
      - name: data
        mountPath: /var/lib/docker/
      {{- if $guard }}
      - name: docker-sock
        mountPath: {{ include "docker.guard.socketDir" . }}
      {{- end }}
  {{- if $guard }}
  - name: docker-guard
    image: {{ ($g.image | default dict).repository | default "hub.corezoid.com/hub.docker.com/nginxinc/nginx-unprivileged" }}:{{ ($g.image | default dict).tag | default "1.29-alpine" }}
    imagePullPolicy: {{ include "gitcall.docker.imagePullPolicy" . }}
    ports:
      - name: docker
        containerPort: 2375
        protocol: TCP
    readinessProbe:
      httpGet:
        path: /_ping
        port: docker
      initialDelaySeconds: 3
      periodSeconds: 10
      failureThreshold: 3
    resources:
      {{- toYaml ($g.resources | default (dict "requests" (dict "cpu" "10m" "memory" "16Mi") "limits" (dict "memory" "128Mi"))) | nindent 6 }}
    securityContext:
      runAsNonRoot: true
      runAsUser: {{ $g.runAsUser | default 101 }}
      runAsGroup: {{ $g.runAsGroup | default 101 }}
      allowPrivilegeEscalation: false
      readOnlyRootFilesystem: true
      capabilities:
        drop: ["ALL"]
    volumeMounts:
      - name: guard-config
        mountPath: /etc/nginx/conf.d
        readOnly: true
      - name: guard-tmp
        mountPath: /tmp
      - name: docker-sock
        mountPath: {{ include "docker.guard.socketDir" . }}
  {{- end }}
volumes:
  - name: config
    configMap:
      name: {{ include "common.Name" . }}-configmap
  - name: data
    emptyDir: { }
  {{- if $guard }}
  - name: docker-sock
    emptyDir: { }
  - name: guard-tmp
    emptyDir: { }
  - name: guard-config
    secret:
      secretName: {{ include "common.Name" . }}-guard
  {{- end }}
{{- end }}
