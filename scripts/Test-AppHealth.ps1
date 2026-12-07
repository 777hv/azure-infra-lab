<#
.SYNOPSIS
    Revisa si una aplicación web responde y cuánto tarda.
.DESCRIPTION
    Hace una petición GET a la URL. Devuelve código HTTP y tiempo de respuesta.
    Termina con código de salida 1 si la app no responde 2xx, para usarlo en pipelines o tareas programadas.
.EXAMPLE
    .\Test-AppHealth.ps1 -Url https://encuestas-777-ebfwazbjengahbf6.brazilsouth-01.azurewebsites.net
.EXAMPLE
    .\Test-AppHealth.ps1 -Url https://miapp.azurewebsites.net -Path /api/encuestas -TimeoutSec 10
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidatePattern('^https?://')]
    [string]$Url,

    [string]$Path = '/',

    [ValidateRange(1, 300)]
    [int]$TimeoutSec = 30
)

$destino = $Url.TrimEnd('/') + '/' + $Path.TrimStart('/')
$reloj = [System.Diagnostics.Stopwatch]::StartNew()

try {
    # UseBasicParsing: en Windows PowerShell 5.1 evita depender de Internet Explorer
    $respuesta = Invoke-WebRequest -Uri $destino -Method Get -TimeoutSec $TimeoutSec -UseBasicParsing
    $codigo = [int]$respuesta.StatusCode
    $detalle = 'OK'
}
catch {
    # En 5.1 Invoke-WebRequest lanza excepción con 4xx/5xx; el código viene en la respuesta del error
    $codigo = if ($_.Exception.Response) { [int]$_.Exception.Response.StatusCode } else { 0 }
    $detalle = $_.Exception.Message
}
$reloj.Stop()

$sano = $codigo -ge 200 -and $codigo -lt 300

[pscustomobject]@{
    Url        = $destino
    CodigoHttp = $codigo
    TiempoMs   = $reloj.ElapsedMilliseconds
    Sano       = $sano
    Detalle    = $detalle
}

exit $(if ($sano) { 0 } else { 1 })
