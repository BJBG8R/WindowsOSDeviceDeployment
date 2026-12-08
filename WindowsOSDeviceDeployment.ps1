#Requires -RunAsAdministrator
<#
.SYNOPSIS
    NUO Device Deployment Script

.DESCRIPTION
    Configures a Windows device: clears taskbar pins, collects user info,
    configures the preferred browser, adds NUO bookmarks (Chrome/Edge),
    installs Microsoft 365 Copilot, installs NaviGator Chat as a web app,
    installs Webex from Software Center, pins applications, configures Remote Desktop / laptop RDP access, and
    optionally opens biometric sign-in settings.

.NOTES
    Run as Administrator, signed in as the END USER (elevated with their own
    token). Per-user paths (LOCALAPPDATA, taskbar, browser profiles) resolve
    to the account running the script.

    Requires PowerShell 7. If started from Windows PowerShell 5.1 (for
    example via right-click > Run with PowerShell), it relaunches itself in
    PowerShell 7 in the same window. Keep this file parsable by 5.1 (no
    ternary, ?? or && operators) so that relaunch can run.
#>

# ---------------------------------------------------------------------------
# RELAUNCH IN POWERSHELL 7
# ---------------------------------------------------------------------------

if ($PSVersionTable.PSVersion.Major -lt 7) {
    $pwshPath = $null
    $pwshCmd  = Get-Command pwsh.exe -ErrorAction SilentlyContinue
    if ($pwshCmd) { $pwshPath = $pwshCmd.Source }
    elseif (Test-Path "$env:ProgramFiles\PowerShell\7\pwsh.exe") { $pwshPath = "$env:ProgramFiles\PowerShell\7\pwsh.exe" }

    if ($pwshPath) {
        Write-Host 'Relaunching in PowerShell 7...' -ForegroundColor Cyan
        & $pwshPath -NoProfile -ExecutionPolicy (Get-ExecutionPolicy) -File $PSCommandPath
        exit $LASTEXITCODE
    }

    Write-Host 'This script requires PowerShell 7, which is not installed on this computer.' -ForegroundColor Red
    Write-Host 'Install PowerShell 7, then run this script again.' -ForegroundColor Yellow
    Read-Host 'Press Enter to close this window' | Out-Null
    exit 1
}

$ErrorActionPreference = 'Stop'

trap {
    Write-Host "`nSCRIPT FAILED" -ForegroundColor Red
    Write-Host $_.Exception.Message -ForegroundColor Red
    Write-Host $_.ScriptStackTrace -ForegroundColor DarkGray
    Read-Host 'Press Enter to close this window' | Out-Null
    exit 1
}

# ---------------------------------------------------------------------------
# CONFIGURATION (edit data here, not logic below)
# ---------------------------------------------------------------------------

$Config = @{
    CopilotUrl   = 'https://go.microsoft.com/fwlink/?linkid=2325486'
    NaviGatorUrl = 'https://chat.ai.it.ufl.edu/'
    DomainPrefix = 'UFAD'
    DnsSuffix    = 'ad.ufl.edu'
    ZoomOrigin   = 'https://ufl.zoom.us'
    ZoomSchemes  = @('zoommtg', 'zoomus')
    # Same file as T:\Brian Buckley_Temp\NUO\...; the full network path is used
    # because mapped drive letters are often hidden from elevated sessions.
    WebexAppName = 'Cisco Webex - UF'   # name as listed in Software Center
    FirefoxBookmarksFile ='\\ad.ufl.edu\wcba\temp\Brian Buckley_Temp\NUO\Firefox NUO Bookmarks.html'
}

$NuoBookmarks = @(
    @{ Name = 'WCB IT Help';        Url = 'https://wcb.it.ufl.edu' }
    @{ Name = 'GatorMail';          Url = 'https://mail.ufl.edu' }
    @{ Name = 'Protect My Email';   Url = 'https://protectmyemail.ufl.edu' }
    @{ Name = 'UFIT Alerts';        Url = 'https://alerts.it.ufl.edu' }
    @{ Name = 'UFIT AI Services';   Url = 'https://ai.it.ufl.edu' }
    @{ Name = 'Fast Path Solutions';Url = 'https://fastpath.ufl.edu' }
    @{ Name = 'UF Data Guide';      Url = 'https://dataguide.research.ufl.edu' }
    @{ Name = 'Mobile GatorOne';    Url = 'https://m.gatorone.ufl.edu' }
)

$pf   = $env:ProgramFiles
$pf86 = ${env:ProgramFiles(x86)}
$lad  = $env:LOCALAPPDATA

