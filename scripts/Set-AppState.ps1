<#
.SYNOPSIS
    Inicia, detiene o reinicia una app de Azure App Service.
.DESCRIPTION
    Pide confirmación antes de actuar. Con -WhatIf solo muestra lo que haría (modo de prueba).
    Muestra el estado antes y después del cambio.
.EXAMPLE
    .\Set-AppState.ps1 -ResourceGroup rg-encuestas -AppName encuestas-777 -Action Restart -WhatIf
.EXAMPLE
    .\Set-AppState.ps1 -ResourceGroup rg-encuestas -AppName encuestas-777 -Action Stop
#>
# ConfirmImpact High: PowerShell pide confirmación siempre, salvo que se pase -Confirm:$false
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
param(
    [Parameter(Mandatory)][string]$ResourceGroup,
    [Parameter(Mandatory)][string]$AppName,
    [Parameter(Mandatory)][ValidateSet('Start', 'Stop', 'Restart')][string]$Action
)

$ErrorActionPreference = 'Stop'

if (-not (Get-Command az -ErrorAction SilentlyContinue)) {
    throw 'No se encontró Azure CLI. Instálalo con: winget install Microsoft.AzureCLI'
}

function Get-EstadoApp {
    $estado = az webapp show --resource-group $ResourceGroup --name $AppName --query state --output tsv
    if ($LASTEXITCODE -ne 0) { throw "No se encontró la app $AppName en $ResourceGroup (o no hay sesión: az login)" }
    $estado
}

Write-Host "Estado actual de ${AppName}: $(Get-EstadoApp)"

if ($PSCmdlet.ShouldProcess("$AppName ($ResourceGroup)", $Action)) {
    az webapp $Action.ToLower() --resource-group $ResourceGroup --name $AppName
    if ($LASTEXITCODE -ne 0) { throw "Falló la acción $Action en $AppName" }
    Write-Host "Estado nuevo de ${AppName}: $(Get-EstadoApp)"
}
