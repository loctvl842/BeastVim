-- Log: one shared, rotated log file for all of BeastVim, on top of nvim 0.13 `vim.log`.
--
-- Core, not a lib: `beast.setup` publishes `_G.Log` and runs `Log.setup` before anything else, so
-- any module may use it at the top of its file.
--
--   local log = Log.get("finder")     -- once, at the top of the module (main thread)
--   log.warn("source failed", { src = src, code = code })
--
-- Every name gets its own `vim.log` logger (own level, own formatter) but they all use the name
-- "beast", so they append to the same `beast.log`. Message and context conventions:
-- DEVELOPMENT.md, "Logging message convention".

local config = require("beast.log.config")
local format = require("beast.log.format")

---@class Beast.Log
local M = {}

---Name of the logger the log's own lines (rotated, BEAST_LOG problems) are written under.
local NAME = "log"

---Name of the logger the session `start` line is written under: it is BeastVim's, not the log's.
local BEAST = "beast"

local levels = vim.log.levels

local function noop() end

---What `get` returns when the log file cannot be written: same surface as `vim.Log`, writes nothing.
---@type vim.Log
local NOOP = { level = levels.OFF, trace = noop, debug = noop, info = noop, warn = noop, error = noop } ---@diagnostic disable-line: missing-fields

local loggers = {} ---@type table<string, vim.Log>
local runtime = {} ---@type table<string, integer> per-lib override set at runtime
local runtime_all ---@type integer? set at runtime for every lib
local disabled = false

---@param name string
---@return integer
local function resolve(name)
	return runtime[name] or runtime_all or config.level_for(name)
end

---Short revision of the config repo, read straight from .git (no process is started).
---@return string
local function git_sha()
	local function read(path)
		local f = io.open(path, "r")
		local text = f and f:read("*a")
		if f then
			f:close()
		end
		return text
	end
	local git = config.root .. ".git/"
	local head = read(git .. "HEAD")
	if not head then
		return "unknown"
	end
	local ref = head:match("^ref: (%S+)")
	if not ref then
		return head:sub(1, 7)
	end
	local sha = read(git .. ref)
	if not sha then
		local packed = read(git .. "packed-refs")
		sha = packed and (packed .. "\n"):match("(%x+) " .. vim.pesc(ref) .. "\n")
	end
	return sha and sha:sub(1, 7) or "unknown"
end

---Run `fn` once the UI is up (now, when setup runs late).
---@param group integer
---@param fn fun()
local function after_enter(group, fn)
	if vim.v.vim_did_enter == 1 then
		return vim.schedule(fn)
	end
	vim.api.nvim_create_autocmd("VimEnter", {
		group = group,
		once = true,
		callback = function()
			vim.schedule(fn)
		end,
	})
end

---Can beast.log be appended to?
---@return boolean
local function writable()
	pcall(vim.fn.mkdir, config.dir, "p")
	local fd = vim.uv.fs_open(config.path, "a", 420)
	if not fd then
		return false
	end
	vim.uv.fs_close(fd)
	return true
end

---Names of the libs that have a logger, sorted.
---@return string[]
function M.names()
	local names = vim.tbl_keys(loggers)
	table.sort(names)
	return names
end

---Is logging switched off because beast.log cannot be written?
---@return boolean
function M.is_disabled()
	return disabled
end

