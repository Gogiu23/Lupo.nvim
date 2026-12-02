<p align="center">
  <img src="assets/logo.png" alt="Lupo.nvim" width="320">
</p>

# Lupo.nvim

Busca texto en todo tu proyecto desde un panel lateral y, si quieres, reemplázalo. Cada resultado tiene una vista previa flotante con el código resaltado.

## Funciones

- **Panel lateral** a la derecha con los atajos como guía en el título, la búsqueda actual, el reemplazo y el número de coincidencias.
- **Ámbito de proyecto por defecto** (raíz git del fichero actual, o el directorio de trabajo). Con `t` cambia a la carpeta o al fichero actual. Respeta `.gitignore`.
- **Resultados agrupados por fichero**, buscados en segundo plano con [ripgrep](https://github.com/BurntSushi/ripgrep), sin bloquear Neovim.
- **Vista previa flotante** a la izquierda del panel, con resaltado de treesitter y la coincidencia marcada. Sigue al cursor.
- **Reemplazo con previsualización**: al definir el reemplazo, la preview muestra la línea resultante con `+` antes de aplicarlo.
- **Control fino**: excluye líneas concretas, reemplaza solo la línea actual o todas las no excluidas (con confirmación).
- **Opciones de búsqueda**: palabra completa y sensible a mayúsculas, alternables al vuelo.
- **Seguro**: no pisa ficheros abiertos con cambios sin guardar (los omite y avisa) y recarga los buffers modificados.
- **Integrado con [which-key.nvim](https://github.com/folke/which-key.nvim)**: se abre con `<Space>ss`. También existe `:Lupo`.

## Atajos

`<Space>ss` abre el panel. Dentro, en modo normal:

| Tecla | Acción |
|---|---|
| `s` | buscar (por defecto, la palabra bajo el cursor) |
| `r` | definir el reemplazo |
| `w` | alternar palabra completa |
| `c` | alternar sensible a mayúsculas |
| `t` | cambiar ámbito: proyecto → carpeta → fichero actual |
| `x` | excluir o incluir la línea bajo el cursor |
| `R` | reemplazar en esta línea |
| `A` | reemplazar en todas las líneas no excluidas |
| `⏎` | abrir el resultado en la ventana de origen |
| `q` | cerrar |

## Requisitos

- Neovim 0.11 o superior.
- `rg` (ripgrep) en el `PATH`.
- which-key.nvim y nvim-treesitter (opcionales: sin ellos el atajo es un mapeo normal y la preview no se resalta).

Ejecuta `:checkhealth lupo` para comprobar que todo está en su sitio. Si falta `rg`, Lupo avisa al abrirse.

## Instalación

### lazy.nvim

```lua
{
  'Gogiu23/Lupo.nvim',
  event = 'VeryLazy',
  opts = {}, -- { key = '<leader>ss', width = 60, preview = { width = 90, height = 15 } }
}
```

### vim.pack (Neovim 0.12+)

```lua
vim.pack.add({ 'https://github.com/Gogiu23/Lupo.nvim' })
require('lupo').setup()
```

## Configuración

| Opción | Por defecto | Qué hace |
|---|---|---|
| `key` | `<leader>ss` | atajo que abre el panel |
| `width` | `60` | ancho del panel |
| `preview.width` | `90` | ancho máximo de la vista previa |
| `preview.height` | `15` | alto máximo de la vista previa |

Colores: Lupo define los grupos `LupoTitle`, `LupoKey`, `LupoDim`, `LupoFile`, `LupoLnum`, `LupoMatch`, `LupoOff`, `LupoAdd` y `LupoBorder`. Todos enlazan a grupos estándar, así que los puedes redefinir en tu tema.

## Límites conocidos

- Búsqueda y reemplazo literales (sin regex), por línea: se reemplazan todas las ocurrencias de las líneas elegidas.
- Máximo 2000 líneas de resultados.

## Tests

```sh
nvim --headless -u NONE -l tests/run.lua
```