$Browsers = @{
    '1' = @{
        Name = 'Google Chrome'; Exe = 'chrome.exe'; Process = 'chrome'
        RegisteredApp = 'Google.Chrome'
        Paths = @("$pf\Google\Chrome\Application\chrome.exe",
                  "$pf86\Google\Chrome\Application\chrome.exe",
                  "$lad\Google\Chrome\Application\chrome.exe")
        UserData = "$lad\Google\Chrome\User Data"
        BarName = 'Bookmarks bar'
    }
    '2' = @{
        Name = 'Mozilla Firefox'; Exe = 'firefox.exe'; Process = 'firefox'
        RegisteredApp = 'Mozilla.Firefox'
        Paths = @("$pf\Mozilla Firefox\firefox.exe",
                  "$pf86\Mozilla Firefox\firefox.exe")
        UserData = $null
    }
    '3' = @{
        Name = 'Microsoft Edge'; Exe = 'msedge.exe'; Process = 'msedge'
        RegisteredApp = 'Microsoft.MicrosoftEdge_8wekyb3d8bbwe!MicrosoftEdge'
        Paths = @("$pf\Microsoft\Edge\Application\msedge.exe",
                  "$pf86\Microsoft\Edge\Application\msedge.exe",
                  "$lad\Microsoft\Edge\Application\msedge.exe")
        UserData = "$lad\Microsoft\Edge\User Data"
        BarName = 'Favorites bar'
    }
}

# ---------------------------------------------------------------------------
# HELPER FUNCTIONS
# ---------------------------------------------------------------------------

function Write-Step {
    param([int]$Number, [string]$Title)
    Write-Host ''
    Write-Host ('-' * 44) -ForegroundColor Cyan
    Write-Host " Step ${Number}: $Title" -ForegroundColor Cyan
    Write-Host ('-' * 44) -ForegroundColor Cyan
}

function Write-Status {
    param([string]$Message, [ValidateSet('Info', 'Ok', 'Action', 'Skip')][string]$Type = 'Info')
    $color = @{ Info = 'Yellow'; Ok = 'Green'; Action = 'Magenta'; Skip = 'Yellow' }[$Type]
    $prefix = if ($Type -eq 'Ok') { '  [+] ' } else { '  ' }
    Write-Host "$prefix$Message" -ForegroundColor $color
}

function Pause-Script {
    param([string]$Message = 'Press Enter to continue...')
    Write-Host ''
    Read-Host $Message | Out-Null
}

function Read-Choice {
    param([string]$Prompt, [string[]]$Valid)
    do { $answer = (Read-Host $Prompt).Trim() } while ($answer -notin $Valid)
    $answer
}

function Read-YesNo {
    param([string]$Prompt)
    do { $answer = (Read-Host "$Prompt (Y/N)").Trim() } while ($answer -notmatch '^(y|yes|n|no)$')
    $answer -match '^y'
}

function Invoke-OptionalStep {
    <# Runs a non-critical step; a failure is reported but does not end the deployment. #>
    param([Parameter(Mandatory)][string]$Name, [Parameter(Mandatory)][scriptblock]$Action)
    try { . $Action }
    catch {
        Write-Warning "$Name failed: $($_.Exception.Message)"
        Write-Status 'Continuing with the remaining steps. Complete this one manually.' Action
    }
}

function Get-ChromiumProfileDir {
    <# The last-used profile from 'Local State', falling back to Default. #>
    param([hashtable]$Browser)
    $localState = Join-Path $Browser.UserData 'Local State'
    if (Test-Path $localState) {
        try {
            $lastUsed = (Get-Content $localState -Raw | ConvertFrom-Json).profile.last_used
            if ($lastUsed) {
                $dir = Join-Path $Browser.UserData $lastUsed
                if (Test-Path $dir) { return $dir }
            }
        }
        catch { }
    }
    Join-Path $Browser.UserData 'Default'
}

function Get-BrowserPath {
    param([hashtable]$Browser)
    $cmd = Get-Command $Browser.Exe -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $Browser.Paths | Where-Object { Test-Path $_ } | Select-Object -First 1
}

# Start-menu entries are enumerated once and cached; the cache is refreshed
# on a miss because freshly installed apps may not have appeared yet.
$script:StartItems = $null

function Get-StartMenuItems {
    param([switch]$Refresh)
    if ($Refresh -or -not $script:StartItems) {
        $folder = (New-Object -ComObject Shell.Application).NameSpace(
            'shell:::{4234d49b-0245-4df3-b780-3893943456e1}')
        if (-not $folder) { throw 'Could not access the Start menu applications folder.' }
        $script:StartItems = @($folder.Items())
    }
    $script:StartItems
}

