--- The first-start install page: a logo that fills from the middle with the overall `vim.pack` percent.
local config = require("beast.libs.packer.config")
local logo = require("beast.libs.packer.logo")

local log = Log.get("packer")

local M = {}

---@type table<string, true> paths already reported, so a bad file is logged once
local reported = {}

---@param path string
---@param err string
local function skip(path, err)
	if not reported[path] then
		reported[path] = true
		log.warn("logo unusable", { path = path, err = err })
	end
end

--- Read and parse the drawings named by `install.logos` (paths on the runtimepath).
--- A missing, unreadable or invalid file is skipped and logged once: it only means no logo, never a failed install.
---@return Beast.Packer.Logo[]
function M.load_logos()
	local logos = {}
	for _, path in ipairs(config.install.logos or {}) do
		local file = vim.api.nvim_get_runtime_file(path, false)[1]
		local text = file and io.open(file, "r")
		local body = text and text:read("*a")
		if text then
			text:close()
		end
		if not file then
			skip(path, "not found on the runtimepath")
		elseif not body then
			skip(path, "cannot read the file")
		else
			local parsed, err = logo.parse(body)
			if parsed then
				table.insert(logos, parsed)
			else
				skip(path, err)
			end
		end
	end
	return logos
end

--- The drawing that fits the terminal now, or nil.
---@param logos Beast.Packer.Logo[]
---@return Beast.Packer.Logo?
function M.choose(logos)
	return logo.pick(logos, vim.o.columns, vim.o.lines)
end

return M
