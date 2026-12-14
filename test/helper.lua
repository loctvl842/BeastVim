-- Shared setup for BeastVim specs, see docs/development/testing.md.
--
--   local h = require('test.helper')
--   local n = h.n
--   before_each(h.clear)
--
-- Every spec runs its lib code in a child Nvim started by `h.clear()`, so
-- nothing leaks between tests and the lib is loaded the way it is in the
-- editor: from the repo's runtimepath, with the real `Util`/`Theme`/`Git`/`View`
-- globals that `beast.setup` publishes, and a no-op stub for `Log` (see below).
local n = require("test.functional.testnvim")()

local M = { n = n }

---Start a fresh child Nvim with the repo on its runtimepath.
---@param opts? { globals?: boolean, env?: table<string, string> } `globals = false` skips publishing `Util`, `Theme`, `Git`, `View` and the `Log` stub; `env` is added to the child's environment.
function M.clear(opts)
	-- The harness forwards only a fixed list of variables once `env` is given; LUA_PATH is what
	-- lets the child load the harness modules.
	n.clear({ env = opts and opts.env and vim.tbl_extend("keep", opts.env, { LUA_PATH = os.getenv("LUA_PATH") }) })
	n.exec_lua(function(globals)
		vim.opt.runtimepath:prepend(vim.fn.getcwd())
		-- writefile() syncs every file to disk by default (about 4 ms each on macOS): fixtures do not need it.
		vim.o.fsync = false
		if globals then
			-- `beast.setup` publishes `Log` before anything else, and libs call `Log.get` at the top
			-- of their file, so the global must exist. It is a stub: specs of other libs must not
			-- depend on the real Log or write a log file. The log's own specs load the real one
			-- (test/log/helpers/log.lua).
			local function noop() end
			local logger = { trace = noop, debug = noop, info = noop, warn = noop, error = noop }
			_G.Log = {
				get = function()
					return logger
				end,
				enabled = function()
					return false
				end,
				set_level = function()
					return true
				end,
				names = function()
					return {}
				end,
				is_disabled = function()
					return true
				end,
			}
			_G.Util = require("beast.util")
			_G.Theme = Util.mod("beast.theme")
			_G.Git = Util.mod("beast.libs.git")
			_G.View = Util.mod("beast.libs.view")
		end
	end, not (opts and opts.globals == false))
end

return M