---@param opts? Beast.Log.Config
function M.setup(opts)
	config.setup(opts)
	format.reset()
	runtime, runtime_all, disabled = {}, nil, false
	-- Libs keep the logger they got at load time: re-apply the levels in place instead of replacing them.
	for name, logger in pairs(loggers) do
		vim.log.set_level(logger, resolve(name))
	end

	local group = vim.api.nvim_create_augroup("BeastLog", { clear = true })
	vim.api.nvim_create_autocmd("VimLeavePre", {
		group = group,
		desc = "Write pending suppressed-entry summaries",
		callback = format.flush,
	})

	-- beast.log and its plain archives are "beastlog" however they are opened (:Beast log, :e, finder);
	-- the first such buffer registers the highlighter.
	vim.filetype.add({
		filename = { [config.path] = "beastlog" },
		pattern = { [vim.pesc(config.dir) .. "/beast%.log%-%d+"] = "beastlog" }, -- vim.filetype anchors it: no "$"
	})
	vim.api.nvim_create_autocmd("FileType", {
		group = group,
		pattern = "beastlog",
		callback = function(args)
			require("beast.log.highlight").attach() -- idempotent
			-- `q` quits the log, however it was opened: the window closes (unless it is the last one)
			-- and the buffer is deleted, so it does not linger in the buffer list.
			vim.keymap.set("n", "q", function()
				if #vim.api.nvim_tabpage_list_wins(0) > 1 then
					vim.cmd.close()
				end
				if vim.api.nvim_buf_is_valid(args.buf) then
					vim.api.nvim_buf_delete(args.buf, {})
				end
			end, { buffer = args.buf, nowait = true, silent = true, desc = "Quit the log" })
		end,
	})

	require("beast.command").register("log", {
		default = {
			desc = "Open beast.log: filter by lib, level=, pid=; archives; set <lib> <level>",
			run = function(args)
				require("beast.log.cmd").run(args)
			end,
			complete = function(args, lead)
				return require("beast.log.cmd").complete(args, lead)
			end,
		},
	})

	if not writable() then
		disabled = true
		vim.schedule(function()
			-- Toast is set up after Log, hence the schedule.
			if _G.Toast then
				Toast("Logging disabled: cannot write " .. config.path, vim.log.levels.WARN)
			end
		end)
		return
	end

	-- Created here, on the main thread: the rotation callbacks run in a fast event and cannot create it.
	local own, beast = M.get(NAME), M.get(BEAST)
	local invalid = config.env().invalid
	if #invalid > 0 then
		own.warn("ignored BEAST_LOG entries", { entries = table.concat(invalid, ",") })
	end

	local v = vim.version()
	local start = { nvim = ("%d.%d.%d"):format(v.major, v.minor, v.patch), sha = git_sha(), cwd = vim.uv.cwd() }
	beast.info("start", start)

	if config.rotate then
		after_enter(group, function()
			require("beast.log.rotate").run(own, function(rotated)
				if rotated then
					-- The live file was just emptied: begin it with this session's header.
					own.info("rotated", { archive = rotated.archive and rotated.archive:match("[^/]+$") or "none", bytes = rotated.bytes })
					beast.info("start", start)
				end
			end)
		end)
	end
end

---The logger of a lib. Call it once at the top of the lib, on the main thread: the first call for
---a name creates the logger, which `vim.log` does not allow inside a fast event.
---@param name string lib name, shown in every entry
---@return vim.Log
function M.get(name)
	if disabled then
		return NOOP
	end
	local logger = loggers[name]
	if not logger then
		logger = vim.log.new({ name = "beast", level = resolve(name), format_func = format.new(name) })
		loggers[name] = logger
	end
	return logger
end

---Change a lib's level for this session. `"*"` changes every lib, including ones not created yet.
---@param name string lib name, or "*"
---@param level string|integer trace, debug, info, warn, error, off, or a `vim.log.levels` value
---@return boolean ok false when `level` is not a level
function M.set_level(name, level)
	local value = config.to_level(level)
	if not value then
		return false
	end
	if name == "*" then
		runtime, runtime_all = {}, value
		for _, logger in pairs(loggers) do
			vim.log.set_level(logger, value)
		end
	else
		runtime[name] = value
		if loggers[name] then
			vim.log.set_level(loggers[name], value)
		end
	end
	return true
end

---Would a call at `level` be written? Use it to skip building expensive context.
---@param logger vim.Log
---@param level integer a `vim.log.levels` value
---@return boolean
function M.enabled(logger, level)
	return vim.log.get_level(logger) <= level
end

return M
