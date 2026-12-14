-- Shared by the Log specs: a child Nvim with its own state dir, so beast.log is private to the test.
local h = require("test.helper")
local n = h.n

local M = {}

---Start a child Nvim, run `Log.setup(setup)` in it and return where beast.log lives.
---@param opts? { env?: table<string, string>, setup?: table, dir?: string, before?: fun() } `dir` is the state dir (default: a fresh temp dir); `before` runs in the child before `Log.setup`
---@return string path of beast.log
function M.start(opts)
	opts = opts or {}
	local state = opts.dir or vim.fn.tempname()
	-- Config, data and cache go to the temp dir too: specs write into stdpath("config").
	local home = vim.fs.dirname(state) .. "/" .. vim.fs.basename(state) .. "-home"
	local env = { XDG_STATE_HOME = state, XDG_CONFIG_HOME = home .. "/config", XDG_DATA_HOME = home .. "/data", XDG_CACHE_HOME = home .. "/cache" }
	h.clear({ env = vim.tbl_extend("force", env, opts.env or {}) })
	if opts.before then
		n.exec_lua(opts.before)
	end
	return n.exec_lua(function(setup)
		_G.Log = require("beast.log")
		require("beast.command").setup() -- beast.setup does this before Log.setup: Log registers `:Beast log`
		Log.setup(setup)
		return require("beast.log.config").path
	end, vim.tbl_extend("keep", opts.setup or {}, { rotate = false })) -- rotation only when a spec asks for it
end

---@param path string
---@return string[] lines
function M.lines(path)
	local f = io.open(path, "r")
	if not f then
		return {}
	end
	local lines = {}
	for line in f:lines() do
		lines[#lines + 1] = line
	end
	f:close()
	return lines
end

---Entries of a log file: the "[START]" markers vim.log writes and the session `start` line that
---`Log.setup` writes are dropped, and tab-continuation lines are joined to the entry they belong to.
---@param path string
---@param keep_start? boolean keep the `start` lines
---@return string[]
function M.entries(path, keep_start)
	local out = {}
	for _, line in ipairs(M.lines(path)) do
		if line:sub(1, 1) == "\t" and #out > 0 then
			out[#out] = out[#out] .. "\n" .. line
		elseif not line:match("^%[START%]") and (keep_start or not line:match(" I beast +%S+:%d+  start  cwd=")) then
			out[#out + 1] = line
		end
	end
	return out
end

return M
