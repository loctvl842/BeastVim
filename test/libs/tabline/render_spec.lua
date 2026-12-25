local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

-- Tabline render and redraw behavior (Neovim 0.13 upgrade).
t.describe("tabline render", function()
	t.before_each(function()
		h.clear()
		n.exec_lua(function()
			_G.dir = (function()
				local d = vim.fn.tempname()
				vim.fn.mkdir(d, "p")
				return vim.uv.fs_realpath(d) or d
			end)()
			---Write a one-line file `name` into the temp dir and return its path.
			_G.make_file = function(name)
				local path = _G.dir .. "/" .. name
				vim.fn.writefile({ "x" }, path)
				return path
			end
			-- Count vim.schedule calls made after `_G.sched = 0` (each one is a queued redraw).
			_G.sched = 0
			local orig = vim.schedule
			vim.schedule = function(fn)
				_G.sched = _G.sched + 1
				return orig(fn)
			end
		end)
	end)

	t.after_each(function()
		n.exec_lua("vim.fn.delete(_G.dir, 'rf')")
	end)

	t.describe("redraw requests", function()
		t.it("a burst of diagnostic updates queues one redraw", function()
			t.eq(
				1,
				n.exec_lua(function()
					local tabline = require("beast.libs.tabline")
					tabline.setup({})
					vim.cmd.edit(_G.make_file("a.txt"))
					local buf = vim.api.nvim_get_current_buf()
					local ns = vim.api.nvim_create_namespace("render_spec")
					vim.wait(50) -- let the redraws queued by setup and the edit run first
					_G.sched = 0
					for i = 1, 5 do
						vim.diagnostic.set(ns, buf, { { lnum = 0, col = 0, severity = 1, message = "m" .. i } })
					end
					return _G.sched
				end)
			)
		end)

		t.it("a queued redraw runs once and a later event queues a new one", function()
			t.eq(
				{ 1, 1 },
				n.exec_lua(function()
					local tabline = require("beast.libs.tabline")
					tabline.setup({})
					vim.cmd.edit(_G.make_file("a.txt"))
					local buf = vim.api.nvim_get_current_buf()
					local ns = vim.api.nvim_create_namespace("render_spec")
					local out = {}
					vim.wait(50) -- let the redraws queued by setup and the edit run first
					for round = 1, 2 do
						_G.sched = 0
						vim.diagnostic.set(ns, buf, { { lnum = 0, col = 0, severity = 1, message = "m" .. round } })
						vim.diagnostic.set(ns, buf, { { lnum = 0, col = 0, severity = 2, message = "n" .. round } })
						out[round] = _G.sched
						vim.wait(50) -- let the queued redraw run
					end
					return out
				end)
			)
		end)
	end)

	t.describe("render output", function()
		t.it("lists the open files in order and marks the current one selected", function()
			t.eq(
				{ true, true, true },
				n.exec_lua(function()
					local tabline = require("beast.libs.tabline")
					tabline.setup({})
					vim.cmd.edit(_G.make_file("a.txt"))
					vim.cmd.edit(_G.make_file("b.txt"))
					vim.cmd.edit(_G.make_file("c.txt"))
					tabline._invalidate()
					local out = tabline.render()
					local a, b, c = out:find("a.txt", 1, true), out:find("b.txt", 1, true), out:find("c.txt", 1, true)
					local selected = out:find("BeastTlBufferSelected#", 1, true)
					return { a < b and b < c, selected ~= nil and selected < c and selected > b, out:find("BeastTlPid", 1, true) == nil }
				end)
			)
		end)

		t.it("the PID badge uses the BeastTlPid highlight group", function()
			t.eq(
				true,
				n.exec_lua(function()
					local tabline = require("beast.libs.tabline")
					tabline.setup({ show_pid = true })
					tabline._invalidate()
					return tabline.render():find("%#BeastTlPid#", 1, true) ~= nil
				end)
			)
		end)
	end)

	t.describe("tab labels", function()
		t.it("the selected tab label follows a moved tab", function()
			t.eq(
				{ "3", "1" },
				n.exec_lua(function()
					local tabline = require("beast.libs.tabline")
					tabline.setup({})
					vim.cmd.edit(_G.make_file("a.txt"))
					vim.cmd.tabnew(_G.make_file("b.txt"))
					vim.cmd.tabnew(_G.make_file("c.txt"))
					local function selected()
						return tabline.render():match("%%(%d+)T%%#BeastTlTabSelected#")
					end
					local before = selected()
					vim.cmd("tabmove 0")
					vim.wait(50) -- TabMoved is deferred: it fires on the next event loop tick
					return { before, selected() }
				end)
			)
		end)

		t.it("closing a tab you are not on keeps the labels right", function()
			t.eq(
				{ "2", 2 },
				n.exec_lua(function()
					local tabline = require("beast.libs.tabline")
					tabline.setup({})
					vim.cmd.edit(_G.make_file("a.txt"))
					vim.cmd.tabnew(_G.make_file("b.txt"))
					vim.cmd.tabnew(_G.make_file("c.txt"))
					vim.cmd("tabclose 1")
					vim.wait(50)
					local _, count = tabline.render():gsub("T%%#BeastTlTab", "")
					return { tabline.render():match("%%(%d+)T%%#BeastTlTabSelected#"), count }
				end)
			)
		end)
	end)

	t.describe("diagnostic counts", function()
		---Diagnostic count badge of the current cell, as rendered ("" when there is none).
		local function badge()
			return n.exec_lua(function()
				local tabline = require("beast.libs.tabline")
				return tabline.render():match("BeastTlDiag%w+Selected# (%d+)") or ""
			end)
		end

		t.it("shows the count, follows changes and clears when the diagnostics are reset", function()
			n.exec_lua(function()
				require("beast.libs.tabline").setup({})
				vim.cmd.edit(_G.make_file("a.txt"))
				_G.buf = vim.api.nvim_get_current_buf()
				_G.ns = vim.api.nvim_create_namespace("render_spec")
				_G.d = function()
					return { lnum = 0, col = 0, severity = 1, message = "m" }
				end
			end)
			t.eq("", badge())
			n.exec_lua("vim.diagnostic.set(_G.ns, _G.buf, { _G.d() })")
			t.eq("1", badge())
			n.exec_lua("vim.diagnostic.set(_G.ns, _G.buf, { _G.d(), _G.d() })")
			t.eq("2", badge())
			n.exec_lua("vim.diagnostic.reset(_G.ns, _G.buf)")
			t.eq("", badge())
		end)

		t.it("keeps the shown counts in insert mode when 'update_in_insert' is off", function()
			n.exec_lua(function()
				vim.diagnostic.config({ update_in_insert = false })
				require("beast.libs.tabline").setup({})
				vim.cmd.edit(_G.make_file("a.txt"))
				_G.buf = vim.api.nvim_get_current_buf()
				_G.ns = vim.api.nvim_create_namespace("render_spec")
				_G.d = function()
					return { lnum = 0, col = 0, severity = 1, message = "m" }
				end
				vim.diagnostic.set(_G.ns, _G.buf, { _G.d() })
			end)
			t.eq("1", badge())
			n.feed("i")
			n.exec_lua("vim.diagnostic.set(_G.ns, _G.buf, { _G.d(), _G.d() })")
			t.eq("1", badge()) -- typing: the badge does not move
			n.feed("<Esc>")
			n.exec_lua("require('beast.libs.tabline')._invalidate()")
			t.eq("2", badge()) -- the next rebuild after Insert counts
		end)

		t.it("counts a buffer that already had diagnostics when it joins the bar", function()
			t.eq(
				"1",
				n.exec_lua(function()
					local tabline = require("beast.libs.tabline")
					tabline.setup({})
					vim.cmd.edit(_G.make_file("a.txt"))
					local hidden = vim.api.nvim_create_buf(false, false)
					vim.api.nvim_buf_set_name(hidden, _G.dir .. "/b.txt")
					vim.diagnostic.set(vim.api.nvim_create_namespace("render_spec"), hidden, {
						{ lnum = 0, col = 0, severity = 1, message = "m" },
					})
					tabline.render()
					vim.bo[hidden].buflisted = true -- joins the bar: no new diagnostic event
					vim.api.nvim_set_current_buf(hidden)
					return tabline.render():match("BeastTlDiag%w+Selected# (%d+)") or ""
				end)
			)
		end)
	end)
end)
