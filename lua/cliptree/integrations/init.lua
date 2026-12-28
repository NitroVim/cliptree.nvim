--- Explorer-agnostic mapping setup and dispatch for Neo-tree and nvim-tree.
local actions = require("cliptree.actions")
local config = require("cliptree.config")

local M = {}

local explorers = {
  neo_tree = require("cliptree.integrations.neo_tree"),
  nvim_tree = require("cliptree.integrations.nvim_tree"),
}

local function is_visual_mode()
  local mode = vim.api.nvim_get_mode().mode
  return mode == "v" or mode == "V" or mode == "\22" or mode == "s" or mode == "S" or mode == "\19"
end

local function exit_visual_mode()
  local esc = vim.api.nvim_replace_termcodes("<Esc>", true, false, true)
  vim.api.nvim_feedkeys(esc, "nx", false)
end

local function copy_from(kind)
  local explorer = explorers[kind]
  local visual = is_visual_mode()
  local paths, err = explorer.get_sources(visual)
  if visual then
    exit_visual_mode()
  end

  if not paths then
    actions.notify(err or "No file selected", vim.log.levels.ERROR)
    return
  end
  actions.copy(paths)
end

local function paste_into(kind)
  local explorer = explorers[kind]
  local destination, err = explorer.get_destination()
  if not destination then
    actions.notify(err or "No directory selected", vim.log.levels.ERROR)
    return
  end

  if actions.paste(destination) then
    explorer.refresh()
  end
end

local function apply_mappings(bufnr, kind)
  local opts = config.get()
  local mappings = opts.mappings or {}
  local mapping_opts = { buffer = bufnr, noremap = true, silent = true, nowait = true }

  if mappings.copy then
    vim.keymap.set(
      { "n", "x" },
      mappings.copy,
      function()
        copy_from(kind)
      end,
      vim.tbl_extend("force", mapping_opts, {
        desc = "ClipTree: Copy files to system clipboard",
      })
    )
  end

  if mappings.paste then
    vim.keymap.set(
      "n",
      mappings.paste,
      function()
        paste_into(kind)
      end,
      vim.tbl_extend("force", mapping_opts, {
        desc = "ClipTree: Paste files from system clipboard",
      })
    )
  end
end

local function schedule_mappings(bufnr, kind)
  -- Explorers install their own buffer mappings after FileType fires,
  -- so apply ours on the next event loop turn to override them.
  vim.schedule(function()
    if vim.api.nvim_buf_is_valid(bufnr) then
      apply_mappings(bufnr, kind)
    end
  end)
end

local function kind_for_filetype(filetype)
  if filetype == "neo-tree" then
    return "neo_tree"
  elseif filetype == "NvimTree" then
    return "nvim_tree"
  end
  return nil
end

local function attach_if_enabled(bufnr, kind)
  local opts = config.get()
  local explorer_opts = opts[kind]
  if explorer_opts and explorer_opts.enabled ~= false then
    schedule_mappings(bufnr, kind)
  end
end

--- Install FileType autocmds and attach mappings to already-open explorer buffers.
function M.setup()
  local group = vim.api.nvim_create_augroup("ClipTreeExplorerMappings", { clear = true })

  vim.api.nvim_create_autocmd("FileType", {
    group = group,
    pattern = { "neo-tree", "NvimTree" },
    callback = function(args)
      local kind = kind_for_filetype(vim.bo[args.buf].filetype)
      if kind then
        attach_if_enabled(args.buf, kind)
      end
    end,
  })

  for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_valid(bufnr) then
      local kind = kind_for_filetype(vim.bo[bufnr].filetype)
      if kind then
        attach_if_enabled(bufnr, kind)
      end
    end
  end
end

return M
