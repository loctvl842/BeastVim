local gh = require("test.libs.finder.helpers.gh")
local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

-- The git requests of the finder (source/git/log.lua) are tasks: closing one stops `git` and nothing answers
-- afterwards. `vim.system` is scripted in the child (helpers/gh.lua), so no real git runs here.

t.describe("finder git log request", function()
	t.before_each(function()
		h.clear()
		gh.install({ bare = true })
		gh.set({ ["git -C /x log"] = gh.ok("") })
		n.exec_lua(function()
			_G.log = require("beast.libs.finder.source.git.log")
			_G.answers = 0
		end)
	end)

	t.it("stops git and never calls back when closed while it runs", function()
		gh.hold({ "git -C /x log" })
		n.exec_lua(function()
			_G.handle = _G.log.commits("/x", function()
				_G.answers = _G.answers + 1
			end)
			vim.wait(50)
			_G.handle:close()
		end)
		gh.release()
		t.eq(
			0,
			n.exec_lua(function()
				vim.wait(100)
				return _G.answers
			end)
		)
		t.eq(1, gh.killed())
	end)

	t.it("answers when left alone", function()
		t.eq(
			{ 1, 0 },
			n.exec_lua(function()
				local result
				_G.log.commits("/x", function(r)
					result = r
					_G.answers = _G.answers + 1
				end)
				vim.wait(500, function()
					return result ~= nil
				end)
				return { _G.answers, #result.commits }
			end)
		)
	end)
end)
