local L = require("test.log.helpers.log")
local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

local DAY = 86400

---@param path string
---@param text string
local function write(path, text)
	local f = assert(io.open(path, "w"))
	f:write(text)
	f:close()
end

---@param path string
---@return string?
local function read(path)
	local f = io.open(path, "r")
	local text = f and f:read("*a")
	if f then
		f:close()
	end
	return text
end

---@param path string
---@return string
local function gunzip(path)
	return vim.system({ "gzip", "-dc", path }):wait().stdout
end

---Back-date a file.
---@param path string
---@param days number
local function age(path, days)
	local at = os.time() - days * DAY
	assert(vim.uv.fs_utime(path, at, at))
end

---Run one rotation in the child and wait for it.
---@return { finished: boolean, rotated: { archive: string, bytes: integer }? }
local function rotate()
	return n.exec_lua(function()
		local finished, result
		require("beast.log.rotate").run(Log.get("log"), function(rotated)
			finished, result = true, rotated
		end)
		vim.wait(15000, function()
			return finished
		end, 5)
		return { finished = finished, rotated = result }
	end)
end

---A child Nvim that does not rotate by itself; `rotate()` does it on demand.
---@param setup? table
---@param env? table<string, string>
---@return string path, string dir
local function start(setup, env)
	local path = L.start({ env = env, setup = vim.tbl_extend("force", { rotate = false, rotate_size = 1000 }, setup or {}) })
	return path, vim.fs.dirname(path)
end

