--- Filesystem operations for conflict-safe recursive copying and raw image writes.
local uv = vim.uv or vim.loop

local M = {}

local function join(dir, name)
  if dir:sub(-1) == "/" then
    return dir .. name
  end
  return dir .. "/" .. name
end

local function exists(path)
  return uv.fs_lstat(path) ~= nil
end

--- Return the final component of a path, ignoring trailing slashes.
---@param path string Filesystem path
---@return string basename
function M.basename(path)
  path = path:gsub("/+$", "")
  return path:match("([^/]+)$") or path
end

local function split_name(name)
  local base, ext = name:match("^(.*)(%.[^%.]+)$")
  if not base or base == "" then
    return name, ""
  end
  return base, ext
end

local function unique_path(dir, name)
  local candidate = join(dir, name)
  if not exists(candidate) then
    return candidate
  end

  local base, ext = split_name(name)
  local index = 1
  while true do
    candidate = join(dir, ("%s (%d)%s"):format(base, index, ext))
    if not exists(candidate) then
      return candidate
    end
    index = index + 1
  end
end

local function remove_tree(path)
  local stat = uv.fs_lstat(path)
  if not stat then
    return
  end

  if stat.type == "directory" then
    pcall(uv.fs_chmod, path, 493)
    local handle = uv.fs_scandir(path)
    if handle then
      while true do
        local name = uv.fs_scandir_next(handle)
        if not name then
          break
        end
        remove_tree(join(path, name))
      end
    end
    pcall(uv.fs_rmdir, path)
  else
    pcall(uv.fs_unlink, path)
  end
end

local copy_entry

local function copy_directory(src, dest, stat)
  local ok, err = uv.fs_mkdir(dest, 493)
  if not ok then
    return nil, ("Cannot create directory '%s': %s"):format(dest, err or "unknown error")
  end

  local handle, scandir_err = uv.fs_scandir(src)
  if not handle then
    return nil, ("Cannot read directory '%s': %s"):format(src, scandir_err or "unknown error")
  end

  while true do
    local name = uv.fs_scandir_next(handle)
    if not name then
      break
    end

    local child_src = join(src, name)
    local child_dest = join(dest, name)
    local child_stat, stat_err = uv.fs_lstat(child_src)
    if not child_stat then
      return nil, ("Cannot stat '%s': %s"):format(child_src, stat_err or "unknown error")
    end

    local copied, copy_err = copy_entry(child_src, child_dest, child_stat)
    if not copied then
      return nil, copy_err
    end
  end

  if stat.mode then
    pcall(uv.fs_chmod, dest, stat.mode % 4096)
  end
  return true
end

copy_entry = function(src, dest, stat)
  if stat.type == "directory" then
    return copy_directory(src, dest, stat)
  elseif stat.type == "file" then
    local ok, err = uv.fs_copyfile(src, dest)
    if not ok then
      return nil, ("Cannot copy '%s' to '%s': %s"):format(src, dest, err or "unknown error")
    end
    if stat.mode then
      pcall(uv.fs_chmod, dest, stat.mode % 4096)
    end
    return true
  elseif stat.type == "link" then
    local target, read_err = uv.fs_readlink(src)
    if not target then
      return nil, ("Cannot read symlink '%s': %s"):format(src, read_err or "unknown error")
    end
    local ok, err = uv.fs_symlink(target, dest)
    if not ok then
      return nil, ("Cannot create symlink '%s': %s"):format(dest, err or "unknown error")
    end
    return true
  end

  return nil, ("Unsupported file type '%s' for '%s'"):format(tostring(stat.type), src)
end

local function is_inside(path, directory)
  local dir = directory:gsub("/+$", "")
  local candidate = path:gsub("/+$", "")
  return candidate == dir or candidate:sub(1, #dir + 1) == dir .. "/"
end

local function validate_destination(dest_dir)
  local dest_stat = uv.fs_stat(dest_dir)
  if not dest_stat then
    return nil, ("Destination does not exist: '%s'"):format(dest_dir)
  end
  if dest_stat.type ~= "directory" then
    return nil, ("Destination is not a directory: '%s'"):format(dest_dir)
  end
  return true
end

--- Write raw bytes into dest_dir using a conflict-safe filename.
---@param dest_dir string Existing destination directory
---@param filename string Preferred filename, renamed with a counter on conflict
---@param data string Raw bytes to write
---@return string? path Final destination path, or nil on failure
---@return string? err Error message when writing fails
function M.write_into(dest_dir, filename, data)
  if type(filename) ~= "string" or filename == "" then
    return nil, "Cannot write file without a filename"
  end
  if type(data) ~= "string" then
    return nil, "Cannot write file without data"
  end

  local valid, valid_err = validate_destination(dest_dir)
  if not valid then
    return nil, valid_err
  end

  local dest = unique_path(dest_dir, filename)
  local fd, open_err = uv.fs_open(dest, "wx", 420)
  if not fd then
    return nil, ("Cannot create '%s': %s"):format(dest, open_err or "unknown error")
  end

  local offset = 0
  while offset < #data do
    local chunk = offset == 0 and data or data:sub(offset + 1)
    local written, write_err = uv.fs_write(fd, chunk, offset)
    if not written or written <= 0 then
      pcall(uv.fs_close, fd)
      pcall(uv.fs_unlink, dest)
      return nil, ("Cannot write '%s': %s"):format(dest, write_err or "write failed")
    end
    offset = offset + written
  end

  local close_ok, close_err = uv.fs_close(fd)
  if not close_ok then
    pcall(uv.fs_unlink, dest)
    return nil, ("Cannot finish writing '%s': %s"):format(dest, close_err or "unknown error")
  end

  return dest
end

--- Copy a file, directory, or symlink into dest_dir, resolving conflicts safely.
--- Symlinks are recreated without following them. Partial copies are removed on failure.
---@param src string Source path
---@param dest_dir string Existing destination directory
---@return string? path Final destination path, or nil on failure
---@return string? err Error message when copying fails
function M.copy_into(src, dest_dir)
  src = src:gsub("/+$", "")
  if src == "" then
    src = "/"
  end

  if src == "/" then
    return nil, "Refusing to copy the filesystem root"
  end

  local stat, stat_err = uv.fs_lstat(src)
  if not stat then
    return nil, ("Source does not exist: '%s' (%s)"):format(src, stat_err or "unknown error")
  end

  local valid, valid_err = validate_destination(dest_dir)
  if not valid then
    return nil, valid_err
  end

  local name = M.basename(src)
  if name == "" then
    return nil, ("Cannot determine filename for '%s'"):format(src)
  end

  local dest = unique_path(dest_dir, name)
  if stat.type == "directory" and is_inside(dest, src) then
    return nil, ("Cannot copy directory into itself: '%s' -> '%s'"):format(src, dest)
  end

  local ok, copy_err = copy_entry(src, dest, stat)
  if not ok then
    remove_tree(dest)
    return nil, copy_err
  end

  return dest
end

return M
