local buffer_list = require("beast.libs.tabline.sections.buffer_list")
local buffers_mod = require("beast.libs.tabline.buffers")
local config = require("beast.libs.tabline.config")
local context = require("beast.libs.tabline.context")
local icons_mod = require("beast.libs.tabline.icons")
local offset = require("beast.libs.tabline.sections.offset")
local pid_section = require("beast.libs.tabline.sections.pid")
local tabpages = require("beast.libs.tabline.sections.tabpages")
local toggle_button = require("beast.libs.tabline.sections.toggle_button")
local visibility_section = require("beast.libs.tabline.sections.visibility")

local M = {}

---@type Beast.Lib.Meta
M.meta = { name = "tabline", description = "Tabline with buffer list and tabpages" }

---@class Beast.Tabline.State
---@field last_active_bufnr? integer
---@field augroup? integer
---@field last_diag_by_buf? table<integer, Beast.Tabline.DiagSummary>
---@field last_diag_key? string Listed buffers `last_diag_by_buf` was counted for
---@field diag_dirty boolean Diagnostics changed since `last_diag_by_buf` was counted
---@field last_visible_buffers? integer[]
---@field last_left_hidden? integer
---@field last_right_hidden? integer
---@field dirty boolean
---@field redraw_pending boolean A scheduled `redrawtabline` is already queued
---@field cached_output? string
---@field cached_columns? integer
---@field icon_generation integer

---@type Beast.Tabline.State
local state = {
	last_active_bufnr = nil,
	augroup = nil,
	last_diag_by_buf = nil,
	last_diag_key = nil,
	diag_dirty = true,
	last_visible_buffers = {},
	last_left_hidden = 0,
	last_right_hidden = 0,
	dirty = true,
	redraw_pending = false,
	cached_output = nil,
	cached_columns = nil,
	icon_generation = 0,
}

--- Mark tabline as dirty so the next render() call rebuilds.
local function invalidate()
	state.dirty = true
end

--- Mark the tabline dirty and ask for one redraw. Every event of the same tick shares the
--- single scheduled `redrawtabline` (a `:bnext` fires several events, a burst of diagnostics
--- many more, and each separate request costs a command parse plus a forced redraw).
local function request_redraw()
	state.dirty = true
	if state.redraw_pending then
		return
	end
	state.redraw_pending = true
	vim.schedule(function()
		state.redraw_pending = false
		vim.cmd("redrawtabline")
	end)
end

