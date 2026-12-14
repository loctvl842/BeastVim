local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

-- foldlevel is window-local: a window that held no file when setup() ran must still get the
-- defaults once a file lands in it, or a one-section markdown file opens as one closed fold.
t.describe("statuscolumn window defaults", function()
	t.before_each(function()
		h.clear()
		n.exec_lua(function()
			require("beast.libs.statuscolumn").setup({})
			_G.path = vim.fn.tempname() .. ".txt"
			vim.fn.writefile({ "a", "\tb", "\tc", "d" }, path)
		end)
	end)

	t.it("stamps a window that was empty at setup once a file is opened in it", function()
		t.eq(
			{ 99, true, true },
			n.exec_lua(function()
				local starter = vim.api.nvim_get_current_win()
				-- what the starter window carries from startup, before setup() sets the global default
				vim.wo[starter].foldlevel = 0
				vim.cmd("vsplit " .. vim.fn.fnameescape(path))
				vim.api.nvim_set_current_win(starter)
				vim.cmd.edit(vim.fn.fnameescape(path))
				return { vim.wo[starter].foldlevel, vim.wo[starter].foldenable, vim.fn.foldclosed(2) == -1 }
			end)
		)
	end)

	t.it("does not reset options the user changed after the first stamp", function()
		t.eq(
			false,
			n.exec_lua(function()
				vim.cmd.edit(vim.fn.fnameescape(path))
				vim.wo.number = false
				vim.cmd.edit(vim.fn.fnameescape(path))
				return vim.wo.number
			end)
		)
	end)
end)
