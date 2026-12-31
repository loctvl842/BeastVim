local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

---A 200x30 editor with two side-by-side splits, the left one focused.
---@param animate boolean
local function open_splits(animate)
	h.clear()
	n.exec_lua(function(enable)
		vim.o.columns, vim.o.lines, vim.o.laststatus, vim.o.cmdheight = 200, 30, 3, 0
		vim.o.winwidth, vim.o.winminwidth, vim.o.splitright = 30, 10, true
		require("beast.command").setup()
		require("beast.libs.window").setup({ autowidth = { enable = false }, animation = { enable = enable, duration = 60 } })
		vim.cmd("vsplit")
		vim.cmd("wincmd h")
	end, animate)
end

---Run Lua in the child, then let a running animation end.
local function run(fn, ...)
	n.exec_lua(fn, ...)
	n.exec_lua(function()
		vim.wait(200, function()
			return false
		end)
	end)
end

local function zoom()
	run(function()
		require("beast.libs.window").maximize()
	end)
end

local function set_lines(lines)
	run(function(value)
		vim.o.lines = value
	end, lines)
end

local function cmdheight()
	return n.exec_lua(function()
		return vim.o.cmdheight
	end)
end

for _, animate in ipairs({ false, true }) do
	t.describe("window zoom and 'cmdheight', animation " .. (animate and "on" or "off"), function()
		t.before_each(function()
			open_splits(animate)
		end)

		t.it("stays 0 when the editor grew before unzoom", function()
			zoom()
			set_lines(50)
			zoom()
			t.eq(0, cmdheight())
		end)

		t.it("stays 0 when the editor grew before moving to another split", function()
			zoom()
			set_lines(50)
			run(function()
				vim.cmd("wincmd l")
			end)
			t.eq(0, cmdheight())
		end)

		t.it("stays at the user's value through zoom, unzoom and equalize", function()
			n.exec_lua(function()
				vim.o.cmdheight = 2
			end)
			zoom()
			set_lines(50)
			zoom()
			run(function()
				require("beast.libs.window").equalize()
			end)
			t.eq(2, cmdheight())
		end)
	end)
end

t.describe("window resize of another tab page", function()
	t.before_each(function()
		open_splits(false)
	end)

	t.it("leaves the current tab's 'cmdheight' alone", function()
		run(function()
			local other = vim.api.nvim_get_current_win()
			vim.cmd("tabnew")
			require("beast.libs.window.layout").apply({ { winid = other, height = 10 } })
		end)
		t.eq(0, cmdheight())
	end)
end)

