local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

---Child-side setup: three sibling folders under a tempdir (`proj` and `other` are git projects,
---`loose` has no markers), the explorer open on `proj` and an editing window on `proj/a.lua`.
---`_G.bp.root()` is the explorer's current root.
local function setup()
	n.exec_lua(function()
		_G.Icon = require("beast.icon")
		_G.Toast = function() end
		Util.root.setup()
		local base = vim.fn.resolve(vim.fn.tempname())
		for _, f in ipairs({ "proj/a.lua", "proj/b.lua", "other/o.lua", "loose/l.txt" }) do
			vim.fn.mkdir(vim.fn.fnamemodify(base .. "/" .. f, ":h"), "p")
			vim.fn.writefile({ "x" }, base .. "/" .. f)
		end
		vim.fn.mkdir(base .. "/proj/.git", "p")
		vim.fn.mkdir(base .. "/other/.git", "p")
		vim.cmd.cd(base .. "/proj")
		local explorer = require("beast.libs.explorer")
		local state = require("beast.libs.explorer.state")
		explorer.setup({})
		vim.cmd.edit(base .. "/proj/a.lua")
		explorer.open(base .. "/proj")
		_G.bp = { base = base, state = state }
		function _G.bp.root()
			return state.tree.root.path
		end
		---Edit `rel` from the main (non explorer) window and wait for the explorer to settle on `want`.
		function _G.bp.edit(rel, want)
			for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
				if w ~= state.view.win then
					vim.api.nvim_set_current_win(w)
					break
				end
			end
			vim.cmd.edit(vim.fn.fnameescape(base .. "/" .. rel))
			return vim.wait(2000, function()
				return state.tree.root.path == base .. "/" .. want
			end)
		end
	end)
end

t.describe("explorer follows files from other projects", function()
	t.before_each(function()
		h.clear()
		setup()
	end)

	t.it("re-roots to the folder of a loose file outside the project", function()
		t.eq(
			true,
			n.exec_lua(function()
				return _G.bp.edit("loose/l.txt", "loose")
			end)
		)
	end)

	t.it("re-roots to a git project outside", function()
		t.eq(
			true,
			n.exec_lua(function()
				return _G.bp.edit("other/o.lua", "other")
			end)
		)
	end)

	t.it("re-roots back when returning to the first project", function()
		t.eq(
			true,
			n.exec_lua(function()
				_G.bp.edit("loose/l.txt", "loose")
				return _G.bp.edit("proj/b.lua", "proj")
			end)
		)
	end)

	t.it("moves the working directory with the explorer", function()
		t.eq(
			{ "other", "proj" },
			n.exec_lua(function()
				_G.bp.edit("other/o.lua", "other")
				local outside = vim.fn.fnamemodify(vim.fn.getcwd(), ":t")
				_G.bp.edit("proj/b.lua", "proj")
				return { outside, vim.fn.fnamemodify(vim.fn.getcwd(), ":t") }
			end)
		)
	end)

	t.it("gives the explorer buffer no directory of its own", function()
		t.eq(
			false,
			n.exec_lua(function()
				_G.bp.edit("other/o.lua", "other")
				return vim.fn.haslocaldir(-1, -1, _G.bp.state.view.buf) == 1
			end)
		)
	end)

	t.it("follows a file into another project with the explorer closed", function()
		t.eq(
			"other",
			n.exec_lua(function()
				require("beast.libs.explorer").close()
				vim.cmd.edit(vim.fn.fnameescape(_G.bp.base .. "/other/o.lua"))
				return vim.fn.fnamemodify(vim.fn.getcwd(), ":t")
			end)
		)
	end)
end)
