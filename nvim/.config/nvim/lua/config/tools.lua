-- Pinned language servers and tools, installed by mason.
-- Single source of truth for scripts/install-tools.sh and :ToolsInstall.
-- Bump a version here, then run :ToolsInstall (or the script) to apply it.
local M = {}

-- lspconfig name -> mason package, pinned version, executable that must exist
M.servers = {
  clangd = { pkg = "clangd", version = "23.1.0", bin = "clangd" },
  pyright = { pkg = "pyright", version = "1.1.414", bin = "pyright-langserver" },
  ruff = { pkg = "ruff", version = "0.17.7", bin = "ruff" },
  lua_ls = { pkg = "lua-language-server", version = "3.19.2", bin = "lua-language-server" },
  bashls = { pkg = "bash-language-server", version = "5.8.1", bin = "bash-language-server" },
  marksman = { pkg = "marksman", version = "2026-02-08", bin = "marksman" },
}

-- linters/formatters (used by none-ls, or by bashls in the case of shellcheck)
M.tools = {
  { pkg = "stylua", version = "v2.6.0", bin = "stylua" },
  { pkg = "shellcheck", version = "v0.11.0", bin = "shellcheck" },
  { pkg = "clang-format", version = "23.1.5", bin = "clang-format" },
  { pkg = "markdownlint", version = "0.50.1", bin = "markdownlint" },
}

-- filetypes the LSP/lint stack lazy-loads on
M.filetypes = { "c", "cpp", "objc", "objcpp", "cuda", "python", "lua", "sh", "bash", "markdown" }

-- which client formats each filetype on <leader>f
M.formatter = {
  c = "null-ls",
  cpp = "null-ls",
  lua = "null-ls",
  markdown = "null-ls",
  python = "ruff",
  sh = "bashls", -- formats only if shfmt is on PATH
}

M.mason_bin = vim.fn.stdpath("data") .. "/mason/bin"

--- "pkg@version" for every pinned package
function M.specifiers()
  local out = {}
  for _, s in pairs(M.servers) do
    table.insert(out, s.pkg .. "@" .. s.version)
  end
  for _, t in ipairs(M.tools) do
    table.insert(out, t.pkg .. "@" .. t.version)
  end
  table.sort(out)
  return out
end

--- pinned packages that are missing or at a different version
function M.outdated()
  local ok, reg = pcall(require, "mason-registry")
  local out = {}
  local function check(p)
    local installed = ok and reg.is_installed(p.pkg) and reg.get_package(p.pkg):get_installed_version()
    if installed ~= p.version then
      table.insert(out, p.pkg .. "@" .. p.version)
    end
  end
  for _, s in pairs(M.servers) do
    check(s)
  end
  for _, t in ipairs(M.tools) do
    check(t)
  end
  table.sort(out)
  return out
end

--- install/repin everything that is missing or at the wrong version
function M.install()
  if vim.fn.executable("unzip") ~= 1 then
    vim.notify(
      "unzip is missing: run nvim/.config/nvim/scripts/install-tools.sh (installs it) first",
      vim.log.levels.ERROR
    )
    return
  end
  require("lazy").load({ plugins = { "mason.nvim" } })
  local todo = M.outdated()
  if #todo == 0 then
    vim.notify("all pinned tools installed")
    return
  end
  vim.cmd("MasonInstall " .. table.concat(todo, " "))
end

return M
