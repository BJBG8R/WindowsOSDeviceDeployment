#Requires -RunAsAdministrator
<#
.SYNOPSIS
    DMBTC Device Deployment Script

.DESCRIPTION
    Configures a Windows device: sets the taskbar pins, collects user info,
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
    # Taskbar layout written at the end and applied by policy at next sign-in.
    TaskbarLayoutFile = "$env:LOCALAPPDATA\NUO\TaskbarLayout.xml"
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
        StartName = 'Google Chrome'                 # name in the Start menu
        RegisteredAppPattern = '^Google Chrome'     # name in RegisteredApplications
        SyncUrl = 'chrome://settings/syncSetup'
        Paths = @("$pf\Google\Chrome\Application\chrome.exe",
                  "$pf86\Google\Chrome\Application\chrome.exe",
                  "$lad\Google\Chrome\Application\chrome.exe")
        UserData = "$lad\Google\Chrome\User Data"
        PolicyKey = 'HKLM:\SOFTWARE\Policies\Google\Chrome'
        # Names of the three top-level bookmark folders (bar, other, mobile).
        RootNames = @('Bookmarks bar', 'Other bookmarks', 'Mobile bookmarks')
    }
    '2' = @{
        Name = 'Mozilla Firefox'; Exe = 'firefox.exe'; Process = 'firefox'
        StartName = 'Firefox'
        RegisteredAppPattern = '^Firefox-'          # e.g. Firefox-308046B0AF4A39CB (varies by install)
        SyncUrl = 'about:preferences#sync'
        Paths = @("$pf\Mozilla Firefox\firefox.exe",
                  "$pf86\Mozilla Firefox\firefox.exe")
        UserData = $null
    }
    '3' = @{
        Name = 'Microsoft Edge'; Exe = 'msedge.exe'; Process = 'msedge'
        StartName = 'Microsoft Edge'
        RegisteredAppPattern = '^Microsoft Edge$'
        SyncUrl = $null                             # Edge signs in with the Windows account
        Paths = @("$pf\Microsoft\Edge\Application\msedge.exe",
                  "$pf86\Microsoft\Edge\Application\msedge.exe",
                  "$lad\Microsoft\Edge\Application\msedge.exe")
        UserData = "$lad\Microsoft\Edge\User Data"
        PolicyKey = 'HKLM:\SOFTWARE\Policies\Microsoft\Edge'
        RootNames = @('Favorites bar', 'Other favorites', 'Mobile favorites')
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
    $color = @{ Info = 'Yellow'; Ok = 'Green'; Action = 'Cyan'; Skip = 'Yellow' }[$Type]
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

# ---------------------------------------------------------------------------
# TASKBAR PINS
# Windows 11 does not let scripts pin apps directly. Instead, each step adds
# its app to a list here, and the last step writes the list as a taskbar
# layout and applies it with the 'Start Layout' policy for this user. Windows
# applies it at the user's next sign-in.
# ---------------------------------------------------------------------------

$script:TaskbarPins = [System.Collections.Generic.List[object]]::new()

# File Explorer is always present and goes first, so it is the left-most pin.
# Pins appear in the order they are added.
$script:TaskbarPins.Add([PSCustomObject]@{
    Name = 'File Explorer'; AppID = 'Microsoft.Windows.Explorer'; Kind = 'Id'; Value = 'Microsoft.Windows.Explorer'
})

function Find-StartMenuShortcut {
    <# The Start-menu .lnk for an app name, for apps that have no app ID. #>
    param([string]$Name)
    $roots = "$env:ProgramData\Microsoft\Windows\Start Menu\Programs",
             "$env:APPDATA\Microsoft\Windows\Start Menu\Programs"
    Get-ChildItem -Path $roots -Filter '*.lnk' -Recurse -ErrorAction SilentlyContinue |
        Where-Object { $_.BaseName -eq $Name } |
        Select-Object -First 1 -ExpandProperty FullName
}

function Add-TaskbarPin {
    param(
        # Candidate Start-menu names, in order of preference. An exact name
        # match always wins over a partial one.
        [Parameter(Mandatory)][string[]]$AppName,
        # Optional filters on the app's ID, to pick the right app when names
        # are ambiguous (e.g. new vs classic Outlook).
        [string]$AppIdLike = '*',
        [string[]]$AppIdNotLike,
        [int]$Retries = 3
    )

    $label = $AppName[0]
    try {
        for ($attempt = 1; $attempt -le $Retries; $attempt++) {
            $apps = @(Get-StartApps | Where-Object {
                $id = $_.AppID
                $id -like $AppIdLike -and -not ($AppIdNotLike | Where-Object { $id -like $_ })
            })
            $match = $null
            foreach ($n in $AppName) {
                $match = $apps | Where-Object { $_.Name -eq $n } | Select-Object -First 1
                if ($match) { break }
            }
            if (-not $match) {
                foreach ($n in $AppName) {
                    $match = $apps | Where-Object { $_.Name -like "*$n*" } | Select-Object -First 1
                    if ($match) { break }
                }
            }

            if ($match) {
                if ($script:TaskbarPins.AppID -contains $match.AppID) { return }
                # Packaged apps ('...!App') are UWA pins. Desktop apps use their
                # app ID, or their shortcut when the ID is only a file path.
                $kind  = 'Id'
                $value = $match.AppID
                if ($match.AppID -like '*!*') { $kind = 'UWA' }
                elseif ($match.AppID -like '*\*') {
                    $lnk = Find-StartMenuShortcut -Name $match.Name
                    if ($lnk) { $kind = 'Link'; $value = $lnk }
                }
                $script:TaskbarPins.Add([PSCustomObject]@{
                    Name = $match.Name; AppID = $match.AppID; Kind = $kind; Value = $value
                })
                Write-Status "'$($match.Name)' will be pinned to the taskbar." Ok
                return
            }
            if ($attempt -lt $Retries) { Start-Sleep -Seconds 3 }
        }
        Write-Warning "Could not find '$label' in the Start menu. Pin it manually after sign-in."
        # Show same-named apps that the ID filter ruled out, to help troubleshoot.
        $others = @(Get-StartApps | Where-Object { $n = $_.Name; $AppName | Where-Object { $n -like "*$_*" } })
        foreach ($o in $others) { Write-Status "  Found, but not used: $($o.Name) [$($o.AppID)]" }
    }
    catch {
        Write-Warning "Could not prepare the '$label' pin: $($_.Exception.Message)"
    }
}

function Set-TaskbarLayoutPolicy {
    <# Writes the collected pins as a taskbar layout (replacing the default
       pins) and points this user's 'Start Layout' policy at it. #>

    # PinGeneration lets users unpin an app without it being re-pinned. Only
    # Windows 11 builds with KB5060829 (24H2) / KB5060826 (23H2) or later
    # support it, and on others the whole layout is ignored, so it is used
    # only on 25H2 (build 26200) and later, which always include it.
    $pinGen = ''
    if ([Environment]::OSVersion.Version.Build -ge 26200) { $pinGen = ' PinGeneration="1"' }

    $esc = { param($s) [System.Security.SecurityElement]::Escape($s) }
    $pinXml = foreach ($p in $script:TaskbarPins) {
        switch ($p.Kind) {
            'UWA'  { "        <taskbar:UWA AppUserModelID=""$(& $esc $p.Value)""$pinGen />" }
            'Id'   { "        <taskbar:DesktopApp DesktopApplicationID=""$(& $esc $p.Value)""$pinGen />" }
            'Link' { "        <taskbar:DesktopApp DesktopApplicationLinkPath=""$(& $esc $p.Value)""$pinGen />" }
        }
    }
    if (-not $pinXml) { $pinXml = '        <taskbar:DesktopApp DesktopApplicationLinkPath="#leaveempty" />' }

    $xml = @"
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
$($pinXml -join "`r`n")
      </taskbar:TaskbarPinList>
    </defaultlayout:TaskbarLayout>
  </CustomTaskbarLayoutCollection>
</LayoutModificationTemplate>
"@

    $file = $Config.TaskbarLayoutFile
    New-Item -Path (Split-Path $file -Parent) -ItemType Directory -Force | Out-Null
    [IO.File]::WriteAllText($file, $xml, (New-Object Text.UTF8Encoding $false))

    # The same values the 'Start Layout' Group Policy setting writes.
    $key = 'HKCU:\SOFTWARE\Policies\Microsoft\Windows\Explorer'
    if (-not (Test-Path $key)) { New-Item -Path $key -Force | Out-Null }
    Set-ItemProperty -Path $key -Name StartLayoutFile   -Value $file -Type ExpandString
    Set-ItemProperty -Path $key -Name LockedStartLayout -Value 1     -Type DWord

    Write-Status "Taskbar layout saved to $file with $($script:TaskbarPins.Count) app(s):" Ok
    $script:TaskbarPins | ForEach-Object { Write-Host "    $($_.Name)" -ForegroundColor White }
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

    # Close the browser first: it saves its bookmarks, its settings and which
    # profile was used last when it closes, and would overwrite our changes.
    Close-Browser -Browser $Browser

    $profileDir      = Get-ChromiumProfileDir $Browser
    $bookmarksFile   = Join-Path $profileDir 'Bookmarks'
    $preferencesFile = Join-Path $profileDir 'Preferences'
    if (-not (Test-Path $profileDir)) {
        throw "$($Browser.Name) has no profile yet ($profileDir). Open it once, then add the bookmarks manually."
    }

    $now = ConvertTo-ChromiumTime
    if (Test-Path $bookmarksFile) {
        $json = Get-Content $bookmarksFile -Raw | ConvertFrom-Json
    }
    else {
        # A new profile has no bookmarks file until something is bookmarked.
        Write-Status "$($Browser.Name) has no bookmarks yet; creating its bookmarks file."
        $json = New-ChromiumBookmarks -Browser $Browser -Now $now
    }
    $bar = $json.roots.bookmark_bar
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
    if (Test-Path $bookmarksFile) {
        Copy-Item -Path $bookmarksFile -Destination "$bookmarksFile.nuo-backup" -Force
    }
    Write-JsonNoBom -Path $bookmarksFile -Object $json
    Write-Status "$added NUO bookmark(s) added to $($Browser.Name)." Ok

    # Bookmarks bar > Always show (the 'Show bookmarks bar' setting). Edge also
    # has 'Only on new tabs' (show_only_on_ntp), which must be off for Always.
    if (Test-Path $preferencesFile) {
        $prefs = Get-Content $preferencesFile -Raw | ConvertFrom-Json
    }
    else {
        $prefs = [PSCustomObject]@{}
    }
    if (-not $prefs.bookmark_bar) {
        $prefs | Add-Member -NotePropertyName bookmark_bar -NotePropertyValue ([PSCustomObject]@{}) -Force
    }
    $prefs.bookmark_bar | Add-Member -NotePropertyName show_on_all_tabs -NotePropertyValue $true -Force
    $prefs.bookmark_bar | Add-Member -NotePropertyName show_only_on_ntp -NotePropertyValue $false -Force
    Write-JsonNoBom -Path $preferencesFile -Object $prefs
    Write-Status "$($Browser.Name) bookmarks bar set to Always show." Ok
}

