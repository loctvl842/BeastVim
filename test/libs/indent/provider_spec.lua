local h = require("test.helper")
local t = require("test.testutil")
local n = h.n
local Screen = require("test.functional.ui.screen")

-- The decoration provider draws each window with that window's own view: its horizontal scroll and
-- its folds. Two windows on one buffer, each in its own state, are drawn in one redraw.
t.describe("indent provider with two windows on one buffer", function()
	local LINES = {
		"function f(a, b)",
		"        if a then",
		"                local a_long_name_to_scroll_sideways = 1 + 2 + 3 + 4 + 5 + 6",
		"                local another_long_name_for_the_scroll = 7 + 8 + 9 + 10 + 11",
		"        end",
		"end",
	}

	t.before_each(function()
		h.clear()
		Screen.new(90, 14)
		n.exec_lua(function(lines)
			vim.opt.runtimepath:prepend(vim.fn.getcwd())
			vim.o.wrap = false
			vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
			vim.bo.shiftwidth = 2
			vim.bo.tabstop = 2
			vim.bo.expandtab = true
			vim.bo.filetype = "lua"
			-- Left window scrolled sideways, right window current. The scope of each window is found
			-- while it is the current one (as on cursor moves).
			vim.cmd("vsplit")
			_G.left = vim.api.nvim_get_current_win()
			_G.right = vim.fn.win_getid(vim.fn.winnr("l"))
			vim.api.nvim_win_set_cursor(_G.left, { 3, 20 })
			local scope = require("beast.libs.indent.scope")
			require("beast.libs.indent.config").setup({ scope = { treesitter = { enabled = false } } })
			scope.update(function()
				return false
			end)
			vim.wait(150)
			vim.cmd("normal! 12zl")
			vim.api.nvim_set_current_win(_G.right)
			vim.api.nvim_win_set_cursor(_G.right, { 3, 20 })
			scope.update(function()
				return false
			end)
			vim.wait(150)
		end, LINES)
	end)

	t.it("draws each window with its own horizontal scroll", function()
		local res = n.exec_lua(function()
			local guide = require("beast.libs.indent.guide")
			local real = guide.draw
			local seen = {}
			guide.draw = function(buf, ns, line, indent, sw, leftcol)
				seen[leftcol] = true
				return real(buf, ns, line, indent, sw, leftcol)
			end
			require("beast.libs.indent").setup({ scope = { treesitter = { enabled = false } } })
			vim.cmd("redraw!")
			guide.draw = real
			local left_leftcol = vim.api.nvim_win_call(_G.left, function()
				return vim.fn.winsaveview().leftcol
			end)
			local drawn = vim.tbl_keys(seen)
			table.sort(drawn)
			return { drawn = drawn, left = left_leftcol }
		end)
		t.eq(true, res.left > 0)
		t.eq({ 0, res.left }, res.drawn)
	end)

	t.it("decides the scope underline from the folds of the window being drawn", function()
		local underlines = n.exec_lua(function()
			-- Fold the block's header only in the left window (manual folds are window-local).
			vim.api.nvim_win_call(_G.left, function()
				vim.wo.foldmethod = "manual"
				vim.cmd("2,5fold")
			end)
			local real = vim.api.nvim_buf_set_extmark
			local wins = {}
			vim.api.nvim_buf_set_extmark = function(buf, ns, row, col, opts)
				if opts and opts.hl_group == "BeastIndentScopeUnderline" then
					wins[#wins + 1] = vim.api.nvim_get_current_win()
				end
				return real(buf, ns, row, col, opts)
			end
			require("beast.libs.indent").setup({ scope = { treesitter = { enabled = false } } })
			vim.cmd("redraw!")
			vim.api.nvim_buf_set_extmark = real
			return { wins = wins, right = _G.right, left = _G.left }
		end)
		-- Only the right window shows the header: one underline, drawn while the right window is current.
		t.eq({ underlines.right }, underlines.wins)
	end)
end)

-- The provider draws what the screen redraws, not the whole viewport: one line after an edit, the
-- scope's lines when the cursor changes block, every new line after a scroll.
t.describe("indent provider draws only the redrawn lines", function()
	-- Two blocks with different indents, then filler, so the first screen holds both.
	local LINES = {
		"function a()",
		"  if x then",
		"    work(1)",
		"    work(2)",
		"  end",
		"end",
		"",
		"function b()",
		"        if y then",
		"                work(3)",
		"                work(4)",
		"        end",
		"end",
	}
	for i = 1, 40 do
		LINES[#LINES + 1] = "    filler(" .. i .. ")"
	end

	t.before_each(function()
		h.clear()
		Screen.new(60, 16)
		n.exec_lua(function(lines)
			vim.opt.runtimepath:prepend(vim.fn.getcwd())
			vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
			vim.bo.shiftwidth = 2
			vim.bo.tabstop = 2
			vim.bo.expandtab = true
			require("beast.libs.indent.config").setup({ scope = { treesitter = { enabled = false } } })
			local guide = require("beast.libs.indent.guide")
			local real = guide.draw
			_G.drawn = {}
			guide.draw = function(buf, ns, line, indent, sw, leftcol)
				_G.drawn[#_G.drawn + 1] = line
				return real(buf, ns, line, indent, sw, leftcol)
			end
			require("beast.libs.indent").setup({ scope = { treesitter = { enabled = false } } })
			-- Collect the lines drawn by the next redraw.
			_G.redraw = function(cmd)
				_G.drawn = {}
				vim.cmd(cmd or "redraw!")
				local seen = {}
				for _, l in ipairs(_G.drawn) do
					seen[l] = true
				end
				local out = vim.tbl_keys(seen)
				table.sort(out)
				return out
			end
			vim.cmd("redraw!")
		end, LINES)
	end)

	t.it("draws every visible indented line on a full redraw", function()
		local drawn = n.exec_lua(function()
			return _G.redraw("redraw!")
		end)
		-- Indented lines among the 15 visible rows (the window has 15 text rows).
		t.eq({ 2, 3, 4, 5, 9, 10, 11, 12, 14, 15 }, drawn)
	end)

	t.it("draws only the edited line after a one-line edit", function()
		local res = n.exec_lua(function()
			vim.api.nvim_buf_set_text(0, 14, 4, 14, 4, { "x" })
			local drawn = _G.redraw("redraw")
			-- The other lines keep their guides on the screen.
			return { drawn = drawn, other = vim.fn.screenstring(10, 3) }
		end)
		t.eq({ 15 }, res.drawn)
		t.eq("▏", res.other)
	end)

	t.it("draws the old and the new scope when the cursor changes block", function()
		local drawn = n.exec_lua(function()
			local scope = require("beast.libs.indent.scope")
			vim.api.nvim_win_set_cursor(0, { 3, 4 })
			scope.update(function()
				return false
			end)
			vim.wait(150)
			vim.cmd("redraw")
			vim.api.nvim_win_set_cursor(0, { 10, 16 })
			_G.drawn = {}
			scope.update(function()
				return false
			end)
			vim.wait(150)
			vim.cmd("redraw")
			local seen = {}
			for _, l in ipairs(_G.drawn) do
				seen[l] = true
			end
			return seen
		end)
		-- Lines of the old block (3 and 4) and of the new one (10 and 11) are drawn again.
		for _, line in ipairs({ 3, 4, 10, 11 }) do
			t.eq(true, drawn[line])
		end
		-- A line far from both blocks is not.
		t.eq(nil, drawn[30])
	end)

	t.it("draws the newly visible lines after a scroll", function()
		local drawn = n.exec_lua(function()
			return _G.redraw('execute "normal! \\<C-e>\\<C-e>\\<C-e>" | redraw')
		end)
		-- Lines 4 to 18 are visible; the three new bottom lines are drawn.
		for _, line in ipairs({ 16, 17, 18 }) do
			t.eq(true, vim.tbl_contains(drawn, line))
		end
	end)
end)
