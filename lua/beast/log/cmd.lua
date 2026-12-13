-- :BeastLog. Loaded on first use.
--
--   :BeastLog                     open beast.log in a vertical split on the right, cursor at the end
--   :BeastLog finder git          only lines of these libs
--   :BeastLog level=W             only warnings and errors (level=warn works too)
--   :BeastLog pid=8123            only one nvim instance
--   :BeastLog archives            pick an archive and open it (.gz is decompressed with gzip -dc)
--   :BeastLog set finder debug    change a lib's level for this session ("*" = every lib)
--
-- Filters combine. An entry is its first line plus the tab-indented lines after it (tracebacks);
-- a filter keeps or drops them together.

local config = require("beast.log.config")

local M = {}

-- A full-height window at the right edge, like :help opened with `wincmd L`.
local SIDE = { vertical = true, split = "botright" }
local LETTER = { T = 0, D = 1, I = 2, W = 3, E = 4 }
local LEVEL_NAMES = { "trace", "debug", "info", "warn", "error", "off" }

---@param msg string
---@param level? integer
local function notice(msg, level)
	Toast(msg, level or vim.log.levels.INFO, { title = "BeastLog" })
end

---@param text string a level letter (W) or name (warn)
---@return integer?
local function level_of(text)
	return LETTER[text:upper()] or config.to_level(text)
end

---@class Beast.Log.Filter
---@field libs string[]
---@field level? integer
---@field pid? integer

---@param args string[]
---@return Beast.Log.Filter? filter
---@return string? err
local function parse_filter(args)
	local filter = { libs = {} }
	for _, arg in ipairs(args) do
		local key, value = arg:match("^(%w+)=(.*)$")
		if key == "level" then
			filter.level = level_of(value)
			if not filter.level then
				return nil, "unknown level: " .. value
			end
		elseif key == "pid" then
			filter.pid = value:match("^%d+$") and tonumber(value)
			if not filter.pid then
				return nil, "bad pid: " .. value
			end
		elseif key then
			return nil, "unknown filter: " .. arg
		else
			table.insert(filter.libs, arg)
		end
	end
	return filter
end

