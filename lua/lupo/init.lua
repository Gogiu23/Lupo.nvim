local M = {}

function M.open()
  require('lupo.ui').open()
end

-- opts = { key = '<leader>ss', width = 60, preview = { width = 90, height = 15 } }
function M.setup(opts)
  opts = opts or {}
  local ui = require('lupo.ui')
  ui.config = vim.tbl_deep_extend('force', ui.config, { width = opts.width, preview = opts.preview })

  local key = opts.key or '<leader>ss'
  local ok, wk = pcall(require, 'which-key')
  if ok and wk.add then
    wk.add({ { key, M.open, desc = 'Lupo: buscar y reemplazar', mode = 'n', icon = '\u{F0349}' } })
  else
    vim.keymap.set('n', key, M.open, { desc = 'Lupo: buscar y reemplazar' })
  end
  vim.api.nvim_create_user_command('Lupo', M.open, { desc = 'Abre Lupo' })
end

return M
