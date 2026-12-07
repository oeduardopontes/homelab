#!/usr/bin/env bash
# Run as the qBittorrent service user. No sudo or WebUI password is needed.
set -euo pipefail

plugins=(eztv limetorrents piratebay solidtorrents torlock torrentproject torrentscsv)
plugin_dir="${XDG_DATA_HOME:-$HOME/.local/share}/qBittorrent/nova3/engines"
work_dir="$(mktemp -d)"
trap 'rm -rf "$work_dir"' EXIT
git clone --quiet --depth 1 https://github.com/qbittorrent/search-plugins.git "$work_dir/upstream"

# Check syntax before replacing any installed plugins.
for plugin in "${plugins[@]}"; do
  python3 - "$work_dir/upstream/nova3/engines/$plugin.py" <<'PY'
import ast
import pathlib
import sys
path = pathlib.Path(sys.argv[1])
ast.parse(path.read_text(), filename=str(path))
PY
done
install -d "$plugin_dir"
for plugin in "${plugins[@]}"; do
  install -m 0644 "$work_dir/upstream/nova3/engines/$plugin.py" "$plugin_dir/$plugin.py"
done
echo "Installed ${#plugins[@]} search plugins from upstream $(git -C "$work_dir/upstream" rev-parse --short HEAD):"
printf '  %s\n' "${plugins[@]}"
echo "Open VueTorrent > Search to initialize the search engine."
echo "If search was already open, use Search plugins > Check for updates to reload plugins."
