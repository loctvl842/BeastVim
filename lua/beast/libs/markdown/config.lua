---@class Beast.Markdown.Config
local defaults = {
	-- one per heading level (Nerd Font "numeric-n-box" icons)
	heading_icons = { "󰼏", "󰎨", "󰼑", "󰎲", "󰼓", "󰎴" },
	bullet = "-",
	quote = "│",
	task = { unchecked = "☐", checked = "☑" },
	-- shown for a fence word; any other word is shown as written
	code_labels = {
		javascript = "JavaScript",
		js = "JavaScript",
		typescript = "TypeScript",
		ts = "TypeScript",
		python = "Python",
		py = "Python",
		bash = "Shell",
		sh = "Shell",
		shell = "Shell",
		zsh = "Shell",
	},
	callouts = {
		NOTE = { icon = "●", title = "Note", hl = "BeastMarkdownNote" },
		TIP = { icon = "✦", title = "Tip", hl = "BeastMarkdownTip" },
		IMPORTANT = { icon = "◆", title = "Important", hl = "BeastMarkdownImportant" },
		WARNING = { icon = "▲", title = "Warning", hl = "BeastMarkdownWarning" },
		CAUTION = { icon = "■", title = "Caution", hl = "BeastMarkdownCaution" },
	},
}

---@type Beast.Markdown.Config
local cfg = vim.deepcopy(defaults)

local methods = {}

---@param opts? Beast.Markdown.Config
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
		error(string.format("beast.markdown.config is read-only; cannot assign '%s' directly. Use setup() instead.", tostring(key)), 2)
	end,
})

return M
