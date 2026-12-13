-- LSP, lint and format for C/C++, Python, Lua, Shell and Markdown.
-- Versions are pinned in lua/config/tools.lua; install with scripts/install-tools.sh or :ToolsInstall.
-- Everything here loads on the first matching FileType, so plain startup pays nothing.
-- Loaded from our own FileType autocmd rather than lazy's `ft`: lazy re-fires *every* FileType
-- autocmd after an ft-load, which re-sources the syntax files (+~30 ms on a markdown open).
local tools = require("config.tools")

vim.api.nvim_create_autocmd("FileType", {
  pattern = tools.filetypes,
  once = true,
  group = vim.api.nvim_create_augroup("lsp_lazy_load", {}),
  callback = function(ev)
    require("lazy").load({ plugins = { "none-ls.nvim", "nvim-lspconfig" } })
    -- vim.lsp.enable() re-fires only its own FileType group; none-ls needs a nudge for this buffer
    require("null-ls.client").try_add(ev.buf)
  end,
})

return {
  {
    "neovim/nvim-lspconfig",
    lazy = true,
    dependencies = { "ms-jpq/coq.nvim" },
    config = function()
      -- mason's bin dir, without loading mason (it only loads for :Mason*/:ToolsInstall)
      if not vim.env.PATH:find(tools.mason_bin, 1, true) then
        vim.env.PATH = tools.mason_bin .. ":" .. vim.env.PATH
      end

      -- completion capabilities (snippets, resolve, insert/replace) for every server
      vim.lsp.config("*", require("coq").lsp_ensure_capabilities({}))

      vim.lsp.config("lua_ls", {
        settings = {
          Lua = {
            runtime = { version = "LuaJIT" },
            diagnostics = { globals = { "vim" } },
            workspace = { checkThirdParty = false, library = { vim.env.VIMRUNTIME } },
            telemetry = { enable = false },
          },
        },
      })
      vim.lsp.config("ruff", {
        -- pyright owns hover; ruff does lint, import sorting and formatting
        on_attach = function(client)
          client.server_capabilities.hoverProvider = false
        end,
      })
      vim.lsp.config("pyright", {
        settings = { pyright = { disableOrganizeImports = true } },
      })

      -- enable only servers whose binary exists, so a missing one is reported once, not on every buffer
      local missing = {}
      for name, s in pairs(tools.servers) do
        if vim.fn.executable(s.bin) == 1 then
          vim.lsp.enable(name)
        else
          table.insert(missing, s.pkg)
        end
      end
      if #missing > 0 then
        vim.notify("LSP not installed: " .. table.concat(missing, ", ") .. " (run :ToolsInstall)", vim.log.levels.WARN)
      end

      -- Peek: show the definition in a float without leaving the buffer.
      local function peek_definition()
        local client = vim.lsp.get_clients({ bufnr = 0, method = "textDocument/definition" })[1]
        if not client then
          return vim.notify("No LSP client for definition", vim.log.levels.WARN)
        end
        local params = vim.lsp.util.make_position_params(0, client.offset_encoding)
        client:request("textDocument/definition", params, function(err, result)
          if err or not result or vim.tbl_isempty(result) then
            return
          end
          local loc = vim.islist(result) and result[1] or result
          vim.lsp.util.preview_location(loc, { border = "rounded", max_height = 20 })
        end, 0)
      end

      -- grr/gri/grt/gO (references etc.) are nvim 0.12 defaults
      vim.keymap.set("n", "gd", vim.lsp.buf.definition, { desc = "LSP Go to Definition" })
      vim.keymap.set("n", "gp", peek_definition, { desc = "LSP Peek Definition" })
      vim.keymap.set("n", "K", vim.lsp.buf.hover, { desc = "LSP Hover" })
      vim.keymap.set("n", "<leader>ca", vim.lsp.buf.code_action, { desc = "LSP Code Action" })
      vim.keymap.set("n", "<leader>rn", vim.lsp.buf.rename, { desc = "LSP Rename" })
      vim.keymap.set("n", "<leader>f", function()
        local want = tools.formatter[vim.bo.filetype]
        vim.lsp.buf.format({
          async = false,
          timeout_ms = 2000,
          filter = function(client)
            return want == nil or client.name == want
          end,
        })
      end, { desc = "Format buffer" })

      vim.diagnostic.config({
        virtual_text = false,
        signs = true,
        underline = true,
        update_in_insert = false,
        severity_sort = true,
        float = { border = "rounded", source = "always", header = "", prefix = "" },
      })

      -- most severe diagnostic on the cursor line, shown by lualine
      vim.api.nvim_create_autocmd("CursorMoved", {
        callback = function()
          local diags = vim.diagnostic.get(0, { lnum = vim.fn.line(".") - 1 })
          if #diags > 0 then
            table.sort(diags, function(a, b)
              return a.severity < b.severity
            end)
            vim.g.current_diag = diags[1].message
          else
            vim.g.current_diag = ""
          end
        end,
      })
    end,
  },

  -- tool installer: never loaded at startup
  {
    "williamboman/mason.nvim",
    build = ":MasonUpdate",
    cmd = { "Mason", "MasonInstall", "MasonUpdate", "MasonUninstall", "MasonLog" },
    opts = {},
    init = function()
      vim.api.nvim_create_user_command("ToolsInstall", function()
        tools.install()
      end, { desc = "Install pinned LSP servers and tools (config/tools.lua)" })
    end,
  },

  -- completion
  {
    "ms-jpq/coq.nvim",
    branch = "coq",
    event = "InsertEnter",
    dependencies = { "ms-jpq/coq.artifacts", "ms-jpq/coq.thirdparty" },
  },
  { "ms-jpq/coq.artifacts", branch = "artifacts", lazy = true },
  { "ms-jpq/coq.thirdparty", branch = "3p", lazy = true },

  -- formatters/linters that are not language servers
  {
    "nvimtools/none-ls.nvim",
    lazy = true,
    dependencies = { "nvim-lua/plenary.nvim" },
    config = function()
      if not vim.env.PATH:find(tools.mason_bin, 1, true) then
        vim.env.PATH = tools.mason_bin .. ":" .. vim.env.PATH
      end
      local null_ls = require("null-ls")
      local b = null_ls.builtins
      null_ls.setup({
        sources = {
          b.formatting.clang_format,
          b.formatting.stylua,
          b.formatting.markdownlint,
          b.diagnostics.markdownlint,
        },
      })
    end,
  },
}
