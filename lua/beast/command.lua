-- The one user command: `:Beast <lib> <action> [args]`.
--
-- A lib registers its actions from its own `setup()`, so it has commands only once it is loaded:
--
--   Command.register("window", {
--     maximize = { run = M.maximize, desc = "Toggle maximize current window" },
--   })
--   Command.register("log", { default = { run = cmd.run, complete = cmd.complete } })
--
-- A named action gets the words after its name. `default` is used when the first word is not a
-- named action and gets every word, so it can parse free-form arguments and complete them itself.
-- Requires nothing at load: this module is set up before `Log` and `Toast` exist.

---@class Beast.Command.Action
---@field run fun(args: string[])
---@field desc? string
---@field complete? fun(args: string[], lead: string): string[] args: the finished words after the action; need not be filtered by `lead`

---@alias Beast.Command.Spec table<string, Beast.Command.Action> named actions, plus an optional `default`

local M = {}

---@type table<string, Beast.Command.Spec>
local registry = {}

---@param lib string
---@param spec Beast.Command.Spec
function M.register(lib, spec)
	registry[lib] = spec
end

---@param t table
---@return string[]
local function sorted_keys(t)
	local keys = vim.tbl_keys(t)
	table.sort(keys)
	return keys
end

---@param spec Beast.Command.Spec
---@return string[]
local function action_names(spec)
	return vim.tbl_filter(function(name)
		return name ~= "default"
	end, sorted_keys(spec))
end

---@param msg string
---@param names string[]
local function usage(msg, names)
	Toast(("%s\nTry: %s"):format(msg, table.concat(names, ", ")), vim.log.levels.WARN, { title = "Beast" })
end

---A lib that has not loaded yet has no commands. If it is a lazy lib, load it: its `setup()` registers them.
---@param lib string
local function load_lazy(lib)
	local state = require("beast.libs.packer.state")
	local mod = "beast.libs." .. lib
	if state.libs[mod] and not state.loaded_libs[mod] then
		state.load_lib(mod)
	end
end

---The named action `word` points at, if any.
---@param spec Beast.Command.Spec
---@param word? string
---@return Beast.Command.Action?
local function named(spec, word)
	return word and word ~= "default" and spec[word] or nil
end

---@param args string[]
function M.run(args)
	local lib = args[1]
	if not lib then
		return usage("Beast: needs a lib", sorted_keys(registry))
	end
	if not registry[lib] then
		load_lazy(lib)
	end
	local spec = registry[lib]
	if not spec then
		return usage(('Beast: unknown lib "%s"'):format(lib), sorted_keys(registry))
	end
	local rest = { unpack(args, 2) }
	local action = named(spec, rest[1])
	if action then
		return action.run({ unpack(rest, 2) })
	end
	if spec.default then
		return spec.default.run(rest)
	end
	if not rest[1] then
		return usage(("Beast %s: needs an action"):format(lib), action_names(spec))
	end
	usage(('Beast %s: unknown action "%s"'):format(lib, rest[1]), action_names(spec))
end

---@param done string[] finished words after `Beast`
---@param lead string the word being typed
---@return string[]
local function candidates(done, lead)
	if #done == 0 then
		return sorted_keys(registry)
	end
	local spec = registry[done[1]]
	if not spec then
		return {}
	end
	local rest = { unpack(done, 2) }
	local action = named(spec, rest[1])
	if action then
		return action.complete and action.complete({ unpack(rest, 2) }, lead) or {}
	end
	local out = #rest == 0 and action_names(spec) or {}
	if spec.default and spec.default.complete then
		vim.list_extend(out, spec.default.complete(rest, lead))
	end
	return out
end

---@param cmdline string
---@param cursorpos integer
---@return string[]
function M.complete(cmdline, cursorpos)
	-- `Beast` may follow a modifier (`:silent Beast ...`), so find it instead of assuming the line starts with it.
	local typed = cmdline:sub(1, cursorpos):match("^.-%f[%w]Beast%s+(.*)$")
	if not typed then
		return {}
	end
	local words = vim.split(typed, "%s+")
	local lead = table.remove(words)
	return vim.tbl_filter(function(c)
		return vim.startswith(c, lead)
	end, candidates(words, lead))
end

function M.setup()
	vim.api.nvim_create_user_command("Beast", function(o)
		M.run(o.fargs)
	end, {
		nargs = "*",
		desc = "BeastVim: Beast <lib> <action>",
		complete = function(_, cmdline, cursorpos)
			return M.complete(cmdline, cursorpos)
		end,
	})
end

return M
