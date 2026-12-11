# Empirical Experiment Results & Thesis Evidence

> Collected on **2026-12-09** in Azure (`swedencentral`, AKS `aks-devops-lab`, single `Standard_B2s_v2` node, ACR `Basic`).

---

![Azure Infrastructure Overview](images/screen-01.png)

![ArgoCD UI Dashboard](images/screen-02.png)

---

## Experiment 1: Deployment Lead Time (Push vs. GitOps)

### 1.1 Raw Measurements (Controlled Runs on `1.0.2` – `1.0.6`)

**Push-based Endpoint:** `http://172.130.68.239/version`  
**GitOps Endpoint:** `http://172.141.59.112/version`

| Model & Mode | Version | CI Phase (Build / Push / Commit) | CD Phase (Deploy / Sync / Ready) | Total Lead Time |
| :--- | :---: | :---: | :---: | :---: |
| **Push-based** (`kubectl apply`) | `1.0.2` | 59s | 90s | 149s |
| **Push-based** (`kubectl apply`) | `1.0.3` | 74s | 91s | 165s |
| **Push-based** (`kubectl apply`) | `1.0.4` | 58s | 94s | 152s |
| **GitOps** (ArgoCD Default 180s Polling) | `1.0.2` | 61s | 255s | 316s |
| **GitOps** (ArgoCD Default 180s Polling) | `1.0.3` | 79s | 136s | 215s |
| **GitOps** (ArgoCD Default 180s Polling) | `1.0.4` | 60s | 96s | 156s |
| **GitOps** (Immediate Refresh / Webhook Sim.) | `1.0.5` | 62s | 49s | 111s |
| **GitOps** (Immediate Refresh / Webhook Sim.) | `1.0.6` | 61s | 49s | 110s |

*(Note: An earlier standalone baseline run on `2026-12-06` for `1.0.1` recorded Push `60s + 91s = 151s` and GitOps Polling `63s + 252s = 315s`, matching the controlled series above.)*

### 1.2 Aggregated Averages

| Variant | Samples | Avg CI (s) | Avg CD (s) | Avg Total Lead Time (s) | CD Min–Max (s) |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **Push-based (`1.0.2–1.0.4`)** | 3 | **63.7s** | **91.7s** | **155.3s** | 90s – 94s |
| **GitOps — Polling 180s (`1.0.2–1.0.4`)** | 3 | **66.7s** | **162.3s** | **229.0s** | 96s – 255s |
| **GitOps — Refresh / Webhook (`1.0.5–1.0.6`)** | 2 | **61.5s** | **49.0s** | **110.5s** | 49s – 49s |

```mermaid
xychart-beta
    title "Average Deployment Lead Time Comparison (seconds)"
    x-axis ["Push-based", "GitOps (Polling 180s)", "GitOps (Webhook/Refresh)"]
    y-axis "Duration (seconds)" 0 --> 250
    bar [155.3, 229.0, 110.5]
```

### Key Observations
- **CI overhead is negligible:** Updating Kustomize manifests and committing back to Git in the GitOps workflow adds ~3s on average (`66.7s` vs. `63.7s`).
- **Polling variance:** Default 180-second ArgoCD polling introduces high CD variance (`96s` to `255s`, average `+70.6s` over Push) depending on when the commit lands inside the 3-minute reconciliation window.
- **Webhook/Refresh parity:** Triggering immediate reconciliation eliminates the polling delay completely (`49.0s` CD time to first ready replica). Note that Push's `91.7s` CD phase waits for full `kubectl rollout status` across both replicas before probing `/version`, whereas GitOps `measure-sync` reports Time-to-First-Response as soon as the LoadBalancer routes to the first updated pod.

![Push-based Deployment Lead Time Summary](images/screen-03.png)
![GitOps Polling Lead Time Summary](images/screen-04.png)
![GitOps Refresh Lead Time Summary](images/screen-05.png)

---

## Experiment 2: Configuration Drift Detection & Resource Overhead

**Timestamp (UTC):** `2026-12-09 17:31:15`  
**Injected Drift:** Scaled deployment to `0` replicas + patched `APP_ENVIRONMENT` in ConfigMap to `HACKED_UNAUTHORIZED_ENV`

### 2.1 Drift Mitigation Results

