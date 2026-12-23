# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## Chart 0.3.26 [GitCall 2.12.4] - 2026-12-23

### Added
- GitCall 2.12.4: the code of a **Rattle (alpha)** node can hold proof files
  besides `usercode.rt`. Until now these files needed a Git repository. A line
  `// gitcall:file proofs/Lib.antt` starts a file. The folders are `proofs/`,
  `specs/` and `lemmas/`. See the
  [documentation](https://github.com/corezoid/corezoid-doc/tree/main/gitcall-rattle#several-files-code-and-proofs).
- The tabs for these files are in the Corezoid web interface, not in this chart.
  With an earlier interface, write the lines in the code editor.

There is no change for other languages, in the values, the database or the
Rattle build image. Code with no such lines builds as before.

## Chart 0.3.25 [GitCall 2.12.3] - 2026-12-22

### Changed
- GitCall 2.12.3: a build of **Rattle (alpha)** code now checks the proofs of
  the whole program. A false contract fails the build. Code with no contracts
  needs no change. The line `// gitcall: unproved` in `usercode.rt` builds
  without proofs, as GitCall 2.12.2 did.
- The Rattle build image is now
  `hub.corezoid.com/public/rattle-toolchain:0.2.0-3237c149`. If you set
  `global.gitcall.rattle_build_image`, copy the new image to your mirror and
  change the tag: GitCall 2.12.3 can't build with the image `0.1.0-3237c149`.
- The new image takes 3.3 GB on the disk of the amd64 docker daemon (0.65 GB to
  download). One Rattle build uses up to 2 GiB of memory.

## Chart 0.3.24 [GitCall 2.12.2] - 2026-12-20

### Added
- GitCall 2.12.2: new language **Rattle (alpha)**. Rattle is an experimental
  language; use it for experiments, not for production processes.
- `global.gitcall.rattle_build_image`: full reference of the Rattle build
  image. Empty by default: GitCall pulls
  `hub.corezoid.com/public/rattle-toolchain`. A cluster that pulls images
  from a mirror must copy this image to the mirror and set the value.
  Rattle builds and services need `amd64` nodes: a docker daemon in
  `global.gitcall.docker.archs.amd64` (or the default daemon on amd64) and
  amd64 nodes for the usercode pods.

### Security
- GitCall 2.12.2 is built with Go 1.26.12 and `golang.org/x/net` 0.64.0.

## Chart 0.3.23 [GitCall 2.12.1] - 2026-12-11

### Fixed
- registry sub-chart 0.2.3: `checksum/secret` is computed from the inputs
  (username, password, storage keys), not from the rendered secret. The
  `htpasswd` value has a random salt, so every render changed the checksum
  and restarted the registry pods. The registry now restarts only when the
  credentials change. The first upgrade to 0.3.23 restarts it once.
- `Chart.yaml`: registry dependency version matches the sub-chart.

## Chart 0.3.22 [GitCall 2.12.1] - 2026-12-11

### Security
- docker sub-chart 0.1.7: stricter validation of `/build` query parameters.
- Comments and changelog cleaned up.

## Chart 0.3.21 [GitCall 2.12.1] - 2026-12-10

### Reliability — liveness probe and usercode cold start
- **livenessProbe** of the gitcall container on `/health/liveness`
  (port 8060), gitcall sub-chart 0.3.13. GitCall answers 503 when a RabbitMQ
  connection is down for 30 s or, since 2.12.1, when the consumer of a
  control queue (`gitcall-v2-*`) is lost or stuck for 90 s; k8s then restarts
  the pod.
- `global.gitcall.livenessProbe.enabled` unset = auto: on for GitCall
  >= 2.11.0 and for non-semver (dev) tags, off for older tags (no endpoint).
  `true`/`false` forces it. Timings: `initialDelaySeconds` 60,
  `periodSeconds` 30, `timeoutSeconds` 5, `failureThreshold` 4.
- New optional value `global.gitcall.config.usercode.startup_timeout_msec`
  (rendered into `usercode.startup_timeout_msec`, GitCall >= 2.12.1).

## Chart 0.3.20 [GitCall 2.12.0] - 2026-12-08

### Security — usercode ingress and RBAC
Usercode pods run customer code; only GitCall must call them.

- **New NetworkPolicy `<release>-usercode-ingress`** (gitcall sub-chart 0.3.12).
  It selects `tier: gitcall-usercode` and admits ingress only from the GitCall
  pods of this release (selector labels `app.kubernetes.io/name: gitcall`,
  `app.kubernetes.io/instance: <release>`). Egress is not changed: the
  per-service policies of GitCall 2.12.0 still control it.
- On by default: `global.gitcall.usercodeIngress.enabled: true`. Add other
  peers (for example a monitoring namespace) in
  `global.gitcall.usercodeIngress.extraFrom`.
- Recommended for every install: `global.gitcall.rbac.namespaced: true`. GitCall then
  gets a Role in its own namespace instead of a ClusterRole for all namespaces.
- The policy needs a CNI that enforces NetworkPolicy (VPC CNI with network
  policy on, Calico, Cilium). Flannel alone ignores it.

## Chart 0.3.19 [GitCall 2.12.0] - 2026-12-08

### Security — docker-guard
The Docker API is now behind an allowlist proxy.

- **dockerd listens only on a unix socket** (`docker` sub-chart 0.1.6). No TCP
  port on the daemon container.
- **docker-guard sidecar** (nginx-unprivileged, non-root, read-only root FS,
  no capabilities) listens on 2375 and passes on only the calls GitCall makes:
  `GET|HEAD /_ping`, `GET /version`, `POST /build`, `POST /images/<name>/push`,
  `DELETE /images/<name>`. Everything else returns 403: containers (create,
  start, exec, logs, archive), `images/create`, `images/load`, volumes,
  networks, swarm, plugins, `session`/`grpc` (BuildKit).
  - `POST /build`: denied with `networkmode` other than default, `remote`,
    `version=2`, `session`, `outputs`, `cgroupparent`, `isolation`, encoded
    or repeated query keys, and a body other than a tar (the daemon also reads
    form values from a urlencoded body).
  - Form bodies (urlencoded, multipart) are denied on every endpoint.
  - Encoded or non-canonical paths (`%`, `..`, `//`) return 400.
  - Sources in `denySources` (default `172.17.0.0/16`, the daemon bridge)
    get 403.
  - Access log on stdout: time, source, method, path (no query), status.
- **Token**: with `requireToken`, every call except `_ping` needs header
  `X-Gitcall-Docker-Token`. The chart puts the same token in the guard and in
  the GitCall config (`docker.service.*.auth_token`, GitCall >= 2.12.0).
  Token: `global.gitcall.docker.guard.token`, or by default sha256 of the
  namespace and `global.gitcall.secret.password`. `requireToken` default:
  true when `global.gitcall.tag` is empty or a release >= 2.12.0.
- Values: `global.gitcall.docker.guard.{enabled,token,requireToken,denySources,image,resources}`.
- GitCall sub-chart 0.3.11, appVersion 2.12.0.

**Upgrade notes**
- Upgrade GitCall to 2.12.0 together with this chart. With an older GitCall
  tag the token is not required (builds keep working) but the allowlist is on.
- The image `nginxinc/nginx-unprivileged:1.29-alpine` must be pullable
  (default through `hub.corezoid.com/hub.docker.com`). Air-gapped installs:
  set `global.gitcall.docker.guard.image`.
- `kubectl exec` into the daemon container: `docker` CLI works
  (`DOCKER_HOST` points to the socket).

## Chart 0.3.18 [GitCall 2.11.3] - 2026-12-08

### Security
Network isolation of usercode egress and of the Docker daemon.

- **NetworkPolicy for the Docker daemon pods** (`docker` sub-chart 0.1.5, on by
  default: `global.gitcall.docker.networkPolicy.enabled`).
  - Ingress: the GitCall pods of the release (`app.kubernetes.io/name=gitcall`,
    `app.kubernetes.io/instance=<release>`) on 2375; metrics 9323 when
    `global.serviceMonitor.enabled`.
  - Egress: DNS (kube-dns or `dnsCidrs`), the in-namespace registry on 5000,
    the internet without `internetExcept` (default: RFC 1918, `100.64.0.0/10`,
    `169.254.0.0/16`), plus `extraEgress` rules.
  - This also covers builds from a user Dockerfile: their `RUN` steps run
    inside dind and leave the pod with the docker pod IP.
- **Guard for the legacy usercode policy** (`gitcall` sub-chart 0.3.10): with
  `global.gitcall.networkPolicy.enabled: true`, a `0.0.0.0/0` rule without
  `10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16` and `169.254.0.0/16` (or
  `169.254.169.254/32`) in `except` fails the render.

**Upgrade notes**
1. A build that needs a private address (corporate proxy, private registry
   mirror, internal git) needs an `extraEgress` rule. Builds that use only
   public addresses (`hub.corezoid.com`, public registries) need nothing.
2. Any other component that calls the Docker API directly must carry the labels
   `app.kubernetes.io/name=gitcall` and `app.kubernetes.io/instance=<release>`, or the
   call is dropped.
3. The CNI must enforce NetworkPolicy (AWS VPC CNI: `enableNetworkPolicy=true`).

### Helm changes
- Sub-charts: docker 0.1.5, gitcall 0.3.10.

## Chart 0.3.17 [GitCall 2.11.3] - 2026-11-27

### Fixed
- `task_amqp` takes host, port, username and password from the RabbitMQ Secret (env) like
  `amqp.connections`, instead of values literals: the password is no longer in the ConfigMap, and
  with `global.mq.secret.create: false` the connection got no password and timed out. Same data for
  installs where the chart creates the Secret from the same values.

## Chart 0.3.16 [GitCall 2.11.3] - 2026-11-27

### Fixed
- The GitCall container gets the PostgreSQL environment also with `global.db.secret.create: false`
  (a Secret of the same name made outside); before, it got none and failed with an empty DSN.

### Added
- `global.db.tls.enabled`: `postgres.ssl.enabled` in the GitCall config (sslmode=require), e.g. RDS.

Default rendering unchanged.

## Chart 0.3.15 [GitCall 2.11.3] - 2026-11-27

### Added
- `global.gitcall.image.repository`: the full GitCall image name (e.g. a release registry), with
  `global.gitcall.tag`. Unset: `global.imageRegistry/<repotype>/gitcall` as before (imageRegistry is
  also the build proxy of usercode base images, so it cannot simply be pointed elsewhere).

## Chart 0.3.14 [GitCall 2.11.3] - 2026-11-27

### Fixed
- `global.db.secret.create`, `global.mq.secret.create`, `global.valkey.secret.create` are honoured:
  with `false` the chart no longer renders those Secrets (it did regardless, so passwords had to be in
  the values and an existing Secret of the same name blocked the install). Default true: unchanged.

## Chart 0.3.13 [GitCall 2.11.3] - 2026-11-27

### Added
- `global.mq.tls.enabled` (and `insecure_skip_verify`): `ssl` block for both RabbitMQ connections
  (task_amqp and amqp.connections), for amqps brokers such as Amazon MQ on 5671. Needs GitCall
  with gitcall!473 (develop 6b5b0e4d+).
- `global.gitcall.rbac.namespaced`: Role and RoleBinding in the release namespace instead of a
  ClusterRole. GitCall works in `k8s.single_namespace` and only touches namespaced resources there;
  the cluster-scoped `namespaces` rule is left out.

Both default off: rendering unchanged.

## Chart 0.3.12 [GitCall 2.11.3] - 2026-08-29
### Security
- `config.tpl.yaml` now renders `global.gitcall.config.usercode.network_policy`
  into the gitcall config. Without this the app could not be given an
  `egress_allow` list at all: the block was silently dropped, so every
  environment fell back to DNS-only egress and any destination usercode
  legitimately needed was
  unreachable. Omitting the block still means secure-by-default in the app.
- Requires GitCall >= 2.11.3 for selector-based (`namespace_selector` /
  `pod_selector`) allow-list entries.

### Helm changes
- Applications versions:
    - gitcall - 2.11.3


## Chart 0.3.11 [GitCall 2.11.2] - 2026-08-29
### Security — usercode egress isolation
 GitCall 2.11.2 applies its own **per-service** egress
NetworkPolicy to every usercode pod (DNS-only by default, locked to kube-dns).
Two chart changes are required for that to work:

- **RBAC**: added `networking.k8s.io/networkpolicies` (get, list, create, update,
  patch, delete) to `gitcall-clusterrole-*`. The runtime is **fail-closed** — without
  these verbs the policy cannot be applied and `run` refuses to deploy the usercode
  pod at all, so this must ship together with the app upgrade.
- **`global.gitcall.networkPolicy` disabled by default** (`enabled: false`,
  `egress: []`). It previously rendered a namespace-wide policy allowing egress to
  `0.0.0.0/0` for `tier=gitcall-usercode` pods. NetworkPolicies are **additive**, so
  leaving it enabled unions with the per-service policy and silently cancels the
  isolation, restoring arbitrary internet egress from user code.

**Upgrade notes**
1. Upgrade the chart together with GitCall >= 2.11.2 (do not enable the old policy).
2. Ensure no other NetworkPolicy selects `tier=gitcall-usercode` pods in the usercode
   namespace.
3. The CNI must enforce NetworkPolicy (Calico, Cilium, AWS VPC CNI with the network
   policy agent). The API server accepts policies on any CNI, but a non-enforcing one
   ignores them silently. Verify after rollout: egress from a usercode pod to a
   non-allow-listed address must time out.
4. Permitted destinations are configured in the gitcall app config
   (`usercode.network_policy.egress_allow: [{cidr, ports}]`), not in this chart.

### Helm changes
- Applications versions:
    - gitcall - 2.11.2


## Chart 0.3.10 [GitCall 2.9.1] - 2025-10-07
### Helm changes
- Applications versions:
    - gitcall - 2.9.1


## Chart 0.3.9 [GitCall 2.9.0] - 2025-03-24
### Helm changes
- Applications versions:
    - gitcall - 2.9.0
    - docker - 28-dind
    - valkey - 8
- Update values.yaml file - change alpine version and enable dashboards creation.


## Chart 0.3.8 [GitCall 2.9.0] - 2025-03-11
### Helm changes
- Applications versions:
    - gitcall - 2.9.0
    - docker - 28-dind
    - valkey - 8
- Add `anotherDefaultAddressPools` parameter
- Add `podGlobalProxy` parameters for Proxy
- Update `docker` to `28-dind`
- Added ESM support for Node.js projects
- Upgraded to Go `1.24`
- Added support for `EXTERNAL_SECRET_PROVIDER` to load secrets from AWS
- Updated all language versions in runners
- Added support for env_vars (will be available after improvements in Corezoid)
- Added build/task timeout management (will be available after improvements in Corezoid)


## Chart 0.3.7 [GitCall 2.8.2] - 2024-12-09
### Helm changes
- Applications versions:
    - gitcall - 2.8.2
- Fix for `HPA` gitcall
- Update `valkey` up to `8 version`.
- Refactor for initWait containers for `PostgreSQL`, `RabbitMQ` and `ValKey`


## Chart 0.3.6 [GitCall 2.8.2] - 2024-10-29
### Helm changes
- Applications versions:
    - gitcall - 2.8.2
- Add `affinity` and `tolerations` for usercode pods.
- Migrate config fot gitcall application form `json` to `yaml`.
- Add support for `arm64` and `amd64` nodes.
- Fix dashboard for work with headless-service monitoring.


## Chart 0.3.5 [GitCall 2.7.6] - 2024-09-03
### Helm changes
- Applications versions:
    - gitcall - 2.7.6
- Add `headless-service` to gitcall application for monitoring
- Change `PodMonitor` to `ServiceMonitor`


## Chart 0.3.4 [GitCall 2.7.6] - 2024-08-21
### Helm changes
- Applications versions:
    - gitcall - 2.7.6
- Move `storage` parameters from registry sub-chart to values file
- Added usercode_idle_timeout_msec, added patch to rbac, fix filesystem


## Chart 0.3.3 [GitCall 2.7.4] - 2024-08-12
### Helm changes
- Update `values.yaml` file example
- Update `valkey` iamge registry to `docker.io/valkey`
- Update `valkey` image tag to `7.2.-alpine`
- Remove registry domain and switch to registry `service` and `NodePort`.
- Switch `registry-service.{{ .Release.Namespace }}.svc.cluster.local` to get image registry


## Chart 0.3.0 [GitCall 2.7.2] - 2024-08-06
### Helm changes
The following features have been added:
- Kubernetes NetworkPolicy (to Helm).
- ARM64 support.
- Affinity and tolerations inheritance for usercode pods.
- Prometheus metrics and gitcall dashboards.
- The ability to use a custom Dockerfile for usercode build (details: custom Dockerfile).
- The ability to use a custom path for specifying the root directory in git repo projects.
- Support for migrating a database to the gitcall application (the dedicated pod was removed).
- The following RBAC entities for gitcall (replacing the removed pimp) were added to Helm: Role, ServiceAccount, and RoleBind for access to kubeapi.
- JSONRPC-2.0/HTTP support for sending requests from gitcall to usercode. New builds will include usercode with the new protocol, while old builds will continue using JSONRPC-1.0/TCP.
- The valkey - to Helm for synchronization of states between gitcall app instances (Pub/Sub).
- The ability to return a verbose error for usercode launch failures (the usercode error is displayed, and the pod restarts).
- Correct error returns for timeout (task) and shutdown (service).

Version Upgrades
- docker:dind 23-dind -> 27-dind
- alpine 3.17 -> 3.20
- golang 1.20 -> 1.22
- k8s.io/api v0.18.0 -> v0.30.3
- go-docker v1.0.1 -> v27.1.1
- clojure:  temurin-20-lein-alpine -> temurin-22-lein-bookworm-slim
- golang: 1.20-alpine3.17 -> 1.22-alpine3.20
- java: openjdk:19-jdk-alpine3.15 -> amazoncorretto:22-alpine
- node: node:18.16-alpine3.17-> node:20-alpine
- php:  php:8.1-alpine3.17 -> php:8.3-alpine
- python: python:3.11-alpine3.17 -> python:3.12-alpine
- lisp: albertoeafworks/roswell:latest -> fukamachi/sbcl:2.4.5
- prolog: swipl:9.1.8 -> swipl:9.2.5

Improvements
- The pimp functionality for working with kubeapi has been moved to gitcall.
- The dundergitcall functionality for working with rabbitmq (tasks) has been moved to gitcall.
- The logrus logging module has been updated and replaced by slog.
- The module for working with the database has been updated, the sqlx has been added.
- The module for working with the rabbitmq has been updated, transitioned to the github.com/rabbitmq/amqp091-go site.
- All the unit and functional tests have been updated, and the tests for all the examples from https://github.com/corezoid/gitcall-examples have been added.
- The CI has been updated.
- All 8 Dockerfile/code runners have been updated to support the JSONRPC-2.0/HTTP protocol. Now, all the runners are included in the gitcall project instead of separate repos
- The user-build.sh script has been updated to support any command syntax: previously the commands containing quotation marks were not supported.

Config Changes
- The following config parameters have been added:
- A new parameter for connecting to postgres.
- The new dundergitcall.usercode.image_proxy parameter (proxy for downloading images; when not specified, images are downloaded directly from hub.docker.com).
- The new dundergitcall.usercode.idle_timeout parameter (interval in seconds after which the usercode pod will be stopped if it has no new tasks).
- The new log_level parameter.
- The new "metrics": { "listen_port": 8060 } parameter for metrics collection.
- Users must add the new dundergitcall.k8s section. This section was included in the pimp, and due to the transition of pimp functionality to gitcall, it must now be added to the gitcall config.
- The following config parameters have been removed:
```
db
servicespimp
connect_api
authz 
authn
sentry
gopsagent 
amqp.statusupdate_consumer 
dundergitcall.status_update
statuscleaner 
servicestopper 
dundergitcall.global_policy.dundergitcall_enabled 
dundergitcall.global_policy.dundergitcall_limit_cpu_milli_cores
dundergitcall.global_policy.dundergitcall_limit_memory_mb
dundergitcall.global_policy.dundergitcall_max_replicas
dundergitcall.global_policy.dundergitcall_min_replicas
dundergitcall.global_policy.dundergitcall_request_cpu_milli_cores
dundergitcall.global_policy.dundergitcall_request_memory_mb
dundergitcall.global_policy.usercode_wait_timeout_msec
```

Removals
The following components and features have been removed:

- For JS usercode images, the following preinstalled dependencies: crypto-js@4.1.1, dateutils@0.5.1, moment-timezone@0.5.41, moment@2.29.4, and axios@1.3.4. Users can install these dependencies using the Build command: npm i crypto-js@4.1.1 dateutils@0.5.1.
- The cz-tools/authz/authn/connect API.
- The helm gitcall-db-migrate.
- The helm pimp.


## Chart 0.2.2 [GitCall 2.6.0] - 2023-04-05
### Helm changes
- Add `PodMonitor` for `gitcall` application


## Chart 0.2.1 [GitCall 2.5.0] - 2023-03-29
### Helm changes
- New Chart version
- Fix service names in apps


## Chart 0.2.0 [GitCall 2.4.0] - 2023-03-23
### Helm changes
- New Chart version
