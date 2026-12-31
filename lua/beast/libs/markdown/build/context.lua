--- What the builders share: the buffer text and the list of marks.
---@alias Beast.Markdown.Mark { [1]: integer, [2]: integer, [3]: vim.api.keyset.set_extmark }

---@class Beast.Markdown.Context
---@field buf integer
---@field width? integer
---@field lines string[]
---@field marks Beast.Markdown.Mark[]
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

return Context
