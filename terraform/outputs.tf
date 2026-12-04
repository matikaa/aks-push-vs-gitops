output "resource_group_name" {
  description = "Name of the created Resource Group"
  value       = module.resource_group.resource_group_name
}

output "aks_cluster_name" {
  description = "Name of the AKS cluster"
  value       = module.aks.cluster_name
}

output "acr_name" {
  description = "Name of the Azure Container Registry"
  value       = module.acr.acr_name
}

output "acr_login_server" {
  description = "Login server for Azure Container Registry"
  value       = module.acr.login_server
}

output "oidc_issuer_url" {
  description = "OIDC Issuer URL of AKS (for Workload Identity / GitHub Actions OIDC)"
  value       = module.aks.oidc_issuer_url
}

output "kube_config_raw" {
  description = "Raw kubeconfig to access AKS cluster"
  value       = module.aks.kube_config_raw
  sensitive   = true
}

output "argocd_namespace" {
  description = "Namespace where ArgoCD is deployed"
  value       = module.argocd.namespace
}
