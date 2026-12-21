local ops = require("beast.libs.explorer.ops")

local M = {}

---@param path string
---@return string[][]
local function get_cmds(path)
	local ret = {
		{ "trash", path }, -- trash-cli / macOS Homebrew `trash`
		{ "gio", "trash", path }, -- GLib (most Linux desktops)
		{ "kioclient5", "move", path, "trash:/" }, -- KDE Plasma 5
		{ "kioclient", "move", path, "trash:/" }, -- KDE Plasma 6
	}
	if vim.fn.has("mac") == 1 then
		-- AppleScript fallback: works without any extra CLI installed.
		local escaped = path:gsub("\\", "\\\\"):gsub('"', '\\"')
		table.insert(ret, {
			"osascript",
			"-e",
			string.format('tell application "Finder" to delete POSIX file "%s"', escaped),
		})
	end
	if vim.fn.has("win32") == 1 then
		local ps_path = path:gsub("\\", "\\\\"):gsub("'", "''")
		local kind = vim.fn.isdirectory(path) == 0 and "DeleteFile" or "DeleteDirectory"
		table.insert(ret, {
			"powershell",
			"-NoProfile",
			"-Command",
			"Add-Type -AssemblyName Microsoft.VisualBasic; "
				.. "[Microsoft.VisualBasic.FileIO.FileSystem]::"
				.. kind
				.. "('"
				.. ps_path
				.. "','OnlyErrorDialogs','SendToRecycleBin')",
		})
	end
	return ret
end

--- Move to the trash with the first available command. Awaits the process: only call inside an
--- `ops` task.
---@param path string
---@return boolean ok, string? err
function M.move(path)
	for _, cmd in ipairs(get_cmds(path)) do
		if vim.fn.executable(cmd[1]) == 1 then
			local r = ops.system(cmd)
			if r.code ~= 0 then
				return false, string.format("- cmd: `%s`\n- error: %s", table.concat(cmd, " "), vim.trim((r.stderr or "") .. (r.stdout or "")))
			end
			return true
		end
	end
	return false, "No trash command available (install `trash`, `gio`, or run on macOS/Windows)"
end

return M
