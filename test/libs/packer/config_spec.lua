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
end)
