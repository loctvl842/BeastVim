local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

-- Covers docs/dev-specs/git-nvim-013.md Phase 3: every message of the git lib is a Toast titled "Git",
-- and a failure also leaves a log entry with the reason. `Toast` is recorded in the child, and the methods of the
-- shared test logger are replaced in place (the git modules may already hold a reference to it).
t.describe("git notices", function()
	t.before_each(function()
		h.clear()
		n.exec_lua(function()
			_G.logs, _G.toasts = {}, {}
			local function rec(level)
				return function(msg, ctx)
					_G.logs[#_G.logs + 1] = { level = level, msg = msg, ctx = ctx }
				end
			end
			local logger = _G.Log.get("git")
			for _, level in ipairs({ "trace", "debug", "info", "warn", "error" }) do
				logger[level] = rec(level)
			end
			_G.Toast = function(msg, level, opts)
				_G.toasts[#_G.toasts + 1] = { msg = msg, level = level, opts = opts }
				return {}
			end
		end)
	end)

	t.describe("notice module", function()
		t.it("info is a Toast titled Git and writes no log entry", function()
			local r = n.exec_lua(function()
				require("beast.libs.git.notice").info("No hunk under cursor")
				return { toasts = _G.toasts, logs = _G.logs }
			end)
			t.eq(1, #r.toasts)
			t.eq("No hunk under cursor", r.toasts[1].msg)
			t.eq(vim.log.levels.INFO, r.toasts[1].level)
			t.eq("Git", r.toasts[1].opts.title)
			t.eq(0, #r.logs)
		end)

		t.it("info takes a title override", function()
			local title = n.exec_lua(function()
				require("beast.libs.git.notice").info("a\nb\nc", "Git blame (line 3)")
				return _G.toasts[1].opts.title
			end)
			t.eq("Git blame (line 3)", title)
		end)

		t.it("fail shows the Toast and logs the reason at the same level", function()
			local r = n.exec_lua(function()
				local notice = require("beast.libs.git.notice")
				notice.fail(vim.log.levels.ERROR, "Stage failed: boom", "stage failed", { err = "boom", path = "f.txt" })
				notice.fail(vim.log.levels.WARN, "Blame failed", "blame failed", { path = "f.txt" })
				return { toasts = _G.toasts, logs = _G.logs }
			end)
			t.eq(2, #r.toasts)
			t.eq(vim.log.levels.ERROR, r.toasts[1].level)
			t.eq("error", r.logs[1].level)
			t.eq("stage failed", r.logs[1].msg)
			t.eq("boom", r.logs[1].ctx.err)
			t.eq("warn", r.logs[2].level)
		end)
	end)

	t.describe("in a repository", function()
		t.before_each(function()
			n.exec_lua(function()
				local dir = vim.fn.resolve(vim.fn.tempname())
				vim.fn.mkdir(dir, "p")
				local function git(...)
					vim.fn.system({ "git", "-C", dir, "-c", "user.name=t", "-c", "user.email=t@t", ... })
				end
				git("init", "-q")
				vim.fn.writefile({ "one", "two", "three" }, dir .. "/f.txt")
				git("add", ".")
				git("commit", "-qm", "init")
				_G.repo_dir = dir
				vim.cmd.edit(dir .. "/f.txt")
				local Git = require("beast.libs.git")
				Git.setup({ blame = { enabled = false } })
				Git.attach(0)
				vim.wait(3000, function()
					return Git._get_state(vim.api.nvim_get_current_buf()) ~= nil
				end)
				_G.toasts, _G.logs = {}, {}
			end)
		end)

		t.it("a line without a change says so", function()
			local r = n.exec_lua(function()
				require("beast.libs.git").stage_hunk(vim.api.nvim_get_current_buf(), 1)
				return _G.toasts
			end)
			t.eq(1, #r)
			t.eq("No hunk under cursor", r[1].msg)
			t.eq("Git", r[1].opts.title)
		end)

		t.it("a failed stage is a Toast and a log entry", function()
			local r = n.exec_lua(function()
				-- A held index lock makes `git apply --cached` fail.
				vim.fn.writefile({}, _G.repo_dir .. "/.git/index.lock")
				vim.api.nvim_buf_set_lines(0, 1, 2, false, { "TWO" })
				local Git = require("beast.libs.git")
				vim.wait(1000, function()
					return #Git.get_hunks(vim.api.nvim_get_current_buf()) > 0
				end)
				Git.stage_hunk(vim.api.nvim_get_current_buf(), 2)
				vim.wait(3000, function()
					return #_G.toasts > 0
				end)
				return { toasts = _G.toasts, logs = _G.logs }
			end)
			t.eq(1, #r.toasts)
			t.eq(vim.log.levels.ERROR, r.toasts[1].level)
			t.eq(true, vim.startswith(r.toasts[1].msg, "Stage failed:"))
			local entry
			for _, l in ipairs(r.logs) do
				if l.msg == "stage failed" then
					entry = l
				end
			end
			t.eq("error", entry.level)
			t.eq(true, vim.endswith(entry.ctx.path, "/f.txt"))
		end)

		-- Covers docs/dev-specs/git-nvim-013.md Phase 4: the diagnostic log.
		t.describe("diagnostic log", function()
			---@param msg string
			---@return table?
			local function find(msg)
				return n.exec_lua(function(m)
					for _, l in ipairs(_G.logs) do
						if l.msg == m then
							return l
						end
					end
				end, msg)
			end

			t.it("a successful stage logs one INFO entry with the hunk count", function()
				n.exec_lua(function()
					vim.api.nvim_buf_set_lines(0, 1, 2, false, { "TWO" })
					local Git = require("beast.libs.git")
					vim.wait(1000, function()
						return #Git.get_hunks(vim.api.nvim_get_current_buf()) > 0
					end)
					_G.logs = {}
					Git.stage_hunk(vim.api.nvim_get_current_buf(), 2)
					vim.wait(3000, function()
						for _, l in ipairs(_G.logs) do
							if l.msg == "hunk staged" then
								return true
							end
						end
					end)
				end)
				local entry = find("hunk staged")
				t.eq("info", entry.level)
				t.eq(1, entry.ctx.n)
				t.eq(true, vim.endswith(entry.ctx.path, "f.txt"))
			end)

			t.it("a file outside a repository logs not a repo", function()
				n.exec_lua(function()
					local dir = vim.fn.resolve(vim.fn.tempname())
					vim.fn.mkdir(dir, "p")
					vim.fn.writefile({ "x" }, dir .. "/plain.txt")
					_G.logs = {}
					vim.cmd.edit(dir .. "/plain.txt")
					vim.wait(3000, function()
						for _, l in ipairs(_G.logs) do
							if l.msg == "not a repo" then
								return true
							end
						end
					end)
				end)
				local entry = find("not a repo")
				t.eq("debug", entry.level)
				t.eq(true, entry.ctx.code ~= 0)
			end)

			t.it("a throwing diff logs the whole error and shows no hunks", function()
				local r = n.exec_lua(function()
					local diff = require("beast.libs.git.diff")
					local orig = vim.text.diff
					vim.text.diff = function()
						error("boom")
					end
					package.loaded["beast.libs.git.diff"] = nil
					local fresh = require("beast.libs.git.diff")
					local hunks = fresh.compute_hunks("a\n", "b\n")
					vim.text.diff = orig
					package.loaded["beast.libs.git.diff"] = diff
					return { n = #hunks, logs = _G.logs }
				end)
				t.eq(0, r.n)
				local entry
				for _, l in ipairs(r.logs) do
					if l.msg == "diff failed" then
						entry = l
					end
				end
				t.eq("error", entry.level)
				t.eq(true, string.find(entry.ctx.err, "boom", 1, true) ~= nil)
			end)

			t.it("editing text writes no log entry", function()
				local count = n.exec_lua(function()
					-- Let the attach bootstrap from before_each finish and log, then watch only the edits.
					vim.wait(600)
					_G.logs = {}
					for i = 1, 20 do
						vim.api.nvim_buf_set_lines(0, 0, 1, false, { "edit " .. i })
					end
					vim.wait(500)
					return #_G.logs
				end)
				t.eq(0, count)
			end)
		end)
	end)
end)
