local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

---Child-side setup. `_G.Log.get` is replaced by a recorder BEFORE any explorer module loads (each
---module takes its logger at the top of its file), and `_G.Toast` by a recorder too.
---`_G.logs` is a list of `{ level, msg, ctx }`, `_G.toasts` a list of `{ msg, level, opts }`.
---`opts.git`: run `git init` in the project; `opts.fake_git`: an empty `.git` dir, so git fails.
local function setup(opts)
	opts = opts or {}
	n.exec_lua(function(o)
		_G.logs, _G.toasts = {}, {}
		local function rec(level)
			return function(msg, ctx)
				_G.logs[#_G.logs + 1] = { level = level, msg = msg, ctx = ctx }
			end
		end
		local logger = { trace = rec("trace"), debug = rec("debug"), info = rec("info"), warn = rec("warn"), error = rec("error") }
		_G.Log.get = function()
			return logger
		end
		_G.Toast = function(msg, level, topts)
			_G.toasts[#_G.toasts + 1] = { msg = msg, level = level, opts = topts }
		end
		_G.Icon = require("beast.icon")

		local base = vim.fn.resolve(vim.fn.tempname())
		local function write(path)
			vim.fn.mkdir(vim.fn.fnamemodify(path, ":h"), "p")
			vim.fn.writefile({ "x" }, path)
		end
		write(base .. "/proj/src/a.lua")
		write(base .. "/proj/c.lua")
		write(base .. "/proj-old/d.lua")
		vim.fn.mkdir(base .. "/proj-old/.git", "p")
		if o.git then
			vim.fn.system({ "git", "-C", base .. "/proj", "init", "-q" })
		elseif o.fake_git then
			vim.fn.mkdir(base .. "/proj/.git", "p")
		end

		local state = require("beast.libs.explorer.state")
		_G.fx = {
			base = base,
			root = base .. "/proj",
			write = write,
			state = state,
			explorer = require("beast.libs.explorer"),
		}
		---Entries logged with this message (optionally only this level).
		function _G.fx.logged(msg, level)
			local out = {}
			for _, e in ipairs(_G.logs) do
				if e.msg == msg and (not level or e.level == level) then
					out[#out + 1] = e
				end
			end
			return out
		end
		function _G.fx.in_main_window(fn)
			for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
				if w ~= state.view.win and (vim.api.nvim_win_get_config(w).relative or "") == "" then
					vim.api.nvim_set_current_win(w)
					return fn()
				end
			end
			vim.cmd("rightbelow vsplit")
			return fn()
		end
		_G.fx.explorer.setup({})
	end, opts)
end

---Open the explorer on the project root.
local function open()
	n.exec_lua(function()
		_G.fx.explorer.open(_G.fx.root)
	end)
end

t.describe("explorer logging", function()
	t.before_each(function()
		h.clear()
	end)

	t.after_each(function()
		n.exec_lua(function()
			if _G.fx then
				vim.fn.delete(_G.fx.base, "rf")
			end
		end)
	end)

	t.describe("lifecycle", function()
		t.it("logs opened once, and not again for a re-open on the same root", function()
			setup()
			open()
			local count = n.exec_lua(function()
				_G.fx.explorer.open(_G.fx.root)
				return #_G.fx.logged("opened", "info")
			end)
			t.eq(1, count)
		end)

		t.it("puts the root path in the opened line", function()
			setup()
			open()
			t.eq(
				n.exec_lua("return _G.fx.root"),
				n.exec_lua(function()
					return _G.fx.logged("opened")[1].ctx.path
				end)
			)
		end)

		t.it("logs closed", function()
			setup()
			open()
			local count = n.exec_lua(function()
				_G.fx.explorer.close()
				return #_G.fx.logged("closed", "info")
			end)
			t.eq(1, count)
		end)

		t.it("logs re-rooted with the path, the buffer and the reason when a file from another project is entered", function()
			setup()
			open()
			local entry = n.exec_lua(function()
				_G.fx.in_main_window(function()
					vim.cmd("edit " .. vim.fn.fnameescape(_G.fx.base .. "/proj-old/d.lua"))
				end)
				vim.wait(1000, function()
					return #_G.fx.logged("re-rooted") > 0
				end, 10)
				local e = _G.fx.logged("re-rooted", "info")[1]
				return { path = e.ctx.path, buf = e.ctx.buf, why = e.ctx.why, bufnr = vim.api.nvim_get_current_buf() }
			end)
			t.eq(n.exec_lua("return _G.fx.base") .. "/proj-old", entry.path)
			t.eq(entry.bufnr, entry.buf)
			t.eq("file outside root", entry.why)
		end)
	end)

	t.describe("failures", function()
		t.it("warns when git status fails, with the exit code", function()
			setup({ fake_git = true })
			open()
			local entry = n.exec_lua(function()
				vim.wait(3000, function()
					return #_G.fx.logged("git status failed") > 0
				end, 10)
				local e = _G.fx.logged("git status failed", "warn")[1]
				return e and { code = e.ctx.code, path = e.ctx.path }
			end)
			t.eq(true, entry ~= nil)
			t.eq(128, entry.code)
		end)

		t.it("does not warn for a refresh that was killed by a newer one", function()
			setup({ git = true })
			open()
			local count = n.exec_lua(function()
				local git = require("beast.libs.explorer.git")
				for _ = 1, 5 do
					git.refresh()
				end
				vim.wait(1500, function()
					return #_G.fx.logged("git refresh done") > 0
				end, 10)
				vim.wait(200)
				return #_G.fx.logged("git status failed")
			end)
			t.eq(0, count)
		end)

		t.it("logs git refresh start and done for a normal refresh", function()
			setup({ git = true })
			open()
			local r = n.exec_lua(function()
				vim.wait(3000, function()
					return #_G.fx.logged("git refresh done") > 0
				end, 10)
				local d = _G.fx.logged("git refresh done", "info")[1]
				return { start = #_G.fx.logged("git refresh start", "info") > 0, ms = d and type(d.ctx.ms) }
			end)
			t.eq(true, r.start)
			t.eq("number", r.ms)
		end)

		t.it("warns and stores nothing when a directory cannot be watched", function()
			setup()
			open()
			local r = n.exec_lua(function()
				local watch = require("beast.libs.explorer.watch")
				local path = _G.fx.base .. "/does/not/exist"
				watch.watch(path)
				local e = _G.fx.logged("watch failed", "warn")[1]
				return { stored = _G.fx.state.watchers[path] ~= nil, path = e and e.ctx.path }
			end)
			t.eq(false, r.stored)
			t.eq(true, r.path ~= nil)
		end)
	end)

	t.describe("hot paths", function()
		t.it("writes nothing to the log for cursor moves, scrolling and resizing", function()
			setup()
			open()
			local count = n.exec_lua(function()
				vim.wait(300) -- let the opening settle
				_G.logs = {}
				vim.api.nvim_set_current_win(_G.fx.state.view.win)
				vim.cmd("normal! jjjkk")
				vim.cmd("normal! \5\25") -- <C-e> <C-y>
				vim.api.nvim_exec_autocmds("WinScrolled", {})
				vim.api.nvim_win_set_config(_G.fx.state.view.win, { width = 30 })
				vim.api.nvim_exec_autocmds("VimResized", {})
				vim.wait(200)
				return #_G.logs
			end)
			t.eq(0, count)
		end)
	end)
end)

t.describe("explorer folder scans", function()
	t.before_each(function()
		h.clear()
		setup()
	end)

	t.after_each(function()
		n.exec_lua(function()
			if _G.fx then
				-- a spec may leave a folder without permissions
				vim.fn.system({ "chmod", "-R", "755", _G.fx.base })
				vim.fn.delete(_G.fx.base, "rf")
			end
		end)
	end)

	---Child-side helpers: a real tree on the project, and the names it lists.
	local function prepare()
		n.exec_lua(function()
			local Tree = require("beast.libs.explorer.tree")
			local fx = _G.fx
			fx.tree = Tree(fx.root)
			function fx.names()
				local out = {}
				for _, node in ipairs(fx.tree:flat({ show_hidden = true })) do
					out[#out + 1] = node.name
				end
				return out
			end
			function fx.rescan(path)
				fx.tree:refresh(path)
				fx.tree:expand(fx.tree.nodes[path])
			end
			function fx.lock(path)
				vim.fn.system({ "chmod", "000", path })
			end
			function fx.unlock(path)
				vim.fn.system({ "chmod", "755", path })
			end
		end)
	end

	---`chmod 000` does not stop root.
	local function is_root()
		return n.exec_lua("return vim.uv.getuid() == 0")
	end

	t.it("drops the old files and warns once when an expanded folder becomes unreadable", function()
		if is_root() then
			return
		end
		prepare()
		local r = n.exec_lua(function()
			local fx = _G.fx
			local sub = fx.root .. "/secret"
			fx.write(sub .. "/f.txt")
			fx.tree:open(sub)
			local before = vim.tbl_contains(fx.names(), "f.txt")
			_G.logs = {}
			fx.lock(sub)
			fx.rescan(sub)
			fx.rescan(sub) -- the folder's watcher and its parent's fire together
			local warn = fx.logged("cannot read folder", "warn")
			return {
				before = before,
				after = vim.tbl_contains(fx.names(), "f.txt"),
				folder = vim.tbl_contains(fx.names(), "secret"),
				warns = #warn,
				path = warn[1] and warn[1].ctx.path,
				err = warn[1] and warn[1].ctx.err,
				sub = sub,
			}
		end)
		t.eq(true, r.before)
		t.eq(false, r.after)
		t.eq(true, r.folder)
		t.eq(1, r.warns)
		t.eq(r.sub, r.path)
		t.eq(true, r.err:find("EACCES", 1, true) ~= nil)
	end)

	t.it("shows the files again once the folder is readable", function()
		if is_root() then
			return
		end
		prepare()
		local names = n.exec_lua(function()
			local fx = _G.fx
			local sub = fx.root .. "/secret"
			fx.write(sub .. "/f.txt")
			fx.tree:open(sub)
			fx.lock(sub)
			fx.rescan(sub)
			fx.unlock(sub)
			fx.rescan(sub)
			return fx.names()
		end)
		t.eq(true, vim.tbl_contains(names, "f.txt"))
	end)

	t.it("recovers through its parent's watcher, which is how the explorer sees chmod 755", function()
		if is_root() then
			return
		end
		prepare()
		local names = n.exec_lua(function()
			local fx = _G.fx
			local sub = fx.root .. "/secret"
			fx.write(sub .. "/f.txt")
			fx.tree:open(sub)
			fx.lock(sub)
			fx.rescan(sub)
			fx.unlock(sub)
			-- the parent's flush: refresh and expand the parent, then the next walk re-expands the child
			fx.tree:refresh(fx.root)
			fx.tree:expand(fx.tree.root)
			return fx.names()
		end)
		t.eq(true, vim.tbl_contains(names, "f.txt"))
	end)

	t.it("does not rescan or log again on every walk of an unreadable folder", function()
		if is_root() then
			return
		end
		prepare()
		local warns = n.exec_lua(function()
			local fx = _G.fx
			local sub = fx.root .. "/secret"
			fx.write(sub .. "/f.txt")
			fx.tree:open(sub)
			fx.lock(sub)
			fx.rescan(sub)
			for _ = 1, 3 do
				fx.tree:_touch() -- force a new flat list, and so a new walk
				fx.names()
			end
			return #fx.logged("cannot read folder", "warn")
		end)
		t.eq(1, warns)
	end)

	t.it("expands a folder that is already unreadable as empty, with one warning", function()
		if is_root() then
			return
		end
		prepare()
		local r = n.exec_lua(function()
			local fx = _G.fx
			local sub = fx.root .. "/locked"
			fx.write(sub .. "/f.txt")
			fx.lock(sub)
			fx.tree:open(sub)
			return { names = fx.names(), warns = #fx.logged("cannot read folder", "warn") }
		end)
		t.eq(true, vim.tbl_contains(r.names, "locked"))
		t.eq(false, vim.tbl_contains(r.names, "f.txt"))
		t.eq(1, r.warns)
	end)

	t.it("does not warn when a folder was deleted", function()
		prepare()
		local r = n.exec_lua(function()
			local fx = _G.fx
			local sub = fx.root .. "/gone"
			fx.write(sub .. "/f.txt")
			fx.tree:open(sub)
			_G.logs = {}
			vim.fn.delete(sub, "rf")
			fx.rescan(sub)
			local errors = 0
			for _, e in ipairs(_G.logs) do
				if e.level == "warn" or e.level == "error" then
					errors = errors + 1
				end
			end
			return { errors = errors, debug = #fx.logged("folder gone", "debug"), has_files = vim.tbl_contains(fx.names(), "f.txt") }
		end)
		t.eq(0, r.errors)
		t.eq(1, r.debug)
		t.eq(false, r.has_files)
	end)

	t.it("still adds, keeps and removes children when the folder is readable", function()
		prepare()
		local names = n.exec_lua(function()
			local fx = _G.fx
			local sub = fx.root .. "/stuff"
			fx.write(sub .. "/a.txt")
			fx.write(sub .. "/b.txt")
			fx.tree:open(sub)
			fx.write(sub .. "/c.txt")
			vim.fn.delete(sub .. "/a.txt")
			fx.rescan(sub)
			return fx.names()
		end)
		t.eq(false, vim.tbl_contains(names, "a.txt"))
		t.eq(true, vim.tbl_contains(names, "b.txt"))
		t.eq(true, vim.tbl_contains(names, "c.txt"))
	end)

	t.it("creates missing folders and the file when creating docs/guides/intro.md", function()
		local r = n.exec_lua(function()
			local fx = _G.fx
			local captured
			package.loaded["beast.libs.explorer.prompt"] = {
				inline = function(_, _, cb)
					captured = cb
				end,
			}
			fx.explorer.open(fx.root)
			local win = fx.state.view.win
			vim.api.nvim_set_current_win(win)
			for i, line in ipairs(vim.api.nvim_buf_get_lines(fx.state.view.buf, 0, -1, false)) do
				if line:find("src", 1, true) then
					vim.api.nvim_win_set_cursor(win, { i, 0 })
					break
				end
			end
			require("beast.libs.explorer.actions.create").run()
			vim.wait(500, function()
				return captured ~= nil
			end, 10)
			local run = captured("docs/guides/intro.md")
			run()
			return { file = vim.uv.fs_stat(fx.root .. "/src/docs/guides/intro.md") ~= nil }
		end)
		t.eq(true, r.file)
	end)
end)

t.describe("explorer messages", function()
	t.before_each(function()
		h.clear()
		setup()
	end)

	t.after_each(function()
		n.exec_lua(function()
			if _G.fx then
				vim.fn.system({ "chmod", "-R", "755", _G.fx.base })
				vim.fn.delete(_G.fx.base, "rf")
			end
		end)
	end)

	---Open the explorer with the cursor on the row that contains `name`, stub the inline prompt so its
	---callback is captured, and count any `vim.notify` call. Returns nothing; state lives in `_G.fx`.
	local function open_on(name)
		n.exec_lua(function(row_name)
			local fx = _G.fx
			fx.prompt_cb = nil
			local function capture(_, _, cb)
				fx.prompt_cb = cb
			end
			-- `inline` is used by create, `overlay` by rename (the callback is its second argument)
			package.loaded["beast.libs.explorer.prompt"] = {
				inline = capture,
				overlay = function(_, cb)
					fx.prompt_cb = cb
				end,
			}
			fx.notified = 0
			vim.notify = function()
				fx.notified = fx.notified + 1
			end
			fx.explorer.open(fx.root)
			local win = fx.state.view.win
			vim.api.nvim_set_current_win(win)
			for i, line in ipairs(vim.api.nvim_buf_get_lines(fx.state.view.buf, 0, -1, false)) do
				if line:find(row_name, 1, true) then
					vim.api.nvim_win_set_cursor(win, { i, 0 })
					return
				end
			end
			error("no row for " .. row_name)
		end, name)
	end

	---The last Toast as `{ msg, level, title }`.
	local function last_toast()
		return n.exec_lua(function()
			local x = _G.toasts[#_G.toasts]
			return x and { msg = x.msg, level = x.level, title = x.opts and x.opts.title }
		end)
	end

	local levels = { INFO = vim.log.levels.INFO, WARN = vim.log.levels.WARN, ERROR = vim.log.levels.ERROR }

	t.it("tells that an item already exists when creating over one, as a warning Toast", function()
		open_on("src")
		n.exec_lua(function()
			require("beast.libs.explorer.actions.create").run()
			vim.wait(500, function()
				return _G.fx.prompt_cb ~= nil
			end, 10)
			_G.fx.prompt_cb("a.lua")
		end)
		local toast = last_toast()
		t.eq("Already exists: a.lua", toast.msg)
		t.eq(levels.WARN, toast.level)
		t.eq("Explorer", toast.title)
		t.eq(0, n.exec_lua("return _G.fx.notified"))
	end)

	t.it("tells that an item already exists when renaming onto one, as a warning Toast", function()
		open_on("c.lua")
		n.exec_lua(function()
			require("beast.libs.explorer.actions.rename").run()
			vim.wait(500, function()
				return _G.fx.prompt_cb ~= nil
			end, 10)
			_G.fx.prompt_cb("src")
		end)
		local toast = last_toast()
		t.eq("Already exists: src", toast.msg)
		t.eq(levels.WARN, toast.level)
		t.eq("Explorer", toast.title)
	end)

	t.it("says the clipboard is empty, as an info Toast", function()
		open_on("c.lua")
		n.exec_lua(function()
			vim.fn.setreg("+", "")
			require("beast.libs.explorer.clipboard").clear()
			_G.fx.state.clipboard = nil
			require("beast.libs.explorer.actions.paste_from_clipboard").run()
		end)
		local toast = last_toast()
		t.eq("Clipboard is empty", toast.msg)
		t.eq(levels.INFO, toast.level)
		t.eq("Explorer", toast.title)
		t.eq(0, n.exec_lua("return _G.fx.notified"))
	end)

	t.it("logs an error and shows an error Toast when a file cannot be created", function()
		if n.exec_lua("return vim.uv.getuid() == 0") then
			return
		end
		open_on("src")
		local r = n.exec_lua(function()
			local fx = _G.fx
			vim.fn.system({ "chmod", "555", fx.root .. "/src" })
			require("beast.libs.explorer.actions.create").run()
			vim.wait(500, function()
				return fx.prompt_cb ~= nil
			end, 10)
			local run = fx.prompt_cb("new.lua")
			run()
			local e = fx.logged("create failed", "error")[1]
			return { logged = e ~= nil, path = e and e.ctx.path }
		end)
		t.eq(true, r.logged)
		t.eq(n.exec_lua("return _G.fx.root") .. "/src/new.lua", r.path)
		local toast = last_toast()
		t.eq("Failed to create: new.lua", toast.msg)
		t.eq(levels.ERROR, toast.level)
	end)

	t.it("leaves no vim.notify call in the explorer", function()
		local offenders = n.exec_lua(function()
			local out = {}
			local dir = vim.fn.getcwd() .. "/lua/beast/libs/explorer"
			for _, file in
				ipairs(vim.fs.find(function(name)
					return name:match("%.lua$") ~= nil
				end, { path = dir, type = "file", limit = math.huge }))
			do
				local text = table.concat(vim.fn.readfile(file), "\n")
				if text:find("vim.notify", 1, true) then
					out[#out + 1] = file
				end
			end
			return out
		end)
		t.eq({}, offenders)
	end)
end)
