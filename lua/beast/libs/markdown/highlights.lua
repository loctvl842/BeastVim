local M = {}

---@param name string
---@param fallback string
---@return string
local function fg(name, fallback)
	local hl = vim.api.nvim_get_hl(0, { name = name, link = false })
	return hl.fg and ("#%06x"):format(hl.fg) or fallback
end

function M.get()
	local p = Theme.get()
	-- A plugin colorscheme has set its own groups. For the others the theme's are computed in the same
	-- pass as these and not applied yet, so their values come from the palette they are made of.
	local plugin = Theme.kind() == "plugin"
	-- "blue" of the headings and links: what the colorscheme gives functions
	local primary = plugin and fg("Function", p.accent4) or p.accent4
	local normal = plugin and vim.api.nvim_get_hl(0, { name = "Normal", link = false }).bg
	local background = normal and ("#%06x"):format(normal) or p.background
	local darker = Util.colors.blend("#000000", vim.o.background == "light" and 0.06 or 0.35, background)
	return Util.colors.build("BeastMarkdown", {
		Heading = { fg = primary, bold = true },
		Heading1 = { fg = primary, bold = true, underline = true },
		Link = { fg = primary, underline = true },
		Marker = { fg = primary },
		Code = { fg = p.yellow },
		CodeBlock = { bg = darker },
		FrontMatter = { bg = p.dimmed5 },
		CodeLabel = { fg = p.green, bg = darker },
		CodeExtra = { fg = p.dimmed3, bg = darker },
		Strike = { fg = p.dimmed3, strikethrough = true },
		Comment = { fg = p.dimmed3 },
		Quote = { fg = p.dimmed3, italic = true },
		QuoteBar = { fg = p.dimmed3 },
		Border = { fg = p.dimmed3 },
		Note = { fg = primary, bold = true },
		Tip = { fg = p.green, bold = true },
		Important = { fg = p.accent6, bold = true },
		Warning = { fg = p.yellow, bold = true },
		Caution = { fg = p.red, bold = true },
	})
end

return M
