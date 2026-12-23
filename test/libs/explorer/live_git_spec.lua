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

	---Wait (child side) until a `git refresh done` entry beyond the first `seen` ones is logged.
	local function wait_refresh(seen)
		return n.exec_lua(function(count)
			return vim.wait(3000, function()
				return #_G.fx.logged("git refresh done") > count
			end, 10)
		end, seen)
	end

	local function refreshes()
		return n.exec_lua(function()
			return #_G.fx.logged("git refresh done")
		end)
	end

	t.describe("directory watcher", function()
		t.it("refreshes the badges when a file is created, with no focus event", function()
			setup({ git = true })
			commit_all()
			open()
			t.eq(true, wait_refresh(0))
			local seen = refreshes()
			n.exec_lua(function()
				vim.fn.writefile({ "x" }, _G.fx.root .. "/new.lua")
			end)
			t.eq(true, wait_refresh(seen))
			local kind = n.exec_lua(function()
				local st = _G.fx.state.git.status[_G.fx.root .. "/new.lua"]
				return st and st.kind
			end)
			t.eq("untracked", kind)
		end)
	end)

	---Child side: the git status entry (`{ kind, phase }`) for a project file, or nil.
	local function status_of(name)
		return n.exec_lua(function(f)
			return _G.fx.state.git.status and _G.fx.state.git.status[_G.fx.root .. "/" .. f]
		end, name)
	end

	---Run a git command in the fixture project (child side).
	local function git(...)
		n.exec_lua(function(...)
			_G.fx.git(...)
		end, ...)
	end

	---Open on a repo whose c.lua is modified, and wait for the first refresh to settle.
	local function open_modified()
		setup({ git = true })
		commit_all()
		n.exec_lua(function()
			vim.fn.writefile({ "changed" }, _G.fx.root .. "/c.lua")
		end)
		open()
		t.eq(true, wait_refresh(0))
		return refreshes()
	end

	t.describe("directory watcher edits", function()
		t.it("marks an edited tracked file and a deleted one", function()
			setup({ git = true })
			commit_all()
			open()
			t.eq(true, wait_refresh(0))
			local seen = refreshes()
			n.exec_lua(function()
				vim.fn.writefile({ "changed" }, _G.fx.root .. "/c.lua")
			end)
			t.eq(true, wait_refresh(seen))
			t.eq("modified", status_of("c.lua").kind)
			seen = refreshes()
			n.exec_lua(function()
				vim.fn.delete(_G.fx.root .. "/c.lua")
			end)
			t.eq(true, wait_refresh(seen))
			t.eq("deleted", status_of("c.lua").kind)
		end)
	end)

	t.describe("git directory watcher", function()
		t.it("updates the markers on git add and git restore --staged, with no change to the files", function()
			local seen = open_modified()
			local unstaged = status_of("c.lua").phase
			git("add", "c.lua")
			t.eq(true, wait_refresh(seen))
			local staged = status_of("c.lua").phase
			t.eq(false, staged == unstaged)
			seen = refreshes()
			git("restore", "--staged", "c.lua")
			t.eq(true, wait_refresh(seen))
			t.eq(unstaged, status_of("c.lua").phase)
		end)

		t.it("clears the marker on git commit", function()
			local seen = open_modified()
			git("add", "c.lua")
			t.eq(true, wait_refresh(seen))
			seen = refreshes()
			git("commit", "-qm", "wip")
			t.eq(true, wait_refresh(seen))
			t.eq(nil, status_of("c.lua"))
		end)

		t.it("refreshes on a branch switch", function()
			local seen = open_modified()
			git("checkout", "-qb", "feature")
			t.eq(true, wait_refresh(seen))
		end)

		t.it("does not refresh again by itself: one change gives one refresh", function()
			local seen = open_modified()
			git("add", "c.lua")
			t.eq(true, wait_refresh(seen))
			vim.uv.sleep(1500)
			-- One refresh for the change (git may split it over two debounce windows); the explorer's own
			-- status must not have caused a chain of more.
			t.eq(true, refreshes() <= seen + 2)
		end)

		t.it("keeps working after the explorer is closed and reopened", function()
			local seen = open_modified()
			n.exec_lua(function()
				_G.fx.explorer.close()
			end)
			t.eq(0, n.exec_lua("return vim.tbl_count(_G.fx.state.watchers)"))
			open()
			t.eq(true, wait_refresh(seen))
			seen = refreshes()
			git("add", "c.lua")
			t.eq(true, wait_refresh(seen))
		end)

		t.it("stops the watchers when the explorer window is closed directly", function()
			open_modified()
			n.exec_lua(function()
				vim.api.nvim_win_close(_G.fx.state.view.win, true)
			end)
			t.eq(1, n.exec_lua("return #_G.fx.logged('git watcher stopped')"))
			t.eq(0, n.exec_lua("return vim.tbl_count(_G.fx.state.watchers)"))
		end)

		t.it("moves the watchers to the new root when the explorer is re-rooted", function()
			open_modified()
			local logged = n.exec_lua(function()
				_G.fx.explorer.open(_G.fx.base .. "/proj-old")
				return {
					stopped = _G.fx.logged("git watcher stopped")[1].ctx.path,
					started = _G.fx.logged("git watcher started")[2].ctx.path,
				}
			end)
			local base = n.exec_lua("return _G.fx.base")
			t.eq(base .. "/proj", logged.stopped)
			t.eq(base .. "/proj-old", logged.started)
		end)

		t.it("starts nothing outside a git repository", function()
			setup()
			open()
			local keys = n.exec_lua(function()
				local out = {}
				for k in pairs(_G.fx.state.watchers) do
					if k:sub(1, 1) ~= "/" then
						out[#out + 1] = k
					end
				end
				return out
			end)
			t.eq({}, keys)
		end)

		t.it("logs a warning and still opens when the watcher cannot start", function()
			setup({ git = true })
			commit_all()
			local r = n.exec_lua(function()
				local new = vim.uv.new_fs_event
				vim.uv.new_fs_event = function()
					return nil, "EMFILE"
				end
				_G.fx.explorer.open(_G.fx.root)
				vim.uv.new_fs_event = new
				return { valid = _G.fx.state.view:is_valid(), warned = #_G.fx.logged("watch failed", "warn") > 0 }
			end)
			t.eq(true, r.valid)
			t.eq(true, r.warned)
		end)
	end)

	---Child side: point the fixture at a second checkout of the committed project, where `.git` is a
	---file: a linked worktree (`kind = "worktree"`) or a submodule (`kind = "submodule"`).
	local function relink(kind)
		n.exec_lua(function(k)
			local fx = _G.fx
			local dir = fx.base .. "/" .. k
			if k == "worktree" then
				fx.git("worktree", "add", "-q", dir, "-b", "linked")
			else
				local origin = fx.base .. "/origin"
				vim.fn.mkdir(origin, "p")
				vim.fn.writefile({ "x" }, origin .. "/c.lua")
				vim.fn.system({ "git", "-C", origin, "init", "-q" })
				vim.fn.system({ "git", "-C", origin, "add", "." })
				vim.fn.system({ "git", "-C", origin, "-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "i" })
				fx.git("-c", "protocol.file.allow=always", "submodule", "add", "-q", origin, k)
				dir = fx.root .. "/" .. k
			end
			assert(vim.fn.filereadable(dir .. "/.git") == 1, "expected .git to be a file")
			fx.root = dir
			fx.git = function(...)
				local out = vim.fn.system({ "git", "-C", dir, "-c", "user.name=t", "-c", "user.email=t@t", ... })
				assert(vim.v.shell_error == 0, out)
				return out
			end
		end, kind)
	end

	for _, kind in ipairs({ "worktree", "submodule" }) do
		t.describe("git directory watcher in a " .. kind, function()
			---Open the explorer on the linked checkout with c.lua modified, and wait for the first refresh.
			local function open_linked()
				setup({ git = true })
				commit_all()
				relink(kind)
				n.exec_lua(function()
					vim.fn.writefile({ "changed" }, _G.fx.root .. "/c.lua")
				end)
				open()
				t.eq(true, wait_refresh(0))
				return refreshes()
			end

			t.it("updates the markers on git add and git commit, with no focus event", function()
				local seen = open_linked()
				local unstaged = status_of("c.lua").phase
				git("add", "c.lua")
				t.eq(true, wait_refresh(seen))
				t.eq(false, status_of("c.lua").phase == unstaged)
				seen = refreshes()
				git("commit", "-qm", "wip")
				t.eq(true, wait_refresh(seen))
				t.eq(nil, status_of("c.lua"))
			end)

			t.it("refreshes on a branch switch", function()
				local seen = open_linked()
				git("checkout", "-qb", "feature")
				t.eq(true, wait_refresh(seen))
			end)

			t.it("stops watching when the explorer closes", function()
				open_linked()
				n.exec_lua(function()
					_G.fx.explorer.close()
				end)
				t.eq(1, n.exec_lua("return #_G.fx.logged('git watcher stopped')"))
				local seen = refreshes()
				git("add", "c.lua")
				vim.uv.sleep(700)
				t.eq(seen, refreshes())
			end)
		end)
	end

	-- libuv's recursive watch exists on macOS and Windows only; elsewhere the root is watched alone.
	local recursive = vim.tbl_contains({ "Darwin", "Windows_NT" }, vim.uv.os_uname().sysname)

	t.describe("tree watcher", function()
		if recursive then
			t.it("updates the markers for an edit inside a collapsed folder", function()
				setup({ git = true })
				commit_all()
				open()
				t.eq(true, wait_refresh(0))
				local seen = refreshes()
				local expanded = n.exec_lua(function()
					return _G.fx.state.tree.nodes[_G.fx.root .. "/src"].expanded
				end)
				t.eq(false, expanded)
				n.exec_lua(function()
					vim.fn.writefile({ "changed" }, _G.fx.root .. "/src/a.lua")
				end)
				t.eq(true, wait_refresh(seen))
				t.eq("modified", status_of("src/a.lua").kind)
				t.eq(
					"modified",
					n.exec_lua(function()
						return _G.fx.state.git.dir_status[_G.fx.root .. "/src"].kind
					end)
				)
			end)
		end

		t.it("refreshes once for a burst of writes", function()
			setup({ git = true })
			commit_all()
			open()
			t.eq(true, wait_refresh(0))
			local started = n.exec_lua("return #_G.fx.logged('git refresh start')")
			n.exec_lua(function()
				for i = 1, 40 do
					vim.fn.writefile({ "x" }, _G.fx.root .. "/burst" .. i .. ".lua")
				end
			end)
			t.eq(true, wait_refresh(refreshes()))
			vim.uv.sleep(800)
			local after = n.exec_lua("return #_G.fx.logged('git refresh start')")
			-- Not one per file: the filesystem may split a burst into two debounce windows at most.
			t.eq(true, after - started <= 2)
		end)

		-- Without a recursive watcher nothing reports a write inside a subdirectory, so there is nothing to ignore.
		local ignored_it = recursive and t.it or function(_, _) end
		ignored_it("ignores writes inside an ignored directory", function()
			setup({ git = true })
			n.exec_lua(function()
				_G.fx.write(_G.fx.root .. "/build/old.o")
				vim.fn.writefile({ "build/" }, _G.fx.root .. "/.gitignore")
			end)
			commit_all()
			open()
			t.eq(true, wait_refresh(0))
			t.eq(true, n.exec_lua("return require('beast.libs.explorer.git').is_ignored(_G.fx.root .. '/build/new.o')"))
			local seen = refreshes()
			n.exec_lua(function()
				vim.fn.writefile({ "x" }, _G.fx.root .. "/build/new.o")
			end)
			vim.uv.sleep(1000)
			t.eq(seen, refreshes())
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
