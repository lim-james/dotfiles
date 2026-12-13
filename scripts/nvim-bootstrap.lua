-- Run by install.sh as `nvim --headless -S scripts/nvim-bootstrap.lua`, after
-- `Lazy! restore`. On a first launch the config starts installs that run in
-- the background (treesitter parsers, mason packages); this waits for them,
-- so the first real launch has nothing left to fetch or compile.
local function wait(what, done, ms)
  local ok = vim.wait(ms, done, 500)
  io.stdout:write(('\n    %s: %s\n'):format(what, ok and 'ready' or 'still running at timeout, will finish on next launch'))
end

-- Open a real file so plugins that load on BufReadPre (lspconfig, none-ls,
-- mason) start up as they would in a normal session.
local tmp = vim.fn.tempname() .. '.c'
vim.fn.writefile({ 'int main(void) { return 0; }' }, tmp)
vim.cmd.edit(vim.fn.fnameescape(tmp))

local okc, configs = pcall(require, 'nvim-treesitter.configs')
local okp, parsers = pcall(require, 'nvim-treesitter.parsers')
if okc and okp and configs.get_ensure_installed_parsers then
  local want = configs.get_ensure_installed_parsers()
  if type(want) == 'table' then
    wait('treesitter parsers (' .. #want .. ')', function()
      for _, lang in ipairs(want) do
        if not parsers.has_parser(lang) then return false end
      end
      return true
    end, 600000)
  end
end

local okr, registry = pcall(require, 'mason-registry')
if okr then
  local refreshed = false
  registry.refresh(function() refreshed = true end)
  vim.wait(120000, function() return refreshed end, 200)
  vim.wait(3000) -- let ensure_installed queue its installs after the refresh
  wait('mason packages', function()
    for _, pkg in ipairs(registry.get_all_packages()) do
      if pkg:is_installing() then return false end
    end
    return true
  end, 600000)
  io.stdout:write('\n    mason installed: ' .. table.concat(registry.get_installed_package_names(), ' ') .. '\n')
end

vim.fn.delete(tmp)
