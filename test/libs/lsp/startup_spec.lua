local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

-- `Lsp.setup` runs at every startup, so it leaves Neovim's LSP client and diagnostics unloaded until
-- a file or a server needs them.

t.describe("lsp startup cost", function()
	t.before_each(function()
		h.clear()
		n.exec_lua(function()
			_G.Icon = require("beast.icon")
			_G.Key = Util.mod("beast.libs.key")
			require("beast.libs.lsp").setup({})
		end)
	end)

	local function loaded()
		return n.exec_lua(function()
			return { package.loaded["vim.lsp"] ~= nil, package.loaded["vim.diagnostic"] ~= nil }
		end)
	end

	t.it("setup loads neither vim.lsp nor vim.diagnostic", function()
		t.eq({ false, false }, loaded())
	end)

	t.it("asking for the project root loads no LSP client", function()
		n.exec_lua(function()
			vim.cmd.edit(vim.fn.tempname())
			Util.root()
		end)
		t.eq({ false, false }, loaded())
	end)

	t.it("a special buffer's filetype does not activate", function()
		n.exec_lua(function()
			vim.bo.buftype = "nofile"
			vim.bo.filetype = "x_panel"
		end)
		t.eq({ false, false }, loaded())
	end)

	t.it("the first file type publishes capabilities and diagnostic settings", function()
		t.eq(
			{ "table", true },
			n.exec_lua(function()
				vim.bo.filetype = "x_file"
				return { type(vim.lsp.config["*"].capabilities), vim.diagnostic.config().severity_sort }
			end)
		)
	end)

	t.it("registering a server activates without a file type", function()
		t.eq(
			{ "table", true },
			n.exec_lua(function()
				require("beast.libs.lsp").register("fake", { cmd = { "/bin/true" }, filetypes = { "x_fake" } })
				return { type(vim.lsp.config["*"].capabilities), vim.diagnostic.config().severity_sort }
			end)
		)
	end)

	t.it("keeps the diagnostic options of a setup that follows a registration", function()
		t.eq(
			false,
			n.exec_lua(function()
				package.loaded["beast.libs.lsp"] = nil
				local Lsp = require("beast.libs.lsp")
				Lsp.register("early", { cmd = { "/bin/true" }, filetypes = { "x_early" } })
				Lsp.setup({ diagnostics = { severity_sort = false } })
				return vim.diagnostic.config().severity_sort
			end)
		)
	end)
end)
