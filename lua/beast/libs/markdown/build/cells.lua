--- The text of a table cell as it is drawn in place, as chunks: what the marks of the lib hide and
--- color, and what the highlight queries color (bold, italic, ...).

-- the priority of a highlight that states none
local DEFAULT = 4096

---@class Beast.Markdown.Paint
---@field from integer first byte
---@field to integer byte after the last one
---@field group string
---@field priority integer

-- captures that are not about colors
local NOT_COLORS = { spell = true, nospell = true, conceal = true }

--- The captures of the highlight query on the rows `first` to `last`, per row.
---@param ctx Beast.Markdown.Context
---@param first integer
---@param last integer
---@return table<integer, Beast.Markdown.Paint[]>
local function captures(ctx, first, last)
	local rows = {}
	local query = vim.treesitter.query.get("markdown_inline", "highlights")
	-- stylua: ignore
	if not query then return rows end
	for _, tree in pairs(ctx.inline_trees) do
		local root = tree:root()
		local top, _, bottom = root:range()
		if top <= last and bottom >= first then
			for id, node, metadata in query:iter_captures(root, ctx.buf, first, last + 1) do
				local name = query.captures[id]
				local row, col, end_row, end_col = node:range()
				if row == end_row and not NOT_COLORS[name] and name:sub(1, 1) ~= "_" then
					rows[row] = rows[row] or {}
					local priority = tonumber(metadata.priority) or vim.hl.priorities.treesitter
					table.insert(rows[row], { from = col, to = end_col, group = "@" .. name .. ".markdown_inline", priority = priority })
				end
			end
		end
	end
	return rows
end

--- The groups of the paints over `[from, to)`, lowest first.
---@param paints Beast.Markdown.Paint[]
local function groups(paints, from, to)
	local over = {}
	for _, paint in ipairs(paints) do
		if paint.from <= from and paint.to >= to then
			over[#over + 1] = paint
		end
	end
	table.sort(over, function(a, b)
		return a.priority < b.priority
	end)
	return vim.tbl_map(function(paint)
		return paint.group
	end, over)
end

---@param line string
---@param cell Beast.Markdown.Cell
---@param conceals Beast.Markdown.Mark[]
---@param paints Beast.Markdown.Paint[]
---@return Beast.Markdown.Chunk[]
local function chunks_of(line, cell, conceals, paints)
	local edges, seen = {}, {}
	local function edge(at)
		at = math.max(cell.start, math.min(at, cell.stop))
		if not seen[at] then
			seen[at] = true
			edges[#edges + 1] = at
		end
	end
	edge(cell.start)
	edge(cell.stop)
	for _, mark in ipairs(conceals) do
		edge(mark[2])
		edge(mark[3].end_col)
	end
	for _, paint in ipairs(paints) do
		edge(paint.from)
		edge(paint.to)
	end
	table.sort(edges)

	local chunks = {}
	for i = 1, #edges - 1 do
		local from, to = edges[i], edges[i + 1]
		local hidden
		for _, mark in ipairs(conceals) do
			if mark[2] <= from and mark[3].end_col >= to then
				hidden = mark
				break
			end
		end
		if not hidden then
			chunks[#chunks + 1] = { line:sub(from + 1, to), groups(paints, from, to) }
		elseif from == hidden[2] and hidden[3].conceal ~= "" then
			chunks[#chunks + 1] = { hidden[3].conceal, { hidden[3].hl_group or "Conceal" } }
		end
	end
	return chunks
end

--- A reader of the cells of the rows `first` to `last`.
---@param ctx Beast.Markdown.Context
---@param first integer
---@param last integer
---@param marks table<integer, Beast.Markdown.Mark[]> the marks of the text, taken out of the buffer
---@return fun(row: integer, cell: Beast.Markdown.Cell, base?: string): Beast.Markdown.Chunk[] `base`: a group under all others
return function(ctx, first, last, marks)
	local colored = captures(ctx, first, last)
	return function(row, cell, base)
		local conceals, paints = {}, vim.list_extend({}, colored[row] or {})
		for _, mark in ipairs(marks[row] or {}) do
			local opts = mark[3]
			if opts.conceal then
				conceals[#conceals + 1] = mark
			elseif opts.hl_group then
				paints[#paints + 1] = { from = mark[2], to = opts.end_col, group = opts.hl_group, priority = opts.priority or DEFAULT }
			end
		end
		if base then
			paints[#paints + 1] = { from = cell.start, to = cell.stop, group = base, priority = 0 }
		end
		return chunks_of(ctx:line(row), cell, conceals, paints)
	end
end
