@echo off
rem ==========================================================================
rem  Run DMBTC Deployment.cmd
rem  Double-click to run the DMBTC Device Deployment Script as administrator.
rem  Keep this file in the same folder as WindowsOSDeviceDeployment.ps1.
rem
rem  - If it was opened through a mapped drive (for example T:), the script's
rem    path is changed to its \\server\share form, because administrator
rem    windows cannot see mapped drives.
rem  - Runs the script in PowerShell 7 if installed, otherwise in Windows
rem    PowerShell (which hands it over to PowerShell 7 itself).
rem ==========================================================================
setlocal
set "DMBTC_SCRIPT=%~dp0WindowsOSDeviceDeployment.ps1"

if not exist "%DMBTC_SCRIPT%" (
    echo Could not find WindowsOSDeviceDeployment.ps1 next to this launcher:
    echo   %~dp0
    pause
    exit /b 1
)

powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference = 'Stop'; try { $item = Get-Item -LiteralPath $env:DMBTC_SCRIPT; $path = $item.FullName; $root = $item.PSDrive.DisplayRoot; if ($root -like '\\*') { $path = $root.TrimEnd('\') + $path.Substring(2) }; $exe = 'powershell.exe'; if (Get-Command pwsh.exe -ErrorAction SilentlyContinue) { $exe = 'pwsh.exe' }; Start-Process -FilePath $exe -Verb RunAs -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -File ' + [char]34 + $path + [char]34) } catch { Write-Host ('Could not start the deployment script: ' + $_.Exception.Message) -ForegroundColor Red; Read-Host 'Press Enter to close' }"
