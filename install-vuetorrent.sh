#!/usr/bin/env bash
# Install/update the official prebuilt stable WebUI, then enable it safely.
# Run as the qBittorrent service user: ./install-vuetorrent.sh
# Fedora provisioning can use: ./install-vuetorrent.sh --assets-only DIRECTORY
set -euo pipefail

assets_only=false
ui_dir="$HOME/vuetorrent"
if [ "${1:-}" = --assets-only ] && [ "$#" -eq 2 ]; then
  assets_only=true
  ui_dir="$2"
elif [ "$#" -ne 0 ]; then
  echo "Usage: $0 [--assets-only DIRECTORY]" >&2
  exit 1
fi
if ! "$assets_only" && [ "$(id -u)" -eq 0 ]; then
  echo "Run as the qBittorrent service user, without sudo; service control prompts for sudo." >&2
  exit 1
fi

upstream=https://github.com/VueTorrent/VueTorrent.git
if [ -d "$ui_dir/.git" ]; then
  [ "$(git -C "$ui_dir" remote get-url origin)" = "$upstream" ]
  [ "$(git -C "$ui_dir" branch --show-current)" = latest-release ]
  [ -z "$(git -C "$ui_dir" status --porcelain)" ]
  git -C "$ui_dir" pull --ff-only
elif [ -e "$ui_dir" ]; then
  echo "Refusing to overwrite existing non-Git directory: $ui_dir" >&2
  exit 1
else
  git clone --depth 1 --single-branch --branch latest-release "$upstream" "$ui_dir"
fi
test -f "$ui_dir/public/index.html"
echo "VueTorrent $(cat "$ui_dir/version.txt") installed in $ui_dir"
"$assets_only" && exit 0

config="$HOME/.config/qBittorrent/qBittorrent.conf"
unit="qbittorrent-nox@$(id -un).service"
test -f "$config"
sudo -v
# qBittorrent writes its settings on exit: stop before editing, not afterwards.
sudo systemctl stop "$unit"
backup="$(mktemp "${config}.before-vuetorrent.XXXXXX")"
cp -p "$config" "$backup"
restore_on_error() {
  cp -p "$backup" "$config"
  sudo systemctl start "$unit"
}
trap restore_on_error ERR
python3 - "$config" "$ui_dir" <<'PY'
import pathlib
import sys

config = pathlib.Path(sys.argv[1])
lines = config.read_text().splitlines()
start = lines.index('[Preferences]') + 1
end = next((i for i in range(start, len(lines)) if lines[i].startswith('[')), len(lines))
settings = {
    r'WebUI\AlternativeUIEnabled': 'true',
    r'WebUI\RootFolder': sys.argv[2],
}
section = [line for line in lines[start:end] if line.split('=', 1)[0] not in settings]
section.extend(f'{key}={value}' for key, value in settings.items())
lines[start:end] = section
config.write_text('\n'.join(lines) + '\n')
PY
sudo systemctl start "$unit"
sudo systemctl is-active --quiet "$unit"
trap - ERR
echo "VueTorrent enabled. Previous settings: $backup"
