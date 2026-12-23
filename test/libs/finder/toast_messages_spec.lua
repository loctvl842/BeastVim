local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

-- The finder reports its problems as toasts titled "Finder" (never `vim.notify`, never a
-- "beast.finder" prefix). The LSP messages are covered in lsp_source_spec.lua.

---@return { msg: string, level: integer, title: string? }[]
local function toasts()
	return n.exec_lua(function()
		return _G.toasts
	end)
end

t.describe("finder messages", function()
	t.before_each(function()
		h.clear()
		n.exec_lua(function()
			_G.toasts = {}
			_G.Toast = function(msg, level, opts)
				_G.toasts[#_G.toasts + 1] = { msg = msg, level = level, title = opts and opts.title }
			end
			vim.fn.executable = function()
				return 0
			end
		end)
	end)

	t.it("says a search has no source", function()
		n.exec_lua(function()
			require("beast.libs.finder.pipeline.match").start({}, {})
		end)
		t.eq({ { msg = "This search has no source", level = vim.log.levels.ERROR, title = "Finder" } }, toasts())
	end)

	t.it("says no file finder was found", function()
		n.exec_lua(function()
			require("beast.libs.finder.source.files").get({ cwd = "/tmp" }, function() end)
			vim.wait(500, function()
				return #_G.toasts > 0
			end)
		end)
		t.eq({ { msg = "No file finder found (fd, rg or find)", level = vim.log.levels.WARN, title = "Finder" } }, toasts())
	end)

	t.it("says live grep needs ugrep or ripgrep", function()
		n.exec_lua(function()
			require("beast.libs.finder.source.live_grep").get({ pattern = "x", search = "x", cwd = "/tmp", files = { "/tmp/a" } }, function() end)
			vim.wait(500, function()
				return #_G.toasts > 0
			end)
		end)
		t.eq({ { msg = "Live grep needs ugrep or ripgrep installed", level = vim.log.levels.WARN, title = "Finder" } }, toasts())
	end)
end)
