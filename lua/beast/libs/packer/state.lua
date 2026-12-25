---@class Beast.Packer.Lazy
---@field event? string|string[]|Beast.Packer.EventSpec|Beast.Packer.EventSpec[] Event(s) to trigger lazy loading. Plain string ("BufRead"), list of strings, or EventSpec form ({ name, pattern?, defer?, cond? }) — see Beast.Packer.EventSpec for the rich form (per-event defer + soft cond gate).
---@field cmd? string|string[] Command(s) to trigger lazy loading (e.g., "Telescope")
---@field keys? Beast.KeymapSpec|Beast.KeymapSpec[]|string|string[] Keymap(s) to trigger lazy loading
---@field module? string|string[] Module name(s) that trigger lazy loading on require()
---@field filetype? string|string[] Filetype(s) to trigger lazy loading (e.g., "rust", {"go", "gomod"})
---@field path? string|string[] Path pattern(s) to trigger lazy loading (e.g., ".github/**", "*_test.go")

---@class Beast.Packer.PluginSpec
---@field name? string Plugin name (must match plugin directory name) - required for plugin specs, nil for import specs
---@field src? string Git repository URL (e.g., "https://github.com/user/repo") - required for plugin specs, nil for import specs
---@field import? string Module path to import specs from (e.g., "beastvim.plugins")
---@field cond? fun(): boolean Condition function for conditional imports
---@field enabled? boolean Whether to process this import (default: true)
---@field cond? fun(): boolean Condition function for conditional imports
---@field dependencies? string[] Plugins or Beast lib names that must be loaded before this plugin. Resolution and ordering notes: see M.load_dependencies
---@field lazy? Beast.Packer.Lazy|false Packer loading configuration (if false, loads eagerly; if nil, loads manually)
---@field init? fun() Initialization function (runs during setup, before loading)
---@field config? fun() Configuration function (runs after plugin loads)
---@field build? string|string[]|fun(spec: Beast.Packer.PluginSpec, dir: string) Build step to run after install/update (like lazy.nvim). String/list run as Ex/shell commands; function receives the spec and the plugin install directory.
---@field version? string|vim.VersionRange Version constraint passed to `vim.pack.add` (e.g. `vim.version.range("*")`)
---@field builtin? boolean Ships with BeastVim by default (see packer/builtin.lua) - badged in the UI and blocked from deletion

-- Track packer vs startup plugins
---@class Beast.Packer.LoadReason
---@field type "event"|"cmd"|"keys"|"module"|"filetype"|"path"|"dependency"|"manual"|"eager"
---@field detail string|nil -- Event name, command name, key sequence, module name, or parent plugin

local notice = require("beast.libs.packer.notice")
local operation = require("beast.libs.packer.operation")
local profile = require("beast.libs.packer.profile")

local log = Log.get("packer")

---@class Beast.Packer.State
local M = {
	plugins = {}, ---@type table<string, Beast.Packer.PluginSpec> All plugins
	installed_plugins = {}, ---@type table<string, boolean> Plugins that have been installed
	loaded_plugins = {}, ---@type table<string, boolean> Plugins that have been loaded
	module_to_plugin = {}, ---@type table<string, string> Map module names to plugin names
	module_to_lib = {}, ---@type table<string, string> Map module names to Beast lib names (lazy() entries)
	libs = {}, ---@type table<string, Beast.Packer.LibEntry> Beast libraries registered via packer.lazy()
	loaded_libs = {}, ---@type table<string, boolean> Libraries that have been loaded
	deleted_plugins = {}, ---@type string[] Names of plugins deleted this session, most-recent first
	failed_plugins = {}, ---@type table<string, boolean> Plugins that could not be installed; skipped by load()
}

---@class Beast.Packer.LibEntry
---@field name string Lua module path (also used as registry key)
---@field lazy Beast.Packer.LazyLibOpts Trigger spec passed to packer.lazy()
---@field dependencies? string[] Plugins or Beast Libs to load before this lib
---@field load fun(reason?: Beast.Packer.LoadReason) Closure that performs require(mod) + setup(lib); idempotent via internal flag. `reason` is forwarded to profile.set_reason so the UI shows what triggered the load.

-- Track plugins currently being loaded (for circular dependency detection)
local loading_stack = {} ---@type string[] Array for ordered tracking

---@private
function M.check_circular_dependency(plugin_name)
	for _, name in ipairs(loading_stack) do
		if name == plugin_name then
			table.insert(loading_stack, plugin_name) -- Add to show the cycle
			local msg = "Circular dependency detected: " .. table.concat(loading_stack, " -> ")
			log.error("dependency circular", { name = plugin_name, chain = table.concat(loading_stack, ">") })
			notice(msg, vim.log.levels.ERROR)
			error(msg)
		end
	end
end