function Close-Browser {
    <# Closes a browser the normal way, so it saves its files, and only forces
       what is still running afterwards (for example background apps). #>
    param(
        [Parameter(Mandatory)][hashtable]$Browser,
        [string]$Reason = 'to add the NUO folder',
        # Close straight away instead of waiting for the tech to press Enter.
        [switch]$NoPrompt
    )

    if (-not (Get-Process -Name $Browser.Process -ErrorAction SilentlyContinue)) { return }

    if ($NoPrompt) {
        Write-Status "Closing $($Browser.Name)..."
    }
    else {
        Write-Status "$($Browser.Name) must close $Reason." Action
        Pause-Script "Press Enter to close $($Browser.Name) and continue..."
    }

    # Ask each window to close (each call closes one window, so repeat), for up
    # to 8 seconds. Some screens, such as Edge's first-run Welcome page, ignore
    # this, so whatever is still running afterwards is closed by force.
    $getBrowser = { @(Get-Process -Name $Browser.Process -ErrorAction SilentlyContinue) }
    $deadline = (Get-Date).AddSeconds(8)
    while ((Get-Date) -lt $deadline) {
        $windows = @(& $getBrowser | Where-Object { $_.MainWindowHandle -ne 0 })
        if (-not $windows) { break }
        $windows | ForEach-Object { $null = $_.CloseMainWindow() }
        Start-Sleep -Seconds 1
    }

    # Give background processes a moment to exit, then force the rest.
    $deadline = (Get-Date).AddSeconds(3)
    while ((& $getBrowser) -and (Get-Date) -lt $deadline) { Start-Sleep -Milliseconds 500 }
    if (& $getBrowser) {
        Write-Status "Forcing $($Browser.Name) to close..."
        & $getBrowser | Stop-Process -Force -ErrorAction SilentlyContinue
        $deadline = (Get-Date).AddSeconds(5)
        while ((& $getBrowser) -and (Get-Date) -lt $deadline) { Start-Sleep -Milliseconds 500 }
    }

    if (& $getBrowser) {
        Write-Warning "$($Browser.Name) is still running. Close it from the taskbar if it is open; the script will continue."
    }
    else {
        Write-Status "$($Browser.Name) closed." Ok
    }
}