---@param filter Beast.Log.Filter
---@return string[]
local function matching_lines(filter)
	local out, keep = {}, false
	for line in io.lines(config.path) do
		if line:sub(1, 1) == "\t" then
			if keep then
				table.insert(out, line)
			end
		else
			local pid, letter, lib = line:match("^%S+ pid=(%d+) (%a) (%S+)")
			keep = pid ~= nil
				and (not filter.pid or tonumber(pid) == filter.pid)
				and (not filter.level or (LETTER[letter] or 0) >= filter.level)
				and (#filter.libs == 0 or vim.tbl_contains(filter.libs, lib))
			if keep then
				table.insert(out, line)
			end
		end
	end
	return out
end

---Open a file read-only in a split, cursor at the end.
---@param path string
local function open_file(path)
	vim.cmd.split({ args = { path }, mods = SIDE })
	vim.bo.modifiable = false
	vim.cmd.normal({ args = { "G" }, bang = true })
end

---Show `lines` in a read-only scratch split, cursor at the end.
---@param label string
---@param lines string[]
local function scratch(label, lines)
	vim.cmd.new({ mods = SIDE })
	local buf = vim.api.nvim_get_current_buf()
	vim.bo[buf].buftype, vim.bo[buf].bufhidden, vim.bo[buf].swapfile = "nofile", "wipe", false
	-- The name shows in the winbar: keep it plain, and add the buffer number only when it is taken.
	local name = "beastlog://" .. label
	if not pcall(vim.api.nvim_buf_set_name, buf, name) then
		vim.api.nvim_buf_set_name(buf, ("%s#%d"):format(name, buf))
	end
	vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
	vim.bo[buf].modifiable = false
	vim.bo[buf].filetype = "beastlog"
	vim.cmd.normal({ args = { "G" }, bang = true })
end

---@param args string[]
local function view(args)
	local filter, err = parse_filter(args)
	if not filter then
		return notice(err, vim.log.levels.WARN)
	end
	if #args == 0 then
		return open_file(config.path)
	end
	local ok, lines = pcall(matching_lines, filter)
	if not ok then
		return notice("Cannot read " .. config.path, vim.log.levels.ERROR)
	end
	if #lines == 0 then
		return notice("No matching lines")
	end
	scratch(table.concat(args, " "), lines)
end

---@param archive { path: string, name: string }
local function open_archive(archive)
	if not archive.path:match("%.gz$") then
		return open_file(archive.path)
	end
	if vim.fn.executable("gzip") ~= 1 then
		return notice("gzip not found: cannot open " .. archive.name, vim.log.levels.WARN)
	end
	-- The bundled gzip plugin is disabled in init.lua (startup time), so decompress here.
	vim.system({ "gzip", "-dc", archive.path }, { text = true }, function(out)
		vim.schedule(function()
			if out.code ~= 0 then
				return notice("Cannot read " .. archive.name, vim.log.levels.ERROR)
			end
			scratch(archive.name, vim.split(out.stdout:gsub("\n$", ""), "\n", { plain = true }))
		end)
	end)
end

---@param bytes integer
---@return string
local function human(bytes)
	return bytes >= 1048576 and ("%.1f MB"):format(bytes / 1048576) or ("%.1f KB"):format(bytes / 1024)
end

local function archives()
	local items = {}
	for _, a in ipairs(require("beast.log.rotate").archives()) do
		local stat = vim.uv.fs_stat(a.path)
		if stat then
			table.insert(items, { path = a.path, name = vim.fs.basename(a.path), size = stat.size, mtime = stat.mtime.sec, n = a.n })
		end
	end
	if #items == 0 then
		return notice("No archives")
	end
	table.sort(items, function(a, b)
		return a.n < b.n
	end)
	vim.ui.select(items, {
		prompt = "Log archives",
		format_item = function(a)
			return ("%-16s %9s  %s"):format(a.name, human(a.size), os.date("!%Y-%m-%d %H:%M UTC", a.mtime))
		end,
	}, function(choice)
		if choice then
			open_archive(choice)
		end
	end)
end

---@param name string lib name or "*"
---@param value string
local function set(name, value)
	local level = level_of(value)
	if not level then
		return notice("unknown level: " .. value, vim.log.levels.WARN)
	end
	require("beast.log").set_level(name, level)
	notice(("%s level = %s"):format(name, LEVEL_NAMES[level + 1]))
end

---@param args string[]
function M.run(args)
	if args[1] == "archives" then
		archives()
	elseif args[1] == "set" then
		if #args ~= 3 then
			return notice("usage: :BeastLog set <lib|*> <level>", vim.log.levels.WARN)
		end
		set(args[2], args[3])
	else
		view(args)
	end
end

---@param line string the command line so far
---@return string[]
function M.complete(line)
	local words = vim.split(line, "%s+", { trimempty = true }) -- words[1] is the command
	local partial = line:match("%s$") and "" or words[#words]
	local done = #words - 1 - (partial == "" and 0 or 1) -- arguments already finished
	local libs = require("beast.log").names()
	local candidates
	if words[2] == "set" and done >= 1 then
		candidates = done == 1 and vim.list_extend({ "*" }, libs) or (done == 2 and LEVEL_NAMES or {})
	elseif done == 0 then
		candidates = vim.list_extend({ "archives", "set", "level=", "pid=" }, libs)
	else
		candidates = vim.list_extend({ "level=", "pid=" }, libs)
	end
	if partial:match("^level=") then
		candidates = vim.tbl_map(function(name)
			return "level=" .. name
		end, LEVEL_NAMES)
	end
	return vim.tbl_filter(function(c)
		return vim.startswith(c, partial)
	end, candidates)
end

return M
