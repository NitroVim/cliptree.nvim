--- System clipboard I/O for `text/uri-list` and raw image data.
---
--- Uses `wl-copy`/`wl-paste` on Wayland and `xclip` on X11.
local config = require("cliptree.config")
local uri = require("cliptree.uri")

local M = {}

local function executable(name)
  return vim.fn.executable(name) == 1
end

local function has_wayland_tools()
  return executable("wl-copy") and executable("wl-paste")
end

local function has_x11_tools()
  return executable("xclip")
end

local function is_wayland_session()
  local session = (vim.env.XDG_SESSION_TYPE or ""):lower()
  local display = vim.env.WAYLAND_DISPLAY or ""
  return session == "wayland" or display ~= ""
end

--- Resolve the clipboard backend from configuration, session type, and installed tools.
--- Returns the backend name, or nil and an actionable error message.
local function detect_backend()
  local requested = config.get().backend or "auto"

  if requested == "wayland" then
    if not has_wayland_tools() then
      return nil, "Wayland clipboard backend requires wl-copy and wl-paste (install wl-clipboard)"
    end
    return "wayland"
  end

  if requested == "x11" then
    if not has_x11_tools() then
      return nil, "X11 clipboard backend requires xclip (install xclip)"
    end
    return "x11"
  end

  if is_wayland_session() then
    if has_wayland_tools() then
      return "wayland"
    elseif has_x11_tools() then
      return "x11"
    end
  else
    if has_x11_tools() then
      return "x11"
    elseif has_wayland_tools() then
      return "wayland"
    end
  end

  return nil, "No clipboard backend available: install wl-clipboard (Wayland) or xclip (X11)"
end

local function run_read(cmd, args, text)
  local ok, result = pcall(function()
    return vim.system(vim.list_extend({ cmd }, args), { text = text ~= false }):wait()
  end)

  if not ok then
    return nil, ("Failed to run %s: %s"):format(cmd, tostring(result))
  end

  if result.code ~= 0 then
    local stderr = (result.stderr or ""):gsub("%s+$", "")
    return nil, stderr ~= "" and stderr or ("%s exited with code %d"):format(cmd, result.code)
  end

  return result.stdout or ""
end

local function is_unavailable_error(message)
  local lower = (message or ""):lower()
  return lower:find("not available", 1, true) ~= nil
    or lower:find("nothing is copied", 1, true) ~= nil
    or lower:find("no selection", 1, true) ~= nil
    or lower:find("no suitable type", 1, true) ~= nil
    or lower:find("no data", 1, true) ~= nil
    or lower:find("unknown type", 1, true) ~= nil
end

local function read_wayland()
  local attempts = {
    { type = "text/uri-list", format = "uri" },
    { type = "x-special/gnome-copied-files", format = "uri" },
    { type = "text", format = "plain" },
  }
  local last_error

  for _, attempt in ipairs(attempts) do
    local output, err = run_read("wl-paste", { "--type", attempt.type, "--no-newline" })
    if output then
      local paths = attempt.format == "uri" and uri.parse_list(output) or uri.parse_plain(output)
      if #paths > 0 then
        return paths
      end
    elseif err and not is_unavailable_error(err) then
      last_error = err
    end
  end

  if last_error then
    return nil, "Failed to read Wayland clipboard: " .. last_error
  end
  return {}
end

local function read_x11()
  local attempts = {
    { target = "text/uri-list", format = "uri" },
    { target = "x-special/gnome-copied-files", format = "uri" },
    { target = "UTF8_STRING", format = "plain" },
    { target = "text/plain", format = "plain" },
  }
  local last_error

  for _, attempt in ipairs(attempts) do
    local output, err = run_read("xclip", {
      "-selection",
      "clipboard",
      "-o",
      "-t",
      attempt.target,
    })
    if output then
      local paths = attempt.format == "uri" and uri.parse_list(output) or uri.parse_plain(output)
      if #paths > 0 then
        return paths
      end
    elseif err and not is_unavailable_error(err) then
      last_error = err
    end
  end

  if last_error then
    return nil, "Failed to read X11 clipboard: " .. last_error
  end
  return {}
