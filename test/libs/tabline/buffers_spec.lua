local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

-- Which buffers the tabline lists, and in which order.
t.describe("tabline buffer list", function()
	t.before_each(function()
		h.clear()
		n.exec_lua(function()
			_G.buffers = require("beast.libs.tabline.buffers")
			_G.dir = (function()
				local d = vim.fn.tempname()
				vim.fn.mkdir(d, "p")
				return vim.uv.fs_realpath(d) or d
			end)()
			---Edit a one-line file `name` from the temp dir and return its buffer number.
			_G.open = function(name)
				local path = _G.dir .. "/" .. name
				vim.fn.writefile({ "x" }, path)
				vim.cmd.edit(path)
				return vim.api.nvim_get_current_buf()
			end
		end)
	end)

	t.after_each(function()
		n.exec_lua("vim.fn.delete(_G.dir, 'rf')")
	end)

	t.it("lists named buffers in buffer number order", function()
		t.eq(
			true,
			n.exec_lua(function()
				local a, b, c = _G.open("a.txt"), _G.open("b.txt"), _G.open("c.txt")
				return vim.deep_equal(_G.buffers.list(), { a, b, c })
			end)
		)
	end)

	t.it("skips unlisted buffers", function()
		t.eq(
			true,
			n.exec_lua(function()
				local a, b = _G.open("a.txt"), _G.open("b.txt")
				vim.bo[a].buflisted = false
				return vim.deep_equal(_G.buffers.list(), { b })
			end)
		)
	end)

	t.it("hides an empty unnamed buffer but shows a modified one", function()
		t.eq(
			{ true, true },
			n.exec_lua(function()
				local a = _G.open("a.txt")
				local scratch = vim.api.nvim_create_buf(true, false)
				local hidden = vim.deep_equal(_G.buffers.list(), { a })
				vim.api.nvim_buf_set_lines(scratch, 0, -1, false, { "text" })
				return { hidden, vim.deep_equal(_G.buffers.list(), { a, scratch }) }
			end)
		)
	end)

	t.it("sorts by b:buffer_order when every buffer has it", function()
		t.eq(
			true,
			n.exec_lua(function()
				local a, b, c = _G.open("a.txt"), _G.open("b.txt"), _G.open("c.txt")
				vim.b[a].buffer_order = 3
				vim.b[b].buffer_order = 1
				vim.b[c].buffer_order = 2
				return vim.deep_equal(_G.buffers.list(), { b, c, a })
			end)
		)
	end)

	t.it("falls back to buffer number order when one buffer has no order", function()
		t.eq(
			true,
			n.exec_lua(function()
				local a, b, c = _G.open("a.txt"), _G.open("b.txt"), _G.open("c.txt")
				vim.b[a].buffer_order = 3
				vim.b[b].buffer_order = 1
				return vim.deep_equal(_G.buffers.list(), { a, b, c })
			end)
		)
	end)
end)
