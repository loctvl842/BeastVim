local gh = require("test.libs.finder.helpers.gh")
local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

-- `forge.start` / `forge.exec` (source/forge.lua): a request is a task. vim.system is scripted in the child
-- (helpers/gh.lua); a held answer keeps the "process" running until `gh.release()`.

local CMD = "gh api -X GET x"

t.describe("finder forge request", function()
	t.before_each(function()
		h.clear()
		gh.install({ bare = true })
		gh.set({ [CMD] = gh.ok("answer") })
		n.exec_lua(function()
			_G.entries = {}
			local function writer(level)
				return function(msg, ctx)
					_G.entries[#_G.entries + 1] = { level = level, msg = msg, ctx = ctx }
				end
			end
			_G.Log = {
				get = function()
					return { trace = writer("trace"), debug = writer("debug"), info = writer("info"), warn = writer("warn"), error = writer("error") }
				end,
			}
			_G.forge = require("beast.libs.finder.source.forge")
			_G.got = {} ---@type any[]
			---Start a request that runs the scripted command; `body` runs after it answered.
			_G.run = function(body, fail)
				return _G.forge.start("GitHub", function()
					local res = _G.forge.exec({ "gh", "api", "-X", "GET", "x" })
					return body and body(res) or res.stdout
				end, function(result)
					_G.got[#_G.got + 1] = result
				end, fail)
			end
		end)
	end)

	t.it("hands the answer to the callback on the main loop, where API calls work", function()
		t.eq(
			{ "answer", false, true },
			n.exec_lua(function()
				local where
				_G.run(function(res)
					where = { fast = vim.in_fast_event(), api = pcall(vim.api.nvim_get_current_buf) }
					return res.stdout
				end)
				vim.wait(500, function()
					return #_G.got > 0
				end)
				return { _G.got[1], where.fast, where.api }
			end)
		)
	end)

	t.it("stops the process when closed, and never calls the callback", function()
		gh.hold({ CMD })
		n.exec_lua(function()
			_G.request = _G.run()
			vim.wait(50)
			_G.request:close()
		end)
		gh.release()
		n.exec_lua(function()
			vim.wait(100)
		end)
		t.eq(1, gh.killed())
		t.eq(
			0,
			n.exec_lua(function()
				return #_G.got
			end)
		)
	end)

	t.it("does nothing when closed after it has answered", function()
		t.eq(
			{ 1, 0 },
			n.exec_lua(function()
				local request = _G.run()
				vim.wait(500, function()
					return #_G.got > 0
				end)
				request:close()
				return { #_G.got, _G.GH.killed }
			end)
		)
	end)

	t.it("lets the callback close its own request without being cut short", function()
		t.eq(
			"finished",
			n.exec_lua(function()
				local request, ended
				request = _G.forge.start("GitHub", function()
					return _G.forge.exec({ "gh", "api", "-X", "GET", "x" }).stdout
				end, function()
					request:close()
					ended = "finished"
				end)
				vim.wait(500, function()
					return ended ~= nil
				end)
				return ended
			end)
		)
	end)

	t.it("logs an error raised inside the request and hands over an error result", function()
		t.eq(
			{ "Something went wrong asking GitHub.", "Details are in :Beast log finder", "request failed", "github-test" },
			n.exec_lua(function()
				_G.run(function()
					error("kaboom", 0)
				end)
				vim.wait(500, function()
					return #_G.got > 0
				end)
				local entry = _G.entries[1]
				return {
					_G.got[1].error.message,
					_G.got[1].error.hint,
					entry.msg,
					entry.ctx.src == "GitHub" and entry.ctx.err:find("kaboom", 1, true) and entry.ctx.err:find("stack traceback", 1, true) and "github-test"
						or "wrong",
				}
			end)
		)
	end)

	t.it("shapes the failure with the `fail` of the caller", function()
		t.eq(
			"custom: Something went wrong asking GitHub. Details are in :Beast log finder",
			n.exec_lua(function()
				_G.run(function()
					error("kaboom", 0)
				end, function(message)
					return "custom: " .. message
				end)
				vim.wait(500, function()
					return #_G.got > 0
				end)
				return _G.got[1]
			end)
		)
	end)

	t.it("answers only after the caller holds the handle when the request never had to wait", function()
		t.eq(
			true,
			n.exec_lua(function()
				local request, held
				request = _G.forge.start("GitHub", function()
					return 1
				end, function()
					held = request ~= nil
				end)
				vim.wait(500, function()
					return held ~= nil
				end)
				return held
			end)
		)
	end)

	t.it("does not report a close as a failure", function()
		gh.hold({ CMD })
		t.eq(
			0,
			n.exec_lua(function()
				local request = _G.run()
				vim.wait(50)
				request:close()
				vim.wait(100, function()
					return _G.GH.killed > 0
				end)
				return #_G.entries
			end)
		)
	end)

	t.it("raises an error of the callback on the main loop", function()
		t.eq(
			true,
			n.exec_lua(function()
				local raised
				local orig = vim.schedule
				vim.schedule = function(fn)
					orig(function()
						local ok, err = pcall(fn)
						if not ok and tostring(err):find("bug in the callback", 1, true) then
							raised = true
						end
					end)
				end
				_G.forge.start("GitHub", function()
					return 1
				end, function()
					error("bug in the callback", 0)
				end)
				vim.wait(500, function()
					return raised
				end)
				vim.schedule = orig
				return raised == true
			end)
		)
	end)
end)
