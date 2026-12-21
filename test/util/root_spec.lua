local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

---Child-side: a tempdir with `start` (the global directory, a git project), `other` (a second git
---project), `loose` (no markers at all) and a loose file inside `start`. `_G.rt` holds the paths.
local function fixture()
	n.exec_lua(function()
		local base = vim.fn.resolve(vim.fn.tempname())
		local function write(path)
			vim.fn.mkdir(vim.fn.fnamemodify(path, ":h"), "p")
			vim.fn.writefile({ "x" }, path)
		end
		write(base .. "/start/a.txt")
		write(base .. "/start/sub/inner.txt")
		write(base .. "/other/b.txt")
		write(base .. "/loose/c.txt")
		vim.fn.mkdir(base .. "/start/.git", "p")
		vim.fn.mkdir(base .. "/other/.git", "p")
		vim.cmd.cd(base .. "/start")
		_G.rt = { base = base }
	end)
end

t.describe("Util.root cache invalidation", function()
	t.before_each(function()
		h.clear()
		fixture()
	end)

	t.it("setup registers the cache clearing autocmds", function()
		t.eq(
			true,
			n.exec_lua(function()
				Util.root.setup()
				return #vim.api.nvim_get_autocmds({ group = "BeastVim-root_cache" }) > 0
			end)
		)
	end)

	t.it("clears a cached root on BufEnter", function()
		t.eq(
			true,
			n.exec_lua(function()
				Util.root.setup()
				vim.cmd.edit(_G.rt.base .. "/start/a.txt")
				Util.root.cache[vim.api.nvim_get_current_buf()] = "/stale"
				vim.api.nvim_exec_autocmds("BufEnter", { buffer = 0 })
				return Util.root.cache[vim.api.nvim_get_current_buf()] == nil
			end)
		)
	end)
end)

t.describe("Util.root file detector", function()
	t.before_each(function()
		h.clear()
		fixture()
	end)

	t.it("keeps the starting directory for a marker-less file inside it", function()
		t.eq(
			true,
			n.exec_lua(function()
				vim.fn.delete(_G.rt.base .. "/start/.git", "rf")
				vim.cmd.edit(_G.rt.base .. "/start/sub/inner.txt")
				return Util.root.get({ normalize = true }) == _G.rt.base .. "/start"
			end)
		)
	end)

	t.it("gives a marker-less file outside the starting directory its own folder", function()
		t.eq(
			true,
			n.exec_lua(function()
				vim.cmd.edit(_G.rt.base .. "/loose/c.txt")
				return Util.root.get({ normalize = true }) == _G.rt.base .. "/loose"
			end)
		)
	end)

	t.it("still prefers a git project outside the starting directory", function()
		t.eq(
			true,
			n.exec_lua(function()
				vim.cmd.edit(_G.rt.base .. "/other/b.txt")
				return Util.root.get({ normalize = true }) == _G.rt.base .. "/other"
			end)
		)
	end)

	t.it("resolves a file that does not exist yet through its folder", function()
		t.eq(
			true,
			n.exec_lua(function()
				vim.cmd.edit(_G.rt.base .. "/loose/new.txt")
				return Util.root.get({ normalize = true }) == _G.rt.base .. "/loose"
			end)
		)
	end)

	t.it("ignores non-file buffers", function()
		t.eq(
			true,
			n.exec_lua(function()
				vim.cmd.edit(_G.rt.base .. "/loose/c.txt")
				vim.bo.buftype = "nofile"
				return #Util.root.detectors.file(vim.api.nvim_get_current_buf()) == 0
			end)
		)
	end)
end)
