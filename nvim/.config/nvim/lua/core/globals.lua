-- Coq Settings (needs to be set before coq loads)
vim.g.coq_settings = {
  auto_start = 'shut-up',
  keymap = {
    jump_to_mark = '<C-m>'
  },
  display = {
    icons = {
      mode = 'none',
    }
  },
}


-- pynvim is not installed, so the python3 provider never works; probing for it
-- cost ~150 ms on every Python file open (ftplugin/python.vim calls has('python3')).
vim.g.loaded_python3_provider = 0
