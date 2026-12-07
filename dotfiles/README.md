# dotfiles

Home-directory config managed with [chezmoi](https://www.chezmoi.io/),
sourced from this folder. Plain config (`.bashrc`, `.gitconfig`,
`.XCompose`, `.ssh/config`) plus secrets injected from Bitwarden at
apply time — see "Secrets via Bitwarden" below.

## Files

| Source | Applies to |
|---|---|
| `dot_bashrc` | `~/.bashrc` |
| `dot_gitconfig` | `~/.gitconfig` |
| `dot_XCompose` | `~/.XCompose` (dead-key fix — see [`../keyboard-setup/README.md`](../keyboard-setup/README.md)) |
| `private_dot_ssh/private_config` | `~/.ssh/config` (0600, dir 0700 — `private_` prefix), points GitHub at `~/.ssh/id_ed25519` |
| `.chezmoiscripts/run_once_after_generate-github-ssh-key.sh` | runs once per machine, generates `~/.ssh/id_ed25519` if missing |

### SSH key: per-machine, not synced

Deliberately **not** managed as a chezmoi/Bitwarden secret template. Each
machine generates and keeps its own ed25519 keypair (via the run-once
script above) — the private key never leaves the machine that made it, so
one compromised machine only exposes its own key, not every machine's.
After the script generates a key on a new machine, two manual follow-ups
(shown in the script's own output too):

```bash
gh ssh-key add ~/.ssh/id_ed25519.pub --title "$(hostname) - $(date +%Y-%m-%d)"
# needs the admin:public_key scope; if missing:
gh auth refresh -h github.com -s admin:public_key
```

Then back the new private key up to Bitwarden as an SSH Key item (for
disaster recovery only — never auto-restored to another machine):

```bash
bw get template item.sshkey | jq \
  --arg name "GitHub SSH - $(hostname)" \
  --arg pub "$(cat ~/.ssh/id_ed25519.pub)" \
  --arg priv "$(cat ~/.ssh/id_ed25519)" \
  '.name=$name | .sshKey.publicKey=$pub | .sshKey.privateKey=$priv' \
  | bw encode | bw create item
```

Example: register the key with GitHub (`<hostname> - YYYY-MM-DD`), back it up
to Bitwarden, and optionally switch `git` and `gh` to SSH.

## Setup on a new machine

```bash
# install chezmoi (no sudo needed, installs to ~/.local/bin)
sh -c "$(curl -fsLS get.chezmoi.io)" -- -b ~/.local/bin

# point chezmoi at this folder (adjust path to wherever you clone this repo)
mkdir -p ~/.config/chezmoi
cat > ~/.config/chezmoi/chezmoi.toml <<EOF
sourceDir = "$HOME/path/to/homelab-config/dotfiles"
EOF

chezmoi diff    # review what would change
chezmoi apply   # apply it
```

`~/.config/chezmoi/chezmoi.toml` is machine-local (not tracked in this
repo) since the clone path differs per machine.

## Secrets via Bitwarden

Secrets are injected at `chezmoi apply` time straight from Bitwarden, so
nothing sensitive is ever committed to this repo. chezmoi has built-in
template functions that shell out to the `bw` CLI:

```
{{ (bitwarden "item" "item-name").login.password }}
{{ (bitwardenFields "item" "item-name").fieldName.value }}
```

These only work while a session is unlocked:

```bash
bw login              # once per machine
export BW_SESSION="$(bw unlock --raw)"   # once per shell session
```

chezmoi detects the `.tmpl` suffix and renders it at `apply` time,
dropping the `.tmpl` extension in the target path — the destination file
holds the literal secret (protected by `private_`/0600 permissions,
outside git), while only the template (with the `bitwarden` function
call, no secret) is committed.

### Cloudflare API token (wired up)

- Source: `private_dot_bashrc.d/private_cloudflare.sh.tmpl` → renders to
  `~/.bashrc.d/cloudflare.sh` (0600), which `.bashrc`'s existing
  `~/.bashrc.d/*` loop already sources automatically.
- Reads the Bitwarden item named exactly **`Cloudflare API Token`**
  (login item, token in the password field).
- Sets `CLOUDFLARE_API_TOKEN` in every new shell — used by `wrangler`,
  Terraform, and any script that reads that env var.

To set this up on a machine (create the token once in the Cloudflare
dashboard, then per-machine just needs Bitwarden unlocked + apply):

```bash
# 1. dash.cloudflare.com -> My Profile -> API Tokens -> Create Token
#    (scope it to only what you need)
# 2. Store it in Bitwarden as a login item named "Cloudflare API Token",
#    token in the password field -- via the web vault/app, or:
bw get template item.login | jq \
  --arg pw "PASTE_TOKEN_HERE" \
  '.name="Cloudflare API Token" | .login.password=$pw' \
  | bw encode | bw create item

# 3. Apply (needs BW_SESSION set, see above; if the item was just
#    created, `bw sync` first -- see "Gotchas" below)
bw sync
chezmoi apply
```

### GitHub API token (wired up)

Separate from `gh`'s own auth (which stays as-is — SSH for git,
keyring-managed OAuth token for `gh` itself, both untouched here).
This is a plain PAT for scripts/tools that read `GITHUB_TOKEN` directly
(Terraform, GitHub Actions run locally via `act`, various CLIs).

- Source: `private_dot_bashrc.d/private_github.sh.tmpl` → renders to
  `~/.bashrc.d/github.sh` (0600), sourced automatically same as
  `cloudflare.sh` above.
- Reads the Bitwarden item named exactly **`GitHub API Token`** (login
  item, token in the password field).

Setup (same shape as the Cloudflare token above):

```bash
# 1. github.com -> Settings -> Developer settings -> Personal access
#    tokens -> generate one scoped to only what you need
# 2. Store it in Bitwarden as a login item named "GitHub API Token":
bw get template item.login | jq \
  --arg pw "PASTE_TOKEN_HERE" \
  '.name="GitHub API Token" | .login.password=$pw' \
  | bw encode | bw create item

# 3. Apply
bw sync   # if the item was just created and bw's cache is stale
chezmoi apply
```

`~/.config/gh/hosts.yml` (the `gh` CLI's own token) stays untouched by
chezmoi — `gh` already manages that itself.

## Gotchas (hit these setting this up — save yourself the round trip)

- **`bw get item "..."` says "Not found" right after creating the item.**
  Happened for both the Cloudflare and GitHub tokens. The `bw` CLI keeps
  its own local cache and doesn't auto-refresh it just because you added
  an item through the web vault/app (or even via `bw create item` in a
  different session). Fix: `bw sync`, then retry. If it's still not
  found, double check the item name is character-for-character exact
  (`bitwarden "item" "Cloudflare API Token"` does an exact-name lookup,
  not fuzzy) and that it's a **login** item (`"type":1`), not a secure
  note — the templates read `.login.password`.
- **`chezmoi apply` prompts for your master password once per secret
  it renders**, not once total, if `BW_SESSION` isn't exported in that
  shell (each `bw` invocation unlocks independently). Export
  `BW_SESSION="$(bw unlock --raw)"` first if you're about to apply
  multiple Bitwarden-backed templates in one go.
- **`gh ssh-key add` can 404** the first time with `HTTP 404: Not Found
  ... needs the "admin:public_key" scope` — `gh auth login`'s default
  token scopes don't include it. Fix: `gh auth refresh -h github.com -s
  admin:public_key` (interactive browser approval), then retry.
- Any command that unlocks Bitwarden or generates key material needs
  **your own terminal**, not a command run on your behalf — master
  passwords and private key generation shouldn't pass through a third
  party's shell, even briefly.
