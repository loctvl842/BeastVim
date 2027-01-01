-- Draws markdown buffers: marks are built from the parse trees (build/) and shown in normal mode
-- only. All mutable state of the lib lives here.

local api = vim.api
local build = require("beast.libs.markdown.build")
local config = require("beast.libs.markdown.config")
local paint = require("beast.libs.markdown.paint")
local queries = require("beast.libs.markdown.queries")
local scroll = require("beast.libs.markdown.scroll")

local ns = api.nvim_create_namespace("beast.libs.markdown")
local log = Log.get("markdown")

local M = {}

---@type Beast.Lib.Meta
M.meta = { name = "markdown", description = "Draw markdown files in normal mode" }

---@class Beast.Markdown.State
---@field dirty boolean the text changed since the marks were built
---@field shown boolean the marks are in the buffer
---@field width? integer wrap width the marks were built for
---@field spots table<integer, Beast.Markdown.Spot[]>

---@type table<integer, Beast.Markdown.State>
local states = {}

---Window options the lib replaced, per window and buffer: they are set once per pair, so a later
---`:set nowrap` stays.
---@type table<integer, table<integer, table<string, any>>>
local applied = {}

-- The leading quote marks and list marker: wrapped rows are indented by their width. A task's box is
-- drawn two columns narrower than it is written, so the match ends that much early (`\ze`).
local LISTPAT = [[^\s*\%(\%(>\s*\)\|\%([-*+]\|\d\+[.)]\)\s\+\)\+\%(\[[ xX]\ze\]\s\)\=]]

local WIN_OPTS = {
	wrap = true,
	linebreak = true,
	breakindent = true,
	breakindentopt = "list:-1",
	conceallevel = 2,
	-- every mode: the raw ones set `conceallevel` to 0 themselves, and until then the cursor's line
	-- must not move, so that its screen row can be read
	concealcursor = "nvic",
}

---@param win integer
---@param name string
local function get_opt(win, name)
	return api.nvim_get_option_value(name, { scope = "local", win = win })
end

---@param mode string
---@return boolean whether the text is shown as written: while typing or selecting
local function is_raw_mode(mode)
	return mode:find("^[iRvVsS\22\19]") ~= nil or mode:sub(1, 2) == "ni"
end

