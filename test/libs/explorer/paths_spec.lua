local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

---Child-side setup: two sibling projects whose names share a prefix (`proj` and `proj-old`), each a
---git root, and a real explorer on `proj`. `_G.pj` holds handles.
local function open_projects()
	n.exec_lua(function()
		_G.Icon = require("beast.icon")
		_G.Toast = function() end
		local base = vim.fn.resolve(vim.fn.tempname())
		local function write(path)
			vim.fn.mkdir(vim.fn.fnamemodify(path, ":h"), "p")
			vim.fn.writefile({ "x" }, path)
		end
		write(base .. "/proj/src/a.lua")
		write(base .. "/proj/src/b.lua")
		write(base .. "/proj/c.lua")
		write(base .. "/proj/lib/x.lua")
		write(base .. "/proj/lib-old/y.lua")
		write(base .. "/proj-old/d.lua")
		vim.fn.mkdir(base .. "/proj/.git", "p")
		vim.fn.mkdir(base .. "/proj-old/.git", "p")
		local explorer = require("beast.libs.explorer")
		explorer.setup({})
		explorer.open(base .. "/proj")
		local state = require("beast.libs.explorer.state")
		_G.pj = {
			base = base,
			root = base .. "/proj",
			explorer = explorer,
			state = state,
			Tree = require("beast.libs.explorer.tree"),
		}
		---Run `fn` with a normal (non explorer) window current, as when the user is editing.
		function _G.pj.in_main_window(fn)
			for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
				if w ~= state.view.win and (vim.api.nvim_win_get_config(w).relative or "") == "" then
					vim.api.nvim_set_current_win(w)
					return fn()
				end
			end
			vim.cmd("rightbelow vsplit")
			return fn()
		end
	end)
end

t.describe("explorer inside-root checks", function()
	t.before_each(function()
		h.clear()
		open_projects()
	end)

	t.after_each(function()
		n.exec_lua(function()
			if _G.pj then
				vim.fn.delete(_G.pj.base, "rf")
			end
		end)
	end)

	t.describe("Tree:find", function()
		t.it("finds a file inside the root", function()
			local path = n.exec_lua(function()
				local tree = _G.pj.Tree(_G.pj.root)
				return tree:find(_G.pj.root .. "/src/a.lua").path
			end)
			t.eq(n.exec_lua("return _G.pj.root") .. "/src/a.lua", path)
		end)

		t.it("returns the root node for the root path", function()
			t.eq(
				true,
				n.exec_lua(function()
					local tree = _G.pj.Tree(_G.pj.root)
					return tree:find(_G.pj.root) == tree.root
				end)
			)
		end)

		t.it("returns the root node for the root path with a trailing slash", function()
			t.eq(
				true,
				n.exec_lua(function()
					local tree = _G.pj.Tree(_G.pj.root)
					return tree:find(_G.pj.root .. "/") == tree.root
				end)
			)
		end)

		t.it("rejects a sibling folder that only shares the name prefix", function()
			local ok, err = unpack(n.exec_lua(function()
				local tree = _G.pj.Tree(_G.pj.root)
				local ok, err = pcall(tree.find, tree, _G.pj.base .. "/proj-old/d.lua")
				return { ok, err }
			end))
			t.eq(false, ok)
			t.eq(true, err:find("Path must live inside the tree root", 1, true) ~= nil)
		end)

		t.it("rejects a path outside the root", function()
			t.eq(
				false,
				n.exec_lua(function()
					local tree = _G.pj.Tree(_G.pj.root)
					return (pcall(tree.find, tree, "/etc/hosts"))
				end)
			)
		end)
	end)

	t.describe("following a file into another project", function()
		t.it("re-roots the explorer for a file in a similarly named sibling project", function()
			local root = n.exec_lua(function()
				_G.pj.in_main_window(function()
					vim.cmd("edit " .. vim.fn.fnameescape(_G.pj.base .. "/proj-old/d.lua"))
				end)
				vim.wait(1000, function()
					return _G.pj.state.tree and _G.pj.state.tree.root.path == _G.pj.base .. "/proj-old"
				end, 10)
				return _G.pj.state.tree.root.path
			end)
			t.eq(n.exec_lua("return _G.pj.base") .. "/proj-old", root)
		end)

		t.it("keeps the root for a file inside the project", function()
			local root = n.exec_lua(function()
				_G.pj.in_main_window(function()
					vim.cmd("edit " .. vim.fn.fnameescape(_G.pj.root .. "/src/a.lua"))
				end)
				vim.wait(100)
				return _G.pj.state.tree.root.path
			end)
			t.eq(n.exec_lua("return _G.pj.root"), root)
		end)

		t.it("keeps the root for a file directly in the project folder", function()
			local root = n.exec_lua(function()
				_G.pj.in_main_window(function()
					vim.cmd("edit " .. vim.fn.fnameescape(_G.pj.root .. "/c.lua"))
				end)
				vim.wait(100)
				return _G.pj.state.tree.root.path
			end)
			t.eq(n.exec_lua("return _G.pj.root"), root)
		end)
	end)

	for _, action in ipairs({ "delete", "trash" }) do
		t.describe("visual " .. action .. " selection", function()
			---Select `names` (rows in the explorer) and run the action with a stubbed confirm that records the
			---title and cancels, so nothing is touched on disk. Returns the recorded title.
			local function titled(first_row, last_row)
				return n.exec_lua(function(act, a, b)
					local seen
					package.loaded["beast.libs.confirm"] = setmetatable({ set_opts = function() end }, {
						__call = function(_, title)
							seen = title
							return 2
						end,
					})
					package.loaded["beast.libs.explorer.actions." .. act] = nil
					local mod = require("beast.libs.explorer.actions." .. act)
					local state = _G.pj.state
					-- Expand src so its children are rows: 1 header, 2 lib/, 3 lib-old/, 4 src/, 5 a, 6 b, 7 c
					state.tree:open(_G.pj.root .. "/src/a.lua")
					require("beast.libs.explorer.ui").flush()
					vim.api.nvim_set_current_win(state.view.win)
					vim.api.nvim_buf_set_mark(state.view.buf, "<", a, 0, {})
					vim.api.nvim_buf_set_mark(state.view.buf, ">", b, 0, {})
					mod.run_visual()
					return seen
				end, action, first_row, last_row)
			end

			t.it("lists a folder once when its child is selected with it", function()
				-- src/ plus its child a.lua
				local title = titled(4, 5)
				t.eq(true, title:find('delete "src"', 1, true) ~= nil)
			end)

			t.it("keeps unrelated rows", function()
				-- a.lua, b.lua, c.lua are three separate files
				local title = titled(5, 7)
				t.eq(true, title:find("following 3 files", 1, true) ~= nil)
			end)

			t.it("does not treat a folder whose name extends another as its child", function()
				-- lib/ and lib-old/ share a name prefix but neither is inside the other
				local title = titled(2, 3)
				t.eq(true, title:find("following 2 files", 1, true) ~= nil)
			end)
		end)
	end
end)
