#!/bin/bash
# Sets up a Mac, or an Ubuntu or Debian machine: tools, apps, settings, GitHub sign-in, an SSH
# key, then the media-app project. Safe to run again: every step skips what's already there,
# and a file it replaces is backed up first. Without a terminal it skips whatever needs a person.
# Must run on the Mac's own bash 3.2.

set -euo pipefail

GITHUB_USER="axelkerksiek"
REPOS="$HOME/repos"
HERE="$REPOS/dev-setup"
KEY="$HOME/.ssh/id_ed25519"

# Bring an earlier copy up to date, so running this again picks up fixes. Local work stays: git
# refuses anything but a plain fast-forward.
if [ -d "$HERE/.git" ]; then git -C "$HERE" pull -q --ff-only >/dev/null 2>&1 </dev/null || true; fi

# From this repo when it's here, or from GitHub on an empty computer.
if [ -f "$HERE/lib/ui.sh" ]; then
  # shellcheck source-path=SCRIPTDIR source=lib/ui.sh
  . "$HERE/lib/ui.sh"
else
  UI="$(curl -fsSL "https://raw.githubusercontent.com/$GITHUB_USER/dev-setup/main/lib/ui.sh")"
  eval "$UI"
fi

detect_system() {
  case "$(uname -s)" in
    Darwin)
      [ "$(uname -m)" = arm64 ] || stop "Intel Macs aren't supported (if this is an Apple Silicon Mac, turn off Rosetta for the terminal)."
      OS=mac ;;
    Linux)
      has apt-get || stop "on Linux only Ubuntu and Debian are supported."
      OS=linux ;;
    *) stop "only macOS, Ubuntu and Debian are supported." ;;
  esac
  [ "$(id -u)" -ne 0 ] || stop "run this as yourself, not as root."
}

install_base() {
  step "Package manager"
  if [ "$OS" = mac ]; then
    if [ ! -x /opt/homebrew/bin/brew ]; then
      need_admin "to install Homebrew"
      run "Homebrew and Apple's command-line tools" install_homebrew
    fi
    eval "$(/opt/homebrew/bin/brew shellenv)"
    local tool
    for tool in git gh jq; do
      brew list "$tool" >/dev/null 2>&1 || run "$tool" brew install "$tool"
    done
  else
    local missing=() package
    for package in ca-certificates curl fontconfig git jq libatomic1 openssh-client python3-venv unzip xz-utils zsh; do
      has_package "$package" || missing+=("$package")
    done
    if [ "${#missing[@]}" -gt 0 ]; then
      need_admin "to install system packages"
      run "System packages" install_apt_packages "${missing[@]}"
    fi
    if ! has gh; then
      need_admin "to install system packages"
      run "GitHub command line" install_gh_linux
    fi
  fi
  finished "Already installed"
}

install_homebrew() {
  local script
  script="$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
  NONINTERACTIVE=1 /bin/bash -c "$script"
}

# Not `dpkg -s`, which also succeeds for a removed package that left its settings behind.
has_package() { [ "$(dpkg-query -W -f='${db:Status-Status}' "$1" 2>/dev/null)" = installed ]; }

install_apt_packages() {
  sudo apt-get update -qq
  # Packages mustn't ask questions: the spinner would hide them. A new computer may still be busy
  # with its own first updates, so wait for those.
  sudo env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq -o DPkg::Lock::Timeout=600 "$@"
}

install_gh_linux() {
  local keyring=/etc/apt/keyrings/githubcli-archive-keyring.gpg
  sudo install -d -m 755 /etc/apt/keyrings
  curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg | sudo tee "$keyring" >/dev/null
  sudo chmod a+r "$keyring"
  echo "deb [arch=$(dpkg --print-architecture) signed-by=$keyring] https://cli.github.com/packages stable main" |
    sudo tee /etc/apt/sources.list.d/github-cli.list >/dev/null
  install_apt_packages gh
}

get_this_repo() {
  step "This repo"
  mkdir -p "$REPOS"
  [ -d "$HERE" ] || run "Download" git clone "https://github.com/$GITHUB_USER/dev-setup.git" "$HERE"
  note "$(short "$HERE")"
}

signed_in_to_github() { gh auth status >/dev/null 2>&1; }

sign_in_to_github() {
  step "GitHub"
  if signed_in_to_github; then
    ok "Signed in"
  elif interactive; then
    gh auth login --hostname github.com --git-protocol ssh --skip-ssh-key --web \
      --scopes admin:public_key,admin:ssh_signing_key
  else
    todo "Sign in to GitHub: run bootstrap.sh in a terminal"
  fi
}

