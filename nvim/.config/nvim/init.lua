-- bootstrap lazy.nvim, LazyVim and your plugins
require("config.lazy")

-- Machine-specific config (options, keymaps, env). Untracked.
pcall(require, "config.local")
