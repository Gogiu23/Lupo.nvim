-- Panel lateral de Lupo: barra de entrada (Search / Replace) arriba, cabecera con atajos,
-- resultados agrupados por fichero y popup de vista previa que sigue al cursor.
local core = require('lupo.core')
local api = vim.api
local M = {}

M.config = { width = 60, preview = { width = 90, height = 15 } }

local ns = api.nvim_create_namespace('lupo')
local pns = api.nvim_create_namespace('lupo_preview')
local ins = api.nvim_create_namespace('lupo_input')
local HEADER = 5 -- filas fijas antes de los resultados
local TITLE = 'Lupo.nvim'
local ICON = '\u{F0349}'
local S -- estado mientras el panel está abierto

-- Gradiente del título: azul claro -> azul oscuro, una letra por grupo LupoG<i>.
local FROM, TO = { 0x9B, 0xE7, 0xFF }, { 0x1D, 0x4F, 0xD8 }

local function define_highlights()
  local links = {
    LupoKey = 'Special', LupoDim = 'Comment', LupoFile = 'Directory', LupoLnum = 'LineNr',
    LupoMatch = 'IncSearch', LupoOff = 'DiagnosticError', LupoAdd = 'DiffAdd', LupoBorder = 'FloatBorder',
  }
  for name, link in pairs(links) do
    api.nvim_set_hl(0, name, { link = link, default = true })
  end
  local n = #TITLE
  for i = 1, n do
    local t, c = (i - 1) / (n - 1), 0
    for k = 1, 3 do c = c * 256 + math.floor(FROM[k] + (TO[k] - FROM[k]) * t + 0.5) end
    api.nvim_set_hl(0, 'LupoG' .. i, { fg = c, bold = true, default = true })
  end
end

local function title_chunks()
  local out = {}
  for i = 1, #TITLE do table.insert(out, { TITLE:sub(i, i), 'LupoG' .. i }) end
  return out
end

