--- The arithmetic of a table that does not fit: how wide each column gets, and where the text of a
--- cell breaks. Pure.
local M = {}

-- tabs are turned into blanks first, so this is the display width
local width_of = vim.api.nvim_strwidth

---@alias Beast.Markdown.Chunk [string, string|string[]?] text, and its highlight group or groups, lowest first

-- a wide column is not made narrower than this
local MIN = 5

--- Share `room` among the columns of `wanted`, by the square root of each: a column with ten times
--- the text gets about three times the room, so a long one does not squeeze its neighbors away.
---@param natural integer[]
---@param columns integer[] indexes into `natural`
---@param room integer
---@return table<integer, number>
local function shares(natural, columns, room)
	local sum = 0
	for _, i in ipairs(columns) do
		sum = sum + math.sqrt(natural[i])
	end
	local out = {}
	for _, i in ipairs(columns) do
		out[i] = room * math.sqrt(natural[i]) / sum
	end
	return out
end

--- Settle the columns `accept` picks at the width it gives, and take them out of `open`.
---@return boolean settled whether any column was
local function settle(open, widths, accept)
	local settled = false
	for index = #open, 1, -1 do
		local width = accept(open[index])
		if width then
			widths[table.remove(open, index)] = width
			settled = true
		end
	end
	return settled
end

--- The width of each column so that all of them take `room` cells.
---@param natural integer[] width of the widest cell of each column
---@param room integer cells for text, borders and padding already taken off
---@return integer[]? widths nil when some column cannot have 5 cells (or all it needs, if less)
function M.widths(natural, room)
	local needed, open, widths = 0, {}, {}
	for i, width in ipairs(natural) do
		needed = needed + math.min(width, MIN)
		open[i] = i
	end
	-- stylua: ignore
	if needed > room then return nil end

	local function left()
		local used = 0
		for _, width in pairs(widths) do
			used = used + width
		end
		return room - used
	end

	-- short columns first: whatever fits in an equal part stays whole
	local fair
	repeat
		fair = left() / #open
	until not settle(open, widths, function(i)
		return natural[i] <= fair and natural[i] or nil
	end)
	-- then the long ones, until no share is under the minimum or over what the column needs
	local share
	repeat
		share = shares(natural, open, left())
	until not settle(open, widths, function(i)
			if share[i] < MIN then
				return MIN
			end
		end) and not settle(open, widths, function(i)
			return share[i] >= natural[i] and natural[i] or nil
		end)

	local spare = left()
	for _, i in ipairs(open) do
		widths[i] = math.floor(share[i])
		spare = spare - widths[i]
	end
	-- what rounding down left over, one cell each to those that lost the most
	table.sort(open, function(a, b)
		local lost_a, lost_b = share[a] % 1, share[b] % 1
		return lost_a > lost_b or (lost_a == lost_b and a < b)
	end)
	for _, i in ipairs(open) do
		if spare > 0 then
			widths[i], spare = widths[i] + 1, spare - 1
		end
	end
	return widths
end

--- The words of `chunks`, each with the blanks before it. A word can be made of several chunks.
---@param chunks Beast.Markdown.Chunk[]
---@return { gap: Beast.Markdown.Chunk[], pieces: Beast.Markdown.Chunk[], width: integer }[]
local function words(chunks)
	local out, word = {}, nil
	for _, chunk in ipairs(chunks) do
		for blanks, text in chunk[1]:gsub("\t", " "):gmatch("( *)([^ ]*)") do
			if blanks ~= "" or not word then
				if not word or #word.pieces > 0 then
					word = { gap = {}, pieces = {}, width = 0 }
					out[#out + 1] = word
				end
				if blanks ~= "" then
					word.gap[#word.gap + 1] = { blanks, chunk[2] }
				end
			end
			if text ~= "" then
				word.pieces[#word.pieces + 1] = { text, chunk[2] }
				word.width = word.width + width_of(text)
			end
		end
	end
	return out
end

--- Add `text` to the last line, starting new ones where it does not fit.
local function split_into(lines, text, groups, width)
	local line, part = lines[#lines], ""
	-- the usual case: all of it fits, and no character has to be looked at
	local whole = width_of(text)
	if line.width + whole <= width then
		line.chunks[#line.chunks + 1] = { text, groups }
		line.width = line.width + whole
		return
	end
	local function flush()
		if part ~= "" then
			line.chunks[#line.chunks + 1] = { part, groups }
			part = ""
		end
	end
	for _, char in ipairs(vim.fn.split(text, "\\zs")) do
		local cells = width_of(char)
		if line.width + cells > width and line.width > 0 then
			flush()
			line = { chunks = {}, width = 0 }
			lines[#lines + 1] = line
		end
		part, line.width = part .. char, line.width + cells
	end
	flush()
end

--- Break `chunks` into lines of at most `width` cells: between words, inside one only when it is
--- longer than a line.
---@param chunks Beast.Markdown.Chunk[]
---@param width integer
---@return { chunks: Beast.Markdown.Chunk[], width: integer }[]
function M.wrap(chunks, width)
	local lines = { { chunks = {}, width = 0 } }
	for _, word in ipairs(words(chunks)) do
		local line = lines[#lines]
		local gap = 0
		for _, blank in ipairs(word.gap) do
			gap = gap + #blank[1]
		end
		if #word.pieces > 0 then
			if line.width > 0 and line.width + gap + word.width > width then
				lines[#lines + 1] = { chunks = {}, width = 0 }
			elseif line.width > 0 then
				vim.list_extend(line.chunks, word.gap)
				line.width = line.width + gap
			end
			for _, piece in ipairs(word.pieces) do
				split_into(lines, piece[1], piece[2], width)
			end
		end
	end
	return lines
end

return M
