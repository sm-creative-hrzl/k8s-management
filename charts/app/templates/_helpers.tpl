{{/*
Expand the name of the chart.
*/}}
{{- define "app.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Create a default fully qualified app name.
For a reusable generic app chart, defaulting to Release.Name keeps resource names
clean (e.g. Deployment/my-api instead of Deployment/my-api-app).
*/}}
{{- define "app.fullname" -}}
{{- if .Values.fullnameOverride -}}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}

{{/*
Create chart name and version as used by the chart label.
*/}}
{{- define "app.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Common labels applied to all resources.
*/}}
{{- define "app.labels" -}}
helm.sh/chart: {{ include "app.chart" . }}
{{ include "app.selectorLabels" . }}
{{- if .Values.image.tag }}
app.kubernetes.io/version: {{ .Values.image.tag | quote }}
{{- else if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- with .Values.commonLabels }}
{{ toYaml . }}
{{- end }}
{{- end -}}

{{/*
Selector labels (immutable after creation).
*/}}
{{- define "app.selectorLabels" -}}
app.kubernetes.io/name: {{ include "app.fullname" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end -}}

{{/*
ServiceAccount name to use.
*/}}
{{- define "app.serviceAccountName" -}}
{{- if .Values.serviceAccount.create -}}
{{- default (include "app.fullname" .) .Values.serviceAccount.name -}}
{{- else -}}
{{- default "default" .Values.serviceAccount.name -}}
{{- end -}}
{{- end -}}

{{/*
Render an image reference from a map {repository, tag, digest} with fallback to root .Values.image.
Usage: {{ include "app.image" (dict "image" .Values.image "root" .) }}
*/}}
{{- define "app.image" -}}
{{- $img := .image | default dict -}}
{{- $rootImg := .root.Values.image -}}
{{- $repo := $img.repository | default $rootImg.repository -}}
{{- if not $repo -}}
{{- fail "image.repository must be set in your app's values.yaml" -}}
{{- end -}}
{{- $tag := $img.tag | default $rootImg.tag -}}
{{- $digest := $img.digest | default $rootImg.digest -}}
{{- if and $tag $digest -}}
{{- printf "%s:%s@%s" $repo $tag $digest -}}
{{- else if $digest -}}
{{- printf "%s@%s" $repo $digest -}}
{{- else if $tag -}}
{{- printf "%s:%s" $repo $tag -}}
{{- else -}}
{{- printf "%s:%s" $repo .root.Chart.AppVersion -}}
{{- end -}}
{{- end -}}

{{/*
Merged imagePullSecrets combining cluster defaults and app-specific secrets.
*/}}
{{- define "app.imagePullSecrets" -}}
{{- $secrets := list -}}
{{- if and .Values.useClusterImagePullSecrets .Values.cluster.registry.imagePullSecrets -}}
  {{- range .Values.cluster.registry.imagePullSecrets -}}
    {{- $secrets = append $secrets . -}}
  {{- end -}}
{{- end -}}
{{- if .Values.imagePullSecrets -}}
  {{- range .Values.imagePullSecrets -}}
    {{- $secrets = append $secrets . -}}
  {{- end -}}
{{- end -}}
{{- if $secrets -}}
imagePullSecrets:
{{- toYaml $secrets | nindent 2 }}
{{- end -}}
{{- end -}}

{{/*
Shared envFrom entries (managed ConfigMap, existing ConfigMaps, existing Secrets/SealedSecrets).
*/}}
{{- define "app.envFrom" -}}
{{- $entries := list -}}
{{- if .Values.config.env -}}
  {{- $entries = append $entries (dict "configMapRef" (dict "name" (printf "%s-env" (include "app.fullname" .)))) -}}
{{- end -}}
{{- range .Values.envFromConfigMaps -}}
  {{- if kindIs "string" . -}}
    {{- $entries = append $entries (dict "configMapRef" (dict "name" .)) -}}
  {{- else -}}
    {{- $ref := dict "name" .name -}}
    {{- if not (kindIs "invalid" .optional) -}}
      {{- $_ := set $ref "optional" .optional -}}
    {{- end -}}
    {{- $entries = append $entries (dict "configMapRef" $ref) -}}
  {{- end -}}
{{- end -}}
{{- range .Values.envFromSecrets -}}
  {{- if kindIs "string" . -}}
    {{- $entries = append $entries (dict "secretRef" (dict "name" .)) -}}
  {{- else -}}
    {{- $ref := dict "name" .name -}}
    {{- if not (kindIs "invalid" .optional) -}}
      {{- $_ := set $ref "optional" .optional -}}
    {{- end -}}
    {{- $entries = append $entries (dict "secretRef" $ref) -}}
  {{- end -}}
{{- end -}}
{{- if $entries -}}
envFrom:
{{- toYaml $entries | nindent 2 }}
{{- end -}}
{{- end -}}

