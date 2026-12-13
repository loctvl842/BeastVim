-- Builds the `format_func` of one lib's `vim.log` logger.
--
-- Entry shape: `2026-12-10T08:12:03.412Z pid=8123 W finder  picker.lua:88  message  k=v`.
--
-- `vim.log` only decides whether an entry is wanted (its level filter) and calls this function.
-- The entry is written here and `nil` is returned, so `vim.log` never opens or writes the file.
-- That matters for two reasons. Several nvim processes append to the same file and `vim.log` takes
-- no lock: it writes through C stdio, so an entry stays whole only while it fits the 4096-byte
-- stdio buffer, while one `write()` on an O_APPEND fd is atomic at any size (measured up to 2 MB):
-- errors with tracebacks are never cut, only `max_entry` is a hard limit. And `vim.log` writes a
-- local-time "[START] ... logging initiated" line every time it opens a file, one per lib, which
-- has no place in a UTC log.

local config = require("beast.libs.log.config")

local uv = vim.uv

local M = {}

local LETTER = { [0] = "T", "D", "I", "W", "E" }
local MARKER = "...[truncated]\n"
local BARE = "^[%w_%.%-/:@,+]+$" -- values matching this are not quoted

local pid = uv.os_getpid()

local fd ---@type integer? the O_APPEND fd every entry is written through, opened on the first one
local shown = {} ---@type table<string, string> chunk source -> path shown in the entry
local windows = {} ---@type table<string, { start: number, count: integer, dropped: integer, name: string, level: integer, src: string, line: integer }>
local stamp_sec, stamp_prefix ---@type integer?, string?

---@param v any
---@return string
local function inline(v)
	return vim.inspect(v, { newline = " ", indent = "" })
end

---Continuation lines (tracebacks) start with a tab, so a filter can keep them with their entry.
---@param s string
---@return string
local function continued(s)
	return (s:gsub("\n", "\n\t"))
end

---@param v any
---@return string
local function value(v)
	local t = type(v)
	if t == "string" then
		return v:match(BARE) and v or ('"' .. continued((v:gsub("\\", "\\\\"):gsub('"', '\\"'))) .. '"')
	elseif t == "table" then
		return inline(v)
	end
	return tostring(v)
end

---@param ctx table
---@return string
local function pairs_text(ctx)
	local keys = {}
	for k in pairs(ctx) do
		keys[#keys + 1] = k
	end
	table.sort(keys, function(a, b)
		return tostring(a) < tostring(b)
	end)
	local parts = {}
	for _, k in ipairs(keys) do
		parts[#parts + 1] = tostring(k) .. "=" .. value(ctx[k])
	end
	return table.concat(parts, " ")
end

---@return string
local function timestamp()
	local sec, usec = uv.gettimeofday()
	if sec ~= stamp_sec then
		stamp_sec, stamp_prefix = sec, os.date("!%Y-%m-%dT%H:%M:%S", sec)
	end
	return string.format("%s.%03dZ", stamp_prefix, math.floor(usec / 1000))
end

---Where the call came from: the path relative to the config directory, else the file name. A C
---frame (`pcall(log.warn, ...)`) or a chunk without a file shows as `?` or its chunk name.
---@param info debuginfo?
---@return string
local function display(info)
	if not info or info.what == "C" then
		return "?"
	end
	local source = info.source
	local kind = source:sub(1, 1)
	if kind == "=" then
		return source:sub(2)
	elseif kind ~= "@" then
		return info.short_src -- load("...") chunk: `source` is the code itself
	end
	local hit = shown[source]
	if hit then
		return hit
	end
	local path, root = source:sub(2), config.root
	hit = path:sub(1, #root) == root and path:sub(#root + 1) or (path:match("[^/]+$") or path)
	shown[source] = hit
	return hit
end

---@return string
local function build(level, name, src, line, msg, ctx, ...)
	local out = string.format(
		"%s pid=%d %s %-7s %s:%d  %s",
		timestamp(),
		pid,
		LETTER[level],
		name,
		src,
		line,
		type(msg) == "string" and continued(msg) or inline(msg)
	)
	if type(ctx) == "table" then
		local text = pairs_text(ctx)
		if text ~= "" then
			out = out .. "  " .. text
		end
	elseif ctx ~= nil then
		out = out .. "  " .. inline(ctx)
	end
	for i = 1, select("#", ...) do
		out = out .. "  " .. inline((select(i, ...)))
	end
	return out .. "\n"
end

---One write() on an O_APPEND fd: the entry stays whole next to other processes appending.
---@param entry string
local function append(entry)
	fd = fd or uv.fs_open(config.path, "a", 420)
	if fd then
		uv.fs_write(fd, entry, -1)
	end
end

---Spam control: a call site may write `spam.burst` entries per `spam.window_ms`; the rest are
---dropped and counted.
---@return boolean admitted
---@return integer? dropped dropped in the window that just ended, to be reported
local function admit(key, name, level, src, line)
	local spam = config.spam
	if spam.burst <= 0 then
		return true
	end
	local now = uv.hrtime() / 1e6
	local w = windows[key]
	if not w then
		windows[key] = { start = now, count = 1, dropped = 0 }
		return true
	end
	if now - w.start >= spam.window_ms then
		local dropped = w.dropped
		w.start, w.count, w.dropped = now, 1, 0
		return true, dropped
	end
	if w.count < spam.burst then
		w.count = w.count + 1
		return true
	end
	if w.dropped == 0 then
		w.name, w.level, w.src, w.line = name, level, src, line
	end
	w.dropped = w.dropped + 1
	return false
end

---@param name string lib name shown in every entry
---@return fun(min_level: integer, level: integer, ...): string?
function M.new(name)
	return function(min_level, level, msg, ctx, ...)
		if level < min_level then
			return nil
		end
		-- 1 = this function, 2 = the vim.log writer, 3 = the lib's call. A tail call
		-- (`return log.warn(...)`) removes the lib's frame: the site shown is then its caller.
		local info = debug.getinfo(3, "Sl")
		local src, line = display(info), info and info.what ~= "C" and info.currentline or 0
		local key = name .. ":" .. src .. ":" .. line
		local admitted, dropped = admit(key, name, level, src, line)
		if not admitted then
			return nil
		end
		local out = build(level, name, src, line, msg, ctx, ...)
		if dropped and dropped > 0 then
			out = build(level, name, src, line, "suppressed", { key = key, dropped = dropped }) .. out
		end
		if #out > config.max_entry then
			out = out:sub(1, config.max_entry - #MARKER) .. MARKER
		end
		append(out)
		return nil
	end
end

---Write the "suppressed" summary of every call site still holding dropped entries (VimLeavePre).
function M.flush()
	for key, w in pairs(windows) do
		if w.dropped > 0 then
			append(build(w.level, w.name, w.src, w.line, "suppressed", { key = key, dropped = w.dropped }))
			w.dropped = 0
		end
	end
end

---Forget all state: spam windows, display paths, the fd. Called by `Log.setup`.
function M.reset()
	if fd then
		uv.fs_close(fd)
		fd = nil
	end
	windows = {}
	shown = {}
end

return M
