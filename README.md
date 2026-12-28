# cliptree.nvim

Filesystem-level file clipboard integration for Neovim file explorers. Copy files to the
system clipboard from Neovim and paste files copied from your desktop file manager directly
into the current or selected directory.

- Copy and paste files, directories, and symlinks between Neovim and the desktop clipboard
- Works with Neo-tree and nvim-tree
- Never overwrites existing files; conflicts are renamed safely
- Supports Wayland (`wl-clipboard`) and X11 (`xclip`)
- Saves raw clipboard images, such as screenshots from Hyprshot

This plugin copies files themselves (images, PDFs, archives, documents, source files,
directories, and symlinks). It does not insert images into buffers.

## Demo

Quick demos of copying and pasting files through the system clipboard:

https://github.com/user-attachments/assets/85671a29-96ae-4acb-8933-53ad27d218b0

https://github.com/user-attachments/assets/8d0c8c79-2031-48b4-965e-9548d3f1b946

## Requirements

- Neovim 0.10 or newer
- Linux desktop session using Wayland or X11
  - Wayland: `wl-copy` and `wl-paste` from `wl-clipboard`
  - X11: `xclip`

With the default `backend = "auto"`, ClipTree prefers the native clipboard tools for the
current session and falls back to the other backend when its tools are available.

## Installation

With [lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{
  "NitroVim/cliptree.nvim",
  opts = {},
}
```

Or call `setup()` manually:

```lua
require("cliptree").setup()
```

## Usage

Open Neo-tree or nvim-tree and use the default mappings:

| Mapping | Modes in explorer | Action |
| --- | --- | --- |
| `<C-c>` | Normal, Visual | Copy selected item(s) to the system clipboard |
| `p` | Normal | Paste clipboard files into the selected directory |

- `<C-c>` copies the item under the cursor, or the visual selection in both explorers.
  Neo-tree tagged selections are included as well. Visual mode exits after copying.
- `p` pastes into the directory under the cursor, or into the parent directory when the
  cursor is on a file.
- Mappings are installed only in Neo-tree and nvim-tree buffers. The plugin overrides the
  explorer's default `p` mapping in those buffers so it uses the system clipboard.

### Desktop to Neovim

1. Copy files in your desktop file manager (`Ctrl+C`).
2. Open Neovim and select the destination directory in Neo-tree or nvim-tree.
3. Press `p`.

### Neovim to desktop

1. Select files in Neo-tree or nvim-tree and press `<C-c>`.
2. Paste them in your desktop file manager.

## Behavior

- Files keep their original names and extensions.
- Existing names are never overwritten. Conflicts use safe alternatives such as
  `report (1).pdf` and `folder (1)`.
- Directories are copied recursively. Symlinks are recreated without following them, and
  permissions are preserved where possible.
- Copying a directory into itself or one of its descendants is refused.
- Partial copies are cleaned up if an error occurs.
- If the clipboard contains raw image data instead of file paths (for example a Hyprshot
  screenshot), `p` saves it as `Screenshot_YYYYMMDD_HHMMSS.ext` in the selected directory.
  Supported image types are PNG (`.png`), JPEG (`.jpg`), WebP (`.webp`), and GIF (`.gif`).

## Configuration

```lua
require("cliptree").setup({
  -- "auto" | "wayland" | "x11"
  backend = "auto",
  notify = true,
  mappings = {
    -- Set to false to leave the explorer's keymap untouched.
    copy = "<C-c>",
    paste = "p",
  },
  neo_tree = {
    enabled = true,
  },
  nvim_tree = {
    enabled = true,
  },
})
```

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `backend` | `"auto"` \| `"wayland"` \| `"x11"` | `"auto"` | Clipboard backend. `"auto"` detects the session and available tools. |
| `notify` | boolean | `true` | Show ClipTree status and error notifications. |
| `mappings.copy` | string \| `false` | `"<C-c>"` | Copy mapping for explorer normal and visual modes. |
| `mappings.paste` | string \| `false` | `"p"` | Paste mapping for explorer normal mode. |
| `neo_tree.enabled` | boolean | `true` | Attach mappings in Neo-tree buffers. |
| `nvim_tree.enabled` | boolean | `true` | Attach mappings in nvim-tree buffers. |

## Lua API

The clipboard and filesystem logic is independent of file explorers:

```lua
local cliptree = require("cliptree")

cliptree.setup({ backend = "auto" })

local copied = cliptree.copy({ "/path/to/file.pdf", "/path/to/folder" })
local pasted = cliptree.paste("/path/to/destination")
```

- `cliptree.setup(opts)` configures ClipTree and attaches explorer mappings. `opts` is
  optional.
- `cliptree.copy(paths)` accepts a single path or a list of paths and returns `true` when
  the clipboard was updated.
- `cliptree.paste(destination)` copies clipboard files, or saves a clipboard image, into an
  existing directory and returns `true` when at least one item was pasted.

Clipboard data is written as `text/uri-list`. When reading, ClipTree also supports
`x-special/gnome-copied-files` and plain-text absolute paths or `file://` URIs before
falling back to raw image data.

## Troubleshooting

- **"No clipboard backend available"**: install `wl-clipboard` on Wayland or `xclip` on
  X11. If both are installed but auto-detection chooses the wrong one, set `backend`
  explicitly to `"wayland"` or `"x11"`.
- **Clipboard looks empty after copying an image or screenshot**: photos and screenshots
  copied as raw image data are not file paths. ClipTree saves them as
  `Screenshot_YYYYMMDD_HHMMSS.ext` when you press `p`.
- **`p` still triggers the explorer's own paste**: make sure `require("cliptree").setup()` is
  called and the matching explorer integration is enabled. Mappings are buffer-local to
  Neo-tree and nvim-tree.
- **Paths with spaces or unicode**: ClipTree encodes and decodes `file://` URIs
  automatically.

## Development

Formatting is checked in CI with StyLua:

```bash
stylua --check .
```

## License

[MIT](./LICENSE)