function New-ChromiumBookmarks {
    <# An empty bookmarks file for Chrome/Edge. The three top-level folders
       have fixed IDs that are the same in every Chromium browser. #>
    param([Parameter(Mandatory)][hashtable]$Browser, [Parameter(Mandatory)][string]$Now)
    $keys  = 'bookmark_bar', 'other', 'synced'
    $guids = '0bc5d13f-2cba-5d74-951f-3f233fe6c908',
             '82b081ec-3dd3-529c-8475-ab6c344590dd',
             '4cf2e351-0e85-532b-bb37-df045d8f8d0f'
    $roots = [ordered]@{}
    for ($i = 0; $i -lt 3; $i++) {
        $roots[$keys[$i]] = [PSCustomObject]@{
            children = @(); date_added = $Now; date_last_used = '0'; date_modified = '0'
            guid = $guids[$i]; id = [string]($i + 1); name = $Browser.RootNames[$i]; type = 'folder'
        }
    }
    [PSCustomObject]@{ roots = [PSCustomObject]$roots; version = 1 }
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

function Set-FirefoxBookmarksToolbar {
    <# Shows the Firefox bookmarks toolbar on every page ("Always show"), using
       the DisplayBookmarksToolbar policy. It sets the starting state only, so
       the user can still hide the toolbar later. Firefox reads it at start-up.
       An existing value (for example from Group Policy) is left alone. #>
    $key  = 'HKLM:\SOFTWARE\Policies\Mozilla\Firefox'
    $name = 'DisplayBookmarksToolbar'
    try {
        $existing = (Get-ItemProperty -Path $key -Name $name -ErrorAction SilentlyContinue).$name
        if ($null -ne $existing -and "$existing" -ne 'always') {
            Write-Warning "$name is already set on this computer (likely by Group Policy or Intune); not changing it."
            Write-Status 'Set it by hand: View > Toolbars > Bookmarks Toolbar > Always Show.' Action
            return
        }
        if (-not (Test-Path $key)) { New-Item -Path $key -Force | Out-Null }
        Set-ItemProperty -Path $key -Name $name -Value 'always' -Type String
        Write-Status 'Firefox bookmarks toolbar set to Always show (takes effect when Firefox restarts).' Ok
    }
    catch {
        Write-Warning "Could not set the Firefox bookmarks toolbar policy: $($_.Exception.Message)"
        Write-Status 'Set it by hand: View > Toolbars > Bookmarks Toolbar > Always Show.' Action
    }
}

function Get-DefaultAppsUri {
    <# The Settings link to a browser's own Default Apps page. Settings needs the
       browser's name from RegisteredApplications: machine-wide installs use
       registeredAppMachine, per-user installs registeredAppUser. #>
    param([hashtable]$Browser)
    $locations = @(
        @{ Path = 'HKLM:\SOFTWARE\RegisteredApplications'; Param = 'registeredAppMachine' }
        @{ Path = 'HKCU:\SOFTWARE\RegisteredApplications'; Param = 'registeredAppUser' }
    )
    foreach ($loc in $locations) {
        $name = (Get-Item -Path $loc.Path -ErrorAction SilentlyContinue).Property |
            Where-Object { $_ -match $Browser.RegisteredAppPattern } | Select-Object -First 1
        if ($name) { return "ms-settings:defaultapps?$($loc.Param)=$([uri]::EscapeDataString($name))" }
    }
    Write-Warning "$($Browser.Name) is not registered with Windows; opening the general Default Apps page."
    'ms-settings:defaultapps'
}

function Set-DefaultBrowser {
    param([hashtable]$Browser)
    Write-Host "`nOpening Default Apps for $($Browser.Name)..." -ForegroundColor Cyan
    Start-Process (Get-DefaultAppsUri $Browser)
    Write-Host "`nACTION REQUIRED: Click 'Set default' for $($Browser.Name)." -ForegroundColor Yellow
    Pause-Script "Press Enter after clicking 'Set default' for $($Browser.Name)..."

    # Close the Settings window if it is still open (Settings runs as SystemSettings.exe).
    $settings = @(Get-Process -Name SystemSettings -ErrorAction SilentlyContinue)
    if ($settings) {
        $settings | Where-Object { $_.MainWindowHandle -ne 0 } | ForEach-Object { $null = $_.CloseMainWindow() }
        Start-Sleep -Seconds 2
        Get-Process -Name SystemSettings -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
        Write-Status 'Closed Settings.' Ok
    }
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
        Close-Microsoft365Copilot
    }
    finally {
        Remove-Job -Job $Download.Job -Force -ErrorAction SilentlyContinue
        Remove-Item -Path $Download.Dir -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Close-Microsoft365Copilot {
    <# The installer opens Microsoft 365 Copilot when it finishes (--start).
       Waits up to 30 seconds for it to appear, then closes it: normally
       first, then by force for anything still running. Its processes run
       from the Microsoft.MicrosoftOfficeHub package folder. #>
    $getCopilot = {
        @(Get-Process -ErrorAction SilentlyContinue |
            Where-Object { $_.Path -like '*\WindowsApps\Microsoft.MicrosoftOfficeHub_*' })
    }

    $deadline = (Get-Date).AddSeconds(30)
    while (-not (& $getCopilot) -and (Get-Date) -lt $deadline) { Start-Sleep -Seconds 1 }
    if (-not (& $getCopilot)) { return }

    Start-Sleep -Seconds 3   # let its window finish opening
    & $getCopilot | Where-Object { $_.MainWindowHandle -ne 0 } |
        ForEach-Object { $null = $_.CloseMainWindow() }
    Start-Sleep -Seconds 3
    & $getCopilot | Stop-Process -Force -ErrorAction SilentlyContinue
    Write-Status 'Closed Microsoft 365 Copilot.' Ok
}

function Set-WebAppInstallPolicy {
    <# Has Chrome or Edge install a site as a web app by itself, using the
       WebAppInstallForceList policy (machine-wide; the browser applies it
       while running, without a restart). Users cannot uninstall apps
       installed this way. An existing list (for example from Group Policy)
       is kept and the site is added to it. Returns $true on success. #>
    param(
        [Parameter(Mandatory)][hashtable]$Browser,
        [Parameter(Mandatory)][string]$Url,
        [Parameter(Mandatory)][string]$Name
    )

    $key       = $Browser.PolicyKey
    $valueName = 'WebAppInstallForceList'
    try {
        $list = @()
        $existing = (Get-ItemProperty -Path $key -Name $valueName -ErrorAction SilentlyContinue).$valueName
        if ($existing) { $list = @($existing | ConvertFrom-Json) }

        if ($list | Where-Object { $_.url -eq $Url }) {
            Write-Status "$Name is already in $($Browser.Name)'s web app install policy." Ok
            return $true
        }
        $list += [PSCustomObject][ordered]@{
            url                      = $Url
            default_launch_container = 'window'
            custom_name              = $Name
        }
        if (-not (Test-Path $key)) { New-Item -Path $key -Force | Out-Null }
        Set-ItemProperty -Path $key -Name $valueName -Type String `
            -Value (ConvertTo-Json -Compress -Depth 5 -InputObject @($list))
        Write-Status "$($Browser.Name) will install $Name automatically (policy $valueName)." Ok
        return $true
    }
    catch {
        Write-Warning "Could not set $($Browser.Name)'s web app install policy: $($_.Exception.Message)"
        return $false
    }
}

function Install-NaviGatorChatWebApp {
    param([hashtable]$Browser, [string]$BrowserChoice)

    $path = Get-BrowserPath $Browser
    if (-not $path) { throw "$($Browser.Name) could not be found on this computer." }

    $url = $Config.NaviGatorUrl
    Write-Status "Installing NaviGator Chat as a web app in $($Browser.Name)..."

    switch ($BrowserChoice) {
        { $_ -in '1', '3' } {
            # Chrome and Edge install it on their own from the
            # WebAppInstallForceList policy while running; the pin below waits
            # for it to appear. If the policy can't be set, the tech installs it.
            Start-Process -FilePath $path -ArgumentList $url
            if (Set-WebAppInstallPolicy -Browser $Browser -Url $url -Name 'NaviGator Chat') {
                Write-Status "Waiting for $($Browser.Name) to install NaviGator Chat (up to 3 minutes)..."
            }
            else {
                Write-Status "In $($Browser.Name), on the NaviGator Chat page:" Action
                if ($_ -eq '1') {
                    Write-Host '  Open the menu > Cast, save, and share > Install page as app.' -ForegroundColor White
                }
                else {
                    Write-Host '  Open the menu (...) > Apps > Install this site as an app, then click Install.' -ForegroundColor White
                }
                Pause-Script 'Press Enter after NaviGator Chat is installed...'
            }
        }
        '2' {
            # Firefox 143+ on Windows can install a site as a web app, but only
            # from its address bar, so the tech installs it by hand.
            $major = (Get-Item -LiteralPath $path).VersionInfo.FileMajorPart
            if ($major -and $major -lt 143) {
                Write-Warning "Firefox $major is too old for web apps (needs 143 or later). Update it in Help > About Firefox, then install NaviGator Chat."
            }
            Start-Process -FilePath $path -ArgumentList $url
            Write-Status 'In Firefox, on the NaviGator Chat page:' Action
            Write-Host '  1. Click the web apps button at the right end of the address bar.' -ForegroundColor White
            Write-Host '  2. If Firefox offers to pin the app to the taskbar, accept it (the script also pins it).' -ForegroundColor White
            Pause-Script 'Press Enter after NaviGator Chat is installed...'
        }
    }

    # Pick the app made by the chosen browser: Chrome web apps have IDs that
    # start with 'Chrome._crx_'. Firefox web apps (Start menu > Firefox Web
    # Apps) have a plain GUID as their ID. Edge web apps are registered as
    # packaged apps, with IDs like 'chat.ai.it.ufl.edu-...!App'.
    switch ($BrowserChoice) {
        '1' { Add-TaskbarPin -AppName 'NaviGator Chat' -AppIdLike 'Chrome._crx_*' -Retries 60 }
        '2' { Add-TaskbarPin -AppName 'NaviGator Chat' -AppIdLike '????????-????-????-????-????????????' }
        # Edge: any copy not made by Chrome or Firefox (packaged '...!App' or other IDs).
        '3' { Add-TaskbarPin -AppName 'NaviGator Chat' -AppIdNotLike 'Chrome._crx_*', '????????-????-????-????-????????????' -Retries 60 }
    }

    # Pins appear in the order they were added, which would put NaviGator Chat
    # after Copilot. Move it to sit right after the browser instead.
    $pins = $script:TaskbarPins
    $nav  = $pins | Where-Object { $_.Name -like '*NaviGator Chat*' } | Select-Object -Last 1
    $web  = $pins | Where-Object { $_.Name -like "*$($Browser.StartName)*" } | Select-Object -First 1
    if ($nav -and $web) {
        [void]$pins.Remove($nav)
        $pins.Insert($pins.IndexOf($web) + 1, $nav)
    }

    # Done with the browser: close it (and the NaviGator Chat window with it).
    Close-Browser -Browser $Browser -NoPrompt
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

function Set-LidCloseDoNothingPluggedIn {
    <# Control Panel > Hardware and Sound > Power Options > System Settings:
       "When I close the lid" / "Plugged in" = Do nothing. Set in every power
       plan, so it still applies if the plan is changed later. Battery is left
       as it is. #>
    $lidGroup  = '4f971e89-eebd-4455-a8de-9e59040e7347'   # Power buttons and lid
    $lidAction = '5ca83367-6e45-459f-a27b-476b1d01c936'   # Lid close action (0 = Do nothing)

    $actions = @{ 0 = 'Do nothing'; 1 = 'Sleep'; 2 = 'Hibernate'; 3 = 'Shut down' }
    try {
        # A Group Policy value for this setting overrides every power plan, so
        # check for one first.
        $policy = (Get-ItemProperty -Path "HKLM:\SOFTWARE\Policies\Microsoft\Power\PowerSettings\$lidAction" `
            -Name ACSettingIndex -ErrorAction SilentlyContinue).ACSettingIndex
        if ($null -ne $policy -and $policy -ne 0) {
            throw "Group Policy sets it to '$($actions[[int]$policy])' on this computer, so it can't be changed here."
        }

        $plans = @(powercfg.exe /list | Select-String -Pattern '([0-9a-f-]{36})' |
            ForEach-Object { $_.Matches[0].Value })
        if (-not $plans) { throw 'No power plans were found.' }

        foreach ($plan in $plans) {
            $out = powercfg.exe /setacvalueindex $plan $lidGroup $lidAction 0 2>&1
            if ($LASTEXITCODE -ne 0) { throw "powercfg could not change plan ${plan}: $out" }
        }
        powercfg.exe /setactive SCHEME_CURRENT | Out-Null   # apply to the active plan now

        # Read it back from the active plan to confirm. /qh includes hidden
        # settings: Windows hides the lid setting when it detects no lid.
        $query   = powercfg.exe /qh SCHEME_CURRENT $lidGroup $lidAction 2>&1
        $visible = [bool](powercfg.exe /query SCHEME_CURRENT $lidGroup $lidAction 2>&1 |
            Select-String 'Current AC Power Setting Index')
        $planRow = $query | Select-String 'Power Scheme GUID:\s*\S+\s*\((.+)\)'
        $plan    = if ($planRow) { $planRow.Matches[0].Groups[1].Value } else { 'the active plan' }
        $acRow   = $query | Select-String 'Current AC Power Setting Index:\s*0x([0-9a-f]+)'
        if (-not $acRow) {
            throw "Windows did not report the lid setting for '$plan' (powercfg said: $(($query | Out-String).Trim()))"
        }
        $value = [Convert]::ToInt32($acRow.Matches[0].Groups[1].Value, 16)
        if ($value -ne 0) {
            throw "'$plan' still says '$($actions[$value])' when plugged in."
        }
        Write-Status "Closing the lid while plugged in will now do nothing in '$plan' (laptop stays on when docked)." Ok
        if (-not $visible) {
            Write-Warning ('Windows hides the lid setting on this device, which usually means it did not detect a lid ' +
                '(for example a desktop or virtual machine). The setting is saved, but check Control Panel > ' +
                'Power Options > Choose what closing the lid does on a real laptop.')
        }
    }
    catch {
        Write-Warning "Could not change the lid-close setting: $($_.Exception.Message)"
        Write-Status 'Set it by hand: Control Panel > Hardware and Sound > Power Options > Choose what closing the lid does > Plugged in: Do nothing.' Action
    }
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
# BANNER + BACKGROUND INSTALLS
# ---------------------------------------------------------------------------

Write-Host ('=' * 44) -ForegroundColor Cyan
Write-Host '   DMBTC Device Deployment Script' -ForegroundColor Cyan
Write-Host ('=' * 44) -ForegroundColor Cyan

# Download now; it finishes in the background during the interactive steps.
$copilotDownload = Start-CopilotDownload

# Start the Webex install too; Software Center installs it in the background
# and step 8 waits for it. A failure here is reported in step 8.
$webexInstall = $null
$webexError   = $null
try {
    if (-not (Test-WebexInstalled)) { $webexInstall = Start-SoftwareCenterInstall -Name $Config.WebexAppName }
}
catch { $webexError = $_.Exception.Message }

# ---------------------------------------------------------------------------
# STEP 1 – USER INFORMATION
# ---------------------------------------------------------------------------

Write-Step 1 'User Information'

$userGatorlink = [Environment]::UserName
do { $techGatorlink = (Read-Host "Enter the TECH's Gatorlink username").Trim() } while (-not $techGatorlink)
$techAdmAccount = "adm-$techGatorlink"

Write-Host ''
Write-Status "User    : $userGatorlink"
Write-Status "Tech    : $techGatorlink"
Write-Status "Tech ADM: $techAdmAccount"

# ---------------------------------------------------------------------------
# STEP 2 – PREFERRED BROWSER
# ---------------------------------------------------------------------------

Write-Step 2 'Browser Setup'

$browserChoice = Read-Choice "What is the user's preferred browser? (1=Google Chrome, 2=Firefox, 3=Edge)" $Browsers.Keys
$browser       = $Browsers[$browserChoice]

# Edge is already the default browser on these devices.
if ($browserChoice -eq '3') {
    Write-Status 'Microsoft Edge is already the default browser; skipping Default Apps.' Skip
}
else {
    Set-DefaultBrowser -Browser $browser
}

Add-TaskbarPin -AppName $browser.StartName

if ($browser.SyncUrl) {
    # Open the browser on its sync sign-in page so the user can sign in.
    $browserPath = Get-BrowserPath $browser
    if ($browserPath) { Start-Process -FilePath $browserPath -ArgumentList $browser.SyncUrl }
    else { Write-Warning "$($browser.Name) could not be found on this computer. Open it manually." }
    Write-Host "`nAsk the user to sign in to $($browser.Name) synchronization." -ForegroundColor Cyan
    Pause-Script 'Press Enter after browser synchronization is configured...'
}

Write-Status 'Allowing ufl.zoom.us to open Zoom meeting links...'
if (-not (Set-ZoomLinkPolicy -BrowserChoice $browserChoice)) {
    Write-Host "`nIn $($browser.Name), open a Zoom meeting link and allow ufl.zoom.us to open Zoom links." -ForegroundColor Cyan
    Pause-Script 'Press Enter after the Zoom link preference is configured...'
}

# ---------------------------------------------------------------------------
# STEP 3 – NUO BOOKMARKS
# ---------------------------------------------------------------------------

Write-Step 3 'NUO Bookmarks'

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
            # Copy the file to this computer first, so the import doesn't depend on
            # the file window browsing the network share.
            $localImport = Join-Path $env:TEMP 'Firefox NUO Bookmarks.html'
            try   { Copy-Item -LiteralPath $importFile -Destination $localImport -Force }
            catch { $localImport = $importFile }   # use the share path if the copy fails
            Set-Clipboard -Value $localImport

            # A Library import always lands under Bookmarks Menu, so the file holds
            # NUO at its top level and the tech drags it onto the toolbar.
            Write-Status 'In the Library window, choose Import and Backup > Import Bookmarks from HTML...' Action
            Write-Status 'In the file window, click the File name box at the BOTTOM (not the address bar at the top),' Action
            Write-Status 'press Ctrl+V to paste this path (already on the clipboard), then click Open:' Action
            Write-Host "  $localImport" -ForegroundColor White
            Write-Status 'Then, in the navigation pane, expand Bookmarks Menu, then drag NUO folder onto Bookmarks Toolbar.' Action
            Pause-Script 'Press Enter after NUO is under All Bookmarks > Bookmarks Toolbar...'
            if ($localImport -ne $importFile) {
                Remove-Item -LiteralPath $localImport -Force -ErrorAction SilentlyContinue
            }
        }
        else {
            # Fallback: the file share is unavailable, so list the bookmarks to add by hand.
            Write-Warning "Could not reach $importFile. Add these bookmarks manually instead:"
            $NuoBookmarks | ForEach-Object { Write-Host "  $($_.Name): $($_.Url)" -ForegroundColor White }
            Pause-Script "Press Enter after adding the $($browser.Name) bookmarks manually..."
        }

        Set-FirefoxBookmarksToolbar

        # Firefox reads policies only at start-up, so restart it to show the toolbar.
        if ($firefoxPath) {
            Close-Browser -Browser $browser -Reason 'and restart to show the bookmarks toolbar'
            Start-Process -FilePath $firefoxPath
            Write-Status 'Firefox restarted. The bookmarks toolbar should now show NUO.' Ok
        }
    }
}
else {
    Write-Status 'Skipping NUO bookmarks.' Skip
}

