local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

-- Covers docs/dev-specs/git-live-signs.md: the signs follow `git add`, `commit` and `switch` run outside the
-- buffer. Phase 1 tests the per git dir watcher registry, phase 2 the signs themselves.
t.describe("git live signs", function()
	t.before_each(function()
		h.clear()
		n.exec_lua(function()
			-- A real repo with one committed file.
			local dir = vim.fn.resolve(vim.fn.tempname())
			vim.fn.mkdir(dir, "p")
			_G.sh = function(cmd, cwd)
				local res = vim.system({ "sh", "-c", cmd }, { cwd = cwd or dir }):wait()
				return res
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

		---@param ms integer
		local function settle(ms)
			n.exec_lua(function(m)
				vim.wait(m)
			end, ms)
		end

		t.it("two buffers of one git dir share one subscription", function()
			t.eq(
				1,
				n.exec_lua(function()
					return _G.live
				end)
			)
		end)

		t.it("a burst of git adds refreshes each buffer about once", function()
			n.exec_lua(function()
				_G.sh("for i in 1 2 3 4 5; do echo $i > g$i.txt; git add g$i.txt; done")
			end)
			settle(800)
			local calls = n.exec_lua(function()
				return { _G.calls[_G.bufs[1]] or 0, _G.calls[_G.bufs[2]] or 0 }
			end)
			t.eq(true, calls[1] >= 1 and calls[1] <= 2)
			t.eq(calls[1], calls[2])
		end)

		t.it("git commit refreshes", function()
			n.exec_lua(function()
				_G.sh("echo x >> f.txt && git add f.txt")
			end)
			settle(600)
			local before = n.exec_lua(function()
				return _G.calls[_G.bufs[1]] or 0
			end)
			n.exec_lua(function()
				_G.sh("git commit -qm two")
			end)
			settle(600)
			t.eq(
				true,
				n.exec_lua(function(b)
					return (_G.calls[_G.bufs[1]] or 0) > b
				end, before)
			)
		end)

		t.it("lock files and other git files do not refresh", function()
			n.exec_lua(function()
				vim.fn.writefile({}, _G.gitdir .. "/index.lock")
				vim.fn.writefile({ "msg" }, _G.gitdir .. "/COMMIT_EDITMSG")
			end)
			settle(600)
			t.eq(
				0,
				n.exec_lua(function()
					return _G.calls[_G.bufs[1]] or 0
				end)
			)
		end)

		t.it("the last buffer to leave closes the subscription", function()
			t.eq(
				{ 1, 0 },
				n.exec_lua(function()
					_G.watch.remove(_G.gitdir, _G.bufs[1])
					local after_first = _G.live
					_G.watch.remove(_G.gitdir, _G.bufs[2])
					return { after_first, _G.live }
				end)
			)
		end)

		t.it("a wiped buffer is skipped", function()
			n.exec_lua(function()
				vim.api.nvim_buf_delete(_G.bufs[2], { force = true })
				_G.sh("echo y > h.txt && git add h.txt")
			end)
			settle(600)
			t.eq(
				true,
				n.exec_lua(function()
					return (_G.calls[_G.bufs[1]] or 0) >= 1 and (_G.calls[_G.bufs[2]] or 0) == 0
				end)
			)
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
		---@return integer count
		local function sign_count(what)
			return n.exec_lua(function(w)
				local c = 0
				for _ in pairs(require("beast.libs.git")._get_state(_G.buf)[w]) do
					c = c + 1
				end
				return c
			end, what)
		end

		---@param what "line_signs"|"staged_line_signs"
		---@param want_empty boolean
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

		t.it("staging from Neovim ends with the right signs (scenario 5)", function()
			open_buffer()
			n.exec_lua(function()
				require("beast.libs.git").stage_hunk(_G.buf, 2)
			end)
			t.eq(true, wait_for("staged_line_signs", false))
			t.eq(true, wait_for("line_signs", true))
		end)

		t.it("wiping the buffer releases the subscription (scenario 8)", function()
			open_buffer()
			t.eq(
				1,
				n.exec_lua(function()
					return _G.live
				end)
			)
			n.exec_lua(function()
				vim.cmd("bwipeout! " .. _G.buf)
			end)
			t.eq(
				true,
				n.exec_lua(function()
					return vim.wait(2000, function()
						return _G.live == 0
					end)
				end)
			)
		end)
	end)
end)
