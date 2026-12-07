# azure-infra-lab

Laboratorio de operación en Azure: scripts de PowerShell, infraestructura como código y Kubernetes, aplicados a mi app [Encuestas de satisfacción](https://github.com/777hv/Encuesta-Satisfaccion) desplegada en Azure App Service.

| Parte | Estado |
|---|---|
| `scripts/`: PowerShell para revisar, leer logs y operar la app | ✅ Listo, con pruebas Pester |
| `terraform/`: VNet, NSG, Storage y Key Vault | 🔜 Siguiente |
| `k8s/` y `helm/`: la API en Kubernetes (kind) | 🔜 Pendiente |
| `.github/workflows/`: pruebas y `terraform plan` en cada PR | 🔜 Pendiente |

## Scripts de PowerShell

Funcionan en Windows PowerShell 5.1 y PowerShell 7. Los que tocan Azure usan [Azure CLI](https://learn.microsoft.com/cli/azure/install-azure-cli) (`winget install Microsoft.AzureCLI` y luego `az login`).

### `Test-AppHealth.ps1`: ¿la app responde?

```powershell
.\scripts\Test-AppHealth.ps1 -Url https://encuestas-777-ebfwazbjengahbf6.brazilsouth-01.azurewebsites.net
```

```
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

## Pruebas

Las pruebas usan [Pester 5](https://pester.dev) y no llaman a Azure ni a internet (todo se simula con `Mock`).

```powershell
Install-Module Pester -MinimumVersion 5.0 -Scope CurrentUser -Force -SkipPublisherCheck
Invoke-Pester .\tests -Output Detailed
```
