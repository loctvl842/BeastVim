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
end)
