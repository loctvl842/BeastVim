---@class Beast.Packer.UI.Action
---@field keys string[]|string
---@field label string
---@field key_hl string
---@field label_hl string
---@field on_press string
---@field views string[] View modes where this action is visible (e.g. {"main", "profile"})

---@class Beast.Packer.Colorscheme
---@field name string Colorscheme name passed to `:colorscheme <name>`
---@field plugin? string Plugin directory name (matches spec.name). Omit for builtin colorschemes.

---@class Beast.Packer.InstallConfig
---@field smoothing? number How fast the install page follows the real percent: 0.05 (slow) to 1.0 (no animation), default 0.25
---@field logos? string[] Text drawings (paths on the runtimepath) the install page picks from by terminal size; any character that is not a space is ink

---@class Beast.Packer.Config
---@field spec? Beast.Packer.PluginSpec[] List of plugin specs
---@field colorscheme? Beast.Packer.Colorscheme Eagerly load this colorscheme at start of setup() if its plugin is already installed
---@field install_retry_hours? number Hours before a plugin that failed to install is cloned again on startup (default 24)
---@field install? Beast.Packer.InstallConfig First-start install page
---@field ui table
local defaults = {
	spec = {},
	colorscheme = nil,
	install_retry_hours = 24,
	install = {
		smoothing = 0.25,
		logos = { "assets/logo.txt", "assets/logo-compact.txt", "assets/logo-small.txt", "assets/logo-braille.txt", "assets/logo-tiny.txt" },
	},
	ui = {
		width = 0.7,
		height = 0.7,
		backdrop = 60,
		icons = {
			loaded = " ", -- check / success
			pending = " ", -- hollow circle
			event = " ", -- lightning / event

			keys = " ", -- keyboard
			cmd = " ", -- terminal / command
			module = "󰆧 ", -- package / module
			filetype = "", -- filetype / document
			lazy = "󰒲 ", -- sleep / idle
			eager = " ", -- eager / immediate
			dependencies = " ", -- dependency icon

			path = "󰉓 ", -- folder/path icon
			lib = "󰂖 ", -- beast lib badge (distinguishes packer.lazy() libs from plugins)
			builtin = "★ ", -- ships with BeastVim by default; blocks delete
			deleted = "󰆴 ", -- trash / deleted

			-- Operation status icons
			success = "✓",
			error = "✗",
		},
		actions = {
			{
				keys = { "<CR>" },
				label = "Load",
				key_hl = "DiagnosticOk",
				label_hl = "Comment",
				on_press = "load_plugin",
				views = { "main" },
			},
			{
				keys = { "S" },
				label = "Sort",
				key_hl = "DiagnosticInfo",
				label_hl = "Comment",
				on_press = "sort",
				views = { "main", "profile" },
			},
			{
				keys = { "x" },
				label = "Delete",
				key_hl = "DiagnosticError",
				label_hl = "Comment",
				on_press = "delete_plugin",
				views = { "main" },
			},
			{
				keys = { "u" },
				label = "Update",
				key_hl = "DiagnosticWarn",
				label_hl = "Comment",
				on_press = "update_plugin",
				views = { "main" },
			},
			{
				keys = { "r" },
				label = "Retry",
				key_hl = "DiagnosticWarn",
				label_hl = "Comment",
				on_press = "retry_install",
				views = { "main" },
			},
			{
				keys = { "F" },
				label = "Filter",
				key_hl = "DiagnosticHint",
				label_hl = "Comment",
				on_press = "filter_cycle",
				views = { "profile" },
			},
			{
				keys = { "G" },
				label = "Group",
				key_hl = "DiagnosticHint",
				label_hl = "Comment",
				on_press = "group_toggle",
				views = { "profile" },
			},
			{
				keys = { "P" },
				label = "Profile",
				key_hl = "DiagnosticWarn",
				label_hl = "Comment",
				on_press = "view_profile",
				views = { "main", "profile", "help" },
			},
			{
				keys = { "?", "H" },
				label = "Help",
				key_hl = "DiagnosticOk",
				label_hl = "Comment",
				on_press = "view_help",
				views = { "main", "profile" },
			},
			{
				keys = { "q", "<Esc>" },
				label = "Close",
				key_hl = "DiagnosticError",
				label_hl = "Comment",
				on_press = "close",
				views = { "main", "profile", "help" },
			},
		},
	},
}

---@type Beast.Packer.Config
local cfg = vim.deepcopy(defaults)

local methods = {}

---The folder where vim.pack keeps plugin `name` (see :help vim.pack-directory).
---Built from the standard path, not from vim.pack.get(): the first vim.pack call syncs the lockfile,
---and some callers run before the first vim.pack.add.
---@param name string
---@return string
function methods.plugin_dir(name)
	return vim.fs.joinpath(vim.fn.stdpath("data"), "site", "pack", "core", "opt", name)
end

local SMOOTHING_MIN, SMOOTHING_MAX, SMOOTHING_DEFAULT = 0.05, 1.0, defaults.install.smoothing
local warned_smoothing = false

---The `install.smoothing` setting, kept inside 0.05..1.0. A bad value is logged once and replaced
---(a number outside the range is clamped, anything else becomes the default).
---@return number
function methods.install_smoothing()
	local value = cfg.install and cfg.install.smoothing
	if type(value) == "number" and value >= SMOOTHING_MIN and value <= SMOOTHING_MAX then
		return value
	end
	local fixed = SMOOTHING_DEFAULT
	if type(value) == "number" and value == value then
		fixed = math.max(SMOOTHING_MIN, math.min(SMOOTHING_MAX, value))
	end
	if not warned_smoothing then
		warned_smoothing = true
		Log.get("packer").warn("install.smoothing out of range, using a safe value", { value = tostring(value), using = fixed })
	end
	return fixed
end

---@param opts? Beast.Packer.Config
function methods.setup(opts)
	cfg = vim.tbl_deep_extend("force", vim.deepcopy(defaults), opts or {})
end

local M = setmetatable({}, {
	__index = function(_, key)
		if methods[key] ~= nil then
			return methods[key]
		end
		return cfg[key]
	end,
	__newindex = function(_, key, _)
		error(string.format("beast.packer.config is read-only; cannot assign '%s' directly. Use setup() instead.", tostring(key)), 2)
	end,
})

return M
