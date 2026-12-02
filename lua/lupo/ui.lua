-- Panel lateral de Lupo: cabecera con atajos, resultados agrupados por fichero y
-- popup de vista previa (estilo NeoCont) que sigue al cursor.
local core = require('lupo.core')
local api = vim.api
local M = {}

M.config = { width = 60, preview = { width = 90, height = 15 } }

local ns = api.nvim_create_namespace('lupo')
local pns = api.nvim_create_namespace('lupo_preview')
local HEADER = 7 -- filas fijas antes de los resultados
local S -- estado mientras el panel está abierto

local function define_highlights()
  local links = {
    LupoTitle = 'Title', LupoKey = 'Special', LupoDim = 'Comment', LupoFile = 'Directory',
    LupoLnum = 'LineNr', LupoMatch = 'IncSearch', LupoOff = 'DiagnosticError', LupoAdd = 'DiffAdd',
    LupoBorder = 'FloatBorder',
  }
  for name, link in pairs(links) do
    api.nvim_set_hl(0, name, { link = link, default = true })
  end
end

-- Línea de ayuda "k etiqueta  k etiqueta" con las teclas resaltadas.
local function help_line(items)
  local line, marks = ' ', {}
  for i, it in ipairs(items) do
    if i > 1 then line = line .. '  ' end
    table.insert(marks, { #line, #line + #it[1], 'LupoKey' })
    line = line .. it[1] .. ' ' .. it[2]
  end
  return line, marks
end

local function render()
  local lines, marks = {}, {} -- marks = { fila0, col, col_fin (-1 = fila entera), hl }
  local function add(text, hl)
    table.insert(lines, text)
    if hl then table.insert(marks, { #lines - 1, 0, -1, hl }) end
  end

  add(('  Lupo  ·  %s'):format(vim.fs.basename(S.root)), 'LupoTitle')
  local l, mk = help_line({ { 's', 'buscar' }, { 'r', 'reemplazo' }, { 'w', 'palabra' }, { 'c', 'mayús' }, { 't', 'ámbito' } })
  add(l)
  for _, m in ipairs(mk) do table.insert(marks, { 1, m[1], m[2], m[3] }) end
  l, mk = help_line({ { 'x', 'excluir' }, { 'R', 'este' }, { 'A', 'todos' }, { '⏎', 'abrir' }, { 'q', 'cerrar' } })
  add(l)
  for _, m in ipairs(mk) do table.insert(marks, { 2, m[1], m[2], m[3] }) end

  add((' Buscar: %s    Reemplazo: %s'):format(S.query == '' and '—' or S.query, S.repl == nil and '—' or S.repl))
  local files = {}
  for _, m in ipairs(S.matches) do files[m.file] = true end
  local status = S.busy and 'buscando…' or ('%d en %d ficheros%s'):format(#S.matches, vim.tbl_count(files), S.trunc and ' (truncado)' or '')
  add(' ' .. status .. (S.err and ('  ' .. S.err) or ''), S.err and 'LupoOff' or 'LupoDim')
  add((' mayús: %s · palabra: %s · ámbito: %s'):format(S.case and 'sí' or 'no', S.whole and 'sí' or 'no', S.scopes[S.scope].name), 'LupoDim')
  add(('─'):rep(M.config.width), 'LupoDim')

  S.rowmap = {}
  local last
  for i, m in ipairs(S.matches) do
    if m.file ~= last then
      add(' ' .. m.file, 'LupoFile')
      last = m.file
    end
    add(('  %s%4d  %s'):format(m.off and '✗' or ' ', m.lnum, vim.trim(m.text)))
    S.rowmap[#lines] = i
    if m.off then table.insert(marks, { #lines - 1, 0, -1, 'LupoOff' }) end
    table.insert(marks, { #lines - 1, 3, 9, 'LupoLnum' })
  end

  local row = api.nvim_win_get_cursor(S.win)[1]
  vim.bo[S.buf].modifiable = true
  api.nvim_buf_set_lines(S.buf, 0, -1, false, lines)
  vim.bo[S.buf].modifiable = false
  api.nvim_buf_clear_namespace(S.buf, ns, 0, -1)
  for _, m in ipairs(marks) do
    local o = { hl_group = m[4] }
    if m[3] == -1 then
      o.end_row, o.hl_eol = m[1] + 1, true
    else
      o.end_col = m[3]
    end
    api.nvim_buf_set_extmark(S.buf, ns, m[1], m[2], o)
  end
  pcall(api.nvim_win_set_cursor, S.win, { math.min(row, #lines), 0 })
end

local function close_preview()
  if S and S.pwin and api.nvim_win_is_valid(S.pwin) then api.nvim_win_close(S.pwin, true) end
  if S then S.pwin = nil end
end

local function current_match()
  return S.matches[S.rowmap[api.nvim_win_get_cursor(S.win)[1]]]
end

local function preview()
  if not S or not api.nvim_win_is_valid(S.win) then return end
  local m = current_match()
  if not m then return close_preview() end

  local cfg = M.config.preview
  local pos = api.nvim_win_get_position(S.win)
  local width = math.min(cfg.width, pos[2] - 3)
  if width < 30 then return close_preview() end -- no cabe a la izquierda del panel

  local path = S.root .. '/' .. m.file
  local ctx = math.floor(cfg.height / 2)
  local first = math.max(1, m.lnum - ctx)
  local ok, all = pcall(vim.fn.readfile, path, '', m.lnum + ctx)
  if not ok then return close_preview() end
  local lines = vim.list_slice(all, first, #all)
  local idx = m.lnum - first + 1

  local height = math.min(#lines + (S.repl and 1 or 0), cfg.height)
  local row = math.min(pos[1] + vim.fn.winline() - 1, vim.o.lines - height - 4)
  local win_cfg = {
    relative = 'editor', row = math.max(row, 0), col = pos[2] - width - 2, width = width, height = math.max(height, 1),
    style = 'minimal', border = 'rounded', focusable = false, zindex = 60,
    title = (' %s:%d '):format(m.file, m.lnum), title_pos = 'left',
  }
  if not (S.pbuf and api.nvim_buf_is_valid(S.pbuf)) then
    S.pbuf = api.nvim_create_buf(false, true)
    vim.bo[S.pbuf].bufhidden = 'hide'
  end
  if S.pwin and api.nvim_win_is_valid(S.pwin) then
    api.nvim_win_set_config(S.pwin, win_cfg)
  else
    S.pwin = api.nvim_open_win(S.pbuf, false, win_cfg)
    vim.wo[S.pwin].winhl = 'FloatBorder:LupoBorder'
    vim.wo[S.pwin].cursorline = true
    vim.wo[S.pwin].wrap = false
  end

  -- resaltado por treesitter sin asignar 'filetype' (así no arrancan LSP ni linters)
  pcall(vim.treesitter.stop, S.pbuf)
  api.nvim_buf_set_lines(S.pbuf, 0, -1, false, lines)
  local ft = vim.filetype.match({ filename = path })
  local lang = ft and vim.treesitter.language.get_lang(ft)
  if lang then pcall(vim.treesitter.start, S.pbuf, lang) end

  api.nvim_buf_clear_namespace(S.pbuf, pns, 0, -1)
  pcall(api.nvim_buf_set_extmark, S.pbuf, pns, idx - 1, m.col - 1, { end_col = m.col - 1 + #S.query, hl_group = 'LupoMatch' })
  if S.repl then
    local new = vim.fn.substitute(lines[idx], core.pattern(S.query, S), vim.fn.escape(S.repl, '\\&'), 'g')
    pcall(api.nvim_buf_set_extmark, S.pbuf, pns, idx - 1, 0, { virt_lines = { { { '+ ' .. new, 'LupoAdd' } } } })
  end
  pcall(api.nvim_win_set_cursor, S.pwin, { idx, 0 })
end

local function goto_first()
  for row = HEADER + 1, api.nvim_buf_line_count(S.buf) do
    if S.rowmap[row] then
      api.nvim_win_set_cursor(S.win, { row, 0 })
      return
    end
  end
end

local function search()
  S.seq = S.seq + 1
  local seq = S.seq
  S.busy, S.err, S.trunc = true, nil, false
  render()
  core.search({ root = S.root, target = S.scopes[S.scope].target, query = S.query, whole = S.whole, case = S.case },
    function(matches, err, trunc)
      if not S or seq ~= S.seq then return end -- panel cerrado o búsqueda más nueva en curso
      S.busy, S.matches, S.err, S.trunc = false, matches, err, trunc
      render()
      goto_first()
      preview()
    end)
end

local function ask(prompt, default, cb)
  vim.ui.input({ prompt = prompt, default = default }, function(v)
    if v ~= nil and S then cb(v) end
  end)
end

local function apply(list)
  if S.repl == nil then return vim.notify('Lupo: define primero el reemplazo con r', vim.log.levels.WARN) end
  local res = core.replace(S.root, list, S.query, S.repl, S)
  for _, b in ipairs(api.nvim_list_bufs()) do
    if api.nvim_buf_is_loaded(b) and vim.tbl_contains(res.paths, api.nvim_buf_get_name(b)) then
      api.nvim_buf_call(b, function() vim.cmd('silent! edit') end) -- recarga lo escrito
    end
  end
  local msg = ('Lupo: %d líneas en %d ficheros'):format(res.lines, res.files)
  if #res.skipped > 0 then msg = msg .. ('. Omitidos (cambios sin guardar): %s'):format(table.concat(res.skipped, ', ')) end
  vim.notify(msg, #res.skipped > 0 and vim.log.levels.WARN or vim.log.levels.INFO)
  search()
end

local function open_match()
  local m = current_match()
  if not m then return end
  local target = api.nvim_win_is_valid(S.origin) and S.origin or nil
  if not target then
    for _, w in ipairs(api.nvim_list_wins()) do
      if w ~= S.win and api.nvim_win_get_config(w).relative == '' then
        target = w
        break
      end
    end
  end
  if not target then return end
  api.nvim_set_current_win(target)
  vim.cmd('edit ' .. vim.fn.fnameescape(S.root .. '/' .. m.file))
  api.nvim_win_set_cursor(0, { m.lnum, m.col - 1 })
  vim.cmd('normal! zz')
end

function M.close()
  if not S then return end
  local win, origin = S.win, S.origin
  close_preview()
  if api.nvim_win_is_valid(win) then pcall(api.nvim_win_close, win, true) end
  if api.nvim_win_is_valid(origin) then api.nvim_set_current_win(origin) end
end

local function prompt_search()
  ask('Buscar: ', S.query, function(v)
    S.query = v
    search()
  end)
end

local function setup_keys()
  local function map(lhs, fn)
    vim.keymap.set('n', lhs, fn, { buffer = S.buf, nowait = true, silent = true })
  end
  map('q', M.close)
  map('s', prompt_search)
  map('r', function()
    ask('Reemplazar por: ', S.repl or '', function(v)
      S.repl = v
      render()
      preview()
    end)
  end)
  map('w', function()
    S.whole = not S.whole
    search()
  end)
  map('c', function()
    S.case = not S.case
    search()
  end)
  map('t', function()
    S.scope = S.scope % #S.scopes + 1
    search()
  end)
  map('x', function()
    local m = current_match()
    if m then
      m.off = not m.off or nil
      render()
    end
  end)
  map('R', function()
    local m = current_match()
    if m then apply({ m }) end
  end)
  map('A', function()
    local list = vim.tbl_filter(function(m) return not m.off end, S.matches)
    if #list == 0 then return end
    if vim.fn.confirm(('Reemplazar %d líneas?'):format(#list), '&Sí\n&No', 2) == 1 then apply(list) end
  end)
  map('<CR>', open_match)
end

function M.open()
  if S and api.nvim_win_is_valid(S.win) then
    api.nvim_set_current_win(S.win)
    return prompt_search()
  end
  if vim.fn.executable('rg') == 0 then
    return vim.notify('Lupo: falta `rg` (ripgrep). Instálalo y revisa :checkhealth lupo', vim.log.levels.ERROR)
  end
  define_highlights()

  local origin, file = api.nvim_get_current_win(), api.nvim_buf_get_name(0)
  local word = vim.fn.expand('<cword>')
  local root = vim.fs.root(0, '.git') or vim.uv.cwd()
  local scopes = { { name = 'proyecto', target = '.' } }
  if file ~= '' then
    for _, sc in ipairs({ { 'carpeta', vim.fs.dirname(file) }, { 'fichero', file } }) do
      local rel = vim.fs.relpath(root, sc[2])
      if rel and rel ~= '.' then table.insert(scopes, { name = sc[1], target = rel }) end
    end
  end

  local buf = api.nvim_create_buf(false, true)
  vim.bo[buf].buftype, vim.bo[buf].bufhidden, vim.bo[buf].swapfile, vim.bo[buf].filetype = 'nofile', 'wipe', false, 'lupo'
  local win = api.nvim_open_win(buf, true, { split = 'right', win = -1, width = M.config.width })
  for k, v in pairs({ number = false, relativenumber = false, list = false, wrap = false, cursorline = true, signcolumn = 'no', foldcolumn = '0', winfixwidth = true }) do
    vim.wo[win][k] = v
  end

  S = {
    buf = buf, win = win, origin = origin, root = root, scopes = scopes, scope = 1,
    query = word, repl = nil, whole = false, case = true, matches = {}, rowmap = {}, seq = 0,
  }
  setup_keys()
  render()

  local group = api.nvim_create_augroup('lupo_panel', { clear = true })
  api.nvim_create_autocmd('CursorMoved', { group = group, buffer = buf, callback = preview })
  api.nvim_create_autocmd('WinEnter', { group = group, buffer = buf, callback = preview })
  api.nvim_create_autocmd('WinLeave', { group = group, buffer = buf, callback = close_preview })
  api.nvim_create_autocmd('WinClosed', {
    group = group, pattern = tostring(win), once = true,
    callback = function()
      close_preview()
      if S and S.pbuf and api.nvim_buf_is_valid(S.pbuf) then api.nvim_buf_delete(S.pbuf, { force = true }) end
      S = nil
    end,
  })
  prompt_search()
end

return M
