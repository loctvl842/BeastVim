local L = require("test.log.helpers.log")
local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

local FIXTURE = table.concat({
	"2026-12-13T00:00:00.000Z pid=111 I finder  a.lua:1  opened  n=1",
	"2026-12-13T00:00:01.000Z pid=111 W git     b.lua:2  slow",
	'2026-12-13T00:00:02.000Z pid=222 E finder  a.lua:9  failed  err="boom',
	"\tstack traceback:",
	'\t\t[C]: in ?"',
	"2026-12-13T00:00:03.000Z pid=222 D finder  a.lua:3  detail",
	"",
}, "\n")

---A child Nvim whose beast.log holds FIXTURE and whose Toast records what it shows.
---@return string path
local function start()
	local path = L.start({
		before = function()
			vim.cmd.filetype("on") -- the harness child starts without it; a real session has it
			_G.toasts = {}
			_G.Toast = function(msg, level)
				table.insert(_G.toasts, { msg = msg, level = level })
			end
		end,
	})
	local f = assert(io.open(path, "w"))
	f:write(FIXTURE)
	f:close()
	return path
end

---Run an Ex command in the child and describe where it left us.
---@param cmd string
---@return { lines: string[], wins: integer, name: string, modifiable: boolean, ft: string, bt: string, cursor: integer, toasts: table[] }
local function run(cmd)
	return n.exec_lua(function(command)
		vim.cmd(command)
		local buf = vim.api.nvim_get_current_buf()
		return {
			lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false),
			wins = #vim.api.nvim_tabpage_list_wins(0),
			name = vim.api.nvim_buf_get_name(buf),
			modifiable = vim.bo[buf].modifiable,
			ft = vim.bo[buf].filetype,
			bt = vim.bo[buf].buftype,
			cursor = vim.api.nvim_win_get_cursor(0)[1],
			toasts = _G.toasts,
		}
	end, cmd)
end

