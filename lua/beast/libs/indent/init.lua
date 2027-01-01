local config = require("beast.libs.indent.config")
local guide = require("beast.libs.indent.guide")
local scope = require("beast.libs.indent.scope")

local ns = vim.api.nvim_create_namespace("BeastIndent")
local augroup = nil

local M = {}

---@type Beast.Lib.Meta
M.meta = { name = "indent", description = "Indent guides and scope highlighting" }

---Filetypes without guides, as a set (built in `setup` from `config.exclude_filetypes`).
---@type table<string, true>
local excluded_filetypes = {}

---@param buf integer
---@return boolean
local function is_excluded(buf)
	-- stylua: ignore
	if require("beast.libs.bigfile").disabled(buf, "indent") then return true end
	-- drawn markdown has its own bars and blocks (beast.libs.markdown)
	-- stylua: ignore
	if vim.b[buf].beast_markdown then return true end
	return excluded_filetypes[vim.bo[buf].filetype or ""] == true or vim.bo[buf].buftype ~= ""
end

---What `on_win` works out once per window and redraw, for the `on_range` calls that follow.
---@type table<integer, { sw: integer, leftcol: integer, lines: Beast.Indent.Lines }>
local view = {}

---Decoration provider callback - called for each window about to be redrawn. Returning `false`
---skips its `on_range` calls: excluded buffers cost one check per redraw, not one per line.
---@param _ any
---@param win integer
---@param buf integer
---@param top integer 0-indexed
---@param bottom integer 0-indexed
---@return boolean?
local function on_win(_, win, buf, top, bottom)
	if is_excluded(buf) then
		view[win] = nil
		return false
	end

	local sw = vim.bo[buf].shiftwidth
	sw = sw == 0 and vim.bo[buf].tabstop or sw
	if sw <= 0 then
		view[win] = nil
		return false
	end

	-- Read in the window being drawn: `winsaveview()` answers for the current window. The visible text
	-- is fetched once; each range then computes the indent of its own lines.
	view[win] = {
		sw = sw,
		leftcol = vim.api.nvim_win_call(win, function()
			return vim.fn.winsaveview().leftcol
		end),
		lines = guide.lines(buf, top + 1, bottom + 1, sw),
	}
end

---Decoration provider callback - called for each range the screen redraws (a line while typing,
---the lines of a scope that changed, every line after a scroll).
---@param _tick any
---@param win integer
---@param buf integer
---@param begin_row integer 0-indexed
---@param _begin_col integer
---@param end_row integer 0-indexed, exclusive: `(row, 0)` ends the previous line
---@param end_col integer
local function on_range(_tick, win, buf, begin_row, _begin_col, end_row, end_col)
	local v = view[win]
	-- stylua: ignore
	if not v then return end

	local first = begin_row + 1
	local last = end_col == 0 and end_row or end_row + 1
	-- stylua: ignore
	if last < first then return end

	-- Nothing here needs the window except the fold check in `scope.draw`.
	if config.guide.enabled then
		for line = first, last do
			local indent = guide.indent(v.lines, line)
			if indent > 0 then
				guide.draw(buf, ns, line, indent, v.sw, v.leftcol)
			end
		end
	end

	scope.draw(buf, ns, win, first, last, v.leftcol, v.lines)
end

local function ensure_autocmds()
	-- stylua: ignore
	if augroup then return end
	augroup = vim.api.nvim_create_augroup("BeastIndent", { clear = true })

	local function on_move()
		scope.update(is_excluded)
	end

	vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI", "TextChanged", "TextChangedI" }, { group = augroup, callback = on_move })

	vim.api.nvim_create_autocmd("WinClosed", {
		group = augroup,
		callback = function(ev)
			view[tonumber(ev.match)] = nil
			scope.cleanup_win()
		end,
	})
end

---@param opts? Beast.Indent.Config
function M.setup(opts)
	config.setup(opts)
	excluded_filetypes = {}
	for _, ft in ipairs(config.exclude_filetypes) do
		excluded_filetypes[ft] = true
	end
	require("beast").apply_highlights("beast.libs.indent.highlights")
	vim.api.nvim_set_decoration_provider(ns, { on_win = on_win, on_range = on_range })
	ensure_autocmds()
	vim.schedule(function()
		scope.update(is_excluded)
	end)
end

return M
