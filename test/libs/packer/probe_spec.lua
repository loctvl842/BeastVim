local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

-- The update probe, against a fake `git` on PATH: a script that exits 0, exits 128, or sleeps.
t.describe("packer probe", function()
	t.before_each(function()
		h.clear()
		n.exec_lua(function()
			local root = vim.fn.tempname()
			vim.fn.mkdir(root .. "/bin", "p")
			_G.root = root
			_G.calls = {}
			--- Put a fake `git` first on PATH. `body` is the script text.
			_G.fake_git = function(body)
				local path = root .. "/bin/git"
				local f = assert(io.open(path, "w"))
				f:write("#!/bin/sh\n" .. body .. "\n")
				f:close()
				vim.uv.fs_chmod(path, tonumber("755", 8))
				vim.env.PATH = root .. "/bin:" .. (_G.orig_path or vim.env.PATH)
			end
			_G.orig_path = vim.env.PATH
			_G.probe = require("beast.libs.packer.probe")
			_G.record = function(name)
				return function(reachable, err)
					table.insert(_G.calls, { name = name, reachable = reachable, err = err ~= nil, fast = vim.in_fast_event() })
				end
			end
			--- A sleeping fake git that writes its pid, and a way to see whether that process is gone.
			_G.sleeper = function(tag)
				_G.fake_git("echo $$ >> " .. root .. "/" .. tag .. ".pid; exec sleep 7331")
			end
			--- Every pid the fake git of `tag` has written so far (one line per run).
			_G.pids = function(tag)
				local out = {}
				local f = io.open(root .. "/" .. tag .. ".pid")
				if f then
					for line in f:lines() do
						table.insert(out, tonumber(line))
					end
					f:close()
				end
				return out
			end
			_G.pid = function(tag)
				return _G.pids(tag)[1]
			end
			_G.alive = function(pid)
				return vim.uv.kill(pid, 0) == 0
			end
		end)
	end)

	t.after_each(function()
		n.exec_lua(function()
			_G.probe.cancel_all()
			vim.fn.delete(_G.root, "rf")
		end)
	end)

	t.it("reports a reachable remote once, off the fast event", function()
		t.eq(
			{ { name = "x", reachable = true, err = false, fast = false } },
			n.exec_lua(function()
				_G.fake_git("exit 0")
				_G.probe.start("x", "https://h/x", _G.record("x"))
				vim.wait(5000, function()
					return #_G.calls > 0
				end, 10)
				vim.wait(100)
				return _G.calls
			end)
		)
	end)

	t.it("reports an unreachable remote", function()
		t.eq(
			{ { name = "x", reachable = false, err = false, fast = false } },
			n.exec_lua(function()
				_G.fake_git("exit 128")
				_G.probe.start("x", "https://h/x", _G.record("x"))
				vim.wait(5000, function()
					return #_G.calls > 0
				end, 10)
				return _G.calls
			end)
		)
	end)

	t.it("does not block the editor while the remote is slow", function()
		t.eq(
			true,
			n.exec_lua(function()
				_G.sleeper("slow")
				local t0 = vim.uv.hrtime()
				_G.probe.start("x", "https://h/x", _G.record("x"))
				-- start() returns at once, with the process still running
				local started_fast = (vim.uv.hrtime() - t0) / 1e6 < 500
				vim.wait(5000, function()
					return _G.pid("slow") ~= nil
				end, 10)
				return started_fast and _G.alive(_G.pid("slow"))
			end)
		)
	end)

	t.it("cancel stops the process and the callback never runs", function()
		t.eq(
			{ gone = true, calls = 0 },
			n.exec_lua(function()
				_G.sleeper("slow")
				_G.probe.start("x", "https://h/x", _G.record("x"))
				vim.wait(5000, function()
					return _G.pid("slow") ~= nil
				end, 10)
				local pid = _G.pid("slow")
				_G.probe.cancel("x")
				local gone = vim.wait(5000, function()
					return not _G.alive(pid)
				end, 10)
				vim.wait(200)
				return { gone = gone, calls = #_G.calls }
			end)
		)
	end)

	t.it("starting again for the same plugin replaces the first check: one result, the first process stops", function()
		t.eq(
			{ first_gone = true, calls = { { name = "x", reachable = true, err = false, fast = false } } },
			n.exec_lua(function()
				_G.sleeper("first")
				_G.probe.start("x", "https://h/x", _G.record("x"))
				vim.wait(5000, function()
					return _G.pid("first") ~= nil
				end, 10)
				local pid = _G.pid("first")
				_G.fake_git("exit 0")
				_G.probe.start("x", "https://h/x", _G.record("x"))
				local first_gone = vim.wait(5000, function()
					return not _G.alive(pid)
				end, 10)
				vim.wait(5000, function()
					return #_G.calls > 0
				end, 10)
				vim.wait(200)
				return { first_gone = first_gone, calls = _G.calls }
			end)
		)
	end)

	t.it("cancel_all stops every running check", function()
		t.eq(
			{ started = 2, gone = true, calls = 0 },
			n.exec_lua(function()
				_G.sleeper("slow")
				_G.probe.start("a", "https://h/a", _G.record("a"))
				_G.probe.start("b", "https://h/b", _G.record("b"))
				vim.wait(5000, function()
					return #_G.pids("slow") >= 2
				end, 10)
				local pids = _G.pids("slow")
				_G.probe.cancel_all()
				local gone = vim.wait(5000, function()
					for _, pid in ipairs(pids) do
						if _G.alive(pid) then
							return false
						end
					end
					return true
				end, 20)
				vim.wait(200)
				return { started = #pids, gone = gone, calls = #_G.calls }
			end)
		)
	end)

	t.it("reports a check that could not run (no git) with an error", function()
		t.eq(
			{ { name = "x", reachable = false, err = true, fast = false } },
			n.exec_lua(function()
				vim.env.PATH = _G.root .. "/bin" -- an empty folder: no git anywhere
				_G.probe.start("x", "https://h/x", _G.record("x"))
				vim.wait(5000, function()
					return #_G.calls > 0
				end, 10)
				vim.wait(100)
				return _G.calls
			end)
		)
	end)
end)
