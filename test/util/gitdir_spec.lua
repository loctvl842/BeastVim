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
		_G.gd = { base = base, git = git }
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

t.describe("Util.gitdir.watch", function()
	t.before_each(function()
		h.clear()
		fixture()
		n.exec_lua(function()
			-- Child-side helpers: fs_event handles alive, and a recorder of the names reported.
			_G.gd.handles = function()
				local count = 0
				vim.uv.walk(function(handle)
					if handle:get_type() == "fs_event" and not handle:is_closing() then
						count = count + 1
					end
				end)
				return count
			end
			_G.gd.record = function(into)
				return function(name)
					into[name] = (into[name] or 0) + 1
				end
			end
			-- Change a tracked file and stage it, from "another terminal" (a separate git process).
			_G.gd.stage = function(repo)
				vim.fn.writefile({ tostring(vim.uv.hrtime()) }, repo .. "/a")
				_G.gd.git("-C", repo, "add", "a")
			end
		end)
	end)

	t.after_each(function()
		n.exec_lua(function()
			if _G.gd then
				vim.fn.delete(_G.gd.base, "rf")
			end
		end)
	end)

	t.it("reports index when a file is staged in a normal checkout, and never a lock file", function()
		local seen = n.exec_lua(function()
			local repo = _G.gd.base .. "/main"
			local seen = {}
			local unsub = Util.gitdir.watch(Util.gitdir.find(repo).git_dir, _G.gd.record(seen))
			_G.gd.stage(repo)
			vim.wait(3000, function()
				return seen.index ~= nil
			end, 10)
			unsub()
			return seen
		end)
		t.eq(true, seen.index ~= nil)
		for name in pairs(seen) do
			t.eq(false, vim.endswith(name, ".lock"))
		end
	end)

	t.it("reports index when a file is staged in a linked worktree", function()
		t.eq(
			true,
			n.exec_lua(function()
				local repo = _G.gd.base .. "/wt"
				local seen = {}
				local unsub = Util.gitdir.watch(Util.gitdir.find(repo).git_dir, _G.gd.record(seen))
				_G.gd.stage(repo)
				local ok = vim.wait(3000, function()
					return seen.index ~= nil
				end, 10)
				unsub()
				return ok
			end)
		)
	end)

	t.it("reports index when a file is staged in a submodule", function()
		t.eq(
			true,
			n.exec_lua(function()
				local repo = _G.gd.base .. "/main/sub"
				local seen = {}
				local unsub = Util.gitdir.watch(Util.gitdir.find(repo).git_dir, _G.gd.record(seen))
				vim.fn.writefile({ "changed" }, repo .. "/s")
				_G.gd.git("-C", repo, "add", "s")
				local ok = vim.wait(3000, function()
					return seen.index ~= nil
				end, 10)
				unsub()
				return ok
			end)
		)
	end)

	t.it("reports HEAD when a branch is switched in a linked worktree", function()
		t.eq(
			true,
			n.exec_lua(function()
				local repo = _G.gd.base .. "/wt"
				local seen = {}
				local unsub = Util.gitdir.watch(Util.gitdir.find(repo).git_dir, _G.gd.record(seen))
				_G.gd.git("-C", repo, "switch", "-qc", "y")
				local ok = vim.wait(3000, function()
					return seen.HEAD ~= nil
				end, 10)
				unsub()
				return ok
			end)
		)
	end)

	t.it("does not report a change in another worktree of the same project", function()
		t.eq(
			true,
			n.exec_lua(function()
				local seen = {}
				local unsub = Util.gitdir.watch(Util.gitdir.find(_G.gd.base .. "/wt").git_dir, _G.gd.record(seen))
				_G.gd.stage(_G.gd.base .. "/main")
				vim.wait(500, function()
					return false
				end, 10)
				unsub()
				return seen.index == nil
			end)
		)
	end)

	t.it("shares one handle between subscribers and closes it with the last one", function()
		local r = n.exec_lua(function()
			local repo = _G.gd.base .. "/main"
			local git_dir = Util.gitdir.find(repo).git_dir
			local before = _G.gd.handles()
			local a, b = {}, {}
			local unsub_a = Util.gitdir.watch(git_dir, _G.gd.record(a))
			local unsub_b = Util.gitdir.watch(git_dir, _G.gd.record(b))
			local out = { shared = _G.gd.handles() - before }

			unsub_a()
			_G.gd.stage(repo)
			out.b_still_fires = vim.wait(3000, function()
				return b.index ~= nil
			end, 10)
			out.a_silent = a.index == nil

			unsub_b()
			unsub_b() -- idempotent
			vim.wait(500, function()
				return _G.gd.handles() == before
			end, 10)
			out.closed = _G.gd.handles() == before
			return out
		end)
		t.eq(1, r.shared)
		t.eq(true, r.b_still_fires)
		t.eq(true, r.a_silent)
		t.eq(true, r.closed)
	end)

	t.it("returns false and leaves no handle when the dir cannot be watched", function()
		local r = n.exec_lua(function()
			local before = _G.gd.handles()
			local result = Util.gitdir.watch(_G.gd.base .. "/does-not-exist", function() end)
			vim.wait(500, function()
				return _G.gd.handles() == before
			end, 10)
			return { result = result, leaked = _G.gd.handles() - before }
		end)
		t.eq(false, r.result)
		t.eq(0, r.leaked)
	end)
end)
