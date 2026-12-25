local h = require("test.helper")
local notices = require("test.libs.packer.helpers.notices")
local t = require("test.testutil")
local n = h.n

-- How setup() drives the install page and the dashboard from the vim.pack events. vim.pack.add is stubbed (it fires
-- the events by hand in the order vim.pack uses: every PackChangedPre, Progress 0..100, every PackChanged);
-- the page and the dashboard are recorders, the page itself is covered by install_spec.
t.describe("packer install wiring", function()
	t.before_each(function()
		h.clear()
		notices.install()
		n.exec_lua(function()
			local root = vim.fn.tempname()
			vim.env.XDG_DATA_HOME = root .. "/data"
			vim.env.XDG_STATE_HOME = root .. "/state"
			_G.wire_root = root
			vim.cmd.packadd = function() end
			vim.pack = {
				get = function()
					return {}
				end,
			}
			package.loaded["beast"] = { apply_highlights = function() end }
			package.loaded["beast.libs.packer.builtin"] = {}
			_G.wire_calls = {}
			local function rec(what)
				table.insert(_G.wire_calls, what)
			end
			local ui_open = false
			package.loaded["beast.libs.packer.ui"] = {
				open = function()
					ui_open = true
					rec("ui.open")
				end,
				refresh = function()
					rec("ui.refresh")
				end,
				is_open = function()
					return ui_open
				end,
			}
			local page_open = false
			package.loaded["beast.libs.packer.install"] = {
				is_startup = function()
					return _G.wire_startup
				end,
				open = function()
					page_open = true
					rec("install.open")
				end,
				is_open = function()
					return page_open
				end,
				set_target = function(percent)
					rec("install.target " .. percent)
				end,
				finish = function(on_done)
					page_open = false
					rec("install.finish")
					on_done()
				end,
			}
			_G.wire_startup = true
			--- vim.pack.add that installs `names` the way vim.pack announces it, then optionally fails
			_G.wire_add = function(names, percents, fail)
				vim.pack.add = function()
					rec("add.start")
					for _, name in ipairs(names) do
						vim.api.nvim_exec_autocmds("PackChangedPre", { data = { kind = "install", spec = { name = name }, active = true } })
					end
					for _, percent in ipairs(percents) do
						vim.api.nvim_exec_autocmds("Progress", { pattern = "vim.pack", data = { percent = percent, status = "running" } })
					end
					for _, name in ipairs(names) do
						vim.api.nvim_exec_autocmds("PackChanged", { data = { kind = "install", spec = { name = name }, active = true, path = "/x" } })
					end
					if fail then
						error("boom")
					end
					rec("add.end")
				end
			end
			_G.wire_setup = function(names)
				local specs = {}
				for _, name in ipairs(names) do
					table.insert(specs, { name = name, src = "https://h/" .. name })
				end
				require("beast.libs.packer").setup({ spec = specs })
			end
		end)
	end)

	t.after_each(function()
		n.exec_lua("vim.fn.delete(_G.wire_root, 'rf')")
	end)

	t.it("a startup install opens the page once, feeds it every percent, then the dashboard replaces it", function()
		t.eq(
			{
				"add.start",
				"install.open",
				"install.target 0",
				"install.target 50",
				"install.target 100",
				"add.end",
				"install.finish",
				"ui.open",
			},
			n.exec_lua(function()
				_G.wire_add({ "a", "b" }, { 0, 50, 100 })
				_G.wire_setup({ "a", "b" })
				return _G.wire_calls
			end)
		)
	end)

	t.it("the dashboard is not opened or refreshed while the page is up", function()
		t.eq(
			0,
			n.exec_lua(function()
				_G.wire_add({ "a", "b", "c" }, { 0, 33, 66, 100 })
				_G.wire_setup({ "a", "b", "c" })
				local refreshes = 0
				for _, call in ipairs(_G.wire_calls) do
					if call == "ui.refresh" then
						refreshes = refreshes + 1
					end
				end
				return refreshes
			end)
		)
	end)

	t.it("an install after startup (retry) keeps the dashboard path and never shows the page", function()
		t.eq(
			{ "add.start", "ui.open", "ui.refresh", "ui.refresh", "ui.refresh", "add.end" },
			n.exec_lua(function()
				_G.wire_startup = false
				_G.wire_add({ "a", "b" }, { 0, 50, 100 })
				_G.wire_setup({ "a", "b" })
				return _G.wire_calls
			end)
		)
	end)

	t.it("an update at startup keeps the dashboard path", function()
		t.eq(
			{ "ui.open", "ui.refresh" },
			n.exec_lua(function()
				_G.wire_setup({ "a" })
				_G.wire_calls = {}
				vim.api.nvim_exec_autocmds("PackChangedPre", { data = { kind = "update", spec = { name = "a" }, active = true } })
				vim.api.nvim_exec_autocmds("PackChanged", { data = { kind = "update", spec = { name = "a" }, active = true, path = "/x" } })
				return _G.wire_calls
			end)
		)
	end)

	t.it("a failing plugin still lets the page finish and the dashboard open", function()
		t.eq(
			{ "install.open", "install.target 100", "install.finish", "ui.open" },
			n.exec_lua(function()
				_G.wire_add({ "a" }, { 100 }, true)
				_G.wire_setup({ "a" })
				return vim.tbl_filter(function(c)
					return c ~= "add.start"
				end, _G.wire_calls)
			end)
		)
	end)

	t.it("without install events nothing opens", function()
		t.eq(
			{ "add.start", "add.end" },
			n.exec_lua(function()
				_G.wire_add({}, {})
				_G.wire_setup({ "a" })
				return _G.wire_calls
			end)
		)
	end)

	t.it("Progress events of other operations do nothing without a page", function()
		t.eq(
			{},
			n.exec_lua(function()
				_G.wire_setup({ "a" })
				vim.api.nvim_exec_autocmds("Progress", { pattern = "vim.pack", data = { percent = 40, status = "running" } })
				return _G.wire_calls
			end)
		)
	end)
end)
