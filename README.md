# Homelab — Media, Gaming & File Sharing Servers

This repository manages two homelab servers:

| Host | OS | Hardware | Role |
|---|---|---|---|
| **`<fedora-host>.local`** | Fedora 44 | — | Media & torrents (Jellyfin, qBittorrent, Samba) |
| **`<arch-host>.local`** | Omarchy 4.5.0 (Arch-based) | AZW ME mini, Intel N150, 12 GB RAM | Media, torrents, game streaming, ROM manager |

Agents should read [AGENTS.md](AGENTS.md) before making changes.

Also includes personal dotfiles: see [`dotfiles/`](dotfiles/README.md) (chezmoi-managed
`.bashrc`, `.gitconfig`, `.XCompose` — `chezmoi apply` installs them) and
[`keyboard-setup/`](keyboard-setup/README.md) (dead-key fix for GNOME/Wayland, <fedora-host> only).

---

## Repository layout

```
├── AGENTS.md                   # Agent instructions for both servers
├── README.md                   # This file
├── setup-fedora-media.sh       # One-shot provisioning for <fedora-host> (Fedora)
├── install-vuetorrent.sh       # VueTorrent installer (both servers)
├── install-search-plugins.sh   # qBittorrent search plugin installer (both servers)
│
├── jellyfin/                   # Jellyfin config export (original Arch paths)
├── qbittorrent/                # qBittorrent config export (original Arch paths)
├── samba/                      # Samba smb.conf (original Arch paths)
│
├── arch-server/                     # arch-server-specific configs (live as of 2026-11-25)
│   ├── romm/                   #   RomM Docker Compose + env template
│   ├── samba/                  #   Samba smb.conf for arch-server
│   ├── qbittorrent/            #   qBittorrent conf + categories for arch-server
│   ├── sunshine/               #   Sunshine config + DPMS wake script
│   ├── hypr/                   #   Hyprland autostart (headless virtual display)
│   ├── ufw/                    #   UFW firewall rules script
│   ├── disable-desktop.sh      #   Switch arch-server to headless mode (stops SDDM)
│   ├── enable-desktop.sh       #   Re-enable SDDM + Hyprland desktop
│   ├── fstab.example           #   Data-drive fstab entries (replace UUIDs)
│   └── starship.toml           #   Shell prompt config
│
├── dotfiles/                   # chezmoi source directory
└── keyboard-setup/             # GNOME/Wayland dead-key fix
```

---

## arch-server — Omarchy (Arch) quick reference

### Hardware

- **Machine:** AZW ME mini, Intel N150 (4 cores, no HT), 12 GB RAM
- **Root:** 60 GB NVMe, btrfs on LUKS (`/dev/mapper/root`), Snapper snapshots
- **Boot:** eMMC (`/dev/mmcblk0p1`), vfat
- **Storage:**
  - `/mnt/1TB` — 1 TB NVMe, exFAT — **primary media** (Movies, TV)
  - `/mnt/Backups` — 4 TB NVMe, exFAT — **removed 2026-12-01** (drive no longer installed; fstab entry retained, Samba share removed)
  - `/mnt/2TB` — 2 TB NVMe, ext4 — Games/ROMs, eXo collections

### Services (all enabled at boot)

| Service | Type | Port(s) | Notes |
|---|---|---|---|
| Jellyfin 12.2 | systemd (`jellyfin.service`) | 8096 | Media on `/mnt/1TB/Media/Movies` |
| qBittorrent-nox 5.3.0 | systemd (`qbittorrent-nox@<USER>.service`) | 8080 (WebUI), 16207 (peer) | VueTorrent 2.37.0 |
| Samba | systemd (`smb.service`, `nmb.service`) | 139, 445 | Shares: `1TB` → `/mnt/1TB`, `2TB` → `/mnt/2TB` |
| RomM | Docker Compose (`~/romm/`) | 80 | ROMs on `/mnt/2TB/Games/ROMS/` |
| Sunshine | systemd user (`app-dev.lizardbyte.app.Sunshine.service`) | 47984-48010 | Game streaming for Moonlight |
| Docker 29.9.2 | systemd (`docker.service`) | — | Hosts RomM + MariaDB |
| SSH | systemd (`sshd.service`) | 22 (rate-limited) | — |
| Avahi | systemd (`avahi-daemon.service`) | 5353 | mDNS (`<arch-host>.local`) |
| UFW | systemd (`ufw.service`) | — | See [`arch-server/ufw/rules.sh`](arch-server/ufw/rules.sh) |

