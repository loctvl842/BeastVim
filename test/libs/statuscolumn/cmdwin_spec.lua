local h = require("test.helper")
local t = require("test.testutil")
local n = h.n
local Screen = require("test.functional.ui.screen")

-- 'q:', 'q/' and 'q?' open a normal window since 0.13. It must not get the lib's gutter.
t.describe("statuscolumn command-line window", function()
	t.before_each(function()
		h.clear()
		Screen.new(40, 20)
		n.exec_lua(function()
			require("beast.libs.statuscolumn").setup({})
			_G.path = vim.fn.tempname() .. ".txt"
			vim.fn.writefile({ "alpha", "beta" }, path)
			vim.cmd.edit(vim.fn.fnameescape(path))
			vim.fn.histadd(":", "echo 1")
			vim.fn.histadd("/", "alpha")
		end)
	end)

	--- Screen text of the newest history entry's row, in the command-line window.
	local function history_row()
		return n.exec_lua(function()
			vim.cmd("redraw!")
			local pos = vim.fn.screenpos(0, vim.fn.line("$") - 1, 1)
			local cells = {}
			for col = 1, 10 do
				cells[#cells + 1] = vim.fn.screenstring(pos.row, col)
			end
			return vim.trim(table.concat(cells))
		end)
	end

	local function first_row()
		return n.exec_lua(function()
			vim.cmd("redraw!")
			local cells = {}
			for col = 1, 14 do
				cells[#cells + 1] = vim.fn.screenstring(1, col)
			end
			return table.concat(cells)
		end)
	end

	for keys, row in pairs({ ["q:"] = ":echo 1", ["q/"] = "/alpha", ["q?"] = "?alpha" }) do
		t.it(keys .. " shows the entry right after the leading character", function()
			n.feed(keys)
			t.eq(row, history_row())
		end)
	end

	t.it("leaves a file opened from it with the full gutter", function()
		local before = first_row()
		n.feed("q:")
		n.exec_lua(function()
			vim.cmd("split " .. vim.fn.fnameescape(path))
		end)
		t.eq(before, first_row())
	end)

	t.it("is left alone by a setup() that runs while it is open", function()
		n.feed("q:")
		n.exec_lua(function()
			require("beast.libs.statuscolumn").setup({})
		end)
		t.eq(":echo 1", history_row())
	end)
end)
