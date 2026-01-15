# Helm 이미지 값 흐름 가이드

## 개요

이 문서는 Argo CD Image Updater와 Helm values가 어떻게 조합되어 최종 이미지 URL이 결정되는지 설명합니다.

---

## 아키텍처 다이어그램

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                         Image Value Flow                                     │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                              │
│  1. ECR에 새 이미지 푸시                                                     │
│     ┌─────────────────────────────────────────────────────────────┐         │
│     │ GitLab CI → ECR (apps/demo/k8s-backend-dev:abc1234)         │         │
│     └─────────────────────────────────────────────────────────────┘         │
│                              │                                               │
│                              ▼                                               │
│  2. Image Updater가 새 태그 감지                                             │
│     ┌─────────────────────────────────────────────────────────────┐         │
│     │ ImageUpdater CR (20_imageupdater-demo-k8s.yaml)             │         │
│     │ - imageName: 725129...ecr.../apps/demo/k8s-backend-dev      │         │
│     │ - manifestTargets.helm.name: backend.image.repository       │         │
│     │ - manifestTargets.helm.tag: backend.image.tag               │         │
│     └─────────────────────────────────────────────────────────────┘         │
│                              │                                               │
│                              ▼                                               │
│  3. Git에 .argocd-source 파일 커밋                                          │
│     ┌─────────────────────────────────────────────────────────────┐         │
│     │ Chart Repo: .argocd-source-demo-k8s-dev.yaml                │         │
│     │ ─────────────────────────────────────────                   │         │
│     │ helm:                                                       │         │
│     │   parameters:                                               │         │
│     │   - name: backend.image.repository                          │         │
│     │     value: 725129...ecr.../apps/demo/k8s-backend-dev        │         │
│     │   - name: backend.image.tag                                 │         │
│     │     value: abc1234                                          │         │
│     └─────────────────────────────────────────────────────────────┘         │
│                              │                                               │
│                              ▼                                               │
│  4. Argo CD가 Helm 렌더링 시 values 병합                                     │
│     ┌─────────────────────────────────────────────────────────────┐         │
│     │ Values 우선순위 (낮음 → 높음)                                │         │
│     │ ─────────────────────────────────────────                   │         │
│     │ ① values.yaml (기본값)                                      │         │
│     │    backend.image.repository: "apps/demo/k8s-backend"        │         │
│     │                                                             │         │
│     │ ② values-dev.yaml (환경별)                                  │         │
│     │    (현재: backendImageRepository 사용 → 제거 예정)          │         │
│     │                                                             │         │
│     │ ③ .argocd-source-*.yaml (Image Updater) ← 최종 적용!       │         │
│     │    backend.image.repository: "725129...ecr.../apps/..."     │         │
│     │    backend.image.tag: "abc1234"                             │         │
│     └─────────────────────────────────────────────────────────────┘         │
│                              │                                               │
│                              ▼                                               │
│  5. _helpers.tpl에서 최종 이미지 URL 생성                                    │
│     ┌─────────────────────────────────────────────────────────────┐         │
│     │ {{- define "demo-k8s-chart.backend.image" -}}               │         │
│     │                                                             │         │
│     │ IF repository에 ".ecr." 포함:                               │         │
│     │   → 이미 전체 URL → 그대로 사용                              │         │
│     │   → 결과: <repository>:<tag>                                │         │
│     │                                                             │         │
│     │ ELSE:                                                       │         │
│     │   → 상대 경로 → registry 붙이기                              │         │
│     │   → 결과: <registry>/<repository>:<tag>                     │         │
│     │                                                             │         │
│     └─────────────────────────────────────────────────────────────┘         │
│                              │                                               │
│                              ▼                                               │
│  6. 최종 Deployment에 적용                                                   │
│     ┌─────────────────────────────────────────────────────────────┐         │
│     │ image: "725129837589.dkr.ecr.../apps/demo/k8s-backend-dev:abc1234"   │
│     └─────────────────────────────────────────────────────────────┘         │
│                                                                              │
└─────────────────────────────────────────────────────────────────────────────┘
```

---

## 핵심 개념

### 1. Image Updater의 역할

Image Updater는 **ECR 레지스트리를 모니터링**하여 새 이미지 태그를 감지하면:

```yaml
# ImageUpdater CR에서 지정한 Helm 파라미터에 값 설정
manifestTargets:
  helm:
    name: backend.image.repository   # → 전체 ECR URL
    tag: backend.image.tag           # → 새 태그 (예: abc1234)
