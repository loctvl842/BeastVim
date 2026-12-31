--- Marks for the text inside blocks, from the `markdown_inline` trees.

local QUERY = [[
	(emphasis) @emphasis
	(strong_emphasis) @emphasis
	(strikethrough) @strike
	(code_span) @code
	(backslash_escape) @escape
	(hard_line_break) @line_break
	(entity_reference) @entity
	(inline_link) @link
	(image) @link
	(uri_autolink) @autolink
	(email_autolink) @autolink
	(html_tag) @html
]]

-- the entities that are decoded; any other is shown as written
local ENTITIES = { ["&lt;"] = "<", ["&gt;"] = ">", ["&amp;"] = "&", ["&quot;"] = '"', ["&nbsp;"] = " " }

-- a bare address is not colored inside these
local NOT_BARE = { code_span = true, inline_link = true, image = true, uri_autolink = true, html_tag = true }

---@type table<string, fun(ctx: Beast.Markdown.Context, node: TSNode)>
local handlers = {}

---@param ctx Beast.Markdown.Context
---@param node TSNode
---@param kind string
local function conceal_children(ctx, node, kind)
	for child in node:iter_children() do
		if child:type() == kind then
			local row, col, _, end_col = child:range()
			ctx:conceal(row, col, end_col)
		end
	end
end

function handlers.emphasis(ctx, node)
	conceal_children(ctx, node, "emphasis_delimiter")
end

---@param ctx Beast.Markdown.Context
function handlers.strike(ctx, node)
	local parent = node:parent()
	-- the inner node of `~~a~~` is handled with the outer one; a single `~` is plain text
	-- stylua: ignore
	if parent and parent:type() == "strikethrough" then return end
	local row, col, end_row, end_col = node:range()
	-- stylua: ignore
	if not ctx:line(row):find("^~~", col + 1) then return end
	ctx:highlight(row, col, end_row, end_col, "BeastMarkdownStrike", 130)
	conceal_children(ctx, node, "emphasis_delimiter")
	for child in node:iter_children() do
		if child:type() == "strikethrough" then
			conceal_children(ctx, child, "emphasis_delimiter")
		end
	end
end

function handlers.code(ctx, node)
	local row, col, end_row, end_col = node:range()
	ctx:highlight(row, col, end_row, end_col, "BeastMarkdownCode", 120)
	local delimiters = {}
	for child in node:iter_children() do
		if child:type() == "code_span_delimiter" then
			delimiters[#delimiters + 1] = { child:range() }
		end
	end
	-- stylua: ignore
	if #delimiters ~= 2 then return end
	local open, close = delimiters[1], delimiters[2]
	-- "`` a ` b ``": one space on each side belongs to the delimiters
	local pad = 0
	if open[1] == close[1] and close[2] - open[4] > 2 then
		local content = ctx:line(row):sub(open[4] + 1, close[2])
		pad = content:find("^ .*[^ ].* $") and 1 or 0
	end
	ctx:conceal(open[1], open[2], open[4] + pad)
	ctx:conceal(close[1], close[2] - pad, close[4])
end

function handlers.escape(ctx, node)
	local row, col = node:start()
	ctx:conceal(row, col, col + 1)
end

function handlers.line_break(ctx, node)
	local row, col = node:start()
	if ctx:line(row):sub(col + 1, col + 1) == "\\" then
		ctx:conceal(row, col, col + 1)
	end
end

function handlers.entity(ctx, node)
	local row, col, _, end_col = node:range()
	local char = ENTITIES[ctx:line(row):sub(col + 1, end_col)]
	if char then
		ctx:conceal(row, col, end_col, char)
	end
end

--- `[label](address)` and `![text](address)` are shown as `label (address)`.
function handlers.link(ctx, node)
	local row, col, end_row, end_col = node:range()
	ctx:highlight(row, col, end_row, end_col, "BeastMarkdownLink", 160)
	for child in node:iter_children() do
		local kind = child:type()
		local r, c, _, e = child:range()
		if kind == "!" or kind == "[" then
			ctx:conceal(r, c, e)
		elseif kind == "]" then
			ctx:conceal(r, c, e, " ", "BeastMarkdownLink")
		end
	end
end

function handlers.autolink(ctx, node)
	local row, col, _, end_col = node:range()
	ctx:highlight(row, col + 1, row, end_col - 1, "BeastMarkdownLink", 160)
	ctx:conceal(row, col, col + 1)
	ctx:conceal(row, end_col - 1, end_col)
end

function handlers.html(ctx, node)
	local row, col, end_row, end_col = node:range()
	if ctx:line(row):find("^<!%-%-", col + 1) then
		ctx:highlight(row, col, end_row, end_col, "BeastMarkdownComment", 130)
	end
end

---@param ctx Beast.Markdown.Context
---@param root TSNode
local function bare_addresses(ctx, root)
	local first, first_col, last, last_col = root:range()
	for row = first, last do
		local line = ctx:line(row)
		local from = row == first and first_col or 0
		local to = row == last and last_col or #line
		local text = line:sub(1, to)
		local start, stop = text:find("https?://[^%s<>`]+", from + 1)
		while start do
			-- punctuation after an address is not part of it
			local address = text:sub(start, stop):gsub("[%.,:;!%?%)%]\"'%*_~]+$", "")
			local node = root:named_descendant_for_range(row, start - 1, row, start)
			while node and not NOT_BARE[node:type()] do
				node = node:parent()
			end
			if not node then
				ctx:highlight(row, start - 1, row, start - 1 + #address, "BeastMarkdownLink", 160)
			end
			start, stop = text:find("https?://[^%s<>`]+", stop + 1)
		end
	end
end

local query

---@param ctx Beast.Markdown.Context
---@param root TSNode
return function(ctx, root)
	query = query or vim.treesitter.query.parse("markdown_inline", QUERY)
	for id, node in query:iter_captures(root, ctx.buf) do
		handlers[query.captures[id]](ctx, node)
	end
	bare_addresses(ctx, root)
end