# ---------------------------------------------------------------------------
# STEP 4 – MICROSOFT 365 COPILOT
# ---------------------------------------------------------------------------

Write-Step 4 'Microsoft 365 Copilot'
Invoke-OptionalStep 'Microsoft 365 Copilot installation' {
    Install-Microsoft365Copilot -Download $copilotDownload
    # The app ID filter skips the separate Windows 'Copilot' app.
    Add-TaskbarPin -AppName 'Microsoft 365 Copilot', 'Copilot' -AppIdLike 'Microsoft.MicrosoftOfficeHub_*'
}

# ---------------------------------------------------------------------------
# STEP 5 – NAVIGATOR CHAT
# ---------------------------------------------------------------------------

Write-Step 5 'NaviGator Chat'
Invoke-OptionalStep 'NaviGator Chat installation' {
    Install-NaviGatorChatWebApp -Browser $browser -BrowserChoice $browserChoice
}

# ---------------------------------------------------------------------------
# STEPS 6-9 – OFFICE / COLLABORATION APPS
# ---------------------------------------------------------------------------

Write-Step 6 'Outlook Version'
$outlookChoice = Read-Choice 'Does the user prefer Outlook (New) or Outlook (Classic)? (1=New, 2=Classic)' '1', '2'
# New Outlook is a packaged app (ID starts 'Microsoft.OutlookForWindows_'),
# listed as 'Outlook'; Classic is listed as 'Outlook (classic)'.
if ($outlookChoice -eq '1') { Add-TaskbarPin -AppName 'Outlook (new)', 'Outlook' -AppIdLike 'Microsoft.OutlookForWindows_*' }
else                        { Add-TaskbarPin -AppName 'Outlook (classic)', 'Outlook' -AppIdNotLike 'Microsoft.OutlookForWindows_*' }

