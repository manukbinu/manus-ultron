# One-click Windows installer

Builds `Ultron-for-Windows.zip`: hand it to someone who doesn't code. They unzip it,
double-click **Install Ultron**, and get the desktop orb, a Desktop icon and
start-with-Windows. No admin rights, no Python or Git needed on their PC.

## Build (macOS or Linux, from the repo root)

```bash
uv sync --extra desktop --extra voice --extra ultron-desktop --extra browser   # once
windows-installer/build.sh            # asks for an NVIDIA key (input hidden)
windows-installer/build.sh --no-key   # setup asks for the key on the PC instead
```

Output: `windows-installer/dist/Ultron-for-Windows.zip` (git-ignored). Get a free key
(`nvapi-...`) at [build.nvidia.com](https://build.nvidia.com). **A ZIP built with a key
contains that key: share it privately, never in a repo or public channel.**

## What setup does on the PC

1. Checks Windows 10 1809+ and internet; asks for the key if none is built in.
2. Installs [uv](https://docs.astral.sh/uv/) per user (winget, else Astral's installer).
3. Uses Node.js 22.12+ if present, else unpacks its own copy into
   `%LOCALAPPDATA%\Ultron\node` (no admin).
4. Copies the app to `%LOCALAPPDATA%\Ultron\app`; `uv sync` with a uv-managed Python 3.12;
   `npm ci` for the HUD.
5. Writes `%USERPROFILE%\.openjarvis\cloud-keys.env` with `ULTRON_PROVIDER=nvidia`
   (talks to NVIDIA directly, no OmniRoute), keeping any existing settings.
6. Adds Desktop and Start menu shortcuts and the same `HKCU\...\Run` entry as the tray's
   "Start with Windows".
7. Starts Ultron.

Re-running it updates the app. Log: `%TEMP%\ultron-install.log`.
Uninstall: Start menu > Ultron > Uninstall Ultron.

## Files

- `package/Install Ultron.cmd` - what the user double-clicks
- `package/setup/install.ps1`, `uninstall.ps1` - Windows PowerShell 5.1 compatible, ASCII only
- `package/setup/cloud-keys.env` - key file template (placeholder key)
- `package/READ ME FIRST.txt` - plain-language instructions for the user
- `build.sh` - stages the app (tracked files minus macOS binaries and demo media),
  makes the icon, converts line endings to CRLF, zips

Not yet tested on every Windows setup: company laptops with AppLocker/WDAC or
restricted PowerShell can block it.
