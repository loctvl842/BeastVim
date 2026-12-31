--- Draws, at redraw time, what depends on the width of the window. Only overlays, and ephemeral:
--- nothing here changes where a line wraps. Runs inside a decoration provider: no logging.
local api = vim.api

---@type table<string, fun(ns: integer, buf: integer, row: integer, spot: Beast.Markdown.Spot, width: integer)>
local painters = {}

---@param ns integer
---@param buf integer
---@param row integer
---@param col integer screen column in the text area
---@param chunks [string, string][]
local function overlay(ns, buf, row, col, chunks)
	api.nvim_buf_set_extmark(buf, ns, row, 0, { virt_text = chunks, virt_text_win_col = col, ephemeral = true, priority = 200 })
end

function painters.rule(ns, buf, row, spot, width)
	overlay(ns, buf, row, spot.col, { { ("─"):rep(math.floor(width / 2)), "BeastMarkdownBorder" } })
end

function painters.margin(ns, buf, row, spot, width)
	-- only where no text is: a longer line keeps its background to the edge
	if spot.text <= width - 2 then
		overlay(ns, buf, row, width - 2, { { "  ", "BeastMarkdownCodeGap" } })
	end
end

function painters.label(ns, buf, row, spot, width)
	local chunks = { { spot.label, "BeastMarkdownCodeLabel" } }
	if spot.extra ~= "" then
		chunks[#chunks + 1] = { " " .. spot.extra, "BeastMarkdownCodeExtra" }
	end
	local used = 0
	for _, chunk in ipairs(chunks) do
		used = used + vim.fn.strdisplaywidth(chunk[1])
	end
	-- one column of padding inside the margin
	overlay(ns, buf, row, math.max(0, width - 3 - used), chunks)
end

---@param ns integer
---@param win integer
---@param buf integer
---@param spots table<integer, Beast.Markdown.Spot[]>
---@param first integer
---@param last integer
return function(ns, win, buf, spots, first, last)
	local width
	for row = first, last do
		for _, spot in ipairs(spots[row] or {}) do
			width = width or api.nvim_win_get_width(win) - vim.fn.getwininfo(win)[1].textoff
			painters[spot.kind](ns, buf, row, spot, width)
		end
	end
end
