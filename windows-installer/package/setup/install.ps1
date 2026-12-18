<#
  Ultron one-click setup for Windows 10/11.

  Started by "Install Ultron.cmd" next to the "setup" folder. It:
    1. checks the PC and asks for the AI key (only if it isn't built in),
    2. installs uv (Python manager) if missing,
    3. installs Node.js if missing (no admin needed),
    4. copies Ultron to %LOCALAPPDATA%\Ultron\app,
    5. installs its Python and window dependencies,
    6. writes the AI key file (%USERPROFILE%\.openjarvis\cloud-keys.env),
    7. puts an "Ultron" icon on the Desktop and in the Start menu, and makes
       Ultron start by itself when Windows starts,
    8. starts Ultron.

  Safe to run again: it updates the app and keeps the user's settings.
  A log of every run is kept at %TEMP%\ultron-install.log.
  (ASCII only: Windows PowerShell 5.1 reads BOM-less scripts as ANSI.)
#>

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'   # Invoke-WebRequest is 10x slower with the progress bar
# Windows PowerShell 5.1 on older Windows 10 still offers TLS 1.0/1.1 first, which
# pypi.org, astral.sh and nodejs.org refuse: every download would fail.
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

$Setup     = Split-Path -Parent $MyInvocation.MyCommand.Path
$Package   = Split-Path -Parent $Setup
$Source    = Join-Path $Package 'app'
$Dest      = Join-Path $env:LOCALAPPDATA 'Ultron'
$App       = Join-Path $Dest 'app'
$NodeDir   = Join-Path $Dest 'node'
$UserHome  = Join-Path $env:USERPROFILE '.openjarvis'
$KeysFile  = Join-Path $UserHome 'cloud-keys.env'
$Pyw       = Join-Path $App '.venv\Scripts\pythonw.exe'
$UltronExe = Join-Path $App '.venv\Scripts\ultron.exe'
$Log       = Join-Path $env:TEMP 'ultron-install.log'
$RunKey    = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$Placeholder = 'nvapi-PASTE-YOUR-KEY-HERE'
$RealKeyLine = '(?m)^NVIDIA_API_KEY=nvapi-(?!PASTE-YOUR-KEY-HERE)\S{8,}'

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName Microsoft.VisualBasic

function Say($n, $msg) { Write-Host ""; Write-Host "[$n/8] $msg" -ForegroundColor Cyan }
function Ok($msg)      { Write-Host "      $msg" -ForegroundColor Green }
function Popup($msg, $icon = 'Information') {
    # TopMost owner: otherwise the box can open behind other windows and setup looks stuck.
    $owner = New-Object System.Windows.Forms.Form -Property @{ TopMost = $true }
    [void][System.Windows.Forms.MessageBox]::Show($owner, $msg, 'Ultron setup', 'OK', $icon)
    $owner.Dispose()
}
function Fail($msg) {
    Write-Host ""
    Write-Host "SETUP STOPPED: $msg" -ForegroundColor Red
    try { Stop-Transcript | Out-Null } catch {}
    Popup "Ultron could not be installed.`n`n$msg`n`nA log is saved at:`n$Log`n`nRunning 'Install Ultron' again is safe." 'Error'
    exit 1
}
# Any unexpected error still ends with a clear message instead of red text.
trap { Fail $_.Exception.Message }

# Tools installed a moment ago land in the registry PATH, not in this process.
function Update-Path {
    $m = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $u = [Environment]::GetEnvironmentVariable('Path', 'User')
    $env:Path = [Environment]::ExpandEnvironmentVariables("$NodeDir;$m;$u;$env:USERPROFILE\.local\bin")
}

function Have($cmd) { [bool](Get-Command $cmd -ErrorAction SilentlyContinue) }

# Run a command-line tool, show (and log) all its output, return its exit code.
# uv and npm print normal progress on stderr; with 'Stop' in effect PowerShell 5.1
# would treat that as fatal, so errors are judged by the exit code instead.
# No declared parameters on purpose: options such as --extra reach the tool unchanged.
function Run {
    $ErrorActionPreference = 'Continue'
    $exe  = $args[0]
    $rest = @($args | Select-Object -Skip 1)
    if (-not (Have $exe)) { Write-Host "      $exe not found" -ForegroundColor Red; return -1 }
    $global:LASTEXITCODE = -1
    & $exe @rest 2>&1 | ForEach-Object { "$_" } | Out-Host
    return $LASTEXITCODE
}

function Winget-Install($id) {
    if (-not (Have 'winget')) { return }
    Write-Host "      Installing $id (this can take a few minutes)..."
    $null = Run winget install --id $id --exact --silent --accept-source-agreements --accept-package-agreements
    Update-Path
}

# Vite (the Ultron window) needs Node 22.12 or newer.
function Node-OK {
    if (-not (Have 'node')) { return $false }
    try {
        $v = [version]((& node -v) -replace '^v', '')
        return ($v -ge [version]'22.12.0')
    } catch { return $false }
}

function Ask-Key {
    for ($try = 0; $try -lt 2; $try++) {
        $k = [Microsoft.VisualBasic.Interaction]::InputBox(
            "Paste the NVIDIA AI key you were given (it starts with nvapi-).`n`n" +
            "Leave it empty to add it later.", 'Ultron setup - AI key', '').Trim()
        if ($k -eq '') { return '' }
        if ($k -match '^nvapi-\S{8,}$') { return $k }
        Popup 'That does not look like an NVIDIA key. It should start with nvapi-' 'Warning'
    }
    return ''
}

Start-Transcript -Path $Log -Append | Out-Null
Write-Host "=============================================" -ForegroundColor Red
Write-Host "   U L T R O N   -   setup" -ForegroundColor Red
Write-Host "   Please keep this window open (10-20 min)." -ForegroundColor Red
Write-Host "=============================================" -ForegroundColor Red

# ---------------------------------------------------------------- 1. checks + key
Say 1 'Checking this PC...'
if (-not (Test-Path (Join-Path $Source 'pyproject.toml'))) {
    Fail ("The setup files are missing. Right-click the ZIP file, choose 'Extract All...', " +
          "then open the extracted folder and double-click 'Install Ultron' again.")
}
if ([Environment]::OSVersion.Version.Build -lt 17763) {
    Fail 'Ultron needs Windows 10 (version 1809 or newer) or Windows 11.'
}
$Arm = ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') -or ($env:PROCESSOR_ARCHITEW6432 -eq 'ARM64')
try { $null = Invoke-WebRequest 'https://pypi.org/simple/' -UseBasicParsing -Method Head -TimeoutSec 20 }
catch { Fail 'This PC cannot reach the internet. Connect to Wi-Fi and run setup again.' }
Ok 'Windows and internet OK'

# Ask for the key now, before the long download, while the user is still watching.
$template = Get-Content (Join-Path $Setup 'cloud-keys.env') -Raw
$NewKey = ''
if ($template -match 'NVIDIA_API_KEY=(nvapi-\S+)' -and $Matches[1] -ne $Placeholder) {
    $NewKey = $Matches[1]                       # built into this package
} elseif (-not ((Test-Path $KeysFile) -and ((Get-Content $KeysFile -Raw) -match $RealKeyLine))) {
    $NewKey = Ask-Key
    if ($NewKey -eq '') { Write-Host '      No key yet: Ultron will need one before it can answer.' -ForegroundColor Yellow }
}

# Stop a running copy so its files can be replaced.
Get-CimInstance Win32_Process -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -and $_.CommandLine -like "*$Dest\*" } |
    ForEach-Object { try { Stop-Process -Id $_.ProcessId -Force } catch {} }