### 1. RomM (ROM Manager)

[RomM](https://github.com/rommapp/romm) runs as two Docker containers — the app and a
MariaDB database — managed by Docker Compose in `~/romm/`.

**ROM library** lives on the 2TB drive at `/mnt/2TB/Games/ROMS/`, organized by
platform:

```
/mnt/2TB/Games/ROMS/
├── cps1/     ├── gba/      ├── naomi/    ├── ps2/      ├── snes/
├── fbneo/    ├── gamegear/  ├── nes/      ├── psx/      ├── xbox360/
├── mame/     └── sms/
```

**Setup from scratch:**

```bash
mkdir -p ~/romm/{config,library/bios,assets}
cp arch-server/romm/docker-compose.yml ~/romm/
cp arch-server/romm/env.example ~/romm/.env
# Edit .env — generate secrets and optionally fill in IGDB/ScreenScraper keys:
#   python3 -c 'import secrets; print(secrets.token_hex(32))'
nano ~/romm/.env
cd ~/romm && docker compose up -d
```

The WebUI is at `http://<arch-host>.local/` (port 80).

**Data volumes** (`romm_mysql_data`, `romm_romm_resources`, `romm_romm_redis_data`)
hold the database, metadata cache, and Redis data. Back up `mysql_data` for full
library/metadata continuity; the ROMs themselves are on the host filesystem.

**Save states and screenshots** are stored in `~/romm/assets/users/` per user,
organized by platform and ROM ID.

### 2. Jellyfin

Jellyfin 12.2 is installed from Arch packages (`jellyfin-server`,
`jellyfin-web`, `jellyfin-ffmpeg`). Data lives in `/var/lib/jellyfin/`.

**Media library** points to `/mnt/1TB/Media/Movies` (the only library root
configured). There is no Shows library yet — the `/mnt/1TB/Media/TV` directory
exists but is not added in Jellyfin. Add it via the web UI if needed.

The 4 TB `/mnt/Backups` drive that held additional movies has been removed, so
only `/mnt/1TB` is available for media.

**WebUI:** `http://<arch-host>.local:8096`

### 3. qBittorrent

Same setup pattern as <fedora-host>. qBittorrent-nox 5.3.0 runs as a system service.

| Component | arch-server configuration |
|---|---|
| qBittorrent | `qbittorrent-nox` 5.3.0, `qbittorrent-nox@<USER>.service` |
| WebUI | `http://<arch-host>.local:8080`, VueTorrent 2.37.0 |
| VueTorrent assets | `/home/<USER>/vuetorrent`, `latest-release` branch |
| Settings | `/home/<USER>/.config/qBittorrent/qBittorrent.conf` |
| Search plugins | Same 7 upstream plugins as <fedora-host> (no nyaasi) |
| Default save path | `/mnt/1TB/Media/Movies` |
| Categories | Movies → `/mnt/1TB/Media/Movies`, Shows → `/mnt/1TB/Media/TV` |
| Peer port | 16207 |

Install/update VueTorrent and search plugins using the shared scripts
([`install-vuetorrent.sh`](install-vuetorrent.sh),
[`install-search-plugins.sh`](install-search-plugins.sh)).

### 4. Samba

Two shares: `1TB` → `/mnt/1TB` and `2TB` → `/mnt/2TB`. Valid users: `<USER>`. The `Backups` share was removed on 2026-12-01 together with that drive.

**Setup:**

```bash
sudo cp arch-server/samba/smb.conf /etc/samba/smb.conf
sudo smbpasswd -a <USER>
sudo systemctl enable --now smb nmb
```

Access: `\\arch-server\1TB` / `\\arch-server\2TB`, or `smb://<arch-host>.local/1TB` / `smb://<arch-host>.local/2TB`

### 5. Sunshine (game streaming)

[Sunshine](https://github.com/LizardByte/Sunshine) is the Omarchy-packaged build,
running as a **user-level** systemd service. It allows Moonlight clients on the LAN
to stream the desktop.

The service unit is `app-dev.lizardbyte.app.Sunshine.service` (enabled in the user
session). For headless / monitor-asleep streaming on Hyprland:

- [`arch-server/hypr/autostart.lua`](arch-server/hypr/autostart.lua) creates a
  virtual output (`HEADLESS-1`) on login so Moonlight still works with no
  physical monitor attached.
- [`arch-server/sunshine/sunshine.conf`](arch-server/sunshine/sunshine.conf)
  switches capture to Wayland (`capture = wlr`) and runs
  [`arch-server/sunshine/sunshine-wake.sh`](arch-server/sunshine/sunshine-wake.sh)
  (`~/.local/bin/sunshine-wake.sh`) in `global_prep_cmd` to wake DPMS before a
  stream starts. Replace `<USER>` with your Linux username when copying
  `sunshine.conf` to `~/.config/sunshine/sunshine.conf`.

**Admin UI:** `https://<arch-host>.local:47990` (first-time pairing via browser).

**Firewall:** Ports 47984, 47989, 47990, 48010 (TCP) and 47998–48000, 48002,
48010 (UDP) are open to private networks.

### 6. Firewall (UFW)

All rules are captured in [`arch-server/ufw/rules.sh`](arch-server/ufw/rules.sh). To apply
from scratch:

```bash
sudo bash arch-server/ufw/rules.sh <LAN_SUBNET>
```

Pass your LAN subnet in CIDR notation (e.g. `192.168.1.0/24`).

### 7. Drive mounts

Data drives are mounted via `/etc/fstab`. See
[`arch-server/fstab.example`](arch-server/fstab.example) for the template — replace the
placeholder UUIDs with values from `blkid`.

The exFAT drive (`/mnt/1TB`) has no POSIX permissions — ownership
comes from the `uid` and `gid` mount options.

### 8. Desktop environment (and headless toggle)

arch-server runs the full Omarchy desktop stack:

- **Hyprland** (tiling Wayland compositor) via SDDM display manager (with autologin)
- **Neovim** with LazyVim config
- **Starship** prompt — config exported to [`arch-server/starship.toml`](arch-server/starship.toml)
- **KDE Connect** for phone integration (port 1716)
- **Moonlight** client (for streaming from other machines)
- **Chromium**, **Brave**, **Zen Browser**
- **Obsidian**, **Signal**, **Telegram**, **Bitwarden**

To free up RAM/CPU by running arch-server headless (keeping Jellyfin, qBittorrent,
Samba, Docker/RomM, and SSH running, while stopping SDDM, Hyprland, and
Sunshine):

```bash
# Run over SSH so stopping SDDM doesn't close your terminal
sudo ./arch-server/disable-desktop.sh
```

To restore the graphical session (and Sunshine):

```bash
sudo ./arch-server/enable-desktop.sh
```

### 9. System maintenance

- **Snapper** manages btrfs snapshots of the root subvolume (config: `root`)
- **Package manager:** `pacman` + `yay` (AUR helper)
- Omarchy kernel: `linux-omarchy` (currently 7.2.15)
- Full package list: ~200 explicitly installed packages (inspect with `pacman -Qe`)

---

## <fedora-host> — Fedora quick start (one script)

On Fedora, [`setup-fedora-media.sh`](setup-fedora-media.sh) does sections 1–4
below in one go (tested on Fedora 44, hostname `<fedora-host>`):

```bash
sudo ./setup-fedora-media.sh
```

It prompts for the Samba password(s) of your user (and any optional extra Samba user). Safe to re-run.

What it does / how it differs from the Arch setup:

- **Drive:** the exFAT `Backups` drive (found by label) is moved from the
  desktop automount (`/run/media/$USER/Backups`, login-only) to an `/etc/fstab`
  mount at **`/mnt/Backups`**. The path is case-sensitive and matches the drive
  label; the live server already has an empty `/mnt/backups` directory on the
  root filesystem, so a lowercase path silently uses the wrong filesystem.
  exFAT has no POSIX permissions, so ownership and
  read access come from mount options (`uid`/`gid`, `fmask=0022,dmask=0022`);
  `context=samba_share_t` lets Samba serve it with SELinux enforcing.
- **Packages:** Jellyfin comes from **RPM Fusion free** (enabled by the
  script). Its full `ffmpeg` conflicts with Fedora's stock `ffmpeg-free` /
  `lib*-free`, so the script runs `dnf install --allowerasing ffmpeg` first.
- **Boot:** `jellyfin`, `smb`, `nmb`, `avahi-daemon` and
  `qbittorrent-nox@<user>` are enabled system services; each has a drop-in
  with `RequiresMountsFor=/mnt/Backups` so it waits for the drive.
- **Hostnames:** `<fedora-host>.local` via Avahi (mDNS); plain `<fedora-host>` via
  Samba's NetBIOS name (`nmb`) plus LLMNR in systemd-resolved
  (`/etc/systemd/resolved.conf.d/10-llmnr.conf`). Some phones only resolve
  the `.local` name.
- **Firewall:** firewalld (default zone) opens samba, mdns, llmnr, 8096/tcp,
  7359/udp, 8080/tcp.
- **qBittorrent:** the `Shows` category saves to `Media/TV` (the folder that
  exists and that Jellyfin reads). The official stable VueTorrent build is
  installed in the service user's `~/vuetorrent` and enabled as the WebUI.
- **Jellyfin settings:** only `library-root-default/` is restored. The
  exported `/etc/jellyfin/*.xml` files are from an older Jellyfin; on a fresh
  database Jellyfin 12.x crashes migrating them (`no such table:
  __EFMigrationsHistory`). Finish the web setup wizard at
  `http://<fedora-host>:8096` and, if the libraries don't show up, add
  `/mnt/Backups/Media/Movies` (Movies) and `/mnt/Backups/Media/TV` (Shows).
- **Two network connections:** with wired + Wi-Fi on the same subnet, IPv4
  `.local` lookups time out. The script sets `allow-interfaces=<default-route
  interface>` in `/etc/avahi/avahi-daemon.conf`.
- **Don't run `/usr/lib64/jellyfin/jellyfin` by hand as root** — it creates
  root-owned files and runs outside systemd. If that happens:
  `sudo chown -R jellyfin:jellyfin /etc/jellyfin /var/lib/jellyfin /var/cache/jellyfin /var/log/jellyfin`
  then `sudo systemctl reset-failed jellyfin && sudo systemctl restart jellyfin`.

Endpoints: `http://<fedora-host>:8096` (Jellyfin), `http://<fedora-host>:8080`
(qBittorrent), `\\<fedora-host>\Backups` / `smb://<fedora-host>.local/Backups` (Samba) —
all also work with `.local`.

---

## Shared: package names by distro

| Component | Arch / Omarchy | Debian/Ubuntu | Fedora |
|---|---|---|---|
| Jellyfin server | `jellyfin-server` | `jellyfin` (or official apt repo) | `jellyfin-server` (RPM Fusion) |
| Jellyfin web UI | `jellyfin-web` | bundled | bundled |
| Jellyfin ffmpeg | `jellyfin-ffmpeg` | `jellyfin-ffmpeg` | `jellyfin-ffmpeg` |
| Samba | `samba` | `samba` | `samba` |
| qBittorrent (headless) | `qbittorrent-nox` | `qbittorrent-nox` | `qbittorrent-nox` |
| Docker | `docker`, `docker-compose` | `docker.io`, `docker-compose-v2` | `docker-ce` |

Service unit names are consistent across distros (systemd): `jellyfin`,
`smb`/`nmb` (Debian/Ubuntu sometimes uses `smbd`/`nmbd`), `qbittorrent-nox@<user>`.

---

## Shared: Jellyfin setup (from exported configs)

### Files (copy into place, then `chown -R jellyfin:jellyfin`)

- `jellyfin/system.xml`, `network.xml`, `encoding.xml`, `database.xml`,
  `logging.default.json` → `/etc/jellyfin/`
- `jellyfin/library-root-default/` → `/var/lib/jellyfin/root/default/`

### Path substitution required

The `.mblink` files and `options.xml` under `library-root-default/` contain
the **absolute path to the media drive** (`/mnt/<DRIVE-UUID>/Media/Movies`
etc). On a new machine, after mounting your media drive:

```bash
NEW_MOUNT=/mnt/your-new-mount-path
grep -rl "<DRIVE-UUID>" jellyfin/library-root-default/ \
  | xargs sed -i "s#/mnt/<DRIVE-UUID>#$NEW_MOUNT#g"
```

### Firewall (ufw example — adjust subnet)

```bash
sudo ufw allow from <LAN_SUBNET> to any port 8096 proto tcp comment 'Jellyfin - LAN only'
sudo ufw allow from <LAN_SUBNET> to any port 7359 proto udp comment 'Jellyfin discovery - LAN only'
```

---

## Shared: qBittorrent setup

### Files

All go in `~/.config/qBittorrent/` for the service user:

- `qbittorrent/qBittorrent.conf` — main settings (WebUI credentials are intentionally omitted)
- `qbittorrent/categories.json` — category save paths (**needs path substitution**)
- `qbittorrent/qBittorrent-data.conf` — UI state (optional)
- `qbittorrent/watched_folders.json` — empty on export

A fresh install uses qBittorrent's temporary WebUI password from its systemd
journal (`journalctl -u qbittorrent-nox@<user>`). Set a unique username and
password in the WebUI immediately. Re-running `setup-fedora-media.sh` preserves
the existing credentials from the local service configuration.

### VueTorrent & search plugins

```bash
./install-vuetorrent.sh       # Installs/updates VueTorrent
./install-search-plugins.sh   # Installs/updates the 7 upstream search plugins
```

Both scripts work on <fedora-host> and arch-server.

---

## Shared: Samba setup

```bash
sudo cp samba/smb.conf /etc/samba/smb.conf   # or arch-server/samba/smb.conf
# Edit path= and usernames to match the target host
sudo smbpasswd -a <USER>
sudo systemctl enable --now smb nmb
```

---

## Known gotchas

- **Jellyfin's database** (`/var/lib/jellyfin/data/jellyfin.db`)
  stores *absolute file paths* for every media item. If you copy that
  database to a new host where the mount path differs, rewrite paths
  inside the SQLite DB (`BaseItems.Path`, `BaseItemImageInfos.Path`,
  `MediaStreamInfos.Path`).
- **A "guest" network share the OS auto-mounts** (e.g. via udisks/GVFS at
  `/run/media/$USER/...`) is tied to your login session and won't be mounted
  when a system service starts at boot — always use `/etc/fstab`.
- **`ufw` blocks LAN devices by default** even though `localhost` works.
  "It works on the server but not from my phone" almost always means a
  missing firewall rule.
- **exFAT drives have no POSIX permissions** — services that need to read
  media (Jellyfin) must be granted access via the mount-option `uid`/`gid`
  or `fmask`/`dmask`, not `chmod`/`chown`.
- **arch-server Samba** exports only `/mnt/1TB` and `/mnt/2TB`. The former `Backups`
  share was removed on 2026-12-01 along with the 4 TB drive.
