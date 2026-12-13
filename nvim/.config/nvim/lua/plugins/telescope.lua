-- Telescope only for tree-wide grep: it shows the first rg match ~100 ms
-- sooner than fzf-lua's live grep on diag_tng, with equal time to open a hit.
return {
  'nvim-telescope/telescope.nvim',
  tag = '0.1.8',
  dependencies = { 'nvim-lua/plenary.nvim' },
  event = 'VeryLazy', -- preload after the first paint so the first grep isn't slower
  opts = {
    defaults = {
      layout_config = { prompt_position = 'top' },
      sorting_strategy = 'ascending',
      -- 0.1.8's treesitter preview calls nvim-treesitter's old master API (ft_to_lang),
      -- gone on main; regex syntax also skips the ~200 ms C++ query compile on a preview.
      preview = { treesitter = false },
    },
  },
  keys = {
    { '<leader>fg', function() require('telescope.builtin').live_grep() end, desc = '[F]ind by [G]rep' },
  },
}
