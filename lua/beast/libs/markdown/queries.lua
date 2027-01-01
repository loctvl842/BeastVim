--- Conceal ownership: the lib draws drawn buffers itself, so the highlight queries must not hide
--- anything there (they would hide fence lines and link addresses). Every `#set! conceal` in them is
--- rewritten into a directive that does nothing for a buffer with `b:beast_markdown`; other markdown
--- buffers (LSP hover floats) are unaffected.
local M = {}

local LANGS = { "markdown", "markdown_inline" }

local function directive(_, _, source, pred, metadata)
	-- `source` is a string for string parsers
	-- stylua: ignore
	if type(source) == "number" and vim.b[source].beast_markdown then return end
	-- `(#set! key value)` or `(#set! @capture key value)`
	if type(pred[2]) == "number" then
		local capture = metadata[pred[2]] or {}
		capture[pred[3]] = pred[4]
		metadata[pred[2]] = capture
	else
		metadata[pred[2]] = pred[3]
	end
end

-- the theme's background for code covers the whole node, the list and quote indentation too: the lib
-- draws its own from where the block starts
local BLOCKS = {
	["%(indented_code_block%) @markup%.raw%.block"] = "((indented_code_block) @markup.raw.block (#beast-undrawn? @markup.raw.block))",
	["%(%(fenced_code_block%) @markup%.raw%.block"] = "((fenced_code_block) @markup.raw.block (#beast-undrawn? @markup.raw.block)",
}

local function undrawn(_, _, source)
	return type(source) ~= "number" or not vim.b[source].beast_markdown
end

--- A single tilde is plain text (`~5`, `~/file`) where the lib draws.
local function struck(match, _, source, pred)
	local node = match[pred[2]] and match[pred[2]][1]
	return undrawn(match, _, source) or (node ~= nil and vim.treesitter.get_node_text(node, source):sub(1, 2) == "~~")
end

--- The highlight query of `lang` as found on the runtimepath, with conceal made conditional.
---@param lang string
---@return string
function M.rewrite(lang)
	local parts = {}
	for _, file in ipairs(vim.treesitter.query.get_files(lang, "highlights")) do
		parts[#parts + 1] = table.concat(vim.fn.readfile(file), "\n")
	end
	local text = table.concat(parts, "\n")
	text = text:gsub("%(#set!(%s+)(conceal[%w_]*)", "(#beast-conceal!%1%2")
	text = text:gsub("%(#set!(%s+@[%w%._]+%s+)(conceal[%w_]*)", "(#beast-conceal!%1%2")
	text = text:gsub("%(strikethrough%) @markup%.strikethrough", "((strikethrough) @markup.strikethrough (#beast-struck? @markup.strikethrough))")
	for pattern, replacement in pairs(BLOCKS) do
		text = text:gsub(pattern, replacement)
	end
	return text
end

local function override()
	for _, lang in ipairs(LANGS) do
		vim.treesitter.query.set(lang, "highlights", M.rewrite(lang))
	end
end

function M.setup()
	vim.treesitter.query.add_directive("beast-conceal!", directive, { force = true })
	vim.treesitter.query.add_predicate("beast-undrawn?", undrawn, { force = true })
	vim.treesitter.query.add_predicate("beast-struck?", struck, { force = true })
	override()
	-- queries installed later (the treesitter lib) arrive with a runtimepath change
	vim.api.nvim_create_autocmd("OptionSet", {
		group = vim.api.nvim_create_augroup("beast.libs.markdown.queries", { clear = true }),
		pattern = "runtimepath",
		callback = override,
	})
end

return M
