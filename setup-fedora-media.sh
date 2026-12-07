#!/usr/bin/env bash
# Fedora setup for the media server + sharing stack (Jellyfin, Samba, qBittorrent).
# Run from the repo root:  sudo ./setup-fedora-media.sh
#
# What it does:
#   1. Mounts the "Backups" exFAT drive at a stable boot-time path (/mnt/Backups)
#      via /etc/fstab, instead of the login-session automount under /run/media.
#      The path is case-sensitive: it matches the drive label and the live server.
#   2. Installs Jellyfin (RPM Fusion free), Samba, qBittorrent-nox.
#   3. Restores configs from this repo, rewriting the old mount path.
#   4. Enables everything as system services that start at boot and wait for the drive.
#   5. Makes the host reachable as both "<hostname>" (NetBIOS + LLMNR) and
#      "<hostname>.local" (mDNS/Avahi), and opens the LAN firewall ports.
set -euo pipefail

[ "$(id -u)" -eq 0 ] || { echo "Run with sudo: sudo $0"; exit 1; }

repo_dir="$(cd "$(dirname "$0")" && pwd)"
svc_user="${SUDO_USER:-${HOMELAB_USER:-}}"
if [ -z "$svc_user" ]; then
  read -rp "Service username to run qBittorrent/own Samba shares: " svc_user
fi
svc_home="$(getent passwd "$svc_user" | cut -d: -f6)"
svc_uid="$(id -u "$svc_user")"
svc_gid="$(id -g "$svc_user")"
default_host="$(hostname -s)"
host_name="${HOMELAB_HOST:-}"
if [ -z "$host_name" ]; then
  read -rp "Hostname for this server [$default_host]: " host_name
  host_name="${host_name:-$default_host}"
fi
drive_label="Backups"
new_mount="/mnt/Backups"
old_mount="/mnt/<DRIVE-UUID>"
work_dir="$(mktemp -d)"
trap 'rm -rf "$work_dir"' EXIT

echo "==> 1/6 Backups drive -> $new_mount (fstab, boot-time)"
drive_dev="$(blkid -L "$drive_label")"
drive_uuid="$(blkid -s UUID -o value "$drive_dev")"
mkdir -p "$new_mount"
# exFAT has no POSIX permissions: ownership/permissions come from mount options.
# fmask/dmask 0022 lets the jellyfin service account read; samba_share_t lets Samba
# serve it under SELinux (Jellyfin/qBittorrent run unconfined and are unaffected).
fstab_line="UUID=$drive_uuid $new_mount exfat uid=$svc_uid,gid=$svc_gid,fmask=0022,dmask=0022,nosuid,nodev,nofail,x-systemd.device-timeout=30s,context=system_u:object_r:samba_share_t:s0 0 0"
if ! grep -q "UUID=$drive_uuid" /etc/fstab; then
  cp /etc/fstab /etc/fstab.bak.$(date +%s)
  echo "$fstab_line" >> /etc/fstab
fi
# Release the desktop automount, then mount at the stable path.
for auto_mnt in $(findmnt -rno TARGET -S "$drive_dev" | grep '^/run/media/' || true); do
  umount "$auto_mnt"
done
systemctl daemon-reload
mountpoint -q "$new_mount" || mount "$new_mount"
mount_unit="$(systemd-escape -p --suffix=mount "$new_mount")"

echo "==> 2/6 Packages"
if ! rpm -q rpmfusion-free-release >/dev/null 2>&1; then
  dnf install -y "https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-$(rpm -E %fedora).noarch.rpm"
fi
# Fedora's stock ffmpeg-free/lib*-free conflict with RPM Fusion's full ffmpeg,
# which Jellyfin requires. --allowerasing swaps them (standard RPM Fusion step).
dnf install -y --allowerasing ffmpeg
dnf install -y jellyfin samba samba-client qbittorrent-nox avahi nss-mdns git python3

