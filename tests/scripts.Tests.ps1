# Pruebas con Pester 5. Ejecutar desde la raíz del repo: Invoke-Pester .\tests
# No llaman a Azure ni a internet: Invoke-WebRequest y az se reemplazan con Mock.

BeforeAll {
    $scripts = Join-Path $PSScriptRoot '..\scripts'
    # az no tiene que estar instalado para las pruebas: se define vacío y luego se simula
    if (-not (Get-Command az -ErrorAction SilentlyContinue)) { function global:az { } }
}

Describe 'Test-AppHealth' {
    It 'marca la app como sana cuando responde 200' {
        Mock Invoke-WebRequest { [pscustomobject]@{ StatusCode = 200 } }

        $r = & "$scripts\Test-AppHealth.ps1" -Url 'https://ejemplo.azurewebsites.net/'

        $r.Sano | Should -BeTrue
        $r.CodigoHttp | Should -Be 200
        $r.Url | Should -Be 'https://ejemplo.azurewebsites.net/'
        $LASTEXITCODE | Should -Be 0
    }

    It 'une la URL y la ruta sin dobles barras' {
        Mock Invoke-WebRequest { [pscustomobject]@{ StatusCode = 200 } }

        $r = & "$scripts\Test-AppHealth.ps1" -Url 'https://ejemplo.net/' -Path '/api/encuestas'

        $r.Url | Should -Be 'https://ejemplo.net/api/encuestas'
    }

    It 'marca la app como caída y sale con código 1 si no hay respuesta' {
        Mock Invoke-WebRequest { throw 'No se puede resolver el nombre' }

        $r = & "$scripts\Test-AppHealth.ps1" -Url 'https://no-existe.azurewebsites.net'

        $r.Sano | Should -BeFalse
        $r.CodigoHttp | Should -Be 0
        $LASTEXITCODE | Should -Be 1
    }

    It 'rechaza una URL sin http/https' {
        { & "$scripts\Test-AppHealth.ps1" -Url 'ejemplo.net' } | Should -Throw
    }
}

Describe 'Set-AppState' {
    BeforeEach {
        Mock Get-Command { $true } -ParameterFilter { $Name -eq 'az' }
        Mock az { $global:LASTEXITCODE = 0; if ($args -contains 'show') { 'Running' } }
        Mock Write-Host { }
    }

    It 'con -WhatIf no detiene la app (modo de prueba)' {
        & "$scripts\Set-AppState.ps1" -ResourceGroup rg -AppName app -Action Stop -WhatIf

        Should -Invoke az -Times 0 -ParameterFilter { $args -contains 'stop' }
        Should -Invoke az -Times 1 -ParameterFilter { $args -contains 'show' }
    }

    It 'con -Confirm:$false ejecuta la acción y vuelve a leer el estado' {
        & "$scripts\Set-AppState.ps1" -ResourceGroup rg -AppName app -Action Restart -Confirm:$false

        Should -Invoke az -Times 1 -ParameterFilter { $args -contains 'restart' }
        Should -Invoke az -Times 2 -ParameterFilter { $args -contains 'show' }
    }

    It 'falla con un mensaje claro si la app no existe' {
        Mock az { $global:LASTEXITCODE = 3 }

        { & "$scripts\Set-AppState.ps1" -ResourceGroup rg -AppName nada -Action Start -Confirm:$false } |
            Should -Throw '*No se encontró la app*'
    }
}
