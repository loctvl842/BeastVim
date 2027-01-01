local h = require("test.helper")
local t = require("test.testutil")
local n = h.n
local Screen = require("test.functional.ui.screen")

-- A line that wraps onto many screen rows makes `j` scroll the view a long way. The animation walks
-- the cursor while it runs, so a held key started from the wrong line.

t.describe("smooth scroll on a step to the next line", function()
	t.before_each(function()
		h.clear()
		Screen.new(20, 10)
		n.exec_lua(function()
			require("beast.libs.scroll").setup({ animate = { total_ms = 300 }, animate_repeat = { total_ms = 300 } })
			vim.o.scrolloff = 0
			vim.o.smoothscroll = true
			local lines = {}
			for i = 1, 30 do
				lines[i] = i % 2 == 0 and ("word "):rep(20) or "short " .. i
			end
			vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
			_G.scrolls = 0
			vim.api.nvim_create_autocmd("WinScrolled", {
				callback = function()
					_G.scrolls = _G.scrolls + 1
				end,
			})
		end)
	end)

	--- Put `lnum` at the bottom or top of the window, and let any animation end.
	local function at(lnum, where)
		n.feed(lnum .. "G")
		vim.uv.sleep(600)
		n.feed("z" .. where)
		vim.uv.sleep(600)
		n.exec_lua("_G.scrolls = 0")
	end

	local function state()
		return n.exec_lua("return { vim.fn.line('.'), _G.scrolls }")
	end

	t.it("is not animated, up or down", function()
		for _, case in ipairs({ { 5, "b", "j", 6 }, { 10, "t", "k", 9 } }) do
			at(case[1], case[2])
			n.feed(case[3])
			vim.uv.sleep(500)
			t.eq({ case[4], 1 }, state())
		end
	end)

	t.it("never moves the cursor back while the key is held", function()
		at(5, "b")
		local seen = { 5 }
		for i = 1, 8 do
			n.feed("j")
			vim.uv.sleep(30)
			seen[i + 1] = state()[1]
		end
		t.eq({ 5, 6, 7, 8, 9, 10, 11, 12, 13 }, seen)
	end)

	t.it("still animates a jump", function()
		-- the first scroll of a window has nothing to start from
		at(5, "b")
		n.feed("25G")
		vim.uv.sleep(500)
		t.eq(true, state()[2] > 1)
	end)
end)
