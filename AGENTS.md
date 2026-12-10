# Homelab agent instructions

This repository manages two Linux servers:

- **`<fedora-host>.local`** — Fedora 44 media server
- **`<arch-host>.local`** — Omarchy 4.5.0 (Arch-based) media/gaming server

Read the relevant README section and inspect the live server before changing it.
The exported configuration files in the repo root (`jellyfin/`, `qbittorrent/`,
`samba/`) contain historical Arch paths from the original export and are used by
the Fedora setup script. The `arch-server/` directory contains live configs for
the Arch/Omarchy server.

## Ask before provisioning or connecting

Do not assume hostnames, usernames, or passwords. Whenever setting up,
re-provisioning, or connecting to a server:

1. **Hostnames & SSH targets:** Ask the user for the target hostname(s) or SSH
   config aliases (for `<fedora-host>.local` and `<arch-host>.local`) before
   running remote commands.
2. **Usernames:** Ask the user which Linux/service username (`<USER>`) to run
   services under (e.g. `qbittorrent-nox@<USER>.service`) and whether any
   additional Samba share usernames should be configured.
3. **Passwords & secrets:** Ask the user which credentials they want to
   configure (Samba passwords, qBittorrent WebUI login, RomM `.env`, etc.) and
   have them enter secrets directly in their terminal or via a secret prompt
   rather than writing them into repo files or command histories. On a fresh
   qBittorrent install, read the temporary bootstrap password from
   `journalctl -u qbittorrent-nox@<USER>` and prompt the user to set their chosen
   WebUI credentials immediately.
4. **LAN subnet:** Ask the user for their LAN CIDR subnet (e.g. `192.168.1.0/24`)
   before applying firewall rules such as `arch-server/ufw/rules.sh`.

## Access and service control

- Passwordless SSH does not imply passwordless sudo.
  - **Fedora server:** Use `sudo -n` to check; if unavailable, prepare the change
    and give the owner a concrete terminal command. Do not request sudo
    passwords in chat.
  - **Arch/Omarchy server:** `sudo -n` works for some commands (snapper, ufw,
    btrfs, ls). For others, same rule — prepare and hand off.
- Keep private keys, passwords, WebUI cookies, usernames, hostnames, and API
  keys outside the repository. RomM's `.env` contains secrets; only
  `env.example` (empty template) is committed. Never hardcode or commit default
  passwords or password hashes (such as Samba passwords or qBittorrent
  `WebUI\Username` / `WebUI\Password_PBKDF2`).
- If systemd warns that unit files changed on disk, run
  `sudo systemctl daemon-reload` before subsequent service control.

## Arch/Omarchy server: service inventory

Verified on 2026-11-25:

| Service | Unit / Method | Config location |
|---|---|---|
| Jellyfin 12.2 | `jellyfin.service` | `/var/lib/jellyfin/` (data), library → `/mnt/1TB/Media/Movies` |
| qBittorrent-nox 5.3.0 | `qbittorrent-nox@<USER>.service` | `~/.config/qBittorrent/` |
| VueTorrent 2.37.0 | (part of qBittorrent) | `~/vuetorrent/` (`latest-release` git branch) |
| Samba | `smb.service`, `nmb.service` | `/etc/samba/smb.conf` (shares `1TB`, `2TB`) |
| RomM (latest) | Docker Compose in `~/romm/` | `~/romm/docker-compose.yml`, `~/romm/.env` |
| MariaDB (latest) | Docker Compose (container `romm-db`) | (managed by RomM compose) |
| Sunshine | `app-dev.lizardbyte.app.Sunshine.service` (user) | `~/.config/sunshine/sunshine.conf` |
| Docker 29.9.2 | `docker.service` | default |
| UFW | `ufw.service` | see `arch-server/ufw/rules.sh` |
| Snapper | `snapper-cleanup.timer` | config `root`, btrfs snapshots |

### Drives

| Mount | Size | FS | Content |
|---|---|---|---|
| `/mnt/1TB` | 1 TB | exFAT | **Primary media** — `Media/Movies`, `Media/TV` |
| `/mnt/Backups` | 4 TB | exFAT | **Removed 2026-12-01** — drive no longer installed; fstab entry retained, Samba share removed |
| `/mnt/2TB` | 2 TB | ext4 | Games — `Games/ROMS/` (RomM), `eXo/` |

All mounted via `/etc/fstab` with `nofail`. exFAT ownership comes from mount
options (`uid=1000,gid=1000`).

### RomM (ROM Manager)

RomM runs in Docker and is managed by `docker compose` in `~/romm/`.

- **ROM library:** `/mnt/2TB/Games/ROMS/` → mounted as `/romm/library/roms`
  inside the container.
- **Platforms on disk:** cps1, fbneo, gamegear, gba, mame, naomi, nes, ps2, psx,
  sms, snes, xbox360.
- **Data volumes:** `romm_mysql_data` (database), `romm_romm_resources`
  (metadata), `romm_romm_redis_data` (cache).
- **Secrets:** `~/romm/.env` — not committed. Copy `arch-server/romm/env.example`
  and fill in. The auth secret and DB passwords were generated randomly on first
  setup.
