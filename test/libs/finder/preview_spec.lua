local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

-- What the preview pane shows for a file: its first lines, Windows line endings cleaned, a binary file
-- named as such, and a bounded number of lines however big the file is.

---Show `content` (written to a temp file) in a preview pane and return the buffer's lines.
---@param content string
---@return string[] lines
---@return integer loaded_line_count
local function preview(content)
	return n.exec_lua(function(content)
		local path = vim.fn.tempname() .. ".txt"
		local fd = assert(io.open(path, "wb"))
		fd:write(content)
		fd:close()
		local ui = require("beast.libs.finder.ui.preview")
		local view = ui.create(1, 1, 60, 20)
		ui.show(view, { file = path })
		return vim.api.nvim_buf_get_lines(view.buf, 0, -1, false), view.loaded_line_count
	end, content)
end

t.describe("finder file preview", function()
	t.before_each(h.clear)

	t.it("shows the lines of a source file", function()
		local lines = preview("local a = 1\nreturn a\n")
		t.eq({ "local a = 1", "return a" }, lines)
	end)

	t.it("drops the carriage returns of a Windows file", function()
		t.eq({ "one", "two" }, (preview("one\r\ntwo\r\n")))
	end)

	t.it("names a binary file as such", function()
		t.eq({ "(binary file)" }, (preview("MZ\0\0\1\2\3\n\0")))
	end)

	t.it("shows only the first 3000 lines of a long file", function()
		local lines, count = preview(("x\n"):rep(10000))
		t.eq({ 3000, 3000 }, { #lines, count })
	end)

	t.it("shows a file whose only line is huge without freezing", function()
		local start = vim.uv.hrtime()
		local lines = preview(("y"):rep(5 * 1024 * 1024))
		t.eq(1, #lines)
		t.eq(true, (vim.uv.hrtime() - start) / 1e9 < 5)
	end)
end)
