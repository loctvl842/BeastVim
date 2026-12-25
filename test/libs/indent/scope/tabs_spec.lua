local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

-- Tab-indented code where 'tabstop' differs from 'shiftwidth': a tab is as wide as 'tabstop' on the
-- screen, so the scope line sits at the opener's screen column, whatever the indent step is. Uses
-- Lua, whose parser ships with Neovim.
t.describe("indent scope in tab-indented code", function()
	t.before_each(function()
		h.clear()
	end)

	local LINES = { "function f()", "\tif x then", "\t\tprint(1)", "\t\tprint(2)", "\tend", "end" }

	---Scope column (opener column) found by each strategy, plus the byte column the underline starts at.
	---@param ts integer 'tabstop'
	---@param sw integer 'shiftwidth'
	---@return { treesitter: integer, indent: integer, underline: integer? }
	local function run(ts, sw)
		return n.exec_lua(function(lines, tabstop, shiftwidth)
			local buf = vim.api.nvim_create_buf(false, true)
			vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
			vim.bo[buf].expandtab = false
			vim.bo[buf].tabstop = tabstop
			vim.bo[buf].shiftwidth = shiftwidth
			vim.api.nvim_set_current_buf(buf)
			vim.treesitter.start(buf, "lua")
			local scope = require("beast.libs.indent.scope")
			local res = {}
			vim.api.nvim_buf_call(buf, function()
				res.treesitter = scope.find_by_treesitter(buf, { 3, 2 })[1].col
				res.indent = scope.find_by_indent(buf, { 3, 2 })[1].col
			end)

			-- Draw the cached scope and catch where the underline starts (ephemeral marks need a
			-- decoration provider, so the call is stubbed).
			require("beast.libs.indent.config").setup({})
			scope.update(function()
				return false
			end)
			vim.api.nvim_win_set_cursor(0, { 3, 2 })
			scope.update(function()
				return false
			end)
			vim.wait(200)
			local real = vim.api.nvim_buf_set_extmark
			vim.api.nvim_buf_set_extmark = function(_, _, _, col, opts)
				if opts and opts.hl_group == "BeastIndentScopeUnderline" then
					res.underline = col
				end
				return 0
			end
			vim.api.nvim_buf_call(buf, function()
				scope.draw(
					buf,
					1,
					vim.api.nvim_get_current_win(),
					1,
					#lines,
					0,
					shiftwidth,
					require("beast.libs.indent.guide").lines(buf, 1, #lines, shiftwidth)
				)
			end)
			vim.api.nvim_buf_set_extmark = real
			return res
		end, LINES, ts, sw)
	end

	t.it("puts the line at the tab's screen column when tabstop is wider than shiftwidth", function()
		local r = run(8, 4)
		t.eq(8, r.treesitter)
		t.eq(8, r.indent)
		-- The underline starts after the opener's one tab (byte 1), not after four columns' worth of characters.
		t.eq(1, r.underline)
	end)

	t.it("puts the line at the tab's screen column when tabstop is wider than twice shiftwidth", function()
		local r = run(4, 2)
		t.eq(4, r.treesitter)
		t.eq(4, r.indent)
	end)

	t.it("does not move anything when tabstop equals shiftwidth", function()
		local r = run(4, 4)
		t.eq(4, r.treesitter)
		t.eq(4, r.indent)
		t.eq(1, r.underline)
	end)
end)
