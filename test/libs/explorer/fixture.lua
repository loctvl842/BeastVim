local h = require("test.helper")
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
		-- Callable like Toast, and returns a record so `Toast.update` / `Toast.dismiss_id` have a handle.
		_G.Toast = setmetatable({ update = function() end, dismiss_id = function() end }, {
			__call = function(_, msg, level, topts)
				_G.toasts[#_G.toasts + 1] = { msg = msg, level = level, opts = topts }
				return { id = #_G.toasts }
			end,
		})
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

return { setup = setup, open = open }
