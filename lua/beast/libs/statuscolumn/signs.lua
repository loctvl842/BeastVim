-- Sign collection + classification.
--
-- Reads the sign extmarks of one line (the caller does it once per drawn line and
-- redraw) and sorts them into the classes used by the statuscolumn producers:
-- "diagnostic", "git", "other".
--
-- Classification rules (first match wins):
--   1. Namespace pattern on the extmark's ns_id (resolved through
--      `nvim_get_namespaces`). Handles modern vim.diagnostic / gitsigns /
--      mini.diff extmarks which are unnamed at the sign level.
--   2. Sign name / hl_group pattern. Catches legacy `DiagnosticSign*`
--      and named gitsigns variants that older plugin versions still ship.
--
-- Within each class, the highest-priority sign of the line wins. On a tie the
-- first one `nvim_buf_get_extmarks` returns sticks.

local api = vim.api

local M = {}

---@class Beast.Statuscolumn.Sign
---@field text string  Display text (e.g. "E ", "▎", "")
---@field hl string    Highlight group (sign_hl_group)
---@field priority integer

---@alias Beast.Statuscolumn.SignClass "diagnostic"|"git"|"other"

-- Namespace patterns (matched with `string.find`, pattern-aware).
local NS_PATTERNS = {
	{ class = "diagnostic", pattern = "%.diagnostic%.signs$" },
	{ class = "git", pattern = "^beast_git_signs" },
	{ class = "git", pattern = "^gitsigns" },
}

-- Name / hl_group patterns (fallback when namespace doesn't match).
local NAME_PATTERNS = {
	{ class = "diagnostic", pattern = "^DiagnosticSign" },
	{ class = "diagnostic", pattern = "^DiagnosticVirtualText" },
	{ class = "git", pattern = "^GitSigns" },
	{ class = "git", pattern = "^MiniDiffSign" },
}

-- =========================================================================
-- Namespace id → name resolution (memoised)
-- =========================================================================

---@type table<integer, string>
local ns_name_cache = {}

---@param ns_id integer
---@return string
local function ns_name(ns_id)
	local cached = ns_name_cache[ns_id]
	if cached ~= nil then
		return cached
	end

	-- Cache miss: refresh the whole map. Namespaces are few (dozens) so this
	-- is cheap. Misses can become hits when plugins register namespaces
	-- lazily, so we never cache the empty-string "unknown" result.
	for name, id in pairs(api.nvim_get_namespaces()) do
		ns_name_cache[id] = name
	end

	return ns_name_cache[ns_id] or ""
end

-- =========================================================================
-- Classifier
-- =========================================================================

---@param ns_id integer
---@param name string
---@return Beast.Statuscolumn.SignClass
function M.classify(ns_id, name)
	if ns_id and ns_id > 0 then
		local nsname = ns_name(ns_id)
		if nsname ~= "" then
			for i = 1, #NS_PATTERNS do
				if nsname:find(NS_PATTERNS[i].pattern) then
					return NS_PATTERNS[i].class
				end
			end
		end
	end

	if name and name ~= "" then
		for i = 1, #NAME_PATTERNS do
			if name:find(NAME_PATTERNS[i].pattern) then
				return NAME_PATTERNS[i].class
			end
		end
	end

	return "other"
end

-- =========================================================================
-- Collection (one extmark query per drawn line)
-- =========================================================================

-- =========================================================================
-- beast.libs.git marker remap
-- =========================================================================
--
-- Our git lib places extmarks with `sign_text = "•"` (placeholder) and
-- `sign_hl_group = "BeastGit<Type>"` (routing tag, never themed). When
-- we see such an extmark, we replace both fields with this lib's owned
-- glyph (config.git.icons) and colour (BeastStcGit*). See the contract
-- in lua/beast/libs/git/signs.lua's header.

---@type table<string, { hl: string, icon_key: string, staged: boolean }>
local BEAST_GIT_MAP = {
	BeastGitAdd = { hl = "BeastStcGitAdd", icon_key = "add", staged = false },
	BeastGitChange = { hl = "BeastStcGitChange", icon_key = "change", staged = false },
	BeastGitDelete = { hl = "BeastStcGitDelete", icon_key = "delete", staged = false },
	BeastGitTopDelete = { hl = "BeastStcGitDelete", icon_key = "topdelete", staged = false },
	BeastGitChangedelete = { hl = "BeastStcGitChange", icon_key = "changedelete", staged = false },
	BeastGitStagedAdd = { hl = "BeastStcGitStagedAdd", icon_key = "add", staged = true },
	BeastGitStagedChange = { hl = "BeastStcGitStagedChange", icon_key = "change", staged = true },
	BeastGitStagedDelete = { hl = "BeastStcGitStagedDelete", icon_key = "delete", staged = true },
	BeastGitStagedTopDelete = { hl = "BeastStcGitStagedDelete", icon_key = "topdelete", staged = true },
	BeastGitStagedChangedelete = { hl = "BeastStcGitStagedChange", icon_key = "changedelete", staged = true },
}

---@param sign_hl_group string
---@return string? text, string? hl
local function resolve_beast_git(sign_hl_group)
	local entry = BEAST_GIT_MAP[sign_hl_group]
	if not entry then
		return nil, nil
	end
	local config = require("beast.libs.statuscolumn.config")
	local icons = config.git and config.git.icons or nil
	if not icons then
		return nil, nil
	end
	-- Staged tier may override per-type via `staged_<key>`; falls back to
	-- the base glyph so users who don't care get a sensible default.
	local glyph = entry.staged and icons["staged_" .. entry.icon_key] or nil
	glyph = glyph or icons[entry.icon_key]
	if not glyph then
		return nil, nil
	end
	return glyph, entry.hl
end

--- The sign to draw on line `lnum` for each class: the highest priority wins, the first one Neovim returns on a tie.
---@param buf integer
---@param lnum integer 1-based
---@return table<Beast.Statuscolumn.SignClass, Beast.Statuscolumn.Sign>
function M.row(buf, lnum)
	---@type table<Beast.Statuscolumn.SignClass, Beast.Statuscolumn.Sign>
	local out = {}

	local row = lnum - 1
	local ok, extmarks = pcall(api.nvim_buf_get_extmarks, buf, -1, { row, 0 }, { row, -1 }, { type = "sign", details = true })
	if not ok then
		return out
	end

	for i = 1, #extmarks do
		local d = extmarks[i][4]
		local text = d.sign_text
		local hl = d.sign_hl_group or ""

		-- Remap our own markers: text+hl come from this lib, not the extmark.
		if BEAST_GIT_MAP[hl] then
			local rt, rh = resolve_beast_git(hl)
			if rt then
				text, hl = rt, rh
			end
		end

		if text and text ~= "" then
			local name = hl ~= "" and hl or (d.sign_name or "")
			local class = M.classify(d.ns_id or 0, name)
			local prio = d.priority or 0
			local existing = out[class]
			if not existing or prio > existing.priority then
				out[class] = {
					text = text,
					hl = hl,
					priority = prio,
				}
			end
		end
	end

	return out
end

--- Reset memoised namespace map (for tests).
function M._reset_cache()
	ns_name_cache = {}
end

return M
