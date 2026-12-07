#!/usr/bin/env bash
# Re-enable the SDDM + Hyprland desktop session on the Arch/Omarchy server (including
# autologin and user-scope services such as Sunshine for Moonlight game streaming).
#
# Run:  sudo ./arch-server/enable-desktop.sh
set -euo pipefail

[ "$(id -u)" -eq 0 ] || { echo "Run with sudo: sudo $0"; exit 1; }

echo "==> Switching default boot target to graphical.target"
systemctl set-default graphical.target

echo "==> Enabling and starting sddm.service (Hyprland + Sunshine)"
systemctl enable sddm.service
systemctl start sddm.service

svc_user="${SUDO_USER:-$(logname 2>/dev/null || true)}"
[ -n "$svc_user" ] || { echo "Set SUDO_USER or run via sudo from your user account."; exit 1; }
svc_uid="$(id -u "$svc_user")"
if [ -d "/run/user/$svc_uid" ]; then
  echo "==> Waiting for Hyprland and restarting Sunshine"
  for _ in $(seq 1 30); do
    if sudo -u "$svc_user" XDG_RUNTIME_DIR="/run/user/$svc_uid" \
        systemctl --user is-active --quiet wayland-wm@hyprland.desktop.service; then
      break
    fi
    sleep 1
  done
  sudo -u "$svc_user" XDG_RUNTIME_DIR="/run/user/$svc_uid" \
    systemctl --user restart app-dev.lizardbyte.app.Sunshine.service || true
fi

echo
echo "Desktop environment enabled (default target: $(systemctl get-default))."
printf "  %-32s %s\n" "sddm.service" "$(systemctl is-active sddm.service || true)"
echo
free -h