end

local function read_image_with(backend)
  local attempts = {
    { mime = "image/png", extension = ".png" },
    { mime = "image/jpeg", extension = ".jpg" },
    { mime = "image/webp", extension = ".webp" },
    { mime = "image/gif", extension = ".gif" },
  }
  local last_error

  for _, attempt in ipairs(attempts) do
    local output, err
    if backend == "wayland" then
      output, err = run_read("wl-paste", { "--type", attempt.mime }, false)
    else
      output, err = run_read("xclip", {
        "-selection",
        "clipboard",
        "-o",
        "-t",
        attempt.mime,
      }, false)
    end

    if output and #output > 0 then
      return {
        data = output,
        extension = attempt.extension,
        mime = attempt.mime,
      }
    elseif err and not is_unavailable_error(err) then
      last_error = err
    end
  end

  if last_error then
    local name = backend == "wayland" and "Wayland" or "X11"
    return nil, ("Failed to read %s clipboard image: %s"):format(name, last_error)
  end
  return nil
end

-- Clipboard owners fork and keep inherited pipes open, so write commands must not
-- capture stdout/stderr or vim.system(...):wait() would block indefinitely.
local function write_wayland(payload)
  local ok, result = pcall(function()
    return vim
      .system({ "wl-copy", "--type", "text/uri-list" }, {
        stdin = payload,
        text = true,
        stdout = false,
        stderr = false,
      })
      :wait()
  end)

  if not ok then
    return nil, "Failed to run wl-copy: " .. tostring(result)
  end
  if result.code ~= 0 then
    return nil, "Failed to write Wayland clipboard (is a Wayland compositor running?)"
  end
  return true
end

local function write_x11(payload)
  local ok, result = pcall(function()
    return vim
      .system({ "xclip", "-selection", "clipboard", "-t", "text/uri-list", "-i" }, {
        stdin = payload,
        text = true,
        stdout = false,
        stderr = false,
      })
      :wait()
  end)

  if not ok then
    return nil, "Failed to run xclip: " .. tostring(result)
  end
  if result.code ~= 0 then
    return nil, "Failed to write X11 clipboard (is DISPLAY set and the X server running?)"
  end
  return true
end

--- Read file paths from the system clipboard.
--- Tries `text/uri-list`, GNOME copied-files, and plain-text paths in order.
---@return string[]? paths Absolute paths (possibly empty), or nil on error
---@return string? err Error message when reading fails
function M.read()
  local backend, backend_err = detect_backend()
  if not backend then
    return nil, backend_err
  end

  if backend == "wayland" then
    return read_wayland()
  end
  return read_x11()
end

--- Read raw image data from the system clipboard when no file URIs are available.
---@return table? image `{ data, extension, mime }`, or nil when no image is present
---@return string? err Error message when reading fails
function M.read_image()
  local backend, backend_err = detect_backend()
  if not backend then
    return nil, backend_err
  end
  return read_image_with(backend)
end

--- Write file paths to the system clipboard as a `text/uri-list` payload.
---@param paths string[] Absolute paths to place on the clipboard
---@return boolean? ok True on success, or nil on failure
---@return string? err Error message when writing fails
function M.write(paths)
  if type(paths) ~= "table" or #paths == 0 then
    return nil, "No files to copy"
  end

  local lines = {}
  for _, path in ipairs(paths) do
    lines[#lines + 1] = uri.encode_path(path)
  end
  local payload = table.concat(lines, "\r\n") .. "\r\n"

  local backend, backend_err = detect_backend()
  if not backend then
    return nil, backend_err
  end

  if backend == "wayland" then
    return write_wayland(payload)
  end
  return write_x11(payload)
end

return M