Start-Sleep -Seconds 2

# ---------------------------------------------------------------- 2. uv
Say 2 'Installing the Python manager (uv)...'
Update-Path
if (-not (Have 'uv')) { Winget-Install 'astral-sh.uv' }
if (-not (Have 'uv')) {
    # Official installer from Astral, the makers of uv (per user, no admin).
    Invoke-RestMethod 'https://astral.sh/uv/install.ps1' | Invoke-Expression
    Update-Path
}
if (-not (Have 'uv')) { Fail 'Could not install uv (the Python manager).' }
Ok 'uv ready'

# ---------------------------------------------------------------- 3. Node.js
Say 3 'Installing Node.js (draws the Ultron window)...'
if (-not (Node-OK)) {
    # Ultron's own copy of Node: no admin rights, nothing system-wide.
    $rel  = (Invoke-RestMethod 'https://nodejs.org/dist/index.json') | Where-Object { $_.lts } | Select-Object -First 1
    $arch = if ($Arm) { 'arm64' } else { 'x64' }
    $name = "node-$($rel.version)-win-$arch"
    $zip  = Join-Path $env:TEMP "$name.zip"
    Write-Host "      Downloading Node.js $($rel.version)..."
    Invoke-WebRequest "https://nodejs.org/dist/$($rel.version)/$name.zip" -OutFile $zip -UseBasicParsing
    if (Test-Path $NodeDir) { Remove-Item $NodeDir -Recurse -Force }
    Expand-Archive $zip -DestinationPath $Dest -Force
    Rename-Item -Path (Join-Path $Dest $name) -NewName 'node'
    Remove-Item $zip -Force
    # Put it on the user PATH so Ultron finds it when Windows starts it.
    $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    if (-not $userPath) { $userPath = '' }
    if (($userPath -split ';') -notcontains $NodeDir) {
        [Environment]::SetEnvironmentVariable('Path', ($NodeDir + ';' + $userPath).TrimEnd(';'), 'User')
    }
    Update-Path
}
if (-not (Node-OK)) { Fail 'Could not set up Node.js 22.12 or newer.' }
Ok "Node.js $(& node -v) ready"

