module "resource_group" {
  source   = "./modules/resource_group"
  name     = "rg-${var.prefix}-${var.environment}"
  location = var.location
  tags     = local.common_tags
}

module "vnet" {
  source              = "./modules/vnet"
  resource_group_name = module.resource_group.resource_group_name
  location            = module.resource_group.resource_group_location
  vnet_name           = "vnet-${var.prefix}-${var.environment}"
  address_space       = var.vnet_address_space
  aks_subnet_name     = "snet-aks-${var.prefix}-${var.environment}"
  aks_subnet_prefixes = var.aks_subnet_prefixes
  tags                = local.common_tags
}

module "acr" {
  source              = "./modules/acr"
  name                = var.acr_name != "" ? var.acr_name : "acr${var.prefix}${var.environment}01"
  resource_group_name = module.resource_group.resource_group_name
  location            = module.resource_group.resource_group_location
  sku                 = var.acr_sku
  admin_enabled       = true
  tags                = local.common_tags
}

module "aks" {
  source                 = "./modules/aks"
  cluster_name           = "aks-${var.prefix}-${var.environment}"
  resource_group_name    = module.resource_group.resource_group_name
  location               = module.resource_group.resource_group_location
  dns_prefix             = "${var.prefix}-${var.environment}"
  kubernetes_version     = var.kubernetes_version
  default_node_pool_name = "systempool"
  node_count             = var.node_count
  node_vm_size           = var.node_vm_size
  vnet_subnet_id         = module.vnet.aks_subnet_id
  acr_id                 = module.acr.acr_id
  service_cidr           = var.aks_service_cidr
  dns_service_ip         = var.aks_dns_service_ip
  tags                   = local.common_tags
}

module "argocd" {
  source              = "./modules/argocd"
  namespace           = "argocd"
  release_name        = "argocd"
  chart_version       = var.argocd_chart_version
  server_service_type = var.argocd_server_service_type

  depends_on = [module.aks]
}
