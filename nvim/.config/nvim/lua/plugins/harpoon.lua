local function list() return require('harpoon'):list() end

local keys = {
  { '<leader>a', function() list():add() end, desc = '[A]dd File to Harpoon' },
  { '<leader>e', function() require('harpoon').ui:toggle_quick_menu(list()) end, desc = 'Harpoon Quick Menu' },
  { '<leader><tab>', function() list():next() end, desc = 'Harpoon Next' },
  { '<leader><S-tab>', function() list():prev() end, desc = 'Harpoon Previous' },
}
for i = 1, 9 do
  table.insert(keys, { '<leader>' .. i, function() list():select(i) end, desc = 'Harpoon To File ' .. i })
end

return {
  'ThePrimeagen/harpoon',
  branch = 'harpoon2',
  dependencies = { 'nvim-lua/plenary.nvim' },
  keys = keys, -- loaded on first use instead of at startup
  config = function()
    local harpoon = require('harpoon')
    harpoon:setup() -- REQUIRED

    harpoon:extend({
      UI_CREATE = function(cx)
        vim.keymap.set('n', '<C-v>', function()
          harpoon.ui:select_menu_item({ vsplit = true })
        end, { buffer = cx.bufnr, silent = true })

        vim.keymap.set('n', '<C-x>', function()
          harpoon.ui:select_menu_item({ split = true })
        end, { buffer = cx.bufnr, silent = true })
      end,
    })
  end,
}
