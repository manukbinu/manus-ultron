#!/usr/bin/env bash
# Builds Ultron-for-Windows.zip: a one-click installer package for a Windows PC.
#
#   windows-installer/build.sh            # asks for the NVIDIA key (input hidden)
#   windows-installer/build.sh --no-key   # leave it out: setup asks for it on the PC
#
# Output: windows-installer/dist/Ultron-for-Windows.zip (git-ignored: it can hold the key).
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$HERE/.." && pwd)"
PKG="$HERE/package"
STAGE="$(mktemp -d)/Ultron-for-Windows"
ZIP="$HERE/dist/Ultron-for-Windows.zip"
mkdir -p "$HERE/dist"
trap 'rm -rf "$(dirname "$STAGE")"' EXIT

[[ -f "$REPO/pyproject.toml" ]] || { echo "OpenUltron repo not found at $REPO" >&2; exit 1; }

KEY=""
if [[ "${1:-}" != "--no-key" ]]; then
  read -r -s -p "Paste the NVIDIA key (nvapi-...), or press Enter to skip: " KEY; echo
  if [[ -n "$KEY" && ! "$KEY" =~ ^nvapi-[A-Za-z0-9_-]{8,}$ ]]; then
    echo "That doesn't look like an NVIDIA key (it should start with nvapi-)." >&2; exit 1
  fi
fi

echo "Staging package..."
mkdir -p "$STAGE/app"
cp -R "$PKG/." "$STAGE/"
# Tracked and new (not ignored) files, minus what a Windows PC never uses: the 77 MB
# macOS Ollama binary, the README demo videos and this installer folder itself.
# Files deleted locally are skipped so rsync can't fail.
(cd "$REPO" && git ls-files -z --cached --others --exclude-standard) |
  grep -zv -e "^desktop/src-tauri/binaries/" -e "^windows-installer/" -e '^assets/.*\.\(gif\|webp\)$' |
  while IFS= read -r -d '' f; do if [[ -e "$REPO/$f" ]]; then printf "%s\0" "$f"; fi; done |
  rsync -a --from0 --files-from=- "$REPO/" "$STAGE/app/"

# Shortcut icon from the project logo.
"$REPO/.venv/bin/python" -I - "$REPO/assets/ultron-logo.png" "$STAGE/setup/ultron.ico" <<'PY'
import sys
from PIL import Image
img = Image.open(sys.argv[1]).convert("RGBA")
side = max(img.size)
square = Image.new("RGBA", (side, side), (0, 0, 0, 0))
square.paste(img, ((side - img.width) // 2, (side - img.height) // 2))
square.save(sys.argv[2], sizes=[(256, 256), (64, 64), (48, 48), (32, 32), (16, 16)])
PY

if [[ -n "$KEY" ]]; then
  KEY="$KEY" perl -pi -e 's/nvapi-PASTE-YOUR-KEY-HERE/$ENV{KEY}/' "$STAGE/setup/cloud-keys.env"
fi

# Windows batch and PowerShell files want CRLF line endings.
for f in "$STAGE/Install Ultron.cmd" "$STAGE/setup/"*.ps1 "$STAGE/setup/cloud-keys.env" "$STAGE/"*.txt; do
  [[ -f "$f" ]] && perl -pi -e 's/\r?\n/\r\n/' "$f"
done

rm -f "$ZIP"
(cd "$(dirname "$STAGE")" && zip -qr -X "$ZIP" "Ultron-for-Windows")
echo "Done: $ZIP ($(du -h "$ZIP" | cut -f1))"
if [[ -n "$KEY" ]]; then
  echo "Note: the ZIP contains the NVIDIA key. Send it only to the person it's for."
else
  echo "No key inside: setup will ask for it on the Windows PC."
fi
