local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

t.describe("window commands", function()
	t.before_each(function()
		h.clear()
		n.exec_lua(function()
			require("beast.command").setup()
			require("beast.libs.window").setup({ autowidth = { enable = false } })
		end)
	end)

	t.it("registers its actions under :Beast window", function()
		t.eq(
			{ "equalize", "maximize", "toggle-autowidth" },
			n.exec_lua(function()
				return vim.fn.getcompletion("Beast window ", "cmdline")
			end)
		)
	end)

	t.it("toggle-autowidth flips the autowidth setting", function()
		local function enabled()
			return n.exec_lua(function()
				return require("beast.libs.window.config").autowidth.enable
			end)
		end
		t.eq(false, enabled())
		n.exec_lua(function()
			vim.cmd("Beast window toggle-autowidth")
		end)
		t.eq(true, enabled())
	end)

	t.it("maximize toggles the current window", function()
		local function width()
			return n.exec_lua(function()
				return vim.api.nvim_win_get_width(0)
			end)
		end
		n.exec_lua(function()
			vim.cmd("vsplit")
			vim.cmd("vsplit")
			require("beast.libs.window.config").animation.enable = false
		end)
		local before = width()
		n.exec_lua(function()
			vim.cmd("Beast window maximize")
		end)
		t.eq(true, width() > before)
	end)
end)
