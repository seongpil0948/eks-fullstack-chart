{{/*
Expand the name of the chart.
*/}}
{{- define "demo-k8s-chart.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
We truncate at 63 chars because some Kubernetes name fields are limited to this (by the DNS naming spec).
If release name contains chart name it will be used as a full name.
*/}}
{{- define "demo-k8s-chart.fullname" -}}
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
{{- define "demo-k8s-chart.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels
*/}}
{{- define "demo-k8s-chart.labels" -}}
helm.sh/chart: {{ include "demo-k8s-chart.chart" . }}
{{ include "demo-k8s-chart.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Selector labels
*/}}
{{- define "demo-k8s-chart.selectorLabels" -}}
app.kubernetes.io/name: {{ include "demo-k8s-chart.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Create the name of the service account to use
*/}}
{{- define "demo-k8s-chart.serviceAccountName" -}}
{{- if .Values.serviceAccount.create }}
{{- default (include "demo-k8s-chart.fullname" .) .Values.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.serviceAccount.name }}
{{- end }}
{{- end }}

{{/* ==========================================================================
    Multi-Component Helpers (Backend + Frontend)
    ========================================================================== */}}

{{/*
Backend fullname
*/}}
{{- define "demo-k8s-chart.backend.fullname" -}}
{{- printf "%s-backend" (include "demo-k8s-chart.fullname" .) | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Frontend fullname
*/}}
{{- define "demo-k8s-chart.frontend.fullname" -}}
{{- printf "%s-frontend" (include "demo-k8s-chart.fullname" .) | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Backend labels
*/}}
{{- define "demo-k8s-chart.backend.labels" -}}
helm.sh/chart: {{ include "demo-k8s-chart.chart" . }}
{{ include "demo-k8s-chart.backend.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Frontend labels
*/}}
{{- define "demo-k8s-chart.frontend.labels" -}}
helm.sh/chart: {{ include "demo-k8s-chart.chart" . }}
{{ include "demo-k8s-chart.frontend.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Backend selector labels
*/}}
{{- define "demo-k8s-chart.backend.selectorLabels" -}}
app.kubernetes.io/name: {{ include "demo-k8s-chart.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/component: backend
{{- end }}

{{/*
Frontend selector labels
*/}}
{{- define "demo-k8s-chart.frontend.selectorLabels" -}}
app.kubernetes.io/name: {{ include "demo-k8s-chart.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/component: frontend
{{- end }}

{{/*
Backend image with registry

Image Updater가 .argocd-source-*.yaml에 전체 ECR URL을 설정:
  backend.image.repository: "725129...ecr.../apps/demo/k8s-backend-dev"
  backend.image.tag: "abc1234"

이 헬퍼는 ECR URL 포함 여부를 감지하여:
  - ECR URL 있음 → 그대로 사용 (Image Updater 경로)
  - ECR URL 없음 → global.imageRegistry + repository 조합 (로컬 개발용)
*/}}
{{- define "demo-k8s-chart.backend.image" -}}
{{- $repository := .Values.backend.image.repository -}}
{{- $tag := .Values.backend.image.tag | default .Chart.AppVersion -}}
{{- /* Image Updater가 전체 ECR URL을 설정한 경우 */ -}}
{{- if contains ".ecr." $repository -}}
{{- printf "%s:%s" $repository $tag -}}
{{- else -}}
{{- /* 로컬 개발 또는 기본값 사용 시 registry 추가 */ -}}
{{- $registry := .Values.global.imageRegistry -}}
{{- printf "%s/%s:%s" $registry $repository $tag -}}
{{- end -}}
{{- end }}

{{/*
Frontend image with registry

Image Updater가 .argocd-source-*.yaml에 전체 ECR URL을 설정:
  frontend.image.repository: "725129...ecr.../apps/demo/k8s-frontend-dev"
  frontend.image.tag: "abc1234"

이 헬퍼는 ECR URL 포함 여부를 감지하여:
  - ECR URL 있음 → 그대로 사용 (Image Updater 경로)
  - ECR URL 없음 → global.imageRegistry + repository 조합 (로컬 개발용)
*/}}
{{- define "demo-k8s-chart.frontend.image" -}}
{{- $repository := .Values.frontend.image.repository -}}
{{- $tag := .Values.frontend.image.tag | default .Chart.AppVersion -}}
{{- /* Image Updater가 전체 ECR URL을 설정한 경우 */ -}}
{{- if contains ".ecr." $repository -}}
{{- printf "%s:%s" $repository $tag -}}
{{- else -}}
{{- /* 로컬 개발 또는 기본값 사용 시 registry 추가 */ -}}
{{- $registry := .Values.global.imageRegistry -}}
{{- printf "%s/%s:%s" $registry $repository $tag -}}
{{- end -}}
{{- end }}
