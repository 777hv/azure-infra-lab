variable "subscription_id" {
  description = "ID de la suscripción de Azure (az account show --query id -o tsv)"
  type        = string
}

variable "location" {
  description = "Región de Azure donde se crean los recursos"
  type        = string
  default     = "brazilsouth"
}
