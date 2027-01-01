--- Marks for the block elements, from the `markdown` tree.
local code = require("beast.libs.markdown.build.code")
local config = require("beast.libs.markdown.config")
local draw_table = require("beast.libs.markdown.build.table")

local QUERY = [[
	(atx_heading) @heading
	(setext_heading) @setext
	(block_quote) @quote
	(block_quote_marker) @bar
	(block_continuation) @bar
	(paragraph) @paragraph
	[(list_marker_minus) (list_marker_plus) (list_marker_star)] @bullet
	[(list_marker_dot) (list_marker_parenthesis)] @number
	(task_list_marker_unchecked) @task
	(task_list_marker_checked) @task
	(thematic_break) @rule
	(html_block) @html
	(pipe_table) @table
	(fenced_code_block) @fenced
	(indented_code_block) @indented
	[(minus_metadata) (plus_metadata)] @front_matter
]]

---@type table<string, fun(ctx: Beast.Markdown.Context, node: TSNode)>
local handlers = {}

---@param ctx Beast.Markdown.Context
---@param row integer
---@param col integer
---@param level integer
local function heading_icon(ctx, row, col, level)
	local hl = level == 1 and "BeastMarkdownHeading1" or "BeastMarkdownHeading"
	-- the underline of level 1 stops before the icon's gap
	ctx:inline(row, col, { { config.heading_icons[level], "BeastMarkdownHeading" }, { "  ", "BeastMarkdownHeading" } })
	return hl
end