install_tools() {
  step "Tools and apps"
  if [ "$OS" = mac ]; then
    attempt "Apps and tools" brew bundle --no-upgrade --file="$HERE/Brewfile" || todo "Some apps didn't install: brew bundle --file=$HERE/Brewfile"
    connect_compose
  else
    install_tools_linux
  fi

  [ -d "$HOME/.oh-my-zsh" ] ||
    run "Oh My Zsh" git clone --depth 1 https://github.com/ohmyzsh/ohmyzsh.git "$HOME/.oh-my-zsh"
  local plugin
  for plugin in zsh-autosuggestions zsh-syntax-highlighting; do
    [ -d "$HOME/.oh-my-zsh/custom/plugins/$plugin" ] ||
      run "$plugin" git clone --depth 1 "https://github.com/zsh-users/$plugin.git" "$HOME/.oh-my-zsh/custom/plugins/$plugin"
  done

  if has mise; then
    local tool
    for tool in node ruby; do
      mise settings get idiomatic_version_file_enable_tools 2>/dev/null | grep "$tool" >/dev/null ||
        mise settings add idiomatic_version_file_enable_tools "$tool" >>"$LOG" 2>&1
    done
    # Claude's status line needs a Node outside any project.
    has node || run "Node" mise use --global node@lts
  fi
  finished "Already installed"
}

# Homebrew's Compose is a Docker plugin that Docker finds only through its config file.
connect_compose() {
  local config="$HOME/.docker/config.json" plugins edited
  plugins="$(brew --prefix)/lib/docker/cli-plugins"
  mkdir -p "$HOME/.docker"
  [ -f "$config" ] || echo '{}' >"$config"
  grep -q "$plugins" "$config" && return
  edited="$(jq --arg dir "$plugins" '.cliPluginsExtraDirs = ((.cliPluginsExtraDirs // []) + [$dir])' "$config")"
  # Written in place rather than moved over, which keeps the file's permissions and any link to it.
  printf '%s\n' "$edited" >"$config"
}

install_tools_linux() {
  export PATH="$HOME/.local/bin:$PATH"
  mkdir -p "$HOME/.local/bin"
  if ! has docker; then
    need_admin "to install Docker"
    run "Docker" install_docker_linux
    todo "Log out and back in, so you can use Docker without sudo"
  fi
  has starship || run "Starship" install_starship_linux
  has claude || run "Claude Code" install_claude_linux
  has mise || run "mise" install_mise_linux

  install_app_linux code "VS Code"
  install_app_linux wezterm "WezTerm"
  install_app_linux dbeaver-ce "DBeaver"
  install_app_linux claude-desktop "Claude"
  fc-list 2>/dev/null | grep -i 'JetBrainsMono.*Nerd' >/dev/null || run "JetBrains Mono Nerd Font" install_font_linux
  case "$(getent passwd "$(id -un)" | cut -d: -f7)" in
    */zsh) ;;
    *)
      need_admin "to make zsh your shell"
      run "zsh as your shell" sudo usermod --shell "$(command -v zsh)" "$(id -un)" ;;
  esac
}

install_app_linux() {
  if has "$1"; then return; fi
  need_admin "to install apps"
  attempt "$2" add_app_linux "$1" || todo "$2 didn't install: run bootstrap.sh again, or install it by hand"
}

# From the vendor's own apt repository, so system updates cover it. The source has the name the
# vendor's package uses too, so that doesn't add a second one. `attempt` runs this, so each command
# depends on the last.
add_app_linux() {
  case "$1" in
    code)
      # Or the package asks whether to add the repository.
      echo "code code/add-microsoft-repo boolean false" | sudo debconf-set-selections &&
        add_apt_repository_linux vscode https://packages.microsoft.com/keys/microsoft.asc \
          "https://packages.microsoft.com/repos/code stable main" ;;
    wezterm)
      add_apt_repository_linux wezterm https://apt.fury.io/wez/gpg.key "https://apt.fury.io/wez/ * *" ;;
    dbeaver-ce)
      add_apt_repository_linux dbeaver https://dbeaver.io/debs/dbeaver.gpg.key "https://dbeaver.io/debs/dbeaver-ce /" ;;
    claude-desktop)
      add_apt_repository_linux claude-desktop https://downloads.claude.ai/claude-desktop/key.asc \
        "https://downloads.claude.ai/claude-desktop/apt/stable stable main" claude-desktop-archive-keyring ;;
  esac && install_apt_packages "$1"
}

