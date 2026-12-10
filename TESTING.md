# Test checklist: WindowsOSDeviceDeployment.ps1

Use this checklist on a **test device** before using the script for real deployments. Copy it for each test run and tick items as you go. If a result doesn't match, write down the step, what the console showed, and what you saw on screen.

## Before you start

- [ ] The test device is UF-managed, joined to UFAD, and on the UF network (on campus or VPN)
- [ ] PowerShell 7 is installed (`pwsh -v` shows 7.x)
- [ ] Software Center opens and lists **Cisco Webex - UF**
- [ ] A test **user** account with local admin rights is signed in (not the tech's account)
- [ ] The script is on the share and you know its full network path (`\\ad.ufl.edu\...`, not `T:\...`)
- [ ] You have a desktop computer name to use for the laptop Remote Desktop test
- [ ] Note the Windows version (**Settings > System > About**). On 25H2 or later, users can unpin the script's apps for good; on older versions those apps come back after the user unpins them.

## Test runs

Do at least these three runs so every browser and both device types are covered at least once. Reset the device between runs (see [Reset between runs](#reset-between-runs)).

| Run | Browser | Device type | Webex already installed? | Outlook |
|-----|---------|-------------|--------------------------|---------|
| A   | Chrome  | Desktop     | No                       | New     |
| B   | Edge    | Laptop      | Yes                      | Classic |
| C   | Firefox | Desktop     | No                       | New     |

## Starting the script

- [ ] **Launcher:** double-click **Run DMBTC Deployment.cmd** on the share (test once through `T:\` and once through `\\ad.ufl.edu\...`). Click **Yes** at the administrator prompt; the script starts in a new window without a security prompt. It runs as the **signed-in user**, not the tech's account.
- [ ] **Exe:** double-click **DMBTC Device Deployment.exe** on the share. Click **Yes** at the administrator prompt; the script runs in the exe's window as the **signed-in user**. Note any SmartScreen or antivirus warning: ____
- [ ] **Exe:** the exe was rebuilt (`Build-Exe.ps1`) after the last script change: its file date is newer than the script's
- [ ] **Launcher, prompt cancelled:** clicking **No** shows *Could not start the deployment script* and waits for Enter
- [ ] Open **Windows PowerShell 5.1** as administrator, run the script by its full network path, and confirm it shows *Relaunching in PowerShell 7...* and continues in the same window
- [ ] Run once from **PowerShell 7** as administrator; it starts without relaunching
- [ ] Run once from a **non-administrator** window; it refuses to start with an administrator error
- [ ] The **DMBTC Device Deployment Script** banner appears and no red errors are shown. Instructions to the tech show in cyan and are easy to read.
- [ ] *User: &lt;test user&gt;* appears under the banner, and the script goes straight to **Step 1: Browser Setup** without asking for the tech's Gatorlink

## Step 1: Browser setup

- [ ] An invalid answer (for example `4`) asks again
- [ ] **Chrome / Firefox:** Settings opens on the **chosen browser's own** Default Apps page, not the general list, and **Set default** works
- [ ] **Chrome / Firefox:** after pressing Enter, the Settings window closes and *Closed Settings* appears (also test once after closing Settings yourself first: the script continues without an error)
- [ ] **Edge:** Settings does **not** open; *Microsoft Edge is already the default browser; skipping Default Apps* appears
- [ ] *'<browser>' will be pinned to the taskbar* appears
- [ ] **Chrome:** Chrome opens. Note whether it lands on the sync sign-in page or a blank tab: ____
- [ ] **Firefox:** Firefox opens on **Settings > Sync**
- [ ] **Edge:** no sync prompt and no browser window
- [ ] *Zoom links from https://ufl.zoom.us will open without a prompt* appears, with no manual Zoom prompt
- [ ] After restarting the browser, the policy page shows the value:
  - Chrome: `chrome://policy` shows **AutoLaunchProtocolsFromOrigins**
  - Edge: `edge://policy` shows **AutoLaunchProtocolsFromOrigins**
  - Firefox: `about:policies` shows **Handlers**
- [ ] A ufl.zoom.us meeting link opens the Zoom app **without** the "Always allow" prompt

## Step 2: NUO bookmarks

**Chrome / Edge**
- [ ] If the browser is open, the script asks before closing it, and it closes **without** a "Restore pages?" message on the next start
- [ ] *8 NUO bookmark(s) added* appears
- [ ] **New profile with no bookmarks:** *has no bookmarks yet; creating its bookmarks file* appears, and the bookmarks still show up
- [ ] Reopen the browser: the **NUO** folder is on the bookmarks/favorites bar with all 8 links, and the links work
- [ ] *bookmarks bar set to Always show* appears. In the browser, right-click the bar: **Show bookmarks bar** (Chrome) / **Show favorites bar > Always** (Edge) is selected, not **Only on new tabs**.
- [ ] **With sync signed in:** after a few minutes, the NUO folder and the bar setting are still there
- [ ] `Bookmarks.nuo-backup` exists in the profile folder
- [ ] **No duplicates when run again:** rerun the script (or just this step) and confirm *0 NUO bookmark(s) added* and still 8 links
- [ ] If the browser has more than one profile, the bookmarks went to the profile last used

**Firefox**
- [ ] The Firefox **Library** window opens. Test once with Firefox **closed** and once with it **open**.
- [ ] The import instructions appear with a **local** path (`%TEMP%\Firefox NUO Bookmarks.html`), and that path is on the clipboard. Pasting it into the **File name** box (not the address bar) and clicking **Open** works.
- [ ] **Import and Backup > Import Bookmarks from HTML...** with the pasted path imports the NUO folder to **Bookmarks Menu > NUO** with all 8 links
- [ ] After dragging NUO onto **Bookmarks Toolbar**, it is under **All Bookmarks > Bookmarks Toolbar**, nothing is left behind in **Bookmarks Menu**, and NUO shows on the toolbar. After pressing Enter, the local copy in `%TEMP%` is deleted.
- [ ] *Firefox bookmarks toolbar set to Always show* appears. The script asks to close Firefox, then restarts it (*Firefox restarted*). After the restart, the bookmarks toolbar shows on every page, and **View > Toolbars > Bookmarks Toolbar** has **Always Show** selected. `about:policies` lists **DisplayBookmarksToolbar**.
- [ ] **When the share can't be reached** (disconnect from the network or VPN, or temporarily point `FirefoxBookmarksFile` at a path that doesn't exist): a warning appears, followed by the manual list of 8 bookmarks

**Answering N**
- [ ] *Skipping NUO bookmarks* appears and nothing changes

## Step 3: Microsoft 365 Copilot

- [ ] *Waiting for the ... download* appears only if the download is still running
- [ ] *Microsoft 365 Copilot installation completed* appears, and the app is in the Start menu. If the app opens after installing, *Closed Microsoft 365 Copilot* appears and its window closes within about 10 seconds.
- [ ] *'Copilot' will be pinned* (or *'Microsoft 365 Copilot'*) appears. This must be the Microsoft 365 app, not the Windows Copilot app.
- [ ] `%TEMP%\M365CopilotInstall` was deleted afterwards
- [ ] **Download failure test (optional, one run):** disconnect the network right after starting the script. Step 3 shows a warning and the script **continues** to step 4.

## Step 4: NaviGator Chat

- [ ] **Chrome:** *Google Chrome will install NaviGator Chat automatically* appears, Chrome opens, and **without any action by the tech**, *'NaviGator Chat ...' will be pinned* appears within about 3 minutes. `chrome://policy` shows **WebAppInstallForceList**, and NaviGator Chat is in the Start menu under **Chrome Apps**.
- [ ] **Edge:** *Microsoft Edge will install NaviGator Chat automatically* appears, Edge opens, and **without any action by the tech**, *'NaviGator Chat' will be pinned* appears within about 3 minutes. `edge://policy` shows **WebAppInstallForceList**, and NaviGator Chat is in the Start menu. **If the pin warning appears,** write down the *Found, but not used* lines (if any) and whether `edge://apps` lists NaviGator Chat: ____
- [ ] **All browsers:** after NaviGator Chat is pinned (or the pin warning appears), *Closing <browser>...* appears and the browser and NaviGator Chat windows close within about 15 seconds, ending with *<browser> closed* (*Forcing <browser> to close...* may appear first). **Edge:** also test with Edge on its **Welcome to Microsoft Edge** screen; it must not hang.
- [ ] **Firefox:** the site opens with steps to install it from the web apps button in the address bar. After installing, *'NaviGator Chat ...' will be pinned* appears, or a yellow warning to pin it by hand. Note which: ____ . Also note whether Firefox offered its own pin prompt: ____
- [ ] **Firefox older than 143:** a warning says to update Firefox before installing

## Steps 5–8: Office and meeting apps

- [ ] **Outlook (New):** *'Outlook' will be pinned* appears. After sign-in, the pinned icon opens **new** Outlook.
- [ ] **Outlook (Classic):** *'Outlook (classic)' will be pinned* appears. After sign-in, the pinned icon opens **classic** Outlook.
- [ ] OneNote and Microsoft Teams show *will be pinned*
- [ ] **Webex not installed:** dots appear while it waits, then *Webex is installed*, and **Cisco Webex - UF** shows as Installed in Software Center
- [ ] **Webex already installed:** *Webex is already installed* appears immediately
- [ ] Webex shows *will be pinned*
- [ ] The computer did **not** restart during the Webex install
- [ ] Zoom Workplace shows *will be pinned*
- [ ] Any app that couldn't be found shows a yellow warning, and the script continues

## Step 9: Device type

**Desktop**
- [ ] *Remote Desktop enabled* appears. **Settings > System > Remote Desktop** shows it on.
- [ ] Only the **user** was added; the tech's Gatorlink and `adm-` account were **not** (**Computer Management > Local Users and Groups > Groups > Remote Desktop Users**)
- [ ] Running again shows *already in Remote Desktop Users*, not an error
- [ ] No path is asked for. **Remote Desktop - &lt;this computer's name&gt;.rdp** appears on the user's desktop (including a OneDrive-synced desktop).
- [ ] From another computer, the `.rdp` file connects to this device as the user. With OneDrive, it also appears on the user's other devices' desktops.

**Laptop**
- [ ] Cisco Secure Client shows *will be pinned*
- [ ] *Does the user have a Warrington-managed desktop computer to connect to?* appears
- [ ] **N:** *No desktop computer; skipping the Remote Desktop shortcut* appears, no computer name is asked for, no `.rdp` file is created, and Remote Desktop Connection does not open
- [ ] **Y:** the computer name is asked for, and the checks below apply
- [ ] **Remote Desktop - &lt;desktop name&gt;.rdp** appears on the user's desktop (including a OneDrive-synced desktop)
- [ ] Remote Desktop Connection opens pointing to `<desktop name>.ad.ufl.edu` with `UFAD\<user>`, and the script waits with *Press Enter after verifying the RDP connection*. After pressing Enter, Remote Desktop closes (also when connected) and *Closed Remote Desktop Connection* appears. If you closed it yourself first, the script just continues.
- [ ] Double-clicking the desktop shortcut later connects to the desktop (on campus or over Cisco Secure Client VPN)
- [ ] Entering the full name (`<desktop name>.ad.ufl.edu`) also works, without `.ad.ufl.edu` being added twice

**Laptop docking** (asked after the Remote Desktop questions, whether or not the user has a desktop)
- [ ] *Will the user connect this laptop to a docking monitor or docking station?* appears
- [ ] **N:** the second question is not asked, *Leaving the lid-close setting unchanged* appears, and the script moves to Step 10
- [ ] **Y:** *Would the user like to keep the laptop closed while it is docked?* appears. **N:** *Leaving the lid-close setting unchanged* appears.
- [ ] **Y, Y:** *Closing the lid while plugged in will now do nothing* appears. In **Control Panel > Hardware and Sound > Power Options > Choose what closing the lid does**, **When I close the lid / Plugged in** is **Do nothing**, and **On battery** is unchanged.
- [ ] **Y, Y:** with the laptop docked and plugged in, closing the lid keeps it running on the external monitor
- [ ] **Y, Y:** switch to another power plan (if the device has more than one, such as **Warrington Default**): the lid setting is **Do nothing** there too
- [ ] If a warning says Group Policy controls the setting, note it: ____
- [ ] **On a device without a lid** (desktop or virtual machine chosen as Laptop for testing): the success message appears, followed by a warning that Windows hides the lid setting on this device. Test the lid itself on a real laptop.

## Step 10: Taskbar pins

- [ ] *Taskbar layout saved to ...\NUO\TaskbarLayout.xml* appears, listing every app from the earlier steps
- [ ] `%LOCALAPPDATA%\NUO\TaskbarLayout.xml` exists
- [ ] Registry key `HKCU\SOFTWARE\Policies\Microsoft\Windows\Explorer` has **StartLayoutFile** (the path above) and **LockedStartLayout** = 1

## Step 11: Biometric sign-in (laptops only)

- [ ] **Desktop:** Step 11 does not appear at all. After Step 10, *Device Deployment Complete!* appears, then *Signing out in 10 seconds*, and the user is signed out.
- [ ] **Laptop, Y:** Settings opens at **Sign-in options**. At the end, the script waits with *Press Enter after biometric authentication setup is finished to sign out*, then signs the user out.
- [ ] **Laptop, N:** *Skipping biometric setup* appears. At the end, *Signing out in 10 seconds* appears and the user is signed out with no further prompt.

## Finish and sign-in

- [ ] *Device Deployment Complete!* appears, followed by *The user will now be signed out*
- [ ] The user is signed out in every case (desktop, or laptop with biometric **Y** or **N**); there is no option to stay signed in
- [ ] **After signing back in, the taskbar shows only the listed apps, in the listed order:** File Explorer (left-most pin), browser, NaviGator Chat (directly right of the browser), Copilot, Outlook, OneNote, Teams, Webex, Zoom, plus Cisco Secure Client on laptops. Pass / Fail: ____
- [ ] Each pinned icon opens the right app. Check NaviGator Chat in particular: it should open the app made by the chosen browser.
- [ ] The user can **pin their own** extra apps
- [ ] **Unpinning:** unpin one of the script's apps, sign out and back in. On 25H2+ it should stay unpinned. On older versions it comes back. Result: ____

## Error handling

- [ ] Force an error in a required step: in a **test copy** of the script, add the line `throw 'Test error'` right after `Write-Step 1 'Browser Setup'`, then run the copy. *SCRIPT FAILED* appears with *Test error*, and the window stays open until Enter.
- [ ] Steps 2, 3, 4 and 10 show a warning and continue when they fail, instead of stopping the script

## Reset between runs

Run these as the **test user**, in PowerShell as administrator, on the **test device only**:

```powershell
# Zoom link policies
Remove-ItemProperty 'HKLM:\SOFTWARE\Policies\Google\Chrome'  -Name AutoLaunchProtocolsFromOrigins -ErrorAction SilentlyContinue
Remove-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Edge' -Name AutoLaunchProtocolsFromOrigins -ErrorAction SilentlyContinue
Remove-ItemProperty 'HKLM:\SOFTWARE\Policies\Mozilla\Firefox' -Name Handlers -ErrorAction SilentlyContinue

# Firefox bookmarks toolbar policy
Remove-ItemProperty 'HKLM:\SOFTWARE\Policies\Mozilla\Firefox' -Name DisplayBookmarksToolbar -ErrorAction SilentlyContinue

# NaviGator Chat install policies (note whether the browser also removes the app: ____ ; if not, uninstall it from chrome://apps or edge://apps)
Remove-ItemProperty 'HKLM:\SOFTWARE\Policies\Google\Chrome'  -Name WebAppInstallForceList -ErrorAction SilentlyContinue
Remove-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Edge' -Name WebAppInstallForceList -ErrorAction SilentlyContinue

# Taskbar layout policy (takes effect at next sign-in)
Remove-ItemProperty 'HKCU:\SOFTWARE\Policies\Microsoft\Windows\Explorer' -Name StartLayoutFile, LockedStartLayout -ErrorAction SilentlyContinue
Remove-Item "$env:LOCALAPPDATA\NUO\TaskbarLayout.xml" -ErrorAction SilentlyContinue

# Remote Desktop (desktop runs): turn off and remove the test user (tech accounts only if an earlier version added them)
Set-ItemProperty 'HKLM:\System\CurrentControlSet\Control\Terminal Server' -Name fDenyTSConnections -Value 1
Remove-LocalGroupMember -SID 'S-1-5-32-555' -Member 'UFAD\<user>', 'UFAD\<tech>', 'UFAD\adm-<tech>' -ErrorAction SilentlyContinue

# Lid close when plugged in (laptop runs): back to Sleep (1) in every power plan
powercfg /list | Select-String '([0-9a-f-]{36})' | ForEach-Object { powercfg /setacvalueindex $_.Matches[0].Value SUB_BUTTONS LIDACTION 1 }
powercfg /setactive SCHEME_CURRENT
```

Then, by hand:
- [ ] Delete the **NUO** bookmarks folder in each browser tested
- [ ] Uninstall Webex if the next run needs it **not** installed
- [ ] Delete any test `.rdp` files
- [ ] **Once, if an earlier version of the script ran on this device:** that version wrote an empty taskbar layout to `%LOCALAPPDATA%\Microsoft\Windows\Shell\LayoutModification.xml`. Open it, and if its pin list is empty, delete it.
