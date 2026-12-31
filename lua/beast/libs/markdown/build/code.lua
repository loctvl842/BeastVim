--- Code blocks and front matter: a background of their own, the fences turned into a label row
--- and a bottom row. What depends on the window (label, right margin) is left as spots.
local config = require("beast.libs.markdown.config")

local M = {}

---@param node TSNode
---@return integer first, integer col, integer last rows the node has text on
local function rows_of(node)
	local first, col, last, last_col = node:range()
	return first, col, last_col == 0 and last - 1 or last
end

---@param ctx Beast.Markdown.Context
---@param row integer
---@param col integer where the block starts on the row
---@param pad boolean one column of padding before the text
local function background(ctx, row, col, pad)
	local line = ctx:line(row)
	local chunks = {}
	-- a blank line may stop before the column of its list or quote
	if #line < col then
		chunks[#chunks + 1] = { (" "):rep(col - #line) }
		col = #line
	end
	if pad then
		chunks[#chunks + 1] = { " ", "BeastMarkdownCodeBlock" }
	end
	if #chunks > 0 then
		ctx:inline(row, col, chunks)
	end
	ctx:add(row, col, { end_row = row + 1, end_col = 0, hl_group = "BeastMarkdownCodeBlock", hl_eol = true, priority = 110 })
	ctx:spot(row, { kind = "margin", col = 0, text = vim.fn.strdisplaywidth(line) + (pad and 1 or 0) })
end

---@param ctx Beast.Markdown.Context
---@param node TSNode a `fenced_code_block`
function M.fenced(ctx, node)
	local first, col, last = rows_of(node)
	local fences, info = {}, nil
	for child in node:iter_children() do
		if child:type() == "fenced_code_block_delimiter" then
			fences[#fences + 1] = (child:start())
		elseif child:type() == "info_string" then
			info = vim.treesitter.get_node_text(child, ctx.buf)
		end
	end
	for row = first, last do
		background(ctx, row, col, true)
	end
	for _, row in ipairs(fences) do
		ctx:conceal(row, math.min(col, #ctx:line(row)), #ctx:line(row))
	end
	local word, extra = vim.trim(info or ""):match("^(%S*)%s*(.*)$")
	if word ~= "" then
		ctx:spot(first, { kind = "label", col = 0, label = "■ " .. (config.code_labels[word:lower()] or word), extra = extra })
	end
end

---@param ctx Beast.Markdown.Context
---@param node TSNode an `indented_code_block`
function M.indented(ctx, node)
	local first, _, last = rows_of(node)
	-- the node takes the blank lines that follow it
	while last > first and not ctx:line(last):find("[^%s>]") do
		last = last - 1
	end
	local col = #(ctx:line(first):match("^[%s>]*") or "")
	col = math.max(0, col - 4)
	for row = first, last do
		background(ctx, row, col, false)
	end
end

---@param ctx Beast.Markdown.Context
---@param node TSNode `minus_metadata` or `plus_metadata`
function M.front_matter(ctx, node)
	local first, col, last = rows_of(node)
	for row = first, last do
		background(ctx, row, col, true)
		if row == first or row == last then
			ctx:conceal(row, col, #ctx:line(row))
		else
			-- colored here so it does not depend on an installed yaml or toml parser
			local start, stop = ctx:line(row):find("^%s*[%w_%-%.]+()%s*[:=]")
			if start then
				ctx:highlight(row, 0, row, stop - 1, "BeastMarkdownMarker", 101)
			end
		end
	end
end

return M
