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
	-- a single tilde is plain text (`~5`, `~/file`)
	text = text:gsub("%(strikethrough%) @markup%.strikethrough", '((strikethrough) @markup.strikethrough (#lua-match? @markup.strikethrough "^~~"))')
	return text
end

local function override()
	for _, lang in ipairs(LANGS) do
		vim.treesitter.query.set(lang, "highlights", M.rewrite(lang))
	end
end

function M.setup()
	vim.treesitter.query.add_directive("beast-conceal!", directive, { force = true })
	override()
	-- queries installed later (the treesitter lib) arrive with a runtimepath change
	vim.api.nvim_create_autocmd("OptionSet", {
		group = vim.api.nvim_create_augroup("beast.libs.markdown.queries", { clear = true }),
		pattern = "runtimepath",
		callback = override,
	})
end

return M
