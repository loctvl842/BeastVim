local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

t.describe("statuscolumn health", function()
	t.before_each(function()
		h.clear()
		n.exec_lua(function()
			require("beast.libs.statuscolumn").setup({})
		end)
	end)

	---@return { ok: string[], warn: string[] }
	local function report()
		return n.exec_lua(function()
			local out = { ok = {}, warn = {} }
			local health = vim.health
			local ok, warn = health.ok, health.warn
			health.ok = function(msg)
				table.insert(out.ok, msg)
			end
			health.warn = function(msg)
				table.insert(out.warn, msg)
			end
			require("beast.libs.statuscolumn.health").check()
			health.ok, health.warn = ok, warn
			return out
		end)
	end

	t.it("names the Neovim version the lib needs", function()
		t.eq("Neovim >= 0.13", report().ok[1])
	end)

	t.it("has no warning after a plain setup", function()
		t.eq({}, report().warn)
	end)

	t.it("reads the global option, not the current window's", function()
		n.exec_lua(function()
			local buf = vim.api.nvim_create_buf(false, true)
			local win = vim.api.nvim_open_win(buf, true, { relative = "editor", row = 1, col = 1, width = 10, height = 2 })
			vim.wo[win][0].statuscolumn = ""
		end)
		t.eq(true, vim.tbl_contains(report().ok, "statuscolumn wired to render()"))
	end)
end)
