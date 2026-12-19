# dev-setup

Sets up the owner's computers. **This repo is public.**

- Commit with a GitHub noreply address: a commit's email is public too.
- Never commit secrets, names, emails or private project details. Those live in `~/.gitconfig.local`
  or `~/.zshrc.local`.
- Settings are linked from here into the home folder, one folder per tool, so edit them here.
  Claude's `settings.json` is copied once instead: Claude writes machine and project details into its own file.
- Every development app and tool goes in the `Brewfile`, and in `install_tools_linux` for Linux.
  General apps (browsers, music, chat) stay out: the owner installs those by hand.
- `bootstrap.sh` supports Apple Silicon Macs, Ubuntu and Debian 13 or newer, and must run on bash 3.2. Each step
  skips what's there, never deletes or overwrites (back up first), and adds to the closing list when a
  person is needed.
- `lib/ui.sh` draws the scripts' output. media-app keeps the same file as `bin/setup-ui.sh`: change both.
- What only one project needs (packages, secrets, Claude plugins and settings) belongs in that project.
