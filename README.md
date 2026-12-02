<p align="center">
  <img src="assets/logo.png" alt="Lupo.nvim" width="320">
</p>

# Lupo.nvim

Busca texto en todo tu proyecto desde un panel lateral y, si quieres, reemplázalo. Cada resultado tiene una vista previa flotante con el código resaltado.

## Funciones

- **Panel lateral** a la derecha con el título `Lupo.nvim` en gradiente de azul claro a oscuro, una barra de texto arriba (líneas `Search` y `Replace`) y la guía de atajos (en inglés) sobre los resultados.
- **Búsqueda en vivo**: escribes en la barra y los resultados se actualizan al momento.
- **Comodín `*`**: `foo*bar` encuentra `foo123bar` y `foo bar`. Para buscar un asterisco de verdad, `\*`. Un `*` solo no busca nada.
- **Popup de ayuda** con `g?`: lista todos los atajos del plugin.
- **Ámbito de proyecto por defecto** (raíz git del fichero actual, o el directorio de trabajo). Con `t` cambia a la carpeta o al fichero actual. Respeta `.gitignore`.
- **Resultados agrupados por fichero**, buscados en segundo plano con [ripgrep](https://github.com/BurntSushi/ripgrep), sin bloquear Neovim.
- **Vista previa flotante** a la izquierda del panel, con resaltado de treesitter y la coincidencia marcada. Sigue al cursor.
- **Reemplazo con previsualización**: al definir el reemplazo, la preview muestra la línea resultante con `+` antes de aplicarlo.
- **Control fino**: excluye líneas concretas, reemplaza solo la línea actual o todas las no excluidas (con confirmación).
- **Opciones de búsqueda**: palabra completa y sensible a mayúsculas, alternables al vuelo.
- **Seguro**: no pisa ficheros abiertos con cambios sin guardar (los omite y avisa) y recarga los buffers modificados.
- **Integrado con [which-key.nvim](https://github.com/folke/which-key.nvim)**: se abre con `<Space>ss`. También existe `:Lupo`.

## Atajos

`<Space>ss` abre el panel con el cursor en la barra de búsqueda (rellena con la palabra bajo el cursor). Pulsa `g?` para ver esta lista dentro de Neovim.

**Barra de búsqueda (arriba)**

| Tecla | Acción |
|---|---|
| escribir | búsqueda en vivo; línea 1 = `Search`, línea 2 = `Replace` |
| `*` | comodín: `foo*bar` casa con cualquier texto entre `foo` y `bar` |
| `\*` | un asterisco literal |
| `<Tab>` | alternar entre `Search` y `Replace` |
| `<CR>` | saltar a los resultados |
| `<Esc>` | salir del modo insertar |
| `q` / `g?` | cerrar / ayuda (en modo normal) |

**Resultados**

| Tecla | Acción |
|---|---|
| `s` / `r` | editar `Search` / `Replace` |
| `w` | alternar palabra completa |
| `c` | alternar sensible a mayúsculas |
| `t` | cambiar ámbito: proyecto → carpeta → fichero actual |
| `x` | excluir o incluir la línea bajo el cursor |
| `R` | reemplazar en esta línea |
| `A` | reemplazar en todas las líneas no excluidas |
| `⏎` | abrir el resultado en la ventana de origen |
| `g?` | ayuda con todos los atajos |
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

Colores: el título usa `LupoG1`…`LupoG9` (una letra cada uno, de `#9BE7FF` a `#1D4FD8`). Además Lupo define `LupoKey`, `LupoDim`, `LupoFile`, `LupoLnum`, `LupoMatch`, `LupoOff`, `LupoAdd` y `LupoBorder`. Todos enlazan a grupos estándar, así que los puedes redefinir en tu tema.

## Límites conocidos

- Búsqueda literal salvo el comodín `*` (sin regex). El comodín es voraz y no cruza líneas, y el reemplazo es siempre texto literal.
- El reemplazo es por línea: se sustituyen todas las ocurrencias de las líneas elegidas.
- Máximo 2000 líneas de resultados.

## Tests

```sh
nvim --headless -u NONE -l tests/run.lua
```
