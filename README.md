# dotfiles

Setup for a new machine. Configs are symlinked into `$HOME` with GNU stow.

## New machine

    git clone <repo-url> ~/dotfiles
    cd ~/dotfiles && ./install.sh

Supports macOS and Ubuntu. To supply a custom Neovim binary (e.g. on an unsupported platform), pass `NVIM_BIN=/path/to/nvim ./install.sh`.

## Machine-specific config
- Zsh: copy `zshrc.local.example` to `~/.zshrc.local`.
- Neovim (optional, untracked): `~/.config/nvim/lua/config/local.lua` (options/keymaps) and `~/.config/nvim/lua/plugins/local.lua` (plugin specs).