function handlers.heading(ctx, node)
	local row, col = node:start()
	local line = ctx:line(row)
	local marks, spaces = line:match("^(#+)([ \t]*)", col + 1)
	-- stylua: ignore
	if not marks then return end
	local start = col + #marks + #spaces
	-- an optional closing run of `#`; in an empty heading the blank before it is the opening one
	local stop = math.max(start, (line:find("[ \t]+#+[ \t]*$", col + #marks + 1) or #line + 1) - 1)
	local hl = heading_icon(ctx, row, col, #marks)
	ctx:conceal(row, col, start)
	if stop < #line then
		ctx:conceal(row, stop, #line)
	end
	ctx:highlight(row, start, row, stop, hl, 150)
end

function handlers.setext(ctx, node)
	local first, col = node:start()
	local underline, ucol
	for child in node:iter_children() do
		if child:type():find("^setext_h%d_underline") then
			underline, ucol = child:start()
		end
	end
	-- stylua: ignore
	if not underline then return end
	local level = ctx:line(underline):find("=", ucol + 1, true) and 1 or 2
	local hl = heading_icon(ctx, first, col, level)
	for row = first, underline - 1 do
		ctx:highlight(row, row == first and col or 0, row, #ctx:line(row), hl, 150)
	end
	ctx:conceal(underline, ucol, #ctx:line(underline))
end

--- The callout a block quote opens, from its first line (`> [!NOTE]`).
---@param ctx Beast.Markdown.Context
---@param node TSNode a `block_quote`
---@return table? callout, integer row, integer col of its `[`
local function callout_of(ctx, node)
	local marker = node:child(0)
	-- stylua: ignore
	if not marker then return nil, 0, 0 end
	local _, _, row, col = marker:range()
	local name = ctx:line(row):match("^%[!(%a+)%]%s*$", col + 1)
	return name and config.callouts[name:upper()], row, col
end

function handlers.quote(ctx, node)
	local callout, row, col = callout_of(ctx, node)
	-- stylua: ignore
	if not callout then return end
	local _, quote_col = node:start()
	local last = node:end_()
	ctx.callouts[#ctx.callouts + 1] = { first = row, last = last, col = quote_col, hl = callout.hl }
	ctx:conceal(row, col, #ctx:line(row))
	ctx:inline(row, col, { { callout.icon .. " " .. callout.title, callout.hl } })
end

--- A quote's `>` marks are the start of its first line and the continuation of the next ones.
function handlers.bar(ctx, node)
	local row, col, end_row, end_col = node:range()
	-- stylua: ignore
	if row ~= end_row then return end
	local text = ctx:line(row):sub(col + 1, end_col)
	for offset in text:gmatch("()>") do
		local at = col + offset - 1
		local hl = "BeastMarkdownQuoteBar"
		for _, callout in ipairs(ctx.callouts) do
			if row >= callout.first - 1 and row < callout.last and at == callout.col then
				hl = callout.hl
			end
		end
		ctx:add(row, at, { virt_text = { { config.quote, hl } }, virt_text_pos = "overlay", virt_text_repeat_linebreak = true })
	end
end

--- Text in a quote is muted; the body of a callout is not.
function handlers.paragraph(ctx, node)
	local parent = node:parent()
	while parent and parent:type() ~= "block_quote" do
		parent = parent:parent()
	end
	-- stylua: ignore
	if not parent or callout_of(ctx, parent) then return end
	local first, col, last, last_col = node:range()
	for row = first, last_col == 0 and last - 1 or last do
		local line = ctx:line(row)
		local start = row == first and col or #(line:match("^[%s>]*") or "")
		ctx:highlight(row, start, row, #line, "BeastMarkdownQuote", 105)
	end
end

function handlers.bullet(ctx, node)
	local row, col = node:start()
	local at = ctx:line(row):find("[-*+]", col + 1)
	if at then
		ctx:conceal(row, at - 1, at, config.bullet, "BeastMarkdownMarker")
	end
end

---@type fun(ctx: Beast.Markdown.Context, list: TSNode): integer
local depth_of

---What numbering needs of a list, worked out once per list: a long one is not scanned per item.
---@param ctx Beast.Markdown.Context
---@param list TSNode
---@return Beast.Markdown.List
local function list_info(ctx, list)
	local index, count, base = {}, 0, nil
	for child in list:iter_children() do
		if child:type() == "list_item" then
			if count == 0 then
				local marker = child:child(0)
				if marker and (marker:type() == "list_marker_dot" or marker:type() == "list_marker_parenthesis") then
					local row, col = marker:start()
					base = tonumber(ctx:line(row):match("%d+", col + 1)) or 1
				end
			end
			index[child:id()] = count
			count = count + 1
		end
	end
	return { index = index, base = base, depth = depth_of(ctx, list) }
end

---Numbered lists around `list`.
---@param ctx Beast.Markdown.Context
---@param list TSNode
---@return integer
function depth_of(ctx, list)
	local parent = list:parent()
	while parent and parent:type() ~= "list" do
		parent = parent:parent()
	end
	-- stylua: ignore
	if not parent then return 0 end
	local info = ctx:list(parent, list_info)
	return info.depth + (info.base and 1 or 0)
end

local ROMAN = {
	{ 1000, "m" },
	{ 900, "cm" },
	{ 500, "d" },
	{ 400, "cd" },
	{ 100, "c" },
	{ 90, "xc" },
	{ 50, "l" },
	{ 40, "xl" },
	{ 10, "x" },
	{ 9, "ix" },
	{ 5, "v" },
	{ 4, "iv" },
	{ 1, "i" },
}

---`value` as written on the list `depth` (numbered lists around it): 1, then a, then i, then again.
---@param value integer
---@param depth integer
---@return string
local function numeral(value, depth)
	local style = depth % 3
	if value < 1 or value > 3999 or style == 0 then
		return tostring(value)
	end
	local text = ""
	if style == 1 then
		while value > 0 do
			text = string.char(97 + (value - 1) % 26) .. text
			value = math.floor((value - 1) / 26)
		end
		return text
	end
	for _, pair in ipairs(ROMAN) do
		while value >= pair[1] do
			text, value = text .. pair[2], value - pair[1]
		end
	end
	return text
end

function handlers.number(ctx, node)
	local item = node:parent()
	local list = item and item:parent()
	-- stylua: ignore
	if not item or not list then return end
	local info = ctx:list(list, list_info)
	local row, col = node:start()
	local start, delimiter = ctx:line(row):match("()(%d+[.)])", col + 1)
	-- stylua: ignore
	if not start or not info.base then return end
	local text = numeral(info.base + info.index[item:id()], info.depth) .. "."
	local stop = start - 1 + #delimiter
	if text == delimiter then
		ctx:highlight(row, start - 1, row, stop, "BeastMarkdownMarker", 150)
	else
		ctx:conceal(row, start - 1, stop)
		ctx:inline(row, start - 1, { { text, "BeastMarkdownMarker" } })
	end
end

function handlers.task(ctx, node)
	local row, col, _, end_col = node:range()
	local box = node:type() == "task_list_marker_checked" and config.task.checked or config.task.unchecked
	ctx:conceal(row, col, end_col, box)
end

function handlers.rule(ctx, node)
	local row, col = node:start()
	local line = ctx:line(row)
	local at = line:find("[-*_]", col + 1)
	-- stylua: ignore
	if not at then return end
	ctx:conceal(row, at - 1, #line)
	ctx:spot(row, { kind = "rule", col = vim.fn.strdisplaywidth(line:sub(1, at - 1)) })
end

function handlers.html(ctx, node)
	local row, col, end_row, end_col = node:range()
	if ctx:line(row):find("^%s*<!%-%-", col + 1) then
		ctx:highlight(row, col, end_row, end_col, "BeastMarkdownComment", 130)
	end
end

handlers.fenced = code.fenced
handlers.indented = code.indented
handlers.front_matter = code.front_matter

handlers.table = draw_table

local query

---@param ctx Beast.Markdown.Context
---@param root TSNode
return function(ctx, root)
	query = query or vim.treesitter.query.parse("markdown", QUERY)
	for id, node in query:iter_captures(root, ctx.buf) do
		handlers[query.captures[id]](ctx, node)
	end
end
