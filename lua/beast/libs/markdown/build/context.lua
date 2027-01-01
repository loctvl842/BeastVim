--- What the builders share: the buffer text and the list of marks.
---@alias Beast.Markdown.Mark { [1]: integer, [2]: integer, [3]: vim.api.keyset.set_extmark }
---@class Beast.Markdown.Spot
---@field kind string
---@field col integer screen column in the text area
---@field label? string
---@field extra? string

---@class Beast.Markdown.Context
---@field buf integer
---@field width? integer
---@field lines string[]
---@field marks (Beast.Markdown.Mark|false)[] `false`: dropped again
---@field spots table<integer, Beast.Markdown.Spot[]> per row, what depends on the window's width
---@field callouts { first: integer, last: integer, col: integer, hl: string }[]
---@field private by_row table<integer, integer[]> indexes in `marks` of the marks that change a row's width
---@field text_marks integer how many of the first marks come from the text inside blocks
---@field inline_trees table<integer, TSTree> the trees of that text
---@field private lists table<string, Beast.Markdown.List>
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
		by_row = {},
		text_marks = 0,
		inline_trees = {},
		lists = {},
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
	if opts.conceal or opts.virt_text_pos == "inline" then
		self.by_row[row] = self.by_row[row] or {}
		table.insert(self.by_row[row], #self.marks)
	end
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

---Make the marks on the rows `first` to `last` hide nothing: each hidden character shows as a blank
---(or the character the mark puts there) in its place. Neovim scrolls an unwrapped line sideways as if
---hidden characters were still there, so a line that has to stay under others cannot hide any.
---@param first integer
---@param last integer
function Context:keep_columns(first, last)
	for row = first, last do
		local line = self:line(row)
		for _, index in ipairs(vim.list_extend({}, self.by_row[row] or {})) do
			local _, col, opts = unpack(self.marks[index])
			local chars = opts.conceal and vim.fn.split(line:sub(col + 1, opts.end_col), "\\zs") or {}
			if #chars > 0 then
				local at = col + #chars[1]
				opts.end_col, opts.conceal = at, opts.conceal ~= "" and opts.conceal or " "
				for i = 2, #chars do
					self:conceal(row, at, at + #chars[i], " ")
					at = at + #chars[i]
				end
			end
		end
	end
end

---Display width of `[col, end_col)` of a row, as the marks added so far leave it.
---@param row integer
---@param col integer
---@param end_col integer
---@return integer
function Context:width_of(row, col, end_col)
	local line = self:line(row)
	local width = vim.fn.strdisplaywidth(line:sub(col + 1, end_col))
	for _, index in ipairs(self.by_row[row] or {}) do
		local _, at, opts = unpack(self.marks[index])
		if at >= col and at < end_col then
			if opts.conceal then
				width = width - vim.fn.strdisplaywidth(line:sub(at + 1, opts.end_col)) + vim.fn.strdisplaywidth(opts.conceal)
			else
				for _, chunk in ipairs(opts.virt_text) do
					width = width + vim.fn.strdisplaywidth(chunk[1])
				end
			end
		end
	end
	return width
end

---Take the marks of the text inside the rows `first` to `last` out: those rows are shown as written,
---or drawn again from what is returned.
---@param first integer
---@param last integer
---@return table<integer, Beast.Markdown.Mark[]> per row
function Context:take_text(first, last)
	local taken = {}
	for row = first, last do
		local kept = {}
		for _, index in ipairs(self.by_row[row] or {}) do
			if index > self.text_marks then
				kept[#kept + 1] = index
			end
		end
		self.by_row[row] = kept
	end
	for index = 1, self.text_marks do
		local mark = self.marks[index]
		if mark and mark[1] >= first and mark[1] <= last then
			taken[mark[1]] = taken[mark[1]] or {}
			table.insert(taken[mark[1]], mark)
			self.marks[index] = false
		end
	end
	return taken
end

---@class Beast.Markdown.List
---@field index table<string, integer> node id of each item to its place, from 0
---@field base? integer number of the first item; nil for a bullet list
---@field depth integer numbered lists around it

---The facts of a list, built once.
---@param node TSNode
---@param read fun(ctx: Beast.Markdown.Context, node: TSNode): Beast.Markdown.List
---@return Beast.Markdown.List
function Context:list(node, read)
	local info = self.lists[node:id()]
	if not info then
		info = read(self, node)
		self.lists[node:id()] = info
	end
	return info
end

---Something drawn per window at redraw time (see paint.lua).
---@param row integer
---@param spot Beast.Markdown.Spot
function Context:spot(row, spot)
	self.spots[row] = self.spots[row] or {}
	table.insert(self.spots[row], spot)
end

return Context
