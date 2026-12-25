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

-- Diagnostic counts shown on each cell.
t.describe("tabline diagnostics", function()
	t.before_each(function()
		h.clear()
		n.exec_lua(function()
			_G.context = require("beast.libs.tabline.context")
			_G.dir = (function()
				local d = vim.fn.tempname()
				vim.fn.mkdir(d, "p")
				return vim.uv.fs_realpath(d) or d
			end)()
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

	t.it("summarizes severity, total and per-severity counts of the listed buffers", function()
		-- { a.severity, a.count, a.errors[1], a.errors[3], b.severity, b.count, b.errors[2], unlisted c has no entry }
		t.eq(
			{ 1, 3, 1, 2, 2, 1, 1, true },
			n.exec_lua(function()
				local a, b, c = _G.open("a.txt"), _G.open("b.txt"), _G.open("c.txt")
				local ns = vim.api.nvim_create_namespace("diag_spec")
				local ns2 = vim.api.nvim_create_namespace("diag_spec2")
				local function d(sev)
					return { lnum = 0, col = 0, severity = sev, message = "m" }
				end
				vim.diagnostic.set(ns, a, { d(3), d(1) })
				vim.diagnostic.set(ns2, a, { d(3) }) -- a second source on the same buffer adds up
				vim.diagnostic.set(ns, b, { d(2) })
				vim.bo[c].buflisted = false
				vim.diagnostic.set(ns, c, { d(1) }) -- unlisted: not in the bar
				local by = _G.context.build({}).diag_by_buf
				return { by[a].severity, by[a].count, by[a].errors[1], by[a].errors[3], by[b].severity, by[b].count, by[b].errors[2], by[c] == nil }
			end)
		)
	end)

	t.it("has no entry for a buffer without diagnostics", function()
		t.eq(
			true,
			n.exec_lua(function()
				local a = _G.open("a.txt")
				return _G.context.build({}).diag_by_buf[a] == nil
			end)
		)
	end)
end)
