# Comparative Analysis of Push-based and GitOps Software Deployment Models Using ArgoCD in Azure Kubernetes Service Environment

> Master's thesis research repository evaluating traditional Push-based CI/CD vs. declarative Pull-based GitOps on Microsoft Azure (AKS).

---

## Table of Contents
- [Overview](#overview)
- [Repository Structure](#repository-structure)
- [Prerequisites](#prerequisites)
- [Infrastructure Provisioning (Terraform)](#infrastructure-provisioning-terraform)
- [GitHub Actions Configuration](#github-actions-configuration)
- [Running Deployments (Push vs GitOps)](#running-deployments-push-vs-gitops)
- [Experiments and Metrics Collection](#experiments-and-metrics-collection)
- [Cost Optimization](#cost-optimization)

---

## Overview

The goal of this project is to conduct an empirical comparative analysis of two leading cloud-native software delivery paradigms on **Azure Kubernetes Service (AKS)**:
1. **Push-based Model (Traditional CI/CD):** An external CI runner (GitHub Actions) holds direct cluster credentials and pushes manifests to AKS using `kubectl`.
2. **GitOps / Pull-based Model:** A Git repository serves as the Single Source of Truth (SSOT). An in-cluster operator (**ArgoCD**) continuously reconciles the live cluster state against declarative manifests in Git, detecting and automatically remediating configuration drift (*self-healing*).

Detailed architecture, research thesis, and evaluation criteria are documented in [docs/thesis_architecture.md](docs/thesis_architecture.md).

---

## Repository Structure

```text
aks-push-vs-gitops/
├── .github/
│   └── workflows/
│       ├── infra-terraform.yml     # CI/CD pipeline for Terraform plan, apply & destroy (with approval gate)
│       ├── bootstrap-argocd-app.yml # Registers ArgoCD Application CRD automatically on AKS
│       ├── cluster-power.yml       # Pause (stop) and resume (start) AKS cluster from GitHub Actions
│       ├── deploy-push.yml         # Push-based deployment pipeline + automated Lead Time report
│       ├── deploy-gitops.yml       # GitOps deployment pipeline + automated ArgoCD sync report
│       └── run-experiments.yml     # Automated Drift, Overhead & Rollback suite with GitHub Summary reports
├── terraform/
│   ├── backend.tf                  # Declarative Remote State configuration in Azure Blob Storage
│   ├── main.tf                     # Root module orchestration
│   ├── variables.tf                # Input variable definitions
│   ├── outputs.tf                  # Output values (resource names, ACR login server, kubeconfig)
│   ├── providers.tf                # Provider configuration (azurerm, helm)
│   ├── terraform.tfvars.example    # Sample cost-optimized variable values
│   └── modules/
│       ├── resource_group/         # Azure Resource Group module
│       ├── vnet/                # VNet and AKS subnet module
│       ├── acr/                    # Azure Container Registry module
│       ├── aks/                    # Azure Kubernetes Service module (with AcrPull role assignment)
│       └── argocd/                 # ArgoCD Helm bootstrap module
├── apps/
│   └── sample-app/                 # Benchmark microservice (Java 21, Spring Boot 3, Spring Data JPA, Actuator)
│       ├── Dockerfile              # Multi-stage container build (Maven 3.9 + Temurin JRE 21)
│       ├── pom.xml                 # Maven dependencies (Spring Boot 3.3.x, PostgreSQL, Actuator)
│       └── src/main/               # Application source code (/api/version, JPA entity & repository)
├── deployments/
│   ├── push-based/                 # Kubernetes manifests for Push model (namespace: app-push)
│   │   └── k8s/                    # deployment.yaml, service.yaml, postgres.yaml, configmap.yaml
│   └── gitops/                     # Kubernetes manifests for GitOps model (namespace: app-gitops)
│       ├── base/                   # Kustomize base manifests (including PostgreSQL and ConfigMap)
│       └── argocd-app/             # ArgoCD Application Custom Resource (CRD with Self-Healing)
├── scripts/
│   ├── bootstrap-backend.ps1       # One-time Azure Storage Account bootstrap for Terraform Remote State
│   ├── bootstrap-oidc.ps1          # One-time Entra ID & GitHub OIDC Federated Credentials setup
│   ├── measure-deployment-time.ps1 # Experiment 1: Deployment lead time measurement
│   └── test-drift.ps1              # Experiment 2: Configuration drift & self-healing verification
└── docs/
    ├── thesis_architecture.md      # Research methodology, thesis statement, experiments & comparison matrix
    └── experiment_results.md       # Collected empirical results, tables & screenshot placeholders
```

---

## Prerequisites

Install the following tools locally (optional if managing infrastructure solely via GitHub Actions):
- [Azure CLI](https://learn.microsoft.com/en-us/cli/azure/install-azure-cli) (`az`)
- [Terraform](https://developer.hashicorp.com/terraform/install) (>= 1.6.0)
- [kubectl](https://kubernetes.io/docs/tasks/tools/)
- [Docker](https://docs.docker.com/get-docker/)

---

## Infrastructure Provisioning (Terraform)

### 1. Sign in to Azure
```bash
az login
az account set --subscription "<YOUR_SUBSCRIPTION_ID>"
```

### 2. Bootstrap Remote State Storage (One-time Setup)
Before running the main Terraform configuration, create the Storage Account for `tfstate`. You can run the bootstrap script in **Azure Cloud Shell (PowerShell)** or locally:
```powershell
.\scripts\bootstrap-backend.ps1
```
Then update `storage_account_name` in [terraform/backend.tf](terraform/backend.tf) with the generated name.

### 3. Provision Infrastructure (AKS + ACR + ArgoCD)
- **Via GitHub Actions:** Open **Actions** -> **Infrastructure - Terraform Plan, Apply & Destroy** -> **Run workflow** (`apply`).
- **Locally:**
  ```bash
  cd terraform
  terraform init
  terraform plan
  terraform apply
  ```

### 4. Fetch AKS Cluster Credentials
```bash
az aks get-credentials --resource-group rg-devops-lab --name aks-devops-lab --overwrite-existing
kubectl get nodes
```

### 5. Access ArgoCD
Check the ArgoCD server service:
```bash
kubectl get svc -n argocd argocd-server
```
If `argocd_server_service_type` is `ClusterIP` (default cost-optimized setup), use port-forwarding:
```bash
kubectl port-forward svc/argocd-server -n argocd 8080:443
```
Retrieve the initial `admin` password:
```powershell
# PowerShell:
[System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String((kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}")))
```
```bash
# Bash:
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d; echo
```

ArgoCD Application registration is automated via **Bootstrap - ArgoCD Application** (and automatically after `Terraform Apply`). If you prefer applying it manually:
```bash
kubectl apply -f deployments/gitops/argocd-app/sample-app-application.yaml
```

---

## GitHub Actions Configuration

Run the OIDC bootstrap script (passwordless authentication, recommended) and copy the printed IDs:
```powershell
.\scripts\bootstrap-oidc.ps1 -GitHubUser "<YOUR_GITHUB_USERNAME>"
```

In your GitHub repository (**Settings -> Secrets and variables -> Actions**), configure the following repository secrets:

| Secret Name | Description |
| :--- | :--- |
| `AZURE_CLIENT_ID` | Microsoft Entra ID Application (client) ID for OIDC Federation |
| `AZURE_TENANT_ID` | Microsoft Entra ID Tenant ID |
| `AZURE_SUBSCRIPTION_ID` | Azure Subscription ID |
| `ACR_NAME` | Globally unique Azure Container Registry name (e.g., `acrdevopsmk01`) |

### Enable Manual Approval Gate
To pause Terraform `apply` and `destroy` jobs for manual review after generating the plan:
1. Go to **Settings** -> **Environments** -> **New environment**.
2. Name it **`production`**.
3. Enable **Required reviewers** and add your GitHub account.
4. Click **Save protection rules**.

GitHub Actions will now pause after the `plan` job and present a **"Review deployments"** button where you can inspect the plan before clicking **"Approve and deploy"**.

---

## Running Deployments (Push vs GitOps)

### Push-based Deployment
- Triggered automatically on changes in `deployments/push-based/**` or manually via **Actions** -> **Deploy - Push-based Model**.
- The CI runner authenticates directly to AKS and applies manifests to the `app-push` namespace.
- Verify status:
  ```bash
  kubectl get pods,svc -n app-push
  ```

### GitOps Deployment (ArgoCD)
- Triggered on changes to `apps/sample-app/**` or manually via **Actions** -> **Deploy - GitOps Model (ArgoCD)**.
- The CI runner builds and pushes the image to ACR, updates `deployments/gitops/base/kustomization.yaml`, and commits back to `main` (without any AKS credentials).
- ArgoCD detects the new commit and reconciles the `app-gitops` namespace.
- Verify status:
  ```bash
  kubectl get pods,svc -n app-gitops
  ```

---

## Experiments and Metrics Collection

All benchmark metrics are **automatically recorded directly in GitHub Actions Summary** and uploaded as downloadable workflow artifacts (`*-report.md` / `*-metrics.json`):

### Experiment 1: Deployment Lead Time (Automated in Deploy Workflows)
- Every run of **`Deploy - Push-based Model`** and **`Deploy - GitOps Model (ArgoCD)`** automatically measures:
  - **CI Phase:** Docker build, ACR push (and Git commit for GitOps)
  - **CD Phase:** `kubectl apply` / ArgoCD reconciliation until `/version` serves the new version
  - **Total Lead Time:** End-to-end duration posted to the run's **Summary** tab.

### Experiment 2, 3 & Resource Overhead (Automated via Workflow or Locally)
- **Via GitHub Actions (Recommended):** Open **Actions** -> **Experiments - Drift, Overhead & Rollback Report** -> **Run workflow**:
  - `all` — runs Drift & Self-Healing (`drift-test`) + Resource Overhead (`resource-overhead`)
  - `rollback-test` — runs Experiment 3 (`git revert` for GitOps vs `kubectl rollout undo` for Push) and measures MTTR automatically.
  Results appear as formatted tables in the workflow **Summary** and in the `thesis-experiment-reports` artifact.
- **Locally:**
  ```powershell
  .\scripts\measure-deployment-time.ps1 -EndpointUrl "http://<EXTERNAL_IP>" -ExpectedVersion "1.0.1"
  .\scripts\test-drift.ps1 -ReportPath drift-report.md -RestorePushAfterTest
  ```

See [docs/thesis_architecture.md](docs/thesis_architecture.md) for the full methodology and [docs/experiment_results.md](docs/experiment_results.md) for the collected empirical results across all four experiments (Lead Time, Drift, Rollback MTTR, and Security Analysis).

---

## Cost Optimization

The lab environment is configured for minimal Azure spend:
1. **Free AKS Control Plane (`sku_tier = "Free"`):** \$0/month for Kubernetes control plane management.
2. **Single Burstable Node (`Standard_B2s_v2`):** 2 vCPU, 8 GB RAM comfortably fits ArgoCD, PostgreSQL, and both Spring Boot apps.
3. **Basic ACR Tier:** ~$\$5$/month (10 GB storage).
4. **Pause the Cluster Between Test Sessions:**
   Deallocate worker VMs when not actively testing so compute billing drops to \$0:
   - **Via GitHub Actions:** Run **Actions** -> **Cluster - Start & Stop (Cost Saver)** with `stop` (or `start` to resume).
   - **Via Azure CLI:**
     ```bash
     az aks stop --resource-group rg-devops-lab --name aks-devops-lab
     az aks start --resource-group rg-devops-lab --name aks-devops-lab
     ```
5. **Tear Down After Completing Research:**
   - **Via GitHub Actions:** Run **Actions** -> **Infrastructure - Terraform Plan, Apply & Destroy** with **`destroy`**.
   - **Locally:**
     ```bash
     cd terraform
     terraform destroy -auto-approve
     ```
