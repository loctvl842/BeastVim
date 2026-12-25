local M = {}

--- Compute a display tail for a buffer name, with smart handling for
--- URI-style names (e.g. "health://", "term://...", "fugitive://...").
---@param fullname string
---@return string
local function compute_tail(fullname)
	local tail = vim.fs.basename(fullname)
	if tail and tail ~= "" then
		return tail
	end

	if fullname ~= "" then
		local scheme, rest = fullname:match("^([%w%-_]+)://(.*)$")
		if scheme then
			if rest and rest ~= "" then
				local sub = rest:match("[^/]+$") or rest
				return scheme .. "://" .. sub
			end
			return scheme
		end
	end

	return "[No Name]"
end

--- Disambiguate the names of `buffers`: group by tail, then add the shortest unique parent prefix.
---@param buffers integer[]
---@param raw_names? table<integer, string>
---@return table<integer, string>
local function compute_names(buffers, raw_names)
	-- Group buffers by their tail filename
	local by_tail = {}
	local tails = {}
	for _, bufnr in ipairs(buffers) do
		local fullname = raw_names and raw_names[bufnr] or vim.api.nvim_buf_get_name(bufnr)
		local tail = compute_tail(fullname)
		tails[bufnr] = tail
		if not by_tail[tail] then
			by_tail[tail] = {}
		end
		table.insert(by_tail[tail], bufnr)
	end

	local result = {}
	for tail, group in pairs(by_tail) do
		if #group == 1 then
			result[group[1]] = tail
		else
			-- Disambiguate: find minimal parent prefix
			local paths = {}
			for _, bufnr in ipairs(group) do
				local fullpath = raw_names and raw_names[bufnr] or vim.api.nvim_buf_get_name(bufnr)
				paths[bufnr] = vim.split(fullpath, "/", { plain = true })
			end

			for _, bufnr in ipairs(group) do
				local parts = paths[bufnr]
				local depth = 2
				local found = false

				while depth <= #parts do
					local prefix = table.concat(vim.list_slice(parts, #parts - depth + 1, #parts), "/")
					local is_unique = true

					for _, other in ipairs(group) do
						if other ~= bufnr then
							local other_parts = paths[other]
							local other_prefix = table.concat(vim.list_slice(other_parts, #other_parts - depth + 1, #other_parts), "/")
							if prefix == other_prefix then
								is_unique = false
								break
							end
						end
					end

					if is_unique then
						if depth >= 2 then
							result[bufnr] = parts[#parts - 1] .. "/" .. parts[#parts]
						else
							result[bufnr] = prefix
						end
						found = true
						break
					end

					depth = depth + 1
				end

				if not found then
					result[bufnr] = tail
				end
			end
		end
	end

	return result
end

-- The last result: the open buffers and their names rarely change between two rebuilds
-- (BufEnter, WinResized and diagnostics all rebuild the bar), and the disambiguation costs
-- about 20 us for 16 buffers.
---@type string?
local last_key
---@type table<integer, string>?
local last_result

--- Build unique display names for all buffers.
--- Returns a table mapping bufnr → disambiguated name string. The table is the caller's to change
--- (the buffer list shortens the edge cells in place), so a reused result is handed out as a copy.
---@param buffers integer[] List of buffer numbers
---@param raw_names? table<integer, string> Pre-fetched buffer names (optional)
---@return table<integer, string> names_by_buf
function M.build_names(buffers, raw_names)
	local parts = {}
	for i, bufnr in ipairs(buffers) do
		parts[i] = bufnr .. "\0" .. (raw_names and raw_names[bufnr] or vim.api.nvim_buf_get_name(bufnr))
	end
	local key = table.concat(parts, "\1")
	if key ~= last_key or not last_result then
		last_result = compute_names(buffers, raw_names)
		last_key = key
	end

	local copy = {}
	for bufnr, name in pairs(last_result) do
		copy[bufnr] = name
	end
	return copy
end

--- Truncate a text to a target display width with leading ellipsis.
---@param text string
---@param max_width integer
---@return string
function M.truncate_text(text, max_width)
	-- stylua: ignore
	if max_width == nil or max_width <= 0 then return "" end

	local len = #text
	-- Fast path: pure ASCII (byte length == display width)
	if not text:find("[\128-\255]") then
		-- stylua: ignore
		if len <= max_width then return text end
		-- stylua: ignore
		if max_width <= 1 then return "…" end
		return "…" .. text:sub(len - max_width + 2)
	end

	-- Slow path: multibyte characters
	local total_width = vim.api.nvim_strwidth(text)
	-- stylua: ignore
	if total_width <= max_width then return text end

	-- stylua: ignore
	if max_width <= 1 then return "…" end

	local chars = vim.fn.strchars(text)
	local current_width = total_width
	local start_index = 0

	for i = 0, chars - 1 do
		-- stylua: ignore
		if current_width <= (max_width - 1) then break end
		local char = vim.fn.strcharpart(text, i, 1)
		current_width = current_width - vim.api.nvim_strwidth(char)
		start_index = i + 1
	end

	return "…" .. vim.fn.strcharpart(text, start_index)
end

--- Truncate a text to a target display width with trailing ellipsis.
---@param text string
---@param max_width integer
---@return string
function M.truncate_text_end(text, max_width)
	-- stylua: ignore
	if max_width == nil or max_width <= 0 then return "" end

	local len = #text
	-- Fast path: pure ASCII (byte length == display width)
	if not text:find("[\128-\255]") then
		-- stylua: ignore
		if len <= max_width then return text end
		-- stylua: ignore
		if max_width <= 1 then return "…" end
		return text:sub(1, max_width - 1) .. "…"
	end

	-- Slow path: multibyte characters
	local total_width = vim.api.nvim_strwidth(text)
	-- stylua: ignore
	if total_width <= max_width then return text end

	-- stylua: ignore
	if max_width <= 1 then return "…" end

	local chars = vim.fn.strchars(text)
	local current_width = 0
	local end_index = 0

	for i = 0, chars - 1 do
		local char = vim.fn.strcharpart(text, i, 1)
		local char_w = vim.api.nvim_strwidth(char)
		if current_width + char_w > (max_width - 1) then
			break
		end
		current_width = current_width + char_w
		end_index = i + 1
	end

	return vim.fn.strcharpart(text, 0, end_index) .. "…"
end

return M
