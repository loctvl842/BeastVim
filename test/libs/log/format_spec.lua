local L = require("test.libs.log.helpers.log")
local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

t.describe("log format", function()
	t.it("writes time, pid, level, lib, call site, message and context on one line", function()
		local path = L.start()
		n.exec_lua(function()
			Log.get("finder").info("picker opened", { source = "git_files", n = 120, ok = true })
		end)
		local entries = L.entries(path)
		t.eq(1, #entries)
		t.matches("^%d%d%d%d%-%d%d%-%d%dT%d%d:%d%d:%d%d%.%d%d%dZ pid=%d+ I finder  %S+:%d+  picker opened  n=120 ok=true source=git_files$", entries[1])
	end)

	t.it("stamps UTC time", function()
		local path = L.start()
		n.exec_lua(function()
			Log.get("finder").info("now")
		end)
		local stamp = L.entries(path)[1]:match("^(%S+)")
		local now = os.time()
		local ok = false
		for _, at in ipairs({ now - 5, now, now + 5 }) do
			ok = ok or stamp:sub(1, 13) == os.date("!%Y-%m-%dT%H", at)
		end
		t.ok(ok, "UTC hour", stamp)
		t.eq("Z", stamp:sub(-1))
	end)

	t.it("reports the line of the lib's call, not of the logger", function()
		local path = L.start()
		n.exec_lua(function()
			local dir = vim.fn.tempname()
			vim.fn.mkdir(dir, "p")
			vim.fn.writefile({ "local log = Log.get('caller')", "return function()", "\tlog.warn('from caller')", "end" }, dir .. "/caller.lua")
			dofile(dir .. "/caller.lua")()
		end)
		t.matches(" W caller  caller%.lua:3  from caller$", L.entries(path)[1])
	end)

	t.it("shows a path relative to the config directory", function()
		local path = L.start()
		n.exec_lua(function()
			local root = vim.fn.stdpath("config")
			vim.fn.mkdir(root .. "/lua/x", "p")
			vim.fn.writefile({ "return function() Log.get('x').info('inside config') end" }, root .. "/lua/x/mod.lua")
			dofile(root .. "/lua/x/mod.lua")()
		end)
		t.matches(" I x +lua/x/mod%.lua:1  inside config$", L.entries(path)[1])
	end)

	t.it("shows ? for a call through pcall, and the chunk name for code without a file", function()
		local path = L.start()
		n.exec_lua(function()
			local log = Log.get("finder")
			pcall(log.warn, "via pcall")
			load("local log = ...; log.warn('from chunk')", "=my-chunk")(log)
			-- an unnamed chunk: its source is the code itself, which must not leak into the entry
			load("local log = ...; log.warn('from string')\nlocal x = 1")(log)
		end)
		local entries = L.entries(path)
		t.eq(3, #entries)
		t.matches(" W finder +%?:0  via pcall$", entries[1])
		t.matches(" W finder +my%-chunk:1  from chunk$", entries[2])
		t.matches(" W finder +%[string \"local log = %.%.%.; log%.warn%('from string'%)%.%.%.\"%]:1  from string$", entries[3])
	end)

	t.it("reports the caller of a function that tail-calls the logger", function()
		local path = L.start()
		n.exec_lua(function()
			local log = Log.get("finder")
			local function tail()
				return log.warn("tail") -- a tail call: this frame is gone, so the site is the caller
			end
			local function caller()
				tail()
				return nil
			end
			caller()
		end)
		-- the caller's line, not the line with `return log.warn`: documented in DEVELOPMENT.md
		local entry = L.entries(path)[1]
		t.matches("  tail$", entry)
		t.ok(entry:match("%S+:(%d+)  tail$") ~= nil, "a line number", entry)
	end)

	t.it("renders context with sorted keys and quotes values that need it", function()
		local path = L.start()
		n.exec_lua(function()
			Log.get("finder").info("ctx", { b = "has space", a = 1, c = 'say "hi"', d = { 1, 2 }, e = "plain/path.lua", f = "back\\slash" })
		end)
		t.matches('  ctx  a=1 b="has space" c="say \\"hi\\"" d={ 1, 2 } e=plain/path%.lua f="back\\\\slash"$', L.entries(path)[1])
	end)

	t.it("inspects a non-string message and extra arguments", function()
		local path = L.start()
		n.exec_lua(function()
			Log.get("finder").info({ 1 }, nil, "extra", 7)
		end)
		t.matches('  { 1 }  "extra"  7$', L.entries(path)[1])
	end)

	t.it("keeps a multi-line error on continuation lines that start with a tab", function()
		local path = L.start()
		n.exec_lua(function()
			Log.get("finder").error("fn failed", { err = "E5108: boom\nstack traceback:\n\t[C]: in ?" })
		end)
		local lines = L.lines(path)
		local first
		for i, line in ipairs(lines) do
			if line:match(" E finder ") then
				first = i
			end
		end
		t.ok(first ~= nil, "entry written", first)
		t.eq('"E5108: boom', lines[first]:match('err=("E5108: boom)$'))
		t.eq("\tstack traceback:", lines[first + 1])
		t.eq('\t\t[C]: in ?"', lines[first + 2])
	end)

	t.it("writes nothing but entries: no [START] marker per lib, so no local-time line in a UTC log", function()
		local path = L.start({ setup = { level = "debug" } })
		n.exec_lua(function()
			Log.get("finder").info("one")
			Log.get("git").info("two")
			Log.get("lsp").info("three")
		end)
		for _, line in ipairs(L.lines(path)) do
			t.matches("^%d%d%d%d%-%d%d%-%d%dT%d%d:%d%d:%d%d%.%d%d%dZ pid=%d+ ", line)
		end
	end)

	t.it("writes lines of every lib to one beast.log", function()
		local path = L.start({ setup = { level = "debug" } })
		n.exec_lua(function()
			Log.get("finder").info("one")
			Log.get("git").debug("two")
			Log.get("finder").warn("three")
		end)
		local entries = L.entries(path)
		t.eq(3, #entries)
		t.matches(" I finder ", entries[1])
		t.matches(" D git ", entries[2])
		t.matches(" W finder ", entries[3])
		t.eq({ "beast.log" }, vim.fn.readdir(vim.fs.dirname(path)))
	end)
end)

t.describe("log entry size", function()
	t.it("writes a 100 KB error whole on one line", function()
		local path = L.start()
		n.exec_lua(function()
			Log.get("finder").error("big", { err = string.rep("x", 100000) })
		end)
		local entries = L.entries(path)
		t.eq(1, #entries)
		t.eq(100000, #entries[1]:match("err=(x+)$"))
	end)

	t.it("cuts an entry beyond max_entry and says so", function()
		local path = L.start({ setup = { max_entry = 5000 } })
		n.exec_lua(function()
			Log.get("finder").error("big", { err = string.rep("x", 20000) })
			Log.get("finder").error("small")
		end)
		local entries = L.entries(path)
		t.eq(2, #entries)
		t.eq(5000 - 1, #entries[1]) -- the newline is not part of the line
		t.matches("%.%.%.%[truncated%]$", entries[1])
		t.matches("  small$", entries[2])
	end)

	t.it("can be written from a fast event, short and long", function()
		local path = L.start()
		n.exec_lua(function()
			local log = Log.get("finder")
			local timer = assert(vim.uv.new_timer())
			timer:start(1, 0, function()
				assert(vim.in_fast_event())
				log.warn("short from timer")
				log.error("long from timer", { err = string.rep("y", 6000) })
				timer:close()
			end)
			vim.wait(500, function()
				return timer:is_closing()
			end)
		end)
		local entries = L.entries(path)
		t.eq(2, #entries)
		t.matches("  short from timer$", entries[1])
		t.eq(6000, #entries[2]:match("err=(y+)$"))
	end)

	t.it("keeps every entry intact when four nvims append at once", function()
		local state = vim.fn.tempname()
		local path = L.start({ dir = state })
		local script = vim.fn.tempname() .. ".lua"
		local f = assert(io.open(script, "w"))
		f:write([[
			vim.opt.runtimepath:prepend(vim.fn.getcwd())
			local id = os.getenv("ID")
			Log = require("beast.libs.log")
			Log.setup({ spam = { burst = 0 }, max_entry = 2 * 1024 * 1024, rotate = false })
			local log = Log.get("multi")
			for _, spec in ipairs({ { 3900, 300 }, { 4200, 100 }, { 20000, 50 }, { 200000, 20 }, { 1000000, 5 } }) do
				for _ = 1, spec[2] do
					log.error("e", { err = string.rep(id, spec[1]) })
				end
			end
		]])
		f:close()
		local procs = {}
		for _, id in ipairs({ "a", "b", "c", "d" }) do
			procs[#procs + 1] = vim.system(
				{ vim.v.progpath, "--headless", "--clean", "-l", script },
				{ env = { ID = id, XDG_STATE_HOME = state }, cwd = vim.uv.cwd() }
			)
		end
		for _, p in ipairs(procs) do
			t.eq(0, p:wait(60000).code)
		end
		local seen = {}
		for _, entry in ipairs(L.entries(path)) do
			local err = entry:match(" E multi +%S+:%d+  e  err=(%a+)$")
			t.ok(err, "intact entry", entry:sub(1, 120))
			t.ok(not err:find("[^" .. err:sub(1, 1) .. "]"), "one writer per entry", err:sub(1, 20))
			local key = err:sub(1, 1) .. #err
			seen[key] = (seen[key] or 0) + 1
		end
		for _, id in ipairs({ "a", "b", "c", "d" }) do
			t.eq(300, seen[id .. 3900])
			t.eq(100, seen[id .. 4200]) -- just over the 4096-byte stdio buffer
			t.eq(50, seen[id .. 20000])
			t.eq(20, seen[id .. 200000])
			t.eq(5, seen[id .. 1000000])
		end
	end)
end)

t.describe("log spam control", function()
	t.it("keeps the first 5 entries of one call site within a window", function()
		local path = L.start()
		n.exec_lua(function()
			local log = Log.get("finder")
			for _ = 1, 1000 do
				log.error("same")
			end
		end)
		t.eq(5, #L.entries(path))
	end)

	t.it("writes a suppressed summary when the same call site fires after the window", function()
		local path = L.start({ setup = { spam = { window_ms = 100 } } })
		n.exec_lua(function()
			local log = Log.get("finder")
			for i = 1, 2 do
				for _ = 1, 20 do
					log.error("same")
				end
				if i == 1 then
					vim.wait(150)
				end
			end
		end)
		local entries = L.entries(path)
		-- window 1: 5 kept; window 2 starts with the summary of 15, then 5 kept
		t.eq(11, #entries)
		t.matches("  suppressed  dropped=15 key=finder:%S+:%d+$", entries[6])
	end)

	t.it("flushes pending summaries on VimLeavePre", function()
		local path = L.start()
		n.exec_lua(function()
			local log = Log.get("finder")
			for _ = 1, 20 do
				log.error("same")
			end
			vim.api.nvim_exec_autocmds("VimLeavePre", {})
		end)
		local entries = L.entries(path)
		t.eq(6, #entries)
		t.matches("  suppressed  dropped=15 key=", entries[6])
	end)

	t.it("does not let one call site's spam affect another", function()
		local path = L.start()
		n.exec_lua(function()
			local log = Log.get("finder")
			for _ = 1, 50 do
				log.error("noisy")
			end
			log.error("other site")
		end)
		local entries = L.entries(path)
		t.eq(6, #entries)
		t.matches("  other site$", entries[6])
	end)

	t.it("is off when burst is 0", function()
		local path = L.start({ setup = { spam = { burst = 0 } } })
		n.exec_lua(function()
			local log = Log.get("finder")
			for _ = 1, 30 do
				log.error("same")
			end
		end)
		t.eq(30, #L.entries(path))
	end)
end)
