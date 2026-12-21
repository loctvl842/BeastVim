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

t.describe("Util.root per-buffer directory", function()
	t.before_each(function()
		h.clear()
		fixture()
		n.exec_lua(function()
			Util.root.setup()
			---Open `rel` in the current window and return its buffer.
			function _G.rt.open(rel)
				vim.cmd.edit(vim.fn.fnameescape(_G.rt.base .. "/" .. rel))
				return vim.api.nvim_get_current_buf()
			end
			---Buffer-local directory of `buf`, or nil when it has none.
			function _G.rt.bcd_of(buf)
				return vim.fn.haslocaldir(-1, -1, buf) == 1 and vim.fn.getcwd(-1, -1, buf) or nil
			end
		end)
	end)

	t.it("gives each file buffer its project as its directory", function()
		t.eq(
			{ true, true, true },
			n.exec_lua(function()
				local a = _G.rt.open("start/a.txt")
				local b = _G.rt.open("other/b.txt")
				local c = _G.rt.open("loose/c.txt")
				return {
					_G.rt.bcd_of(a) == _G.rt.base .. "/start",
					_G.rt.bcd_of(b) == _G.rt.base .. "/other",
					_G.rt.bcd_of(c) == _G.rt.base .. "/loose",
				}
			end)
		)
	end)

	t.it("follows the current buffer and switches back", function()
		t.eq(
			{ "other", "start" },
			n.exec_lua(function()
				local a = _G.rt.open("start/a.txt")
				_G.rt.open("other/b.txt")
				local first = vim.fn.fnamemodify(vim.fn.getcwd(), ":t")
				vim.cmd.buffer(a)
				return { first, vim.fn.fnamemodify(vim.fn.getcwd(), ":t") }
			end)
		)
	end)

	t.it("gives a file that does not exist yet the project of its folder", function()
		t.eq(
			true,
			n.exec_lua(function()
				vim.cmd.edit(vim.fn.fnameescape(_G.rt.base .. "/other/new.txt"))
				return _G.rt.bcd_of(vim.api.nvim_get_current_buf()) == _G.rt.base .. "/other"
			end)
		)
	end)

	t.it("leaves terminal, help and nofile buffers without a directory", function()
		t.eq(
			{ nil, nil, nil },
			n.exec_lua(function()
				_G.rt.open("other/b.txt")
				vim.cmd.terminal()
				local term = vim.api.nvim_get_current_buf()
				vim.cmd.help("help")
				local help = vim.api.nvim_get_current_buf()
				vim.cmd.enew()
				vim.bo.buftype = "nofile"
				local scratch = vim.api.nvim_get_current_buf()
				return { _G.rt.bcd_of(term), _G.rt.bcd_of(help), _G.rt.bcd_of(scratch) }
			end)
		)
	end)

	t.it("does not fire DirChanged again for a buffer that already has its directory", function()
		t.eq(
			0,
			n.exec_lua(function()
				local b = _G.rt.open("other/b.txt")
				local fired = 0
				vim.api.nvim_create_autocmd("DirChanged", {
					callback = function()
						fired = fired + 1
					end,
				})
				Util.root.bcd(b)
				return fired
			end)
		)
	end)

	t.it("gives two windows the directory of their own file", function()
		t.eq(
			{ "other", "start" },
			n.exec_lua(function()
				_G.rt.open("start/a.txt")
				vim.cmd.vsplit() -- the new window opens on the left
				_G.rt.open("other/b.txt")
				local left = vim.fn.fnamemodify(vim.fn.getcwd(), ":t")
				vim.cmd.wincmd("l")
				return { left, vim.fn.fnamemodify(vim.fn.getcwd(), ":t") }
			end)
		)
	end)

	t.it("re-sets the directory when the root changes on LspAttach", function()
		t.eq(
			{ "sub", "loose" },
			n.exec_lua(function()
				vim.fn.mkdir(_G.rt.base .. "/loose/sub", "p")
				vim.fn.writefile({ "x" }, _G.rt.base .. "/loose/sub/d.txt")
				local b = _G.rt.open("loose/sub/d.txt")
				local before = vim.fn.fnamemodify(_G.rt.bcd_of(b), ":t")
				-- A marker appears above the file after it was opened: the next attach moves the root up.
				vim.fn.mkdir(_G.rt.base .. "/loose/.git", "p")
				vim.api.nvim_exec_autocmds("LspAttach", { buffer = b, data = { client_id = 1 } })
				return { before, vim.fn.fnamemodify(_G.rt.bcd_of(b), ":t") }
			end)
		)
	end)
end)