# ---------------------------------------------------------------- 4. copy app
Say 4 "Copying Ultron to $App ..."
New-Item -ItemType Directory -Force -Path $App | Out-Null
# /MIR keeps the copy exact; /XD leaves the installed dependencies in place;
# /R /W: don't retry a locked file for days.
& robocopy $Source $App /MIR /XD .venv node_modules /R:2 /W:2 /NFL /NDL /NJH /NJS /NP | Out-Null
if ($LASTEXITCODE -ge 8) { Fail "Copying files failed (robocopy code $LASTEXITCODE). Restart the PC and try again." }
$global:LASTEXITCODE = 0
Copy-Item (Join-Path $Setup 'ultron.ico') (Join-Path $Dest 'ultron.ico') -Force
Copy-Item (Join-Path $Setup 'uninstall.ps1') (Join-Path $Dest 'uninstall.ps1') -Force
Ok 'Files copied'

# ---------------------------------------------------------------- 5. dependencies
Say 5 'Downloading Ultron''s brain and voice parts (the long step)...'
# uv downloads its own Python 3.12 and never borrows one installed on the PC,
# so removing some other Python later can't break Ultron.
# Windows on ARM runs the x64 build, as the project's own CI does.
$env:UV_PYTHON_PREFERENCE = 'only-managed'
$py = if ($Arm) { 'cpython-3.12-windows-x86_64-none' } else { '3.12' }
Push-Location $App
$code = Run uv sync --locked --python $py --extra desktop --extra voice --extra ultron-desktop --extra browser
Pop-Location
if ($code -ne 0) { Fail "Installing the Python parts failed (uv exit $code). Check the internet connection and run setup again." }
Ok 'Python parts installed'

Push-Location (Join-Path $App 'frontend')
# The project pins npm 11 for its own CI; the npm that comes with Node LTS works fine.
$code = Run npm ci --engine-strict=false --no-audit --no-fund --loglevel=error
Pop-Location
if ($code -ne 0) { Fail "Installing the Ultron window parts failed (npm exit $code)." }
Ok 'Window parts installed'