t.describe("log rotation", function()
	t.it("does nothing while the file is small", function()
		local path, dir = start()
		write(path, "small\n")
		local result = rotate()
		t.eq(true, result.finished)
		t.eq(nil, result.rotated)
		t.eq("small\n", read(path))
		t.eq({ "beast.log" }, vim.fn.readdir(dir))
	end)

	t.it("archives a big file as beast.log-1.gz and empties the live file", function()
		local path, dir = start()
		local content = string.rep("line\n", 400)
		write(path, content)
		local result = rotate()
		t.eq(true, result.finished)
		t.eq(#content, result.rotated.bytes)
		t.eq(content, gunzip(dir .. "/beast.log-1.gz"))
		t.eq("", read(path))
		t.eq({ "beast.log", "beast.log-1.gz" }, vim.fn.readdir(dir)) -- no lock, no temp file left
	end)

	t.it("shifts older archives up and drops the one beyond keep_max", function()
		local path, dir = start({ keep_max = 3 })
		for i = 1, 3 do
			write(dir .. "/beast.log-" .. i .. ".gz", "old" .. i)
		end
		write(path, string.rep("x", 2000))
		rotate()
		t.eq(string.rep("x", 2000), gunzip(dir .. "/beast.log-1.gz"))
		t.eq("old1", read(dir .. "/beast.log-2.gz"))
		t.eq("old2", read(dir .. "/beast.log-3.gz"))
		t.eq(nil, read(dir .. "/beast.log-4.gz"))
	end)

	t.it("deletes archives older than keep_days, even when the file is small", function()
		local path, dir = start({ keep_days = 7 })
		write(dir .. "/beast.log-1.gz", "stale")
		write(dir .. "/beast.log-2.gz", "fresh")
		age(dir .. "/beast.log-1.gz", 10)
		age(dir .. "/beast.log-2.gz", 2)
		write(path, "small\n")
		rotate()
		t.eq(nil, read(dir .. "/beast.log-1.gz"))
		t.eq("fresh", read(dir .. "/beast.log-2.gz"))
		t.eq("small\n", read(path))
	end)

	t.it("keeps archives uncompressed with compress = false", function()
		local path, dir = start({ compress = false })
		write(path, string.rep("x", 2000))
		rotate()
		t.eq(string.rep("x", 2000), read(dir .. "/beast.log-1"))
		t.eq(nil, read(dir .. "/beast.log-1.gz"))
	end)

	t.it("leaves a plain archive when gzip is missing and compresses it on a later run", function()
		local path, dir = start({}, { PATH = "/nonexistent" })
		write(path, string.rep("x", 2000))
		rotate()
		t.eq(string.rep("x", 2000), read(dir .. "/beast.log-1"))
		n.exec_lua(function(real)
			vim.env.PATH = real
		end, os.getenv("PATH"))
		rotate()
		t.eq(nil, read(dir .. "/beast.log-1"))
		t.eq(string.rep("x", 2000), gunzip(dir .. "/beast.log-1.gz"))
	end)

	t.describe("lock", function()
		t.it("skips the run while another instance holds a fresh lock, and leaves the lock alone", function()
			local path, dir = start()
			vim.fn.mkdir(dir .. "/beast.log.lock")
			write(path, string.rep("x", 2000))
			local result = rotate()
			t.eq(true, result.finished)
			t.eq(nil, result.rotated)
			t.eq(string.rep("x", 2000), read(path))
			t.eq(1, vim.fn.isdirectory(dir .. "/beast.log.lock"))
		end)

		t.it("takes over a stale lock and removes it when done", function()
			local path, dir = start()
			vim.fn.mkdir(dir .. "/beast.log.lock")
			age(dir .. "/beast.log.lock", 1)
			write(path, string.rep("x", 2000))
			t.ok(rotate().rotated ~= nil)
			t.eq(0, vim.fn.isdirectory(dir .. "/beast.log.lock"))
		end)
	end)

	t.it("discards the content when keep_max is 0", function()
		local path, dir = start({ keep_max = 0 })
		write(path, string.rep("x", 2000))
		local result = rotate()
		t.eq(2000, result.rotated.bytes)
		t.eq(nil, result.rotated.archive)
		t.eq("", read(path))
		t.eq({ "beast.log" }, vim.fn.readdir(dir))
	end)

	t.it("calls done once and releases the lock even when done throws", function()
		local path, dir = start()
		write(path, string.rep("x", 2000))
		local calls = n.exec_lua(function()
			local calls, finished = 0, false
			require("beast.log.rotate").run(Log.get("log"), function()
				calls = calls + 1
				error("done blew up")
			end)
			vim.wait(15000, function()
				return calls > 0
			end, 5)
			vim.wait(100)
			return calls
		end)
		t.eq(1, calls)
		t.eq(0, vim.fn.isdirectory(dir .. "/beast.log.lock"))
		t.eq(string.rep("x", 2000), gunzip(dir .. "/beast.log-1.gz"))
	end)

	t.describe("resuming after an interrupted run", function()
		t.it("compresses a plain beast.log-1 left by a run that quit before gzip", function()
			local path, dir = start()
			write(dir .. "/beast.log-1", "left over")
			write(path, "small\n")
			rotate()
			t.eq(nil, read(dir .. "/beast.log-1"))
			t.eq("left over", gunzip(dir .. "/beast.log-1.gz"))
		end)

		t.it("shifts around a numbering gap and replaces a partial .gz with its complete plain twin", function()
			local path, dir = start()
			write(dir .. "/beast.log-1.gz", "one")
			write(dir .. "/beast.log-3.gz", "partial") -- no -2; an interrupted gzip left a partial .gz...
			write(dir .. "/beast.log-3", "complete") -- ...next to the plain original
			write(path, string.rep("x", 2000))
			rotate()
			t.eq(string.rep("x", 2000), gunzip(dir .. "/beast.log-1.gz"))
			t.eq("one", read(dir .. "/beast.log-2.gz"))
			t.eq("complete", gunzip(dir .. "/beast.log-4.gz"))
			t.eq(nil, read(dir .. "/beast.log-4"))
		end)
	end)

	t.it("does not disturb another process that keeps appending to the live file", function()
		local path = start()
		write(path, string.rep("x", 2000))
		local other = assert(vim.uv.fs_open(path, "a", 420)) -- another nvim: O_APPEND, offset 2000
		rotate()
		vim.uv.fs_write(other, "after\n", -1)
		vim.uv.fs_close(other)
		t.eq("after\n", read(path)) -- no hole of NULs where the old content was
	end)

	t.it("never blocks the main loop while a big file is rotated", function()
		local path = start({ rotate_size = 1000 })
		-- A busy runner can stall the loop for a few ms on its own; a rotation that blocks does so every time.
		local worst
		for _ = 1, 3 do
			write(path, string.rep(("padding line for the rotation test\n"):rep(1000), 200)) -- about 7 MB
			worst = n.exec_lua(function()
				local worst, last = 0, vim.uv.hrtime()
				local timer = assert(vim.uv.new_timer())
				timer:start(1, 1, function()
					local now = vim.uv.hrtime()
					worst = math.max(worst, (now - last) / 1e6)
					last = now
				end)
				local finished
				require("beast.log.rotate").run(Log.get("log"), function()
					finished = true
				end)
				vim.wait(15000, function()
					return finished
				end, 1)
				timer:close()
				return worst
			end)
			if worst < 50 then
				break
			end
		end
		t.ok(worst < 50, "longest main-loop gap under 50 ms", worst)
	end)

	t.it("begins the emptied file with the rotated and start lines", function()
		local path, dir = start()
		write(path, string.rep("x", 2000))
		n.exec_lua(function()
			Log.setup({ rotate_size = 1000 }) -- rotate is on again: runs once the loop is idle
			local live = require("beast.log.config").path
			vim.wait(15000, function()
				local f = io.open(live, "r")
				local text = f and f:read("*a") or ""
				if f then
					f:close()
				end
				return text:find("  rotated  archive=", 1, true) ~= nil -- the start line follows it in the same callback
			end, 10)
		end)
		t.ok(vim.uv.fs_stat(dir .. "/beast.log-1.gz") ~= nil)
		local entries = L.entries(path, true)
		t.matches("  rotated  archive=beast%.log%-1 bytes=%d+$", entries[#entries - 1])
		t.matches("  start  cwd=%S+ nvim=0%.%d+%.%d+ sha=%S+$", entries[#entries])
	end)
end)
