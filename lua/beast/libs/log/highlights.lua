local M = {}

---Linked to standard groups, so any colorscheme colors the log; levels follow the diagnostic colors.
function M.get()
	return Util.colors.build("BeastLog", {
		Time = { link = "Comment" },
		Pid = { link = "Comment" },
		Source = { link = "Comment" },
		Key = { link = "Comment" },
		Continuation = { link = "Comment" },
		Suppressed = { link = "Comment" },
		Lib = { link = "Identifier" },
		Trace = { link = "Comment" },
		Debug = { link = "DiagnosticHint" },
		Info = { link = "DiagnosticInfo" },
		Warn = { link = "DiagnosticWarn" },
		Error = { link = "DiagnosticError" },
	})
end

return M
