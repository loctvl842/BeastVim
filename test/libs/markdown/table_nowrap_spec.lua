local t = require("test.testutil")
local n = require("test.helper").n
local m = require("test.libs.markdown.helper")

-- Without wrapping, Neovim scrolls sideways as if hidden characters were still there: a table row that
-- hides any slides out from under its borders. So in such a window a row only ever gains columns.

local BOX = {
	["│"] = true,
	["├"] = true,
	["┼"] = true,
	["┤"] = true,
	["┌"] = true,
	["┬"] = true,
	["┐"] = true,
	["└"] = true,
	["┴"] = true,
	["┘"] = true,
}

--- The screen columns with a bar or a joint on `row`.
local function bars(row)
	local found = {}
	for col, char in ipairs(n.fn.split(row, "\\zs")) do
		if BOX[char] then
			found[#found + 1] = col
		end
	end
	return found
end

local TABLE = {
	"| Aaaaaaaaaaaaaaaaaaaaaaa | `b` |Notes|",
	"|:--|:-:|---|",
	"| x | [y](z) | " .. ("word "):rep(16) .. "|",
	"|`c` **d**   |  | " .. ("more "):rep(16) .. "|",
	"a &amp; b | \\| | " .. ("last "):rep(16),
}

t.describe("markdown tables without wrapping", function()
	t.before_each(function()
		m.clear(40, 14)
		n.exec_lua("vim.o.wrap = false")
		m.open(TABLE)
		n.exec_lua("vim.cmd('set nowrap')")
	end)

	t.it("keeps the bars of every row under the borders at any sideways scroll", function()
		for _, leftcol in ipairs({ 0, 5, 27, 31, 36, 50, 70 }) do
			n.exec_lua(function(left)
				vim.api.nvim_win_set_cursor(0, { 3, #vim.fn.getline(3) - 1 })
				vim.fn.winrestview({ leftcol = left })
			end, leftcol)
			local rows = m.rows()
			local inner = bars(rows[3])
			for i, row in ipairs(rows) do
				local got = bars(row)
				-- a row that ends before the window's left edge or goes on past its right has fewer
				for _, col in ipairs(got) do
					t.eq({ leftcol, i, true }, { leftcol, i, vim.tbl_contains(inner, col) })
				end
			end
		end
	end)

	t.it("shows the text of the cells", function()
		local rows = m.rows()
		t.neq(nil, rows[2]:find("Aaaaaaaaaaaaaaaaaaaaaaa", 1, true))
		t.neq(nil, rows[6]:find("c", 1, true))
		t.eq(nil, table.concat(rows):find("[`%[%]*]"))
	end)

	t.it("keeps a row that is indented more than the header under the borders too", function()
		m.open({ "| Id | Notes | Z |", "|---|---|---|", "   | a | " .. ("word "):rep(16) .. "| z |" })
		n.exec_lua(function()
			vim.api.nvim_win_set_cursor(0, { 3, #vim.fn.getline(3) - 1 })
			vim.fn.winrestview({ leftcol = 2 })
		end)
		local rows = m.rows()
		t.eq(bars(rows[1]), bars(rows[4]))
	end)
end)
