local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

-- Indent in a tree with errors (lua/beast/libs/treesitter/indent.lua).
--
-- Only the rows around a line are scanned for `indents` captures, but in a tree with errors the
-- walk also reads captures of the children of each ancestor, which can sit above the line. The
-- fixture is 46 lines of C with a stray "(" at the end of line 31 (`if (...) { (`), which turns the
-- rest of the function into an error tree. The expected indents are what the first
-- implementation, which scanned the whole tree, returned for every line: line 36 is 12 there,
-- and 8 when only the rows around it are scanned.
t.describe("treesitter indent in a tree with errors", function()
	t.before_each(function()
		h.clear()
		n.exec_lua(function()
			vim.opt.runtimepath:prepend(vim.fn.getcwd() .. "/test/libs/treesitter/fixtures")
			require("beast.libs.treesitter.query_predicates") -- what \`setup\` registers
		end)
	end)

	local EXPECTED = {
		-1,
		0,
		0,
		0,
		4,
		8,
		8,
		12,
		12,
		8,
		8,
		4,
		0,
		4,
		8,
		8,
		8,
		8,
		8,
		4,
		8,
		12,
		12,
		8,
		4,
		0,
		-4,
		0,
		0,
		4,
		4,
		12,
		12,
		16,
		12,
		12,
		4,
		4,
		0,
		0,
		0,
		0,
		0,
		0,
		0,
		0,
	}

	t.it("indents every line like a scan of the whole tree", function()
		t.eq(
			EXPECTED,
			n.exec_lua(function()
				local lines = vim.fn.readfile(vim.fn.getcwd() .. "/test/libs/treesitter/fixtures/broken.c")
				lines[31] = lines[31] .. " ("
				local buf = vim.api.nvim_create_buf(false, true)
				vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
				vim.bo[buf].filetype = "c"
				vim.bo[buf].shiftwidth = 4
				vim.api.nvim_set_current_buf(buf)
				vim.treesitter.start(buf, "c")
				local indent = require("beast.libs.treesitter.indent")
				local out = {}
				for lnum = 1, #lines do
					out[lnum] = indent.get_indent(lnum)
				end
				return out
			end)
		)
	end)

	t.it("has errors in the fixture, so the test covers the error path", function()
		t.eq(
			true,
			n.exec_lua(function()
				local lines = vim.fn.readfile(vim.fn.getcwd() .. "/test/libs/treesitter/fixtures/broken.c")
				lines[31] = lines[31] .. " ("
				local buf = vim.api.nvim_create_buf(false, true)
				vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
				vim.bo[buf].filetype = "c"
				vim.api.nvim_set_current_buf(buf)
				vim.treesitter.start(buf, "c")
				return vim.treesitter.get_parser(buf):parse(true)[1]:root():has_error()
			end)
		)
	end)
end)
