terraform {
  required_version = ">= 1.6.0"
  required_providers {
    helm = {
      source  = "hashicorp/helm"
      version = "~> 3.0"
    }
  }
}

resource "helm_release" "argocd" {
  name             = var.release_name
  repository       = "https://argoproj.github.io/argo-helm"
  chart            = "argo-cd"
  version          = var.chart_version
  namespace        = var.namespace
  create_namespace = true

  set = [
    {
      name  = "server.service.type"
      value = var.server_service_type
    },
    {
      name  = "server.extraArgs[0]"
      value = "--insecure"
    },
    {
      name  = "configs.params.server\\.insecure"
      value = "true"
    }
  ]
}
