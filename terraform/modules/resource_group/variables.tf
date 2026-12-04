variable "name" {
  description = "Name of the Azure Resource Group"
  type        = string
}

variable "location" {
  description = "Azure region for the resources"
  type        = string
  default     = "polandcentral"
}

variable "tags" {
  description = "Resource tags"
  type        = map(string)
  default     = {}
}
