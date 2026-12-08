#!/usr/bin/env bash
# Bootstrap a macOS / Ubuntu machine from this repo. Idempotent.
set -euo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PACKAGES=(zsh tmux nvim)
OS="$(uname -s)"
export PATH="$HOME/.local/bin:$PATH"
have() { command -v "$1" >/dev/null 2>&1; }
log()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33mWARN:\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31mERROR:\033[0m %s\n' "$*" >&2; exit 1; }
clone() { [[ -d $2 ]] || git clone --depth=1 "$1" "$2"; }   # clone <url> <dir>
is_ubuntu() { [[ $OS == Linux && -r /etc/os-release ]] && ( . /etc/os-release && [[ ${ID:-} == ubuntu ]] ); }
have_modern_nvim() { have nvim && nvim --headless -u NONE +'if has("nvim-0.11") | q | else | cq | endif' 2>/dev/null; }

# --- 1. Packages
log "Packages"
if [[ $OS == Darwin ]]; then
  have brew || /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
  for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do
    [[ -x $b ]] && { eval "$("$b" shellenv)"; break; }
  done
  brew install zsh tmux stow git curl uv rust zoxide pueue zsh-patina cmake
elif is_ubuntu; then
  # Skip apt's zsh (5.8.1 on Ubuntu 22.04) if one is already on PATH, e.g. a source build in ~/.local
  apt_pkgs=(tmux stow git curl build-essential cmake g++)
  have zsh || apt_pkgs+=(zsh)
  sudo apt-get update
  sudo apt-get install -y "${apt_pkgs[@]}"
  have uv || curl -LsSf https://astral.sh/uv/install.sh | sh
  # Rust toolchain (rustup), then cargo-built tools (zoxide, pueue)
  have cargo || curl -fsSL https://sh.rustup.rs | sh -s -- -y
  # shellcheck disable=SC1091
  . "$HOME/.cargo/env"
  have zoxide || cargo install --locked zoxide
  have pueue  || cargo install --locked pueue pueued
  have zsh-patina || cargo install --locked zsh-patina
else
  die "Unsupported OS ($OS). install.sh currently only supports macOS and Ubuntu."
fi

# --- 1b. Neovim (official nightly tarball into ~/.local/nvim, or NVIM_BIN=/path/to/nvim)
log "Neovim"
if [[ -n ${NVIM_BIN:-} ]]; then
  [[ -x $NVIM_BIN ]] || die "NVIM_BIN='$NVIM_BIN' does not exist or is not executable."
  mkdir -p "$HOME/.local/bin"
  nvim_src="$(cd "$(dirname "$NVIM_BIN")" && pwd)/$(basename "$NVIM_BIN")"
  [[ $nvim_src == "$HOME/.local/bin/nvim" ]] || ln -sf "$nvim_src" "$HOME/.local/bin/nvim"
elif ! have_modern_nvim; then
  case "$OS" in
    Darwin) nvim_os="macos" ;;
    Linux)  is_ubuntu && nvim_os="linux" || nvim_os="" ;;
    *)      nvim_os="" ;;
  esac
  case "$(uname -m)" in
    x86_64)        nvim_arch="x86_64" ;;
    arm64|aarch64) nvim_arch="arm64" ;;
    *)             nvim_arch="" ;;
  esac
  if [[ -z $nvim_os || -z $nvim_arch ]]; then
    die "Automatic Neovim nightly install only supports macOS and Ubuntu (x86_64/arm64); got $OS/$(uname -m). Install Neovim (>= 0.11) manually and re-run with NVIM_BIN=/path/to/nvim ./install.sh"
  fi
  nvim_url="https://github.com/neovim/neovim/releases/download/nightly/nvim-${nvim_os}-${nvim_arch}.tar.gz"
  tmp_nvim="$(mktemp -d)"
  curl -fL "$nvim_url" -o "$tmp_nvim/nvim.tar.gz"
  [[ $nvim_os == macos ]] && xattr -c "$tmp_nvim/nvim.tar.gz" 2>/dev/null || true
  rm -rf "$HOME/.local/nvim"
  mkdir -p "$HOME/.local/nvim" "$HOME/.local/bin"
  tar -xzf "$tmp_nvim/nvim.tar.gz" -C "$HOME/.local/nvim" --strip-components=1
  ln -sf "$HOME/.local/nvim/bin/nvim" "$HOME/.local/bin/nvim"
  rm -rf "$tmp_nvim"
