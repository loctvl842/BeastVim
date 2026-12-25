local config = require("beast.libs.indent.config")

local Guide = {}

---Leading whitespace of `text` in columns, a tab counting up to the next multiple of `tabwidth`
---(what `indent()` returns).
---@param text string
---@param tabwidth integer 'tabstop'
---@return integer
function Guide.indent_of(text, tabwidth)
	local col = 0
	for i = 1, #text do
		local c = text:byte(i)
		if c == 9 then
			col = col + tabwidth - (col % tabwidth)
		elseif c == 32 then
			col = col + 1
		else
			break
		end
	end
	return col
end

---Compute indent for a line, handling blank lines by using neighbours. Asks the editor
---(`indent()`, `prevnonblank()`), so it is the slow path: `Guide.indents` is the fast one.
---@param buf integer
---@param line integer 1-based line number
---@param shiftwidth integer
---@return integer indent column count (0-based)
function Guide.get_indent(buf, line, shiftwidth)
	return vim.api.nvim_buf_call(buf, function()
		local line_count = vim.api.nvim_buf_line_count(buf)
		-- stylua: ignore
		if line < 1 or line > line_count then return 0 end

		local text = vim.api.nvim_buf_get_lines(buf, line - 1, line, false)[1]
		if text and text:find("%S") then
			return vim.fn.indent(line)
		end

		-- Blank line: use min of prev/next non-blank indent (+ shiftwidth if they differ)
		local prev = vim.fn.prevnonblank(line)
		local next_line = vim.fn.nextnonblank(line)
		local prev_indent = prev > 0 and vim.fn.indent(prev) or 0
		local next_indent = (next_line > 0 and next_line <= line_count) and vim.fn.indent(next_line) or 0
		local indent = math.min(prev_indent, next_indent)
		if prev_indent ~= next_indent and indent > 0 then
			indent = indent + shiftwidth
		end
		return indent
	end)
end

---@class Beast.Indent.Lines
---@field buf integer
---@field first integer 1-based first line of the redraw
---@field last integer 1-based last line of the redraw
---@field tabwidth integer
---@field shiftwidth integer
---@field slow boolean 'vartabstop' is set: ask the editor for every line
---@field text table<integer, string> lines fetched so far, by line number
---@field memo table<integer, integer> indent by line number

-- Lines fetched together when the text of one is needed: a redraw of the whole window needs a few
-- fetches, typing one line needs one.
local CHUNK = 16

---The text a redraw of `first..last` of `buf` draws, to compute indents from. Nothing is fetched
---until a line is asked for.
---@param buf integer
---@param first integer 1-based
---@param last integer 1-based, inclusive
---@param shiftwidth integer
---@return Beast.Indent.Lines
function Guide.lines(buf, first, last, shiftwidth)
	return {
		buf = buf,
		first = first,
		last = last,
		tabwidth = vim.bo[buf].tabstop,
		shiftwidth = shiftwidth,
		slow = vim.bo[buf].vartabstop ~= "",
		text = {},
		memo = {},
	}
end

---Text of `line` from the redraw's lines (fetched in chunks), nil outside them.
---@param ctx Beast.Indent.Lines
---@param line integer
---@param downward? boolean fetch the chunk below `line` (the default) or above it
---@return string?
local function text_at(ctx, line, downward)
	if line < ctx.first or line > ctx.last then
		return nil
	end
	local cached = ctx.text[line]
	if cached then
		return cached
	end
	local from, to
	if downward == false then
		from, to = math.max(ctx.first, line - CHUNK + 1), line
	else
		from, to = line, math.min(ctx.last, line + CHUNK - 1)
	end
	local fetched = vim.api.nvim_buf_get_lines(ctx.buf, from - 1, to, false)
	for i, t in ipairs(fetched) do
		ctx.text[from + i - 1] = t
	end
	return ctx.text[line]
end

---Indent of `line`, the same value as `get_indent` (a blank line takes it from its neighbours).
---A line outside the redraw, a blank line whose neighbours are outside it, and a buffer with
---'vartabstop' fall back to `get_indent`.
---@param ctx Beast.Indent.Lines
---@param line integer
---@return integer
function Guide.indent(ctx, line)
	local memo = ctx.memo[line]
	if memo then
		return memo
	end

	local indent
	local text = not ctx.slow and text_at(ctx, line)
	if not text then
		indent = Guide.get_indent(ctx.buf, line, ctx.shiftwidth)
	elseif text:find("%S") then
		indent = Guide.indent_of(text, ctx.tabwidth)
	else
		local p, q = line - 1, line + 1
		local prev_text, next_text = text_at(ctx, p, false), text_at(ctx, q)
		while prev_text and not prev_text:find("%S") do
			p = p - 1
			prev_text = text_at(ctx, p, false)
		end
		while next_text and not next_text:find("%S") do
			q = q + 1
			next_text = text_at(ctx, q)
		end
		if prev_text and next_text then
			local prev_indent = Guide.indent_of(prev_text, ctx.tabwidth)
			local next_indent = Guide.indent_of(next_text, ctx.tabwidth)
			indent = math.min(prev_indent, next_indent)
			if prev_indent ~= next_indent and indent > 0 then
				indent = indent + ctx.shiftwidth
			end
		else
			indent = Guide.get_indent(ctx.buf, line, ctx.shiftwidth)
		end
	end
	ctx.memo[line] = indent
	return indent
end

---Draw ephemeral indent guide extmarks for a single line.
---@param buf integer
---@param ns integer namespace
---@param line integer 1-based line number
---@param indent integer indent column count
---@param shiftwidth integer
---@param leftcol integer horizontal scroll offset
function Guide.draw(buf, ns, line, indent, shiftwidth, leftcol)
	local symbol = config.guide.symbol
	local priority = config.guide.priority
	local virt_text = { { symbol, "BeastIndentGuide" } }

	for col = 0, indent - 1, shiftwidth do
		local win_col = col - leftcol
		-- stylua: ignore
		if win_col < 0 then goto continue end

		vim.api.nvim_buf_set_extmark(buf, ns, line - 1, 0, {
			virt_text = virt_text,
			virt_text_pos = "overlay",
			virt_text_win_col = win_col,
			hl_mode = "combine",
			priority = priority,
			ephemeral = true,
		})

		::continue::
	end
end

return Guide
