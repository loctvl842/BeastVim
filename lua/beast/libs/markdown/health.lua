local M = {}

function M.check()
	local health = vim.health
	health.start("beast.libs.markdown")

	for _, lang in ipairs({ "markdown", "markdown_inline" }) do
		if vim.treesitter.language.add(lang) then
			health.ok("parser available: " .. lang)
		else
			health.error("parser missing: " .. lang .. " (markdown files stay as written)")
		end
	end

	health.info("the heading icons need a Nerd Font")

	for _, lang in ipairs({ "python", "bash", "javascript", "typescript" }) do
		if vim.treesitter.language.add(lang) then
			health.ok("code blocks colored: " .. lang)
		else
			health.info("no parser for " .. lang .. ": its code blocks are not colored")
		end
	end
end

return M