--- Idempotent autocmd registration.
local function ensure_autocmds()
	-- stylua: ignore
	if state.augroup then return end

	state.augroup = vim.api.nvim_create_augroup("BeastTabline", { clear = true })

	-- Track last non-sidebar buffer as the logical active tab
	vim.api.nvim_create_autocmd("BufEnter", {
		group = state.augroup,
		callback = function(args)
			local bufnr = args.buf
			if vim.api.nvim_buf_is_valid(bufnr) and vim.bo[bufnr].buflisted and not buffers_mod.is_sidebar_buf(bufnr) then
				state.last_active_bufnr = bufnr
			end
			buffers_mod.remember_file(bufnr)
			invalidate()
		end,
	})

	-- Keep file identity fresh for external-rename detection
	vim.api.nvim_create_autocmd({ "BufReadPost", "BufWritePost", "BufFilePost" }, {
		group = state.augroup,
		callback = function(args)
			buffers_mod.remember_file(args.buf)
		end,
	})

	-- Events that change what the bar shows. The callbacks ignore the autocmd args so that
	-- `request_redraw` is never called with an event table.
	local function on_change()
		request_redraw()
	end

	vim.api.nvim_create_autocmd("DiagnosticChanged", {
		group = state.augroup,
		callback = function()
			state.diag_dirty = true
			request_redraw()
		end,
	})

	-- The icon colors depend on 'background': drop the cached icons, then rebuild.
	vim.api.nvim_create_autocmd("OptionSet", {
		group = state.augroup,
		pattern = "background",
		callback = function()
			context.clear_icon_cache()
			request_redraw()
		end,
	})

	-- Layout-changing events (ColorScheme invalidates so icon highlights rebuild with new palette)
	vim.api.nvim_create_autocmd({
		"BufWinEnter",
		"BufWinLeave",
		"WinResized",
		"WinClosed",
		"BufAdd",
		"BufDelete",
		"BufFilePost",
		"VimResized",
		"TabEnter",
		"TabMoved",
		"ColorScheme",
	}, {
		group = state.augroup,
		callback = on_change,
	})
	Util.modified.on_change(state.augroup, on_change)

	-- Redraw the visibility toggle buttons on change, whether toggled from
	-- here, Explorer, Finder, or the global keymaps — single refresh path
	-- regardless of trigger source.
	vim.api.nvim_create_autocmd("User", {
		group = state.augroup,
		pattern = "BeastVisibilityChanged",
		callback = on_change,
	})

	-- Sync buffers after external delete/rename (rewire rename, drop true deletes)
	local function sync_buffers()
		if buffers_mod.cleanup_stale() then
			request_redraw()
		end
	end
	vim.api.nvim_create_autocmd({ "FocusGained", "ShellCmdPost" }, {
		group = state.augroup,
		callback = sync_buffers,
	})

	-- 0.13 watches 'autoread' files, so an outside delete or rename reaches us here at once instead
	-- of at the next FocusGained. A FileChangedShell handler replaces Neovim's own warning and
	-- prompt, so hand every case back with "ask" (the default) unless another handler chose. Buffers cannot be deleted inside
	-- the event, and git checkouts delete many files at once: one scheduled sync serves them all.
	local sync_pending = false
	vim.api.nvim_create_autocmd("FileChangedShell", {
		group = state.augroup,
		callback = function()
			-- keep a choice another handler already made ("reload", "edit")
			if vim.v.fcs_choice == "" then
				vim.v.fcs_choice = "ask"
			end
			if vim.v.fcs_reason ~= "deleted" or sync_pending then
				return
			end
			sync_pending = true
			vim.schedule(function()
				sync_pending = false
				sync_buffers()
			end)
		end,
	})
end

