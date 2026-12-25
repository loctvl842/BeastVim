local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

-- Covers docs/dev-specs/mason-lsp-nvim-013.md (mason phases) with a stubbed mason and mason-registry:
-- the callback gating of `ensure_package`, shared installs, unknown and failed packages, the
-- registry cache-miss reload, and how problems are reported.

---Child-side setup: stub `mason` / `mason-registry` in `package.loaded`, plus recorders.
---`_G.pkgs[name]` is `{ installed = bool }`; `_G.pending[name]` holds the install callback of a package
---that started installing (`_G.finish(name, ok, err)` completes it). `_G.stale` makes `has_package`
---report false until `update` ran (the registry cache-miss path). `_G.toasts` is a list of
---`{ msg, level, opts }`, `_G.notes` a list of `vim.notify` messages, `_G.logs` a list of
---`{ level, msg, ctx }`.
local function setup(pkgs, stale)
	n.exec_lua(function(p, s)
		_G.pkgs, _G.pending, _G.installs, _G.updates = {}, {}, {}, 0
		_G.stale, _G.toasts, _G.notes, _G.logs = s or false, {}, {}, {}
		for name, installed in pairs(p) do
			_G.pkgs[name] = { installed = installed }
		end
		vim.notify = function(msg)
			_G.notes[#_G.notes + 1] = msg
		end
		_G.Toast = setmetatable({}, {
			__call = function(_, msg, level, opts)
				_G.toasts[#_G.toasts + 1] = { msg = msg, level = level, opts = opts }
				return {}
			end,
		})
		local function rec(level)
			return function(msg, ctx)
				_G.logs[#_G.logs + 1] = { level = level, msg = msg, ctx = ctx }
			end
		end
		local logger = { trace = rec("trace"), debug = rec("debug"), info = rec("info"), warn = rec("warn"), error = rec("error") }
		_G.Log.get = function()
			return logger
		end
		function _G.finish(name, ok, err)
			local cb = _G.pending[name]
			_G.pending[name] = nil
			if ok then
				_G.pkgs[name].installed = true
			end
			cb(ok, err)
		end
		package.loaded["mason"] = {}
		package.loaded["mason-registry"] = {
			refresh = function(cb)
				cb()
			end,
			update = function(cb)
				_G.updates = _G.updates + 1
				_G.stale = false
				cb()
			end,
			has_package = function(name)
				return not _G.stale and _G.pkgs[name] ~= nil
			end,
			get_package = function(name)
				local pkg = _G.pkgs[name]
				if not pkg then
					error("Cannot find package " .. name)
				end
				return {
					is_installed = function()
						return pkg.installed
					end,
					install = function(_, _, cb)
						_G.installs[#_G.installs + 1] = name
						_G.pending[name] = cb
					end,
				}
			end,
		}
	end, pkgs, stale)
end

---Run `Mason.ensure_package(names, cb)` in the child; `_G.calls` counts callback runs.
---@param names string[]
local function ensure(names)
	n.exec_lua(function(list)
		_G.calls = 0
		---@diagnostic disable-next-line: different-requires -- the lib itself requires the plugin as "mason"
		require("beast.libs.mason").ensure_package(list, function()
			_G.calls = _G.calls + 1
		end)
	end, names)
end

---Wait (child side) until the scheduled work settles.
local function settle()
	n.exec_lua(function()
		vim.wait(50, function()
			return false
		end)
	end)
end

---@param key string a child global
local function get(key)
	return n.exec_lua(function(k)
		return _G[k]
	end, key)
end

t.describe("mason ensure_package", function()
	t.before_each(h.clear)

	t.it("runs the callback once when every package is already installed", function()
		setup({ stylua = true, ruff = true })
		ensure({ "stylua", "ruff" })
		settle()
		t.eq(1, get("calls"))
		t.eq({}, get("installs"))
	end)

	t.it("waits for a missing package, then runs the callback", function()
		setup({ stylua = false })
		ensure({ "stylua" })
		settle()
		t.eq(0, get("calls"))
		t.eq({ "stylua" }, get("installs"))
		n.exec_lua(function()
			_G.finish("stylua", true)
			vim.wait(50, function()
				return false
			end)
		end)
		t.eq(1, get("calls"))
	end)

	t.it("installs a package asked for twice only once and tells both callers", function()
		setup({ stylua = false })
		n.exec_lua(function()
			_G.calls = 0
			---@diagnostic disable-next-line: different-requires -- the lib itself requires the plugin as "mason"
			local M = require("beast.libs.mason")
			local function cb()
				_G.calls = _G.calls + 1
			end
			M.ensure_package({ "stylua" }, cb)
			M.ensure_package({ "stylua" }, cb)
			vim.wait(50, function()
				return false
			end)
			_G.finish("stylua", true)
			vim.wait(50, function()
				return false
			end)
		end)
		t.eq({ "stylua" }, get("installs"))
		t.eq(2, get("calls"))
	end)

	t.it("reports an unknown package and still handles the others", function()
		setup({ ruff = true })
		ensure({ "nope", "ruff" })
		settle()
		t.eq(1, get("calls"))
		t.eq({ msg = "Unknown package 'nope'", level = "WARN", opts = { title = "Mason" } }, get("toasts")[1])
		t.eq({}, get("notes"))
	end)

	t.it("reports a failed install and still runs the callback", function()
		setup({ stylua = false })
		ensure({ "stylua" })
		settle()
		n.exec_lua(function()
			_G.finish("stylua", false, "boom")
			vim.wait(50, function()
				return false
			end)
		end)
		t.eq(1, get("calls"))
		t.eq({ msg = "Failed to install 'stylua': boom", level = "WARN", opts = { title = "Mason" } }, get("toasts")[1])
		t.eq({}, get("notes"))
	end)

	t.it("reloads the registry once when the cache is stale", function()
		setup({ ruff = true }, true)
		ensure({ "ruff" })
		settle()
		t.eq(1, get("updates"))
		t.eq(1, get("calls"))
	end)
end)

t.describe("mason log", function()
	t.before_each(h.clear)

	---@return table[] the `{ level, msg, ctx }` entries recorded in the child
	local function logs()
		return get("logs")
	end

	t.it("logs the install lifecycle with the package name and duration", function()
		setup({ stylua = false })
		ensure({ "stylua" })
		settle()
		n.exec_lua(function()
			_G.finish("stylua", true)
			vim.wait(50, function()
				return false
			end)
		end)
		local entries = logs()
		t.eq({ "info", "install started", { name = "stylua" } }, { entries[1].level, entries[1].msg, entries[1].ctx })
		t.eq({ "info", "install done", "stylua" }, { entries[2].level, entries[2].msg, entries[2].ctx.name })
		t.eq("number", type(entries[2].ctx.ms))
	end)

	t.it("logs a failed install with the whole error", function()
		setup({ stylua = false })
		ensure({ "stylua" })
		settle()
		n.exec_lua(function()
			_G.finish("stylua", false, "boom\nline two")
			vim.wait(50, function()
				return false
			end)
		end)
		local entry = logs()[2]
		t.eq({ "error", "install failed", { name = "stylua", err = "boom\nline two" } }, { entry.level, entry.msg, entry.ctx })
	end)

	t.it("logs an unknown package", function()
		setup({})
		ensure({ "nope" })
		settle()
		-- An unknown name also forces one registry reload first (the cache may just be stale).
		local entries = logs()
		t.eq("registry reload forced", entries[1].msg)
		t.eq({ "warn", "package unknown", { name = "nope" } }, { entries[2].level, entries[2].msg, entries[2].ctx })
	end)

	t.it("logs a forced registry reload", function()
		setup({ ruff = true }, true)
		ensure({ "ruff" })
		settle()
		local entry = logs()[1]
		t.eq({ "warn", "registry reload forced", { names = "ruff" } }, { entry.level, entry.msg, entry.ctx })
	end)

	t.it("logs nothing for an already installed package", function()
		setup({ ruff = true })
		ensure({ "ruff" })
		settle()
		t.eq({}, logs())
	end)
end)
