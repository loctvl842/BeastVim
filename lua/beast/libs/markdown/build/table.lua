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
---@return Beast.Markdown.Row
local function read_row(ctx, row, col, columns)
	local line = ctx:line(row)
	local stop = #(line:match("^(.-)%s*$"))
	local first = (line:find("%S", col + 1) or col + 1) - 1
	local pipes = pipes_of(line, col)
	local open = pipes[1] == first
	local close = #pipes > (open and 1 or 0) and pipes[#pipes] == stop - 1
	local edges = { open and table.remove(pipes, 1) or first - 1 }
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
	local text = ctx:line(row):sub(cell.start + 1, cell.stop)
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

--- Hide the blanks that indent a row further than the table: they would push it off the borders.
---@param ctx Beast.Markdown.Context
---@param row integer
---@param col integer where the table starts
---@param first integer where the row's first mark or text is
local function hide_indent(ctx, row, col, first)
	local from = math.max(#ctx:line(row):sub(1, first):match("^(.-)[ \t]*$"), math.min(col, first))
	if first > from then
		ctx:conceal(row, from, first)
	end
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
	hide_indent(ctx, row.row, col, row.open and row.cells[1].from - 1 or row.cells[1].from)
	-- before the first cell's padding, which starts at the same byte
	if not row.open then
		ctx:inline(row.row, row.cells[1].from, { bar })
	end
	for i, width in ipairs(widths) do
		local cell = row.cells[i]
		if cell then
			local room = width - cell.width
			local before = align[i] == "right" and room or align[i] == "center" and math.floor(room / 2) or 0
			local left, right = (" "):rep(before + 1), (" "):rep(room - before + 1)
			if cell.from == cell.to or cell.start == cell.stop then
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
	if #line > stop then
		ctx:conceal(row.row, stop, #line)
	end
	if #tail > 0 then
		ctx:inline(row.row, stop, tail)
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

	local header = read_row(ctx, starts[1][1], starts[1][2])
	local delimiter = read_row(ctx, starts[2][1], starts[2][2])
	local rows = { header }
	for i = 3, #starts do
		rows[#rows + 1] = read_row(ctx, starts[i][1], starts[i][2], #header.cells)
	end

	local widths, align = {}, {}
	for i = 1, #header.cells do
		widths[i] = 1
		for _, row in ipairs(rows) do
			widths[i] = math.max(widths[i], row.cells[i] and row.cells[i].width or 0)
		end
		align[i] = delimiter.cells[i] and alignment(ctx, delimiter.row, delimiter.cells[i]) or "left"
	end

	local col = starts[1][2]
	local lead = ctx:line(header.row):sub(1, col)
	local prefix = {}
	for _, char in ipairs(vim.fn.split(lead, "\\zs")) do
		prefix[#prefix + 1] = char == ">" and "│" or (" "):rep(vim.fn.strdisplaywidth(char))
	end
	prefix = table.concat(prefix)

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
	local rule = ctx:line(delimiter.row)
	local from = delimiter.open and delimiter.cells[1].from - 1 or delimiter.cells[1].from
	hide_indent(ctx, delimiter.row, col, from)
	ctx:conceal(delimiter.row, from, #rule)
	ctx:inline(delimiter.row, from, { { border(widths, "├", "┼", "┤"), "BeastMarkdownBorder" } })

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
