local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

-- Covers docs/dev-specs/git-live-signs.md: the signs follow `git add`, `commit` and `switch` run outside the
-- buffer. The registry tests exercise `git/watch.lua` alone, the signs tests an attached buffer.
t.describe("git live signs", function()
	t.before_each(function()
		h.clear()
		n.exec_lua(function()
			-- A real repo with one committed file.
			local dir = vim.fn.resolve(vim.fn.tempname())
			vim.fn.mkdir(dir, "p")
			_G.sh = function(cmd, cwd)
				return vim.system({ "sh", "-c", cmd }, { cwd = cwd or dir }):wait()
			end
			_G.repo_dir = dir
			_G.sh("git init -q && git config user.name t && git config user.email t@t")
			vim.fn.writefile({ "one", "two", "three" }, dir .. "/f.txt")
			_G.sh("git add . && git commit -qm init")
			-- Count the live subscriptions on the shared watcher.
			_G.live = 0
			local orig = Util.gitdir.watch
			Util.gitdir.watch = function(gd, fn)
				local unsub = orig(gd, fn)
				if not unsub then
					return unsub
				end
				_G.live = _G.live + 1
				return function()
					_G.live = _G.live - 1
					unsub()
				end
			end
		end)
	end)

	---@param ms integer
	local function settle(ms)
		n.exec_lua(function(m)
			vim.wait(m)
		end, ms)
	end

	t.describe("watcher registry", function()
		t.before_each(function()
			n.exec_lua(function()
				_G.calls = {}
				local watch = require("beast.libs.git.watch")
				local b1 = vim.api.nvim_create_buf(false, true)
				local b2 = vim.api.nvim_create_buf(false, true)
				_G.bufs = { b1, b2 }
				_G.watch = watch
				_G.gitdir = _G.repo_dir .. "/.git"
				local function refresh(b)
					_G.calls[b] = (_G.calls[b] or 0) + 1
				end
				watch.add(_G.gitdir, b1, refresh)
				watch.add(_G.gitdir, b2, refresh)
			end)
		end)

		---Wait until the first buffer was refreshed more than `above` times.
		---@param above integer
		---@return boolean
		local function wait_calls(above)
			return n.exec_lua(function(a)
				return vim.wait(3000, function()
					return (_G.calls[_G.bufs[1]] or 0) > a
				end)
			end, above)
		end

		---@return integer
		local function calls_of_first()
			return n.exec_lua(function()
				return _G.calls[_G.bufs[1]] or 0
			end)
		end

		---Events that predate the watch (the setup commit) must not count: let them pass, then zero the counters.
		local function quiet()
			settle(400)
			n.exec_lua(function()
				_G.calls = {}
			end)
		end

		t.it("two buffers of one git dir share one subscription", function()
			local live = n.exec_lua(function()
				return _G.live
			end)
			t.eq(1, live)
		end)

		t.it("a burst of git adds refreshes each buffer about once", function()
			quiet()
			n.exec_lua(function()
				_G.sh("for i in 1 2 3 4 5; do echo $i > g$i.txt; git add g$i.txt; done")
			end)
			t.eq(true, wait_calls(0))
			settle(500) -- let a straggler burst show up
			local first = calls_of_first()
			local second = n.exec_lua(function()
				return _G.calls[_G.bufs[2]] or 0
			end)
			-- Five git writes, at most two refreshes (a slow machine may split the burst once).
			t.eq(true, first >= 1 and first <= 2)
			t.eq(first, second)
		end)

		t.it("git commit refreshes", function()
			quiet()
			n.exec_lua(function()
				_G.sh("echo x >> f.txt && git add f.txt")
			end)
			t.eq(true, wait_calls(0))
			settle(400)
			local before = calls_of_first()
			n.exec_lua(function()
				_G.sh("git commit -qm two")
			end)
			t.eq(true, wait_calls(before))
		end)

		t.it("git switch refreshes through HEAD", function()
			quiet()
			n.exec_lua(function()
				_G.sh("git switch -q -c other")
			end)
			t.eq(true, wait_calls(0))
		end)

		t.it("lock files and other git files do not refresh", function()
			quiet()
			n.exec_lua(function()
				vim.fn.writefile({}, _G.gitdir .. "/index.lock")
				vim.fn.writefile({ "msg" }, _G.gitdir .. "/COMMIT_EDITMSG")
			end)
			settle(600)
			t.eq(0, calls_of_first())
		end)

		t.it("the last buffer to leave closes the subscription", function()
			local counts = n.exec_lua(function()
				_G.watch.remove(_G.gitdir, _G.bufs[1])
				local after_first = _G.live
				_G.watch.remove(_G.gitdir, _G.bufs[2])
				return { after_first, _G.live }
			end)
			t.eq({ 1, 0 }, counts)
		end)

		t.it("a git dir that vanished is still released", function()
			-- Added through a symlink: once the repo is deleted its real path is gone, so `remove` must use the key
			-- `add` stored and not recompute it.
			local live = n.exec_lua(function()
				local link = vim.fn.resolve(vim.fn.tempname()) .. "-link"
				vim.uv.fs_symlink(_G.gitdir, link)
				local b3 = vim.api.nvim_create_buf(false, true)
				_G.watch.add(link, b3, function() end)
				vim.fn.delete(_G.repo_dir, "rf")
				_G.watch.remove(link, b3)
				_G.watch.remove(_G.gitdir, _G.bufs[1])
				_G.watch.remove(_G.gitdir, _G.bufs[2])
				return _G.live
			end)
			t.eq(0, live)
		end)

		t.it("a wiped buffer is skipped", function()
			quiet()
			n.exec_lua(function()
				vim.api.nvim_buf_delete(_G.bufs[2], { force = true })
				_G.sh("echo y > h.txt && git add h.txt")
			end)
			t.eq(true, wait_calls(0))
			local second = n.exec_lua(function()
				return _G.calls[_G.bufs[2]] or 0
			end)
			t.eq(0, second)
		end)
	end)

	-- The signs themselves, on a real attached buffer.
	t.describe("signs", function()
		---@param cwd? string repo to open (defaults to the temp repo)
		local function open_buffer(cwd)
			n.exec_lua(function(dir)
				dir = dir ~= vim.NIL and dir or _G.repo_dir
				_G.dir = dir
				-- Edit before `setup`: setup attaches the loaded buffers, and an unnamed one would cache "not a repo".
				vim.cmd.edit(dir .. "/f.txt")
				_G.buf = vim.api.nvim_get_current_buf()
				local Git = require("beast.libs.git")
				Git.setup({ blame = { enabled = false } })
				vim.wait(3000, function()
					return Git._get_state(_G.buf) ~= nil
				end)
				-- Change line 2 in the buffer and on disk, so it is an unstaged hunk.
				vim.api.nvim_buf_set_lines(_G.buf, 1, 2, false, { "TWO" })
				vim.cmd.write()
				vim.wait(2000, function()
					return next(Git._get_state(_G.buf).line_signs) ~= nil
				end)
			end, cwd)
		end

		---@param what "line_signs"|"staged_line_signs"
		---@param want_empty boolean
		---@return boolean
		local function wait_for(what, want_empty)
			return n.exec_lua(function(w, empty)
				return vim.wait(3000, function()
					local st = require("beast.libs.git")._get_state(_G.buf)
					return (next(st[w]) == nil) == empty
				end)
			end, what, want_empty)
		end

		t.it("git add outside the buffer moves the line to the staged tier (scenario 1)", function()
			open_buffer()
			t.eq(true, wait_for("staged_line_signs", true))
			n.exec_lua(function()
				_G.sh("git add f.txt")
			end)
			t.eq(true, wait_for("staged_line_signs", false))
			t.eq(true, wait_for("line_signs", true))
		end)

		t.it("git commit clears the staged tier (scenario 2)", function()
			open_buffer()
			n.exec_lua(function()
				_G.sh("git add f.txt")
			end)
			t.eq(true, wait_for("staged_line_signs", false))
			n.exec_lua(function()
				_G.sh("git commit -qm two")
			end)
			t.eq(true, wait_for("staged_line_signs", true))
		end)

		t.it("a linked worktree behaves the same (scenario 4)", function()
			local wt = n.exec_lua(function()
				local path = vim.fn.resolve(vim.fn.tempname())
				_G.sh("git worktree add -q " .. path .. " -b wt")
				return path
			end)
			open_buffer(wt)
			n.exec_lua(function()
				_G.sh("git add f.txt", _G.dir)
			end)
			t.eq(true, wait_for("staged_line_signs", false))
		end)

		t.it("a submodule behaves the same (scenario 4)", function()
			local sub = n.exec_lua(function()
				local other = vim.fn.resolve(vim.fn.tempname())
				vim.fn.mkdir(other, "p")
				_G.sh("git init -q && git config user.name t && git config user.email t@t", other)
				vim.fn.writefile({ "one", "two", "three" }, other .. "/f.txt")
				_G.sh("git add . && git commit -qm sub", other)
				_G.sh("git -c protocol.file.allow=always submodule add -q " .. other .. " sub")
				return _G.repo_dir .. "/sub"
			end)
			open_buffer(sub)
			n.exec_lua(function()
				_G.sh("git add f.txt", _G.dir)
			end)
			t.eq(true, wait_for("staged_line_signs", false))
		end)

		t.it("staging from Neovim ends with the right signs and few refetches (scenario 5)", function()
			open_buffer()
			n.exec_lua(function()
				_G.fetches = 0
				local repo = require("beast.libs.git.repo")
				local orig = repo.get_base
				repo.get_base = function(...)
					_G.fetches = _G.fetches + 1
					return orig(...)
				end
				require("beast.libs.git").stage_hunk(_G.buf, 2)
			end)
			t.eq(true, wait_for("staged_line_signs", false))
			t.eq(true, wait_for("line_signs", true))
			-- The watcher fires after the lib's own refresh: at most a couple of extra index reads.
			settle(600)
			local fetches = n.exec_lua(function()
				return _G.fetches
			end)
			t.eq(true, fetches >= 1 and fetches <= 3)
		end)

		t.it("reloading the buffer keeps one subscription and the live update (scenario 3)", function()
			open_buffer()
			local live = n.exec_lua(function()
				vim.cmd("edit!")
				vim.wait(2000, function()
					return require("beast.libs.git")._get_state(_G.buf) ~= nil and _G.live == 1
				end)
				_G.sh("git add f.txt")
				return _G.live
			end)
			t.eq(1, live)
			t.eq(true, wait_for("staged_line_signs", false))
		end)

		t.it("wiping the buffer releases the subscription (scenario 8)", function()
			open_buffer()
			local before = n.exec_lua(function()
				return _G.live
			end)
			t.eq(1, before)
			n.exec_lua(function()
				vim.cmd("bwipeout! " .. _G.buf)
			end)
			local released = n.exec_lua(function()
				return vim.wait(2000, function()
					return _G.live == 0
				end)
			end)
			t.eq(true, released)
		end)
	end)
end)
