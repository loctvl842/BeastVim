local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

---Child-side: a committed repo `main` (branch `trunk`) with a linked worktree `wt` (branch `x`) and a
---submodule `main/sub`, each with a file `f`. `_G.gb.git(dir, ...)` runs git in a folder.
local function fixture()
	n.exec_lua(function()
		local base = vim.fn.resolve(vim.fn.tempname())
		local function git(dir, ...)
			local out = vim.fn.system({
				"git",
				"-C",
				dir,
				"-c",
				"user.name=t",
				"-c",
				"user.email=t@t",
				"-c",
				"protocol.file.allow=always",
				...,
			})
			assert(vim.v.shell_error == 0, out)
		end
		for _, repo in ipairs({ "main", "origin" }) do
			vim.fn.mkdir(base .. "/" .. repo, "p")
			vim.fn.writefile({ "x" }, base .. "/" .. repo .. "/f")
			git(base .. "/" .. repo, "init", "-q", "-b", "trunk")
			git(base .. "/" .. repo, "add", ".")
			git(base .. "/" .. repo, "commit", "-qm", "i")
		end
		git(base .. "/main", "submodule", "add", "-q", base .. "/origin", "sub")
		git(base .. "/main", "worktree", "add", "-q", base .. "/wt", "-b", "x")
		_G.gb = { base = base, git = git }
	end)
end

t.describe("statusline git_branch", function()
	t.before_each(function()
		h.clear()
		fixture()
	end)

	t.after_each(function()
		n.exec_lua(function()
			if _G.gb then
				vim.fn.delete(_G.gb.base, "rf")
			end
		end)
	end)

	---Child-side: edit `rel` (a file under the fixture) and return the branch text the component renders.
	local function branch_of(rel)
		return n.exec_lua(function(r)
			vim.cmd.edit(_G.gb.base .. "/" .. r)
			local comp = require("beast.libs.statusline.components.git_branch")
			local parts = comp.provider({ bufnr = vim.api.nvim_get_current_buf(), winid = vim.api.nvim_get_current_win() })
			return parts[2].text
		end, rel)
	end

	t.it("shows the branch in a normal checkout, a linked worktree and a submodule", function()
		t.eq("trunk", branch_of("main/f"))
		t.eq("x", branch_of("wt/f"))
		t.eq("trunk", branch_of("main/sub/f"))
	end)

	t.it("shows !=vcs outside a repository", function()
		t.eq(
			"!=vcs",
			n.exec_lua(function()
				local dir = _G.gb.base .. "/plain"
				vim.fn.mkdir(dir, "p")
				vim.fn.writefile({ "x" }, dir .. "/f")
				vim.cmd.edit(dir .. "/f")
				local comp = require("beast.libs.statusline.components.git_branch")
				return comp.provider({ bufnr = vim.api.nvim_get_current_buf(), winid = vim.api.nvim_get_current_win() })[2].text
			end)
		)
	end)

	t.it("updates after a branch switch in a linked worktree, without any redraw trigger", function()
		t.eq("x", branch_of("wt/f"))
		local r = n.exec_lua(function()
			local fired = false
			vim.api.nvim_create_autocmd("User", {
				pattern = "BeastStatuslineGitChanged",
				callback = function()
					fired = true
				end,
			})
			_G.gb.git(_G.gb.base .. "/wt", "switch", "-qc", "y")
			local ok = vim.wait(3000, function()
				return fired
			end, 10)
			local comp = require("beast.libs.statusline.components.git_branch")
			local parts = comp.provider({ bufnr = vim.api.nvim_get_current_buf(), winid = vim.api.nvim_get_current_win() })
			return { fired = ok, text = parts[2].text }
		end)
		t.eq(true, r.fired)
		t.eq("y", r.text)
	end)
end)
