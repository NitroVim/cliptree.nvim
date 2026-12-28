--- High-level copy and paste actions shared by the Lua API and explorer integrations.
local config = require("cliptree.config")
local clipboard = require("cliptree.clipboard")
local fs = require("cliptree.fs")

local uv = vim.uv or vim.loop

local M = {}

--- Show a ClipTree-prefixed notification unless notifications are disabled.
---@param message string Message body without the ClipTree prefix
---@param level integer? Neovim log level; defaults to INFO
function M.notify(message, level)
  if config.get().notify == false then
    return
  end
  vim.notify("ClipTree: " .. message, level or vim.log.levels.INFO)
end

local function normalize_path(path)
  local absolute = vim.fn.fnamemodify(path, ":p")
  if #absolute > 1 then
    absolute = absolute:gsub("/+$", "")
  end
  return absolute
end

--- Validate paths, then write them to the system clipboard as file URIs.
---@param paths string|string[] Path or list of paths to copy
---@return boolean success True when the clipboard was updated
function M.copy(paths)
  if type(paths) == "string" then
    paths = { paths }
  end
  if type(paths) ~= "table" or #paths == 0 then
    M.notify("No files selected to copy", vim.log.levels.ERROR)
    return false
  end

  local normalized, seen = {}, {}
  for _, path in ipairs(paths) do
    if type(path) == "string" and path ~= "" then
      local absolute = normalize_path(path)
      if not uv.fs_lstat(absolute) then
        M.notify("File no longer exists: " .. absolute, vim.log.levels.ERROR)
        return false
      end
      if not seen[absolute] then
        seen[absolute] = true
        normalized[#normalized + 1] = absolute
      end
    end
  end

  if #normalized == 0 then
    M.notify("No files selected to copy", vim.log.levels.ERROR)
    return false
  end

  local ok, err = clipboard.write(normalized)
  if not ok then
    M.notify(err or "Failed to write to clipboard", vim.log.levels.ERROR)
    return false
  end

  local count = #normalized
  M.notify(("Copied %d item%s to system clipboard"):format(count, count == 1 and "" or "s"))
  return true
end

--- Copy clipboard file paths (or a raw clipboard image) into a destination directory.
---@param destination string Existing directory that receives pasted items
---@return boolean success True when at least one item was pasted
function M.paste(destination)
  if type(destination) ~= "string" or destination == "" then
    M.notify("No destination directory selected", vim.log.levels.ERROR)
    return false
  end

  local dest = normalize_path(destination)
  local stat = uv.fs_stat(dest)
  if not stat then
    M.notify("Destination does not exist: " .. dest, vim.log.levels.ERROR)
    return false
  end
  if stat.type ~= "directory" then
    M.notify("Destination is not a directory: " .. dest, vim.log.levels.ERROR)
    return false
  end

  local sources, err = clipboard.read()
  if not sources then
    M.notify(err or "Failed to read clipboard", vim.log.levels.ERROR)
    return false
  end
  if #sources == 0 then
    local image, image_err = clipboard.read_image()
    if image_err then
      M.notify(image_err, vim.log.levels.ERROR)
      return false
    end
    if image then
      local filename = ("Screenshot_%s%s"):format(os.date("%Y%m%d_%H%M%S"), image.extension)
      local saved, save_err = fs.write_into(dest, filename, image.data)
      if not saved then
        M.notify(save_err or "Failed to save clipboard image", vim.log.levels.ERROR)
        return false
      end
      M.notify(("Pasted clipboard image as %s"):format(vim.fn.fnamemodify(saved, ":t")))
      return true
    end

    M.notify("No files or images found in system clipboard", vim.log.levels.ERROR)
    return false
  end

  local copied, failures = 0, {}
  for _, source in ipairs(sources) do
    local final, copy_err = fs.copy_into(source, dest)
    if final then
      copied = copied + 1
    elseif copy_err then
      failures[#failures + 1] = copy_err
    end
  end

  if copied > 0 then
    M.notify(("Pasted %d item%s into %s"):format(copied, copied == 1 and "" or "s", dest))
  end

  if #failures > 0 then
    local message = failures[1]
    if #failures > 1 then
      message = ("%s (and %d more error%s)"):format(
        message,
        #failures - 1,
        #failures - 1 == 1 and "" or "s"
      )
    end
    M.notify(message, vim.log.levels.ERROR)
  end

  return copied > 0
end

return M
