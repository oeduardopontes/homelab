#!/usr/bin/env bash
# Runs once per machine (chezmoi tracks that it ran). Generates a fresh,
# machine-specific ed25519 key for GitHub if one doesn't already exist --
# deliberately NOT restored from Bitwarden or any other machine, so a
# compromised machine only ever exposes its own key. ~/.ssh/config
# (managed separately by chezmoi as private_dot_ssh/private_config)
# already points GitHub at this exact path.
set -euo pipefail

KEY="$HOME/.ssh/id_ed25519"

if [ -f "$KEY" ]; then
  echo "SSH key already exists at $KEY, skipping generation."
  exit 0
fi

mkdir -p "$HOME/.ssh"
chmod 700 "$HOME/.ssh"

echo "No SSH key found -- generating a new ed25519 keypair for this machine."
echo "You'll be prompted for a passphrase (recommended)."
ssh-keygen -t ed25519 -C "$(whoami) - $(hostname)" -f "$KEY"

cat <<EOF

Key generated at $KEY.

Two manual follow-ups (not automated, both touch live credentials):
  1. Register the public key with GitHub:
       gh ssh-key add "$KEY.pub" --title "$(hostname) - \$(date +%Y-%m-%d)"
     (needs the admin:public_key scope -- if missing, run:
       gh auth refresh -h github.com -s admin:public_key)
  2. Back the private key up to Bitwarden as an SSH Key item -- see
     dotfiles/README.md "Secrets via Bitwarden" for the exact command.
EOF
