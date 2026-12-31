---Split-window resize animator built on `animate.tween`.
---Single-flight: a new run() cancels the in-flight tween and starts fresh from
---current widths (smooth redirect, no jump-back).
local config = require("beast.libs.window.config")
local layout = require("beast.libs.window.layout")
local tween_core = require("beast.libs.animate")
local win = require("beast.libs.window.win")
local api = vim.api

local M = {}

---@type {running:boolean, cancelled?:boolean}|nil
local current

local function round(n)
	return math.floor(n + 0.5)
end

local function resolve_easing(e)
	if type(e) == "function" then
		return e
	end
	return tween_core.easings[e] or tween_core.easings.ease_in_out
end

---@param data Beast.Window.WinResizeData[]
---@param on_done? fun()
function M.run(data, on_done)
	if vim.tbl_isempty(data) then
		if on_done then
			on_done()
		end
		return
	end

	if current then
		current.running = false
	end

	local entries = {}
	for _, d in ipairs(data) do
		if win.is_valid(d.winid) then
			local e = { winid = d.winid }
			if d.width then
				e.w0 = api.nvim_win_get_width(d.winid)
				e.dw = d.width - e.w0
			end
			if d.height then
				e.h0 = api.nvim_win_get_height(d.winid)
				e.dh = d.height - e.h0
			end
			entries[#entries + 1] = e
		end
	end

	---Sizes at progress `k` of the way from the current ones to the target.
	---@return Beast.Window.WinResizeData[]
	local function sizes_at(k)
		local out = {}
		for i, e in ipairs(entries) do
			out[i] = {
				winid = e.winid,
				width = e.dw and e.w0 + round(k * e.dw),
				height = e.dh and e.h0 + round(k * e.dh),
			}
		end
		return out
	end

	local handle = { running = true }
	current = handle
	local ease = resolve_easing(config.animation.easing)
	local columns, lines = vim.o.columns, vim.o.lines

	tween_core.tween(config.animation.duration or 150, function(t)
		if not handle.running then
			return false
		end
		-- not every resize goes through an autocmd of this lib
		if columns ~= vim.o.columns or lines ~= vim.o.lines then
			M.abort()
			return false
		end
		layout.apply(sizes_at(ease(t)))
	end, function()
		if not handle.cancelled then
			layout.apply(sizes_at(1))
		end
		handle.running = false
		if current == handle then
			current = nil
		end
		if on_done then
			on_done()
		end
	end)
end

---Drop the running animation where it is: its target sizes no longer fit the editor.
function M.cancel()
	if current then
		current.cancelled = true
		M.finish()
	end
end

---The editor was resized under a running animation: end it on equal splits.
function M.abort()
	if current then
		M.cancel()
		layout.apply(layout.equalize_wins())
	end
end

---Stop the running animation and jump to its target sizes on the next frame.
function M.finish()
	if current then
		current.running = false
		current = nil
	end
end

return M
