<#
  Removes Ultron: stops it, removes autostart, icons and the app folder.
  Keeps the settings folder (%USERPROFILE%\.openjarvis) unless the user says otherwise,
  and leaves uv installed (other programs may use it).
#>
$ErrorActionPreference = 'Continue'
Set-Location $env:TEMP    # never sit inside the folder we are about to delete
Add-Type -AssemblyName System.Windows.Forms

$Dest     = Join-Path $env:LOCALAPPDATA 'Ultron'
$App      = Join-Path $Dest 'app'
$NodeDir  = Join-Path $Dest 'node'
$UserHome = Join-Path $env:USERPROFILE '.openjarvis'

function Ask($msg) {
    $owner = New-Object System.Windows.Forms.Form -Property @{ TopMost = $true }
    $r = [System.Windows.Forms.MessageBox]::Show($owner, $msg, 'Uninstall Ultron', 'YesNo', 'Question')
    $owner.Dispose()
    return ($r -eq 'Yes')
}

if (-not (Ask 'Remove Ultron from this PC?')) { exit 0 }
$wipe = Ask ("Also delete Ultron's memory, voiceprint, AI key and downloaded files (frees several GB)?`n`n" +
             "Choose No to keep them for a later reinstall.")

Get-CimInstance Win32_Process |
    Where-Object { $_.CommandLine -and $_.CommandLine -like "*$Dest\*" } |
    ForEach-Object { try { Stop-Process -Id $_.ProcessId -Force } catch {} }
Start-Sleep -Seconds 2

Remove-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name 'Ultron' -ErrorAction SilentlyContinue
Remove-Item (Join-Path ([Environment]::GetFolderPath('Desktop')) 'Ultron.lnk') -ErrorAction SilentlyContinue
Remove-Item (Join-Path ([Environment]::GetFolderPath('Programs')) 'Ultron') -Recurse -Force -ErrorAction SilentlyContinue

# Take Ultron's own Node.js copy off the user PATH (setup added it there).
$userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
if ($userPath) {
    $kept = ($userPath -split ';') | Where-Object { $_ -and $_ -ne $NodeDir }
    [Environment]::SetEnvironmentVariable('Path', ($kept -join ';'), 'User')
}

if ($wipe) {
    Remove-Item $UserHome -Recurse -Force -ErrorAction SilentlyContinue
    if (Get-Command uv -ErrorAction SilentlyContinue) { & uv cache clean 2>&1 | Out-Null }
}

Remove-Item $Dest -Recurse -Force -ErrorAction SilentlyContinue
if (Test-Path $Dest) {
    # This script itself lives in $Dest: finish the job from a separate process.
    Start-Process cmd.exe -ArgumentList '/c', "timeout /t 3 >nul & rmdir /s /q `"$Dest`"" -WorkingDirectory $env:TEMP -WindowStyle Hidden
}
$owner = New-Object System.Windows.Forms.Form -Property @{ TopMost = $true }
[void][System.Windows.Forms.MessageBox]::Show($owner, 'Ultron has been removed.', 'Uninstall Ultron')
