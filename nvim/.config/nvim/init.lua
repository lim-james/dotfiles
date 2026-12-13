-- Bootstrap lazy.nvim
local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not (vim.uv or vim.loop).fs_stat(lazypath) then
  local out = vim.fn.system({
    "git",
    "clone",
    "--filter=blob:none",
    "https://github.com/folke/lazy.nvim.git",
    "--branch=stable", -- latest stable release
    lazypath,
  })
  if vim.v.shell_error ~= 0 then
    vim.api.nvim_echo({
      { "Failed to clone lazy.nvim:\n", "ErrorMsg" },
      { out, "WarningMsg" },
    }, true, {})
    if #vim.api.nvim_list_uis() > 0 then
      vim.api.nvim_echo({ { "\nPress any key to exit..." } }, true, {})
      vim.fn.getchar()
    end
    os.exit(1)
  end
end
vim.opt.rtp:prepend(lazypath)

-- Load core & custom configuration BEFORE lazy setup
require("core.globals")
require("core.options")
require("core.keymaps")
require("custom.scratch")
require("custom.markdown")
require("custom.cpp")

-- Setup lazy.nvim
require("lazy").setup("plugins", {
  -- You can add lazy.nvim options here, e.g.:
  -- checker = { enabled = true, notify = false }, -- Check for updates daily
  -- performance = {
  --   rtp = {
  --     -- disable some standard plugins
  --     disabled_plugins = {
  --       "gzip",
  --       "matchit",
  --       "matchparen",
  --       "netrwPlugin",
  --       "tarPlugin",
  --       "tohtml",
  --       "tutor",
  --       "zipPlugin",
  --     },
  --   },
  -- },
})

-- Optional: Anything that *must* run after plugins are loaded
-- vim.cmd.colorscheme("kanagawa-dragon") -- Already handled by plugin config