Write-Step 7 'OneNote and Teams'
'OneNote', 'Microsoft Teams' | ForEach-Object { Add-TaskbarPin -AppName $_ }

Write-Step 8 'Webex'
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
Add-TaskbarPin -AppName 'Webex' -Retries 5

Write-Step 9 'Zoom Workplace'
Add-TaskbarPin -AppName 'Zoom Workplace'

# ---------------------------------------------------------------------------
# STEP 10 – DEVICE TYPE CONFIGURATION
# ---------------------------------------------------------------------------

Write-Step 10 'Device Type Configuration'

$deviceType = Read-Choice 'Is this a Desktop or Laptop? (1=Desktop, 2=Laptop)' '1', '2'

if ($deviceType -eq '1') {
    Write-Status 'Enabling Remote Desktop...'
    Set-ItemProperty -Path 'HKLM:\System\CurrentControlSet\Control\Terminal Server' `
        -Name fDenyTSConnections -Value 0
    Enable-NetFirewallRule -Group '@FirewallAPI.dll,-28752'   # 'Remote Desktop', any OS language
    Write-Status 'Remote Desktop enabled.' Ok

    Write-Status 'Adding Remote Desktop users...'
    $userGatorlink, $techGatorlink, $techAdmAccount | ForEach-Object { Add-RemoteDesktopUser -Username $_ }

    # Save the connection to this computer on the user's desktop (follows
    # OneDrive redirection, so it also syncs to the user's other devices).
    $rdpFilePath = Join-Path ([Environment]::GetFolderPath('Desktop')) "Remote Desktop - $env:COMPUTERNAME.rdp"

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

    Write-Status "Remote Desktop shortcut saved to the desktop: $rdpFilePath" Ok
}
else {
    Add-TaskbarPin -AppName 'Cisco Secure Client'

    if (Read-YesNo 'Does the user have a Warrington-managed desktop computer to connect to?') {
        do { $desktopName = (Read-Host "Enter the user's Warrington-managed desktop computer name").Trim() } while (-not $desktopName)

        # Accept either 'NAME' or the full 'NAME.ad.ufl.edu'.
        $desktopHost = $desktopName
        if ($desktopHost -notlike '*.*') { $desktopHost = "$desktopHost.$($Config.DnsSuffix)" }

        # Save the connection on the user's desktop (follows OneDrive redirection).
        $userDesktop = [Environment]::GetFolderPath('Desktop')
        $rdpPath     = Join-Path $userDesktop "Remote Desktop - $desktopName.rdp"
        @"
full address:s:$desktopHost
username:s:$($Config.DomainPrefix)\$userGatorlink
prompt for credentials:i:1
"@ | Set-Content -Path $rdpPath -Encoding ASCII
        Write-Status "Remote Desktop shortcut saved to the desktop: $rdpPath" Ok

        $rdp = Start-Process -FilePath mstsc.exe -ArgumentList "`"$rdpPath`"" -PassThru
        Write-Status 'Remote Desktop Connection launched.' Ok
        Pause-Script 'Press Enter after verifying the RDP connection...'

        # Close Remote Desktop if it is still open. A connected session would
        # ask "disconnect?" on a normal close, so anything left is ended by force
        # (this disconnects the session; it does not sign the user out of the desktop).
        if (-not $rdp.HasExited) {
            $null = $rdp.CloseMainWindow()
            if (-not $rdp.WaitForExit(3000)) { Stop-Process -Id $rdp.Id -Force -ErrorAction SilentlyContinue }
            Write-Status 'Closed Remote Desktop Connection.' Ok
        }
    }
    else {
        Write-Status 'No desktop computer; skipping the Remote Desktop shortcut.' Skip
    }

    # Docking: let the laptop keep running with its lid closed while plugged in.
    if ((Read-YesNo 'Will the user connect this laptop to a docking monitor or docking station?') -and
        (Read-YesNo 'Would the user like to keep the laptop closed while it is docked?')) {
        Set-LidCloseDoNothingPluggedIn
    }
    else {
        Write-Status 'Leaving the lid-close setting unchanged.' Skip
    }
}