add_apt_repository_linux() {
  local name="$1" key_url="$2" source="$3" key="/usr/share/keyrings/${4:-$1}.asc"
  # Already added by hand, in apt's newer format: a second entry would conflict.
  if [ -e "/etc/apt/sources.list.d/$name.sources" ]; then return; fi
  sudo curl -fsSL -o "$key" "$key_url" && sudo chmod a+r "$key" &&
    echo "deb [arch=$(dpkg --print-architecture) signed-by=$key] $source" |
    sudo tee "/etc/apt/sources.list.d/$name.list" >/dev/null
}

install_font_linux() {
  local version=3.5.1 sum=04d5e8f903693f9dd13e16f867e994834e681eb3c72c0d337a770dcda09010cf archive
  local folder="$HOME/.local/share/fonts/JetBrainsMono"
  archive="$(mktemp)"
  curl -fsSL -o "$archive" "https://github.com/ryanoasis/nerd-fonts/releases/download/v$version/JetBrainsMono.tar.xz"
  echo "$sum  $archive" | sha256sum --check --quiet
  mkdir -p "$folder"
  tar -xJf "$archive" -C "$folder"
  rm "$archive"
  fc-cache "$folder"
}

install_docker_linux() {
  install_apt_packages docker.io
  install_apt_packages docker-compose-v2 || install_apt_packages docker-compose
  docker compose version
  sudo usermod -aG docker "$(id -un)"
}

