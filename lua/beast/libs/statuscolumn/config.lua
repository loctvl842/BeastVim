---@class Beast.Statuscolumn.GitIcons
---@field add? string
---@field change? string
---@field delete? string
---@field topdelete? string
---@field changedelete? string
---@field staged_add? string         Override for staged add (falls back to `add`)
---@field staged_change? string      Override for staged change (falls back to `change`)
---@field staged_delete? string      Override for staged delete (falls back to `delete`)
---@field staged_topdelete? string   Override for staged topdelete (falls back to `topdelete`)
---@field staged_changedelete? string Override for staged changedelete (falls back to `changedelete`)

---@class Beast.Statuscolumn.GitConfig
---@field enabled? boolean Silently no-op when false; gitsigns/mini.diff still auto-detected when true
---@field icons? Beast.Statuscolumn.GitIcons Glyphs rendered for `beast.libs.git` markers (foreign plugins keep their own glyphs)

---@class Beast.Statuscolumn.FoldIcons
---@field open? string Glyph shown on the first line of an open fold (only when fold.open=true)
---@field close? string Glyph shown on the first line of a closed fold

---@class Beast.Statuscolumn.FoldConfig
---@field open? boolean Render the open-fold glyph on the first line of an open fold
---@field icons? Beast.Statuscolumn.FoldIcons Override `&fillchars` glyphs

--- Each entry in `segments` is one slot (one rendered cell). A slot is an
--- ordered list of producer names; the first producer with output for the
--- current line wins. Producers: "number" | "diagnostic" | "git" | "fold".
---
--- Two forms:
---   shorthand: `{ "git", "fold" }` — 1-cell sign slot, priority order
---   full:      `{ producers = { "git", "fold" }, width = 2 }`
--- `width` (full form only) reserves N cells; the matched glyph is padded
--- on the right with spaces to that width. Only meaningful for sign-style
--- slots; ignored for slots that don't include diagnostic/git/fold.
---@alias Beast.Statuscolumn.Slot string[] | { producers: string[], width?: integer }

---@class Beast.Statuscolumn.Config
local defaults = {
	---@type Beast.Statuscolumn.GitConfig
	git = {
		enabled = true,
		-- Default glyphs (1-cell). Source of truth for the gutter; `beast.libs.git`
		-- writes only a typed marker (sign_name="beast_git_<type>") and this lib
		-- decides what to render.
		icons = {
			add = "│",
			change = "┊",
			delete = "",
			topdelete = "",
			changedelete = "│",
		},
	},

	---@type Beast.Statuscolumn.FoldConfig
	fold = { open = true, icons = { open = "", close = "" } },

	---@type Beast.Statuscolumn.Slot[]
	segments = {
		{ "diagnostic" },
		{ "number" },
		{ "git" },
		{ producers = { "fold" }, width = 2 },
	},

	---@type string[]
	ft_ignore = {
		"help",
		"alpha",
		"dashboard",
		"lazy",
		"mason",
		"netrw",
		"NvimTree",
		"beast-explorer",
		"TelescopePrompt",
		"toggleterm",
		"trouble",
		"qf",
		"man",
		"checkhealth",
	},

	---@type string[]
	bt_ignore = {
		"nofile",
		"prompt",
		"quickfix",
		"terminal",
	},
}

---@type Beast.Statuscolumn.Config
local cfg = vim.deepcopy(defaults)

local methods = {}

---@param win integer
---@return boolean
local function is_normal_file_window(win)
	local cfg = vim.api.nvim_win_get_config(win)
	if cfg.relative ~= "" then
		return false
	end
	local buf = vim.api.nvim_win_get_buf(win)
	return vim.bo[buf].buftype == "" and vim.api.nvim_buf_get_name(buf) ~= ""
end

--- Stamp the window-local defaults once per window. `foldlevel` and friends
--- are window-local, so the global defaults set in `setup()` never reach a
--- window that already existed (e.g. the starter window, which holds an unnamed
--- buffer at setup time). Without the stamp such a window opens a file with
--- foldlevel=0 and a markdown/treesitter file collapses into one closed fold.
---@param win integer
local function stamp_window(win)
	if not is_normal_file_window(win) or vim.w[win].beast_statuscolumn_stamped then
		return
	end
	vim.w[win].beast_statuscolumn_stamped = true
	vim.api.nvim_set_option_value("number", true, { win = win })
	vim.api.nvim_set_option_value("signcolumn", "yes", { win = win })
	vim.api.nvim_set_option_value("foldlevel", 99, { win = win })
	-- Setup is deferred, so treesitter/LSP may already have set foldmethod=expr
	if vim.wo[win].foldmethod ~= "expr" then
		vim.api.nvim_set_option_value("foldmethod", "indent", { win = win })
	end
	vim.api.nvim_set_option_value("foldenable", true, { win = win })
	vim.api.nvim_set_option_value("foldcolumn", "1", { win = win })
	vim.api.nvim_set_option_value("foldtext", "", { win = win })
end

local function apply_window_defaults()
	for _, win in ipairs(vim.api.nvim_list_wins()) do
		stamp_window(win)
	end
end

---@param opts? Beast.Statuscolumn.Config
function methods.setup(opts)
	cfg = vim.tbl_deep_extend("force", vim.deepcopy(defaults), opts or {})

	-- Keep global defaults for windows created after setup.
	vim.opt_global.number = true
	vim.opt_global.signcolumn = "yes"
	vim.opt_global.foldlevel = 99
	vim.opt_global.foldmethod = "indent"
	vim.opt_global.foldenable = true
	vim.opt_global.foldcolumn = "1"
	vim.opt_global.foldtext = ""

	-- Session restore can create multiple windows before statuscolumn setup
	-- runs; stamp all normal file windows so they don't keep stale local
	-- defaults (e.g. nonumber/foldcolumn=0 on one split).
	apply_window_defaults()

	local group = vim.api.nvim_create_augroup("BeastStatuscolumnWindow", { clear = true })

	-- The command-line window draws its ":" through its own 'statuscolumn'. The defaults above
	-- would pad it with an empty gutter.
	vim.api.nvim_create_autocmd("CmdwinEnter", {
		group = group,
		callback = function()
			local wo = vim.wo[0][0]
			wo.number = false
			wo.signcolumn = "no"
			wo.foldcolumn = "0"
		end,
	})

	-- Windows that held no file at setup time get stamped when one lands in them.
	vim.api.nvim_create_autocmd("BufWinEnter", {
		group = group,
		callback = function()
			stamp_window(vim.api.nvim_get_current_win())
		end,
	})
end

local M = setmetatable({}, {
	__index = function(_, key)
		if methods[key] ~= nil then
			return methods[key]
		end
		return cfg[key]
	end,

	__newindex = function(_, key, _)
		error(string.format("beast.libs.statuscolumn.config is read-only; cannot assign '%s' directly. Use setup() instead.", tostring(key)), 2)
	end,
})

return M