---"<width>x<height>" of every split in the current tab, left to right.
local function sizes()
	return n.exec_lua(function()
		local out = {}
		for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
			if vim.api.nvim_win_get_config(w).relative == "" then
				out[#out + 1] = vim.api.nvim_win_get_width(w) .. "x" .. vim.api.nvim_win_get_height(w)
			end
		end
		return table.concat(out, " ")
	end)
end

local function ex(cmd)
	run(function(value)
		vim.cmd(value)
	end, cmd)
end

t.describe("window unzoom", function()
	t.before_each(function()
		open_splits(false)
		ex("vertical resize 60")
	end)

	t.it("restores the exact previous sizes", function()
		zoom()
		t.eq("189x29 10x29", sizes())
		zoom()
		t.eq("60x29 139x29", sizes())
	end)

	t.it("gives equal full-height splits after the editor changed size", function()
		zoom()
		set_lines(50)
		zoom()
		t.eq("100x49 99x49", sizes())
	end)

	t.it("restores the exact sizes when the editor went back to its old size", function()
		zoom()
		set_lines(20)
		set_lines(30)
		zoom()
		t.eq("60x29 139x29", sizes())
	end)

	t.it("is not triggered by a float opened from the zoomed split", function()
		zoom()
		run(function()
			local float =
				vim.api.nvim_open_win(vim.api.nvim_create_buf(false, true), true, { relative = "editor", row = 1, col = 1, width = 20, height = 5 })
			vim.api.nvim_win_close(float, true)
		end)
		t.eq("189x29 10x29", sizes())
	end)

	t.it("still happens on entering another split after visiting another tab", function()
		zoom()
		ex("tabnew")
		ex("tabprevious")
		-- 28 rows from here on: the tab line shows with a second tab
		t.eq("189x28 10x28", sizes())
		ex("wincmd l")
		t.eq("60x28 139x28", sizes())
	end)
end)

t.describe("window zoom with autowidth on", function()
	t.before_each(function()
		open_splits(false)
		run(function()
			require("beast.libs.window").enable()
		end)
	end)

	t.it("is kept when coming back from another tab", function()
		zoom()
		ex("tabnew")
		ex("tabprevious")
		t.eq("189x28 10x28", sizes())
	end)
end)

local function resize_editor(columns, lines)
	run(function(value)
		vim.o.columns, vim.o.lines = value[1], value[2]
	end, { columns, lines })
end

for _, autowidth in ipairs({ false, true }) do
	t.describe("window zoom through a resize, autowidth " .. (autowidth and "on" or "off"), function()
		t.before_each(function()
			open_splits(false)
			if autowidth then
				run(function()
					require("beast.libs.window").enable()
				end)
			end
			zoom()
		end)

		t.it("fills a larger editor", function()
			resize_editor(240, 50)
			t.eq("229x49 10x49", sizes())
		end)

		t.it("fits a smaller editor", function()
			resize_editor(120, 20)
			t.eq("109x19 10x19", sizes())
		end)

		t.it("is applied to the zoomed split while a float has focus", function()
			run(function()
				vim.api.nvim_open_win(vim.api.nvim_create_buf(false, true), true, { relative = "editor", row = 1, col = 1, width = 20, height = 5 })
			end)
			resize_editor(240, 50)
			t.eq("229x49 10x49", sizes())
		end)
	end)
end

t.describe("window resize during an animation", function()
	t.before_each(function()
		open_splits(true)
	end)

	t.it("ends the zoom animation at the new size", function()
		run(function()
			-- long enough that the resize lands mid-way even on a busy machine
			require("beast.libs.window.config").animation.duration = 3000
			require("beast.libs.window").maximize()
			vim.wait(100, function()
				return false
			end)
			vim.o.columns = 240
		end)
		t.eq("229x29 10x29", sizes())
	end)
end)

for _, autowidth in ipairs({ false, true }) do
	t.describe("window resize during an unzoom animation, autowidth " .. (autowidth and "on" or "off"), function()
		t.before_each(function()
			open_splits(true)
			ex("split")
			if autowidth then
				run(function()
					require("beast.libs.window").enable()
				end)
			end
		end)

		t.it("ends at equal heights for the new size", function()
			zoom()
			run(function()
				require("beast.libs.window.config").animation.duration = 3000
				require("beast.libs.window").maximize()
				vim.wait(100, function()
					return false
				end)
				vim.o.lines = 60
			end)
			local heights = n.exec_lua(function()
				local layout = vim.fn.winlayout()
				local column = layout[2][1][2]
				return { vim.api.nvim_win_get_height(column[1][2]), vim.api.nvim_win_get_height(column[2][2]) }
			end)
			t.eq({ 29, 29 }, heights)
		end)
	end)
end

t.describe("window zoom and another tab page", function()
	t.before_each(function()
		open_splits(false)
	end)

	t.it("is kept when a split of the other tab is closed", function()
		ex("tabnew")
		ex("vsplit")
		ex("tabprevious")
		zoom()
		run(function()
			local other = vim.api.nvim_list_tabpages()[2]
			vim.api.nvim_win_close(vim.api.nvim_tabpage_list_wins(other)[1], true)
		end)
		t.eq(
			true,
			n.exec_lua(function()
				return require("beast.libs.window").is_zoomed()
			end)
		)
	end)
end)
