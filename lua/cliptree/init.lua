--- ClipTree public API.
---
--- Filesystem-level copy/paste between Neovim file explorers and the system clipboard.
local actions = require("cliptree.actions")
local config = require("cliptree.config")
local integrations = require("cliptree.integrations")

local M = {}

--- Copy filesystem paths to the system clipboard as `file://` URIs.
---@param paths string|string[] One path or a list of paths to copy
---@return boolean success True when the clipboard was updated
function M.copy(paths)
  return actions.copy(paths)
end

--- Paste files or clipboard image data from the system clipboard into a directory.
---@param destination string Existing directory that receives pasted items
---@return boolean success True when at least one item was pasted
function M.paste(destination)
  return actions.paste(destination)
end

--- Configure ClipTree and attach mappings to supported explorer buffers.
---@param opts table? User overrides for default options
function M.setup(opts)
  config.setup(opts)
  integrations.setup()
end

return M