install_starship_linux() { curl -fsSL https://starship.rs/install.sh | sh -s -- --yes --bin-dir "$HOME/.local/bin"; }
install_claude_linux() { curl -fsSL https://claude.ai/install.sh | bash; }
install_mise_linux() { curl -fsSL https://mise.run | MISE_INSTALL_HELP=0 sh; }

back_up() {
  local copy
  copy="$1.before-dev-setup-$(date +%Y%m%d-%H%M%S)"
  mv "$1" "$copy"
  note "Kept your old file as $(short "$copy")"
}

link() {
  local source="$HERE/$1" target="$2"
  [ -e "$source" ] || { todo "Update this repo, then run bootstrap.sh again: git -C $HERE pull"; return; }
  [ "$(readlink "$target" 2>/dev/null)" = "$source" ] && return
  mkdir -p "$(dirname "$target")"
  if [ -e "$target" ] || [ -L "$target" ]; then back_up "$target"; fi
  ln -s "$source" "$target"
  ok "$(short "$target")"
}

write_git_identity() {
  local file="$HOME/.gitconfig.local" name email
  [ -f "$file" ] && return
  name="$(git config --global user.name || true)"
  email="$(git config --global user.email || true)"
  if interactive; then
    [ -n "$name" ] || name="$(ask "Your name, for git commits:")"
    [ -n "$email" ] || email="$(ask "Your email, for git commits:")"
  fi
  if [ -z "$name" ] || [ -z "$email" ]; then
    todo "Set your git name and email: run bootstrap.sh in a terminal"
    return
  fi
  git config --file "$file" user.name "$name"
  git config --file "$file" user.email "$email"
  git config --file "$file" user.signingkey "$KEY.pub"
}

link_settings() {
  step "Settings"
  write_git_identity
  link zsh/zshrc "$HOME/.zshrc"
  link zsh/zprofile "$HOME/.zprofile"
  link git/gitconfig "$HOME/.gitconfig"
  link git/ignore "$HOME/.config/git/ignore"
  link starship/starship.toml "$HOME/.config/starship.toml"
  link wezterm/wezterm.lua "$HOME/.config/wezterm/wezterm.lua"

  link claude/CLAUDE.md "$HOME/.claude/CLAUDE.md"

  # Copied, not linked: Claude writes machine and project details into its own file.
  if [ ! -e "$HOME/.claude/settings.json" ]; then
    mkdir -p "$HOME/.claude"
    cp "$HERE/claude/settings.json" "$HOME/.claude/settings.json"
  fi
  finished "Already in place"
}

# The settings file only turns plugins on; they're downloaded here.
install_claude_plugins() {
  step "Claude plugins"
  local settings="$HERE/claude/settings.json" installed="$HOME/.claude/plugins/installed_plugins.json"
  local known="$HOME/.claude/plugins/known_marketplaces.json" source plugin failed=0
  if ! has claude; then
    todo "Install Claude Code, then run bootstrap.sh again for its plugins"
    return
  fi
  for source in anthropics/claude-plugins-official $(jq -r '.extraKnownMarketplaces[].source.repo' "$settings"); do
    grep -qs "\"$source\"" "$known" || attempt "$source" claude plugin marketplace add "$source" || failed=1
  done
  for plugin in $(jq -r '.enabledPlugins | to_entries[] | select(.value) | .key' "$settings"); do
    grep -qs "\"$plugin\"" "$installed" || attempt "$plugin" claude plugin install "$plugin" --scope user || failed=1
  done
  [ "$failed" -eq 0 ] || todo "Some Claude plugins didn't install: run bootstrap.sh again"
  finished "Already installed"
}

set_up_ssh() {
  step "SSH key"
  mkdir -p "$HOME/.ssh"
  chmod 700 "$HOME/.ssh"
  if [ ! -f "$KEY" ]; then
    if ! interactive; then
      todo "Create the SSH key: run bootstrap.sh in a terminal"
      return
    fi
    note "Choose a passphrase. On a Mac the keychain remembers it, so you type it only now."
    ssh-keygen -t ed25519 -f "$KEY" -C "$(hostname -s)"
    if [ "$OS" = mac ]; then ssh-add --apple-use-keychain "$KEY"; fi
  fi

  if [ ! -f "$KEY.pub" ]; then
    interactive || { todo "Restore the SSH key's public half: run bootstrap.sh in a terminal"; return; }
    note "Your SSH key's public half is missing. Its passphrase recreates it."
    ssh-keygen -y -f "$KEY" >"$KEY.pub.new"
    mv "$KEY.pub.new" "$KEY.pub"
  fi

  if [ "$OS" = mac ] && ! grep -qs UseKeychain "$HOME/.ssh/config"; then
    printf '\nHost *\n  AddKeysToAgent yes\n  UseKeychain yes\n  IdentityFile ~/.ssh/id_ed25519\n' >>"$HOME/.ssh/config"
    chmod 600 "$HOME/.ssh/config"
  fi

  if ! signed_in_to_github; then
    todo "Add the SSH key to GitHub: sign in, then run bootstrap.sh again"
    return
  fi
  if ! ssh-keygen -F github.com >/dev/null 2>&1; then
    gh api meta --jq '.ssh_keys[] | "github.com " + .' >>"$HOME/.ssh/known_hosts"
  fi
  add_key_to_github authentication user/keys
  add_key_to_github signing user/ssh_signing_keys
  finished "Already on GitHub"
}

# GitHub keeps sign-in and signing keys in separate lists.
add_key_to_github() {
  local type="$1" list="$2" key keys
  key="$(cut -d' ' -f1,2 "$KEY.pub")"
  if ! keys="$(gh api --paginate "$list" --jq '.[].key' 2>/dev/null)"; then
    if ! interactive; then
      todo "Let gh manage SSH keys: run bootstrap.sh in a terminal"
      return
    fi
    gh auth refresh --hostname github.com --scopes admin:public_key,admin:ssh_signing_key
    keys="$(gh api --paginate "$list" --jq '.[].key')"
  fi
  case "$keys" in
    *"$key"*) ;;
    *) run "Added to GitHub, for $type" gh ssh-key add "$KEY.pub" --type "$type" --title "$(hostname -s)" ;;
  esac
}

set_up_projects() {
  step "Projects"
  local app="$REPOS/media-app"
  if [ ! -d "$app" ]; then
    if ! signed_in_to_github; then
      todo "Get media-app: sign in to GitHub, then run bootstrap.sh again"
      return
    fi
    git clone "git@github.com:$GITHUB_USER/media-app.git" "$app"
  fi
  if [ -x "$app/bin/setup" ]; then
    local list item
    list="$(mktemp)"
    (cd "$app" && SETUP_TODO="$list" bin/setup) || todo "Finish media-app: cd $app && bin/setup"
    while read -r item; do TODO+=("$item"); done <"$list"
    rm -f "$list"
  else
    todo "media-app has no bin/setup yet"
  fi
}

finish() {
  local result="Your computer is set up"
  if [ "${#TODO[@]}" -gt 0 ]; then result="Done, apart from the list above"; fi
  left_for_you
  line
  line "  ${GREEN}◆$PLAIN $BOLD$result$PLAIN  $DIM$(duration "$SECONDS")$PLAIN"
  line "    Open a new terminal to use it."
  if [ -d "$REPOS/media-app" ]; then line "    Start media-app: ${BOLD}cd ~/repos/media-app && pnpm dev$PLAIN"; fi
  line
}

# In a function, so a download cut off halfway runs nothing.
main() {
  local steps=(install_base get_this_repo sign_in_to_github install_tools link_settings
    install_claude_plugins set_up_ssh set_up_projects) one
  TOTAL=${#steps[@]}
  detect_system
  banner "dev-setup" "Setting up this computer for development"
  for one in "${steps[@]}"; do "$one"; done
  finish
}

main
