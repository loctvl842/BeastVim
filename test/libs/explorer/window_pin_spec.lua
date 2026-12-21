local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

---Child-side setup: a project with a few files, the explorer set up for `side`, one editing window
---showing a file. `_G.fx.quits` records `q!` commands (the last-window handler quits with it) so the
---child Nvim survives them.
local function setup(side)
	n.exec_lua(function(s)
		vim.o.columns = 200
		local base = vim.fn.resolve(vim.fn.tempname())
		vim.fn.mkdir(base .. "/proj", "p")
		for _, f in ipairs({ "a.lua", "b.lua", "c.lua" }) do
			vim.fn.writefile({ "x" }, base .. "/proj/" .. f)
		end
		local state = require("beast.libs.explorer.state")
		local explorer = require("beast.libs.explorer")
		_G.Icon = require("beast.icon")
		_G.Toast = function() end
		explorer.setup({ side = s, width = 30 })
		vim.cmd("edit " .. vim.fn.fnameescape(base .. "/proj/a.lua"))
		_G.fx = { base = base, root = base .. "/proj", state = state, explorer = explorer, quits = {} }

		local cmd = vim.cmd
		vim.cmd = setmetatable({}, {
			__call = function(_, c, ...)
				if c == "q!" then
					_G.fx.quits[#_G.fx.quits + 1] = c
					return
				end
				return cmd(c, ...)
			end,
			__index = function(_, k)
				return cmd[k]
			end,
		})

		function _G.fx.pinned(win)
			return vim.wo[win].winpinned
		end
		---Windows that are not the explorer and not floating.
		function _G.fx.editing()
			local out = {}
			for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
				if w ~= state.view.win and vim.api.nvim_win_get_config(w).relative == "" then
					out[#out + 1] = w
				end
			end
			return out
		end
		---Put the cursor on the explorer row of `name`.
		function _G.fx.cursor_on(name)
			for i, line in ipairs(vim.api.nvim_buf_get_lines(state.view.buf, 0, -1, false)) do
				if line:find(name, 1, true) then
					vim.api.nvim_set_current_win(state.view.win)
					vim.api.nvim_win_set_cursor(state.view.win, { i, 0 })
					return
				end
			end
			error("no row for " .. name)
		end
		explorer.open(base .. "/proj")
	end, side)
end

t.describe("explorer window pin", function()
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

	for _, side in ipairs({ "left", "right" }) do
		t.describe("side = " .. side, function()
			t.it("pins the explorer window", function()
				setup(side)
				t.eq(true, n.exec_lua("return _G.fx.pinned(_G.fx.state.view.win)"))
			end)

			t.it(":only from an editing window keeps the explorer, its width and the cursor window", function()
				setup(side)
				local r = n.exec_lua(function()
					local ex = _G.fx.state.view.win
					local main = _G.fx.editing()[1]
					vim.api.nvim_set_current_win(main)
					vim.cmd("vsplit")
					vim.cmd("split")
					local before = #_G.fx.editing()
					local tree = _G.fx.state.tree
					vim.cmd("only")
					return {
						before = before,
						after = #_G.fx.editing(),
						valid = vim.api.nvim_win_is_valid(ex),
						width = vim.api.nvim_win_get_width(ex),
						same_tree = _G.fx.state.tree == tree,
						in_explorer = vim.api.nvim_get_current_win() == ex,
					}
				end)
				t.eq(3, r.before)
				t.eq(1, r.after)
				t.eq(true, r.valid)
				t.eq(30, r.width)
				t.eq(true, r.same_tree)
				t.eq(false, r.in_explorer)
			end)

			t.it(":fclose from an editing window keeps the explorer", function()
				setup(side)
				local valid = n.exec_lua(function()
					vim.api.nvim_set_current_win(_G.fx.editing()[1])
					vim.cmd("vsplit")
					vim.cmd("fclose")
					return vim.api.nvim_win_is_valid(_G.fx.state.view.win)
				end)
				t.eq(true, valid)
			end)

			t.it("a split of an editing window is not pinned and a later :only closes it", function()
				setup(side)
				local r = n.exec_lua(function()
					vim.api.nvim_set_current_win(_G.fx.editing()[1])
					vim.cmd("vsplit")
					local new = vim.api.nvim_get_current_win()
					local pinned = _G.fx.pinned(new)
					vim.cmd("wincmd p")
					vim.cmd("only")
					return { pinned = pinned, new_valid = vim.api.nvim_win_is_valid(new) }
				end)
				t.eq(false, r.pinned)
				t.eq(false, r.new_valid)
			end)

			t.it("a window opened from the explorer is not pinned", function()
				setup(side)
				local r = n.exec_lua(function()
					local ex = _G.fx.state.view.win
					-- no previous window: open.lua splits from the explorer itself
					_G.fx.state.source_win = ex
					vim.api.nvim_set_current_win(ex)
					vim.cmd("vsplit")
					local split = vim.api.nvim_get_current_win()
					return { pinned = _G.fx.pinned(split), explorer_pinned = _G.fx.pinned(ex) }
				end)
				t.eq(false, r.pinned)
				t.eq(true, r.explorer_pinned)
			end)

			t.it("refuses to split the explorer: :vsplit, :split and <C-w>v leave one explorer window", function()
				setup(side)
				local r = n.exec_lua(function()
					local ex = _G.fx.state.view.win
					local buf = _G.fx.state.view.buf
					local function explorer_windows()
						local count = 0
						for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
							if vim.api.nvim_win_get_buf(w) == buf then
								count = count + 1
							end
						end
						return count
					end
					local before = #vim.api.nvim_tabpage_list_wins(0)
					---@type table<string, any>
					local out = { before = before }
					for _, keys in ipairs({ "vsplit", "split", "wincmd v", "wincmd s" }) do
						vim.api.nvim_set_current_win(ex)
						vim.cmd(keys)
						vim.wait(200, function()
							return false
						end, 10)
						out[keys] = {
							explorer_windows = explorer_windows(),
							windows = #vim.api.nvim_tabpage_list_wins(0),
							current_is_explorer = vim.api.nvim_get_current_win() == ex,
							width = vim.api.nvim_win_get_width(ex),
						}
					end
					return out
				end)
				for _, keys in ipairs({ "vsplit", "split", "wincmd v", "wincmd s" }) do
					t.eq(1, r[keys].explorer_windows, keys .. " explorer windows")
					t.eq(r.before, r[keys].windows, keys .. " window count")
					t.eq(true, r[keys].current_is_explorer, keys .. " cursor stays in the explorer")
					t.eq(30, r[keys].width, keys .. " width")
				end
			end)

			t.it("toggle and close still close the pinned explorer", function()
				setup(side)
				local r = n.exec_lua(function()
					local ex = _G.fx.state.view.win
					_G.fx.explorer.toggle(_G.fx.root)
					local after_toggle = vim.api.nvim_win_is_valid(ex)
					_G.fx.explorer.toggle(_G.fx.root)
					local ex2 = _G.fx.state.view.win
					_G.fx.explorer.close()
					return { after_toggle = after_toggle, after_close = vim.api.nvim_win_is_valid(ex2) }
				end)
				t.eq(false, r.after_toggle)
				t.eq(false, r.after_close)
			end)

			t.it(":q inside the explorer closes it", function()
				setup(side)
				local r = n.exec_lua(function()
					local ex = _G.fx.state.view.win
					vim.api.nvim_set_current_win(_G.fx.editing()[1])
					vim.cmd("vsplit")
					vim.api.nvim_set_current_win(ex)
					vim.cmd("quit")
					return vim.api.nvim_win_is_valid(ex)
				end)
				t.eq(false, r)
			end)

			t.it("closing the last clean editing window quits through the existing handler", function()
				setup(side)
				local quits = n.exec_lua(function()
					local main = _G.fx.editing()[1]
					vim.api.nvim_set_current_win(main)
					vim.cmd("close")
					vim.wait(500, function()
						return #_G.fx.quits > 0
					end, 10)
					return #_G.fx.quits
				end)
				t.eq(1, quits)
			end)

			t.it("closing the last editing window with an unsaved buffer reveals it instead of quitting", function()
				setup(side)
				local r = n.exec_lua(function()
					local main = _G.fx.editing()[1]
					vim.api.nvim_set_current_win(main)
					vim.api.nvim_buf_set_lines(0, 0, -1, false, { "changed" })
					vim.cmd("hide")
					vim.wait(500, function()
						return #_G.fx.editing() > 0
					end, 10)
					return { quits = #_G.fx.quits, editing = #_G.fx.editing() }
				end)
				t.eq(0, r.quits)
				t.eq(1, r.editing)
			end)

			t.it("keeps its width when a file is opened from the explorer with no editing window", function()
				setup(side)
				local width = n.exec_lua(function()
					vim.cmd("only")
					_G.fx.state.source_win = _G.fx.state.view.win
					_G.fx.cursor_on("b.lua")
					require("beast.libs.explorer.actions.open")()
					return vim.api.nvim_win_get_width(_G.fx.state.view.win)
				end)
				t.eq(30, width)
			end)

			t.it("keeps its width when a file is split-opened from the explorer with no editing window", function()
				setup(side)
				local width = n.exec_lua(function()
					vim.cmd("only")
					_G.fx.state.source_win = _G.fx.state.view.win
					_G.fx.cursor_on("b.lua")
					require("beast.libs.explorer.actions.split_open")()
					return vim.api.nvim_win_get_width(_G.fx.state.view.win)
				end)
				t.eq(30, width)
			end)

			t.it("keeps its width when the unsaved-buffer guard reveals a buffer", function()
				setup(side)
				local width = n.exec_lua(function()
					vim.api.nvim_set_current_win(_G.fx.editing()[1])
					vim.api.nvim_buf_set_lines(0, 0, -1, false, { "changed" })
					vim.cmd("hide")
					vim.wait(500, function()
						return #_G.fx.editing() > 0
					end, 10)
					return vim.api.nvim_win_get_width(_G.fx.state.view.win)
				end)
				t.eq(30, width)
			end)

			t.it("session capture closes the pinned explorer", function()
				setup(side)
				local valid = n.exec_lua(function()
					local ex = _G.fx.state.view.win
					vim.api.nvim_set_current_win(_G.fx.editing()[1])
					vim.cmd("vsplit")
					_G.fx.explorer.close()
					return vim.api.nvim_win_is_valid(ex)
				end)
				t.eq(false, valid)
			end)
		end)
	end
end)
