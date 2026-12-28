# cliptree.nvim

https://github.com/user-attachments/assets/85671a29-96ae-4acb-8933-53ad27d218b0

https://github.com/user-attachments/assets/8d0c8c79-2031-48b4-965e-9548d3f1b946

Filesystem-level file clipboard integration for Neovim file explorers. Copy files to the
system clipboard from Neovim and paste files copied from your desktop file manager directly
into the current or selected directory.

This plugin copies files themselves (images, PDFs, archives, documents, source files,
directories, and symlinks). It does not insert images into buffers.

## Requirements

- Neovim 0.10 or newer
- Linux
  - Wayland: `wl-copy` and `wl-paste` from `wl-clipboard`
  - X11: `xclip`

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

Open files in Neo-tree or nvim-tree:

- `<C-c>` — copy selected file(s), or the item under the cursor, to the system clipboard.
- `p` — paste files from the system clipboard into the directory under the cursor, or the
  parent directory when the cursor is on a file.

Example workflow:

1. Press `Ctrl+C` on files in your desktop file manager.
2. Open Neovim and select the destination directory in Neo-tree or nvim-tree.
3. Press `p`.

Files keep their original names and extensions. If a filename already exists, ClipTree
creates a safe alternative such as `report (1).pdf` (and `folder (1)` for directories)
instead of overwriting. Directories are copied recursively.

If the clipboard contains raw image data instead of file paths (for example a Hyprshot
screenshot), `p` saves it as `Screenshot_YYYYMMDD_HHMMSS.png` in the selected directory.

In Neo-tree, tagged selections and visual selections are supported. In nvim-tree, visual
selections are supported. Copying a directory into itself is refused.

## Configuration

```lua
require("cliptree").setup({
  -- "auto" | "wayland" | "x11"
  backend = "auto",
  notify = true,
  mappings = {
    -- Set to false to disable a mapping.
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

Mappings are installed only in Neo-tree and nvim-tree buffers. In nvim-tree and Neo-tree
the plugin overrides the explorer's default paste mapping (`p`) so that it uses the system
clipboard.

## Lua API

The clipboard and filesystem logic is independent of file explorers:

```lua
local cliptree = require("cliptree")

cliptree.copy({ "/path/to/file.pdf", "/path/to/folder" })
cliptree.paste("/path/to/destination")
```

Clipboard data is read from and written to the standard `text/uri-list` MIME type, with
fallbacks for `x-special/gnome-copied-files` and plain-text paths when reading.

## License

[MIT](./LICENSE)
