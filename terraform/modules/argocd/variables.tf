variable "namespace" {
  description = "Namespace where ArgoCD will be installed"
  type        = string
  default     = "argocd"
}

variable "release_name" {
  description = "Helm release name"
  type        = string
  default     = "argocd"
}

variable "chart_version" {
  description = "Version of ArgoCD helm chart (null installs the latest compatible chart)"
  type        = string
  default     = null
}

variable "server_service_type" {
  description = "Kubernetes Service type for ArgoCD server (ClusterIP or LoadBalancer)"
  type        = string
  default     = "LoadBalancer"
}