function Pin-AppToTaskbar {
    param(
        # One or more candidate names, in order of preference. An exact name
        # match always wins over a partial one, so 'Outlook' does not pin
        # 'Outlook (new)' by accident.
        [Parameter(Mandatory)][string[]]$AppName,
        [int]$Retries = 3
    )

    $label = $AppName[0]
    try {
        for ($attempt = 1; $attempt -le $Retries; $attempt++) {
            $items = Get-StartMenuItems -Refresh:($attempt -gt 1)
            $match = $null
            foreach ($n in $AppName) {
                $match = $items | Where-Object { $_.Name -eq $n } | Select-Object -First 1
                if ($match) { break }
            }
            if (-not $match) {
                foreach ($n in $AppName) {
                    $match = $items | Where-Object { $_.Name -like "*$n*" } | Select-Object -First 1
                    if ($match) { break }
                }
            }

            if ($match) {
                $verb = $match.Verbs() | Where-Object { $_.Name -match 'Pin to tas&?kbar' } |
                    Select-Object -First 1
                if ($verb) {
                    $verb.DoIt()
                    Write-Status "Pinned '$($match.Name)' to the taskbar." Ok
                    return
                }
                Write-Warning "'$($match.Name)' was found but offers no 'Pin to taskbar' action. Pin it manually."
                return
            }
            if ($attempt -lt $Retries) { Start-Sleep -Seconds 3 }
        }
        Write-Warning "Could not find '$label' in the Start menu. Pin it manually if necessary."
    }
    catch {
        Write-Warning "Could not pin '${label}': $($_.Exception.Message)"
    }
}

function ConvertTo-ChromiumTime {
    # Microseconds since 1601-01-01 UTC, as a string.
    [string]([DateTime]::UtcNow.ToFileTimeUtc() / 10)
}

function Get-ChromiumMaxBookmarkId {
    param($Node)
    $max = 0L
    if ($Node.id) { $max = [int64]$Node.id }
    foreach ($child in @($Node.children)) {
        if ($child) { $max = [Math]::Max($max, (Get-ChromiumMaxBookmarkId $child)) }
    }
    $max
}

function Write-JsonNoBom {
    param([string]$Path, $Object)
    $json = $Object | ConvertTo-Json -Depth 50 -Compress
    [IO.File]::WriteAllText($Path, $json, (New-Object Text.UTF8Encoding $false))
}

function Add-NuoBookmarksToChromium {
    <# Works for Chrome and Edge (same profile format). #>
    param(
        [Parameter(Mandatory)][hashtable]$Browser,
        [Parameter(Mandatory)][array]$Bookmarks
    )

    $profileDir      = Get-ChromiumProfileDir $Browser
    $bookmarksFile   = Join-Path $profileDir 'Bookmarks'
    $preferencesFile = Join-Path $profileDir 'Preferences'

    if (-not (Test-Path $bookmarksFile)) {
        Write-Warning "$($Browser.Name) has no Bookmarks file yet. Launch it once and sign in, then re-run this step."
        return
    }

    # The browser rewrites these files on exit, so it must be closed first.
    if (Get-Process -Name $Browser.Process -ErrorAction SilentlyContinue) {
        Write-Status "$($Browser.Name) must close to add the NUO folder." Action
        Pause-Script "Press Enter to close $($Browser.Name) and continue..."
        Get-Process -Name $Browser.Process -ErrorAction SilentlyContinue | Stop-Process -Force
        Wait-Process -Name $Browser.Process -Timeout 15 -ErrorAction SilentlyContinue
    }

    $json = Get-Content $bookmarksFile -Raw | ConvertFrom-Json
    $bar  = $json.roots.bookmark_bar
    $now  = ConvertTo-ChromiumTime
    $nextId = 1 + [Math]::Max(
        (Get-ChromiumMaxBookmarkId $json.roots.bookmark_bar),
        [Math]::Max((Get-ChromiumMaxBookmarkId $json.roots.other),
                    (Get-ChromiumMaxBookmarkId $json.roots.synced)))

    $folder = @($bar.children) | Where-Object { $_.type -eq 'folder' -and $_.name -eq 'NUO' } |
        Select-Object -First 1

    if (-not $folder) {
        $folder = [PSCustomObject]@{
            children = @(); date_added = $now; date_modified = $now
            guid = [guid]::NewGuid().ToString(); id = [string]$nextId++
            name = 'NUO'; type = 'folder'
        }
        $bar.children = @($bar.children) + $folder
    }

    # Browsers store 'https://host' as 'https://host/', so compare without the
    # trailing slash; otherwise every re-run would add duplicates.
    $existingUrls = @($folder.children) | ForEach-Object { "$($_.url)".TrimEnd('/') }
    $added = 0
    foreach ($b in $Bookmarks) {
        if ($b.Url.TrimEnd('/') -in $existingUrls) { continue }
        $folder.children = @($folder.children) + [PSCustomObject]@{
            date_added = $now; guid = [guid]::NewGuid().ToString()
            id = [string]$nextId++; name = $b.Name; type = 'url'; url = $b.Url
        }
        $added++
    }

    # The checksum is regenerated by the browser on next launch.
    $json.PSObject.Properties.Remove('checksum')
    Copy-Item -Path $bookmarksFile -Destination "$bookmarksFile.nuo-backup" -Force
    Write-JsonNoBom -Path $bookmarksFile -Object $json
    Write-Status "$added NUO bookmark(s) added to $($Browser.Name)." Ok

    # Show the bookmarks bar on all tabs.
    if (Test-Path $preferencesFile) {
        $prefs = Get-Content $preferencesFile -Raw | ConvertFrom-Json
        if (-not $prefs.bookmark_bar) {
            $prefs | Add-Member -NotePropertyName bookmark_bar -NotePropertyValue ([PSCustomObject]@{}) -Force
        }
        $prefs.bookmark_bar | Add-Member -NotePropertyName show_on_all_tabs -NotePropertyValue $true -Force
        Write-JsonNoBom -Path $preferencesFile -Object $prefs
        Write-Status "$($Browser.Name) bookmarks bar enabled." Ok
    }
}