| Model | Replicas After Test | ConfigMap After Test | Result |
| :--- | :---: | :--- | :--- |
| **GitOps (ArgoCD)** | `2` | `gitops-lab` | **Self-Healed in 3.91s** |
| **Push-based (CI/CD)** | `0` | `HACKED_UNAUTHORIZED_ENV` | **Unmitigated (Drift persisted after 15s)** |

![Configuration Drift and Self-Healing Summary](images/screen-06.png)

### 2.2 Cluster Resource Overhead (`kubectl top`)

**Node Usage:**
```text
NAME                                 CPU(cores)   CPU(%)   MEMORY(bytes)   MEMORY(%)
aks-systempool-11886110-vmss000000   962m         50%      3073Mi          42%
```

**ArgoCD Control Plane (`namespace: argocd`):**

| Pod | CPU | Memory |
| :--- | :---: | :---: |
| `argocd-application-controller-0` | 20m | 127Mi |
| `argocd-applicationset-controller-c9c4bcbdc-l2fbn` | 1m | 21Mi |
| `argocd-dex-server-db5768f6c-57npf` | 1m | 18Mi |
| `argocd-notifications-controller-6df76b57bf-crmgm` | 1m | 18Mi |
| `argocd-redis-b5c67fddd-jkl7p` | 2m | 4Mi |
| `argocd-repo-server-7748c58bb4-747d6` | 2m | 25Mi |
| `argocd-server-56ff74598-tzvvb` | 1m | 29Mi |
| **Total ArgoCD Overhead (7 pods)** | **28m** (~1.4% of 2 vCPU) | **242Mi** (~3.0% of 8 GiB RAM) |

**Application Pods (`app-push` & `app-gitops`):**
```text
NAME                               CPU(cores)   MEMORY(bytes)
postgres-push-5c8f545477-pz7hj     3m           31Mi
sample-app-push-6466b57dc5-5qshk   445m         79Mi
sample-app-push-6466b57dc5-tqnd6   442m         75Mi

NAME                                 CPU(cores)   MEMORY(bytes)
postgres-gitops-5c8f545477-8rwl9     2m           32Mi
sample-app-gitops-68886cb76f-v9ln6   485m         182Mi
sample-app-gitops-68886cb76f-wh969   483m         187Mi
```

![Cluster Resource Overhead Report](images/screen-07.png)

---

## Experiment 3: Rollback Procedure & MTTR

| Model & Method | Rollback Path | Measured MTTR | Auditability / SSOT |
| :--- | :---: | :---: | :--- |
| **GitOps (`git revert` + ArgoCD Refresh)** | `1.0.6` -> `1.0.5` | **52s** | Full Git audit trail (`Revert` commit); no CI rebuild needed |
| **Push (`kubectl rollout undo`)** | `1.0.4` -> `1.0.3` | **101s** | Imperative action; creates configuration drift vs. Git/CI logs |
| **Push (Full CI re-run — ref. Exp. 1)** | `1.0.4` -> `1.0.3` | ~**155s** *(avg)* | Auditable in CI logs, but requires full Docker rebuild |

![Rollback MTTR Report](images/screen-08.png)

---

## Experiment 4: Security & Least Privilege Analysis

| Security Dimension | Push-based (`.github/workflows/deploy-push.yml`) | GitOps (`.github/workflows/deploy-gitops.yml`) |
| :--- | :--- | :--- |
| **AKS Cluster Access in CI** | CI runner executes `azure/aks-set-context@v3` and requires cluster write RBAC permissions. | CI build job (`build-and-update-git`) holds **zero** AKS cluster credentials; only commits to Git. |
| **Kubernetes API Exposure** | API server must be reachable from external GitHub Actions runners (or requires self-hosted runners in VNet). | Cluster initiates outbound connections only; supports 100% Private AKS Clusters. |
| **Change Traceability** | Split across GitHub Actions logs and Kubernetes cluster events. | Every live cluster change maps 1:1 to a signed/reviewed Git commit. |

![Push-based Workflow Steps](images/screen-09.png)
![GitOps Workflow Steps](images/screen-10.png)
![Push-based Application Endpoint](images/screen-11.png)
![GitOps Application PostgreSQL Logs Endpoint](images/screen-12.png)