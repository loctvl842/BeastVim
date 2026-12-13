-- Shared setup for BeastVim specs, see docs/development/testing.md.
--
--   local h = require('test.helper')
--   local n = h.n
--   before_each(h.clear)
--
-- Every spec runs its lib code in a child Nvim started by `h.clear()`, so
-- nothing leaks between tests and the lib is loaded the way it is in the
-- editor: from the repo's runtimepath, with the real `Util`/`Theme`/`Git`/`View`/`Log`
-- globals that `beast.setup` publishes.
local n = require("test.functional.testnvim")()

local M = { n = n }

---Start a fresh child Nvim with the repo on its runtimepath.
---@param opts? { globals?: boolean, env?: table<string, string> } `globals = false` skips publishing `Util`, `Theme`, `Git`, `View` and `Log`; `env` is added to the child's environment.
function M.clear(opts)
	-- The harness forwards only a fixed list of variables once `env` is given; LUA_PATH is what
	-- lets the child load the harness modules.
	n.clear({ env = opts and opts.env and vim.tbl_extend("keep", opts.env, { LUA_PATH = os.getenv("LUA_PATH") }) })
	n.exec_lua(function(globals, own_env)
		vim.opt.runtimepath:prepend(vim.fn.getcwd())
		if globals then
			-- `beast.setup` publishes Log before anything else: a lib that calls `Log.get` at the top of
			-- its file fails without it. A spec that sets its own `env` also sets its own state dir and
			-- runs `Log.setup` itself; any other gets a private state dir, so nothing reaches the real
			-- beast.log.
			if not own_env then
				vim.env.XDG_STATE_HOME = vim.fn.tempname()
			end
			_G.Log = require("beast.log")
			if not own_env then
				Log.setup({ rotate = false })
			end
			_G.Util = require("beast.util")
			_G.Theme = Util.mod("beast.theme")
			_G.Git = Util.mod("beast.libs.git")
			_G.View = Util.mod("beast.libs.view")
		end
	end, not (opts and opts.globals == false), (opts and opts.env) ~= nil)
end

return M
