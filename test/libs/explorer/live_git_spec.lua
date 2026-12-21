local h = require("test.helper")
local t = require("test.testutil")
local n = h.n
local fixture = require("test.libs.explorer.fixture")
local setup, open = fixture.setup, fixture.open

---Run git in the fixture project (child side).
local GIT = [[
	function _G.fx.git(...)
		local cmd = { "git", "-C", _G.fx.root, "-c", "user.name=t", "-c", "user.email=t@t", ... }
		local out = vim.fn.system(cmd)
		assert(vim.v.shell_error == 0, out)
		return out
	end
]]

---Child-side: commit the fixture files so the repo has a HEAD.
local function commit_all()
	n.exec_lua(GIT)
	n.exec_lua(function()
		_G.fx.git("add", ".")
		_G.fx.git("commit", "-qm", "init")
	end)
end

t.describe("explorer live git", function()
	t.before_each(function()
		h.clear()
	end)

	t.after_each(function()
		n.exec_lua(function()
			if _G.fx then
				_G.fx.explorer.close()
				vim.fn.delete(_G.fx.base, "rf")
			end
		end)
	end)

	t.describe("read-only status", function()
		t.it("runs every status without optional locks", function()
			setup({ git = true })
			commit_all()
			local cmds = n.exec_lua(function()
				local calls = {}
				local system = vim.system
				vim.system = function(cmd, ...)
					calls[#calls + 1] = cmd
					return system(cmd, ...)
				end
				local git = require("beast.libs.explorer.git")
				_G.fx.explorer.open(_G.fx.root)
				git.refresh()
				git.refresh({ file = _G.fx.root .. "/c.lua" })
				vim.wait(2000, function()
					return #_G.fx.logged("git refresh done") > 0
				end, 10)
				vim.system = system
				return calls
			end)
			local seen = 0
			for _, cmd in ipairs(cmds) do
				if vim.tbl_contains(cmd, "status") then
					seen = seen + 1
					t.eq(true, vim.tbl_contains(cmd, "--no-optional-locks"))
				end
			end
			t.eq(true, seen >= 2)
		end)

		t.it("leaves .git/index untouched even when a file is stat-dirty", function()
			setup({ git = true })
			commit_all()
			local r = n.exec_lua(function()
				-- Stat-dirty: same content, newer mtime. A plain `git status` re-stamps and rewrites the index.
				vim.wait(1100)
				local c = _G.fx.root .. "/c.lua"
				vim.uv.fs_utime(c, os.time(), os.time())
				local index = _G.fx.root .. "/.git/index"
				local before = vim.uv.fs_stat(index)
				_G.fx.explorer.open(_G.fx.root)
				vim.wait(3000, function()
					return #_G.fx.logged("git refresh done") > 0
				end, 10)
				vim.wait(200)
				local after = vim.uv.fs_stat(index)
				return {
					ino = before.ino == after.ino,
					mtime = before.mtime.sec == after.mtime.sec and before.mtime.nsec == after.mtime.nsec,
					size = before.size == after.size,
				}
			end)
			t.eq(true, r.ino)
			t.eq(true, r.mtime)
			t.eq(true, r.size)
		end)
	end)
end)
