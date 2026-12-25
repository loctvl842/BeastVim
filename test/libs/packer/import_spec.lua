local h = require("test.helper")
local notices = require("test.libs.packer.helpers.notices")
local t = require("test.testutil")
local n = h.n

-- Characterization of import.lua: spec expansion and the messages for the four bad inputs.
t.describe("packer import", function()
	t.before_each(function()
		h.clear()
		notices.install()
		n.exec_lua(function()
			_G.import = require("beast.libs.packer.import")
		end)
	end)

	t.it("expands an import in order and keeps plain specs", function()
		t.eq(
			{ "x", "a", "b", "y" },
			n.exec_lua(function()
				package.preload["spec.mod"] = function()
					return { { src = "https://h/a", name = "a" }, { src = "https://h/b", name = "b" } }
				end
				local out = _G.import.expand_imports({
					{ src = "https://h/x", name = "x" },
					{ import = "spec.mod" },
					{ src = "https://h/y", name = "y" },
				})
				return vim.tbl_map(function(s)
					return s.name
				end, out)
			end)
		)
	end)

	t.it("skips an import that is disabled or whose cond is false", function()
		t.eq(
			0,
			n.exec_lua(function()
				package.preload["spec.mod"] = function()
					return { { src = "https://h/a", name = "a" } }
				end
				return #_G.import.expand_imports({
					{ import = "spec.mod", enabled = false },
					{
						import = "spec.mod",
						cond = function()
							return false
						end,
					},
				})
			end)
		)
	end)

	t.it("reports an imported spec that has both src and import, and drops it", function()
		t.eq(
			{ count = 0, notice = { level = "ERROR", msg = "Spec cannot have both 'src' and 'import' fields" } },
			n.exec_lua(function()
				package.preload["spec.mod"] = function()
					return { { src = "https://h/a", import = "other" } }
				end
				local out = _G.import.expand_imports({ { import = "spec.mod" } })
				return { count = #out, notice = _G.problems()[1] }
			end)
		)
	end)

	t.it("reports a spec that has both src and import at the top level", function()
		t.eq(
			{ n = 1, first = { level = "ERROR", msg = "Spec cannot have both 'src' and 'import' fields" } },
			n.exec_lua(function()
				_G.import.expand_imports({ { src = "https://h/a", import = "other" } })
				return { n = #_G.problems(), first = _G.problems()[1] }
			end)
		)
	end)

	t.it("reports a module that fails to load and returns no specs", function()
		t.eq(
			{ count = 0, notice = { level = "WARN", msg = "Failed to load specs from bad.mod: " }, has_cause = true },
			n.exec_lua(function()
				package.preload["bad.mod"] = function()
					error("boom")
				end
				local out = _G.import.expand_imports({ { import = "bad.mod" } })
				return {
					count = #out,
					notice = _G.problems(#"Failed to load specs from bad.mod: ")[1],
					has_cause = _G.problem_text(1):find("boom", 1, true) ~= nil,
				}
			end)
		)
	end)

	t.it("reports a module that does not return a table", function()
		t.eq(
			{ count = 0, notice = { level = "ERROR", msg = "Module str.mod did not return a table" } },
			n.exec_lua(function()
				package.preload["str.mod"] = function()
					return "not a table"
				end
				local out = _G.import.expand_imports({ { import = "str.mod" } })
				return { count = #out, notice = _G.problems()[1] }
			end)
		)
	end)

	t.it("reports a circular import once and keeps the specs found", function()
		t.eq(
			{ names = { "a" }, n = 1, notice = { level = "WARN", msg = "Circular import detected: cyc.a" } },
			n.exec_lua(function()
				package.preload["cyc.a"] = function()
					return { { src = "https://h/a", name = "a" }, { import = "cyc.b" } }
				end
				package.preload["cyc.b"] = function()
					return { { import = "cyc.a" } }
				end
				local out = _G.import.expand_imports({ { import = "cyc.a" } })
				return {
					names = vim.tbl_map(function(s)
						return s.name
					end, out),
					n = #_G.problems(),
					notice = _G.problems()[1],
				}
			end)
		)
	end)
end)
