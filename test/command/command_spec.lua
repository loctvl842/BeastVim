local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

---A child Nvim with `:Beast` set up, Toast recorded, and a few libs registered. `calls` records every run.
local function start()
	h.clear()
	n.exec_lua(function()
		_G.toasts, _G.calls = {}, {}
		_G.Toast = function(msg, level)
			table.insert(_G.toasts, { msg = msg, level = level })
		end
		local Command = require("beast.command")
		Command.setup()
		local function rec(name)
			return function(args)
				table.insert(_G.calls, { name, args })
			end
		end
		Command.register("window", {
			maximize = { run = rec("maximize") },
			equalize = { run = rec("equalize") },
			["toggle-autowidth"] = { run = rec("toggle") },
		})
		Command.register("starter", { default = { run = rec("starter") } })
		Command.register("log", {
			default = {
				run = rec("log"),
				complete = function(args)
					return args[1] == "set" and { "finder", "git" } or { "set", "level=" }
				end,
			},
		})
		Command.register("review", {
			propose = {
				run = rec("propose"),
				complete = function()
					return { "a.lua", "b.lua" }
				end,
			},
			stop = { run = rec("stop") },
		})
	end)
end

local function cmd(line)
	n.exec_lua(function(l)
		vim.cmd(l)
	end, line)
end

local function result()
	return n.exec_lua(function()
		return { calls = _G.calls, toasts = _G.toasts }
	end)
end

local function complete(line)
	return n.exec_lua(function(l)
		return vim.fn.getcompletion(l, "cmdline")
	end, line)
end

t.describe("Beast command", function()
	t.describe("dispatch", function()
		t.it("runs a named action with the words after it", function()
			start()
			cmd("Beast window maximize")
			cmd("Beast review propose some/file.lua")
			t.eq({ { "maximize", {} }, { "propose", { "some/file.lua" } } }, result().calls)
		end)

		t.it("gives a default handler every word after the lib", function()
			start()
			cmd("Beast starter")
			cmd("Beast log packer level=warn")
			t.eq({ { "starter", {} }, { "log", { "packer", "level=warn" } } }, result().calls)
		end)

		t.it("toasts the valid libs for an unknown lib and runs nothing", function()
			start()
			cmd("Beast windw maximize")
			local r = result()
			t.eq({}, r.calls)
			t.eq('Beast: unknown lib "windw"\nTry: log, review, starter, window', r.toasts[1].msg)
		end)

		t.it("toasts the valid actions for an unknown or missing action", function()
			start()
			cmd("Beast window maximise")
			cmd("Beast window")
			local r = result()
			t.eq({}, r.calls)
			t.eq('Beast window: unknown action "maximise"\nTry: equalize, maximize, toggle-autowidth', r.toasts[1].msg)
			t.eq("Beast window: needs an action\nTry: equalize, maximize, toggle-autowidth", r.toasts[2].msg)
		end)

		t.it("toasts the valid libs when no lib is given", function()
			start()
			cmd("Beast")
			t.eq("Beast: needs a lib\nTry: log, review, starter, window", result().toasts[1].msg)
		end)

		t.it("loads a lazy lib that is not loaded yet, then runs its action", function()
			start()
			n.exec_lua(function()
				local loaded = {}
				package.loaded["beast.libs.packer.state"] = {
					libs = { ["beast.libs.lazy"] = {} },
					loaded_libs = loaded,
					load_lib = function(mod)
						loaded[mod] = true
						require("beast.command").register("lazy", {
							go = {
								run = function()
									table.insert(_G.calls, { "go", {} })
								end,
							},
						})
					end,
				}
			end)
			cmd("Beast lazy go")
			t.eq({ { "go", {} } }, result().calls)
		end)

		t.it("does not load a lib that is already loaded", function()
			start()
			n.exec_lua(function()
				package.loaded["beast.libs.packer.state"] = {
					libs = { ["beast.libs.window"] = {} },
					loaded_libs = { ["beast.libs.window"] = true },
					load_lib = function()
						error("must not load")
					end,
				}
			end)
			cmd("Beast window maximize")
			t.eq({ { "maximize", {} } }, result().calls)
		end)
	end)

	t.describe("completion", function()
		t.it("offers the registered libs", function()
			start()
			t.eq({ "log", "review", "starter", "window" }, complete("Beast "))
			t.eq({ "window" }, complete("Beast w"))
		end)

		t.it("offers a lib's actions, and a default's own candidates next to them", function()
			start()
			t.eq({ "equalize", "maximize", "toggle-autowidth" }, complete("Beast window "))
			t.eq({ "maximize" }, complete("Beast window ma"))
			t.eq({ "set", "level=" }, complete("Beast log "))
			t.eq({ "set" }, complete("Beast log s"))
		end)

		t.it("offers nothing after a lib or action without completion", function()
			start()
			t.eq({}, complete("Beast starter "))
			t.eq({}, complete("Beast window maximize "))
			t.eq({}, complete("Beast nosuchlib "))
		end)

		t.it("hands deeper words to the action or default", function()
			start()
			t.eq({ "a.lua", "b.lua" }, complete("Beast review propose "))
			t.eq({ "b.lua" }, complete("Beast review propose b"))
			t.eq({ "finder", "git" }, complete("Beast log set "))
			t.eq({ "git" }, complete("Beast log set g"))
		end)

		t.it("finds Beast after a command modifier", function()
			start()
			t.eq({ "equalize", "maximize", "toggle-autowidth" }, complete("silent Beast window "))
		end)
	end)
end)
