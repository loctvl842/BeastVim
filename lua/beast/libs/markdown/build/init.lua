--- Turns the parse trees of a buffer into the marks that draw it. Pure: reads the buffer, returns
--- `{ row, col, extmark_opts }` entries, changes nothing.
local Context = require("beast.libs.markdown.build.context")
local block = require("beast.libs.markdown.build.block")
local inline = require("beast.libs.markdown.build.inline")

---@param buf integer
---@param opts { width?: integer } `width`: text width of the narrowest wrapping window
---@return Beast.Markdown.Mark[]
---@return table<integer, Beast.Markdown.Spot[]>
return function(buf, opts)
	local parser = assert(vim.treesitter.get_parser(buf, "markdown"))
	parser:parse(true)

	local ctx = Context.new(buf, opts)
	-- Only the file's own trees: markdown in a code fence is a child tree of its own, and is code.
	local text = parser:children().markdown_inline
	-- inline first: tables measure what these marks leave visible
	ctx.inline_trees = text and text:trees() or {}
	for _, tree in pairs(ctx.inline_trees) do
		inline(ctx, tree:root())
	end
	ctx.text_marks = #ctx.marks
	for _, tree in pairs(parser:trees()) do
		block(ctx, tree:root())
	end
	return vim.tbl_filter(function(mark)
		return mark ~= false
	end, ctx.marks), ctx.spots
end