{{/*
Shared env entries combining plain env map, secretEnv refs, extraEnv, and optional override env/extraEnv.
Usage: {{ include "app.env" (dict "root" . "env" .Values.migration.env "extraEnv" .Values.migration.extraEnv) }}
*/}}
{{- define "app.env" -}}
{{- $root := .root -}}
{{- $overrideEnv := .env | default dict -}}
{{- $overrideExtraEnv := .extraEnv | default list -}}
{{- $mergedMap := deepCopy ($root.Values.env | default dict) -}}
{{- if kindIs "map" $overrideEnv -}}
  {{- range $k, $v := $overrideEnv -}}
    {{- $_ := set $mergedMap $k $v -}}
  {{- end -}}
{{- end -}}
{{- $list := list -}}
{{- range $k := (keys $mergedMap | sortAlpha) -}}
  {{- $list = append $list (dict "name" $k "value" (toString (index $mergedMap $k))) -}}
{{- end -}}
{{- range $root.Values.secretEnv -}}
  {{- $keyRef := dict "name" .secretName "key" .key -}}
  {{- if not (kindIs "invalid" .optional) -}}
    {{- $_ := set $keyRef "optional" .optional -}}
  {{- end -}}
  {{- $list = append $list (dict "name" .name "valueFrom" (dict "secretKeyRef" $keyRef)) -}}
{{- end -}}
{{- range $root.Values.extraEnv -}}
  {{- $list = append $list . -}}
{{- end -}}
{{- range $overrideExtraEnv -}}
  {{- $list = append $list . -}}
{{- end -}}
{{- if $list -}}
env:
{{- toYaml $list | nindent 2 }}
{{- end -}}
{{- end -}}

{{/*
Shared volumeMounts for ConfigMap files, Secret volumes, EmptyDirs, optional Persistence PVCs, and extraVolumeMounts.
Usage: {{ include "app.volumeMounts" (dict "root" . "includePersistence" true) }}
*/}}
{{- define "app.volumeMounts" -}}
{{- $root := .root -}}
{{- $includePersistence := .includePersistence -}}
{{- $mounts := list -}}
{{- range $name := (keys ($root.Values.config.files | default dict) | sortAlpha) -}}
  {{- $cfg := index $root.Values.config.files $name -}}
  {{- $m := dict "name" "config-files" "mountPath" $cfg.mountPath "readOnly" true -}}
  {{- if $cfg.subPath -}}
    {{- $_ := set $m "subPath" $cfg.subPath -}}
  {{- else -}}
    {{- $_ := set $m "subPath" $name -}}
  {{- end -}}
  {{- $mounts = append $mounts $m -}}
{{- end -}}
{{- range $root.Values.secretVolumes -}}
  {{- $ro := true -}}
  {{- if not (kindIs "invalid" .readOnly) -}}
    {{- $ro = .readOnly -}}
  {{- end -}}
  {{- $m := dict "name" (printf "secret-%s" .name) "mountPath" .mountPath "readOnly" $ro -}}
  {{- if .subPath -}}
    {{- $_ := set $m "subPath" .subPath -}}
  {{- end -}}
  {{- $mounts = append $mounts $m -}}
{{- end -}}
{{- range $name := (keys ($root.Values.emptyDirs | default dict) | sortAlpha) -}}
  {{- $ed := index $root.Values.emptyDirs $name -}}
  {{- $mounts = append $mounts (dict "name" (printf "emptydir-%s" $name) "mountPath" $ed.mountPath) -}}
{{- end -}}
{{- if $includePersistence -}}
  {{- range $name := (keys ($root.Values.persistence | default dict) | sortAlpha) -}}
    {{- $pvc := index $root.Values.persistence $name -}}
    {{- if $pvc.enabled -}}
      {{- $m := dict "name" (printf "pvc-%s" $name) "mountPath" $pvc.mountPath -}}
      {{- if $pvc.subPath -}}
        {{- $_ := set $m "subPath" $pvc.subPath -}}
      {{- end -}}
      {{- if $pvc.readOnly -}}
        {{- $_ := set $m "readOnly" true -}}
      {{- end -}}
      {{- $mounts = append $mounts $m -}}
    {{- end -}}
  {{- end -}}
{{- end -}}
{{- range $root.Values.extraVolumeMounts -}}
  {{- $mounts = append $mounts . -}}
{{- end -}}
{{- if $mounts -}}
volumeMounts:
{{- toYaml $mounts | nindent 2 }}
{{- end -}}
{{- end -}}

