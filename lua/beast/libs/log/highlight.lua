-- Highlights log lines in windows showing a buffer of filetype "beastlog".
--
-- A decoration provider paints only the lines about to be drawn, so a multi-MB beast.log costs the
-- same as a short one. It is registered on the first "beastlog" buffer, not at startup.
--
--   2026-12-13T02:09:00.501Z pid=2118 W finder  picker.lua:88  source failed  code=128
--   ^time                    ^pid     ^lvl ^lib  ^source          ^message       ^key ^value
--   <tab>continuation lines (tracebacks) and the [START] lines older versions of beast.log contain are dimmed whole

local M = {}

local ns = vim.api.nvim_create_namespace("beast.log.highlight")
local HEAD = 400 -- bytes of a line that are parsed: entries can be 100 KB, the header is not
local KEY_PRIORITY = 4200 -- above the default extmark priority (4096) of the value span
local LEVEL = { T = "BeastLogTrace", D = "BeastLogDebug", I = "BeastLogInfo", W = "BeastLogWarn", E = "BeastLogError" }

---@alias Beast.Log.Span { [1]: integer, [2]: integer|false, [3]: string, [4]: integer? } from (1-based), to (exclusive; false = end of line), group, priority

---Where the parts of one log line are. Pure: the provider turns the spans into extmarks.
---@param text string the line, or at least its first HEAD bytes
---@return Beast.Log.Span[]
function M.spans(text)
	if text:sub(1, 1) == "\t" or text:match("^%[START%]") then
		return { { 1, false, "BeastLogContinuation" } }
	end
	local ts_e, pid_s, pid_e, lvl_s, letter, lib_s, lib_e, src_s, src_e, msg_s =
		text:match("^%S+()%s+()pid=%d+()%s+()(%a)%s+()%S+()%s+().-:%d+()%s%s()")
	if not ts_e then
		return {}
	end
	local spans = { { 1, ts_e, "BeastLogTime" }, { pid_s, pid_e, "BeastLogPid" }, { lib_s, lib_e, "BeastLogLib" }, { src_s, src_e, "BeastLogSource" } }
	if LEVEL[letter] then
		table.insert(spans, { lvl_s, lvl_s + 1, LEVEL[letter] })
	end
	local rest = text:sub(msg_s)
	local ctx_at = rest:find("  ", 1, true) -- the message is followed by two spaces and the context
	if (ctx_at and rest:sub(1, ctx_at - 1) or rest) == "suppressed" then
		table.insert(spans, { msg_s, msg_s + #"suppressed", "BeastLogSuppressed" })
	end
	if ctx_at then
		local base = msg_s + ctx_at + 1 -- index in `text` of the first context character
		-- The whole context is "value" colored; the keys on top of it win through their priority.
		table.insert(spans, { base, false, "BeastLogValue" })
		for from, to in rest:sub(ctx_at + 2):gmatch("()[%w_]+()=") do
			table.insert(spans, { base + from - 1, base + to - 1, "BeastLogKey", KEY_PRIORITY })
		end
	end
	return spans
end

local attached = false

---Register the provider and the highlight groups. Idempotent.
function M.attach()
	if attached then
		return
	end
	attached = true
	require("beast").apply_highlights("beast.libs.log.highlights")
	vim.api.nvim_set_decoration_provider(ns, {
		on_win = function(_, _, buf)
			return vim.bo[buf].filetype == "beastlog"
		end,
		on_line = function(_, _, buf, row)
			local text = vim.api.nvim_buf_get_text(buf, row, 0, row, HEAD, {})[1]
			for _, span in ipairs(M.spans(text)) do
				local opts = { hl_group = span[3], ephemeral = true, strict = false, priority = span[4] }
				if span[2] then
					opts.end_col = span[2] - 1
				else
					opts.end_row, opts.end_col = row + 1, 0
				end
				vim.api.nvim_buf_set_extmark(buf, ns, row, span[1] - 1, opts)
			end
		end,
	})
end

return M