function Set-ZoomLinkPolicy {
    <# Lets the browser open Zoom meeting links without the "Always allow"
       prompt, using a machine-wide browser policy. Returns $true on success.
       An existing value (for example from Group Policy or Intune) is left
       alone, and the caller falls back to the manual prompt. #>
    param([Parameter(Mandatory)][string]$BrowserChoice)

    switch ($BrowserChoice) {
        { $_ -in '1', '3' } {
            # Chrome / Edge: AutoLaunchProtocolsFromOrigins
            $key = if ($_ -eq '1') { 'HKLM:\SOFTWARE\Policies\Google\Chrome' }
                   else            { 'HKLM:\SOFTWARE\Policies\Microsoft\Edge' }
            $name  = 'AutoLaunchProtocolsFromOrigins'
            $value = ConvertTo-Json -Compress -InputObject @(
                foreach ($scheme in $Config.ZoomSchemes) {
                    [ordered]@{ protocol = $scheme; allowed_origins = @($Config.ZoomOrigin) }
                })
        }
        '2' {
            # Firefox: Handlers (per link type; Firefox cannot limit it to one site)
            $key     = 'HKLM:\SOFTWARE\Policies\Mozilla\Firefox'
            $name    = 'Handlers'
            $schemes = [ordered]@{}
            foreach ($scheme in $Config.ZoomSchemes) {
                $schemes[$scheme] = [ordered]@{ action = 'useSystemDefault'; ask = $false }
            }
            $value = ConvertTo-Json -Compress -Depth 5 -InputObject @{ schemes = $schemes }
        }
    }

    try {
        $existing = (Get-ItemProperty -Path $key -Name $name -ErrorAction SilentlyContinue).$name
        if ($existing -and $existing -ne $value) {
            Write-Warning "$name is already set on this computer (likely by Group Policy or Intune); not changing it."
            return $false
        }
        if (-not (Test-Path $key)) { New-Item -Path $key -Force | Out-Null }
        Set-ItemProperty -Path $key -Name $name -Value $value -Type String
        Write-Status "Zoom links from $($Config.ZoomOrigin) will open without a prompt (policy $name)." Ok
        Write-Status 'The setting takes effect the next time the browser starts.'
        return $true
    }
    catch {
        Write-Warning "Could not set the Zoom link policy: $($_.Exception.Message)"
        return $false
    }
}

function Set-DefaultBrowser {
    param([hashtable]$Browser)
    Write-Host "`nOpening Default Apps for $($Browser.Name)..." -ForegroundColor Magenta
    Start-Process "ms-settings:defaultapps?registeredAppUser=$($Browser.RegisteredApp)"
    Write-Host "`nACTION REQUIRED: Click 'Set default' for $($Browser.Name)." -ForegroundColor Yellow
    Pause-Script "Press Enter after clicking 'Set default' for $($Browser.Name)..."
}

function Start-CopilotDownload {
    <# Starts the installer download in the background so it runs while the
       tech works through the interactive steps. #>
    $dir  = Join-Path $env:TEMP 'M365CopilotInstall'
    $file = Join-Path $dir 'M365CopilotDesktopInstaller.exe'
    New-Item -Path $dir -ItemType Directory -Force | Out-Null

    # A thread job runs in this process: no second PowerShell to start up.
    $job = Start-ThreadJob -ArgumentList $Config.CopilotUrl, $file -ScriptBlock {
        param($Url, $OutFile)
        $ProgressPreference = 'SilentlyContinue'
        Invoke-WebRequest -Uri $Url -OutFile $OutFile -ErrorAction Stop
    }
    [PSCustomObject]@{ Job = $job; File = $file; Dir = $dir }
}

