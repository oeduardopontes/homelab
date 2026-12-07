# keyboard-setup

Keyboard customization for this machine (Fedora + GNOME/Wayland, `us(intl)` keyboard layout):

## `XCompose` (Dead-Key Sanity Fix)

The `~/.XCompose` configuration is managed via chezmoi in [`../dotfiles/dot_XCompose`](../dotfiles/dot_XCompose) and applied via `chezmoi apply` (see the [`dotfiles/`](../dotfiles) README).

On `us(intl)`, the `'`, `` ` ``, `Shift+6` (`^`) and `Shift+'` (`"`) keys are dead keys (`dead_acute`, `dead_grave`, `dead_circumflex`, `dead_diaeresis`). By default they compose with almost any letter (e.g. `'` + `t` silently eats the apostrophe and does nothing useful), which breaks normal typing (`don't`, `~config`, etc.). This configuration overrides every dead key so it **only** composes with the letters that produce a real accented character:

- `dead_acute` (`'`) → only `c`/`C` (→ ç/Ç); everything else types a literal `'` followed by the next character.
- `dead_tilde` (`~`) → only vowels (ã õ ẽ ĩ ũ) and `n`/`N` (→ ñ/Ñ).
- `dead_grave` (`` ` ``) → only vowels (à è ì ò ù).
- `dead_circumflex` (`^`) → only vowels (â ê î ô û).
- `dead_diaeresis` (`"`) → only vowels (ä ë ï ö ü).

All other keys after a dead key (consonants, digits) just insert the dead key's plain character followed by that key, instead of composing or silently dropping the dead key.

## Usage

Run `chezmoi apply` to install `~/.XCompose`. Afterwards, restart your applications, log out and back in, or restart IBus for the compose rules to take effect.