# ---------------------------------------------------------------- 6. AI key + config
Say 6 'Setting up the AI connection...'
New-Item -ItemType Directory -Force -Path $UserHome | Out-Null
$utf8 = New-Object Text.UTF8Encoding $false
if (-not (Test-Path $KeysFile)) {
    if ($NewKey) { $template = $template.Replace($Placeholder, $NewKey) }
    [IO.File]::WriteAllText($KeysFile, $template, $utf8)
} elseif ($NewKey) {
    # Keep the user's other settings; only set the key (and the provider if missing).
    $text = Get-Content $KeysFile -Raw
    Copy-Item $KeysFile "$KeysFile.bak" -Force
    if ($text -match '(?m)^NVIDIA_API_KEY=.*$') { $text = [regex]::Replace($text, '(?m)^NVIDIA_API_KEY=.*$', "NVIDIA_API_KEY=$NewKey") }
    else { $text = $text.TrimEnd() + "`r`nNVIDIA_API_KEY=$NewKey`r`n" }
    if ($text -notmatch '(?m)^ULTRON_PROVIDER=') { $text = "ULTRON_PROVIDER=nvidia`r`n" + $text }
    [IO.File]::WriteAllText($KeysFile, $text, $utf8)
}
if (-not (Test-Path (Join-Path $UserHome 'config.toml'))) {
    $code = Run $UltronExe init --engine ollama --no-download --no-scan --no-analytics
    if ($code -ne 0) { Write-Host "      (first-run settings: exit $code, Ultron will make them itself)" -ForegroundColor Yellow }
}
Ok "Key file: $KeysFile"

# ---------------------------------------------------------------- 7. icons + autostart
Say 7 'Adding the Ultron icon and start-with-Windows...'
$shell = New-Object -ComObject WScript.Shell
function Make-Shortcut($path, $target, $arguments, $workdir) {
    $s = $shell.CreateShortcut($path)
    $s.TargetPath = $target
    $s.Arguments = $arguments
    $s.WorkingDirectory = $workdir
    $s.IconLocation = (Join-Path $Dest 'ultron.ico')
    $s.Description = 'Ultron voice assistant'
    $s.Save()
}
$desktop   = [Environment]::GetFolderPath('Desktop')            # follows a OneDrive Desktop too
$startMenu = Join-Path ([Environment]::GetFolderPath('Programs')) 'Ultron'
New-Item -ItemType Directory -Force -Path $startMenu | Out-Null
Make-Shortcut (Join-Path $desktop 'Ultron.lnk')   $Pyw '-m ultron.ultron_desktop --open' $App
Make-Shortcut (Join-Path $startMenu 'Ultron.lnk') $Pyw '-m ultron.ultron_desktop --open' $App
# Runs from TEMP so the uninstaller can delete the Ultron folder.
Make-Shortcut (Join-Path $startMenu 'Uninstall Ultron.lnk') "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" `
    "-NoProfile -ExecutionPolicy Bypass -File `"$Dest\uninstall.ps1`"" $env:TEMP
# Same Run entry the tray menu's "Start with Windows" toggle writes, so the two agree.
Set-ItemProperty -Path $RunKey -Name 'Ultron' -Value "`"$Pyw`" -m ultron.ultron_desktop"
Ok 'Desktop icon, Start menu entry and autostart added'

# ---------------------------------------------------------------- 8. start
Say 8 'Starting Ultron...'
Start-Process -FilePath $Pyw -ArgumentList '-m', 'ultron.ultron_desktop', '--open' -WorkingDirectory $App
Ok 'Ultron is starting (the first start takes about a minute)'
try { Stop-Transcript | Out-Null } catch {}

$keyNote = ''
if (-not ((Get-Content $KeysFile -Raw) -match $RealKeyLine)) {
    $keyNote = "`n`nIMPORTANT: no AI key was entered. Run 'Install Ultron' again and paste the key when asked."
}
Popup ("Ultron is installed!`n`n" +
       "- It starts by itself whenever this PC starts.`n" +
       "- To open it, double-click the red Ultron icon on the Desktop.`n" +
       "- Talk to it: say ""Ultron"", then your question.`n`n" +
       "The first time, it asks you to read three short sentences so it learns your voice." + $keyNote)
