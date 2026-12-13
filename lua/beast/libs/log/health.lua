local M = {}

function M.check()
	local health = vim.health
	local Log = require("beast.libs.log")
	local config = require("beast.libs.log.config")

	health.start("beast.libs.log")

	if Log.is_disabled() then
		health.error("Cannot write " .. config.path, "Check that the directory exists and is writable")
	else
		health.ok("Writing to " .. config.path)
	end

	local stat = vim.uv.fs_stat(config.path)
	if stat and stat.size > config.rotate_size * 2 then
		health.warn(
			("beast.log is %.1f MB (rotate_size is %.1f MB)"):format(stat.size / 1048576, config.rotate_size / 1048576),
			config.rotate and "It rotates at the next start" or "Rotation is off: set rotate = true"
		)
	elseif stat then
		health.ok(("beast.log is %.1f KB"):format(stat.size / 1024))
	end

	if not config.rotate then
		health.info("Rotation is off (rotate = false)")
	end
	if vim.fn.executable("gzip") == 1 then
		health.ok("gzip found")
	elseif config.compress then
		health.warn("gzip not found: archives stay uncompressed", "Install gzip or set compress = false")
	end

	local bytes, count = 0, 0
	for _, a in ipairs(require("beast.libs.log.rotate").archives()) do
		local archive = vim.uv.fs_stat(a.path)
		count, bytes = count + 1, bytes + (archive and archive.size or 0)
	end
	health.info(("%d archive(s), %.1f KB (keep_days = %d, keep_max = %d)"):format(count, bytes / 1024, config.keep_days, config.keep_max))

	local invalid = config.env().invalid
	if #invalid > 0 then
		health.warn("Ignored BEAST_LOG entries: " .. table.concat(invalid, ", "))
	end

	local names = {}
	for name, value in pairs(vim.log.levels) do
		names[value] = name:lower()
	end
	for _, name in ipairs(Log.names()) do
		health.info(("%s: %s"):format(name, names[vim.log.get_level(Log.get(name))]))
	end
end

return M
