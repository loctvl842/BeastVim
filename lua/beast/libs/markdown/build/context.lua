--- What the builders share: the buffer text and the list of marks.
---@alias Beast.Markdown.Mark { [1]: integer, [2]: integer, [3]: vim.api.keyset.set_extmark }
---@class Beast.Markdown.Spot
---@field kind string
---@field col integer screen column in the text area
---@field text? integer `margin`: display width of the line
---@field label? string
---@field extra? string

---@class Beast.Markdown.Context
---@field buf integer
---@field width? integer
---@field lines string[]
---@field marks Beast.Markdown.Mark[]
---@field spots table<integer, Beast.Markdown.Spot[]> per row, what depends on the window's width
---@field callouts { first: integer, last: integer, col: integer, hl: string }[]
local Context = {}
Context.__index = Context

---@param buf integer
---@param opts { width?: integer }
---@return Beast.Markdown.Context
function Context.new(buf, opts)
	return setmetatable({
		buf = buf,
		width = opts.width,
		lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false),
		marks = {},
		spots = {},
		callouts = {},
	}, Context)
end

---@param row integer 0-based
---@return string
function Context:line(row)
	return self.lines[row + 1] or ""
end

---@param row integer
---@param col integer
---@param opts vim.api.keyset.set_extmark
function Context:add(row, col, opts)
	self.marks[#self.marks + 1] = { row, col, opts }
end

---Hide `[col, end_col)`, or show the single cell `cchar` in its place.
---@param row integer
---@param col integer
---@param end_col integer
---@param cchar? string
---@param hl? string color of `cchar`
function Context:conceal(row, col, end_col, cchar, hl)
	self:add(row, col, { end_col = end_col, conceal = cchar or "", hl_group = hl })
end

---Show `chunks` before the byte `col`, taking room in the line.
---@param row integer
---@param col integer
---@param chunks [string, string][]
function Context:inline(row, col, chunks)
	self:add(row, col, { virt_text = chunks, virt_text_pos = "inline" })
end

---@param row integer
---@param col integer
---@param end_row integer
---@param end_col integer
---@param hl string
---@param priority integer above treesitter's 100
function Context:highlight(row, col, end_row, end_col, hl, priority)
	self:add(row, col, { end_row = end_row, end_col = end_col, hl_group = hl, priority = priority })
end

---Something drawn per window at redraw time (see paint.lua).
---@param row integer
---@param spot Beast.Markdown.Spot
function Context:spot(row, spot)
	self.spots[row] = self.spots[row] or {}
	table.insert(self.spots[row], spot)
end

return Context
