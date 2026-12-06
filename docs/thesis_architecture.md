# Research Architecture & Methodology

## Thesis Title
- **EN:** Comparative analysis of Push-based and GitOps software deployment models using ArgoCD in Azure Kubernetes Service environment.
- **PL:** Analiza porównawcza modeli wdrażania oprogramowania Push-based oraz GitOps z wykorzystaniem narzędzia ArgoCD w środowisku Azure Kubernetes Service.

---

## 1. Problem Statement & Research Hypothesis

### Research Problem
The rapid adoption of cloud-native microservices and containerization has driven the evolution of CI/CD practices.
* **In the Push-based model**, an external CI runner (e.g., GitHub Actions) holds direct administrative credentials to the Kubernetes cluster and applies changes imperatively. This introduces security risks (credential exposure, public Kubernetes API endpoint access) and lacks continuous state verification (*configuration drift*).
* **In the GitOps (Pull-based) model**, a Git repository acts as the Single Source of Truth (SSOT), while an in-cluster operator (ArgoCD) continuously reconciles the live cluster state against the desired state in Git, automatically remediating unauthorized changes (*Self-Healing*).

### Research Hypothesis
> *Adopting the GitOps model with ArgoCD in Azure Kubernetes Service eliminates configuration drift and reduces credential attack vectors, while introducing an acceptable deployment propagation overhead compared to the traditional Push-based model.*

---

## 2. Technology Stack & Architecture

* **Cloud & Infrastructure (IaC):** Microsoft Azure, Azure Kubernetes Service (AKS), Azure Container Registry (ACR), Terraform.
* **Benchmark Application:** Java 21 (LTS), Spring Boot 3.3.x, Spring Data JPA, Spring Boot Actuator, PostgreSQL 16.
* **Orchestration & CI/CD:** GitHub Actions, ArgoCD, Docker (multi-stage build), Kubernetes Manifests / Kustomize.

```mermaid
graph TD
    subgraph GitHub
        Repo[Git Repository: Java 21 App + Manifests]
        GHA[GitHub Actions Workflows]
    end

    subgraph Azure Cloud
        ACR[(Azure Container Registry)]
        
        subgraph AKS Cluster
            subgraph "app-push (Push-based Model)"
                AppPush[Spring Boot 3 - Push]
                DBPush[(PostgreSQL)]
                AppPush --> DBPush
            end

            subgraph "app-gitops (GitOps Model)"
                AppGitOps[Spring Boot 3 - GitOps]
                DBGitOps[(PostgreSQL)]
                AppGitOps --> DBGitOps
            end

            subgraph "argocd (GitOps Operator)"
                ArgoServer[ArgoCD Server]
                ArgoController[ArgoCD Application Controller]
            end
        end
    end

    Repo --> GHA
    GHA -- 1. Build & Push Image --> ACR
    GHA -- 2. [Push Model] Direct Deploy --> AppPush
    GHA -- 2. [GitOps Model] Commit Tag Update --> Repo
    ArgoController -- 3. Watch & Pull State --> Repo
    ArgoController -- 4. Reconcile / Self-Heal --> AppGitOps
    AppPush -- Pull Image --> ACR
    AppGitOps -- Pull Image --> ACR
```

---

## 3. Planned Experiments

### Experiment 1: Deployment Lead Time
* **Objective:** Measure total propagation time from `git push` to full readiness of the new application version on the cluster (HTTP 200 OK from `/version`).
* **Scope:** Compare immediate Push-based deployment vs. GitOps (evaluating ArgoCD's default 3-minute polling interval vs. GitHub webhook-triggered sync).
* **Tool:** `scripts/measure-deployment-time.ps1`.

### Experiment 2: Configuration Drift Detection & Mitigation
* **Objective:** Evaluate resilience against manual, unauthorized live cluster modifications performed via `kubectl`.
* **Scenarios:**
  1. Scaling deployment replicas down to `0` (simulating service outage / tampering).
  2. Patching a ConfigMap value (`APP_ENVIRONMENT`) directly on the cluster.
* **Expected Outcome:** In the Push model, drift persists indefinitely. In the GitOps model, ArgoCD's `selfHeal` policy detects the mismatch (`OutOfSync`) and automatically restores the Git-declared state.
* **Tool:** `scripts/test-drift.ps1`.

### Experiment 3: Rollback Procedure & MTTR
* **Objective:** Simulate deploying a broken application version (e.g., failing Spring Boot startup) and measure Mean Time to Recovery (MTTR) and operational complexity.
* **Comparison:**
  * **GitOps:** `git revert <commit>` in Git or one-click rollback in the ArgoCD UI.
  * **Push-based:** Re-running an earlier CI workflow or manual `kubectl rollout undo`.

### Experiment 4: Attack Vectors & Least Privilege Security Analysis
* **Objective:** Evaluate the attack surface and adherence to the Principle of Least Privilege.
* **Criteria:**
  * Do cluster administrative credentials (kubeconfig / SPN) leave the cluster boundary?
  * Must the Kubernetes API server be exposed to public CI runners?
  * How are application secrets (e.g., PostgreSQL credentials) managed and isolated?

---

## 4. Comparison Matrix

| Evaluation Criterion | Push-based Model (GitHub Actions) | GitOps Model (ArgoCD) |
| :--- | :--- | :--- |
| **Access Management (RBAC)** | External CI runner requires cluster-level write permissions. | Credentials remain inside the cluster; ArgoCD operates as an internal controller. |
| **Cluster API Exposure** | Requires Kubernetes API access from public GitHub runners (or self-hosted runners in VNet). | Kubernetes API can remain 100% private (Private AKS), as ArgoCD initiates outbound connections only. |
| **Drift Resilience (Self-Healing)** | **None.** Manual cluster changes (`kubectl edit/scale`) persist until the next CI run. | **Automated.** Controller immediately detects drift and reconciles back to Git state. |
| **Single Source of Truth (SSOT)** | Git holds source code, but live cluster state can diverge silently. | Git is the strict, auditable source of truth for both configuration and runtime state. |
| **Deployment Latency** | Lower raw latency (immediate `kubectl apply`). | Depends on ArgoCD sync interval (default 3 min unless webhook-triggered). |
| **Infrastructure Overhead** | Minimal (no in-cluster CD agents). | Moderate (requires running ArgoCD server, repo-server, and application-controller). |
