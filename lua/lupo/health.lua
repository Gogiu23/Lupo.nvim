local M = {}

function M.check()
  vim.health.start('lupo.nvim')

  if vim.fn.has('nvim-0.11') == 1 then
    vim.health.ok('Neovim ' .. tostring(vim.version()))
  else
    vim.health.error('Hace falta Neovim 0.11 o superior', 'Actualiza Neovim')
  end

  if vim.fn.executable('rg') == 1 then
    vim.health.ok('ripgrep encontrado: ' .. vim.fn.exepath('rg'))
  else
    vim.health.error('No se encuentra `rg` (ripgrep): sin él no se puede buscar', 'Instálalo: brew install ripgrep')
  end

  if pcall(require, 'which-key') then
    vim.health.ok('which-key.nvim encontrado: el atajo se registra en which-key')
  else
    vim.health.warn('which-key.nvim no encontrado (opcional)', 'Sin él, el atajo se crea con un mapeo normal')
  end

  if pcall(require, 'nvim-treesitter') then
    vim.health.ok('nvim-treesitter encontrado: la vista previa se resalta')
  else
    vim.health.warn('nvim-treesitter no encontrado (opcional)', 'Sin él, la vista previa se ve sin resaltado')
  end
end

return M
