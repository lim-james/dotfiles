-- fzf-lua for files/buffers/help: on diag_tng (31k files) find-and-open takes
-- ~200 ms vs ~450 ms with telescope. Grep stays on telescope (see telescope.lua):
-- fzf-lua showed the first grep row ~100 ms later.
-- Needs the fzf binary (>= 0.52.1) on PATH.
return {
  'ibhagwan/fzf-lua',
  event = 'VeryLazy', -- preload after the first paint so the first find isn't slower
  opts = function()
    local actions = require('fzf-lua').actions
    -- prefer install.sh's pinned fzf: ~/.local/bin is last on PATH, after any older distro fzf
    local pinned = vim.fn.expand('~/.local/bin/fzf')
    return {
      fzf_bin = vim.fn.executable(pinned) == 1 and pinned or nil,
      defaults = { file_icons = false, git_icons = false },
      -- same file set as telescope's find_files: no hidden files
      files = { fd_opts = '--color=never --type f --type l --exclude .git' },
      -- keep telescope's <C-x> for a horizontal split (fzf-lua's default is ctrl-s)
      actions = { files = { true, ['ctrl-x'] = actions.file_split } },
    }
  end,
  keys = {
    { '<leader>p',  function() require('fzf-lua').files() end,            desc = '[P]roject Find Files' },
    { '<leader>ff', function() require('fzf-lua').files() end,            desc = '[F]ind [F]iles' },
    { '<leader>fb', function() require('fzf-lua').buffers() end,          desc = '[F]ind [B]uffers' },
    { '<leader>fh', function() require('fzf-lua').helptags() end,         desc = '[F]ind [H]elp' },
    {
      '<C-e>',
      function()
        local paths = {}
        for _, item in ipairs(require('harpoon'):list().items) do
          table.insert(paths, item.value)
        end
        require('fzf-lua').fzf_exec(paths, {
          prompt = 'Harpoon> ',
          previewer = 'builtin',
          actions = require('fzf-lua').defaults.actions.files,
        })
      end,
      desc = 'Harpoon list (fzf)',
    },
  },
}
