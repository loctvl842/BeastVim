local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

t.describe("packer config", function()
	t.before_each(h.clear)

	t.it("plugin_dir is the folder vim.pack keeps a plugin in", function()
		t.eq(
			true,
			n.exec_lua(function()
				local dir = require("beast.libs.packer.config").plugin_dir("foo.nvim")
				return dir == vim.fn.stdpath("data") .. "/site/pack/core/opt/foo.nvim"
			end)
		)
	end)

	t.it("plugin_dir follows the data directory", function()
		t.eq(
			true,
			n.exec_lua(function()
				vim.env.XDG_DATA_HOME = "/tmp/xdg-packer-config-spec"
				local dir = require("beast.libs.packer.config").plugin_dir("foo.nvim")
				return vim.startswith(dir, "/tmp/xdg-packer-config-spec/") and vim.endswith(dir, "/site/pack/core/opt/foo.nvim")
			end)
		)
	end)

	t.describe("install settings", function()
		local function smoothing(value)
			return n.exec_lua(function(v)
				_G.packer_cfg_warned = {}
				local logger = {
					warn = function(msg, ctx)
						table.insert(_G.packer_cfg_warned, { msg = msg, ctx = ctx })
					end,
				}
				_G.Log = {
					get = function()
						return logger
					end,
				}
				local config = require("beast.libs.packer.config")
				if v ~= vim.NIL then
					config.setup({ install = { smoothing = v } })
				end
				local first = config.install_smoothing()
				config.install_smoothing()
				return { first, #_G.packer_cfg_warned }
			end, value == nil and vim.NIL or value)
		end

		t.it("defaults to smoothing 0.25 and the two shipped drawings", function()
			t.eq(
				{ 0.25, { "assets/logo.txt", "assets/logo-compact.txt", "assets/logo-small.txt", "assets/logo-braille.txt", "assets/logo-tiny.txt" } },
				n.exec_lua(function()
					local config = require("beast.libs.packer.config")
					return { config.install_smoothing(), config.install.logos }
				end)
			)
		end)

		t.it("keeps a value inside 0.05..1.0 without a warning", function()
			t.eq({ 0.5, 0 }, smoothing(0.5))
		end)

		t.it("accepts both ends of the range", function()
			t.eq({ 0.05, 0 }, smoothing(0.05))
			t.eq({ 1, 0 }, smoothing(1.0))
		end)

		t.it("clamps a value above the range and warns once", function()
			t.eq({ 1, 1 }, smoothing(3))
		end)

		t.it("clamps a value below the range and warns once", function()
			t.eq({ 0.05, 1 }, smoothing(-2))
		end)

		t.it("falls back to the default for a value that is not a number and warns once", function()
			t.eq(
				{ 0.25, 1 },
				n.exec_lua(function()
					local warned = 0
					_G.Log = {
						get = function()
							return {
								warn = function()
									warned = warned + 1
								end,
							}
						end,
					}
					local config = require("beast.libs.packer.config")
					config.setup({ install = { smoothing = "fast" } })
					local value = config.install_smoothing()
					config.install_smoothing()
					return { value, warned }
				end)
			)
		end)

		t.it("a user value for logos replaces the list", function()
			t.eq(
				{ "mine.txt" },
				n.exec_lua(function()
					local config = require("beast.libs.packer.config")
					config.setup({ install = { logos = { "mine.txt" } } })
					return config.install.logos
				end)
			)
		end)
	end)
end)
