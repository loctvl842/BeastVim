local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

t.describe("packer state.prime_installed", function()
	t.before_each(function()
		h.clear()
		n.exec_lua(function()
			_G.get_calls = {}
			vim.pack = {
				get = function(names, opts)
					table.insert(_G.get_calls, { names = names, info = opts and opts.info })
					return { { spec = { name = "a" } }, { spec = { name = "b" } } }
				end,
			}
			_G.packer_state = require("beast.libs.packer.state")
		end)
	end)

	t.it("asks vim.pack for every plugin without the git info, and marks each as installed", function()
		t.eq(
			{ calls = { { info = false } }, installed = { a = true, b = true } },
			n.exec_lua(function()
				_G.packer_state.prime_installed()
				return { calls = _G.get_calls, installed = _G.packer_state.installed_plugins }
			end)
		)
	end)

	t.it("does nothing the second time", function()
		t.eq(
			1,
			n.exec_lua(function()
				_G.packer_state.prime_installed()
				_G.packer_state.prime_installed()
				return #_G.get_calls
			end)
		)
	end)

	t.it("keeps what PackChanged already recorded", function()
		t.eq(
			{ a = true, b = true, c = true },
			n.exec_lua(function()
				_G.packer_state.installed_plugins.c = true
				_G.packer_state.prime_installed()
				return _G.packer_state.installed_plugins
			end)
		)
	end)
end)
