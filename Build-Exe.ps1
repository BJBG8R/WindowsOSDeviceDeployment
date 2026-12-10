<#
.SYNOPSIS
    Builds "DMBTC Device Deployment.exe" from WindowsOSDeviceDeployment.ps1.

.DESCRIPTION
    Compiles exe\Launcher.cs with the C# compiler that ships with Windows
    (.NET Framework 4), embedding the current WindowsOSDeviceDeployment.ps1.
    Run it again after every change to the script; the exe holds a copy.

    No administrator rights or extra tools are needed to build.
#>

$ErrorActionPreference = 'Stop'

$root   = $PSScriptRoot
$csc    = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$script = Join-Path $root 'WindowsOSDeviceDeployment.ps1'
$out    = Join-Path $root 'DMBTC Device Deployment.exe'

if (-not (Test-Path $csc)) { throw "C# compiler not found at $csc" }

# Refuse to package a script that does not parse.
$errors = $null
[void][System.Management.Automation.Language.Parser]::ParseFile($script, [ref]$null, [ref]$errors)
if ($errors) { throw "WindowsOSDeviceDeployment.ps1 has syntax errors:`n$($errors -join "`n")" }

& $csc /nologo /target:exe /optimize+ /platform:anycpu `
    "/out:$out" `
    "/win32manifest:$(Join-Path $root 'exe\app.manifest')" `
    "/resource:$script,WindowsOSDeviceDeployment.ps1" `
    (Join-Path $root 'exe\Launcher.cs')

if ($LASTEXITCODE -ne 0) { throw "Build failed (csc exit code $LASTEXITCODE)." }

Write-Host "Built $out" -ForegroundColor Green
