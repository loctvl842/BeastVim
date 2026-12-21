local h = require("test.helper")
local t = require("test.testutil")
local n = h.n
local fixture = require("test.libs.explorer.fixture")
local setup, open = fixture.setup, fixture.open

t.describe("explorer async operations", function()
	t.before_each(function()
		h.clear()
	end)

	t.after_each(function()
		n.exec_lua(function()
			if _G.fx then
				vim.fn.delete(_G.fx.base, "rf")
			end
		end)
	end)

	---Start an op whose work runs `cmd` and records its result in `_G.res`.
	local function start_sleep(seconds)
		return n.exec_lua(function(s)
			_G.res = nil
			return require("beast.libs.explorer.ops").start({
				name = "test",
				label = 'Sleeping "x"',
				done = 'Slept "x"',
				work = function()
					local r = require("beast.libs.explorer.ops").system({ "sleep", tostring(s) })
					return r.code == 0, r.code ~= 0 and "exit " .. r.code or nil
				end,
				on_done = function(res)
					_G.res = res
				end,
			})
		end, seconds)
	end

	local function wait_done()
		n.exec_lua(function()
			vim.wait(5000, function()
				return _G.res ~= nil
			end, 10)
		end)
	end

	t.describe("runner", function()
		t.it("runs on_done once with ok, and shows no toast for a quick operation", function()
			setup()
			open()
			start_sleep(0)
			wait_done()
			t.eq(true, n.exec_lua("return _G.res.ok"))
			t.eq(0, n.exec_lua("return #_G.toasts"))
			t.eq(true, n.exec_lua("return _G.fx.state.op == nil"))
		end)

		t.it("keeps the editor responsive while a slow operation runs and shows then clears a progress toast", function()
			setup()
			open()
			local ticks = n.exec_lua(function()
				local count = 0
				local timer = vim.uv.new_timer()
				timer:start(
					0,
					20,
					vim.schedule_wrap(function()
						count = count + 1
					end)
				)
				_G.res = nil
				require("beast.libs.explorer.ops").start({
					name = "test",
					label = 'Sleeping "x"',
					done = 'Slept "x"',
					work = function()
						local r = require("beast.libs.explorer.ops").system({ "sleep", "1" })
						return r.code == 0
					end,
					on_done = function(res)
						_G.res = res
					end,
				})
				vim.wait(5000, function()
					return _G.res ~= nil
				end, 10)
				timer:stop()
				timer:close()
				return count
			end)
			t.eq(true, ticks > 20)
			local msgs = n.exec_lua(function()
				return vim.tbl_map(function(x)
					return x.msg
				end, _G.toasts)
			end)
			t.eq(true, msgs[1]:find("Sleeping", 1, true) ~= nil)
			t.eq('Slept "x"', msgs[#msgs])
		end)

		t.it("refuses a second operation while one runs, without disturbing the first", function()
			setup()
			open()
			start_sleep(1)
			local second = start_sleep(0)
			t.eq(false, second)
			wait_done()
			t.eq(true, n.exec_lua("return _G.res.ok"))
			t.eq(
				true,
				n.exec_lua(function()
					return _G.toasts[1].msg:find("Another operation is running", 1, true) ~= nil
				end)
			)
		end)

		t.it("reports a failing process with its reason and logs it", function()
			setup()
			open()
			n.exec_lua(function()
				_G.res = nil
				require("beast.libs.explorer.ops").start({
					name = "test",
					label = 'Failing "x"',
					done = "",
					work = function()
						local r = require("beast.libs.explorer.ops").system({ "false" })
						return r.code == 0, "exit " .. r.code
					end,
					on_done = function(res)
						_G.res = res
					end,
				})
			end)
			wait_done()
			t.eq(false, n.exec_lua("return _G.res.ok"))
			t.eq("exit 1", n.exec_lua("return _G.res.err"))
			t.eq(1, n.exec_lua("return #_G.fx.logged('operation failed', 'error')"))
			t.eq(vim.log.levels.ERROR, n.exec_lua("return _G.toasts[#_G.toasts].level"))
		end)

		t.it("cancel stops the process and still runs on_done once, as cancelled", function()
			setup()
			open()
			start_sleep(30)
			local cancelled = n.exec_lua(function()
				vim.wait(100)
				return require("beast.libs.explorer.ops").cancel()
			end)
			t.eq(true, cancelled)
			wait_done()
			t.eq(true, n.exec_lua("return _G.res.cancelled"))
			t.eq(true, n.exec_lua("return _G.fx.state.op == nil"))
			t.eq(1, n.exec_lua("return #_G.fx.logged('operation cancelled', 'info')"))
			t.eq("0", vim.trim(vim.fn.system("pgrep -f 'sleep 30' | grep -v $$ | wc -l")))
		end)

		t.it("cancel with nothing running does nothing", function()
			setup()
			open()
			t.eq(false, n.exec_lua("return require('beast.libs.explorer.ops').cancel()"))
		end)

		t.it("stop closes the task without any toast", function()
			setup()
			open()
			start_sleep(30)
			n.exec_lua(function()
				vim.wait(100)
				require("beast.libs.explorer.ops").stop()
				vim.wait(500)
			end)
			t.eq(0, n.exec_lua("return #_G.toasts"))
		end)
	end)
end)