function Install-Microsoft365Copilot {
    param([Parameter(Mandatory)]$Download)
    $file = $Download.File

    try {
        if ($Download.Job.State -eq 'Running') { Write-Status 'Waiting for the Microsoft 365 Copilot download to finish...' }
        Wait-Job -Job $Download.Job | Out-Null
        Receive-Job -Job $Download.Job -ErrorAction Stop | Out-Null
        if ($Download.Job.State -ne 'Completed' -or -not (Test-Path $file)) {
            throw 'The Microsoft 365 Copilot download did not complete.'
        }

        Write-Status 'Running the Microsoft 365 Copilot installer...'
        $p = Start-Process -FilePath $file -ArgumentList '--quiet', '--start', '-p' -Wait -PassThru
        if ($p.ExitCode -ne 0) {
            throw "Microsoft 365 Copilot installation failed with exit code $($p.ExitCode)."
        }
        Write-Status 'Microsoft 365 Copilot installation completed.' Ok
    }
    finally {
        Remove-Job -Job $Download.Job -Force -ErrorAction SilentlyContinue
        Remove-Item -Path $Download.Dir -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Install-NaviGatorChatWebApp {
    param([hashtable]$Browser, [string]$BrowserChoice)

    $path = Get-BrowserPath $Browser
    if (-not $path) { throw "$($Browser.Name) could not be found on this computer." }

    $url = $Config.NaviGatorUrl
    Write-Status "Installing NaviGator Chat as a web app in $($Browser.Name)..."

    switch ($BrowserChoice) {
        '1' {
            # --app only opens a window; it does not create the Start-menu
            # entry that pinning needs, so the install itself is manual.
            Start-Process -FilePath $path -ArgumentList $url
            Write-Status "In Chrome, open the menu > Cast, save, and share > Install page as app." Action
            Pause-Script 'Press Enter after NaviGator Chat is installed...'
        }
        '2' {
            Start-Process -FilePath $path -ArgumentList $url
            Write-Warning 'Firefox does not support command-line web-app installation.'
            Write-Status 'Install the site as an app manually from the Firefox menu if needed.' Action
        }
        '3' {
            # No -Wait: Edge keeps running after the install, so waiting on it
            # would hang the script until Edge was closed.
            Start-Process -FilePath $path -ArgumentList "--install-app=$url"
            Write-Status 'Confirm the install prompt in Edge if one appears.' Action
            Pause-Script 'Press Enter after NaviGator Chat is installed...'
        }
    }

    Pin-AppToTaskbar -AppName 'NaviGator Chat'
}

function Test-WebexInstalled {
    <# True if Webex appears in Programs and Features (machine or user install). #>
    $keys = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
            'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
            'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
    [bool](Get-ItemProperty -Path $keys -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -match '^(Cisco )?Webex' })
}

function Get-SoftwareCenterApp {
    <# Looks up an application in Software Center (Configuration Manager client).
       An app can be listed twice, for the machine and for the user; the machine
       entry is preferred because this script runs as administrator. #>
    param([Parameter(Mandatory)][string]$Name)
    Get-CimInstance -Namespace 'root\ccm\ClientSDK' -ClassName CCM_Application -ErrorAction Stop |
        Where-Object { $_.Name -eq $Name } |
        Sort-Object { -not $_.IsMachineTarget } |
        Select-Object -First 1
}

function Start-SoftwareCenterInstall {
    <# Asks Software Center to install an app. Returns immediately; the install
       continues in the background. Use Wait-SoftwareCenterInstall to wait. #>
    param([Parameter(Mandatory)][string]$Name)
    $app = Get-SoftwareCenterApp -Name $Name
    if (-not $app) { throw "'$Name' is not available in Software Center on this computer." }
    if ($app.InstallState -eq 'Installed') { return $app }

    $result = Invoke-CimMethod -Namespace 'root\ccm\ClientSDK' -ClassName CCM_Application -MethodName Install -Arguments @{
        Id                = $app.Id
        Revision          = $app.Revision
        IsMachineTarget   = $app.IsMachineTarget
        EnforcePreference = [uint32]0       # install now
        Priority          = 'High'
        IsRebootIfNeeded  = $false          # never restart the computer mid-deployment
    }
    if ($result.ReturnValue -ne 0) {
        throw "Software Center did not accept the install request for '$Name' (code $($result.ReturnValue))."
    }
    $app
}

function Wait-SoftwareCenterInstall {
    param([Parameter(Mandatory)]$App, [int]$TimeoutMinutes = 30)
    $deadline = (Get-Date).AddMinutes($TimeoutMinutes)
    try {
        while ((Get-Date) -lt $deadline) {
            $current = Get-SoftwareCenterApp -Name $App.Name
            if ($current.InstallState -eq 'Installed') { return }
            if ($current.InstallState -eq 'Error' -or $current.EvaluationState -eq 13) {
                throw "Software Center reported an error installing '$($App.Name)' (error code $($current.ErrorCode))."
            }
            if ($current.EvaluationState -in 8, 9, 10) {
                Write-Warning "'$($App.Name)' needs a restart to finish installing. Restart after the deployment."
                return
            }
            Write-Host '.' -NoNewline -ForegroundColor Yellow
            Start-Sleep -Seconds 10
        }
        throw "Timed out after $TimeoutMinutes minutes waiting for '$($App.Name)' to install."
    }
    finally { Write-Host '' }
}

function Add-RemoteDesktopUser {
    param([Parameter(Mandatory)][string]$Username)
    $member = "$($Config.DomainPrefix)\$Username"
    try {
        # Well-known SID of 'Remote Desktop Users': works on any OS language.
        Add-LocalGroupMember -SID 'S-1-5-32-555' -Member $member -ErrorAction Stop
        Write-Status "Added $member to Remote Desktop Users." Ok
    }
    catch [Microsoft.PowerShell.Commands.MemberExistsException] {
        Write-Status "$member is already in Remote Desktop Users." Ok
    }
    catch {
        Write-Warning "Could not add $member to Remote Desktop Users: $($_.Exception.Message)"
    }
}

# ---------------------------------------------------------------------------
# BANNER + STEP 1 – CLEAR THE TASKBAR
# ---------------------------------------------------------------------------

Write-Host ('=' * 44) -ForegroundColor Cyan
Write-Host '   NUO Device Deployment Script' -ForegroundColor Cyan
Write-Host ('=' * 44) -ForegroundColor Cyan

# Download now; it finishes in the background during the interactive steps.
$copilotDownload = Start-CopilotDownload

# Start the Webex install too; Software Center installs it in the background
# and step 9 waits for it. A failure here is reported in step 9.
$webexInstall = $null
$webexError   = $null
try {
    if (-not (Test-WebexInstalled)) { $webexInstall = Start-SoftwareCenterInstall -Name $Config.WebexAppName }
}
catch { $webexError = $_.Exception.Message }

Write-Step 1 'Clearing the Taskbar'

$shellDir   = Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Shell'
$layoutPath = Join-Path $shellDir 'LayoutModification.xml'
New-Item -Path $shellDir -ItemType Directory -Force | Out-Null

@'
<?xml version="1.0" encoding="utf-8"?>
<LayoutModificationTemplate
    xmlns="http://schemas.microsoft.com/Start/2014/LayoutModification"
    xmlns:defaultlayout="http://schemas.microsoft.com/Start/2014/FullDefaultLayout"
    xmlns:start="http://schemas.microsoft.com/Start/2014/StartLayout"
    xmlns:taskbar="http://schemas.microsoft.com/Start/2014/TaskbarLayout"
    Version="1">
  <CustomTaskbarLayoutCollection PinListPlacement="Replace">
    <defaultlayout:TaskbarLayout>
      <taskbar:TaskbarPinList>
      </taskbar:TaskbarPinList>
    </defaultlayout:TaskbarLayout>
  </CustomTaskbarLayoutCollection>
</LayoutModificationTemplate>
'@ | Set-Content -Path $layoutPath -Encoding UTF8 -Force
Write-Status 'Taskbar layout cleared.' Ok

# Restarting explorer relaunches it automatically; start it only if it didn't.
Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
$deadline = (Get-Date).AddSeconds(15)
while (-not (Get-Process -Name explorer -ErrorAction SilentlyContinue) -and (Get-Date) -lt $deadline) {
    Start-Sleep -Milliseconds 500
}
if (-not (Get-Process -Name explorer -ErrorAction SilentlyContinue)) { Start-Process explorer.exe }
Start-Sleep -Seconds 2
Write-Status 'Explorer restarted.' Ok

# ---------------------------------------------------------------------------
# STEP 2 – USER INFORMATION
# ---------------------------------------------------------------------------

Write-Step 2 'User Information'

$userGatorlink = [Environment]::UserName
do { $techGatorlink = (Read-Host "Enter the TECH's Gatorlink username").Trim() } while (-not $techGatorlink)
$techAdmAccount = "adm-$techGatorlink"

Write-Host ''
Write-Status "User    : $userGatorlink"
Write-Status "Tech    : $techGatorlink"
Write-Status "Tech ADM: $techAdmAccount"

# ---------------------------------------------------------------------------
# STEP 3 – PREFERRED BROWSER
# ---------------------------------------------------------------------------

Write-Step 3 'Browser Setup'

$browserChoice = Read-Choice "What is the user's preferred browser? (1=Google Chrome, 2=Firefox, 3=Edge)" $Browsers.Keys
$browser       = $Browsers[$browserChoice]

Set-DefaultBrowser -Browser $browser

Write-Status "Pinning $($browser.Name) to the taskbar..."
Pin-AppToTaskbar -AppName $browser.Name

if ($browserChoice -in '1', '2') {
    Write-Host "`nAsk the user to sign in to $($browser.Name) synchronization." -ForegroundColor Magenta
    Pause-Script 'Press Enter after browser synchronization is configured...'
}

Write-Status 'Allowing ufl.zoom.us to open Zoom meeting links...'
if (-not (Set-ZoomLinkPolicy -BrowserChoice $browserChoice)) {
    Write-Host "`nIn $($browser.Name), open a Zoom meeting link and allow ufl.zoom.us to open Zoom links." -ForegroundColor Magenta
    Pause-Script 'Press Enter after the Zoom link preference is configured...'
}

# ---------------------------------------------------------------------------
# STEP 4 – NUO BOOKMARKS
# ---------------------------------------------------------------------------

Write-Step 4 'NUO Bookmarks'

if (Read-YesNo 'Would you like to add NUO bookmarks to the browser?') {
    if ($browser.UserData) {
        Invoke-OptionalStep 'Adding NUO bookmarks' {
            Add-NuoBookmarksToChromium -Browser $browser -Bookmarks $NuoBookmarks
        }
    }
    else {
        # Firefox: the tech imports a prepared bookmarks file in the Library window.
        $importFile = $Config.FirefoxBookmarksFile

        $firefoxPath = Get-BrowserPath $browser
        if ($firefoxPath) {
            Start-Process -FilePath $firefoxPath -ArgumentList '-chrome', 'chrome://browser/content/places/places.xhtml'
            Write-Status 'Opened the Firefox bookmark manager (Library).' Ok
        }
        else {
            Write-Warning 'Firefox could not be found. Open its bookmark manager with Ctrl+Shift+O.'
        }

        if (Test-Path -LiteralPath $importFile) {
            Set-Clipboard -Value $importFile
            Write-Status 'In the Library window, choose Import and Backup > Import Bookmarks from HTML...' Action
            Write-Status 'Select this file (its path is on the clipboard; paste it into the File name box):' Action
            Write-Host "  $importFile" -ForegroundColor White
            Pause-Script 'Press Enter after the NUO bookmarks have been imported...'
        }
        else {
            # Fallback: the file share is unavailable, so list the bookmarks to add by hand.
            Write-Warning "Could not reach $importFile. Add these bookmarks manually instead:"
            $NuoBookmarks | ForEach-Object { Write-Host "  $($_.Name): $($_.Url)" -ForegroundColor White }
            Pause-Script "Press Enter after adding the $($browser.Name) bookmarks manually..."
        }
    }
}
else {
    Write-Status 'Skipping NUO bookmarks.' Skip
}

# ---------------------------------------------------------------------------
# STEP 5 – MICROSOFT 365 COPILOT
# ---------------------------------------------------------------------------

Write-Step 5 'Microsoft 365 Copilot'
Invoke-OptionalStep 'Microsoft 365 Copilot installation' {
    Install-Microsoft365Copilot -Download $copilotDownload
    Pin-AppToTaskbar -AppName 'Microsoft 365 Copilot'
}

# ---------------------------------------------------------------------------
# STEP 6 – NAVIGATOR CHAT
# ---------------------------------------------------------------------------

Write-Step 6 'NaviGator Chat'
Invoke-OptionalStep 'NaviGator Chat installation' {
    Install-NaviGatorChatWebApp -Browser $browser -BrowserChoice $browserChoice
}

# ---------------------------------------------------------------------------
# STEPS 7-10 – OFFICE / COLLABORATION APPS
# ---------------------------------------------------------------------------

Write-Step 7 'Outlook Version'
$outlookChoice = Read-Choice 'Does the user prefer Outlook (New) or Outlook (Classic)? (1=New, 2=Classic)' '1', '2'
if ($outlookChoice -eq '1') { Pin-AppToTaskbar -AppName 'Outlook (new)' }
else                        { Pin-AppToTaskbar -AppName 'Outlook (classic)', 'Outlook' }

Write-Step 8 'Pinning OneNote and Teams'
'OneNote', 'Microsoft Teams' | ForEach-Object { Pin-AppToTaskbar -AppName $_ }

Write-Step 9 'Webex'
try {
    if ($webexError) { throw $webexError }
    if ($webexInstall) {
        Write-Status "Waiting for Software Center to finish installing $($Config.WebexAppName)..."
        Wait-SoftwareCenterInstall -App $webexInstall
        Write-Status 'Webex is installed.' Ok
    }
    else {
        Write-Status 'Webex is already installed.' Ok
    }
}
catch {
    # Fallback: the tech installs it by hand.
    Write-Warning "Webex could not be installed automatically: $($_.Exception.Message)"
    Write-Status "Install '$($Config.WebexAppName)' from Software Center." Action
    try { Start-Process 'softwarecenter:Page=AvailableSoftware' } catch { }
    Pause-Script 'Press Enter after Webex has been installed...'
}
Pin-AppToTaskbar -AppName 'Webex' -Retries 5

Write-Step 10 'Pinning Zoom Workplace'
Pin-AppToTaskbar -AppName 'Zoom Workplace'

# ---------------------------------------------------------------------------
# STEP 11 – DEVICE TYPE CONFIGURATION
# ---------------------------------------------------------------------------

Write-Step 11 'Device Type Configuration'

$deviceType = Read-Choice 'Is this a Desktop or Laptop? (1=Desktop, 2=Laptop)' '1', '2'

if ($deviceType -eq '1') {
    Write-Status 'Enabling Remote Desktop...'
    Set-ItemProperty -Path 'HKLM:\System\CurrentControlSet\Control\Terminal Server' `
        -Name fDenyTSConnections -Value 0
    Enable-NetFirewallRule -Group '@FirewallAPI.dll,-28752'   # 'Remote Desktop', any OS language
    Write-Status 'Remote Desktop enabled.' Ok

    Write-Status 'Adding Remote Desktop users...'
    $userGatorlink, $techGatorlink, $techAdmAccount | ForEach-Object { Add-RemoteDesktopUser -Username $_ }

    do { $rdpFilePath = (Read-Host 'Enter the full path for the RDP file').Trim('"', ' ') } while (-not $rdpFilePath)

    $rdpDir = Split-Path $rdpFilePath -Parent
    if ($rdpDir -and -not (Test-Path $rdpDir)) { New-Item -Path $rdpDir -ItemType Directory -Force | Out-Null }

    @"
screen mode id:i:2
use multimon:i:0
desktopwidth:i:1920
desktopheight:i:1080
session bpp:i:32
compression:i:1
keyboardhook:i:2
audiocapturemode:i:0
videoplaybackmode:i:1
connection type:i:7
networkautodetect:i:1
bandwidthautodetect:i:1
displayconnectionbar:i:1
enableworkspacereconnect:i:0
disable wallpaper:i:0
allow font smoothing:i:0
disable full window drag:i:1
disable menu anims:i:1
bitmapcachepersistenable:i:1
full address:s:$env:COMPUTERNAME.$($Config.DnsSuffix)
username:s:$($Config.DomainPrefix)\$userGatorlink
audiomode:i:0
redirectprinters:i:1
redirectclipboard:i:1
autoreconnection enabled:i:1
authentication level:i:2
prompt for credentials:i:0
negotiate security layer:i:1
"@ | Set-Content -Path $rdpFilePath -Encoding ASCII

    Write-Status "RDP file saved to $rdpFilePath" Ok
}
else {
    Write-Status 'Pinning Cisco Secure Client...'
    Pin-AppToTaskbar -AppName 'Cisco Secure Client'

    do { $desktopName = (Read-Host "Enter the user's Warrington-managed desktop computer name").Trim() } while (-not $desktopName)

    $rdpPath = Join-Path $env:TEMP 'NUO_RDP_Setup.rdp'
    @"
full address:s:$desktopName.$($Config.DnsSuffix)
username:s:$($Config.DomainPrefix)\$userGatorlink
prompt for credentials:i:1
"@ | Set-Content -Path $rdpPath -Encoding ASCII

    Start-Process -FilePath mstsc.exe -ArgumentList "`"$rdpPath`""
    Write-Status 'Remote Desktop Connection launched.' Ok
    Pause-Script 'Press Enter after the Remote Desktop window opens...'
}

# ---------------------------------------------------------------------------
# STEP 12 – BIOMETRIC SIGN-IN
# ---------------------------------------------------------------------------

Write-Step 12 'Biometric Sign-In'

if (Read-YesNo 'Would the user like facial or fingerprint recognition?') {
    Start-Process 'ms-settings:signinoptions'
    Write-Status 'Sign-in options opened.' Ok
}
else {
    Write-Status 'Skipping biometric setup.' Skip
}

# ---------------------------------------------------------------------------
# COMPLETE
# ---------------------------------------------------------------------------

Write-Host ''
Write-Host ('=' * 44) -ForegroundColor Green
Write-Host '   Device Deployment Complete!' -ForegroundColor Green
Write-Host ('=' * 44) -ForegroundColor Green
Write-Host ''
Read-Host 'Deployment finished. Press Enter to close this window' | Out-Null
