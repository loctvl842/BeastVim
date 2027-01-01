local t = require("test.testutil")
local n = require("test.helper").n
local m = require("test.libs.markdown.helper")

-- A smooth scroll walks the cursor across tall rows while it runs. Bringing each of them into view
-- moved the window back, and the screen flashed between two frames.

t.describe("markdown tall rows while a scroll is animated", function()
	t.before_each(function()
		m.clear(100, 30)
		n.exec_lua(function()
			require("beast.libs.scroll").setup({})
			vim.o.scrolloff = 4
			vim.o.smoothscroll = true
		end)
		local lines = {}
		for i = 1, 30 do
			lines[i] = "line " .. i
		end
		vim.list_extend(lines, { "", "| Lib | Status | Notes |", "|---|---|---|" })
		for i = 1, 20 do
			lines[#lines + 1] = ("| r%d | done | %s|"):format(i, ("word `code` and text here "):rep(i % 3 == 0 and 1 or 30))
		end
		lines[#lines + 1] = ""
		for i = 1, 60 do
			lines[#lines + 1] = "tail " .. i
		end
		m.open(lines)
		n.exec_lua(function()
			_G.views = {}
			vim.api.nvim_set_decoration_provider(vim.api.nvim_create_namespace("frames"), {
				on_win = function()
					local view = vim.fn.winsaveview()
					_G.views[#_G.views + 1] = { view.topline, view.topfill }
				end,
			})
		end)
	end)

	t.it("never draws a frame behind the one before", function()
		for _, keys in ipairs({ "<C-d>", "<C-d>", "<C-d>", "40G", "<C-u>", "<C-u>" }) do
			local up = keys == "<C-u>"
			n.exec_lua("_G.views = {}")
			n.feed(keys)
			vim.uv.sleep(900)
			local views = n.exec_lua("return _G.views")
			local back = 0
			for i = 2, #views do
				local a, b = views[i - 1], views[i]
				-- further into the file: a later top line, or less of the filler above the same one
				local forward = b[1] > a[1] or (b[1] == a[1] and b[2] < a[2])
				local backward = b[1] < a[1] or (b[1] == a[1] and b[2] > a[2])
				if (up and forward) or (not up and backward) then
					back = back + 1
				end
			end
			-- the first frame of an animation goes back to where it starts from
			t.eq({ keys, true }, { keys, back <= 1 })
		end
	end)

	--- Whether the cursor's row of the table is in the window with everything under it.
	local function shown_whole()
		return n.exec_lua(function()
			vim.cmd("redraw!")
			local lnum = vim.fn.line(".")
			local ns = vim.api.nvim_get_namespaces()["beast.libs.markdown"]
			local under = 0
			for _, mark in ipairs(vim.api.nvim_buf_get_extmarks(0, ns, { lnum - 1, 0 }, { lnum - 1, -1 }, { details = true })) do
				if mark[4].virt_lines and not mark[4].virt_lines_above then
					under = under + #mark[4].virt_lines
				end
			end
			local row = vim.fn.screenpos(0, lnum, 1).row
			return under > 0 and row > 0 and row + under <= vim.api.nvim_win_get_height(0)
		end)
	end

	for _, last in ipairs({ "n", "j" }) do
		t.it("shows the whole row after a jump and " .. last .. " made while a scroll is still running", function()
			n.exec_lua("vim.o.scrolloff = 0")
			n.feed("gg")
			vim.uv.sleep(600)
			-- the long rows of the table, one after the other
			n.feed("/| r[1245] <CR>")
			for _, key in ipairs({ "n", "n", last }) do
				vim.uv.sleep(30)
				n.feed(key)
			end
			vim.uv.sleep(900)
			t.eq(true, shown_whole())
		end)
	end
end)
