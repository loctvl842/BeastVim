--- The text of a table cell as it is drawn in place, as chunks: what the marks of the lib hide and
--- color, and what the highlight queries color (bold, italic, ...).

-- the priority of a highlight that states none
local DEFAULT = 4096

---@class Beast.Markdown.Paint
---@field from integer first byte
---@field to integer byte after the last one
---@field group? string
---@field priority integer
---@field cchar? string set for a span that hides: what shows in its place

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

--- The spans that overlap the cell, cut to it, in the order they start.
---@param spans Beast.Markdown.Paint[]
---@param cell Beast.Markdown.Cell
local function within(spans, cell)
	local out = {}
	for _, span in ipairs(spans) do
		if span.from < cell.stop and span.to > cell.start then
			out[#out + 1] = span
		end
	end
	table.sort(out, function(a, b)
		return a.from < b.from
	end)
	return out
end

--- The places in the cell where a span starts or ends.
local function edges_of(cell, spans)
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
	for _, span in ipairs(spans) do
		edge(span.from)
		edge(span.to)
	end
	table.sort(edges)
	return edges
end

---@param line string
---@param cell Beast.Markdown.Cell
---@param spans Beast.Markdown.Paint[] what hides (`cchar`) and what colors (`group`)
---@return Beast.Markdown.Chunk[]
local function chunks_of(line, cell, spans)
	spans = within(spans, cell)
	local edges, chunks = edges_of(cell, spans), {}
	-- the spans over the current piece: a long cell has many, few at a time
	local active, next_span = {}, 1
	for i = 1, #edges - 1 do
		local from, to = edges[i], edges[i + 1]
		while spans[next_span] and spans[next_span].from <= from do
			active[#active + 1] = spans[next_span]
			next_span = next_span + 1
		end
		local hidden, over, kept = nil, {}, 0
		for _, span in ipairs(active) do
			if span.to > from then
				kept = kept + 1
				active[kept] = span
				if span.cchar then
					hidden = hidden or span
				else
					over[#over + 1] = span
				end
			end
		end
		for j = #active, kept + 1, -1 do
			active[j] = nil
		end
		if not hidden then
			table.sort(over, function(a, b)
				return a.priority < b.priority
			end)
			local groups = {}
			for j, span in ipairs(over) do
				groups[j] = span.group
			end
			chunks[#chunks + 1] = { line:sub(from + 1, to), groups }
		elseif from == math.max(hidden.from, cell.start) and hidden.cchar ~= "" then
			chunks[#chunks + 1] = { hidden.cchar, { hidden.group or "Conceal" } }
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
	---Per row, the spans of every cell of it.
	local rows = {}
	local function spans_of(row)
		if not rows[row] then
			local spans = vim.list_extend({}, colored[row] or {})
			for _, mark in ipairs(marks[row] or {}) do
				local opts = mark[3]
				if opts.conceal or opts.hl_group then
					spans[#spans + 1] = {
						from = mark[2],
						to = opts.end_col,
						cchar = opts.conceal,
						group = opts.hl_group,
						priority = opts.priority or DEFAULT,
					}
				end
			end
			rows[row] = spans
		end
		return rows[row]
	end
	return function(row, cell, base)
		local spans = spans_of(row)
		if base then
			spans = vim.list_extend({ { from = cell.start, to = cell.stop, group = base, priority = 0 } }, spans)
		end
		return chunks_of(ctx:line(row), cell, spans)
	end
end
