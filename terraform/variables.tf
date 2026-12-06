variable "prefix" {
  description = "Resource name prefix"
  type        = string
  default     = "devops"
}

variable "environment" {
  description = "Environment name (e.g. lab, prod)"
  type        = string
  default     = "lab"
}

variable "location" {
  description = "Azure region for deployments"
  type        = string
  default     = "swedencentral"
}

variable "acr_name" {
  description = "Custom ACR name (must be 5-50 alphanumeric chars). If empty, generated automatically."
  type        = string
  default     = ""
}

variable "acr_sku" {
  description = "SKU for Azure Container Registry (Basic minimizes cost for lab)"
  type        = string
  default     = "Basic"
}

variable "vnet_address_space" {
  description = "Address space for Virtual Network"
  type        = list(string)
  default     = ["10.10.0.0/16"]
}

variable "aks_subnet_prefixes" {
  description = "Subnet prefixes for AKS nodes"
  type        = list(string)
  default     = ["10.10.1.0/24"]
}

variable "kubernetes_version" {
  description = "Kubernetes version for AKS (null uses the default supported version in the region)"
  type        = string
  default     = null
}

variable "node_count" {
  description = "Number of worker nodes in default node pool (1 is optimal for cheap testing)"
  type        = number
  default     = 1
}

variable "node_vm_size" {
  description = "Azure VM SKU for worker nodes (Standard_B2s_v2 is cost-effective burstable SKU with 2 vCPU, 8 GB RAM)"
  type        = string
  default     = "Standard_B2s_v2"
}

variable "aks_service_cidr" {
  description = "Kubernetes service CIDR"
  type        = string
  default     = "10.200.0.0/16"
}

variable "aks_dns_service_ip" {
  description = "IP address within aks_service_cidr for CoreDNS"
  type        = string
  default     = "10.200.0.10"
}

variable "argocd_chart_version" {
  description = "Version of ArgoCD Helm Chart (null installs the latest compatible chart)"
  type        = string
  default     = null
}

variable "argocd_server_service_type" {
  description = "Kubernetes Service type for ArgoCD server (LoadBalancer or ClusterIP)"
  type        = string
  default     = "ClusterIP"
}

variable "tags" {
  description = "Custom tags to append to resources"
  type        = map(string)
  default     = {}
}

locals {
  common_tags = merge(
    {
      Project     = "DevOps-Push-vs-GitOps"
      Environment = var.environment
      ManagedBy   = "Terraform"
    },
    var.tags
  )
}