echo "==> 3/6 Jellyfin"
cp -r "$repo_dir/jellyfin" "$work_dir/jellyfin"
grep -rl "$old_mount" "$work_dir/jellyfin" | xargs -r sed -i "s#$old_mount#$new_mount#g"
install -d /var/lib/jellyfin/root/default
# Only the library folders are restored. The exported /etc/jellyfin XMLs are from
# an older Jellyfin; on a fresh database Jellyfin 12.x crashes migrating them
# ("no such table: __EFMigrationsHistory"), so let it generate its own.
cp -r "$work_dir"/jellyfin/library-root-default/* /var/lib/jellyfin/root/default/
chown -R jellyfin:jellyfin /etc/jellyfin /var/lib/jellyfin

echo "==> 4/6 Samba"
extra_smb_user="${SAMBA_EXTRA_USER:-}"
if [ -z "$extra_smb_user" ] && [ -t 0 ]; then
  read -rp "Additional Samba-only username (leave empty to skip): " extra_smb_user
fi
valid_smb_users="$svc_user"
if [ -n "$extra_smb_user" ]; then
  id "$extra_smb_user" >/dev/null 2>&1 || useradd -M -s /usr/sbin/nologin "$extra_smb_user"
  valid_smb_users="$svc_user, $extra_smb_user"
fi
sed -e "s#$old_mount#$new_mount#g" \
    -e "s#force user = <USER>#force user = $svc_user#" \
    -e "s#force group = <USER>#force group = $svc_user#" \
    -e "s#valid users = <USER>#valid users = $valid_smb_users#" \
    "$repo_dir/samba/smb.conf" > "$work_dir/smb.conf"
# Advertise the NetBIOS name so Windows/macOS/Linux can reach plain "<hostname>".
sed -i "/^\[global\]/a\\   netbios name = ${host_name^^}\\n   multicast dns register = no" "$work_dir/smb.conf"
[ -f /etc/samba/smb.conf ] && cp /etc/samba/smb.conf /etc/samba/smb.conf.bak.$(date +%s)
install -m 0644 "$work_dir/smb.conf" /etc/samba/smb.conf
testparm -s /etc/samba/smb.conf >/dev/null
echo "Set the Samba password for $svc_user:"; smbpasswd -a "$svc_user"
if [ -n "$extra_smb_user" ]; then
  echo "Set the Samba password for $extra_smb_user:"; smbpasswd -a "$extra_smb_user"
fi

echo "==> 5/6 qBittorrent"
# Download first, then stop qBittorrent before replacing its saved settings.
runuser -u "$svc_user" -- bash "$repo_dir/install-vuetorrent.sh" --assets-only "$svc_home/vuetorrent"
runuser -u "$svc_user" -- bash "$repo_dir/install-search-plugins.sh"
if systemctl is-active --quiet "qbittorrent-nox@$svc_user.service"; then
  systemctl stop "qbittorrent-nox@$svc_user.service"
fi
qb_conf_dir="$svc_home/.config/qBittorrent"
install -d -o "$svc_user" -g "$svc_user" "$qb_conf_dir"
qb_config="$qb_conf_dir/qBittorrent.conf"
# Keep existing credentials on this host only. A fresh install lets
# qBittorrent generate its per-session bootstrap password.
sed -e "s#$old_mount#$new_mount#g" -e "s#/home/<USER>#$svc_home#g" "$repo_dir/qbittorrent/qBittorrent.conf" |
  sed -E '/^WebUI\\(Username|Password_[^=]+)=/d' > "$work_dir/qBittorrent.conf"
if [ -f "$qb_config" ]; then
  sed -nE '/^WebUI\\(Username|Password_PBKDF2)=/p' "$qb_config" > "$work_dir/qb-webui"
  sed -i "/^\[Preferences\]$/r $work_dir/qb-webui" "$work_dir/qBittorrent.conf"
fi
install -m 0600 -o "$svc_user" -g "$svc_user" "$work_dir/qBittorrent.conf" "$qb_config"
for qb_file in categories.json qBittorrent-data.conf watched_folders.json; do
  sed "s#$old_mount#$new_mount#g" "$repo_dir/qbittorrent/$qb_file" > "$qb_conf_dir/$qb_file"
done
# Jellyfin reads Media/TV (there is no Media/Shows on this drive) - keep them in sync.
sed -i "s#$new_mount/Media/Shows#$new_mount/Media/TV#g" "$qb_conf_dir/categories.json"
# Install the prebuilt stable UI; qBittorrent needs the parent of public/.
sed -i -e 's#^WebUI\\AlternativeUIEnabled=.*#WebUI\\AlternativeUIEnabled=true#' \
       -e "s#^WebUI\\\\RootFolder=.*#WebUI\\\\RootFolder=$svc_home/vuetorrent#" \
       "$qb_conf_dir/qBittorrent.conf"
chown -R "$svc_user:$svc_user" "$qb_conf_dir"
if [ ! -f /usr/lib/systemd/system/qbittorrent-nox@.service ]; then
  cat > /etc/systemd/system/qbittorrent-nox@.service <<'EOF'
[Unit]
Description=qBittorrent-nox service for user %I
Wants=network-online.target
After=network-online.target nss-lookup.target

[Service]
Type=exec
User=%i
ExecStart=/usr/bin/qbittorrent-nox
Restart=on-failure

[Install]
WantedBy=multi-user.target
EOF
fi

echo "==> 6/6 Boot ordering, hostnames, firewall"
# Every service waits for the drive at boot.
for unit_name in jellyfin.service smb.service "qbittorrent-nox@$svc_user.service"; do
  install -d "/etc/systemd/system/$unit_name.d"
  cat > "/etc/systemd/system/$unit_name.d/10-backups-drive.conf" <<EOF
[Unit]
RequiresMountsFor=$new_mount
After=$mount_unit
EOF
done

# <hostname>.local -> Avahi (mDNS). <hostname> -> NetBIOS (nmb) + LLMNR (resolved).
hostnamectl set-hostname "$host_name"
install -d /etc/systemd/resolved.conf.d
cat > /etc/systemd/resolved.conf.d/10-llmnr.conf <<'EOF'
[Resolve]
LLMNR=yes
MulticastDNS=no
EOF
systemctl restart systemd-resolved

# Wired + Wi-Fi on the same subnet confuses Avahi (IPv4 .local lookups time out).
# Publish only on the interface that carries the default route.
main_iface="$(ip -4 route show default | awk '{print $5; exit}')"
if [ -n "$main_iface" ]; then
  sed -i -E "s/^#?allow-interfaces=.*/allow-interfaces=$main_iface/" /etc/avahi/avahi-daemon.conf
  grep -q '^allow-interfaces=' /etc/avahi/avahi-daemon.conf || \
    sed -i "/^\[server\]/a allow-interfaces=$main_iface" /etc/avahi/avahi-daemon.conf
fi

fw_zone="$(firewall-cmd --get-default-zone)"
for fw_service in samba mdns llmnr jellyfin; do
  firewall-cmd --permanent --zone="$fw_zone" --add-service="$fw_service" 2>/dev/null || true
done
firewall-cmd --permanent --zone="$fw_zone" --add-port=8096/tcp --add-port=7359/udp --add-port=8080/tcp --add-port=5355/udp --add-port=5355/tcp
firewall-cmd --reload

systemctl daemon-reload
systemctl enable --now avahi-daemon jellyfin smb nmb "qbittorrent-nox@$svc_user.service"
systemctl restart avahi-daemon jellyfin smb nmb "qbittorrent-nox@$svc_user.service"

echo
echo "Done. Services (all enabled at boot):"
systemctl is-enabled jellyfin smb nmb avahi-daemon "qbittorrent-nox@$svc_user.service" | paste - - - - -
echo "  Jellyfin:    http://$host_name:8096        http://$host_name.local:8096"
echo "  qBittorrent: http://$host_name:8080        http://$host_name.local:8080"
echo "  Samba:       \\\\$host_name\\Backups          smb://$host_name.local/Backups"
