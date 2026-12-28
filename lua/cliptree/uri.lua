--- Helpers for encoding and parsing file clipboard URI lists.
local M = {}

local function percent_encode(path)
  return (
    path:gsub("([^A-Za-z0-9%-%._~/])", function(char)
      return string.format("%%%02X", string.byte(char))
    end)
  )
end

local function percent_decode(value)
  local decoded = value:gsub("%%(%x%x)", function(hex)
    return string.char(tonumber(hex, 16))
  end)

  if decoded:find("\0", 1, true) then
    return nil
  end

  return decoded
end

local function iter_lines(text)
  local lines = {}
  text = text:gsub("\r\n", "\n")
  for line in (text .. "\n"):gmatch("(.-)\n") do
    lines[#lines + 1] = line:gsub("\r$", "")
  end
  return lines
end

--- Encode an absolute filesystem path as a percent-encoded `file://` URI.
--- Unreserved characters and `/` are kept readable.
---@param path string Absolute filesystem path
---@return string uri
function M.encode_path(path)
  return "file://" .. percent_encode(path)
end

--- Decode one `file://` URI line into an absolute local path.
--- Comments, remote authorities, and malformed URI lines are ignored.
---@param line string Clipboard line to decode
---@return string? path Absolute path, or nil when the line is not a local file URI
function M.decode(line)
  if type(line) ~= "string" then
    return nil
  end

  line = line:match("^%s*(.-)%s*$")
  if line == "" or line:sub(1, 1) == "#" then
    return nil
  end

  if line:sub(1, 7):lower() ~= "file://" then
    return nil
  end

  local rest = line:sub(8)
  local authority, raw_path

  if rest:sub(1, 1) == "/" then
    authority = ""
    raw_path = rest
  else
    local slash = rest:find("/", 1, true)
    if not slash then
      return nil
    end
    authority = rest:sub(1, slash - 1)
    raw_path = rest:sub(slash)
  end

  if authority ~= "" and authority:lower() ~= "localhost" then
    return nil
  end

  raw_path = raw_path:gsub("[?#].*$", "")
  local path = percent_decode(raw_path)
  if not path or path == "" or path:sub(1, 1) ~= "/" then
    return nil
  end

  return path
end

--- Parse a `text/uri-list` or GNOME copied-files payload.
--- Duplicate paths are removed; GNOME action lines (`copy`/`cut`) are skipped as non-URIs.
---@param text string Clipboard payload
---@return string[] paths Unique absolute paths in clipboard order
function M.parse_list(text)
  local paths, seen = {}, {}

  for _, line in ipairs(iter_lines(text or "")) do
    local path = M.decode(line)
    if path and not seen[path] then
      seen[path] = true
      paths[#paths + 1] = path
    end
  end

  return paths
end

--- Parse a plain-text clipboard payload containing absolute paths or `file://` URIs.
--- Surrounding whitespace and matching quotes are stripped; duplicates are removed.
---@param text string Clipboard payload
---@return string[] paths Unique absolute paths in clipboard order
function M.parse_plain(text)
  local paths, seen = {}, {}

  for _, line in ipairs(iter_lines(text or "")) do
    local value = line:match("^%s*(.-)%s*$")
    if value ~= "" then
      local quoted = value:match('^"(.*)"$') or value:match("^'(.*)'$")
      if quoted then
        value = quoted
      end

      local path = value:sub(1, 7):lower() == "file://" and M.decode(value)
        or (value:sub(1, 1) == "/" and not value:find("\0", 1, true) and value)
        or nil

      if path and not seen[path] then
        seen[path] = true
        paths[#paths + 1] = path
      end
    end
  end

  return paths
end

return M
