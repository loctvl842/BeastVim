local M = {}

function M.check()
	local health = vim.health
	local config = require("beast.libs.bigfile.config")
	local bigfile = require("beast.libs.bigfile")

	health.start("beast.libs.bigfile")

	if not config.enabled then
		health.warn("disabled (`enabled = false`): no buffer is treated as big")
		return
	end

	health.ok(("big when over %s, or average line over %d characters"):format(bigfile.human(config.size), config.line_length))

	if _G.Toast then
		health.ok("Toast available")
	else
		health.warn("Toast not loaded: the big-file notice will fail")
	end

	local off = {}
	for feature, v in pairs(config.disable) do
		if v then
			off[#off + 1] = feature
		end
	end
	table.sort(off)
	health.info("switched off for a big buffer: " .. table.concat(off, ", "))

	local big = {}
	for _, buf in ipairs(vim.api.nvim_list_bufs()) do
		if vim.api.nvim_buf_is_loaded(buf) and bigfile.is(buf) then
			big[#big + 1] = bigfile.describe(buf)
		end
	end
	health.info("big buffers: " .. (#big > 0 and table.concat(big, ", ") or "none"))
end

return M