{{/*
Shared volumes matching app.volumeMounts.
Usage: {{ include "app.volumes" (dict "root" . "includePersistence" true) }}
*/}}
{{- define "app.volumes" -}}
{{- $root := .root -}}
{{- $includePersistence := .includePersistence -}}
{{- $fullname := include "app.fullname" $root -}}
{{- $vols := list -}}
{{- if $root.Values.config.files -}}
  {{- $vols = append $vols (dict "name" "config-files" "configMap" (dict "name" (printf "%s-files" $fullname))) -}}
{{- end -}}
{{- range $root.Values.secretVolumes -}}
  {{- $sec := dict "secretName" .secretName -}}
  {{- if not (kindIs "invalid" .optional) -}}
    {{- $_ := set $sec "optional" .optional -}}
  {{- end -}}
  {{- if .defaultMode -}}
    {{- $_ := set $sec "defaultMode" .defaultMode -}}
  {{- end -}}
  {{- if .items -}}
    {{- $_ := set $sec "items" .items -}}
  {{- end -}}
  {{- $vols = append $vols (dict "name" (printf "secret-%s" .name) "secret" $sec) -}}
{{- end -}}
{{- range $name := (keys ($root.Values.emptyDirs | default dict) | sortAlpha) -}}
  {{- $ed := index $root.Values.emptyDirs $name -}}
  {{- $edSpec := dict -}}
  {{- if $ed.medium -}}
    {{- $_ := set $edSpec "medium" $ed.medium -}}
  {{- end -}}
  {{- if $ed.sizeLimit -}}
    {{- $_ := set $edSpec "sizeLimit" $ed.sizeLimit -}}
  {{- end -}}
  {{- $vols = append $vols (dict "name" (printf "emptydir-%s" $name) "emptyDir" $edSpec) -}}
{{- end -}}
{{- if $includePersistence -}}
  {{- range $name := (keys ($root.Values.persistence | default dict) | sortAlpha) -}}
    {{- $pvc := index $root.Values.persistence $name -}}
    {{- if $pvc.enabled -}}
      {{- $claimName := $pvc.existingClaim | default (printf "%s-%s" $fullname $name) -}}
      {{- $vols = append $vols (dict "name" (printf "pvc-%s" $name) "persistentVolumeClaim" (dict "claimName" $claimName)) -}}
    {{- end -}}
  {{- end -}}
{{- end -}}
{{- range $root.Values.extraVolumes -}}
  {{- $vols = append $vols . -}}
{{- end -}}
{{- if $vols -}}
volumes:
{{- toYaml $vols | nindent 2 }}
{{- end -}}
{{- end -}}

{{/*
Render a single probe (startup, liveness, readiness) with automatic httpGet default.
Usage: {{ include "app.probe" (dict "probe" .Values.probes.liveness "defaults" .Values.probes) }}
*/}}
{{- define "app.probe" -}}
{{- $probe := deepCopy (.probe | default dict) -}}
{{- $defaults := .defaults -}}
{{- $enabled := true -}}
{{- if not (kindIs "invalid" $probe.enabled) -}}
  {{- $enabled = $probe.enabled -}}
{{- end -}}
{{- $_ := unset $probe "enabled" -}}
{{- if $enabled -}}
  {{- if not (or $probe.httpGet $probe.exec $probe.tcpSocket $probe.grpc) -}}
    {{- $_ := set $probe "httpGet" (dict "path" ($defaults.path | default "/healthz") "port" ($defaults.port | default "http")) -}}
  {{- end -}}
{{- toYaml $probe -}}
{{- end -}}
{{- end -}}
