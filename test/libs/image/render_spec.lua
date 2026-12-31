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

t.describe("image inside its window", function()
	t.before_each(function()
		I.clear()
	end)

	---Draw a `width` x `height` image in the current window.
	---@return table draw, table area the window's text area, from Neovim
	local function draw_in_window(width, height)
		return unpack(n.exec_lua(function(w, h)
			assert(require("beast.libs.image").render(0, png(w, h)))
			local info = vim.fn.getwininfo(vim.api.nvim_get_current_win())[1]
			local first = vim.fn.screenpos(0, 1, 1)
			local draws = decode().draws
			return { draws[#draws] or {}, { row = first.row, col = first.col, cols = info.width - info.textoff, rows = info.height } }
		end, width, height))
	end

	local function assert_inside(draw, area)
		t.ok(draw.row >= area.row and draw.col >= area.col)
		t.ok(draw.row + draw.height <= area.row + area.rows)
		t.ok(draw.col + draw.width <= area.col + area.cols)
	end

	for _, case in ipairs({
		{ name = "under a winbar", setup = "vim.wo.winbar = 'bar'" },
		{ name = "beside a number column", setup = "vim.wo.number = true" },
		{ name = "in a vertical split", setup = "vim.cmd('vsplit')" },
		{
			name = "in a bordered float",
			setup = "vim.api.nvim_open_win(0, true, { relative = 'editor', row = 3, col = 5, width = 30, height = 8, border = 'rounded' })",
		},
	}) do
		t.it("stays in the text area " .. case.name, function()
			n.exec_lua(case.setup)
			local draw, area = draw_in_window(100, 100)
			assert_inside(draw, area)
		end)
	end

	t.it("fills the height with a tall image and centres it", function()
		local draw, area = draw_in_window(100, 400)
		t.eq({ area.rows, area.row }, { draw.height, draw.row })
		t.eq(area.col + math.floor((area.cols - draw.width) / 2), draw.col)
	end)

	t.it("fills the width with a wide image and centres it", function()
		local draw, area = draw_in_window(800, 100)
		t.eq({ area.cols, area.col }, { draw.width, draw.col })
		t.eq(area.row + math.floor((area.rows - draw.height) / 2), draw.row)
	end)

	t.it("fills the width with a tall image in a tall narrow window", function()
		n.exec_lua("vim.cmd('vsplit') vim.api.nvim_win_set_width(0, 10)")
		local draw, area = draw_in_window(100, 150)
		t.eq({ area.cols, area.col }, { draw.width, draw.col })
		assert_inside(draw, area)
	end)

	t.it("draws nothing without a text row, and does not report a failure", function()
		local result = n.exec_lua(function()
			vim.o.winminheight = 0
			local win = vim.api.nvim_get_current_win()
			vim.cmd("split")
			vim.api.nvim_win_resize(win, -1, 0, {})
			local height = vim.api.nvim_win_get_height(win)
			local ok = require("beast.libs.image").render(win, png(100, 100))
			return { height = height, ok = ok, draws = #decode().draws }
		end)
		t.eq({ height = 0, ok = true, draws = 0 }, result)
	end)

	t.it("erases only inside the text area", function()
		n.exec_lua("vim.wo.winbar = 'bar' vim.wo.number = true")
		local _, area = draw_in_window(800, 100)
		local erases = n.exec_lua(function()
			vim.cmd("vsplit")
			vim.cmd("wincmd p")
			require("beast.libs.image").clear()
			return decode().erases
		end)
		local now = n.exec_lua(function()
			local info = vim.fn.getwininfo(vim.api.nvim_get_current_win())[1]
			local first = vim.fn.screenpos(0, 1, 1)
			return { row = first.row, col = first.col, cols = info.width - info.textoff }
		end)
		t.ok(#erases > 0 and now.cols < area.cols)
		for _, erase in ipairs(erases) do
			t.ok(erase.row >= now.row and erase.col >= now.col)
			t.ok(erase.col + erase.width <= now.col + now.cols)
		end
	end)
end)

t.describe("image through vim.ui.img", function()
	t.before_each(function()
		I.clear({ term = "ghostty", tmux = {} })
		n.exec_lua(function()
			_G.send = vim.api.nvim_ui_send
			_G.image = require("beast.libs.image")

			---Kitty commands sent since the last call, and whether all went through tmux.
			_G.kitty = function()
				local seen = { transmit = 0, place = 0, delete = 0, wrapped = true }
				for _, data in ipairs(sent) do
					seen.wrapped = seen.wrapped and vim.startswith(data, "\27Ptmux;")
					for control in data:gmatch("\27_G([^;\27]*)") do
						local action = ("," .. control .. ","):match(",a=(%a),")
						local name = ({ t = "transmit", p = "place", d = "delete" })[action]
						if name then
							seen[name] = seen[name] + 1
						end
					end
				end
				_G.sent = {}
				return seen
			end
		end)
	end)

	local function counts(transmit, place, delete)
		return { transmit = transmit, place = place, delete = delete, wrapped = true }
	end

	t.it("sends the file once, then only moves it", function()
		t.eq(
			{ counts(1, 1, 0), counts(0, 1, 0) },
			n.exec_lua(function()
				local file = png(100, 100)
				image.render(0, file)
				local first = kitty()
				vim.cmd("vsplit")
				image.render(0, file)
				return { first, kitty() }
			end)
		)
	end)

	t.it("sends the file again after a screen clear, which drops it from the terminal", function()
		t.eq(
			counts(1, 1, 1),
			n.exec_lua(function()
				local file = png(100, 100)
				image.render(0, file)
				kitty()
				vim.cmd("doautocmd VimResized")
				image.render(0, file)
				return kitty()
			end)
		)
	end)

	t.it("deletes the previous image when the file changes", function()
		t.eq(
			counts(1, 1, 1),
			n.exec_lua(function()
				image.render(0, png(100, 100))
				kitty()
				image.render(0, png(200, 100))
				return kitty()
			end)
		)
	end)

	for _, case in ipairs({ { name = "on clear", run = "image.clear()" }, { name = "on exit", run = "vim.cmd('doautocmd VimLeavePre')" } }) do
		t.it("deletes its image " .. case.name, function()
			t.eq(
				counts(0, 0, 1),
				n.exec_lua(function(run)
					image.render(0, png(100, 100))
					kitty()
					assert(loadstring(run))()
					return kitty()
				end, case.run)
			)
		end)
	end

	t.it("puts nvim_ui_send back, also when vim.ui.img fails", function()
		t.eq(
			{ after_draw = true, ok = false, after_error = true },
			n.exec_lua(function()
				image.render(0, png(100, 100))
				local after_draw = vim.api.nvim_ui_send == send
				vim.ui.img.set = function()
					error("boom")
				end
				local ok = image.render(0, png(200, 100))
				return { after_draw = after_draw, ok = ok, after_error = vim.api.nvim_ui_send == send }
			end)
		)
	end)

	t.it("removes its image for a file that is not a PNG", function()
		t.eq(
			{ false, counts(0, 0, 1) },
			n.exec_lua(function()
				local file = vim.fn.tempname() .. ".jpg"
				vim.fn.writefile({ "not a png" }, file)
				image.render(0, png(100, 100))
				kitty()
				return { image.render(0, file), kitty() }
			end)
		)
	end)
end)

t.describe("image too large for tmux", function()
	for _, case in ipairs({
		{ name = "says so instead of sending it", limit = "100", ok = false, draws = 0 },
		{ name = "is sent when it fits", limit = "1048576", ok = true, draws = 1 },
		{ name = "is sent when tmux reports no limit", limit = "", ok = true, draws = 1 },
	}) do
		t.it(case.name, function()
			I.clear({ tmux = { limit = case.limit } })
			local result = n.exec_lua(function()
				local ok, reason = require("beast.libs.image").render(0, png(100, 100))
				return { ok = ok, reason = reason or "", draws = #decode().draws }
			end)
			local reason = case.ok and "" or "image too large for tmux: raise input-buffer-size"
			t.eq({ ok = case.ok, reason = reason, draws = case.draws }, result)
		end)
	end
end)
