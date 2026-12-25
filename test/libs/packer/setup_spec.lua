local h = require("test.helper")
local notices = require("test.libs.packer.helpers.notices")
local t = require("test.testutil")
local n = h.n

-- Characterization of packer.setup and the PackChanged handler: where a build step runs and how
-- install, update and delete are tracked. vim.pack.add is stubbed (nothing is cloned); events are fired by hand.
t.describe("packer setup", function()
	t.before_each(function()
		h.clear()
		notices.install()
		n.exec_lua(function()
			local root = vim.fn.tempname()
			vim.env.XDG_DATA_HOME = root .. "/data"
			vim.env.XDG_STATE_HOME = root .. "/state"
			_G.root = root
			vim.cmd.packadd = function() end
			vim.pack = {
				add = function() end,
				get = function()
					return {}
				end,
			}
			package.loaded["beast"] = { apply_highlights = function() end }
			package.loaded["beast.libs.packer.builtin"] = {}
			_G.ui_calls = {}
			package.loaded["beast.libs.packer.ui"] = {
				open = function()
					table.insert(_G.ui_calls, "open")
				end,
				refresh = function()
					table.insert(_G.ui_calls, "refresh")
				end,
				is_open = function()
					return #_G.ui_calls > 0
				end,
			}
			--- The folder vim.pack keeps plugin `name` in, created on disk.
			_G.plugin_dir = function(name)
				local dir = vim.fn.stdpath("data") .. "/site/pack/core/opt/" .. name
				vim.fn.mkdir(dir, "p")
				return dir
			end
			--- packer.setup with these plugin specs (`src` is derived from the name).
			_G.setup = function(specs)
				for _, s in ipairs(specs) do
					s.src = s.src or ("https://h/" .. s.name)
				end
				require("beast.libs.packer").setup({ spec = specs })
			end
			_G.fire = function(event, kind, name, path)
				vim.api.nvim_exec_autocmds(event, { data = { kind = kind, spec = { name = name }, path = path, active = true } })
			end
		end)
	end)

	t.after_each(function()
		n.exec_lua("vim.fn.delete(_G.root, 'rf')")
	end)

	t.describe("build step", function()
		t.it("runs a function build in the plugin folder with its dir on the runtimepath, then restores it", function()
			t.eq(
				{ dir_ok = true, first_rtp_ok = true, restored = true, spec_name = "x" },
				n.exec_lua(function()
					local dir = _G.plugin_dir("x")
					local seen = {}
					local before = vim.o.runtimepath
					_G.setup({
						{
							name = "x",
							build = function(spec, d)
								seen = { dir = d, rtp = vim.o.runtimepath, spec_name = spec.name }
							end,
						},
					})
					_G.fire("PackChanged", "install", "x", dir)
					return {
						dir_ok = seen.dir == dir,
						first_rtp_ok = vim.split(seen.rtp, ",", { plain = true })[1] == dir,
						restored = vim.o.runtimepath == before,
						spec_name = seen.spec_name,
					}
				end)
			)
		end)

		t.it("runs a function build in the folder the event reports, not a rebuilt default", function()
			t.eq(
				{ dir_ok = true, first_rtp_ok = true },
				n.exec_lua(function()
					local elsewhere = vim.fn.tempname() .. "/elsewhere"
					vim.fn.mkdir(elsewhere, "p")
					local seen = {}
					_G.setup({
						{
							name = "x",
							build = function(_, d)
								seen = { dir = d, rtp = vim.o.runtimepath }
							end,
						},
					})
					_G.fire("PackChanged", "install", "x", elsewhere)
					return {
						dir_ok = seen.dir == elsewhere,
						first_rtp_ok = vim.split(seen.rtp, ",", { plain = true })[1] == elsewhere,
					}
				end)
			)
		end)

		t.it("runs a shell build in the folder the event reports", function()
			t.eq(
				"built",
				n.exec_lua(function()
					local elsewhere = vim.fn.tempname() .. "/elsewhere"
					vim.fn.mkdir(elsewhere, "p")
					_G.setup({ { name = "x", build = "printf built > out.txt" } })
					_G.fire("PackChanged", "install", "x", elsewhere)
					local function read()
						local f = io.open(elsewhere .. "/out.txt")
						local s = f and f:read("*a")
						if f then
							f:close()
						end
						return s
					end
					vim.wait(5000, function()
						return read() == "built"
					end, 20)
					return read()
				end)
			)
		end)

		t.it("runs the build after an update as well", function()
			t.eq(
				1,
				n.exec_lua(function()
					local dir = _G.plugin_dir("x")
					local calls = 0
					_G.setup({
						{
							name = "x",
							build = function()
								calls = calls + 1
							end,
						},
					})
					_G.fire("PackChanged", "update", "x", dir)
					return calls
				end)
			)
		end)

		t.it("reports a failing function build and still restores the runtimepath", function()
			t.eq(
				{ restored = true, problems = { { level = "ERROR", msg = "Build errored for x: " } }, has_cause = true },
				n.exec_lua(function()
					local dir = _G.plugin_dir("x")
					local before = vim.o.runtimepath
					_G.setup({
						{
							name = "x",
							build = function()
								error("nope")
							end,
						},
					})
					_G.fire("PackChanged", "install", "x", dir)
					return {
						restored = vim.o.runtimepath == before,
						problems = _G.problems(#"Build errored for x: "),
						has_cause = _G.problem_text(1):find("nope", 1, true) ~= nil,
					}
				end)
			)
		end)

		t.it("runs an Ex command build and reports one that fails", function()
			t.eq(
				{ ran = 1, problems = { { level = "ERROR", msg = "Build cmd failed for y: " } } },
				n.exec_lua(function()
					local ran = 0
					vim.api.nvim_create_user_command("PackerBuildProbe", function()
						ran = ran + 1
					end, {})
					local dir_x, dir_y = _G.plugin_dir("x"), _G.plugin_dir("y")
					_G.setup({ { name = "x", build = ":PackerBuildProbe" }, { name = "y", build = ":lua error('x')" } })
					_G.fire("PackChanged", "install", "x", dir_x)
					_G.fire("PackChanged", "install", "y", dir_y)
					return { ran = ran, problems = _G.problems(#"Build cmd failed for y: ") }
				end)
			)
		end)

		t.it("runs a shell build with the plugin folder as its working directory", function()
			t.eq(
				"built",
				n.exec_lua(function()
					local dir = _G.plugin_dir("x")
					_G.setup({ { name = "x", build = "printf built > out.txt" } })
					_G.fire("PackChanged", "install", "x", dir)
					local function read()
						local f = io.open(dir .. "/out.txt")
						local s = f and f:read("*a")
						if f then
							f:close()
						end
						return s
					end
					vim.wait(5000, function()
						return read() == "built"
					end, 20)
					return read()
				end)
			)
		end)

		t.it("runs every command of a list build (they start together, so no order is promised)", function()
			t.eq(
				"ab",
				n.exec_lua(function()
					local dir = _G.plugin_dir("x")
					_G.setup({ { name = "x", build = { "printf a >> out.txt", "printf b >> out.txt" } } })
					_G.fire("PackChanged", "install", "x", dir)
					local function read()
						local f = io.open(dir .. "/out.txt")
						local s = f and f:read("*a")
						if f then
							f:close()
						end
						return s
					end
					vim.wait(5000, function()
						return #(read() or "") >= 2
					end, 20)
					local chars = vim.split(read() or "", "")
					table.sort(chars)
					return table.concat(chars)
				end)
			)
		end)

		t.it("reports a failing shell build", function()
			t.eq(
				{ { level = "ERROR", msg = "Build failed for x: " } },
				n.exec_lua(function()
					local dir = _G.plugin_dir("x")
					_G.setup({ { name = "x", build = "exit 3" } })
					_G.fire("PackChanged", "install", "x", dir)
					vim.wait(5000, function()
						return #_G.problems() > 0
					end, 20)
					return _G.problems(#"Build failed for x: ")
				end)
			)
		end)
	end)

	t.describe("init step", function()
		t.it("reports a failing plugin init and still sets up the others", function()
			t.eq(
				{
					problems = { { level = "ERROR", msg = "Error in init for x: " } },
					has_cause = true,
					registered = true,
					other_init_ran = true,
				},
				n.exec_lua(function()
					local other = false
					_G.setup({
						{
							name = "x",
							init = function()
								error("init boom")
							end,
						},
						{
							name = "y",
							init = function()
								other = true
							end,
						},
					})
					local state = require("beast.libs.packer.state")
					return {
						problems = _G.problems(#"Error in init for x: "),
						has_cause = _G.problem_text(1):find("init boom", 1, true) ~= nil,
						registered = state.plugins.x ~= nil and state.plugins.y ~= nil,
						other_init_ran = other,
					}
				end)
			)
		end)
	end)

	t.describe("bookkeeping", function()
		t.it("tracks an install from start to success", function()
			t.eq(
				{ during = "in_progress", after = "success", message = "installed", installed = true, problems = {} },
				n.exec_lua(function()
					local op = require("beast.libs.packer.operation")
					local state = require("beast.libs.packer.state")
					local dir = _G.plugin_dir("x")
					_G.setup({ { name = "x" } })
					_G.fire("PackChangedPre", "install", "x", dir)
					local during = op.status.x.status
					_G.fire("PackChanged", "install", "x", dir)
					return {
						during = during,
						after = op.status.x.status,
						message = op.status.x.message,
						installed = state.installed_plugins.x == true,
						problems = _G.problems(),
					}
				end)
			)
		end)

		t.it("tracks an update the same way", function()
			t.eq(
				{ during = "in_progress", after = "success", message = "updated" },
				n.exec_lua(function()
					local op = require("beast.libs.packer.operation")
					local dir = _G.plugin_dir("x")
					_G.setup({ { name = "x" } })
					_G.fire("PackChangedPre", "update", "x", dir)
					local during = op.status.x.status
					_G.fire("PackChanged", "update", "x", dir)
					return { during = during, after = op.status.x.status, message = op.status.x.message }
				end)
			)
		end)

		t.it("opens the window on the first install and refreshes it afterwards", function()
			t.eq(
				{ "open", "refresh" },
				n.exec_lua(function()
					local dir = _G.plugin_dir("x")
					_G.setup({ { name = "x" }, { name = "y" } })
					_G.fire("PackChangedPre", "install", "x", dir)
					_G.fire("PackChangedPre", "install", "y", dir)
					return _G.ui_calls
				end)
			)
		end)

		t.it("forgets deleted plugins, most recent first, and clears their operation", function()
			t.eq(
				{ deleted = { "y", "x" }, registered = false, loaded = false, op = false },
				n.exec_lua(function()
					local state = require("beast.libs.packer.state")
					local op = require("beast.libs.packer.operation")
					local dir = _G.plugin_dir("x")
					_G.setup({ { name = "x" }, { name = "y" } })
					state.loaded_plugins.x = true
					op.start("x", "install")
					_G.fire("PackChanged", "delete", "x", dir)
					_G.fire("PackChanged", "delete", "y", dir)
					return {
						deleted = state.deleted_plugins,
						registered = state.plugins.x ~= nil or state.plugins.y ~= nil,
						loaded = state.loaded_plugins.x == true,
						op = op.status.x ~= nil,
					}
				end)
			)
		end)
	end)
end)
