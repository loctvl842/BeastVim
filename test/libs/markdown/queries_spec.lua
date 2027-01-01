local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

t.describe("markdown conceal ownership", function()
	t.before_each(h.clear)

	--- Conceal settings the highlight queries produce for `buf`.
	local function concealed(drawn)
		return n.exec_lua(function(is_drawn)
			require("beast.libs.markdown.queries").setup()
			local buf = vim.api.nvim_create_buf(false, true)
			vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "```lua", "x = 1", "```", "", "[a](https://b.c) *d*" })
			vim.b[buf].beast_markdown = is_drawn
			local parser = vim.treesitter.get_parser(buf, "markdown")
			parser:parse(true)
			local count = 0
			parser:for_each_tree(function(tree, ltree)
				local query = vim.treesitter.query.get(ltree:lang(), "highlights")
				-- stylua: ignore
				if not query or (ltree:lang() ~= "markdown" and ltree:lang() ~= "markdown_inline") then return end
				for _, _, metadata in query:iter_captures(tree:root(), buf) do
					if metadata.conceal or metadata.conceal_lines then
						count = count + 1
					end
				end
			end)
			return count
		end, drawn)
	end

	t.it("conceals nothing in a drawn buffer", function()
		t.eq(0, concealed(true))
	end)

	t.it("leaves other markdown buffers, such as hover floats, as before", function()
		t.eq(true, concealed(false) > 0)
	end)

	t.it("gives code blocks no theme background in a drawn buffer only", function()
		local function blocks(drawn)
			return n.exec_lua(function(is_drawn)
				require("beast.libs.markdown.queries").setup()
				local buf = vim.api.nvim_create_buf(false, true)
				vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "- a", "  ```", "  x", "  ```", "", "text", "", "    y" })
				vim.b[buf].beast_markdown = is_drawn
				local tree = vim.treesitter.get_parser(buf, "markdown"):parse()[1]
				local query = vim.treesitter.query.get("markdown", "highlights")
				local found = 0
				for id, node in query:iter_captures(tree:root(), buf) do
					if query.captures[id] == "markup.raw.block" and (node:type() == "fenced_code_block" or node:type() == "indented_code_block") then
						found = found + 1
					end
				end
				return found
			end, drawn)
		end
		t.eq(0, blocks(true))
		t.eq(2, blocks(false))
	end)

	t.it("leaves no conceal setting in the rewritten queries and survives a runtimepath change", function()
		local left = n.exec_lua(function()
			require("beast.libs.markdown.queries").setup()
			vim.o.runtimepath = vim.o.runtimepath
			local found = {}
			for _, lang in ipairs({ "markdown", "markdown_inline" }) do
				local text = require("beast.libs.markdown.queries").rewrite(lang)
				for line in text:gmatch("[^\n]+") do
					if line:find("#set!.*conceal") then
						found[#found + 1] = line
					end
				end
			end
			return found
		end)
		t.eq({}, left)
	end)

	t.it("reads a single tilde as plain text in a drawn buffer only", function()
		local function struck(drawn)
			return n.exec_lua(function(is_drawn)
				require("beast.libs.markdown.queries").setup()
				local buf = vim.api.nvim_create_buf(false, true)
				vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "~one~ ~~two~~" })
				vim.b[buf].beast_markdown = is_drawn
				vim.treesitter.start(buf, "markdown")
				vim.treesitter.get_parser(buf):parse(true)
				return vim.tbl_map(function(col)
					return vim.tbl_contains(
						vim.tbl_map(function(capture)
							return capture.capture
						end, vim.treesitter.get_captures(buf, { 0, col }, { 0, col + 1 })),
						"markup.strikethrough"
					)
				end, { 2, 9 })
			end, drawn)
		end
		t.eq({ false, true }, struck(true))
		t.eq({ true, true }, struck(false))
	end)
end)
