local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

-- The blame side window must close cleanly: through its own `close`, and when its source buffer is wiped
-- (BufWipeout runs `close` from a scheduled callback, so a broken `close` only shows as a scheduled error).
t.describe("git blame view lifecycle", function()
	t.before_each(function()
		h.clear()
		n.exec_lua(function()
			local dir = vim.fn.resolve(vim.fn.tempname())
			vim.fn.mkdir(dir, "p")
			local function git(...)
				vim.fn.system({ "git", "-C", dir, "-c", "user.name=t", "-c", "user.email=t@t", ... })
			end
			git("init", "-q")
			vim.fn.writefile({ "one", "two", "three" }, dir .. "/f.txt")
			git("add", ".")
			git("commit", "-qm", "init")
			vim.cmd.edit(dir .. "/f.txt")
			local Git = require("beast.libs.git")
			Git.setup({ blame = { enabled = false } })
			Git.attach(0)
			vim.wait(3000, function()
				return Git._get_state(vim.api.nvim_get_current_buf()) ~= nil
			end)
			local bv = require("beast.libs.git.blame_view")
			bv.open(vim.api.nvim_get_current_win())
			vim.wait(3000, function()
				return bv._current() ~= nil and bv._current().buf ~= false and vim.api.nvim_buf_line_count(bv._current().buf) > 1
			end)
			_G.bv = bv
		end)
	end)

	t.it("opens a side window", function()
		t.eq(
			true,
			n.exec_lua(function()
				return _G.bv._current() ~= nil
			end)
		)
	end)

	t.it("close() tears the view down without error", function()
		local ok = n.exec_lua(function()
			local view = _G.bv._current()
			local win = view.win
			local ok = pcall(function()
				view:close()
			end)
			return ok and _G.bv._current() == nil and not vim.api.nvim_win_is_valid(win)
		end)
		t.eq(true, ok)
	end)

	t.it("wiping the source buffer closes the view", function()
		local closed = n.exec_lua(function()
			local view = _G.bv._current()
			local win = view.win
			vim.cmd("wincmd l")
			vim.cmd("bwipeout!")
			vim.wait(1000, function()
				return _G.bv._current() == nil
			end)
			return _G.bv._current() == nil and not vim.api.nvim_win_is_valid(win)
		end)
		t.eq(true, closed)
	end)
end)
