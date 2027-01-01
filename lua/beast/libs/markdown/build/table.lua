--- Pipe tables: cells padded to their column's visible width, pipes turned into box characters,
--- borders as virtual lines. A table wider than the window is wrapped (wrapped.lua), or stays as
--- written when it has too many columns for that.
local draw_wrapped = require("beast.libs.markdown.build.wrapped")
local layout = require("beast.libs.markdown.build.layout")

---@class Beast.Markdown.Cell
---@field from integer first byte of the cell
---@field to integer byte after the cell
---@field start integer first byte that is shown
---@field stop integer byte after the last one shown
---@field width integer display width of what is shown
---@field kept? boolean nothing of it is hidden: its blanks are part of what is shown

---@class Beast.Markdown.Row
---@field row integer
---@field col integer where the row starts
---@field cells Beast.Markdown.Cell[]
---@field pipes integer[] bytes of the pipes between cells
---@field open boolean the row starts with a pipe
---@field close boolean the row ends with a pipe

--- The pipes of `line` after `col` that separate cells: not escaped ones.
---@param line string
---@param col integer
---@return integer[]
local function pipes_of(line, col)
	local pipes = {}
	local at = line:find("|", col + 1, true)
	while at do
		local backslashes = #(line:sub(1, at - 1):match("\\*$") or "")
		if backslashes % 2 == 0 then
			pipes[#pipes + 1] = at - 1
		end
		at = line:find("|", at + 1, true)
	end
	return pipes
end

---@param ctx Beast.Markdown.Context
---@param row integer
---@param col integer where the row starts, after the marks of its quote or list
---@param columns? integer cells beyond this count stay in the last one, pipes and all
---@param keep_at? integer where the table starts, for a row that may not hide anything
---@return Beast.Markdown.Row
local function read_row(ctx, row, col, columns, keep_at)
	local line = ctx:line(row)
	local stop = #(line:match("^(.-)%s*$"))
	local first = (line:find("%S", col + 1) or col + 1) - 1
	local pipes = pipes_of(line, col)
	local open = pipes[1] == first
	local close = #pipes > (open and 1 or 0) and pipes[#pipes] == stop - 1
	local edges = { open and table.remove(pipes, 1) or first - 1 }
	-- Indentation that may not be hidden goes into the first cell: the bar stands where the table
	-- starts, and the pipe that was written shows as a blank.
	if keep_at and first > keep_at then
		if open then
			ctx:conceal(row, first, first + 1, " ")
		end
		edges[1] = open and keep_at or keep_at - 1
	end
	local last = close and table.remove(pipes) or stop
	if columns then
		while #pipes >= columns do
			table.remove(pipes)
		end
	end
	vim.list_extend(edges, pipes)
	edges[#edges + 1] = last

	local cells = {}
	for i = 1, #edges - 1 do
		local from, to = edges[i] + 1, edges[i + 1]
		local text = line:sub(from + 1, to)
		local lead = #text:match("^%s*")
		local shown = #vim.trim(text)
		local start = shown == 0 and from or from + lead
		cells[i] = { from = from, to = to, start = start, stop = start + shown, width = ctx:width_of(row, start, start + shown) }
	end
	return { row = row, col = col, cells = cells, pipes = pipes, open = open, close = close }
end

---@param ctx Beast.Markdown.Context
---@param row integer
---@param cell Beast.Markdown.Cell
---@return "left"|"right"|"center"
local function alignment(ctx, row, cell)
	-- a pipe taken into the cell is not part of what it says
	local text = ctx:line(row):sub(cell.start + 1, cell.stop):gsub("^|%s*", "")
	local left, right = text:sub(1, 1) == ":", text:sub(-1) == ":"
	return left and right and "center" or right and "right" or "left"
end

---@param widths integer[]
---@param left string
---@param middle string
---@param right string
local function border(widths, left, middle, right)
	local parts = {}
	for i, width in ipairs(widths) do
		parts[i] = ("─"):rep(width + 2)
	end
	return left .. table.concat(parts, middle) .. right
end

--- Make a row start where the table does: hide the blanks that indent it further, which would push it
--- off the borders, or add those it is short of.
---@param ctx Beast.Markdown.Context
---@param row integer
---@param col integer where the table starts
---@param first integer where the row's first mark or text is
local function align_indent(ctx, row, col, first)
	local from = math.max(#ctx:line(row):sub(1, first):match("^(.-)[ \t]*$"), math.min(col, first))
	if first > from then
		ctx:conceal(row, from, first)
	end
	if first < col then
		ctx:inline(row, first, { { (" "):rep(col - first) } })
	end
end

--- The blanks a cell needs around what it already has to take `width` columns and its padding.
---@param cell Beast.Markdown.Cell
---@param align string
---@param width integer
---@return string left, string right
local function padding(cell, align, width)
	local room = width - cell.width
	local before = align == "right" and room or align == "center" and math.floor(room / 2) or 0
	local after = room - before
	if not cell.kept then
		return (" "):rep(before + 1), (" "):rep(after + 1)
	end
	return (" "):rep(before + (cell.start == cell.from and 1 or 0)), (" "):rep(after + (cell.stop == cell.to and 1 or 0))
end

--- A cell of a row that may not hide anything: its blanks stay, and count.
---@param ctx Beast.Markdown.Context
---@param row integer
---@param cell Beast.Markdown.Cell
local function keep_cell(ctx, row, cell)
	local missing = (cell.start == cell.from and 1 or 0) + (cell.stop == cell.to and 1 or 0)
	cell.kept = true
	cell.width = math.max(0, ctx:width_of(row, cell.from, cell.to) + missing - 2)
end

---@param ctx Beast.Markdown.Context
---@param row Beast.Markdown.Row
---@param col integer where the table starts
---@param widths integer[]
---@param align string[]
local function draw_row(ctx, row, col, widths, align)
	local line = ctx:line(row.row)
	local stop = #(line:match("^(.-)%s*$"))
	local bar = { "│", "BeastMarkdownBorder" }
	align_indent(ctx, row.row, col, row.open and row.cells[1].from - 1 or row.cells[1].from)
	-- before the first cell's padding, which starts at the same byte
	if not row.open then
		ctx:inline(row.row, row.cells[1].from, { bar })
	end
	for i, width in ipairs(widths) do
		local cell = row.cells[i]
		if cell then
			local left, right = padding(cell, align[i], width)
			if cell.kept then
				ctx:inline(row.row, cell.from, { { left } })
				ctx:inline(row.row, cell.to, { { right } })
			elseif cell.from == cell.to or cell.start == cell.stop then
				if cell.to > cell.from then
					ctx:conceal(row.row, cell.from, cell.to)
				end
				ctx:inline(row.row, cell.from, { { left .. right } })
			else
				ctx:inline(row.row, cell.from, { { left } })
				if cell.start > cell.from then
					ctx:conceal(row.row, cell.from, cell.start)
				end
				if cell.to > cell.stop then
					ctx:conceal(row.row, cell.stop, cell.to)
				end
				ctx:inline(row.row, cell.to, { { right } })
			end
		end
	end
	local pipes = vim.list_extend({}, row.pipes)
	if row.open then
		pipes[#pipes + 1] = row.cells[1].from - 1
	end
	if row.close then
		pipes[#pipes + 1] = row.cells[#row.cells].to
	end
	for _, at in ipairs(pipes) do
		ctx:conceal(row.row, at, at + 1, "│", "BeastMarkdownBorder")
	end
	-- the closing bar, and the cells the row has no text for
	local tail = {}
	if not row.close then
		tail[1] = bar
	end
	for i = #row.cells + 1, #widths do
		tail[#tail + 1] = { (" "):rep(widths[i] + 2) }
		tail[#tail + 1] = bar
	end
	-- trailing blanks would stand between the last cell and its bar, or wrap the row
	if #line > stop and not (row.cells[1] and row.cells[1].kept) then
		ctx:conceal(row.row, stop, #line)
	end
	if #tail > 0 then
		ctx:inline(row.row, stop, tail)
	end
end

--- Draw the separator under the header in place of the delimiter row.
---@param ctx Beast.Markdown.Context
---@param row integer
---@param from integer where the delimiter row starts
---@param text string the border
---@param kept boolean the row may not hide anything
local function draw_delimiter(ctx, row, from, text, kept)
	local line = ctx:line(row)
	if not kept then
		ctx:conceal(row, from, #line)
		ctx:inline(row, from, { { text, "BeastMarkdownBorder" } })
		return
	end
	local chars = vim.fn.split(text, "\\zs")
	local count = math.min(#(line:match("^(.-)%s*$")) - from, #chars)
	for i = 1, count do
		ctx:conceal(row, from + i - 1, from + i, chars[i], "BeastMarkdownBorder")
	end
	if count < #chars then
		ctx:inline(row, from + count, { { table.concat(chars, "", count + 1), "BeastMarkdownBorder" } })
	end
end

---@param ctx Beast.Markdown.Context
---@param node TSNode a `pipe_table`
return function(ctx, node)
	local starts = {}
	for child in node:iter_children() do
		if child:type():find("^pipe_table_") then
			starts[#starts + 1] = { child:start() }
		end
	end
	-- stylua: ignore
	if #starts < 2 then return end

	-- no window wraps: the table is read by scrolling sideways, so its rows may not hide anything
	local kept = ctx.width == nil
	if kept then
		ctx:keep_columns(starts[1][1], starts[#starts][1])
	end

	local keep_at = kept and starts[1][2] or nil
	local header = read_row(ctx, starts[1][1], starts[1][2], nil, keep_at)
	local delimiter = read_row(ctx, starts[2][1], starts[2][2], nil, keep_at)
	local rows = { header }
	for i = 3, #starts do
		rows[#rows + 1] = read_row(ctx, starts[i][1], starts[i][2], #header.cells, keep_at)
	end

	local widths, align = {}, {}
	for i = 1, #header.cells do
		widths[i] = 1
		if delimiter.cells[i] then
			align[i] = alignment(ctx, delimiter.row, delimiter.cells[i])
		end
		-- the delimiter's characters stay too when nothing may be hidden
		for _, row in ipairs(kept and vim.list_extend({ delimiter }, rows) or rows) do
			if kept and row.cells[i] then
				keep_cell(ctx, row.row, row.cells[i])
			end
			widths[i] = math.max(widths[i], row.cells[i] and row.cells[i].width or 0)
		end
		align[i] = align[i] or "left"
	end

	local col = starts[1][2]
	local lead = ctx:line(header.row):sub(1, col)
	local parts = {}
	for _, char in ipairs(vim.fn.split(lead, "\\zs")) do
		parts[#parts + 1] = char == ">" and "│" or (" "):rep(vim.fn.strdisplaywidth(char))
	end
	local prefix = table.concat(parts)

	-- the prefix, and a bar and two blanks per column, plus the last bar
	local frame = vim.fn.strdisplaywidth(prefix) + 3 * #widths + 1
	local total = frame
	for _, width in ipairs(widths) do
		total = total + width
	end
	if ctx.width and total > ctx.width then
		local fitted = layout.widths(widths, ctx.width - frame)
		if not fitted then
			ctx:take_text(header.row, math.max(delimiter.row, rows[#rows].row))
			return
		end
		draw_wrapped(ctx, rows, delimiter, fitted, align, col, prefix, function(left, middle, right)
			return border(fitted, left, middle, right)
		end)
		return
	end

	for _, row in ipairs(rows) do
		draw_row(ctx, row, col, widths, align)
	end
	for _, cell in ipairs(header.cells) do
		ctx:highlight(header.row, cell.start, header.row, cell.stop, "BeastMarkdownHeading", 150)
	end
	local from = delimiter.open and delimiter.cells[1].from - 1 or delimiter.cells[1].from
	align_indent(ctx, delimiter.row, col, from)
	draw_delimiter(ctx, delimiter.row, from, border(widths, "├", "┼", "┤"), kept)

	local function virtual(row, above, text)
		ctx:add(row, 0, {
			virt_lines = { { { prefix, "BeastMarkdownQuoteBar" }, { text, "BeastMarkdownBorder" } } },
			virt_lines_above = above,
			virt_lines_overflow = "scroll",
		})
	end
	virtual(header.row, true, border(widths, "┌", "┬", "┐"))
	for i = 2, #rows - 1 do
		virtual(rows[i].row, false, border(widths, "├", "┼", "┤"))
	end
	virtual(rows[#rows] == header and delimiter.row or rows[#rows].row, false, border(widths, "└", "┴", "┘"))
end
