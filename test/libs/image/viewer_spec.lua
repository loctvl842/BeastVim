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
		t.eq({ draws = 0, erases = 0 }, run("doautocmd WinEnter"))
	end)

	t.it("draws again after a float over it closes", function()
		run("edit $IMG")
		n.exec_lua(function()
			_G.float =
				vim.api.nvim_open_win(vim.api.nvim_create_buf(false, true), false, { relative = "editor", row = 2, col = 30, width = 10, height = 3 })
		end)
		t.eq(1, run("lua vim.api.nvim_win_close(float, true)").draws)
	end)

	t.it("follows a resize", function()
		run("edit $IMG")
		t.eq(1, run("vsplit $TXT").draws)
	end)

	t.it("leaves no image on another tab page, and draws it on the way back", function()
		run("edit $IMG")
		t.eq({ draws = 0, erases = 1 }, run("tabnew"))
		t.eq(1, run("tabclose").draws)
	end)
end)
