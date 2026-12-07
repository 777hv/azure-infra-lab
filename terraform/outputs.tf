output "resource_group" {
  value = azurerm_resource_group.lab.name
}

output "subnet_app_id" {
  value = azurerm_subnet.app.id
}

output "storage_account" {
  value = azurerm_storage_account.lab.name
}

output "key_vault" {
  value = azurerm_key_vault.lab.name
}
