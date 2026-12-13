---@class Beast.Log.Spam
---@field burst? integer entries kept per window for one call site; 0 turns spam control off
---@field window_ms? integer window length in milliseconds

---@class Beast.Log.Config
---@field level? string|integer default level for every lib: trace, debug, info, warn, error or off
---@field levels? table<string, string|integer> per-lib level override, keyed by lib name
---@field rotate? boolean rotate, prune and compress archives after startup
---@field rotate_size? integer rotate beast.log at startup when it is bigger than this many bytes
---@field keep_days? integer delete archives older than this many days
---@field keep_max? integer never keep more archives than this
---@field compress? boolean gzip archives
---@field max_entry? integer longest entry kept whole in bytes; a longer one is cut with a marker
---@field spam? Beast.Log.Spam

---@class Beast.Log.Env
---@field default? integer level from `*`
---@field levels table<string, integer> per-lib levels
---@field invalid string[] entries that could not be parsed

local LEVELS = {
	trace = vim.log.levels.TRACE,
	debug = vim.log.levels.DEBUG,
	info = vim.log.levels.INFO,
	warn = vim.log.levels.WARN,
	error = vim.log.levels.ERROR,
	off = vim.log.levels.OFF,
}

---@type Beast.Log.Config
local defaults = {
	level = "info",
	levels = {},
	rotate = true,
	rotate_size = 5 * 1024 * 1024,
	keep_days = 7,
	keep_max = 7,
	compress = true,
	max_entry = 256 * 1024,
	spam = { burst = 5, window_ms = 1000 },
}

---Where beast.log lives. `vim.log.new({ name = "beast" })` derives the same path.
---@return { dir: string, path: string, root: string }
local function derived()
	local dir = vim.fn.stdpath("log")
	return { dir = dir, path = vim.fs.joinpath(dir, "beast.log"), root = vim.fn.stdpath("config") .. "/" }
end

local cfg = vim.tbl_extend("error", vim.deepcopy(defaults), derived()) ---@type table
local env = { levels = {}, invalid = {} } ---@type Beast.Log.Env

local methods = {}

---@param name string|integer|nil
---@return integer?
function methods.to_level(name)
	if type(name) == "number" then
		return name % 1 == 0 and name >= LEVELS.trace and name <= LEVELS.off and name or nil
	end
	return type(name) == "string" and LEVELS[name:lower()] or nil
end

---Parse `BEAST_LOG`, e.g. `finder=debug,*=info`.
---@param str string?
---@return Beast.Log.Env
function methods.parse_env(str)
	local parsed = { levels = {}, invalid = {} } ---@type Beast.Log.Env
	for entry in vim.gsplit(str or "", ",", { plain = true, trimempty = true }) do
		local name, level = entry:match("^%s*([^=%s]+)%s*=%s*(%S+)%s*$")
		local value = methods.to_level(level)
		if not name or not value then
			table.insert(parsed.invalid, vim.trim(entry))
		elseif name == "*" then
			parsed.default = value
		else
			parsed.levels[name] = value
		end
	end
	return parsed
end

---Level for a lib before any runtime override: `BEAST_LOG` for the lib, `BEAST_LOG` `*`, then the
---settings (`levels[name]`, `level`). `BEAST_LOG` always beats the settings, so `BEAST_LOG=*=off`
---silences everything (benches); within each, the lib beats `*`.
---@param name string
---@return integer
function methods.level_for(name)
	return env.levels[name] or env.default or methods.to_level(cfg.levels[name]) or methods.to_level(cfg.level) or LEVELS.info
end

---@return Beast.Log.Env
function methods.env()
	return env
end

---@param opts? Beast.Log.Config
function methods.setup(opts)
	cfg = vim.tbl_deep_extend("force", vim.deepcopy(defaults), opts or {}, derived())
	env = methods.parse_env(vim.env.BEAST_LOG)
end

local M = setmetatable({}, {
	__index = function(_, key)
		if methods[key] ~= nil then
			return methods[key]
		end
		return cfg[key]
	end,

	__newindex = function(_, key, _)
		error(string.format("beast.log.config is read-only; cannot assign '%s' directly. Use setup() instead.", tostring(key)), 2)
	end,
})

return M
