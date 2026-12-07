<#
.SYNOPSIS
    Muestra en vivo o descarga los logs de una app en Azure App Service.
.DESCRIPTION
    Usa Azure CLI. Requiere haber iniciado sesión con 'az login' y tener activado
    el registro de la aplicación en el App Service (ver README).
.EXAMPLE
    .\Get-AppLogs.ps1 -ResourceGroup rg-encuestas -AppName encuestas-777
    Muestra los logs en vivo (Ctrl+C para salir).
.EXAMPLE
    .\Get-AppLogs.ps1 -ResourceGroup rg-encuestas -AppName encuestas-777 -Download
    Descarga los logs en un .zip con fecha y hora.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$ResourceGroup,
    [Parameter(Mandatory)][string]$AppName,
    [switch]$Download,
    [string]$OutputFolder = '.\logs'
)

$ErrorActionPreference = 'Stop'

if (-not (Get-Command az -ErrorAction SilentlyContinue)) {
    throw 'No se encontró Azure CLI. Instálalo con: winget install Microsoft.AzureCLI'
}
az account show --only-show-errors *> $null
if ($LASTEXITCODE -ne 0) { throw 'No hay sesión en Azure. Ejecuta: az login' }

if ($Download) {
    New-Item -ItemType Directory -Path $OutputFolder -Force | Out-Null
    $archivo = Join-Path $OutputFolder ("{0}_{1:yyyyMMdd_HHmmss}.zip" -f $AppName, (Get-Date))
    az webapp log download --resource-group $ResourceGroup --name $AppName --log-file $archivo
    if ($LASTEXITCODE -ne 0) { throw "No se pudieron descargar los logs de $AppName" }
    Write-Host "Logs guardados en $archivo"
}
else {
    Write-Host "Logs en vivo de $AppName (Ctrl+C para salir)..."
    az webapp log tail --resource-group $ResourceGroup --name $AppName
}