- **WebUI:** `http://<arch-host>.local/` (port 80).
- **To restart:** `cd ~/romm && docker compose restart`
- **To update:** `cd ~/romm && docker compose pull && docker compose up -d`

Do not modify the compose file without checking that the volume mounts and
environment variables still match. The MariaDB data volume holds the full
library metadata — losing it means re-scanning all ROMs.

### Sunshine (game streaming)

Sunshine is a **user-level** systemd service (not a system service). It starts
automatically with the graphical session.

- Check status: `systemctl --user status app-dev.lizardbyte.app.Sunshine.service`
- Restart: `systemctl --user restart app-dev.lizardbyte.app.Sunshine.service`
- Admin UI: `https://<arch-host>.local:47990`
- Headless capture: uses `capture = wlr` + `~/.local/bin/sunshine-wake.sh` in
  `~/.config/sunshine/sunshine.conf` (do not put `$(...)` inline in
  `sunshine.conf`, because Sunshine expands `$...` variables before execution)
  and `HEADLESS-1` in `~/.config/hypr/autostart.lua` (see
  `arch-server/sunshine/` and `arch-server/hypr/`).

Do not stop Sunshine from a system-level `systemctl` call — it runs in the user
session scope. Note that disabling the desktop environment via
`arch-server/disable-desktop.sh` stops `sddm.service` and switches the default
target to `multi-user.target`, which also tears down Hyprland and Sunshine while
keeping all system server services (`jellyfin`, `qbittorrent-nox@<USER>`, `smb`,
`nmb`, `docker`, `sshd`) running; `arch-server/enable-desktop.sh` reverses this.

## Fedora server: qBittorrent — preserve the complete setup

Verified on 2026-11-07:

| Component | Live configuration |
| --- | --- |
| qBittorrent | `qbittorrent-nox` 5.2.4, system service `qbittorrent-nox@<USER>.service` |
| WebUI | `http://<fedora-host>.local:8080`, VueTorrent 2.36.1 |
| VueTorrent assets | `/home/<USER>/vuetorrent`, official `latest-release` branch |
| WebUI settings | `WebUI\AlternativeUIEnabled=true`, `WebUI\RootFolder=/home/<USER>/vuetorrent` |
| Settings | `/home/<USER>/.config/qBittorrent/qBittorrent.conf` |
| Search engine | Python 3; `/home/<USER>/.local/share/qBittorrent/nova3/` |
| Search plugins | `eztv`, `limetorrents`, `piratebay`, `solidtorrents`, `torlock`, `torrentproject`, `torrentscsv`, plus third-party `nyaasi` |
| Torrent state | `/home/<USER>/.local/share/qBittorrent/BT_backup/` |
| Media destinations | `/mnt/Backups/Media/Movies` and `/mnt/Backups/Media/TV` |

The media mount path is **case-sensitive**: the live server mounts the drive at
`/mnt/Backups` (capital B), matching the drive label. Do not "fix" it to
`/mnt/backups`; a lowercase directory also exists on the root filesystem, and
writing there leaves the drive unreferenced while services appear healthy.

`install-search-plugins.sh` manages only the seven upstream plugins. The
`nyaasi` plugin on the live server is a third-party addition, not from
[qbittorrent/search-plugins](https://github.com/qbittorrent/search-plugins);
the installer neither installs nor updates it.

## Shared: qBittorrent guidance (both servers)

For qBittorrent installation, repair or migration, include **both VueTorrent
assets and search plugins**, not just the server package or exported config.
Check current versions instead of assuming the dated versions above remain current.

- Use `install-vuetorrent.sh` as the service user to install/update the WebUI
  and enable it with a configuration backup and a controlled stop/start.
  The configured root is the directory containing `public/`, not `public/` itself.
- Use `install-search-plugins.sh` as the service user to install/update the seven
  standard plugins. It requires Git and Python 3, and needs no sudo.
- `setup-fedora-media.sh` invokes both installers for fresh provisioning on the
  Fedora server only. Do not run it on the Arch/Omarchy server or to repair one
  feature on the live server.
- Stop qBittorrent **before** editing its configuration: it saves settings on exit.
  Preserve WebUI credentials, torrent state and existing categories/save paths.
- Open VueTorrent's **Search** page to initialize the search runner. For an
  already initialized engine, use the plugin manager's **Check for updates** action
  to reload installed plugins; enable previously disabled engines there if needed.
- Jackett is not installed by the search installer; it requires a separate service
  and API key. Do not assume the standard plugins need Jackett.
- WebUI API calls require login. An unauthenticated HTTP 403 does not mean search
  is broken; do not disable authentication to make verification easier.

After changes on either server, verify:

```bash
ssh <host> 'systemctl is-active qbittorrent-nox@<USER>.service'
ssh <host> 'curl -fsS http://localhost:8080/ | grep -i VueTorrent'
ssh <host> 'python3 -I -X utf8 ~/.local/share/qBittorrent/nova3/nova2.py --capabilities'
```

A prior Ubuntu search through Torrents.csv returned 25 results. This confirms
that plugin worked at verification time, not that every site is always reachable.
See README for installation, update and rollback instructions.