```

### 2. .argocd-source 파일

Image Updater가 자동 생성하는 파일로, Argo CD가 Helm 렌더링 시 **가장 높은 우선순위**로 적용:

```yaml
# .argocd-source-demo-k8s-dev.yaml (자동 생성)
helm:
  parameters:
  - name: backend.image.repository
    value: "725129837589.dkr.ecr.ap-northeast-2.amazonaws.com/apps/demo/k8s-backend-dev"
  - name: backend.image.tag
    value: "abc1234"
```

### 3. _helpers.tpl 로직

```helm
{{- define "demo-k8s-chart.backend.image" -}}
{{- $repository := .Values.backend.image.repository -}}
{{- $tag := .Values.backend.image.tag -}}

{{- /* Image Updater가 전체 ECR URL을 설정한 경우 */ -}}
{{- if contains ".ecr." $repository -}}
  {{- printf "%s:%s" $repository $tag -}}
  
{{- /* 상대 경로만 있는 경우 (로컬 개발 등) */ -}}  
{{- else -}}
  {{- $registry := .Values.global.imageRegistry -}}
  {{- printf "%s/%s:%s" $registry $repository $tag -}}
{{- end -}}
{{- end }}
```

---

## Values 우선순위

Argo CD에서 Helm Application을 렌더링할 때:

| 순서 | 소스 | 설명 |
|------|------|------|
| 1 | `values.yaml` | 차트 기본값 |
| 2 | `values-{env}.yaml` | 환경별 오버라이드 (Application에서 지정) |
| 3 | `.argocd-source-*.yaml` | **Image Updater 자동 생성 (최우선)** |

**중요**: `.argocd-source-*.yaml`이 항상 최종 적용됩니다.

---

## 왜 backendImageRepository가 중복인가?

### 현재 문제 (Before)

```yaml
# values-dev.yaml
backendImageRepository: "apps/demo/k8s-backend-dev"  # ← 여기서 지정

# 하지만 Image Updater가 이미:
# .argocd-source-demo-k8s-dev.yaml
# backend.image.repository: "725129.../apps/demo/k8s-backend-dev"
```

**두 곳에서 동일한 정보를 관리** → 불필요한 복잡성

### 해결책 (After)

1. `values-{env}.yaml`에서는 **환경별 설정만** (replica, resources 등)
2. **이미지 리포지토리는 ImageUpdater CR에서만 관리**
3. `_helpers.tpl`은 단순화 (ECR URL 감지 로직만)

---

## 파일별 역할 정리

| 파일 | 역할 | 이미지 관련 설정 |
|------|------|-----------------|
| `values.yaml` | 기본값 | `backend.image.repository: apps/demo/k8s-backend` (fallback) |
| `values-dev.yaml` | 환경 설정 | ~~backendImageRepository~~ → 제거 예정 |
| `values-prd.yaml` | 환경 설정 | ~~backendImageRepository~~ → 제거 예정 |
| `20_imageupdater-*.yaml` | 이미지 소스 정의 | `imageName: 725129.../apps/demo/k8s-backend-dev` ✅ |
| `.argocd-source-*.yaml` | 런타임 값 | Image Updater가 자동 생성 ✅ |
| `_helpers.tpl` | URL 조합 | ECR URL 감지 후 포맷팅 |

---

---

## 초기 배포 (신규 클러스터)

Chart Repo에 Argo CD 리소스가 포함되어 있으므로, 초기 1회 수동 apply 필요:

```bash
# Chart Repo 클론
git clone https://gitlab.dwoong.com/example/eks-fullstack-chart.git
cd eks-fullstack-chart

# Argo CD Application + ImageUpdater 등록
kubectl apply -f argocd/
```

이후 모든 배포는 GitOps로 자동화됩니다.

---

## 디렉토리 구조

```
k8s-fullstack-chart/
├── argocd/                      # Argo CD 리소스 (초기 apply용)
│   ├── application-dev.yaml     # DEV Application (auto-sync)
│   ├── application-prd.yaml     # PRD Application (manual-sync)
│   └── imageupdater.yaml        # Image Updater CRD
├── templates/                   # Helm 템플릿
├── values.yaml                  # 기본값
├── values-dev.yaml              # DEV 오버라이드
├── values-prd.yaml              # PRD 오버라이드
└── docs/
    └── HELM-IMAGE-FLOW.md       # 이 문서
```

---

## 관련 문서

- [Argo CD Image Updater - Images Configuration](https://argocd-image-updater.readthedocs.io/en/stable/configuration/images/)
- [Argo CD Image Updater - Applications](https://argocd-image-updater.readthedocs.io/en/stable/configuration/applications/)
