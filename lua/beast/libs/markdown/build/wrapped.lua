--- A table that does not fit: each source row is hidden and drawn again as virtual text, its first
--- screen row over the line and the others below it, so the row stays one stop for the cursor.
local cells_of = require("beast.libs.markdown.build.cells")
local layout = require("beast.libs.markdown.build.layout")

local BORDER = "BeastMarkdownBorder"

--- Blanks around a line of a cell so that it takes `width` cells with its padding.
---@param align string
local function padding(line, width, align)
	local room = width - line.width
	local before = align == "right" and room or align == "center" and math.floor(room / 2) or 0
	return (" "):rep(before + 1), (" "):rep(room - before + 1)
end

--- The screen rows of a source row.
---@param read fun(row: integer, cell: Beast.Markdown.Cell, base?: string): Beast.Markdown.Chunk[]
---@param row Beast.Markdown.Row
---@param widths integer[]
---@param align string[]
---@param base? string
---@return Beast.Markdown.Chunk[][]
local function screen_rows(read, row, widths, align, base)
	local cells, height = {}, 1
	for i, width in ipairs(widths) do
		local cell = row.cells[i]
		cells[i] = layout.wrap(cell and read(row.row, cell, base) or {}, width)
		height = math.max(height, #cells[i])
	end
	local out = {}
	for at = 1, height do
		local chunks = { { "│", BORDER } }
		for i, width in ipairs(widths) do
			local line = cells[i][at] or { chunks = {}, width = 0 }
			local left, right = padding(line, width, align[i])
			chunks[#chunks + 1] = { left }
			vim.list_extend(chunks, line.chunks)
			chunks[#chunks + 1] = { right }
			chunks[#chunks + 1] = { "│", BORDER }
		end
		out[at] = chunks
	end
	return out
end

---@param ctx Beast.Markdown.Context
---@param row Beast.Markdown.Row
---@param col integer where the table starts
---@param prefix string what stands left of the table
---@param first Beast.Markdown.Chunk[] what is drawn in place of the line
---@param below Beast.Markdown.Chunk[][] whole screen rows under it
local function replace(ctx, row, col, prefix, first, below)
	local line = ctx:line(row.row)
	-- a row indented more than the table starts where the table does
	local from = math.max(#line:sub(1, row.col):match("^(.-)[ \t]*$"), math.min(col, row.col))
	ctx:conceal(row.row, from, #line)
	-- one indented less than the table is moved over to it
	local short = vim.fn.strdisplaywidth(prefix) - vim.fn.strdisplaywidth(line:sub(1, from))
	if short > 0 then
		first = vim.list_extend({ { (" "):rep(short) } }, first)
	end
	ctx:add(row.row, from, { virt_text = first, virt_text_pos = "overlay", hl_mode = "combine" })
	if #below > 0 then
		ctx:add(row.row, 0, { virt_lines = below, virt_lines_overflow = "scroll" })
	end
end

---@param ctx Beast.Markdown.Context
---@param rows Beast.Markdown.Row[] the header and the data rows
---@param delimiter Beast.Markdown.Row
---@param widths integer[]
---@param align string[]
---@param col integer where the table starts
---@param prefix string what stands left of the table on a screen row of its own
---@param border fun(left: string, middle: string, right: string): string
return function(ctx, rows, delimiter, widths, align, col, prefix, border)
	local first, last = rows[1].row, math.max(delimiter.row, rows[#rows].row)
	local read = cells_of(ctx, first, last, ctx:take_text(first, last))
	local function own_row(chunks)
		return vim.list_extend({ { prefix, "BeastMarkdownQuoteBar" } }, chunks)
	end
	local separator = own_row({ { border("├", "┼", "┤"), BORDER } })
	local bottom = own_row({ { border("└", "┴", "┘"), BORDER } })

	ctx:add(first, 0, {
		virt_lines = { own_row({ { border("┌", "┬", "┐"), BORDER } }) },
		virt_lines_above = true,
		virt_lines_overflow = "scroll",
	})
	for i, row in ipairs(rows) do
		local drawn = screen_rows(read, row, widths, align, i == 1 and "BeastMarkdownHeading" or nil)
		local below = vim.tbl_map(own_row, vim.list_slice(drawn, 2))
		-- the delimiter row stands for the separator under the header
		if i == #rows and i > 1 then
			below[#below + 1] = bottom
		elseif i > 1 then
			below[#below + 1] = separator
		end
		replace(ctx, row, col, prefix, drawn[1], below)
	end
	replace(ctx, delimiter, col, prefix, { { border("├", "┼", "┤"), BORDER } }, #rows == 1 and { bottom } or {})
end
