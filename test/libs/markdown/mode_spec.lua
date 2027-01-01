local t = require("test.testutil")
local n = require("test.helper").n
local m = require("test.libs.markdown.helper")

local ONE, TWO = "󰼏", "󰎨"

t.describe("markdown drawing by mode", function()
	t.before_each(function()
		m.clear()
		m.open({ "# Title", "", "## Sub ##" })
	end)

	local drawn = { ONE .. "  Title", "", TWO .. "  Sub" }
	local raw = { "# Title", "", "## Sub ##" }

	t.it("draws in normal mode and leaves the buffer unmodified", function()
		n.exec_lua("vim.bo.modified = false")
		t.eq(drawn, m.rows())
		t.eq(false, n.exec_lua("return vim.bo.modified"))
	end)

	t.it("shows the whole file as written while typing or selecting", function()
		for _, key in ipairs({ "i", "R", "v", "V", "<C-v>" }) do
			n.feed(key)
			t.eq(raw, m.rows(), key)
			n.feed("<Esc>")
			t.eq(drawn, m.rows(), key)
		end
	end)

	t.it("stays drawn on the command line and with a pending operator", function()
		n.feed(":")
		t.eq(drawn[1], m.rows()[1])
		n.feed("<Esc>d")
		t.eq(drawn[1], m.rows()[1])
		n.feed("<Esc>")
	end)

	t.it("draws an edit made in normal mode", function()
		n.feed("ggdd")
		t.eq({ "", TWO .. "  Sub" }, m.rows())
	end)

	t.it("puts the window options back when the filetype changes", function()
		local before = n.exec_lua("return { vim.wo.wrap, vim.wo.conceallevel }")
		t.eq({ true, 2 }, before)
		n.exec_lua("vim.bo.filetype = 'text'")
		t.eq({ true, 0 }, n.exec_lua("return { vim.wo.wrap, vim.wo.conceallevel }"))
		t.eq(raw, m.rows())
	end)

	t.it("keeps a later :set nowrap", function()
		n.exec_lua("vim.cmd('set nowrap | enew | buffer #')")
		t.eq(false, n.exec_lua("return vim.wo.wrap"))
	end)

	t.it("survives the BeastVim/markdown plugin, which clears its own `BeastMarkdown` group", function()
		n.exec_lua("vim.api.nvim_create_augroup('BeastMarkdown', { clear = true })")
		n.feed("i")
		t.eq(raw, m.rows())
		n.feed("<Esc>")
	end)

	t.it("has no indent guides through its lists and code", function()
		n.exec_lua(function()
			require("beast.libs.indent").setup({ scope = { enabled = false } })
		end)
		m.open({ "- a", "", "      code", "", "- b" })
		t.eq(nil, table.concat(m.rows(), "\n"):find("▏", 1, true))
	end)

	--- A file of tables, which are twice as tall drawn as written, scrolled to the middle.
	local function tables()
		local lines = {}
		for i = 1, 12 do
			vim.list_extend(lines, { "| h |", "|---|", "| " .. i .. " |", "| x |", "" })
		end
		m.open(lines)
		m.rows()
		n.feed("32Gzz")
		m.rows()
	end

	t.it("keeps the cursor on the same screen row when the text turns raw and back", function()
		tables()
		local function row()
			m.rows()
			return n.exec_lua("return { vim.fn.winline(), vim.fn.line('.') }")
		end
		local before = row()
		for _, key in ipairs({ "i", "V" }) do
			n.feed(key)
			t.eq(before, row(), key)
			n.feed("<Esc>")
			t.eq(before, row(), key .. " back")
		end
	end)

	t.it("turns both splits of a file raw while typing in one", function()
		n.exec_lua("vim.cmd('vsplit')")
		n.feed("i")
		t.eq(2, select(2, table.concat(m.rows(), "\n"):gsub("# Title", "")))
		n.feed("<Esc>")
		t.eq(2, select(2, table.concat(m.rows(), "\n"):gsub("Title", "")))
		t.eq(nil, table.concat(m.rows(), "\n"):find("# Title", 1, true))
	end)

	t.it("leaves scratch buffers alone", function()
		n.exec_lua([[
			vim.cmd('enew')
			vim.bo.buftype = 'nofile'
			vim.api.nvim_buf_set_lines(0, 0, -1, false, { "# Title" })
			vim.bo.filetype = 'markdown'
		]])
		t.eq({ "# Title" }, m.rows())
	end)

	for _, width in ipairs({ 20, 24, 30 }) do
		t.it("keeps the cursor's row inside a wrapped line with hidden marks, width " .. width, function()
			m.clear(width, 12)
			m.open({ "top", "", "**aaaa** **bbbb** **cccc** **dddd** **eeee** **ffff** target end", "", "z" })
			n.feed("3G0ft")
			local function row()
				return n.exec_lua(function()
					vim.cmd("redraw!")
					local cursor = vim.api.nvim_win_get_cursor(0)
					return vim.fn.screenpos(0, cursor[1], cursor[2] + 1).row
				end)
			end
			local before = row()
			n.feed("i")
			t.eq(before, row())
			-- `<Esc>` steps one character back: step forward first, to end on the same one
			n.feed("<Right><Esc>")
			t.eq(before, row())
			n.feed("v")
			t.eq(before, row())
		end)
	end
end)
