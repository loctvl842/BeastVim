--- Marks for the block elements, from the `markdown` tree.
local config = require("beast.libs.markdown.config")

local QUERY = [[
	(atx_heading) @heading
	(setext_heading) @setext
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
	-- an optional closing run of `#`
	local stop = (line:find("[ \t]+#+[ \t]*$", start + 1) or #line + 1) - 1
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

local query

---@param ctx Beast.Markdown.Context
---@param root TSNode
return function(ctx, root)
	query = query or vim.treesitter.query.parse("markdown", QUERY)
	for id, node in query:iter_captures(root, ctx.buf) do
		handlers[query.captures[id]](ctx, node)
	end
end
