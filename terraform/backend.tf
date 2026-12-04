terraform {
  backend "azurerm" {
    resource_group_name  = "rg-devops-tfstate"
    storage_account_name = "stdevopsc7799348"
    container_name       = "tfstate"
    key                  = "devops-lab.tfstate"
  }
}
