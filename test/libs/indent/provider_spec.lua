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
