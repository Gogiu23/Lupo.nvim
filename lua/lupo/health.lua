local M = {}

function M.check()
  vim.health.start('lupo.nvim')

  if vim.fn.has('nvim-0.11') == 1 then
    vim.health.ok('Neovim ' .. tostring(vim.version()))
  else
    vim.health.error('Neovim 0.11 or newer is required', 'Update Neovim')
  end

  if vim.fn.executable('rg') == 1 then
    vim.health.ok('ripgrep found: ' .. vim.fn.exepath('rg'))
  else
    vim.health.error('`rg` (ripgrep) not found: searching is impossible without it', 'Install it: brew install ripgrep')
  end

  if pcall(require, 'which-key') then
    vim.health.ok('which-key.nvim found: the keymap is registered in which-key')
  else
    vim.health.warn('which-key.nvim not found (optional)', 'Without it, the keymap is a plain mapping')
  end

  if pcall(require, 'nvim-treesitter') then
    vim.health.ok('nvim-treesitter found: the preview is highlighted')
  else
    vim.health.warn('nvim-treesitter not found (optional)', 'Without it, the preview has no highlighting')
  end
end

return M
