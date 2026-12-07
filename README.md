# azure-infra-lab

Laboratorio de operación en Azure: scripts de PowerShell, infraestructura como código y Kubernetes, aplicados a mi app [Encuestas de satisfacción](https://github.com/777hv/Encuesta-Satisfaccion) desplegada en Azure App Service.

| Parte | Estado |
| --- | --- |
| `scripts/`: PowerShell para revisar, leer logs y operar la app | ✅ Listo, con pruebas Pester |
| `terraform/`: VNet, NSG, Storage y Key Vault con RBAC | ✅ Listo |
| `k8s/` y `helm/`: la API en Kubernetes (kind) | 🔜 Pendiente |
| `.github/workflows/`: pruebas y `terraform plan` en cada PR | 🔜 Pendiente |

## Scripts de PowerShell

Funcionan en Windows PowerShell 5.1 y PowerShell 7. Los que tocan Azure usan [Azure CLI](https://learn.microsoft.com/cli/azure/install-azure-cli) (`winget install Microsoft.AzureCLI` y luego `az login`).

### `Test-AppHealth.ps1`: ¿la app responde?

```powershell
.\scripts\Test-AppHealth.ps1 -Url https://encuestas-777-ebfwazbjengahbf6.brazilsouth-01.azurewebsites.net
```

```text
Url        : https://encuestas-777-ebfwazbjengahbf6.brazilsouth-01.azurewebsites.net/
CodigoHttp : 200
TiempoMs   : 1167
Sano       : True
Detalle    : OK
```

Sale con código `1` si la app no responde 2xx, así sirve en un pipeline o en una tarea programada.

### `Get-AppLogs.ps1`: logs en vivo o descargados

```powershell
.\scripts\Get-AppLogs.ps1 -ResourceGroup <grupo> -AppName encuestas-777            # en vivo (Ctrl+C)
.\scripts\Get-AppLogs.ps1 -ResourceGroup <grupo> -AppName encuestas-777 -Download  # .zip en .\logs
```

Antes hay que activar el registro en el App Service (una sola vez):

```powershell
az webapp log config --resource-group <grupo> --name encuestas-777 --application-logging filesystem --docker-container-logging filesystem --level information
```

### `Set-AppState.ps1`: iniciar, detener o reiniciar

```powershell
.\scripts\Set-AppState.ps1 -ResourceGroup <grupo> -AppName encuestas-777 -Action Restart -WhatIf   # modo de prueba: no cambia nada
.\scripts\Set-AppState.ps1 -ResourceGroup <grupo> -AppName encuestas-777 -Action Restart           # pide confirmación
```

Pide confirmación antes de actuar y muestra el estado antes y después.

## Terraform

Crea todo en un grupo de recursos propio (`rg-infralab`), separado de la app de encuestas: `terraform destroy` no toca nada más.

| Recurso | Configuración |
| --- | --- |
| VNet `10.10.0.0/16` + subnet `snet-app` `10.10.1.0/24` | Red privada del laboratorio |
| NSG `nsg-app` asociado a la subnet | Solo permite HTTPS (443) desde internet |
| Storage Account + contenedor `logs` | TLS 1.2 mínimo, sin acceso público a blobs |
| Key Vault | Permisos con RBAC; el usuario que ejecuta Terraform recibe el rol *Key Vault Secrets Officer* |

```powershell
cd terraform
Copy-Item terraform.tfvars.example terraform.tfvars   # pon tu subscription_id
terraform init
terraform plan -out plan.tfplan     # revisar qué se va a crear
terraform apply plan.tfplan
terraform destroy                   # borrar el laboratorio al terminar
```

Probar el Key Vault guardando y leyendo un secreto:

```powershell
$kv = terraform output -raw key_vault
az keyvault secret set --vault-name $kv --name prueba --value "hola"
az keyvault secret show --vault-name $kv --name prueba --query value -o tsv
```

## Pruebas

Las pruebas usan [Pester 5](https://pester.dev) y no llaman a Azure ni a internet (todo se simula con `Mock`).

```powershell
Install-Module Pester -MinimumVersion 5.0 -Scope CurrentUser -Force -SkipPublisherCheck
Invoke-Pester .\tests -Output Detailed
```
