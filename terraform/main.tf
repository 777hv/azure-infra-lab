terraform {
  required_version = ">= 1.6"
  required_providers {
    azurerm = { source = "hashicorp/azurerm", version = "~> 4.0" }
    random  = { source = "hashicorp/random", version = "~> 3.6" }
  }
}

provider "azurerm" {
  features {}
  subscription_id = var.subscription_id
}

# Quién ejecuta Terraform: se usa para el tenant del Key Vault y para darse permisos
data "azurerm_client_config" "actual" {}

# Storage y Key Vault necesitan nombres únicos en todo Azure
resource "random_string" "sufijo" {
  length  = 5
  upper   = false
  special = false
}

locals {
  nombre = "infralab"
  tags   = { proyecto = "azure-infra-lab", gestionado_por = "terraform" }
}

# Grupo separado: terraform destroy aquí no toca la app de encuestas
resource "azurerm_resource_group" "lab" {
  name     = "rg-${local.nombre}"
  location = var.location
  tags     = local.tags
}

# ---------- Red ----------

resource "azurerm_virtual_network" "lab" {
  name                = "vnet-${local.nombre}"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  address_space       = ["10.10.0.0/16"]
  tags                = local.tags
}

resource "azurerm_subnet" "app" {
  name                 = "snet-app"
  resource_group_name  = azurerm_resource_group.lab.name
  virtual_network_name = azurerm_virtual_network.lab.name
  address_prefixes     = ["10.10.1.0/24"]
}

# Solo entra HTTPS desde internet; el resto lo bloquean las reglas por defecto del NSG
resource "azurerm_network_security_group" "app" {
  name                = "nsg-app"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  tags                = local.tags

  security_rule {
    name                       = "permitir-https"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "443"
    source_address_prefix      = "Internet"
    destination_address_prefix = "*"
  }
}

resource "azurerm_subnet_network_security_group_association" "app" {
  subnet_id                 = azurerm_subnet.app.id
  network_security_group_id = azurerm_network_security_group.app.id
}

# ---------- Almacenamiento ----------

resource "azurerm_storage_account" "lab" {
  name                            = "st${local.nombre}${random_string.sufijo.result}"
  location                        = azurerm_resource_group.lab.location
  resource_group_name             = azurerm_resource_group.lab.name
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false
  tags                            = local.tags
}

resource "azurerm_storage_container" "logs" {
  name                  = "logs"
  storage_account_id    = azurerm_storage_account.lab.id
  container_access_type = "private"
}

# ---------- Secretos ----------

resource "azurerm_key_vault" "lab" {
  name                       = "kv-${local.nombre}-${random_string.sufijo.result}"
  location                   = azurerm_resource_group.lab.location
  resource_group_name        = azurerm_resource_group.lab.name
  tenant_id                  = data.azurerm_client_config.actual.tenant_id
  sku_name                   = "standard"
  rbac_authorization_enabled = true
  soft_delete_retention_days = 7
  # Sin purge protection para poder borrar el laboratorio; en producción va activado
  purge_protection_enabled = false
  tags                     = local.tags
}

# Permisos con RBAC: quien ejecuta Terraform puede crear y leer secretos
resource "azurerm_role_assignment" "kv_secretos" {
  scope                = azurerm_key_vault.lab.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = data.azurerm_client_config.actual.object_id
}
