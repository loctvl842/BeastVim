local I = require("test.libs.image.helpers")
local t = require("test.testutil")
local n = I.n

t.describe("image viewer", function()
	t.before_each(function()
		I.clear()
		n.exec_lua(function()
			require("beast.libs.image.viewer").setup()
			_G.image_file = png(100, 100)
			_G.text_file = vim.fn.tempname() .. ".txt"

			---Run `cmd`, wait for the draw queue to empty and return what was sent.
			---@param cmd string
			---@return { draws: integer, erases: integer }
			_G.act = function(cmd)
				_G.sent = {}
				vim.cmd(cmd)
				-- Longer than the viewer's debounce, so a second draw would be counted.
				vim.wait(250)
				local seen = decode()
				return { draws = #seen.draws, erases = math.min(1, #seen.erases) }
			end
		end)
	end)

	---@param cmd string Ex command, `$IMG` and `$TXT` stand for the two files
	local function run(cmd)
		return n.exec_lua(function(c)
			return act((c:gsub("%$IMG", image_file):gsub("%$TXT", text_file)))
		end, cmd)
	end

	t.it("draws an opened image once", function()
		t.eq({ draws = 1, erases = 0 }, run("edit $IMG"))
	end)

	t.it("erases it when the window shows something else, and draws once on return", function()
		run("edit $IMG")
		t.eq({ draws = 0, erases = 1 }, run("edit $TXT"))
		t.eq(1, run("edit $IMG").draws)
	end)

	t.it("sends nothing when nothing changed", function()
		run("edit $IMG")
		t.eq({ draws = 0, erases = 0 }, run("doautocmd BufWinEnter"))
	end)

	for _, case in ipairs({
		{ name = "draws again after a float over it closes", col = 30, draws = 1 },
		{ name = "sends nothing when a float beside it closes", col = 0, draws = 0 },
	}) do
		t.it(case.name, function()
			run("edit $IMG")
			n.exec_lua(function(col)
				local buf = vim.api.nvim_create_buf(false, true)
				_G.float = vim.api.nvim_open_win(buf, false, { relative = "editor", row = 2, col = col, width = 5, height = 3 })
			end, case.col)
			t.eq(case.draws, run("lua vim.api.nvim_win_close(float, true)").draws)
		end)
	end

	t.it("follows a resize", function()
		run("edit $IMG")
		t.eq(1, run("vsplit $TXT").draws)
	end)

	t.it("leaves no image on another tab page, and draws it on the way back", function()
		run("edit $IMG")
		t.eq({ draws = 0, erases = 1 }, run("tabnew"))
		t.eq(1, run("tabclose").draws)
	end)

	for _, event in ipairs({ "WinEnter", "FocusGained" }) do
		t.it("sends it again on " .. event .. ", the way back from a lost image", function()
			run("edit $IMG")
			t.eq(1, run("doautocmd " .. event).draws)
		end)
	end

	t.it("does not draw over a focused float", function()
		run("edit $IMG")
		n.exec_lua(function()
			local buf = vim.api.nvim_create_buf(false, true)
			vim.api.nvim_open_win(buf, true, { relative = "editor", row = 2, col = 30, width = 5, height = 3 })
		end)
		t.eq(0, run("doautocmd VimResized").draws)
		t.eq(0, run("doautocmd BufWinEnter").draws)
	end)

	t.it("keeps the image when another image window is closed", function()
		run("edit $IMG")
		n.exec_lua(function()
			_G.other = png(200, 100)
			vim.cmd("vsplit " .. other)
		end)
		run("doautocmd BufWinEnter")
		-- The image is in the new window: closing the old one must not erase it for good.
		local seen = run("wincmd l | close")
		t.eq(1, seen.draws)
	end)
end)

t.describe("image viewer through vim.ui.img", function()
	t.before_each(function()
		I.clear({ term = "ghostty" })
		n.exec_lua(function()
			require("beast.libs.image.viewer").setup()
			vim.cmd("edit " .. png(100, 100))
			vim.wait(250)

			---How often the file was transmitted while running `cmd`.
			_G.transmits = function(cmd)
				_G.sent = {}
				vim.cmd(cmd)
				vim.wait(250)
				local _, count = table.concat(sent):gsub("a=t[,;]", "")
				return count
			end
		end)
	end)

	for _, case in ipairs({
		{ name = "moves it on a split, without sending the file again", cmd = "vsplit", transmits = 0 },
		{ name = "sends the file again when its window is entered", cmd = "doautocmd WinEnter", transmits = 1 },
	}) do
		t.it(case.name, function()
			t.eq(
				case.transmits,
				n.exec_lua(function(cmd)
					return transmits(cmd)
				end, case.cmd)
			)
		end)
	end
end)