--- Only a file is ever raw: a preview is read-only. (It also looks current to its own FileType
--- autocommand, which runs while the user types in the picker's prompt.)
---@param buf integer
local function is_raw(buf)
	return vim.bo[buf].buftype == "" and buf == api.nvim_get_current_buf() and is_raw_mode(api.nvim_get_mode().mode)
end

--- The narrowest text width among the windows that wrap `buf`; nil when none wraps.
---@param buf integer
---@return integer?
local function wrap_width(buf)
	local width
	for _, win in ipairs(vim.fn.win_findbuf(buf)) do
		if get_opt(win, "wrap") then
			local w = api.nvim_win_get_width(win) - vim.fn.getwininfo(win)[1].textoff
			width = width and math.min(width, w) or w
		end
	end
	return width
end

---@param buf integer
local function clear(buf)
	api.nvim_buf_clear_namespace(buf, ns, 0, -1)
	states[buf].shown = false
	states[buf].spots = {}
end

---Show the lines above line 1 (the top border of a table): Neovim scrolls them out by default.
---@param win integer
local function show_top(win)
	-- stylua: ignore
	if not api.nvim_win_is_valid(win) then return end
	local buf = api.nvim_win_get_buf(win)
	local above = 0
	for _, mark in ipairs(api.nvim_buf_get_extmarks(buf, ns, { 0, 0 }, { 0, -1 }, { details = true })) do
		local details = mark[4]
		above = above + (details.virt_lines_above and #details.virt_lines or 0)
	end
	-- stylua: ignore
	if above == 0 then return end
	api.nvim_win_call(win, function()
		if vim.fn.winsaveview().topline == 1 then
			vim.fn.winrestview({ topfill = above })
		end
	end)
end

---Tell whoever shows a copy of the text (the sticky context header) that the marks changed.
---Scheduled: marks are also built during a redraw, where autocommands must not run.
---@param buf integer
local function announce(buf)
	vim.schedule(function()
		if api.nvim_buf_is_valid(buf) then
			api.nvim_exec_autocmds("User", { pattern = "BeastMarkdownDrawn", data = { buf = buf } })
		end
	end)
end

---@param buf integer
---@param width? integer
local function render(buf, width)
	local state = states[buf]
	clear(buf)
	state.dirty, state.width, state.shown = false, width, true
	announce(buf)
	local ok, marks, spots = pcall(build, buf, { width = width })
	if not ok then
		-- once per change: `dirty` is only set again by the next one
		log.error("build failed", { buf = buf, err = marks })
		return
	end
	state.spots = spots
	for _, mark in ipairs(marks) do
		mark[3].strict = false
		api.nvim_buf_set_extmark(buf, ns, mark[1], mark[2], mark[3])
	end
	-- a table that starts on line 1: its top border is scrolled into view after the redraw
	if marks[1] then
		for _, win in ipairs(vim.fn.win_findbuf(buf)) do
			vim.schedule(function()
				show_top(win)
			end)
		end
	end
end

---@param buf integer
---@return boolean stale the marks do not match the text or the windows
local function is_stale(buf)
	local state = states[buf]
	return state.dirty or not state.shown or state.width ~= wrap_width(buf)
end

---Bring the marks and `conceallevel` of `buf` in line with the current mode.
---@param buf integer
local function sync(buf)
	local raw = is_raw(buf)
	if raw then
		if states[buf].shown then
			clear(buf)
			announce(buf)
		end
	elseif is_stale(buf) then
		render(buf, wrap_width(buf))
	end
	for _, win in ipairs(vim.fn.win_findbuf(buf)) do
		if applied[win] and applied[win][buf] then
			api.nvim_set_option_value("conceallevel", raw and 0 or WIN_OPTS.conceallevel, { scope = "local", win = win })
			if not raw then
				show_top(win)
			end
		end
	end
end

---@param win integer
---@return integer row the screen row of the cursor, 0 when it is not on screen
local function cursor_row(win)
	local cursor = api.nvim_win_get_cursor(win)
	return vim.fn.screenpos(win, cursor[1], cursor[2] + 1).row
end

---Run `change`, then scroll so the cursor is on the same screen row as before.
---@param change fun()
local function keep_row(change)
	local win = api.nvim_get_current_win()
	local before = cursor_row(win)
	change()
	-- stylua: ignore
	if before == 0 or cursor_row(win) == before then return end

	local info = vim.fn.getwininfo(win)[1]
	local lnum = api.nvim_win_get_cursor(win)[1]
	---Virtual rows drawn above line `l` (table borders).
	local function fill(l)
		return api.nvim_win_text_height(win, { start_row = l - 1, end_row = l - 1 }).fill
	end
	-- rows of the cursor's line above the cursor, when it wraps
	local upto = api.nvim_win_text_height(win, { start_row = lnum - 1, end_row = lnum - 1, end_vcol = vim.fn.virtcol(".") })
	local within = math.max(0, upto.all - upto.fill - 1)
	-- screen rows the window has to show above the line
	local want = math.max(0, before - info.winrow - info.winbar - within)
	---Rows from the first of line `top`, its filler included, to the text of the cursor's line.
	local function rows_from(top)
		local above = top < lnum and api.nvim_win_text_height(win, { start_row = top - 1, end_row = lnum - 2 }).all or 0
		return above + fill(lnum)
	end
	local top = lnum
	while top > 1 and rows_from(top) < want do
		top = top - 1
	end
	-- too far by some rows: scroll into the filler of the top line, or else drop that line
	local excess = math.max(0, rows_from(top) - want)
	local topfill = fill(top) - excess
	if topfill < 0 then
		top, topfill = math.min(top + 1, lnum), 0
	end
	vim.fn.winrestview({ topline = top, topfill = topfill })
end

---Drop what was remembered for `buf`: its number can come back.
---@param buf integer
local function forget(buf)
	for _, buffers in pairs(applied) do
		buffers[buf] = nil
	end
end

---@param win integer
local function apply_window(win)
	local buf = api.nvim_win_get_buf(win)
	-- stylua: ignore
	if not states[buf] or (applied[win] and applied[win][buf]) then return end
	-- A window split from, or later showing, a buffer that is drawn elsewhere starts with the
	-- lib's values: what to put back, and the wrap choice, come from a window that has them.
	local wrap, saved = WIN_OPTS.wrap, nil
	for other, buffers in pairs(applied) do
		if buffers[buf] then
			saved = buffers[buf]
			if api.nvim_win_is_valid(other) and api.nvim_win_get_buf(other) == buf then
				wrap = get_opt(other, "wrap")
			end
		end
	end
	-- `wrap` and `conceallevel` change while a buffer is drawn: the others tell whether this window
	-- got its options from a drawn one
	local inherited = saved ~= nil
	for name, value in pairs(WIN_OPTS) do
		inherited = inherited and (name == "wrap" or name == "conceallevel" or get_opt(win, name) == value)
	end
	local originals = {}
	for name, value in pairs(WIN_OPTS) do
		originals[name] = get_opt(win, name)
		if name == "wrap" then
			value = wrap
		end
		api.nvim_set_option_value(name, value, { scope = "local", win = win })
	end
	applied[win] = applied[win] or {}
	applied[win][buf] = inherited and saved or originals
end

---@param buf integer
local function detach(buf)
	local state = states[buf]
	-- stylua: ignore
	if not state then return end
	for win, buffers in pairs(applied) do
		if buffers[buf] and api.nvim_win_is_valid(win) and api.nvim_win_get_buf(win) == buf then
			for name, value in pairs(buffers[buf]) do
				api.nvim_set_option_value(name, value, { scope = "local", win = win })
			end
		end
	end
	forget(buf)
	if api.nvim_buf_is_valid(buf) then
		clear(buf)
		vim.b[buf].beast_markdown = nil
		-- unless the new filetype has set its own; what was saved is the markdown ftplugin's
		if vim.bo[buf].formatlistpat == LISTPAT then
			vim.bo[buf].formatlistpat = vim.go.formatlistpat
		end
	end
	states[buf] = nil
end

---Only files, and scratch buffers that ask for it: hover floats and popups stay as they are.
---@param buf integer
local function is_drawable(buf)
	if vim.bo[buf].filetype ~= "markdown" then
		return false
	end
	if vim.bo[buf].buftype ~= "" and not vim.b[buf].beast_markdown_allow then
		return false
	end
	return not require("beast.libs.bigfile").disabled(buf, "markdown")
end

---@param buf integer
local function attach(buf)
	-- stylua: ignore
	if states[buf] or not api.nvim_buf_is_loaded(buf) or not is_drawable(buf) then return end
	local state = { dirty = true, shown = false, spots = {} }
	states[buf] = state
	vim.b[buf].beast_markdown = true
	vim.bo[buf].formatlistpat = LISTPAT
	-- a highlighter that already ran has put conceal in the buffer
	if vim.treesitter.highlighter.active[buf] then
		vim.treesitter.stop(buf)
		vim.treesitter.start(buf, "markdown")
	end
	local function changed()
		if states[buf] ~= state then
			return true -- detach
		end
		state.dirty = true
	end
	api.nvim_buf_attach(buf, false, {
		on_lines = changed,
		on_reload = changed,
		on_detach = function()
			if states[buf] == state then
				states[buf] = nil
				forget(buf)
			end
		end,
	})
	for _, win in ipairs(vim.fn.win_findbuf(buf)) do
		apply_window(win)
	end
	sync(buf)
	for _, win in ipairs(vim.fn.win_findbuf(buf)) do
		scroll.remember(win)
	end
end

---Rebuild, before a redraw, whatever changed in a buffer that is on screen. This is how edits,
---resizes, splits and `:set nowrap` are picked up, in the same frame.
local function on_start()
	for buf in pairs(states) do
		if not is_raw(buf) and #vim.fn.win_findbuf(buf) > 0 and is_stale(buf) then
			render(buf, wrap_width(buf))
		end
	end
end

local function ensure_autocmds()
	local group = api.nvim_create_augroup("beast.libs.markdown", { clear = true })
	api.nvim_create_autocmd("FileType", {
		group = group,
		callback = function(ev)
			if ev.match == "markdown" then
				attach(ev.buf)
			else
				detach(ev.buf)
			end
		end,
	})
	api.nvim_create_autocmd({ "BufWinEnter", "WinEnter", "BufEnter" }, {
		group = group,
		callback = function()
			apply_window(api.nvim_get_current_win())
			-- leaving a window while typing draws the buffer left behind
			for buf in pairs(states) do
				if #vim.fn.win_findbuf(buf) > 0 then
					sync(buf)
				end
			end
		end,
	})
	api.nvim_create_autocmd("ModeChanged", {
		group = group,
		callback = function()
			local buf = api.nvim_get_current_buf()
			-- stylua: ignore
			if not states[buf] or states[buf].shown ~= is_raw(buf) then return end
			keep_row(function()
				sync(buf)
			end)
		end,
	})
	api.nvim_create_autocmd("CursorMoved", {
		group = group,
		callback = function()
			local buf = api.nvim_get_current_buf()
			if states[buf] and states[buf].shown then
				scroll.follow(api.nvim_get_current_win(), ns)
			end
		end,
	})
	-- the cursor may have come to rest on a tall row while the view was being animated
	api.nvim_create_autocmd("User", {
		group = group,
		pattern = "BeastScrollStopped",
		callback = function(ev)
			local win = ev.data.win
			local state = api.nvim_win_is_valid(win) and states[api.nvim_win_get_buf(win)]
			if state and state.shown then
				scroll.follow(win, ns, true)
			end
		end,
	})
	api.nvim_create_autocmd("WinScrolled", {
		group = group,
		callback = function()
			for win, change in pairs(vim.v.event) do
				-- only on the way up: from line 1 the user may scroll the border away
				if win ~= "all" and change.topline < 0 then
					show_top(tonumber(win) --[[@as integer]])
				end
			end
		end,
	})
	api.nvim_create_autocmd("WinClosed", {
		group = group,
		callback = function(ev)
			applied[tonumber(ev.match)] = nil
			scroll.forget(tonumber(ev.match) --[[@as integer]])
		end,
	})
end

---@param opts? Beast.Markdown.Config
function M.setup(opts)
	config.setup(opts)
	require("beast").apply_highlights("beast.libs.markdown.highlights")
	queries.setup()
	ensure_autocmds()
	api.nvim_set_decoration_provider(ns, {
		on_start = on_start,
		on_win = function(_, _, buf)
			return states[buf] ~= nil and next(states[buf].spots) ~= nil
		end,
		on_range = function(_, win, buf, first, _, last, last_col)
			paint(ns, win, buf, states[buf].spots, first, last_col == 0 and last - 1 or last)
		end,
	})
	-- the FileType that loaded the lib may have been for an already open buffer
	for _, buf in ipairs(api.nvim_list_bufs()) do
		attach(buf)
	end
end

return M
