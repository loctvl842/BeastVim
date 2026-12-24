local M = {}

function M.check()
	local health = vim.health

	health.start("beast.libs.searchcount")

	if vim.fn.has("nvim-0.13") == 1 then
		health.ok("Neovim >= 0.13")
	else
		health.error("Neovim 0.13+ required")
		return
	end

	if vim.fn.exists("*searchcount") == 1 then
		health.ok("searchcount() available")
	else
		health.error("searchcount() missing")
	end

	local sm = vim.o.shortmess
	if sm:find("S", 1, true) then
		health.ok("Native [n/m] message is off (the counter shows it instead)")
	else
		health.warn("shortmess lacks S: the native `[n/m]` message will show next to the counter")
	end

	if sm:find("s", 1, true) then
		health.warn("shortmess has s: wrap messages are off, so the Search wrapped notice cannot appear")
	else
		health.ok("Wrap messages are on (they feed the Search wrapped notice)")
	end

	if _G.Toast then
		health.ok("Toast available")
	else
		health.warn("Toast not loaded: not-found and wrap messages will not show")
	end
end

return M