local function winbar()
  local s = { '%#LupoG1# ' .. ICON .. ' ' }
  for _, c in ipairs(title_chunks()) do table.insert(s, '%#' .. c[2] .. '#' .. c[1]) end
  return table.concat(s) .. '%*'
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

  local l, mk = help_line({ { 's', 'search' }, { 'r', 'replace' }, { 'w', 'word' }, { 'c', 'case' }, { 't', 'scope' } })
  add(l)
  for _, m in ipairs(mk) do table.insert(marks, { 0, m[1], m[2], m[3] }) end
  l, mk = help_line({ { 'x', 'exclude' }, { 'R', 'this' }, { 'A', 'all' }, { '⏎', 'open' }, { 'g?', 'help' }, { 'q', 'close' } })
  add(l)
  for _, m in ipairs(mk) do table.insert(marks, { 1, m[1], m[2], m[3] }) end

  local files = {}
  for _, m in ipairs(S.matches) do files[m.file] = true end
  local status = S.busy and 'searching…'
    or (S.query == '' and 'type to search')
    or ('%d matches in %d files%s'):format(#S.matches, vim.tbl_count(files), S.trunc and ' (truncated)' or '')
  add(' ' .. status .. (S.err and ('  ' .. S.err) or ''), S.err and 'LupoOff' or 'LupoDim')
  add((' case: %s · word: %s · scope: %s'):format(S.case and 'on' or 'off', S.whole and 'on' or 'off', S.scopes[S.scope].name), 'LupoDim')
  add(('─'):rep(M.config.width), 'LupoDim')

  S.rowmap = {}
  local last
  for i, m in ipairs(S.matches) do
    if m.file ~= last then
      add(' ' .. m.file, 'LupoFile')
      last = m.file
    end
    local prefix = '  ' .. (m.off and '✗' or ' ')
    add(('%s%4d  %s'):format(prefix, m.lnum, vim.trim(m.text)))
    S.rowmap[#lines] = i
    if m.off then table.insert(marks, { #lines - 1, 0, -1, 'LupoOff' }) end
    table.insert(marks, { #lines - 1, #prefix, #prefix + 4, 'LupoLnum' })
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
  local winline = api.nvim_win_call(S.win, vim.fn.winline)
  local row = math.min(pos[1] + winline - 1, vim.o.lines - height - 4)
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
  -- longitud real del match: con comodín ya no coincide con #query
  local _, ms, me = unpack(vim.fn.matchstrpos(lines[idx], core.pattern(S.query, S)))
  if ms >= 0 then pcall(api.nvim_buf_set_extmark, S.pbuf, pns, idx - 1, ms, { end_col = me, hl_group = 'LupoMatch' }) end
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

-- Barra de entrada: línea 1 = Search, línea 2 = Replace (prefijos como texto virtual).
local function decorate_input()
  api.nvim_buf_clear_namespace(S.ibuf, ins, 0, -1)
  for i, label in ipairs({ 'Search  ', 'Replace ' }) do
    api.nvim_buf_set_extmark(S.ibuf, ins, i - 1, 0, { virt_text = { { label, 'LupoKey' } }, virt_text_pos = 'inline', right_gravity = false })
  end
end

local function on_input()
  if not S then return end
  local l = api.nvim_buf_get_lines(S.ibuf, 0, -1, false)
  if #l ~= 2 then -- dd, p, etc.: la barra siempre tiene exactamente dos líneas
    l = { l[1] or '', l[2] or '' }
    api.nvim_buf_set_lines(S.ibuf, 0, -1, false, l)
  end
  decorate_input()
  local q, r = l[1], l[2]
  if r ~= S.last_r then -- un reemplazo vacío solo cuenta si el usuario ha tocado la línea
    S.repl_touched, S.last_r = true, r
  end
  S.repl = S.repl_touched and r or nil
  if q ~= S.query then
    S.query = q
    search()
  else
    render()
    preview()
  end
end

local function focus_input(line)
  api.nvim_set_current_win(S.iwin)
  local text = api.nvim_buf_get_lines(S.ibuf, line - 1, line, false)[1] or ''
  api.nvim_win_set_cursor(S.iwin, { line, #text })
  vim.cmd('startinsert!')
end

local function focus_results()
  vim.cmd('stopinsert')
  vim.schedule(function()
    if S and api.nvim_win_is_valid(S.win) then api.nvim_set_current_win(S.win) end
  end)
end

local function apply(list)
  if S.repl == nil then return vim.notify('Lupo: type a replacement first (r)', vim.log.levels.WARN) end
  local res = core.replace(S.root, list, S.query, S.repl, S)
  for _, b in ipairs(api.nvim_list_bufs()) do
    if api.nvim_buf_is_loaded(b) and vim.tbl_contains(res.paths, api.nvim_buf_get_name(b)) then
      api.nvim_buf_call(b, function() vim.cmd('silent! edit') end) -- recarga lo escrito
    end
  end
  local msg = ('Lupo: %d lines in %d files'):format(res.lines, res.files)
  if #res.skipped > 0 then msg = msg .. ('. Skipped (unsaved changes): %s'):format(table.concat(res.skipped, ', ')) end
  vim.notify(msg, #res.skipped > 0 and vim.log.levels.WARN or vim.log.levels.INFO)
  search()
end

local function open_match()
  local m = current_match()
  if not m then return end
  local target = api.nvim_win_is_valid(S.origin) and S.origin or nil
  if not target then
    for _, w in ipairs(api.nvim_list_wins()) do
      if w ~= S.win and w ~= S.iwin and api.nvim_win_get_config(w).relative == '' then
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

local function teardown()
  if not S then return end
  local s = S
  S = nil
  pcall(api.nvim_del_augroup_by_name, 'lupo_panel')
  if s.timer then
    s.timer:stop()
    s.timer:close()
  end
  for _, w in ipairs({ s.iwin, s.win, s.pwin }) do -- pwin puede ser nil: va el último para que ipairs no se corte
    if w and api.nvim_win_is_valid(w) then pcall(api.nvim_win_close, w, true) end
  end
  if s.pbuf and api.nvim_buf_is_valid(s.pbuf) then api.nvim_buf_delete(s.pbuf, { force = true }) end
  if api.nvim_win_is_valid(s.origin) then api.nvim_set_current_win(s.origin) end
end

function M.close()
  teardown()
end

-- Popup de ayuda (g?) con todos los atajos del plugin.
local HELP = {
  { 'Open', {
    { '<Space>ss', 'open Lupo (which-key)' },
    { ':Lupo', 'open Lupo' },
  } },
  { 'Search bar (top)', {
    { 'type', 'live search; line 1 = Search, line 2 = Replace' },
    { '*', 'wildcard: foo*bar matches any text in between' },
    { '\\*', 'a literal asterisk' },
    { '<Tab>', 'switch between Search and Replace' },
    { '<CR>', 'jump to the results' },
    { '<Esc>', 'leave insert mode' },
    { 'g?', 'this help (normal mode)' },
    { 'q', 'close Lupo (normal mode)' },
  } },
  { 'Results', {
    { 's', 'edit Search' },
    { 'r', 'edit Replace' },
    { 'w', 'toggle whole word' },
    { 'c', 'toggle case sensitivity' },
    { 't', 'cycle scope: project > folder > file' },
    { 'x', 'exclude / include the line' },
    { 'R', 'replace in this line' },
    { 'A', 'replace in all non-excluded lines' },
    { '<CR>', 'open the match' },
    { 'j / k', 'move; the preview follows' },
    { 'g?', 'this help' },
    { 'q', 'close Lupo' },
  } },
}

local function show_help()
  local lines, marks, width = {}, {}, 0
  for i, sec in ipairs(HELP) do
    if i > 1 then table.insert(lines, '') end
    table.insert(lines, ' ' .. sec[1])
    table.insert(marks, { #lines - 1, 0, -1, 'LupoG5' })
    for _, kv in ipairs(sec[2]) do
      table.insert(lines, ('   %-11s %s'):format(kv[1], kv[2]))
      table.insert(marks, { #lines - 1, 3, 3 + #kv[1], 'LupoKey' })
    end
  end
  for _, l in ipairs(lines) do width = math.max(width, vim.fn.strdisplaywidth(l)) end
  width = width + 2

  local buf = api.nvim_create_buf(false, true)
  api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  for _, m in ipairs(marks) do
    local o = { hl_group = m[4] }
    if m[3] == -1 then o.end_row, o.hl_eol = m[1] + 1, true else o.end_col = m[3] end
    api.nvim_buf_set_extmark(buf, ns, m[1], m[2], o)
  end
  vim.bo[buf].modifiable = false
  vim.bo[buf].bufhidden = 'wipe'

  local title = { { ' ', 'FloatTitle' } }
  vim.list_extend(title, title_chunks())
  table.insert(title, { ' · keymaps ', 'FloatTitle' })
  local win = api.nvim_open_win(buf, true, {
    relative = 'editor', width = width, height = #lines, border = 'rounded', style = 'minimal',
    row = math.max(0, math.floor((vim.o.lines - #lines) / 2) - 1), col = math.max(0, math.floor((vim.o.columns - width) / 2)),
    zindex = 80, title = title, title_pos = 'center', footer = ' q / <Esc> to close ', footer_pos = 'center',
  })
  vim.wo[win].winhl = 'FloatBorder:LupoBorder'
  local function close()
    if api.nvim_win_is_valid(win) then api.nvim_win_close(win, true) end
  end
  for _, k in ipairs({ 'q', '<Esc>', 'g?' }) do
    vim.keymap.set('n', k, close, { buffer = buf, nowait = true, silent = true })
  end
end

local function setup_keys()
  local function map(lhs, fn)
    vim.keymap.set('n', lhs, fn, { buffer = S.buf, nowait = true, silent = true })
  end
  map('q', M.close)
  map('g?', show_help)
  map('s', function() focus_input(1) end)
  map('r', function() focus_input(2) end)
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
    if vim.fn.confirm(('Replace in %d lines?'):format(#list), '&Yes\n&No', 2) == 1 then apply(list) end
  end)
  map('<CR>', open_match)

  -- barra de entrada
  local function imap(mode, lhs, fn)
    vim.keymap.set(mode, lhs, fn, { buffer = S.ibuf, nowait = true, silent = true })
  end
  local function other_line()
    local row = api.nvim_win_get_cursor(S.iwin)[1]
    focus_input(row == 1 and 2 or 1)
  end
  imap('i', '<CR>', focus_results)
  imap('i', '<Tab>', other_line)
  imap('n', '<Tab>', other_line)
  imap('n', '<CR>', focus_results)
  imap('n', 'q', M.close)
  imap('n', 'g?', show_help)
  imap('n', 'o', '<Nop>')
  imap('n', 'O', '<Nop>')
end

function M.open()
  if S and api.nvim_win_is_valid(S.win) then return focus_input(1) end
  if vim.fn.executable('rg') == 0 then
    return vim.notify('Lupo: `rg` (ripgrep) is missing. Install it and check :checkhealth lupo', vim.log.levels.ERROR)
  end
  define_highlights()

  local origin, file = api.nvim_get_current_win(), api.nvim_buf_get_name(0)
  local word = vim.fn.expand('<cword>')
  local root = vim.fs.root(0, '.git') or vim.uv.cwd()
  local scopes = { { name = 'project', target = '.' } }
  if file ~= '' then
    for _, sc in ipairs({ { 'folder', vim.fs.dirname(file) }, { 'file', file } }) do
      local rel = vim.fs.relpath(root, sc[2])
      if rel and rel ~= '.' then table.insert(scopes, { name = sc[1], target = rel }) end
    end
  end

  local function scratch(ft)
    local b = api.nvim_create_buf(false, true)
    vim.bo[b].buftype, vim.bo[b].bufhidden, vim.bo[b].swapfile, vim.bo[b].filetype = 'nofile', 'wipe', false, ft
    return b
  end
  local function winopts(w, extra)
    local o = { number = false, relativenumber = false, list = false, wrap = false, signcolumn = 'no', foldcolumn = '0', winfixwidth = true }
    for k, v in pairs(extra or {}) do o[k] = v end
    for k, v in pairs(o) do vim.wo[w][k] = v end
  end

  local buf, ibuf = scratch('lupo'), scratch('lupo_input')
  vim.b[ibuf].completion = false -- blink.cmp
  vim.b[ibuf].minipairs_disable = true
  local win = api.nvim_open_win(buf, true, { split = 'right', win = -1, width = M.config.width })
  winopts(win, { cursorline = true })
  local iwin = api.nvim_open_win(ibuf, true, { split = 'above', win = win, height = 3 }) -- 1 fila de winbar + 2 de texto
  winopts(iwin, { cursorline = false, winfixheight = true, winbar = winbar() })
  api.nvim_buf_set_lines(ibuf, 0, -1, false, { word, '' })

  S = {
    buf = buf, win = win, ibuf = ibuf, iwin = iwin, origin = origin, root = root, scopes = scopes, scope = 1,
    query = nil, repl = nil, last_r = '', repl_touched = false, whole = false, case = true,
    matches = {}, rowmap = {}, seq = 0, timer = vim.uv.new_timer(),
  }
  setup_keys()
  decorate_input()

  local group = api.nvim_create_augroup('lupo_panel', { clear = true })
  api.nvim_create_autocmd('CursorMoved', { group = group, buffer = buf, callback = preview })
  api.nvim_create_autocmd('WinEnter', {
    group = group,
    callback = function()
      if not S then return end
      local cur = api.nvim_get_current_win()
      if cur == S.win or cur == S.iwin then preview() else close_preview() end
    end,
  })
  api.nvim_create_autocmd({ 'TextChanged', 'TextChangedI' }, {
    group = group, buffer = ibuf,
    callback = function()
      if not S then return end
      S.timer:stop()
      S.timer:start(120, 0, vim.schedule_wrap(on_input)) -- debounce de la búsqueda en vivo
    end,
  })
  api.nvim_create_autocmd('WinClosed', {
    group = group, pattern = { tostring(win), tostring(iwin) },
    callback = function() vim.schedule(teardown) end,
  })

  on_input() -- primera búsqueda con la palabra bajo el cursor
  focus_input(1)
end

return M
