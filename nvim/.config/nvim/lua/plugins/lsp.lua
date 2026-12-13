return {
  -- LSP core
  {
    'neovim/nvim-lspconfig',
    event = "BufReadPre",
    dependencies = {
      'williamboman/mason.nvim',
      'williamboman/mason-lspconfig.nvim',
      'ms-jpq/coq.nvim',
    },
    config = function()
      local capabilities = vim.lsp.protocol.make_client_capabilities()
      local coq_present, coq = pcall(require, "coq")
      if coq_present then
        capabilities = coq.lsp_ensure_capabilities(capabilities)
      else
        print("COQ not found, using default LSP capabilities.")
      end

      -- mason-lspconfig v2 only auto-enables mason-installed servers and has no
      -- `handlers` option, so clangd/pyright from ~/.local/bin never attached and
      -- gd/K did nothing. Enable them directly (configs come from nvim-lspconfig).
      vim.lsp.config('*', { capabilities = capabilities })
      vim.lsp.enable({ 'clangd', 'pyright' })

      -- Peek: show the definition in a float without leaving the buffer.
      local function peek_definition()
        local client = vim.lsp.get_clients({ bufnr = 0, method = 'textDocument/definition' })[1]
        if not client then return vim.notify('No LSP client for definition', vim.log.levels.WARN) end
        local params = vim.lsp.util.make_position_params(0, client.offset_encoding)
        client:request('textDocument/definition', params, function(err, result)
          if err or not result or vim.tbl_isempty(result) then return end
          local loc = vim.islist(result) and result[1] or result
          vim.lsp.util.preview_location(loc, { border = 'rounded', max_height = 20 })
        end, 0)
      end

      -- Keymaps (grr/gri/grt/gO references etc. are nvim 0.12 defaults)
      vim.keymap.set('n', 'gd', vim.lsp.buf.definition, { desc = 'LSP Go to Definition' })
      vim.keymap.set('n', 'gp', peek_definition,        { desc = 'LSP Peek Definition' })
      vim.keymap.set('n', 'K',  vim.lsp.buf.hover,      { desc = 'LSP Hover' })
      vim.keymap.set('n', '<leader>ca', vim.lsp.buf.code_action, { desc = 'LSP Code Action' })
      vim.keymap.set('n', '<leader>rn', vim.lsp.buf.rename,      { desc = 'LSP Rename' })
      vim.keymap.set('n', '<leader>f', function()
        vim.lsp.buf.format({
          async = false,
          timeout_ms = 2000,
          filter = function(client) return client.name == "null-ls" end,
        })
      end, { desc = 'Format buffer (prefer null-ls)' })

      -- Diagnostics display
      vim.diagnostic.config({
        virtual_text = false,
        signs = true,
        underline = true,
        update_in_insert = false,
        severity_sort = true,
        float = {
          border = "rounded",
          source = "always",
          header = "",
          prefix = "",
        },
      })

      vim.api.nvim_create_autocmd("CursorMoved", {
        callback = function()
          local diags = vim.diagnostic.get(0, { lnum = vim.fn.line('.') - 1 })
          if #diags > 0 then
            -- pick the most severe diagnostic for the current line
            table.sort(diags, function(a, b)
              return a.severity < b.severity
            end)
            vim.g.current_diag = diags[1].message
          else
            vim.g.current_diag = ''
          end
        end,
      })
    end
  },

  -- Mason (tool installer)
  {
    'williamboman/mason.nvim',
    build = ':MasonUpdate',
    cmd = { 'Mason', 'MasonInstall', 'MasonUpdate', 'MasonInstallAll' },
    config = true,
  },

  -- Mason LSP bindings
  {
    'williamboman/mason-lspconfig.nvim',
    event = "BufReadPre",
  },

  -- Completion (COQ)
  {
    'ms-jpq/coq.nvim',
    branch = 'coq',
    event = "InsertEnter",
    dependencies = { 'ms-jpq/coq.artifacts', 'ms-jpq/coq.thirdparty' },
  },
  { 'ms-jpq/coq.artifacts', branch = 'artifacts', lazy = true },
  { 'ms-jpq/coq.thirdparty', branch = '3p', lazy = true },

  -- ===== none-ls + mason-null-ls =====
  {
    'nvimtools/none-ls.nvim',
    event = "BufReadPre",
    dependencies = {
      'williamboman/mason.nvim',
      'jay-babu/mason-null-ls.nvim',
    },
    config = function()
      require("mason").setup()
      require("mason-null-ls").setup({
        -- clangd is an LSP (from ~/.local/bin), not a none-ls source; listing it
        -- made mason install a second clangd that shadows it on PATH.
        ensure_installed = {},
        automatic_installation = true,
      })

      local null_ls = require("null-ls")

      null_ls.setup({
        sources = {
        },
        on_attach = function(client, bufnr)
        end,
      })
    end,
  },
}

