# Dev tools check prompt (zsh)

Paste this into an AI assistant (e.g. Claude) to get a single, safe,
read-only shell command that reports which dev tools are installed,
without trusting `PATH` alone and without installing anything. Works on
any machine running zsh — `brew` is only expected/checked on a Mac.

---

Check whether these tools are installed on this computer: brew (if you are on a Mac), node, git, gh, npm, npx.
Make the command robust for zsh. Do not use zsh special parameter names or tied parameters as variables, especially path or status. Use prefixed variable names such as tool_exe, tool_rc, candidate_exe, and version_text.

Rules:
- Do not install anything.
- Use exactly one shell command.
- Make the command robust for zsh.
- Do not use variable names like path that can affect PATH in zsh.
- Do not trust PATH alone.
- First detect the OS (Mac vs Linux, e.g. via `uname`), and use that to decide which common install locations to check:
  - Mac: `/opt/homebrew/bin` (Apple Silicon) and `/usr/local/bin` (Intel) for brew and brew-installed tools.
  - Linux (any distro — Ubuntu, Fedora, Arch, etc. all share the same layout): `/usr/bin` and `/usr/local/bin`; also check `/snap/bin` since Ubuntu commonly installs tools (e.g. node, gh) via snap.
  - Only check for brew at all if the OS is Mac.
- Check these common install locations directly first, then fall back to command lookup.
- For each tool, find the executable first.
- Run the executable by absolute path to get its version.
- For git: Apple Git does not count. If the version contains "Apple Git", show git as not installed.
- If on a Mac and brew is missing, stop and only explain how I should install Homebrew.

Output only the results in this format:
 ✅ node is installed (v25.2.1)
❌ git (not installed)

Keep any explanation short and simple, for non-technical people.
