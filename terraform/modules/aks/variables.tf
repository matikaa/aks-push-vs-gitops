variable "cluster_name" {
  description = "Name of the AKS cluster"
  type        = string
  default     = "aks-devops-lab"
}

variable "location" {
  description = "Azure region"
  type        = string
}

variable "resource_group_name" {
  description = "Name of the resource group"
  type        = string
}

variable "dns_prefix" {
  description = "DNS prefix for the AKS cluster"
  type        = string
  default     = "aksdevops"
}

variable "kubernetes_version" {
  description = "Kubernetes version (null uses the default supported version in the region)"
  type        = string
  default     = null
}

variable "default_node_pool_name" {
  description = "Default node pool name"
  type        = string
  default     = "systempool"
}

variable "node_count" {
  description = "Initial number of nodes"
  type        = number
  default     = 1
}

variable "node_vm_size" {
  description = "VM SKU for the worker nodes (e.g. Standard_B2s_v2, Standard_D2s_v5)"
  type        = string
  default     = "Standard_B2s_v2"
}

variable "vnet_subnet_id" {
  description = "Subnet ID for AKS nodes"
  type        = string
  default     = null
}

variable "service_cidr" {
  description = "Kubernetes service CIDR"
  type        = string
  default     = "10.1.0.0/16"
}

variable "dns_service_ip" {
  description = "IP address within service_cidr for CoreDNS"
  type        = string
  default     = "10.1.0.10"
}

variable "acr_id" {
  description = "ID of ACR to attach AcrPull role"
  type        = string
  default     = null
}

variable "attach_acr" {
  description = "Whether to assign AcrPull role to AKS kubelet identity"
  type        = bool
  default     = true
}

variable "tags" {
  description = "Resource tags"
  type        = map(string)
  default     = {}
}
