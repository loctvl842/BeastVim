local I = require("test.libs.image.helpers")
local t = require("test.testutil")
local n = I.n

---Draw a square image in the current window and return where it went.
local function draw_square()
	return n.exec_lua(function()
		assert(require("beast.libs.image").render(0, png(100, 100)))
		return decode().draws[1]
	end)
end

t.describe("image position in tmux", function()
	-- The window is the whole 80 column screen minus the command line, so a square image
	-- is height limited and centred.
	local plain

	t.before_each(function()
		I.clear()
		plain = draw_square()
	end)

	t.it("draws at the window's own position outside tmux", function()
		t.eq(1, plain.row)
	end)

	t.it("asks about its own pane, not the active one", function()
		I.clear({ tmux = { left = 76, top = 3 } })
		local draw = draw_square()
		t.eq({ plain.row + 3, plain.col + 76 }, { draw.row, draw.col })
		t.eq(
			{ "tmux", "display-message", "-p", "-t", "%7" },
			n.exec_lua(function()
				return vim.list_slice(tmux_cmds[1], 1, 5)
			end)
		)
	end)

	for _, case in ipairs({
		{ name = "a status bar at the bottom", position = "bottom", status = "on", rows = 0 },
		{ name = "a status bar at the top", position = "top", status = "on", rows = 1 },
		{ name = "a two line status bar at the top", position = "top", status = "2", rows = 2 },
		{ name = "no status bar", position = "top", status = "off", rows = 0 },
	}) do
		t.it("counts " .. case.name, function()
			I.clear({ tmux = { position = case.position, status = case.status } })
			t.eq(plain.row + case.rows, draw_square().row)
		end)
	end
end)
