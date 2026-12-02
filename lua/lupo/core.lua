-- Búsqueda (ripgrep) y reemplazo literal por línea. Sin UI.
local M = {}

local MAX = 2000 -- shortcut: tope de coincidencias, subir o paginar si hace falta

-- Trozos literales de la consulta. `*` es un comodín (separa trozos) y `\*` un asterisco literal;
-- n comodines dan n+1 trozos (pueden ser vacíos). Cualquier otro `\` es literal.
local function parts(query)
  local out, cur, i = {}, {}, 1
  while i <= #query do
    local c = query:sub(i, i)
    if c == '\\' and query:sub(i + 1, i + 1) == '*' then
      cur[#cur + 1], i = '*', i + 2
    elseif c == '*' then
      out[#out + 1], cur, i = table.concat(cur), {}, i + 1
    else
      cur[#cur + 1], i = c, i + 1
    end
  end
  out[#out + 1] = table.concat(cur)
  return out
end

-- false si la consulta es solo comodines (casaría con todo): no se busca.
function M.has_literal(query)
  return table.concat(parts(query)) ~= ''
end

local function join(query, esc, wildcard)
  return table.concat(vim.tbl_map(esc, parts(query)), wildcard)
end

-- Patrón de Vim equivalente a las opciones de búsqueda (literal salvo el comodín, \V).
function M.pattern(query, o)
  local w = o.whole
  local body = join(query, function(s) return vim.fn.escape(s, '\\') end, '\\.\\*')
  return '\\V' .. (o.case and '\\C' or '\\c') .. (w and '\\<' or '') .. body .. (w and '\\>' or '')
end

-- o = { root, target = '.', query, whole, case }; cb(matches, err, truncated)
-- matches = { { file = ruta relativa a root, lnum, col, text } }, una por línea.
function M.search(o, cb)
  if not M.has_literal(o.query) then return cb({}) end
  -- regex de rg con todo escapado salvo el comodín (solo los metacaracteres de Rust regex)
  local regex = join(o.query, function(s) return (s:gsub('[\\.+*?()|%[%]{}^$]', '\\%0')) end, '.*')
  local args = { 'rg', '--vimgrep', '--no-heading', '--color=never', o.case and '-s' or '-i' }
  if o.whole then table.insert(args, '-w') end
  vim.list_extend(args, { '--', regex, o.target or '.' })

  local ok, err = pcall(vim.system, args, { cwd = o.root, text = true }, function(r)
    vim.schedule(function()
      if r.code > 1 then return cb({}, vim.trim(r.stderr or 'rg falló')) end -- 1 = sin resultados
      local out, seen, truncated = {}, {}, false
      for line in vim.gsplit(r.stdout or '', '\n', { trimempty = true }) do
        local file, lnum, col, text = line:match('^(.-):(%d+):(%d+):(.*)$')
        local key = file and (file .. ':' .. lnum)
        if key and not seen[key] then
          if #out >= MAX then
            truncated = true
            break
          end
          seen[key] = true
          file = file:gsub('^%./', '')
          table.insert(out, { file = file, lnum = tonumber(lnum), col = tonumber(col), text = text })
        end
      end
      table.sort(out, function(a, b)
        if a.file ~= b.file then return a.file < b.file end
        return a.lnum < b.lnum
      end)
      cb(out, nil, truncated)
    end)
  end)
  if not ok then cb({}, 'no se pudo ejecutar rg: ' .. tostring(err)) end
end

local function loaded_buf(path)
  for _, b in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(b) and vim.api.nvim_buf_get_name(b) == path then return b end
  end
end

-- Aplica query -> repl en las líneas de `matches`. Devuelve
-- { files, lines, skipped = { ficheros con buffer modificado }, paths = { rutas escritas } }
function M.replace(root, matches, query, repl, o)
  local pat = M.pattern(query, o)
  local sub = vim.fn.escape(repl, '\\&')
  local byfile = {}
  for _, m in ipairs(matches) do
    byfile[m.file] = byfile[m.file] or {}
    table.insert(byfile[m.file], m.lnum)
  end

  local res = { files = 0, lines = 0, skipped = {}, paths = {} }
  for file, lnums in pairs(byfile) do
    local path = root .. '/' .. file
    local b = loaded_buf(path)
    if b and vim.bo[b].modified then
      table.insert(res.skipped, file) -- no pisamos cambios sin guardar
    else
      local lines = vim.fn.readfile(path, 'b') -- 'b' conserva CR y el salto final
      local changed = 0
      for _, n in ipairs(lnums) do
        local old = lines[n]
        local new = old and vim.fn.substitute(old, pat, sub, 'g')
        if new and new ~= old then
          lines[n] = new
          changed = changed + 1
        end
      end
      if changed > 0 then
        vim.fn.writefile(lines, path, 'b')
        res.files, res.lines = res.files + 1, res.lines + changed
        table.insert(res.paths, path)
      end
    end
  end
  return res
end

return M
