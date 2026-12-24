---@type Beast.Statusline.ComponentSpec
return {
	update = { "DiagnosticChanged" },
	scope = "global",
	priority = 50,
	provider = function()
		-- Project-wide counts per severity, computed natively (no list of every diagnostic).
		local counts = vim.diagnostic.count(nil)
		local sev = vim.diagnostic.severity
		local icons = (Icon and Icon.diagnostics) or { error = "E", warn = "W", info = "I", hint = "H" }
		local levels = {
			{ count = counts[sev.ERROR] or 0, icon = icons.error, color = "accent1" },
			{ count = counts[sev.WARN] or 0, icon = icons.warn, color = "accent2" },
			{ count = counts[sev.INFO] or 0, icon = icons.info, color = "accent5" },
			{ count = counts[sev.HINT] or 0, icon = icons.hint, color = "accent4" },
		}
		local fragments = {}
		for _, lvl in ipairs(levels) do
			if lvl.count > 0 then
				fragments[#fragments + 1] = {
					text = lvl.icon .. " " .. lvl.count .. " ",
					hl = { fg = lvl.color },
				}
			end
		end
		if #fragments > 0 then
			fragments[#fragments].text = fragments[#fragments].text:gsub(" $", "")
		end
		return fragments
	end,
}
