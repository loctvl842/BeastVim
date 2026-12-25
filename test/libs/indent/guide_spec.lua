local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

-- `Guide.indent` (computed from the fetched text) must give what `Guide.get_indent` (which asks the
-- editor: `indent()`, `prevnonblank()`) gives, for code lines, blank lines, whitespace-only lines,
-- tabs of any width, and redraws that start or end on a blank line.
t.describe("indent guide indents", function()
	t.before_each(function()
		h.clear()
		n.exec_lua(function()
			vim.opt.runtimepath:prepend(vim.fn.getcwd())
			require("beast.libs.indent.config").setup({})
		end)
	end)

	local LINES = {
		"",
		"",
		"function f()",
		"",
		"  if a then",
		"",
		"",
		"\t\tx = 1",
		"  \t y = 2",
		"   ",
		"    z = 3",
		"  end",
		"",
		"end",
		"",
		"",
	}

	---@param ts integer
	---@param sw integer
	---@param first integer
	---@param last integer
	---@return { fast: integer[], slow: integer[] }
	local function both(ts, sw, first, last)
		return n.exec_lua(function(lines, tabstop, shiftwidth, from, to)
			local guide = require("beast.libs.indent.guide")
			local buf = vim.api.nvim_create_buf(false, true)
			vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
			vim.bo[buf].tabstop = tabstop
			vim.bo[buf].shiftwidth = shiftwidth
			local ctx = guide.lines(buf, from, to, shiftwidth)
			local fast, slow = {}, {}
			for line = from, to do
				fast[#fast + 1] = guide.indent(ctx, line)
				slow[#slow + 1] = guide.get_indent(buf, line, shiftwidth)
			end
			return { fast = fast, slow = slow }
		end, LINES, ts, sw, first, last)
	end

	for _, case in ipairs({ { 2, 2 }, { 4, 4 }, { 8, 4 }, { 4, 2 } }) do
		t.it(("matches the editor for the whole buffer at tabstop %d, shiftwidth %d"):format(case[1], case[2]), function()
			local r = both(case[1], case[2], 1, #LINES)
			t.eq(r.slow, r.fast)
		end)
	end

	t.it("matches the editor for redraws that start or end on a blank line", function()
		for _, range in ipairs({ { 1, 4 }, { 4, 7 }, { 6, 10 }, { 9, 13 }, { 12, 16 }, { 7, 7 }, { 10, 10 } }) do
			local r = both(4, 2, range[1], range[2])
			t.eq(r.slow, r.fast)
		end
	end)

	t.it("counts a tab up to the next multiple of tabstop", function()
		t.eq(
			{ 0, 2, 8, 6, 4, 6 },
			n.exec_lua(function()
				local g = require("beast.libs.indent.guide")
				return {
					g.indent_of("x", 8),
					g.indent_of("  x", 8),
					g.indent_of("\tx", 8),
					g.indent_of("  \t  x", 4),
					g.indent_of("\tx", 4),
					g.indent_of("\t  x", 4),
				}
			end)
		)
	end)

	t.it("falls back to the editor with vartabstop", function()
		t.eq(
			true,
			n.exec_lua(function(lines)
				local guide = require("beast.libs.indent.guide")
				local buf = vim.api.nvim_create_buf(false, true)
				vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
				vim.bo[buf].vartabstop = "2,6"
				local ctx = guide.lines(buf, 1, #lines, 2)
				for line = 1, #lines do
					if guide.indent(ctx, line) ~= guide.get_indent(buf, line, 2) then
						return false
					end
				end
				return ctx.slow
			end, LINES)
		)
	end)
end)
