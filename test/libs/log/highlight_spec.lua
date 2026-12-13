local L = require("test.libs.log.helpers.log")
local Screen = require("test.functional.ui.screen")
local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

local ENTRY = "2026-12-13T02:09:00.501Z pid=2118 W finder  picker.lua:88  source failed  code=128 src=git_files"

---@param text string
---@return string[] groups with the text each one covers, e.g. "Warn=W"
local function spans(text)
	return n.exec_lua(function(line)
		local out = {}
		for _, s in ipairs(require("beast.libs.log.highlight").spans(line)) do
			out[#out + 1] = s[3]:gsub("^BeastLog", "") .. "=" .. (s[2] and line:sub(s[1], s[2] - 1) or "<line>")
		end
		return out
	end, text)
end

t.describe("log highlight spans", function()
	t.before_each(function()
		L.start()
	end)

	t.it("finds time, pid, level, lib, source and context keys", function()
		t.eq({
			"Time=2026-12-13T02:09:00.501Z",
			"Pid=pid=2118",
			"Lib=finder",
			"Source=picker.lua:88",
			"Warn=W",
			"Value=<line>", -- the whole context; the keys are painted over it
			"Key=code",
			"Key=src",
		}, spans(ENTRY))
	end)

	t.it("colors each level with its own group", function()
		for letter, group in pairs({ T = "Trace", D = "Debug", I = "Info", W = "Warn", E = "Error" }) do
			local got = spans((ENTRY:gsub(" W ", " " .. letter .. " ")))
			t.ok(vim.tbl_contains(got, group .. "=" .. letter), "level " .. letter, vim.inspect(got))
		end
	end)

	t.it("dims continuation lines and vim.log's START lines whole", function()
		t.eq({ "Continuation=<line>" }, spans("\tstack traceback:"))
		t.eq({ "Continuation=<line>" }, spans("[START][2026-12-12 11:59:17] beast logging initiated"))
	end)

	t.it("copes with a call site that has spaces, and marks a suppressed summary", function()
		local got = spans('2026-12-13T02:09:00.501Z pid=2118 E git     [string ":lua"]:1  suppressed  dropped=15 key=git:x.lua:3')
		t.ok(vim.tbl_contains(got, 'Source=[string ":lua"]:1'), "source", vim.inspect(got))
		t.ok(vim.tbl_contains(got, "Suppressed=suppressed"), "suppressed", vim.inspect(got))
		t.ok(vim.tbl_contains(got, "Key=dropped"), "key", vim.inspect(got))
	end)

	t.it("finds nothing in a line that is not a log entry", function()
		t.eq({}, spans("just some text"))
	end)
end)

t.describe("log filetype", function()
	---@return string filetype of the buffer that `cmd` leaves current
	local function filetype_after(cmd)
		return n.exec_lua(function(command)
			vim.cmd.filetype("on") -- the harness child starts without it; a real session has it
			vim.cmd(command)
			return vim.bo.filetype
		end, cmd)
	end

	t.it("is beastlog for beast.log however it is opened", function()
		local path = L.start()
		t.eq("beastlog", filetype_after("edit " .. vim.fn.fnameescape(path)))
		t.eq("beastlog", filetype_after("BeastLog"))
	end)

	t.it("is beastlog for a plain archive and not for other files in the log dir", function()
		local path = L.start()
		local dir = vim.fs.dirname(path)
		for _, name in ipairs({ "beast.log-1", "other.log", "beast.log-notanumber" }) do
			local f = assert(io.open(dir .. "/" .. name, "w"))
			f:write("x\n")
			f:close()
		end
		t.eq("beastlog", filetype_after("edit " .. vim.fn.fnameescape(dir .. "/beast.log-1")))
		t.neq("beastlog", filetype_after("edit " .. vim.fn.fnameescape(dir .. "/other.log")))
		t.neq("beastlog", filetype_after("edit " .. vim.fn.fnameescape(dir .. "/beast.log-notanumber")))
	end)
end)

t.describe("log highlight on screen", function()
	local FIXTURE = {
		"2026-12-13T00:00:00.000Z pid=111 I finder  a.lua:1  opened  n=1",
		"2026-12-13T00:00:01.000Z pid=111 E git     b.lua:2  failed  err=boom",
		"\tstack traceback:",
	}

	---Screen attribute of the cell at (lnum, col) of the current window; 0 is the default look.
	---@param lnum integer
	---@param col integer 1-based byte column
	---@return integer
	local function attr(lnum, col)
		return n.exec_lua(function(l, c)
			local pos = vim.fn.screenpos(0, l, c)
			return vim.fn.screenattr(pos.row, pos.col)
		end, lnum, col)
	end

	t.it("paints the parts of an entry and leaves the message alone", function()
		local path = L.start()
		local f = assert(io.open(path, "w"))
		f:write(table.concat(FIXTURE, "\n") .. "\n")
		f:close()
		Screen.new(100, 12)
		n.exec_lua(function()
			vim.cmd("BeastLog level=I") -- all three lines, in a scratch buffer
			vim.cmd("redraw!")
		end)
		local function col(lnum, needle)
			return FIXTURE[lnum]:find(needle, 1, true)
		end
		local info, err = attr(1, col(1, " I ") + 1), attr(2, col(2, " E ") + 1)
		t.neq(0, info)
		t.neq(0, err)
		t.neq(info, err) -- the level letters differ
		t.neq(0, attr(1, 1)) -- timestamp
		t.neq(0, attr(1, col(1, "n="))) -- context key
		t.eq(0, attr(1, col(1, "opened"))) -- message
		t.neq(0, attr(1, col(1, "n=") + 2)) -- context value
		t.neq(attr(1, col(1, "n=")), attr(1, col(1, "n=") + 2)) -- the key and its value are different tiers
		t.neq(attr(1, 1), attr(1, col(1, "n=") + 2)) -- metadata is dimmer than values
		t.neq(0, attr(3, 2)) -- traceback line
		t.eq("", n.eval("v:errmsg"))
	end)
end)
