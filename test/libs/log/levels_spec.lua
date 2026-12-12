local L = require("test.libs.log.helpers.log")
local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

---Messages of the entries written, in order.
---@param path string
---@return string[]
local function messages(path)
	local out = {}
	for _, entry in ipairs(L.entries(path)) do
		out[#out + 1] = entry:match("^%S+ pid=%d+ %a %S+%s+%S+:%d+  (%S+)")
	end
	return out
end

t.describe("log levels", function()
	t.it("defaults to info", function()
		local path = L.start()
		n.exec_lua(function()
			local log = Log.get("finder")
			log.trace("trace")
			log.debug("debug")
			log.info("info")
			log.warn("warn")
			log.error("error")
		end)
		t.eq({ "info", "warn", "error" }, messages(path))
	end)

	t.it("takes a per-lib level from the settings", function()
		local path = L.start({ setup = { levels = { finder = "debug", git = "error" } } })
		n.exec_lua(function()
			Log.get("finder").debug("finder-debug")
			Log.get("git").warn("git-warn")
			Log.get("other").debug("other-debug")
			Log.get("other").info("other-info")
		end)
		t.eq({ "finder-debug", "other-info" }, messages(path))
	end)

	t.it("takes the default level from the settings", function()
		local path = L.start({ setup = { level = "warn" } })
		n.exec_lua(function()
			Log.get("finder").info("info")
			Log.get("finder").warn("warn")
		end)
		t.eq({ "warn" }, messages(path))
	end)

	t.describe("BEAST_LOG", function()
		t.it("sets a lib and, with *, every lib", function()
			local path = L.start({ env = { BEAST_LOG = "finder=trace,*=warn" } })
			n.exec_lua(function()
				Log.get("finder").trace("finder-trace")
				Log.get("git").info("git-info")
				Log.get("git").warn("git-warn")
			end)
			t.eq({ "finder-trace", "git-warn" }, messages(path))
		end)

		t.it("beats the settings, and within each the lib beats *", function()
			local path = L.start({ env = { BEAST_LOG = "finder=trace,*=error" }, setup = { levels = { finder = "warn", git = "debug" } } })
			n.exec_lua(function()
				Log.get("finder").trace("finder-trace") -- env lib beats the lib setting
				Log.get("git").debug("git-debug") -- env * beats the lib setting: silenced
				Log.get("git").error("git-error")
				Log.get("other").warn("other-warn") -- env * beats the default level
				Log.get("other").error("other-error")
			end)
			t.eq({ "finder-trace", "git-error", "other-error" }, messages(path))
		end)

		t.it("silences every lib with *=off, even ones with their own setting", function()
			local path = L.start({ env = { BEAST_LOG = "*=off" }, setup = { levels = { finder = "trace" } } })
			n.exec_lua(function()
				Log.get("finder").error("finder-error")
				Log.get("git").error("git-error")
			end)
			t.eq({}, messages(path))
		end)

		t.it("ignores bad entries and says so once", function()
			local path = L.start({ env = { BEAST_LOG = "bad,finder=nope,git=debug" } })
			n.exec_lua(function()
				Log.get("git").debug("git-debug")
			end)
			local entries = L.entries(path)
			t.eq(2, #entries)
			t.matches(' W log +%S+:%d+  ignored BEAST_LOG entries  entries="?bad,finder=nope"?$', entries[1])
			t.matches("  git%-debug$", entries[2])
		end)
	end)

	t.describe("set_level", function()
		t.it("changes a lib that already has a logger", function()
			local path = L.start()
			n.exec_lua(function()
				local log = Log.get("finder")
				log.debug("before")
				Log.set_level("finder", "debug")
				log.debug("after")
			end)
			t.eq({ "after" }, messages(path))
		end)

		t.it("applies to a lib whose logger is created later", function()
			local path = L.start()
			n.exec_lua(function()
				Log.set_level("finder", "trace")
				Log.get("finder").trace("late")
			end)
			t.eq({ "late" }, messages(path))
		end)

		t.it("changes every lib with *, including later ones, and beats per-lib levels", function()
			local path = L.start({ setup = { levels = { finder = "trace" } } })
			n.exec_lua(function()
				Log.get("git")
				Log.set_level("*", "error")
				Log.get("finder").warn("finder-warn")
				Log.get("git").warn("git-warn")
				Log.get("later").warn("later-warn")
				Log.get("later").error("later-error")
			end)
			t.eq({ "later-error" }, messages(path))
		end)

		t.it("refuses a level that does not exist", function()
			L.start()
			t.eq(
				{ false, true },
				n.exec_lua(function()
					return { Log.set_level("finder", "loud"), Log.set_level("finder", "debug") }
				end)
			)
		end)
	end)

	t.it("keeps the loggers libs already hold when setup runs again", function()
		local path = L.start()
		n.exec_lua(function()
			_G.held = Log.get("finder")
			Log.setup({ levels = { finder = "debug" } })
			held.debug("now enabled")
			Log.set_level("*", "off")
			held.error("silenced")
		end)
		t.eq({ "now" }, messages(path))
	end)

	t.it("tells whether a level would be written", function()
		L.start({ setup = { levels = { git = "debug", quiet = "off" } } })
		t.eq(
			{ false, true, true, false },
			n.exec_lua(function()
				local levels = vim.log.levels
				return {
					Log.enabled(Log.get("finder"), levels.DEBUG),
					Log.enabled(Log.get("git"), levels.DEBUG),
					Log.enabled(Log.get("finder"), levels.ERROR),
					Log.enabled(Log.get("quiet"), levels.ERROR),
				}
			end)
		)
	end)
end)

t.describe("log when the file cannot be written", function()
	local parent

	t.before_each(function()
		parent = vim.fn.tempname()
		vim.fn.mkdir(parent, "p")
		vim.uv.fs_chmod(parent, tonumber("555", 8)) -- the state dir cannot be created inside
	end)

	t.after_each(function()
		vim.uv.fs_chmod(parent, tonumber("755", 8))
	end)

	t.it("hands out loggers that write nothing and shows a single toast", function()
		L.start({
			dir = parent .. "/state",
			before = function()
				_G.toasts = {}
				_G.Toast = function(msg, level)
					table.insert(_G.toasts, { msg = msg, level = level })
				end
			end,
		})
		local result = n.exec_lua(function()
			local a, b = Log.get("finder"), Log.get("git")
			a.error("lost")
			b.warn("lost too")
			vim.wait(200)
			return { toasts = _G.toasts, enabled = Log.enabled(a, vim.log.levels.ERROR) }
		end)
		t.eq(1, #result.toasts)
		t.matches("^Logging disabled: cannot write .*beast%.log$", result.toasts[1].msg)
		t.eq(vim.log.levels.WARN, result.toasts[1].level)
		t.eq(false, result.enabled)
		t.eq(nil, vim.uv.fs_stat(parent .. "/state"))
	end)
end)
