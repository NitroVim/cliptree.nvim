--- Default ClipTree configuration.
local M = {}

M.defaults = {
  -- Clipboard implementation: "auto" | "wayland" | "x11".
  backend = "auto",
  notify = true,
  mappings = {
    -- Set either mapping to false to leave the explorer's keymap untouched.
    copy = "<C-c>",
    paste = "p",
  },
  neo_tree = {
    enabled = true,
  },
  nvim_tree = {
    enabled = true,
  },
}

local options = vim.deepcopy(M.defaults)

--- Merge user options over defaults and validate the clipboard backend value.
---@param opts table? User overrides
---@return table options Effective configuration
function M.setup(opts)
  options = vim.tbl_deep_extend("force", vim.deepcopy(M.defaults), opts or {})

  if options.backend ~= "auto" and options.backend ~= "wayland" and options.backend ~= "x11" then
    vim.notify(
      ("ClipTree: invalid backend %q (expected 'auto', 'wayland', or 'x11')"):format(
        tostring(options.backend)
      ),
      vim.log.levels.ERROR
    )
    options.backend = "auto"
  end

  return options
end

--- Return the effective configuration.
---@return table options
function M.get()
  return options
end

return M
