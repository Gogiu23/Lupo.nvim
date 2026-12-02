-- Búsqueda (ripgrep) y reemplazo literal por línea. Sin UI.
local M = {}

local MAX = 2000 -- shortcut: tope de coincidencias, subir o paginar si hace falta

-- Patrón de Vim equivalente a las opciones de búsqueda (literal, \V).
function M.pattern(query, o)
  local w = o.whole
  return '\\V' .. (o.case and '\\C' or '\\c') .. (w and '\\<' or '') .. vim.fn.escape(query, '\\') .. (w and '\\>' or '')
end

-- o = { root, target = '.', query, whole, case }; cb(matches, err, truncated)
-- matches = { { file = ruta relativa a root, lnum, col, text } }, una por línea.
function M.search(o, cb)
  if o.query == '' then return cb({}) end
  local args = { 'rg', '--vimgrep', '--no-heading', '--color=never', '--fixed-strings', o.case and '-s' or '-i' }
  if o.whole then table.insert(args, '-w') end
  vim.list_extend(args, { '--', o.query, o.target or '.' })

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