--- Render the tabline. Called by Neovim via %!v:lua.require'beast.libs.tabline'.render()
---@return string
function M.render()
	-- Detect icon cache clear (ColorScheme reload) that happened after our last render
	if icons_mod._generation ~= state.icon_generation then
		state.icon_generation = icons_mod._generation
		invalidate()
	end

	-- Fast path: return cached output if nothing changed
	local columns = vim.o.columns
	if state.cached_output and not state.dirty and state.cached_columns == columns then
		return state.cached_output
	end

	local ctx = context.build(state)

	local parts = {}

	-- Offset section (sidebar title)
	parts[#parts + 1] = offset.render(ctx)

	-- Buffer list with truncation
	local buf_list_str, visible, left_hidden, right_hidden = buffer_list.render(ctx)
	parts[#parts + 1] = buf_list_str

	-- Stash truncation info for public API
	state.last_visible_buffers = visible
	state.last_left_hidden = left_hidden
	state.last_right_hidden = right_hidden

	-- Switch to fill highlight before the right-align gap
	parts[#parts + 1] = "%#BeastTlFill#"

	-- Right-align tabpages
	parts[#parts + 1] = "%="
	parts[#parts + 1] = tabpages.render(ctx)

	-- Visibility toggle buttons (hidden files, gitignored files), then the
	-- day/night toggle button, both far right. Collapse to icon-only when the
	-- buffer list would otherwise overflow (see context.lua's buttons_compact).
	parts[#parts + 1] = visibility_section.render(ctx.buttons_compact)
	parts[#parts + 1] = toggle_button.render(ctx.buttons_compact)

	-- PID badge, far right of everything. Not part of buttons_compact: the PID
	-- is fixed-width metadata rather than a legible icon+label pair, so it
	-- renders the same in both layouts.
	if config.show_pid then
		parts[#parts + 1] = pid_section.render()
	end

	local output = table.concat(parts)

	-- Cache the result
	state.cached_output = output
	state.cached_columns = columns
	state.dirty = false

	return output
end

--- Setup the tabline library. Idempotent — safe to call multiple times.
---@param opts? Beast.Tabline.Config
function M.setup(opts)
	config.setup(opts)
	require("beast").apply_highlights("beast.libs.tabline.highlights")

	-- Register click handlers (overwriting is safe on re-setup)
	function _G.beast_tabline_buffer_click(bufnr, _, button, _)
		if button == "m" then
			vim.schedule(function()
				pcall(View.buf.delete, { buf = bufnr })
			end)
		elseif button == "l" then
			-- Sidebars (explorer, etc.) are winfixbuf; switch buffers in a normal window
			local win = View.win.find_normal()
			if win then
				vim.api.nvim_set_current_win(win)
			end
			vim.api.nvim_set_current_buf(bufnr)
		end
	end

	function _G.beast_tabline_close_click(bufnr, _, button, _)
		if button == "l" then
			vim.schedule(function()
				pcall(View.buf.delete, { buf = bufnr })
			end)
		end
	end

	function _G.beast_tabline_toggle_bg(_, _, button, _)
		if button == "l" then
			vim.o.background = vim.o.background == "dark" and "light" or "dark"
			local current_colorscheme = vim.g.colors_name or "default"
			vim.cmd.colorscheme(current_colorscheme)
		end
	end

	function _G.beast_tabline_toggle_hidden(_, _, button, _)
		if button == "l" then
			require("beast.visibility").toggle_hidden()
		end
	end

	function _G.beast_tabline_toggle_gitignored(_, _, button, _)
		if button == "l" then
			require("beast.visibility").toggle_gitignored()
		end
	end

	ensure_autocmds()

	-- Seed last_active_bufnr so sidebar-aware logic works on first open
	local cur = vim.api.nvim_get_current_buf()
	if vim.bo[cur].buflisted and not buffers_mod.is_sidebar_buf(cur) then
		state.last_active_bufnr = cur
	end
	for _, bufnr in ipairs(buffers_mod.list()) do
		buffers_mod.remember_file(bufnr)
	end

	vim.o.showtabline = 2
	vim.o.tabline = "%!v:lua.require'beast.libs.tabline'.render()"
end

-- =============================================================================
-- Public API helpers (for keymap integration)
-- =============================================================================

--- Switch to the n-th listed buffer.
---@param num integer 1-based index
function M.goto_buffer(num)
	local listed = buffers_mod.list()
	if num <= #listed then
		vim.api.nvim_set_current_buf(listed[num])
	end
end

--- Cycle to the next buffer.
function M.cycle_next()
	vim.cmd("bnext")
end

--- Cycle to the previous buffer.
function M.cycle_prev()
	vim.cmd("bprevious")
end

--- Move the current buffer one position to the right in the tabline.
function M.move_next()
	local current = vim.api.nvim_get_current_buf()
	local listed = buffers_mod.list()

	for i, bufnr in ipairs(listed) do
		if bufnr == current and i < #listed then
			local next_buf = listed[i + 1]
			listed[i] = next_buf
			listed[i + 1] = current
			for idx, buf in ipairs(listed) do
				vim.api.nvim_buf_set_var(buf, "buffer_order", idx)
			end
			invalidate()
			vim.cmd("redrawtabline")
			return
		end
	end
end

--- Move the current buffer one position to the left in the tabline.
function M.move_prev()
	local current = vim.api.nvim_get_current_buf()
	local listed = buffers_mod.list()

	for i, bufnr in ipairs(listed) do
		if bufnr == current and i > 1 then
			local prev_buf = listed[i - 1]
			listed[i] = prev_buf
			listed[i - 1] = current
			for idx, buf in ipairs(listed) do
				vim.api.nvim_buf_set_var(buf, "buffer_order", idx)
			end
			invalidate()
			vim.cmd("redrawtabline")
			return
		end
	end
end

--- Get the currently visible buffers in the tabline (after truncation).
---@return integer[]
function M.get_visible_buffers()
	return state.last_visible_buffers or {}
end

--- Get the truncation counts from the last render.
---@return integer left_hidden
---@return integer right_hidden
function M.get_truncation_counts()
	return state.last_left_hidden or 0, state.last_right_hidden or 0
end

--- Mark the tabline cache as dirty (for benchmarking and external invalidation).
---@param diagnostics? boolean Also count the diagnostics again, as after a DiagnosticChanged event
function M._invalidate(diagnostics)
	if diagnostics then
		state.diag_dirty = true
	end
	invalidate()
end

return M
