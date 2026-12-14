local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

t.describe("Util.debounce pending", function()
	t.before_each(h.clear)

	t.it("is false before any call", function()
		t.eq(
			false,
			n.exec_lua(function()
				return Util.debounce(20, function() end):pending()
			end)
		)
	end)

	t.it("is true while the call waits out its delay and false once it ran", function()
		local out = n.exec_lua(function()
			local ran = 0
			local d = Util.debounce(20, function()
				ran = ran + 1
			end)
			d()
			local waiting = d:pending()
			vim.wait(500, function()
				return ran == 1
			end, 5)
			return { waiting = waiting, after = d:pending(), ran = ran }
		end)
		t.eq({ waiting = true, after = false, ran = 1 }, out)
	end)

	t.it("is false after cancel", function()
		t.eq(
			false,
			n.exec_lua(function()
				local d = Util.debounce(20, function() end)
				d()
				d:cancel()
				return d:pending()
			end)
		)
	end)
end)
