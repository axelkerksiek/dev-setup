# dev-setup

Sets up a computer for development: apps, tools, shell, git and Claude Code settings.

```
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/axelkerksiek/dev-setup/main/bootstrap.sh)"
```

It works on Apple Silicon Macs, Ubuntu, and Debian 13 or newer. A new Ubuntu has no `curl`, so run
`sudo apt install curl` first. Run it again at any time: it skips what's there, and
backs up a settings file before replacing it.

## What you do

1. Enter your computer's password when asked.
2. Sign in to GitHub.
3. Give your name and email for git, kept in `~/.gitconfig.local`.
4. Choose a passphrase for the new SSH key. On Linux, type it again when media-app is downloaded.
5. Sign in to LastPass, which holds media-app's keys.
6. Open Claude and sign in. Its settings and plugins don't need that first.

It ends with a list of anything left for you. Services connected to your Claude account (mail, calendar,
files) come back when you sign in; `/mcp` in Claude shows them.

## Afterwards, on the Mac

- `bin/mac-update` updates apps, tools and Claude's plugins.
- `bin/mac-check` lists what has drifted: apps not in the `Brewfile`, work that isn't on GitHub,
  FileVault or the firewall being off.

## Layout

| Path | What it is |
|---|---|
| `bootstrap.sh` | The setup itself |
| `lib/ui.sh` | How the scripts look in the terminal |
| `Brewfile` | The Mac's apps and tools |
| `zsh/`, `git/`, `starship/`, `wezterm/` | Settings, linked into your home folder |
| `claude/` | Claude Code: working preferences (linked), and starting settings and plugins (copied once) |

Secrets and anything for one machine go in `~/.zshrc.local`, never here.
