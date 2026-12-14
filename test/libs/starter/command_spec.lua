local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

t.describe("starter command", function()
	t.it(":Beast starter opens the starter overlay", function()
		h.clear()
		local opened = n.exec_lua(function()
			require("beast.command").setup()
			local starter = require("beast.libs.starter")
			starter.setup({ enabled = false, keys = {} })
			local calls = 0
			starter.open = function()
				calls = calls + 1
			end
			vim.cmd("Beast starter")
			return calls
		end)
		t.eq(1, opened)
	end)
end)
