local F = require("test.libs.finder.helpers.finder")
local gh = require("test.libs.finder.helpers.gh")
local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

-- finder.idle(): true when nothing is in flight, so a test (or tool) can wait for the picker to finish.
t.describe("finder idle", function()
	---@return boolean
	local function idle()
		return n.exec_lua(function()
			return require("beast.libs.finder").idle()
		end)
	end

	---Poll from the spec side: every call returns to the child's main loop, where the events that only
	---run there (the prompt's first TextChanged) get their turn. True once it is idle, false at `ms`.
	---@param ms? integer
	---@return boolean
	local function wait_idle(ms)
		local deadline = vim.uv.now() + (ms or 2000)
		while vim.uv.now() < deadline do
			if idle() then
				return true
			end
			vim.uv.sleep(10)
			vim.uv.update_time()
		end
		return false
	end

	t.before_each(function()
		F.setup()
		n.exec_lua(function()
			FH.list_source("zz", { "alpha.lua", "beta.lua" })
		end)
	end)

	t.after_each(F.close)

	t.it("is true when no picker is open", function()
		t.eq(true, idle())
	end)

	t.it("is true once a picker has settled", function()
		F.open("zz")
		t.eq(true, wait_idle())
	end)

	t.it("is false while typed text waits out the debounce, true after it", function()
		F.open("zz")
		n.exec_lua(function()
			local input = FH.panes().input
			vim.api.nvim_buf_set_lines(input.buf, 0, 1, false, { require("beast.libs.finder.config").prompt_prefix .. "alp" })
			vim.api.nvim_exec_autocmds("TextChangedI", { buffer = input.buf })
		end)
		t.eq(false, idle())
		t.eq(true, wait_idle())
		t.eq(true, F.has_row("alpha.lua"))
	end)

	t.it("is false while a request is held, true once it is answered", function()
		gh.install()
		gh.hold({ "gh api -X GET search/issues" })
		gh.set({ ["gh api -X GET search/issues"] = gh.json({ total_count = 1, items = { gh.pr(1, "t") } }) })
		F.open("gh_pr")
		t.eq(false, idle())
		gh.release()
		t.eq(true, wait_idle())
		t.eq(true, F.has_row("#1"))
	end)

	t.it("is true after the picker closes", function()
		F.open("zz")
		F.close()
		t.eq(true, idle())
	end)
end)
