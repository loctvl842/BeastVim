local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

---Child-side: build real git layouts under a tempdir and publish them in `_G.gd`:
---`main` (normal checkout, with a `deep/er` folder), `wt` (linked worktree of main),
---`sub` (submodule of main, relative `gitdir:`), `plain` (no git), `dangling` (`.git` file to nowhere).
local function fixture()
	n.exec_lua(function()
		local base = vim.fn.resolve(vim.fn.tempname())
		local function git(...)
			local out = vim.fn.system({
				"git",
				"-c",
				"user.name=t",
				"-c",
				"user.email=t@t",
				"-c",
				"protocol.file.allow=always",
				...,
			})
			assert(vim.v.shell_error == 0, out)
		end
		vim.fn.mkdir(base .. "/main/deep/er", "p")
		vim.fn.mkdir(base .. "/origin", "p")
		vim.fn.writefile({ "x" }, base .. "/main/a")
		vim.fn.writefile({ "x" }, base .. "/origin/s")
		git("-C", base .. "/main", "init", "-q")
		git("-C", base .. "/main", "add", ".")
		git("-C", base .. "/main", "commit", "-qm", "i")
		git("-C", base .. "/origin", "init", "-q")
		git("-C", base .. "/origin", "add", ".")
		git("-C", base .. "/origin", "commit", "-qm", "i")
		git("-C", base .. "/main", "submodule", "add", "-q", base .. "/origin", "sub")
		git("-C", base .. "/main", "worktree", "add", "-q", base .. "/wt", "-b", "x")
		vim.fn.mkdir(base .. "/plain/inner", "p")
		vim.fn.mkdir(base .. "/dangling", "p")
		vim.fn.writefile({ "gitdir: " .. base .. "/nowhere" }, base .. "/dangling/.git")
		_G.gd = { base = base }
	end)
end

t.describe("Util.gitdir.find", function()
	t.before_each(function()
		h.clear()
		fixture()
	end)

	t.after_each(function()
		n.exec_lua(function()
			if _G.gd then
				vim.fn.delete(_G.gd.base, "rf")
			end
		end)
	end)

	---@return { root: string, git_dir: string }?
	local function find(rel)
		return n.exec_lua(function(r)
			return Util.gitdir.find(_G.gd.base .. "/" .. r)
		end, rel)
	end

	local function real(rel)
		return n.exec_lua(function(r)
			return vim.uv.fs_realpath(_G.gd.base .. "/" .. r)
		end, rel)
	end

	t.it("finds a normal checkout from a folder deep inside it", function()
		local got = find("main/deep/er")
		t.eq(real("main"), got.root)
		t.eq(real("main/.git"), got.git_dir)
	end)

	t.it("follows the gitdir file of a linked worktree to its own git dir", function()
		local got = find("wt")
		t.eq(real("wt"), got.root)
		t.eq(real("main/.git/worktrees/wt"), got.git_dir)
	end)

	t.it("follows the relative gitdir file of a submodule", function()
		local got = find("main/sub")
		t.eq(real("main/sub"), got.root)
		t.eq(real("main/.git/modules/sub"), got.git_dir)
	end)

	t.it("returns nil for a folder outside any repository", function()
		t.eq(nil, find("plain/inner"))
	end)

	t.it("skips a .git file that points nowhere", function()
		t.eq(nil, find("dangling"))
	end)

	t.it("returns nil for an empty directory", function()
		t.eq(
			nil,
			n.exec_lua(function()
				return Util.gitdir.find("")
			end)
		)
	end)
end)
