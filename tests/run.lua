-- Ejecutar desde la raíz del plugin: nvim --headless -u NONE -l tests/run.lua
vim.opt.rtp:prepend(vim.fn.getcwd())
local core = require('lupo.core')

local function eq(got, want, msg)
  assert(got == want, ('%s: esperado %s, obtenido %s'):format(msg, vim.inspect(want), vim.inspect(got)))
end

local dir = vim.fn.tempname()
vim.fn.mkdir(dir .. '/sub', 'p')
vim.fn.writefile({ 'foo bar', 'foobar foo', 'nada' }, dir .. '/a.txt')
vim.fn.writefile({ 'Foo' }, dir .. '/sub/b.txt')
vim.fn.writefile({ 'qux123end', 'qux end', 'qux*end', 'otra', 'qux a end b end' }, dir .. '/c.txt')

local function run(o)
  o.root = dir
  local res
  core.search(o, function(m, err) res = { m = m, err = err } end)
  vim.wait(5000, function() return res ~= nil end)
  assert(res, 'la búsqueda no terminó')
  assert(not res.err, res.err)
  return res.m
end

eq(#run({ query = 'foo', case = true }), 2, 'sensible a mayúsculas (una coincidencia por línea)')
eq(#run({ query = 'foo', case = false }), 3, 'insensible a mayúsculas')
eq(#run({ query = 'foo', case = false, whole = true }), 3, 'palabra completa')
eq(#run({ query = 'foobar', case = true, whole = true }), 1, 'palabra completa exacta')
eq(#run({ query = 'foo', case = false, target = 'sub' }), 1, 'ámbito carpeta')
eq(#run({ query = 'zzz', case = true }), 0, 'sin resultados')

-- reemplazo: solo las líneas pasadas, y los caracteres especiales van literales
local m = run({ query = 'foo', case = true })
local r = core.replace(dir, m, 'foo', 'a&b\\1', { case = true })
eq(r.lines, 2, 'líneas cambiadas')
eq(vim.fn.readfile(dir .. '/a.txt')[1], 'a&b\\1 bar', 'reemplazo literal')
eq(vim.fn.readfile(dir .. '/a.txt')[2], 'a&b\\1bar a&b\\1', 'reemplaza todas las ocurrencias de la línea')
eq(vim.fn.readfile(dir .. '/a.txt')[3], 'nada', 'no toca otras líneas')
eq(vim.fn.readfile(dir .. '/sub/b.txt')[1], 'Foo', 'no toca ficheros sin coincidencia')

-- comodín: `*` = cualquier texto, `\*` = asterisco literal, solo `*` no busca nada
eq(#run({ query = 'qux*end', case = true }), 4, 'comodín')
eq(#run({ query = '*end', case = true }), 4, 'comodín al principio')
eq(#run({ query = 'qux\\*end', case = true }), 1, 'asterisco literal')
eq(#run({ query = '*', case = true }), 0, 'solo comodín: sin búsqueda')
eq(#run({ query = 'qux.end', case = true }), 0, 'el punto es literal, no regex')
local w = run({ query = 'qux*end', case = true })
core.replace(dir, w, 'qux*end', 'Y&', { case = true })
local c = vim.fn.readfile(dir .. '/c.txt')
eq(c[1], 'Y&', 'comodín: reemplaza el match completo')
eq(c[3], 'Y&', 'comodín: incluye el asterisco literal')
eq(c[4], 'otra','comodín: no toca otras líneas')
eq(c[5], 'Y&', 'comodín: es voraz hasta el último end')

print('OK')
