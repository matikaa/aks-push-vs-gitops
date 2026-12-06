terraform {
  backend "azurerm" {
    resource_group_name  = "rg-devops-tfstate"
    storage_account_name = "stdevops7dd79544"
    container_name       = "tfstate"
    key                  = "devops-lab.tfstate"
  }
}
