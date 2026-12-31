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
