local h = require("test.helper")
local notices = require("test.libs.packer.helpers.notices")
local t = require("test.testutil")
local n = h.n

-- Characterization of state.lua: dependency order, unknown and circular dependencies, load failures.
t.describe("packer state", function()
	t.before_each(function()
		h.clear()
		notices.install()
		n.exec_lua(function()
			_G.packadded = {}
			vim.cmd.packadd = function(name)
				if _G.packadd_error then
					error(_G.packadd_error)
				end
				table.insert(_G.packadded, name)
			end
			_G.packer_state = require("beast.libs.packer.state")
		end)
	end)

	t.describe("load", function()
		t.it("loads a dependency before the plugin and only once", function()
			t.eq(
				{ "b", "a" },
				n.exec_lua(function()
					_G.packer_state.plugins = { a = { name = "a", dependencies = { "b" } }, b = { name = "b" } }
					_G.packer_state.load("a")
					_G.packer_state.load("a")
					_G.packer_state.load("b")
					return _G.packadded
				end)
			)
		end)

		t.it("runs the plugin config once, after packadd", function()
			t.eq(
				{ calls = 1, packadded_first = true },
				n.exec_lua(function()
					local calls, packadded_at_config = 0, nil
					_G.packer_state.plugins = {
						a = {
							name = "a",
							config = function()
								calls = calls + 1
								packadded_at_config = #_G.packadded
							end,
						},
					}
					_G.packer_state.load("a")
					_G.packer_state.load("a")
					return { calls = calls, packadded_first = packadded_at_config == 1 }
				end)
			)
		end)

		t.it("reports an unknown dependency once and still loads the plugin", function()
			t.eq(
				{
					packadded = { "a" },
					problems = {
						{ level = "WARN", msg = "packer: 'a' declares unknown dependency 'ghost' (not a registered plugin or lib)" },
					},
				},
				n.exec_lua(function()
					_G.packer_state.plugins = { a = { name = "a", dependencies = { "ghost" } } }
					_G.packer_state.load("a")
					return { packadded = _G.packadded, problems = _G.problems() }
				end)
			)
		end)

		t.it("raises on a dependency cycle and reports the chain", function()
			t.eq(
				{ raised = true, problems = { { level = "ERROR", msg = "Circular dependency detected: a -> b -> a" } } },
				n.exec_lua(function()
					_G.packer_state.plugins = {
						a = { name = "a", dependencies = { "b" } },
						b = { name = "b", dependencies = { "a" } },
					}
					local ok = pcall(_G.packer_state.load, "a")
					return { raised = not ok, problems = _G.problems() }
				end)
			)
		end)

		t.it("reports a failing packadd and marks the operation failed", function()
			t.eq(
				{ status = "error", problems = { { level = "ERROR", msg = "Failed to load a: " } }, has_cause = true },
				n.exec_lua(function()
					_G.packadd_error = "boom"
					_G.packer_state.plugins = { a = { name = "a" } }
					_G.packer_state.load("a")
					return {
						status = require("beast.libs.packer.operation").status.a.status,
						problems = _G.problems(#"Failed to load a: "),
						has_cause = _G.problem_text(1):find("boom", 1, true) ~= nil,
					}
				end)
			)
		end)

		t.it("reports a failing config and marks the operation failed", function()
			t.eq(
				{ status = "error", problems = { { level = "ERROR", msg = "Error in config for a: " } }, has_cause = true },
				n.exec_lua(function()
					_G.packer_state.plugins = {
						a = {
							name = "a",
							config = function()
								error("bad config")
							end,
						},
					}
					_G.packer_state.load("a")
					return {
						status = require("beast.libs.packer.operation").status.a.status,
						problems = _G.problems(#"Error in config for a: "),
						has_cause = _G.problem_text(1):find("bad config", 1, true) ~= nil,
					}
				end)
			)
		end)

		t.it("skips a plugin whose install failed", function()
			t.eq(
				{ packadded = {}, notices = {} },
				n.exec_lua(function()
					_G.packer_state.plugins = { a = { name = "a" } }
					_G.packer_state.failed_plugins.a = true
					_G.packer_state.load("a")
					return { packadded = _G.packadded, notices = _G.notices }
				end)
			)
		end)
	end)

	t.describe("load_lib", function()
		t.it("reports an unknown lib", function()
			t.eq(
				{ { level = "WARN", msg = "packer: unknown lib 'nope'" } },
				n.exec_lua(function()
					_G.packer_state.load_lib("nope")
					return _G.problems()
				end)
			)
		end)
	end)
end)
