#!/usr/bin/env bash
# UFW firewall rules for the Arch/Omarchy server.
# Run with sudo: sudo ./arch-server/ufw/rules.sh <LAN_SUBNET>
# Example:       sudo ./arch-server/ufw/rules.sh 192.168.1.0/24
set -euo pipefail

lan_subnet="${1:-${LAN_SUBNET:-}}"
if [ -z "$lan_subnet" ]; then
  read -rp "LAN subnet in CIDR notation (e.g. 192.168.1.0/24): " lan_subnet
fi
[ -n "$lan_subnet" ] || { echo "Usage: sudo $0 <LAN_SUBNET>"; exit 1; }

ufw --force enable
ufw default deny incoming
ufw default allow outgoing

# SSH — rate-limited, LAN only
ufw limit from "$lan_subnet" to any port 22 proto tcp comment 'sshd - LAN only'

# LocalSend — LAN only
ufw allow from "$lan_subnet" to any port 53317 proto udp comment 'LocalSend - LAN only'
ufw allow from "$lan_subnet" to any port 53317 proto tcp comment 'LocalSend - LAN only'

# Docker DNS
ufw allow from 172.16.0.0/12 to 172.17.0.1 port 53 proto udp comment 'allow-docker-dns'
ufw allow from 192.168.0.0/16 to 172.17.0.1 port 53 proto udp comment 'allow-docker-dns'

# Jellyfin — LAN only
ufw allow from "$lan_subnet" to any port 8096 proto tcp comment 'Jellyfin Web - LAN only'
ufw allow from "$lan_subnet" to any port 7359 proto udp comment 'Jellyfin discovery - LAN only'

# Samba — LAN only
ufw allow from "$lan_subnet" to any port 137,138,139,445 proto udp comment 'Samba - LAN only'
ufw allow from "$lan_subnet" to any port 139,445 proto tcp comment 'Samba - LAN only'

# qBittorrent WebUI — LAN only
ufw allow from "$lan_subnet" to any port 8080 proto tcp comment 'qBittorrent WebUI - LAN only'

# qBittorrent peer port — open to all
ufw allow 16207 comment 'qBittorrent'

# Avahi mDNS — LAN only
ufw allow from "$lan_subnet" to any port 5353 proto udp comment 'Avahi mDNS - LAN only'

# RomM — LAN only
ufw allow from "$lan_subnet" to any port 80 proto tcp comment 'RomM Web - LAN only'

# Sunshine game streaming — private networks
for port_tcp in 47984 47989 47990 48010; do
  for net in 10.0.0.0/8 172.16.0.0/12 192.168.0.0/16; do
    ufw allow from "$net" to any port "$port_tcp" proto tcp comment 'sunshine'
  done
done
for port_udp in 5353 47998 47999 48000 48002 48010; do
  for net in 10.0.0.0/8 172.16.0.0/12 192.168.0.0/16; do
    ufw allow from "$net" to any port "$port_udp" proto udp comment 'sunshine'
  done
done

echo "UFW rules applied for LAN $lan_subnet."
ufw status verbose
