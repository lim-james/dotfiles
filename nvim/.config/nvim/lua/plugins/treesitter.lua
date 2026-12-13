-- nvim-treesitter `main` branch: the rewrite for nvim 0.12. The old `master` branch is
-- frozen for nvim 0.11. On 0.12 its query directives broke the built-in markdown
-- injections, which showed as a `conceal_line` error on K (LSP hover is markdown).
-- Its C++ queries also cost ~190 ms per .cpp open (highlights 145 ms + locals 42 ms).
--
-- Highlighting itself is nvim's (vim.treesitter.start); this plugin only installs
-- parsers and queries. Installing needs the tree-sitter CLI (>= 0.26.1) and a C
-- compiler; install.sh puts the CLI in ~/.local/bin.
local ensure = {
  "bash", "c", "cpp", "json", "lua", "markdown", "markdown_inline",
  "python", "query", "regex", "vim", "vimdoc", "yaml",
}
local max_filesize = 100 * 1024 -- larger files keep regex syntax highlighting

return {
  "nvim-treesitter/nvim-treesitter",
  branch = "main",
  lazy = false, -- the plugin does not support lazy-loading
  build = ":TSUpdate",
  config = function()
    local ts = require("nvim-treesitter")
    vim.g.treesitter_ensure = ensure -- read by scripts/nvim-bootstrap.lua
    local installed = {}
    for _, l in ipairs(ts.get_installed("parsers")) do
      installed[l] = true
    end
    local can_build = vim.fn.executable("tree-sitter") == 1
    local missing = vim.tbl_filter(function(l) return not installed[l] end, ensure)
    if #missing > 0 then
      if can_build then
        ts.install(missing)
      else
        vim.notify("treesitter: tree-sitter CLI not found, cannot install " .. table.concat(missing, ", "),
          vim.log.levels.WARN)
      end
    end

    local started = {} -- languages whose queries are already compiled this session
    local available -- loaded on first need: the parser table is large
    local function start(buf, lang)
      local ok = pcall(vim.treesitter.start, buf, lang)
      if ok then
        vim.bo[buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
      end
    end

    vim.api.nvim_create_autocmd("FileType", {
      group = vim.api.nvim_create_augroup("treesitter_start", {}),
      callback = function(ev)
        local buf, lang = ev.buf, vim.treesitter.language.get_lang(ev.match)
        if not lang or vim.bo[buf].buftype ~= "" then
          return
        end
        local ok, stat = pcall(vim.uv.fs_stat, vim.api.nvim_buf_get_name(buf))
        if ok and stat and stat.size > max_filesize then
          return
        end
        if installed[lang] or select(2, pcall(vim.treesitter.language.add, lang)) == true then
          if started[lang] then
            return start(buf, lang)
          end
          -- A language's queries compile once per session, and slowly for big grammars
          -- (C++: ~200 ms). The first time, let the screen draw with regex syntax and
          -- switch to treesitter right after, instead of holding the first paint.
          -- During startup wait for VimEnter: a callback scheduled earlier can run
          -- mid-initialisation and leave an empty "Press ENTER" prompt.
          started[lang] = true
          local function later()
            vim.schedule(function()
              if vim.api.nvim_buf_is_valid(buf) then
                start(buf, lang)
              end
            end)
          end
          if vim.v.vim_did_enter == 1 then
            return later()
          end
          return vim.api.nvim_create_autocmd("VimEnter", { once = true, callback = later })
        end
        -- auto-install a parser the first time its language is opened
        if not can_build then
          return
        end
        available = available or ts.get_available()
        if not vim.list_contains(available, lang) then
          return
        end
        installed[lang] = true -- don't queue it twice
        ts.install(lang):await(vim.schedule_wrap(function()
          if vim.api.nvim_buf_is_valid(buf) then
            start(buf, lang)
          end
        end))
      end,
    })
  end,
}
