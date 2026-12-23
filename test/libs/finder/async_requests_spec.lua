local F = require("test.libs.finder.helpers.finder")
local gh = require("test.libs.finder.helpers.gh")
local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

-- What the user sees when requests are cancelled or fail, through the real picker with gh scripted
-- (docs/pm-specs/finder-async-requests.md, scenarios 1 to 4; scenario 4, going back in a chain while it
-- waits, is covered by chain_commit_grep_spec.lua and chain_spec.lua).

local SEARCH = "gh api -X GET search/issues"
local MESSAGE = "Something went wrong asking GitHub."
local HINT = "Details are in :Beast log finder"

---Wait until the list shows `needle`.
---@param needle string
local function wait_row(needle)
	n.exec_lua(function(s)
		FH.wait(function()
			return FH.has_row(s)
		end, 2000)
	end, needle)
end

---How many rows of the list contain `needle`.
---@param needle string
---@return integer
local function rows_with(needle)
	return n.exec_lua(function(s)
		local count = 0
		for _, line in ipairs(vim.api.nvim_buf_get_lines(FH.panes().list.buf, 0, -1, false)) do
			if line:find(s, 1, true) then
				count = count + 1
			end
		end
		return count
	end, needle)
end

t.describe("finder async requests", function()
	t.before_each(function()
		F.setup()
		n.exec_lua(function()
			_G.entries = {}
			local function writer(level)
				return function(msg, ctx)
					_G.entries[#_G.entries + 1] = { level = level, msg = msg, ctx = ctx }
				end
			end
			-- before the finder is first required: modules take their logger at the top of the file
			_G.Log = {
				get = function()
					return { trace = writer("trace"), debug = writer("debug"), info = writer("info"), warn = writer("warn"), error = writer("error") }
				end,
			}
		end)
		gh.install()
		gh.set({ [SEARCH] = gh.json({ total_count = 1, items = { gh.pr(1, "Short title") } }) })
	end)

	t.after_each(F.close)

	t.describe("typing over a running search", function()
		t.it("stops the first search and shows the answer of the last one only", function()
			gh.hold({ SEARCH })
			F.open("gh_pr")
			F.type(" bug", 900) -- the debounce of a GitHub search is 400 ms
			gh.release()
			wait_row("Short title")
			t.eq(true, gh.killed() >= 1)
			t.eq(1, rows_with("Short title"))
		end)
	end)

	t.describe("closing the picker while it loads", function()
		t.it("stops the request, and no answer or toast comes later", function()
			gh.hold({ SEARCH })
			F.open("gh_pr")
			F.close()
			gh.release()
			n.exec_lua(function()
				vim.wait(150)
			end)
			t.eq({ 1, 0, {} }, { gh.killed(), F.window_count(), F.toasts() })
		end)
	end)

	t.describe("an unexpected failure", function()
		t.it("shows the plain message in the list, logs the whole error, and the next search works", function()
			gh.raise({ SEARCH })
			F.open("gh_pr")
			wait_row("Something went wrong")
			t.eq({ true, true, true }, { F.has_row("GitHub could not run this search:"), F.has_row(MESSAGE), F.has_row(HINT) })
			local entry = n.exec_lua(function()
				local e = _G.entries[1]
				return { e.level, e.msg, e.ctx.src, e.ctx.err:find("ENOENT", 1, true) ~= nil }
			end)
			t.eq({ "error", "request failed", "GitHub", true }, entry)

			gh.raise({})
			F.type("x")
			wait_row("Short title")
			t.eq(true, F.has_row("Short title"))
		end)

		t.it("shows the plain message in the preview", function()
			gh.raise({ "gh pr view" })
			F.open("gh_pr")
			wait_row("Short title")
			n.exec_lua(function()
				FH.wait(function()
					return FH.preview_text():find("Something went wrong", 1, true) ~= nil
				end, 2000)
			end)
			t.eq(true, F.preview_text():find(MESSAGE .. " " .. HINT, 1, true) ~= nil)
		end)

		t.it("shows the plain message instead of the files of a pull request", function()
			gh.raise({ "gh api -X GET repos/o/n/pulls/1/files" })
			F.open("gh_pr")
			wait_row("Short title")
			F.press("<C-g>")
			wait_row("Something went wrong")
			t.eq({ true, true }, { F.has_row("GitHub could not list the files:"), F.has_row(MESSAGE) })
		end)
	end)
end)