# ---------------------------------------------------------------------------
# STEP 11 – TASKBAR PINS
# ---------------------------------------------------------------------------

Write-Step 11 'Taskbar Pins'
Invoke-OptionalStep 'Applying the taskbar layout' {
    Set-TaskbarLayoutPolicy
    Write-Status 'The pins replace the current taskbar the next time the user signs in.'
}

# ---------------------------------------------------------------------------
# STEP 12 – BIOMETRIC SIGN-IN (laptops only)
# ---------------------------------------------------------------------------

# Laptops only: desktops skip this step entirely.
$biometric = $false
if ($deviceType -eq '2') {
    Write-Step 12 'Biometric Sign-In'

    $biometric = Read-YesNo 'Would the user like facial or fingerprint recognition?'
    if ($biometric) {
        Start-Process 'ms-settings:signinoptions'
        Write-Status 'Sign-in options opened.' Ok
    }
    else {
        Write-Status 'Skipping biometric setup.' Skip
    }
}

# ---------------------------------------------------------------------------
# COMPLETE
# ---------------------------------------------------------------------------

Write-Host ''
Write-Host ('=' * 44) -ForegroundColor Green
Write-Host '   Device Deployment Complete!' -ForegroundColor Green
Write-Host ('=' * 44) -ForegroundColor Green
Write-Host ''
# The user is always signed out, so the taskbar pins appear at the next sign-in.
Write-Status 'The user will now be signed out. The taskbar pins appear when they sign back in.' Action
if ($biometric) {
    # Give the user time to finish face or fingerprint setup first.
    Pause-Script 'Press Enter after face or fingerprint setup is finished to sign out...'
}
else {
    Write-Status 'Signing out in 10 seconds...'
    Start-Sleep -Seconds 10
}
shutdown.exe /l
