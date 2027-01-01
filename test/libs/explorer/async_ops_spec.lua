local h = require("test.helper")
local t = require("test.testutil")
local n = h.n
local fixture = require("test.libs.explorer.fixture")
local open = fixture.open

---Child-side setup, with the confirm prompt answered "yes" (before any action module loads it).
local function setup(opts)
	fixture.setup(opts)
	n.exec_lua(function()
		-- An in-memory OS clipboard: CI has no provider, and tests must not touch the real one.
		local store = {}
		vim.g.clipboard = {
			name = "beast-test-memory",
			copy = {
				["+"] = function(lines, regtype)
					store.v = { lines, regtype }
				end,
			},
			paste = {
				["+"] = function()
					return store.v or { {}, "v" }
				end,
			},
		}
		package.loaded["beast.libs.confirm"] = setmetatable({ set_opts = function() end }, {
			__call = function()
				return 1
			end,
		})
	end)
end

t.describe("explorer async operations", function()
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

	---Start an op whose work runs `cmd` and records its result in `_G.res`.
	local function start_sleep(seconds)
		return n.exec_lua(function(s)
			_G.res = nil
			return require("beast.libs.explorer.ops").start({
				name = "test",
				label = 'Sleeping "x"',
				done = 'Slept "x"',
				fail = "Failed",
				cancelled = "Cancelled",
				work = function()
					local r = require("beast.libs.explorer.ops").system({ "sleep", tostring(s) })
					return r.code == 0, r.code ~= 0 and "exit " .. r.code or nil
				end,
				on_done = function(res)
					_G.res = res
				end,
			})
		end, seconds)
	end

	local function wait_done()
		n.exec_lua(function()
			vim.wait(5000, function()
				return _G.res ~= nil
			end, 10)
		end)
	end

	t.describe("runner", function()
		t.it("runs on_done once with ok, and shows no toast for a quick operation", function()
			setup()
			open()
			start_sleep(0)
			wait_done()
			t.eq(true, n.exec_lua("return _G.res.ok"))
			t.eq(0, n.exec_lua("return #_G.toasts"))
			t.eq(true, n.exec_lua("return _G.fx.state.op == nil"))
		end)

		t.it("keeps the editor responsive while a slow operation runs and shows then clears a progress toast", function()
			setup()
			open()
			local ticks = n.exec_lua(function()
				local count = 0
				local timer = vim.uv.new_timer()
				timer:start(
					0,
					20,
					vim.schedule_wrap(function()
						count = count + 1
					end)
				)
				_G.res = nil
				require("beast.libs.explorer.ops").start({
					name = "test",
					label = 'Sleeping "x"',
					done = 'Slept "x"',
					fail = "Failed",
					cancelled = "Cancelled",
					work = function()
						local r = require("beast.libs.explorer.ops").system({ "sleep", "1" })
						return r.code == 0
					end,
					on_done = function(res)
						_G.res = res
					end,
				})
				vim.wait(5000, function()
					return _G.res ~= nil
				end, 10)
				timer:stop()
				timer:close()
				return count
			end)
			t.eq(true, ticks > 20)
			local msgs = n.exec_lua(function()
				return vim.tbl_map(function(x)
					return x.msg
				end, _G.toasts)
			end)
			t.eq(true, msgs[1]:find("Sleeping", 1, true) ~= nil)
			t.eq('Slept "x"', msgs[#msgs])
		end)

		t.it("refuses a second operation while one runs, without disturbing the first", function()
			setup()
			open()
			start_sleep(1)
			local second = start_sleep(0)
			t.eq(false, second)
			wait_done()
			t.eq(true, n.exec_lua("return _G.res.ok"))
			t.eq(
				true,
				n.exec_lua(function()
					return _G.toasts[1].msg:find("Another operation is running", 1, true) ~= nil
				end)
			)
		end)

		t.it("reports a failing process with its reason and logs it", function()
			setup()
			open()
			n.exec_lua(function()
				_G.res = nil
				require("beast.libs.explorer.ops").start({
					name = "test",
					label = 'Failing "x"',
					done = "",
					fail = "Failed",
					cancelled = "Cancelled",
					work = function()
						local r = require("beast.libs.explorer.ops").system({ "false" })
						return r.code == 0, "exit " .. r.code
					end,
					on_done = function(res)
						_G.res = res
					end,
				})
			end)
			wait_done()
			t.eq(false, n.exec_lua("return _G.res.ok"))
			t.eq("exit 1", n.exec_lua("return _G.res.err"))
			t.eq(1, n.exec_lua("return #_G.fx.logged('operation failed', 'error')"))
			t.eq(vim.log.levels.ERROR, n.exec_lua("return _G.toasts[#_G.toasts].level"))
		end)

		t.it("cancel stops the process and still runs on_done once, as cancelled", function()
			setup()
			open()
			start_sleep(30)
			local cancelled = n.exec_lua(function()
				vim.wait(100)
				return require("beast.libs.explorer.ops").cancel()
			end)
			t.eq(true, cancelled)
			wait_done()
			t.eq(true, n.exec_lua("return _G.res.cancelled"))
			t.eq(true, n.exec_lua("return _G.fx.state.op == nil"))
			t.eq(1, n.exec_lua("return #_G.fx.logged('operation cancelled', 'info')"))
			-- only the child's own: other programs on the machine sleep too
			t.eq("0", vim.trim(vim.fn.system("pgrep -P " .. n.fn.getpid() .. " sleep | wc -l")))
		end)

		t.it("cancel with nothing running does nothing", function()
			setup()
			open()
			t.eq(false, n.exec_lua("return require('beast.libs.explorer.ops').cancel()"))
		end)

		t.it("stop closes the task without any toast", function()
			setup()
			open()
			start_sleep(30)
			n.exec_lua(function()
				vim.wait(100)
				require("beast.libs.explorer.ops").stop()
				vim.wait(500)
			end)
			t.eq(0, n.exec_lua("return #_G.toasts"))
		end)
	end)

	---Put the explorer cursor on the row of `name`.
	local function select_row(name)
		n.exec_lua(function(nm)
			local st = _G.fx.state
			local lines = vim.api.nvim_buf_get_lines(st.view.buf, 0, -1, false)
			for i, l in ipairs(lines) do
				if l:find(nm, 1, true) then
					vim.api.nvim_set_current_win(st.view.win)
					vim.api.nvim_win_set_cursor(st.view.win, { i, 0 })
					return
				end
			end
			error("row not found: " .. nm)
		end, name)
	end

	local function wait_idle()
		n.exec_lua(function()
			vim.wait(5000, function()
				return _G.fx.state.op == nil
			end, 10)
			vim.wait(100)
		end)
	end

	local function exists(rel)
		return n.exec_lua(function(p)
			return vim.uv.fs_lstat(_G.fx.root .. "/" .. p) ~= nil
		end, rel)
	end

	t.describe("delete", function()
		t.it("removes a folder, refreshes the tree and the git markers", function()
			setup({ git = true })
			open()
			select_row("src")
			n.exec_lua("require('beast.libs.explorer.actions.delete').run()")
			wait_idle()
			t.eq(false, exists("src"))
			t.eq(true, exists("c.lua"))
			t.eq(
				true,
				n.exec_lua(function()
					return not table.concat(vim.api.nvim_buf_get_lines(_G.fx.state.view.buf, 0, -1, false), "\n"):find("src", 1, true)
				end)
			)
			t.eq(0, #n.exec_lua("return _G.fx.logged('operation failed')"))
		end)

		t.it("closes the buffer of a deleted file only after the deletion, and the window shows another buffer", function()
			setup()
			open()
			local kept = n.exec_lua(function()
				_G.fx.in_main_window(function()
					vim.cmd("edit " .. vim.fn.fnameescape(_G.fx.root .. "/c.lua"))
					vim.cmd("edit " .. vim.fn.fnameescape(_G.fx.root .. "/src/a.lua"))
				end)
				return vim.fn.bufnr(_G.fx.root .. "/src/a.lua")
			end)
			select_row("src")
			n.exec_lua("require('beast.libs.explorer.actions.delete').run()")
			wait_idle()
			t.eq(false, exists("src"))
			t.eq(false, n.exec_lua("return vim.api.nvim_buf_is_valid(...)", kept))
		end)

		t.it("removes a symlink without following it", function()
			setup()
			n.exec_lua(function()
				vim.uv.fs_symlink(_G.fx.base .. "/proj-old", _G.fx.root .. "/link")
			end)
			open()
			select_row("link")
			n.exec_lua("require('beast.libs.explorer.actions.delete').run()")
			wait_idle()
			t.eq(false, exists("link"))
			t.eq(true, n.exec_lua("return vim.uv.fs_stat(_G.fx.base .. '/proj-old/d.lua') ~= nil"))
		end)

		t.it("does nothing and does not prompt while another operation runs", function()
			setup()
			open()
			start_sleep(2)
			select_row("src")
			n.exec_lua("require('beast.libs.explorer.actions.delete').run()")
			t.eq(true, exists("src"))
			t.eq(
				true,
				n.exec_lua(function()
					return _G.toasts[#_G.toasts].msg:find("Another operation", 1, true) ~= nil
				end)
			)
			wait_done()
		end)

		t.it("reports a node that cannot be removed and still removes the others", function()
			if vim.uv.getuid() == 0 then
				return
			end
			setup()
			open()
			n.exec_lua(function()
				local nodes = _G.fx.state.tree.nodes
				_G.protected = _G.fx.root .. "/src"
				vim.fn.setfperm(_G.protected, "r-xr-xr-x")
				_G.done = false
				require("beast.libs.explorer.actions._remove").run({
					nodes[_G.fx.root .. "/src/a.lua"] or { path = _G.fx.root .. "/src/a.lua", name = "a.lua", parent = _G.protected },
					{ path = _G.fx.root .. "/c.lua", name = "c.lua", parent = _G.fx.root },
				}, {
					name = "delete",
					gerund = "Deleting",
					past = "Deleted",
					noun = "Delete",
					remove = function(path)
						local r = require("beast.libs.explorer.ops").system({ "rm", "-rf", "--", path })
						return r.code == 0, vim.trim(r.stderr or "")
					end,
				})
			end)
			wait_idle()
			n.exec_lua("vim.fn.setfperm(_G.protected, 'rwxr-xr-x')")
			t.eq(true, exists("src/a.lua"))
			t.eq(false, exists("c.lua"))
			t.eq(
				true,
				n.exec_lua(function()
					return _G.toasts[#_G.toasts].msg:find("Delete failed", 1, true) ~= nil
				end)
			)
		end)
	end)

	t.describe("trash", function()
		---A `trash` executable on PATH that moves into a folder, standing in for the system trash.
		local function fake_trash(ok)
			n.exec_lua(function(good)
				local bin = _G.fx.base .. "/bin"
				vim.fn.mkdir(bin, "p")
				vim.fn.mkdir(_G.fx.base .. "/trash", "p")
				local script = good and 'mv "$1" "' .. _G.fx.base .. '/trash/"' or "echo nope >&2; exit 3"
				vim.fn.writefile({ "#!/bin/sh", script }, bin .. "/trash")
				vim.fn.setfperm(bin .. "/trash", "rwxr-xr-x")
				vim.env.PATH = bin .. ":" .. vim.env.PATH
			end, ok)
		end

		t.it("moves a folder to the trash and refreshes the tree", function()
			setup()
			fake_trash(true)
			open()
			select_row("src")
			n.exec_lua("require('beast.libs.explorer.actions.trash').run()")
			wait_idle()
			t.eq(false, exists("src"))
			t.eq(true, n.exec_lua("return vim.uv.fs_stat(_G.fx.base .. '/trash/src') ~= nil"))
		end)

		t.it("reports the failing command and keeps the folder", function()
			setup()
			fake_trash(false)
			open()
			select_row("src")
			n.exec_lua("require('beast.libs.explorer.actions.trash').run()")
			wait_idle()
			t.eq(true, exists("src"))
			t.eq(
				true,
				n.exec_lua(function()
					local m = _G.toasts[#_G.toasts].msg
					return m:find("Trash failed", 1, true) ~= nil and m:find("nope", 1, true) ~= nil
				end)
			)
		end)
	end)

	t.describe("paste", function()
		---Mark `rel` (a path under the project) on the clipboard.
		local function mark(rel, mode)
			n.exec_lua(function(r, m)
				require("beast.libs.explorer.clipboard").write({ _G.fx.root .. "/" .. r }, m)
			end, rel, mode)
		end

		local function clip_paths()
			return n.exec_lua(function()
				local c = require("beast.libs.explorer.clipboard").read()
				return c and c.paths or {}
			end)
		end

		local function paste_into(row)
			select_row(row)
			n.exec_lua("require('beast.libs.explorer.actions.paste_from_clipboard').run()")
		end

		t.it("copies a file into a folder, keeps the original, clears the clipboard", function()
			setup()
			open()
			mark("c.lua", "copy")
			paste_into("src")
			wait_idle()
			t.eq(true, exists("src/c.lua"))
			t.eq(true, exists("c.lua"))
			t.eq({}, clip_paths())
		end)

		t.it("moves a file into a folder", function()
			setup()
			open()
			mark("c.lua", "cut")
			paste_into("src")
			wait_idle()
			t.eq(true, exists("src/c.lua"))
			t.eq(false, exists("c.lua"))
			t.eq({}, clip_paths())
		end)

		t.it("moves across devices by copying then removing the original", function()
			setup()
			open()
			n.exec_lua(function()
				vim.uv.fs_rename = function()
					return nil, "EXDEV"
				end
			end)
			mark("c.lua", "cut")
			paste_into("src")
			wait_idle()
			t.eq(true, exists("src/c.lua"))
			t.eq(false, exists("c.lua"))
		end)

		t.it("reports a failed copy and keeps the file marked for a retry", function()
			if vim.uv.getuid() == 0 then
				return
			end
			setup()
			open()
			n.exec_lua(function()
				vim.fn.setfperm(_G.fx.root .. "/src", "r-xr-xr-x")
			end)
			mark("c.lua", "copy")
			paste_into("src")
			wait_idle()
			n.exec_lua(function()
				vim.fn.setfperm(_G.fx.root .. "/src", "rwxr-xr-x")
			end)
			t.eq(false, exists("src/c.lua"))
			t.eq({ n.exec_lua("return _G.fx.root") .. "/c.lua" }, clip_paths())
			t.eq(
				true,
				n.exec_lua(function()
					return _G.toasts[#_G.toasts].msg:find("Copy failed", 1, true) ~= nil
				end)
			)
		end)

		t.it("cancel stops a running copy, keeps the clipboard and shows the real tree", function()
			setup()
			open()
			n.exec_lua(function()
				local system = vim.system
				vim.system = function(cmd, ...)
					if cmd[1] == "cp" then
						cmd = { "sleep", "30" }
					end
					return system(cmd, ...)
				end
			end)
			mark("c.lua", "copy")
			paste_into("src")
			n.exec_lua(function()
				vim.wait(100)
				require("beast.libs.explorer.ops").cancel()
			end)
			wait_idle()
			t.eq({ n.exec_lua("return _G.fx.root") .. "/c.lua" }, clip_paths())
			t.eq(
				true,
				n.exec_lua(function()
					return _G.toasts[#_G.toasts].msg:find("cancelled", 1, true) ~= nil
				end)
			)
		end)

		t.it("keeps a failed file marked when a later item of the same paste is cancelled", function()
			if vim.uv.getuid() == 0 then
				return
			end
			setup()
			open()
			n.exec_lua(function()
				local clipboard = require("beast.libs.explorer.clipboard")
				-- the first item does not exist (cp fails), the second hangs until cancelled
				clipboard.write({ _G.fx.root .. "/missing.lua", _G.fx.root .. "/c.lua" }, "copy")
				local system = vim.system
				vim.system = function(cmd, ...)
					if cmd[1] == "cp" and cmd[#cmd - 1]:find("c.lua", 1, true) then
						cmd = { "sleep", "30" }
					end
					return system(cmd, ...)
				end
			end)
			paste_into("src")
			n.exec_lua(function()
				vim.wait(3000, function()
					return _G.fx.state.op ~= nil and _G.fx.state.op.label:find("c.lua", 1, true) ~= nil
				end, 10)
				require("beast.libs.explorer.ops").cancel()
			end)
			wait_idle()
			local root = n.exec_lua("return _G.fx.root")
			t.eq({ root .. "/missing.lua", root .. "/c.lua" }, clip_paths())
		end)

		t.it("does not start while another operation runs", function()
			setup()
			open()
			mark("c.lua", "copy")
			start_sleep(2)
			paste_into("src")
			t.eq(false, exists("src/c.lua"))
			t.eq(
				true,
				n.exec_lua(function()
					return _G.toasts[#_G.toasts].msg:find("Another operation", 1, true) ~= nil
				end)
			)
			wait_done()
		end)
	end)

	t.describe("cancel key", function()
		t.it("the search-exit key cancels a running operation first", function()
			setup()
			open()
			start_sleep(30)
			n.exec_lua(function()
				vim.wait(100)
				require("beast.libs.explorer.actions.search_exit").run()
			end)
			wait_done()
			t.eq(true, n.exec_lua("return _G.res.cancelled"))
		end)

		t.it("with nothing running it does not error", function()
			setup()
			open()
			n.exec_lua("require('beast.libs.explorer.actions.search_exit').run()")
			t.eq(0, #n.exec_lua("return _G.fx.logged('operation cancelled')"))
		end)
	end)
end)
