local M = {}

---Three calm tiers, no italics: metadata at `dimmed2` (4.6:1 on the background), the lib name and the
---context values at `dimmed1`, the message left at the normal text color. Only the level letter is
---colored, bold. The message is not a group of its own: it keeps `Normal`.
function M.get()
	local p = Theme.get()
	return Util.colors.build("BeastLog", {
		Time = { fg = p.dimmed2 },
		Pid = { fg = p.dimmed2 },
		Source = { fg = p.dimmed2 },
		Key = { fg = p.dimmed2 },
		Continuation = { fg = p.dimmed2 },
		Suppressed = { fg = p.dimmed2 },
		Lib = { fg = p.dimmed1 },
		Value = { fg = p.dimmed1 },
		Trace = { fg = p.dimmed2, bold = true },
		Debug = { fg = p.accent3, bold = true },
		Info = { fg = p.accent5, bold = true },
		Warn = { fg = p.accent2, bold = true },
		Error = { fg = p.accent1, bold = true },
	})
end

return M
