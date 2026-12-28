--- Neo-tree adapter for reading selected paths, resolving the paste target, and refreshing.
local uv = vim.uv or vim.loop

local M = {}

local function get_state()
  local ok, manager = pcall(require, "neo-tree.sources.manager")
  if not ok then
    return nil
  end

  local state_ok, state = pcall(manager.get_state_for_window)
  if not state_ok or not state or not state.tree then
    return nil
  end
  return state
end

local function node_path(node)
  if not node or node.type == "message" then
    return nil
  end
  local path = node.path or node:get_id()
  if type(path) ~= "string" or path == "" then
    return nil
  end
  return path
end

local function add_node(paths, seen, node)
  local path = node_path(node)
  if path and not seen[path] then
    seen[path] = true
    paths[#paths + 1] = path
  end
end

--- Return tagged selections, the visual range, or the node under the cursor.
---@param visual boolean True when invoked from visual mode
---@return string[]? paths Selected paths, or nil on error
---@return string? err Error message when no paths are found
function M.get_sources(visual)
  local state = get_state()
  if not state then
    return nil, "Neo-tree is not open"
  end

  local paths, seen = {}, {}

  for id in pairs(state.selected or {}) do
    add_node(paths, seen, state.tree:get_node(id))
  end

  if visual and state.bufnr == vim.api.nvim_get_current_buf() then
    local start_line = math.min(vim.fn.line("v"), vim.fn.line("."))
    local end_line = math.max(vim.fn.line("v"), vim.fn.line("."))
    for line = start_line, end_line do
      add_node(paths, seen, state.tree:get_node(line))
    end
  else
    add_node(paths, seen, state.tree:get_node())
  end

  if #paths == 0 then
    return nil, "No file selected in Neo-tree"
  end
  return paths
end

--- Return the directory under the cursor, or the parent of the current file.
---@return string? path Destination directory, or nil on error
---@return string? err Error message when no destination is available
function M.get_destination()
  local state = get_state()
  if not state then
    return nil, "Neo-tree is not open"
  end

  local path = node_path(state.tree:get_node())
  if not path then
    return nil, "No directory selected in Neo-tree"
  end

  local stat = uv.fs_stat(path)
  if stat and stat.type == "directory" then
    return path
  end
  return vim.fn.fnamemodify(path, ":h")
end

--- Reload the active Neo-tree source after a successful paste.
function M.refresh()
  local state = get_state()
  if not state then
    return
  end
  local ok, manager = pcall(require, "neo-tree.sources.manager")
  if ok and manager.refresh then
    pcall(manager.refresh, state.name)
  end
end

return M