fi

# --- 2. Oh My Zsh, plugins, pure prompt, TPM
log "Frameworks"
if [[ ! -d $HOME/.oh-my-zsh ]]; then
  RUNZSH=no CHSH=no KEEP_ZSHRC=yes sh -c \
    "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)"
fi
ZSH_CUSTOM="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}"
clone https://github.com/MichaelAquilina/zsh-you-should-use "$ZSH_CUSTOM/plugins/you-should-use"
clone https://github.com/zsh-users/zsh-autosuggestions "$ZSH_CUSTOM/plugins/zsh-autosuggestions"
clone https://github.com/michel-kraemer/zsh-patina "$ZSH_CUSTOM/plugins/zsh-patina"
clone https://github.com/sindresorhus/pure.git "$HOME/.zsh/pure"
clone https://github.com/tmux-plugins/tpm "$HOME/.tmux/plugins/tpm"

# --- 3. Symlink configs (existing regular files/dirs are moved to *.bak)
log "Stow"
mkdir -p "$HOME/.config"
shopt -s dotglob nullglob
for pkg in "${PACKAGES[@]}"; do
  for entry in "$DOTFILES_DIR/$pkg"/*; do
    base="$(basename "$entry")"
    [[ $base == "." || $base == ".." || $base == ".stow-local-ignore" || ( $pkg == "zsh" && $base == "patina.toml" ) ]] && continue
    if [[ $base == ".config" && -d $entry ]]; then
      for cfg in "$entry"/*; do
        t="$HOME/.config/$(basename "$cfg")"
        if [[ -e $t && ! -L $t ]]; then
          rm -rf "$t.bak"
          mv -v "$t" "$t.bak"
        fi
      done
    else
      t="$HOME/$base"
      [[ -e $t && ! -L $t ]] && mv -v "$t" "$t.bak"
    fi
  done
done
shopt -u dotglob nullglob
stow -d "$DOTFILES_DIR" -t "$HOME" -R "${PACKAGES[@]}"

# --- 4. TPM plugins (resurrect, continuum, menus, mem-cpu-load)
log "Tmux plugins"
# TPM reads TMUX_PLUGIN_MANAGER_PATH from the tmux server environment. A server that
# was already running (or one that didn't load ~/.tmux.conf) won't have it, so set it.
tmux has-session 2>/dev/null || tmux new-session -d -s dotfiles-install
tmux set-environment -g TMUX_PLUGIN_MANAGER_PATH "$HOME/.tmux/plugins/"
"$HOME/.tmux/plugins/tpm/bin/install_plugins"
# tmux-mem-cpu-load is C++ and must be compiled (needs cmake + g++)
mem="$HOME/.tmux/plugins/tmux-mem-cpu-load"
if [[ -d $mem && ! -x $mem/tmux-mem-cpu-load ]]; then
  (cd "$mem" && cmake . && make)
fi
tmux kill-session -t dotfiles-install 2>/dev/null || true

# --- 5. Neovim plugins (bootstrap lazy.nvim + restore pinned commits)
if have nvim; then
  log "Neovim plugins"
  nvim --headless "+Lazy! restore" +qa || warn "Lazy plugin restore reported issues (open nvim and run :Lazy)"
fi

# --- 6. Default shell
zsh_path="$(command -v zsh)"
if [[ ${SHELL:-} != "$zsh_path" ]]; then
  log "Setting default shell to $zsh_path"
  grep -qx "$zsh_path" /etc/shells || echo "$zsh_path" | sudo tee -a /etc/shells >/dev/null
  sudo chsh -s "$zsh_path" "$USER"
fi

# --- 7. zsh-patina self-check (informational only; never fails the install)
if have zsh-patina; then
  log "zsh-patina check"
  ZSH_PATINA_CONFIG_PATH="$DOTFILES_DIR/zsh/patina.toml" zsh-patina check || \
    echo "    zsh-patina reported problems (see above). If it is the zsh version (needs >= 5.9), build a newer zsh into ~/.local, or ignore this and keep your current zsh."
fi

log "Done. For machine-specific config , run for e.g.:"
echo "    cp $DOTFILES_DIR/zshrc.local.example ~/.zshrc.local"
