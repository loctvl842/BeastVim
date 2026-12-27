local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

t.describe("statuscolumn signs", function()
	t.before_each(h.clear)

	t.it("knows diagnostic marks by their namespace alone", function()
		t.eq(
			"diagnostic",
			n.exec_lua(function()
				local ns = vim.api.nvim_create_namespace("my_linter")
				vim.api.nvim_buf_set_lines(0, 0, -1, false, { "a" })
				vim.diagnostic.set(ns, 0, { { lnum = 0, col = 0, message = "x" } })
				local mark = vim.api.nvim_buf_get_extmarks(0, -1, 0, -1, { type = "sign", details = true })[1]
				-- no highlight name, so only the namespace can classify it
				return require("beast.libs.statuscolumn.signs").classify(mark[4].ns_id, "")
			end)
		)
	end)

	t.it("reads one row: the strongest mark of each kind, Neovim's order on a tie", function()
		t.eq(
			-- b and c tie; Neovim lists the newer mark first
			{ { diagnostic = "E ", git = "c " }, {} },
			n.exec_lua(function()
				vim.api.nvim_buf_set_lines(0, 0, -1, false, { "a", "b" })
				local git = vim.api.nvim_create_namespace("gitsigns_test")
				local function mark(ns, text, priority)
					vim.api.nvim_buf_set_extmark(0, ns, 0, 0, { sign_text = text, sign_hl_group = "Test" .. text, priority = priority })
				end
				mark(git, "a", 5)
				mark(git, "b", 6)
				mark(git, "c", 6)
				mark(vim.api.nvim_create_namespace("nvim.x.diagnostic.signs"), "E", 10)
				local signs = require("beast.libs.statuscolumn.signs")
				local row = signs.row(0, 1)
				return { { diagnostic = row.diagnostic.text, git = row.git.text }, signs.row(0, 2) }
			end)
		)
	end)
end)
