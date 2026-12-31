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
	local trees = { markdown = {}, markdown_inline = {} }
	parser:for_each_tree(function(tree, ltree)
		local list = trees[ltree:lang()]
		if list then
			list[#list + 1] = tree:root()
		end
	end)
	-- inline first: tables measure what these marks leave visible
	for _, root in ipairs(trees.markdown_inline) do
		inline(ctx, root)
	end
	ctx.text_marks = #ctx.marks
	for _, root in ipairs(trees.markdown) do
		block(ctx, root)
	end
	return vim.tbl_filter(function(mark)
		return mark ~= false
	end, ctx.marks), ctx.spots
end
