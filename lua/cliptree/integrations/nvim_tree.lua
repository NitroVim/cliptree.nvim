--- nvim-tree adapter for reading selected paths, resolving the paste target, and reloading.
local uv = vim.uv or vim.loop

local M = {}

local function get_api()
  local ok, api = pcall(require, "nvim-tree.api")
  if not ok then
    return nil
  end
  return api
end

local function node_path(node)
  if not node then
    return nil
  end
  local path = node.absolute_path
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

local function visual_nodes()
  local core_ok, core = pcall(require, "nvim-tree.core")
  if not core_ok then
    return nil
  end

  local explorer_ok, explorer = pcall(core.get_explorer)
  if not explorer_ok or not explorer then
    return nil
  end

  local start_line = math.min(vim.fn.line("v"), vim.fn.line("."))
  local end_line = math.max(vim.fn.line("v"), vim.fn.line("."))
  local nodes_ok, nodes = pcall(explorer.get_nodes_in_range, explorer, start_line, end_line)
  if not nodes_ok then
    return nil
  end
  return nodes
end

--- Return nodes in the visual range or the node under the cursor.
---@param visual boolean True when invoked from visual mode
---@return string[]? paths Selected paths, or nil on error
---@return string? err Error message when no paths are found
function M.get_sources(visual)
  local api = get_api()
  if not api then
    return nil, "nvim-tree is not available"
  end

  local paths, seen = {}, {}

  if visual then
    for _, node in ipairs(visual_nodes() or {}) do
      add_node(paths, seen, node)
    end
  else
    local ok, node = pcall(api.tree.get_node_under_cursor)
    if ok then
      add_node(paths, seen, node)
    end
  end

  if #paths == 0 then
    return nil, "No file selected in nvim-tree"
  end
  return paths
end

--- Return the directory under the cursor, or the parent of the current file.
---@return string? path Destination directory, or nil on error
---@return string? err Error message when no destination is available
function M.get_destination()
  local api = get_api()
  if not api then
    return nil, "nvim-tree is not available"
  end

  local ok, node = pcall(api.tree.get_node_under_cursor)
  local path = ok and node_path(node) or nil
  if not path then
    return nil, "No directory selected in nvim-tree"
  end

  local stat = uv.fs_stat(path)
  if stat and stat.type == "directory" then
    return path
  end
  return vim.fn.fnamemodify(path, ":h")
end

--- Reload the nvim-tree view after a successful paste.
function M.refresh()
  local api = get_api()
  if api then
    pcall(api.tree.reload)
  end
end

return M