t.describe("Beast log", function()
	---Layout of the current tab: "row" is windows side by side, "col" one above the other.
	---@return string kind, integer wins
	local function layout()
		return n.exec_lua(function()
			local l = vim.fn.winlayout()
			return { l[1], #(l[2] or {}) }
		end)
	end

	t.it("opens in a vertical split on the right, full height", function()
		start()
		run("Beast log")
		t.eq({ "row", 2 }, layout())
		t.eq(
			true,
			n.exec_lua(function()
				local win = vim.api.nvim_get_current_win()
				return vim.fn.win_screenpos(win)[2] > 1 and vim.api.nvim_win_get_height(win) == vim.api.nvim_win_get_height(vim.fn.win_getid(1))
			end)
		)
		run("Beast log finder") -- a filtered view opens the same way
		t.eq({ "row", 3 }, layout())
	end)

	t.it("quits with q: the window closes and the buffer leaves the buffer list", function()
		local path = start()
		for _, cmd in ipairs({ "Beast log", "Beast log finder" }) do
			local r = run(cmd)
			t.eq(2, r.wins)
			local buf = n.exec_lua(function()
				return vim.api.nvim_get_current_buf()
			end)
			n.feed("q")
			local after = n.exec_lua(function(b)
				return {
					wins = #vim.api.nvim_tabpage_list_wins(0),
					listed = vim.api.nvim_buf_is_valid(b) and vim.bo[b].buflisted,
					loaded = vim.api.nvim_buf_is_loaded(b),
				}
			end, buf)
			t.eq(1, after.wins)
			t.eq(false, after.listed, cmd)
			t.eq(false, after.loaded, cmd)
		end
		-- opened another way, and as the only window, q still deletes the buffer
		local buf = n.exec_lua(function(p)
			vim.cmd.edit(vim.fn.fnameescape(p))
			return vim.api.nvim_get_current_buf()
		end, path)
		n.feed("q")
		t.eq(
			true,
			n.exec_lua(function(b)
				-- gone, or at least unlisted and unloaded
				return not vim.api.nvim_buf_is_valid(b) or (not vim.bo[b].buflisted and not vim.api.nvim_buf_is_loaded(b))
			end, buf)
		)
	end)

	t.it("opens beast.log read-only in a split with the cursor on the last line", function()
		local path = start()
		local r = run("Beast log")
		t.eq(2, r.wins)
		t.eq(vim.uv.fs_realpath(path), vim.uv.fs_realpath(r.name))
		t.eq(false, r.modifiable)
		t.eq(#r.lines, r.cursor)
	end)

	t.it("filters by lib and keeps the traceback with its entry", function()
		start()
		local r = run("Beast log finder")
		t.eq(5, #r.lines)
		t.matches("pid=111 I finder", r.lines[1])
		t.eq("\tstack traceback:", r.lines[3])
		t.matches("pid=222 D finder", r.lines[5])
		t.eq("acwrite", r.bt)
		t.eq("beastlog", r.ft)
		t.eq(false, r.modifiable)
		t.eq(#r.lines, r.cursor)
	end)

	t.it("names the buffer after the filter and numbers a second one with the same filter", function()
		start()
		t.eq("beastlog://finder", run("Beast log finder").name)
		t.matches("^beastlog://finder#%d+$", run("Beast log finder").name)
	end)

	t.it("filters by level, as a letter or a name, and includes the more severe levels", function()
		start()
		for _, cmd in ipairs({ "Beast log level=W", "Beast log level=warn" }) do
			local r = run(cmd)
			t.eq(4, #r.lines) -- the warning and the error with its two traceback lines
			t.matches(" W git ", r.lines[1])
			t.matches(" E finder ", r.lines[2])
		end
	end)

	t.it("filters by pid", function()
		start()
		t.eq(4, #run("Beast log pid=222").lines)
	end)

	t.it("combines filters", function()
		start()
		local r = run("Beast log finder level=E")
		t.eq(3, #r.lines)
		t.matches(" E finder ", r.lines[1])
	end)

	t.it("shows a notice instead of an empty window when nothing matches", function()
		start()
		local r = run("Beast log nosuchlib")
		t.eq(1, r.wins)
		t.eq({ { msg = "No matching lines", level = vim.log.levels.INFO } }, r.toasts)
	end)

	t.it("rejects an unknown filter or level with a notice", function()
		start()
		local r = run("Beast log level=loud")
		t.eq(1, r.wins)
		t.eq({ { msg = "unknown level: loud", level = vim.log.levels.WARN } }, r.toasts)
	end)

	t.describe("set", function()
		t.it("changes a lib's level for this session", function()
			start()
			local r = run("Beast log set finder debug")
			t.eq({ { msg = "finder level = debug", level = vim.log.levels.INFO } }, r.toasts)
			t.eq(
				true,
				n.exec_lua(function()
					return Log.enabled(Log.get("finder"), vim.log.levels.DEBUG)
				end)
			)
		end)

		t.it("changes every lib with *", function()
			start()
			run("Beast log set * error")
			t.eq(
				false,
				n.exec_lua(function()
					return Log.enabled(Log.get("anything"), vim.log.levels.WARN)
				end)
			)
		end)

		t.it("explains itself when called wrong", function()
			start()
			t.eq("usage: :Beast log set <lib|*> <level>", run("Beast log set finder").toasts[1].msg)
			t.eq("unknown level: loud", run("Beast log set finder loud").toasts[2].msg)
		end)
	end)

	t.describe("archives", function()
		t.it("says so when there are none", function()
			start()
			t.eq("No archives", run("Beast log archives").toasts[1].msg)
		end)

		t.it("lists them and opens the chosen one decompressed", function()
			local path = start()
			local gz = vim.fs.dirname(path) .. "/beast.log-1.gz"
			local f = assert(io.open(vim.fs.dirname(path) .. "/old.txt", "w"))
			f:write("archived line\n")
			f:close()
			vim.system({ "sh", "-c", "gzip -c old.txt > beast.log-1.gz && rm old.txt" }, { cwd = vim.fs.dirname(path) }):wait()
			t.ok(vim.uv.fs_stat(gz) ~= nil)
			local picked = n.exec_lua(function()
				local shown
				vim.ui.select = function(items, opts, on_choice)
					shown = { prompt = opts.prompt, label = opts.format_item(items[1]) }
					on_choice(items[1])
				end
				vim.cmd("Beast log archives")
				vim.wait(5000, function()
					return vim.bo.buftype == "acwrite" -- gzip -dc runs async; the scratch buffer appears when done
				end, 10)
				return {
					shown = shown,
					lines = vim.api.nvim_buf_get_lines(0, 0, -1, false),
					modifiable = vim.bo.modifiable,
				}
			end)
			t.eq("Log archives", picked.shown.prompt)
			t.matches("^beast%.log%-1%.gz +%d+%.%d KB  %d%d%d%d%-%d%d%-%d%d %d%d:%d%d UTC$", picked.shown.label)
			t.eq({ "archived line" }, picked.lines)
			t.eq(false, picked.modifiable)
		end)
	end)

	t.describe("completion", function()
		t.it("offers keywords and the libs that have a logger", function()
			start()
			n.exec_lua(function()
				Log.get("finder")
			end)
			local function complete(line)
				return n.exec_lua(function(l)
					return vim.fn.getcompletion(l, "cmdline")
				end, line)
			end
			t.eq({ "archives", "set", "level=", "pid=", "beast", "finder", "log" }, complete("Beast log "))
			t.eq({ "finder" }, complete("Beast log f"))
			t.eq({ "*", "beast", "finder", "log" }, complete("Beast log set "))
			t.eq({ "trace", "debug", "info", "warn", "error", "off" }, complete("Beast log set finder "))
			t.eq({ "level=warn" }, complete("Beast log finder level=w"))
		end)
	end)
end)

t.describe("log health", function()
	t.it("reports a writable log and the effective levels", function()
		start()
		local out = n.exec_lua(function()
			Log.get("finder")
			local lines = {}
			local real = vim.health
			vim.health = setmetatable({}, {
				__index = function(_, kind)
					return function(msg)
						table.insert(lines, kind .. ": " .. msg)
					end
				end,
			})
			require("beast.log.health").check()
			vim.health = real
			return table.concat(lines, "\n")
		end)
		t.matches("ok: Writing to .-beast%.log", out)
		t.matches("info: finder: info", out)
		t.matches("info: %d+ archive%(s%)", out)
	end)
end)
