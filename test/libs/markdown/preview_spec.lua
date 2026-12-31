local t = require("test.testutil")
local n = require("test.helper").n
local m = require("test.libs.markdown.helper")

-- The finder preview: a float over a scratch buffer that is never current and is reused from item
-- to item.
t.describe("markdown in the finder preview", function()
	t.before_each(function()
		m.clear(40, 8)
		n.exec_lua(function()
			_G.view = require("beast.libs.finder.ui.preview").create(0, 0, 30, 5)
			function _G.show(lines, ft)
				vim.api.nvim_buf_set_lines(_G.view.buf, 0, -1, false, lines)
				vim.bo[_G.view.buf].filetype = ft
			end
		end)
	end)

	--- The first text row inside the preview's border.
	local function row()
		return (m.rows()[2] or ""):match("│%s*%d*%s*(.-)%s*│")
	end

	t.it("is drawn, stays drawn for the next item and while typing elsewhere", function()
		n.exec_lua("_G.show({ '**one**' }, 'markdown')")
		t.eq("one", row())
		n.exec_lua("vim.api.nvim_buf_set_lines(_G.view.buf, 0, -1, false, { '**two**' })")
		t.eq("two", row())
		n.feed("i")
		t.eq("two", row())
		n.feed("<Esc>")
	end)

	-- the picker: the user types in its prompt while the preview's content arrives
	t.it("is drawn when its content arrives while typing", function()
		n.feed("i")
		n.exec_lua("_G.show({ '## **one**' }, 'markdown')")
		t.eq("󰎨  one", row())
		t.eq(2, n.exec_lua("return vim.wo[_G.view.win].conceallevel"))
		n.feed("<Esc>")
	end)

	t.it("gives the window back when the next item is not markdown", function()
		t.eq(false, n.exec_lua("return vim.wo[_G.view.win].wrap"))
		n.exec_lua("_G.show({ '**one**' }, 'markdown')")
		t.eq(true, n.exec_lua("return vim.wo[_G.view.win].wrap"))
		n.exec_lua("_G.show({ 'x **= 2' }, 'python')")
		t.eq(false, n.exec_lua("return vim.wo[_G.view.win].wrap"))
		t.eq("x **= 2", row())
	end)
end)
