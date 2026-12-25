--- A logo is a text drawing: every character that is not a space is "ink", spaces are never lit.
--- Pure functions only (no windows, no timers), so the whole fill behavior is testable without a UI.
local M = {}

---@class Beast.Packer.Logo.Cell
---@field row integer 1-based line of the drawing
---@field col integer 1-based character column
---@field byte integer 0-based byte offset of the character in its line
---@field len integer byte length of the character

---@class Beast.Packer.Logo
---@field rows string[] the lines, trailing spaces and trailing blank lines removed
---@field width integer widest line, in characters
---@field height integer number of lines
---@field cells Beast.Packer.Logo.Cell[] the ink, in reading order
---@field n integer number of ink cells
---@field sorted? Beast.Packer.Logo.Cell[] cache of `order`

--- Room `pick` keeps free around the drawing: a small side margin, and 10 rows (3 above, percent, caption,
--- wish and hint below) plus the command line.
local PAD_COLS = 4
local PAD_ROWS = 11

---@param text string?
---@return Beast.Packer.Logo? logo
---@return string? err
function M.parse(text)
	if type(text) ~= "string" then
		return nil, "no input"
	end
	if text:find("\t", 1, true) then
		return nil, "tab character"
	end
	local rows = vim.split(text, "\n", { plain = true })
	for i, row in ipairs(rows) do
		rows[i] = row:gsub("%s+$", "")
	end
	while #rows > 0 and rows[#rows] == "" do
		rows[#rows] = nil
	end
	local width, cells = 0, {}
	for r, row in ipairs(rows) do
		local chars = vim.fn.strchars(row)
		if vim.fn.strdisplaywidth(row) ~= chars then
			return nil, "character that is not one cell wide on line " .. r
		end
		width = math.max(width, chars)
		if row ~= "" then
			local starts = vim.str_utf_pos(row)
			for c, start in ipairs(starts) do
				local stop = starts[c + 1] or (#row + 1)
				if row:sub(start, start) ~= " " then
					table.insert(cells, { row = r, col = c, byte = start - 1, len = stop - start })
				end
			end
		end
	end
	if #cells == 0 then
		return nil, "no ink"
	end
	return { rows = rows, width = width, height = #rows, cells = cells, n = #cells }
end

--- Middle of the rectangle that encloses the ink (blank margins do not move it).
---@param logo Beast.Packer.Logo
---@return number row
---@return number col
function M.center(logo)
	local r1, r2, c1, c2 = math.huge, -math.huge, math.huge, -math.huge
	for _, cell in ipairs(logo.cells) do
		r1, r2 = math.min(r1, cell.row), math.max(r2, cell.row)
		c1, c2 = math.min(c1, cell.col), math.max(c2, cell.col)
	end
	return (r1 + r2) / 2, (c1 + c2) / 2
end

--- The ink cells, nearest to the middle first. A row counts double: a terminal cell is about twice as tall as wide.
--- Ties go to the upper row, then the left column. Computed once per logo.
---@param logo Beast.Packer.Logo
---@return Beast.Packer.Logo.Cell[]
function M.order(logo)
	if logo.sorted then
		return logo.sorted
	end
	local cr, cc = M.center(logo)
	local function dist(cell)
		return (cell.col - cc) ^ 2 + (2 * (cell.row - cr)) ^ 2
	end
	local sorted = vim.deepcopy(logo.cells)
	table.sort(sorted, function(a, b)
		local da, db = dist(a), dist(b)
		if da ~= db then
			return da < db
		end
		if a.row ~= b.row then
			return a.row < b.row
		end
		return a.col < b.col
	end)
	logo.sorted = sorted
	return sorted
end

--- How many ink cells are lit at `shown` percent.
---@param logo Beast.Packer.Logo
---@param shown number 0..100
---@return integer
function M.lit_count(logo, shown)
	return math.max(0, math.min(logo.n, math.floor(logo.n * shown / 100 + 0.5)))
end

--- The largest drawing that fits the terminal together with its window (width AND height), or nil.
---@param logos Beast.Packer.Logo[]
---@param columns integer
---@param lines integer
---@return Beast.Packer.Logo?
function M.pick(logos, columns, lines)
	local best
	for _, logo in ipairs(logos) do
		if logo.width + PAD_COLS <= columns and logo.height + PAD_ROWS <= lines then
			if not best or logo.width * logo.height > best.width * best.height then
				best = logo
			end
		end
	end
	return best
end

return M
