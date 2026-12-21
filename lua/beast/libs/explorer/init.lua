local Tree = require("beast.libs.explorer.tree")
local autocmds = require("beast.libs.explorer.autocmds")
local clipboard = require("beast.libs.explorer.clipboard")
local config = require("beast.libs.explorer.config")
local diagnostics = require("beast.libs.explorer.diagnostics")
local git = require("beast.libs.explorer.git")
local keymaps = require("beast.libs.explorer.keymaps")
local mode = require("beast.libs.explorer.mode")
local state = require("beast.libs.explorer.state")
local sticky = require("beast.libs.explorer.sticky")
local ui = require("beast.libs.explorer.ui")
local watch = require("beast.libs.explorer.watch")

local log = Log.get("explorer")

local M = setmetatable({}, {
	__call = function(self, cwd)
		return self.toggle(cwd)
	end,
})

---@type Beast.Lib.Meta
M.meta = { name = "explorer", description = "File tree explorer" }

---@param dir? string
local function ensure_explorer(dir)
	dir = dir and vim.fn.fnamemodify(dir, ":p"):gsub("/$", "") or Util.root()
	if not state.tree or state.tree.root.path ~= dir then
		-- Re-rooting abandons the old tree's expanded-directory watchers;
		-- stop them explicitly or they leak (fs_event handles pile up).
		mode.leave()
		watch.stop_all()
		state.tree = Tree(dir)
	end
	if not state.view or not state.view:is_valid() then
		state.view = ui.create()
		keymaps.mount()
		autocmds.mount()
		sticky.mount()
	end
	watch.start_git()
end

--- Calls `on_done()` after the render (after the async git fetch when enabled).
---@param dir? string
---@param opts? { restore?: boolean } restore: skip re-rooting to the current
---  buffer's directory - used by session restore, where `dir` must win exactly
---  regardless of which file happens to be current after sourcing the session.
function M.open(dir, opts)
	opts = opts or {}
	-- This is to go back to the previous window after selecting a file
	state.source_win = View.win.find_normal()
	if state.view and state.view:is_valid() and state.tree.root.path == dir then
		pcall(vim.api.nvim_set_current_win, state.view.win)
		return
	end

	local was_open = state.view and state.view:is_valid()
	local src_buf = vim.api.nvim_get_current_buf()

	-- Must read the current buffer's name BEFORE ensure_explorer(dir): on a
	-- first open, ensure_explorer creates the split via ui.create(), which
	-- runs `vsplit` and makes the new explorer window current. Reading the
	-- buffer name after that would return the explorer's own (empty) buffer
	-- instead of the file the user was editing, breaking auto-focus below.
	local file = not opts.restore and vim.api.nvim_buf_get_name(0) or ""
	local file_norm = (file ~= "") and vim.fn.fnamemodify(file, ":p"):gsub("/$", "") or ""
	local has_file = file_norm ~= "" and vim.fn.filereadable(file_norm) == 1

	ensure_explorer(dir)
	if has_file then
		local root_path = state.tree.root.path
		local file_dir = vim.fn.fnamemodify(file_norm, ":h")
		-- Re-root the tree when the current file lives outside the tree root
		if file_norm ~= root_path and file_norm:sub(1, #root_path + 1) ~= root_path .. "/" then
			if vim.fn.isdirectory(file_dir) == 1 then
				ensure_explorer(file_dir)
				log.info("re-rooted", { path = state.tree.root.path, buf = src_buf, why = "file outside root" })
			else
				has_file = false
			end
		end
		state.tree:open(file_norm)
	end

  -- stylua: ignore
  local on_done = has_file and function() ui.focus_path(file_norm) end or nil
	-- Seed the render cache from whatever's on the shared clipboard, so a
	-- freshly opened explorer reflects a copy/cut made in another session
	-- (or before Neovim was last quit) from its very first paint.
	state.clipboard = clipboard.read()
	ui.render(on_done)
	-- Force full git refresh on open so badges always appear.
	-- Without this, a stale cache from a previous close→reopen cycle
	-- would skip apply/propagate and leave new tree nodes badge-less.
	git.invalidate_cache()
	git.refresh(function()
		ui.flush()
		sticky.refresh()
	end)
	-- Initial diagnostic scan: stamp severities from any already-loaded buffers.
	diagnostics.refresh()
	ui.flush()
	if not was_open then
		log.info("opened", { path = state.tree.root.path })
	end
end

function M.close()
	local was_open = state.view and state.view:is_valid()
	git.stop()
	diagnostics.stop()
	watch.stop_all()
	sticky.close()
	ui.close()
	pcall(vim.api.nvim_set_current_win, state.source_win)
	if was_open then
		log.info("closed")
	end
end

---@param cwd? string  used only when there is no current file on first open
function M.toggle(cwd)
	if state.view and state.view:is_valid() then
		M.close()
		return
	end

	cwd = cwd and vim.fn.fnamemodify(cwd, ":p"):gsub("/$", "") or Util.root()
	M.open(cwd)
end

function M.setup(opts)
	require("beast").apply_highlights("beast.libs.explorer.highlights")
	config.setup(opts)
end

return M
