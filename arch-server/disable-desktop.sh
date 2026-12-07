#!/usr/bin/env bash
# Switch the Arch/Omarchy server to headless mode by disabling SDDM and the Hyprland
# desktop session (including user-scope GUI/streaming services like Sunshine).
# System server services (Jellyfin, qBittorrent, Samba, Docker/RomM, SSH) keep running.
#
# Run over SSH (recommended):  sudo ./arch-server/disable-desktop.sh
set -euo pipefail

[ "$(id -u)" -eq 0 ] || { echo "Run with sudo: sudo $0"; exit 1; }

svc_user="${SUDO_USER:-$(logname 2>/dev/null || true)}"

echo "==> Switching default boot target to multi-user.target (headless)"
systemctl set-default multi-user.target

echo "==> Disabling and stopping sddm.service (Hyprland + Sunshine)"
systemctl disable sddm.service
if systemctl is-active --quiet sddm.service; then
  systemctl stop sddm.service
fi

echo
echo "Desktop environment disabled (default target: $(systemctl get-default))."
echo "Core server services:"
qb_unit="qbittorrent-nox@${svc_user:-<user>}.service"
for unit in jellyfin.service "$qb_unit" smb.service nmb.service docker.service sshd.service; do
  printf "  %-32s %s\n" "$unit" "$(systemctl is-active "$unit" || true)"
done
echo
free -h
