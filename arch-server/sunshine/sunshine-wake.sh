#!/usr/bin/env bash
# Wake Hyprland displays via DPMS before Sunshine starts a Moonlight stream.
# Install to ~/.local/bin/sunshine-wake.sh (chmod +x) and reference it in
# ~/.config/sunshine/sunshine.conf's global_prep_cmd.
export XDG_RUNTIME_DIR="/run/user/$(id -u)"
sig="$(ls -1 "$XDG_RUNTIME_DIR/hypr/" 2>/dev/null | head -n1)"
if [ -n "$sig" ]; then
  HYPRLAND_INSTANCE_SIGNATURE="$sig" hyprctl dispatch 'hl.dsp.dpms("on")' >/dev/null 2>&1 || true
fi