--- Load every dependency declared by `spec`, resolving each name against both
--- registries: plugins (`state.plugins`) and Beast libs registered through
--- `packer.lazy()` (`state.libs`).
---
--- Lib dependencies are load-bearing where a plugin samples ambient highlight
--- state once at init and never refreshes it. markview derives every
--- `MarkviewPalette*` group from `@markup.heading` at setup time and
--- `markview/highlights.lua` refuses to overwrite a group that already
--- exists, so `beast.theme` must have refreshed the palette before markview
--- loads; otherwise the frozen palette is whatever the colorscheme left
--- behind, which varies with startup ordering.
---
--- An unknown name is reported rather than silently ignored: `packadd` on a
--- lib name used to fail with an opaque error, and a typo'd dependency would
--- otherwise look like it was honoured.
---@param spec Beast.Packer.PluginSpec
function M.load_dependencies(spec)
  -- stylua: ignore
  if not spec.dependencies then return end
	for _, dep_name in ipairs(spec.dependencies) do
		if M.libs[dep_name] then
			M.load_lib(dep_name, { type = "dependency", detail = spec.name })
		elseif M.plugins[dep_name] then
			M.load(dep_name, { type = "dependency", detail = spec.name })
		else
			log.warn("dependency unknown", { name = spec.name, dep = dep_name })
			notice(
				string.format("packer: '%s' declares unknown dependency '%s' (not a registered plugin or lib)", tostring(spec.name), dep_name),
				vim.log.levels.WARN
			)
		end
	end
end

---@param plugin_name string
local function start_load(plugin_name)
	-- Mark as being loaded (for circular dependency detection)
	table.insert(loading_stack, plugin_name)
	operation.start(plugin_name, "load")
end

---Clean up after loading (pop stack and record operation)
---@param plugin_name string
---@param success boolean
---@param message string|nil
local function finish_load(plugin_name, success, message)
	table.remove(loading_stack)
	operation.complete(plugin_name, success, message)
end

--- Load a plugin manually
---@param plugin_name string Name of the plugin to load
---@param reason? Beast.Packer.LoadReason Why the plugin is being loaded
function M.load(plugin_name, reason) -- Already loaded
  -- stylua: ignore
  if M.loaded_plugins[plugin_name] then return end
  -- stylua: ignore
  if M.failed_plugins[plugin_name] then return end

	M.check_circular_dependency(plugin_name)
	start_load(plugin_name)

	-- Find the spec
	local spec = M.plugins[plugin_name]

	-- Load dependencies first (recursively)
	-- Beast libs; see load_dependencies
	M.load_dependencies(spec or { name = plugin_name })

	-- Measure packadd time using wrapper
	local ok_packadd, err_packadd = profile.measure(plugin_name, "packadd_ms", function()
		Toast("Loading " .. plugin_name, vim.log.levels.INFO, { title = "BeastVim", silent = true })
		M.loaded_plugins[plugin_name] = true
		vim.cmd.packadd(plugin_name)
		-- Store load reason in profile
		profile.set_reason(plugin_name, reason)
	end)

	if not ok_packadd then
		finish_load(plugin_name, false, tostring(err_packadd))
		log.error("plugin load failed", { name = plugin_name, err = err_packadd })
		notice("Failed to load " .. plugin_name .. ": " .. tostring(err_packadd), vim.log.levels.ERROR)
		return
	end

	-- Run plugin config if available and not already configured
	if spec and spec.config then
		local ok_cfg, err_cfg = profile.measure(plugin_name, "config_ms", spec.config)
		if not ok_cfg then
			finish_load(plugin_name, false, tostring(err_cfg))
			log.error("plugin config failed", { name = plugin_name, err = err_cfg })
			notice("Error in config for " .. plugin_name .. ": " .. tostring(err_cfg), vim.log.levels.ERROR)
			return
		end
	end

	-- Remove from loading stack (successfully loaded)
	finish_load(plugin_name, true, "loaded")
	-- Profile already recorded (packadd_ms, config_ms)
	log.debug("plugin loaded", {
		name = plugin_name,
		trigger = reason and reason.type or "manual",
		detail = reason and reason.detail,
		ms = profile[plugin_name].total_ms,
	})
end

local installed_primed = false

--- Fill `installed_plugins` from vim.pack, once. Called on first :Pack open, not at startup: nothing
--- else reads the table, and PackChanged keeps it fresh afterwards. Only the names are needed, so it
--- asks without `info`, which skips the per-plugin git queries (about 139 ms for 24 plugins against
--- 0.1 ms) and returns the same plugins.
function M.prime_installed()
	if installed_primed then
		return
	end
	installed_primed = true
	for _, plugin in ipairs(vim.pack.get(nil, { info = false })) do
		M.installed_plugins[plugin.spec.name] = true
	end
end

--- Get total number of plugins
---@return integer
function M.total()
	local total = 0
	for _ in pairs(M.plugins) do
		total = total + 1
	end
	return total
end

--- Get total number of libraries registered via packer.lazy()
---@return integer
function M.lib_total()
	local total = 0
	for _ in pairs(M.libs) do
		total = total + 1
	end
	return total
end

--- Load a Beast library registered via packer.lazy(). Idempotent via the
--- entry's internal closure flag; safe to call from manual triggers (UI).
---@param lib_name string
---@param reason? Beast.Packer.LoadReason  Forwarded to do_load → profile.set_reason
function M.load_lib(lib_name, reason)
	local entry = M.libs[lib_name]
	if not entry then
		log.warn("lib unknown", { name = lib_name })
		notice("packer: unknown lib '" .. lib_name .. "'", vim.log.levels.WARN)
		return
	end
	entry.load(reason)
end

--- Install the module loader into package.loaders
---@param module_trigger table The module trigger module
function M.install_module_loader(module_trigger)
	module_trigger.install(M.load, M.load_lib)
end

return M
