local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

-- The sticky context header replays the code's treesitter highlights inside its float. This spec
-- pins the exact extmarks (position, group, priority, conceal) for three languages, one of them
-- an injection (inline Markdown inside a heading), so the way the highlights are read can change
-- without the header changing. The golden tables were captured from the implementation that
-- walked the highlighter's private query.

-- The queries are the spec's own (fixtures/context_highlight), so the tables below change only when
-- the replay does, not with Neovim's bundled queries or the ones the config downloads. Lua and
-- Markdown parsers come with Neovim; TSX needs the one the real config (NVIM_APPNAME=BeastVim)
-- installed, which lives outside the harness, and that test is pending without it.
local FIXTURE_DIR = "test/libs/treesitter/fixtures/context_highlight"
local TSX_PARSER = vim.env.HOME .. "/.local/share/BeastVim/site/parser/tsx.so"

-- { row, col, end_row, end_col, hl_group, priority, conceal }, sorted. Priorities count one slot per
-- drawn capture of a language layer, so their order is what matters; helper captures that start
-- with `_` (never drawn) take no slot.
local GOLDEN = {
	lua = {
		{ 0, 0, 0, 8, "@keyword.function.lua", 100 },
		{ 0, 10, 0, 11, "@punctuation.delimiter.lua", 103 },
		{ 0, 11, 0, 18, "@function.lua", 106 },
		{ 0, 11, 0, 18, "@variable.lua", 104 },
		{ 0, 11, 0, 18, "@variable.member.lua", 105 },
		{ 0, 18, 0, 19, "@punctuation.bracket.lua", 107 },
		{ 0, 19, 0, 24, "@variable.lua", 108 },
		{ 0, 19, 0, 24, "@variable.parameter.lua", 109 },
		{ 0, 24, 0, 25, "@punctuation.delimiter.lua", 110 },
		{ 0, 26, 0, 30, "@variable.lua", 111 },
		{ 0, 26, 0, 30, "@variable.parameter.lua", 112 },
		{ 0, 30, 0, 31, "@punctuation.bracket.lua", 113 },
		{ 0, 32, 0, 44, "@comment.lua", 114 },
		{ 0, 32, 0, 44, "@spell.lua", 115 },
		{ 0, 9, 0, 10, "@module.lua", 127 },
		{ 0, 9, 0, 10, "@variable.lua", 101 },
		{ 1, 0, 2, 0, "BeastTreesitterContextBottom", 4096 },
		{ 1, 11, 1, 13, "@operator.lua", 102 },
		{ 1, 14, 1, 17, "@constant.builtin.lua", 103 },
		{ 1, 18, 1, 22, "@keyword.conditional.lua", 104 },
		{ 1, 2, 1, 4, "@keyword.conditional.lua", 100 },
		{ 1, 5, 1, 10, "@variable.lua", 101 },
	},
	markdown = {
		{ 0, 0, 1, 0, "@markup.heading.1.markdown", 100 },
		{ 0, 0, 1, 0, "BeastTreesitterContextBottom", 4096 },
		{ 0, 13, 0, 14, "@conceal.markdown_inline", 103, "" },
		{ 0, 19, 0, 20, "@conceal.markdown_inline", 105, "" },
		{ 0, 19, 0, 29, "@markup.italic.markdown_inline", 104 },
		{ 0, 2, 0, 29, "@spell.markdown", 101 },
		{ 0, 28, 0, 29, "@conceal.markdown_inline", 106, "" },
		{ 0, 8, 0, 14, "@markup.raw.markdown_inline", 100 },
		{ 0, 8, 0, 14, "@nospell.markdown_inline", 101 },
		{ 0, 8, 0, 9, "@conceal.markdown_inline", 102, "" },
	},
	tsx = {
		{ 0, 0, 0, 6, "@keyword.import.tsx", 100 },
		{ 0, 16, 0, 19, "@function.tsx", 103 },
		{ 0, 16, 0, 19, "@type.tsx", 104 },
		{ 0, 16, 0, 19, "@variable.tsx", 102 },
		{ 0, 19, 0, 20, "@punctuation.bracket.tsx", 105 },
		{ 0, 20, 0, 25, "@variable.parameter.tsx", 107 },
		{ 0, 20, 0, 25, "@variable.tsx", 106 },
		{ 0, 25, 0, 26, "@punctuation.delimiter.tsx", 108 },
		{ 0, 27, 0, 32, "@type.tsx", 109 },
		{ 0, 32, 0, 33, "@punctuation.bracket.tsx", 110 },
		{ 0, 34, 0, 35, "@punctuation.bracket.tsx", 111 },
		{ 0, 7, 0, 15, "@keyword.function.tsx", 101 },
		{ 1, 13, 1, 22, "@tag.attribute.tsx", 105 },
		{ 1, 13, 1, 22, "@variable.member.tsx", 104 },
		{ 1, 22, 1, 23, "@operator.tsx", 106 },
		{ 1, 23, 1, 28, "@string.tsx", 107 },
		{ 1, 28, 1, 29, "@operator.tsx", 109 },
		{ 1, 28, 1, 29, "@tag.delimiter.tsx", 108 },
		{ 1, 4, 1, 5, "@operator.tsx", 101 },
		{ 1, 4, 1, 5, "@tag.delimiter.tsx", 100 },
		{ 1, 5, 1, 12, "@tag.builtin.tsx", 103 },
		{ 1, 5, 1, 12, "@variable.tsx", 102 },
		{ 2, 0, 3, 0, "BeastTreesitterContextBottom", 4096 },
		{ 2, 10, 3, 0, "@none.tsx", 106 },
		{ 2, 10, 3, 0, "@spell.tsx", 107 },
		{ 2, 6, 2, 7, "@operator.tsx", 101 },
		{ 2, 6, 2, 7, "@tag.delimiter.tsx", 100 },
		{ 2, 7, 2, 9, "@tag.builtin.tsx", 103 },
		{ 2, 7, 2, 9, "@variable.tsx", 102 },
		{ 2, 9, 2, 10, "@operator.tsx", 105 },
		{ 2, 9, 2, 10, "@tag.delimiter.tsx", 104 },
	},
}

local function filler(indent, count)
	local lines = {}
	for i = 1, count do
		lines[#lines + 1] = indent .. "x_" .. i .. " = " .. i
	end
	return lines
end

local function concat(...)
	local out = {}
	for _, list in ipairs({ ... }) do
		vim.list_extend(out, list)
	end
	return out
end

local FIXTURES = {
	lua = {
		ft = "lua",
		lines = concat({
			"local M = {}",
			"",
			"function M.handler(input, opts) -- the entry",
			"  if input ~= nil then",
			'    for index = 1, #input do local name = "a\\n" .. 42 end',
		}, filler("      ", 30), { "    end", "  end", "end" }),
		row = 35,
	},
	markdown = {
		ft = "markdown",
		-- The heading text is parsed by the injected markdown_inline parser.
		lines = concat({
			"# Title `code` and *emphasis*",
			"",
			"Some text",
		}, filler("", 30)),
		row = 33,
	},
	tsx = {
		ft = "typescriptreact",
		lang = "tsx",
		lines = concat({
			"export function App(props: Props) {",
			'  const label: string = "app";',
			"  return (",
			'    <section className="app">',
			"      <ul>",
		}, filler("        ", 30), { "      </ul>", "    </section>", "  );", "}" }),
		row = 35,
	},
}

t.describe("treesitter context header highlights", function()
	t.before_each(function()
		h.clear()
		n.exec_lua(function(fixture_dir, tsx_parser, fixtures)
			local queries = vim.fn.getcwd() .. "/" .. fixture_dir
			-- First on the runtimepath, so these win over the bundled queries.
			vim.opt.runtimepath:prepend(queries)
			-- The context queries are read from the install dir.
			require("beast.libs.treesitter.install").get_install_dir = function()
				return queries
			end
			if vim.uv.fs_stat(tsx_parser) then
				vim.treesitter.language.add("tsx", { path = tsx_parser })
			end
			vim.cmd("filetype on")
			-- The config registers this alias through `ensure_installed`.
			vim.treesitter.language.register("tsx", "typescriptreact")
			require("beast.libs.treesitter.config").setup({ context = { line_numbers = false } })
			vim.o.lines = 20
			---Render the header for a fixture and return the extmarks of its content float, or nil
			---when the language's parser is not installed.
			---@return table[]?, string?
			_G.header_marks = function(name, start)
				local fx = fixtures[name]
				local lang = fx.lang or vim.treesitter.language.get_lang(fx.ft)
				if not lang or not pcall(vim.treesitter.language.inspect, lang) then
					return nil
				end
				local buf = vim.api.nvim_create_buf(false, true)
				vim.api.nvim_buf_set_lines(buf, 0, -1, false, fx.lines)
				vim.api.nvim_set_current_buf(buf)
				vim.bo[buf].filetype = fx.ft
				if start then
					vim.treesitter.start(buf, lang)
					-- No redraw happens here: parse the injected trees (markdown_inline) the way a redraw would.
					vim.treesitter.get_parser(buf, lang):parse(true)
				end
				vim.api.nvim_win_set_cursor(0, { fx.row, 0 })
				vim.cmd("normal! zb")
				local win = vim.api.nvim_get_current_win()
				local ranges, lines = require("beast.libs.treesitter.context.context").get(win)
				if not ranges or #ranges == 0 then
					return {}, ""
				end
				require("beast.libs.treesitter.context.render").open(win, ranges, lines)
				local ns = vim.api.nvim_get_namespaces()["beastvim_treesitter_context"]
				for _, w in ipairs(vim.api.nvim_list_wins()) do
					if vim.api.nvim_win_get_config(w).relative ~= "" then
						local fbuf = vim.api.nvim_win_get_buf(w)
						local marks = {}
						for _, m in ipairs(vim.api.nvim_buf_get_extmarks(fbuf, ns, 0, -1, { details = true })) do
							local d = m[4]
							-- An extmark with neither a group nor a conceal draws nothing: it is not part of the contract.
							if d.hl_group or d.conceal then
								marks[#marks + 1] = { m[2], m[3], d.end_row, d.end_col, d.hl_group, d.priority, d.conceal }
							end
						end
						table.sort(marks, function(a, b)
							for i = 1, 6 do
								if a[i] ~= b[i] then
									return tostring(a[i]) < tostring(b[i])
								end
							end
							return false
						end)
						return marks, vim.bo[fbuf].filetype
					end
				end
				return {}, ""
			end
		end, FIXTURE_DIR, TSX_PARSER, FIXTURES)
	end)

	for _, name in ipairs({ "lua", "markdown", "tsx" }) do
		t.it("replays the " .. name .. " highlights exactly", function()
			local marks = n.exec_lua(function(nm)
				return (_G.header_marks(nm, true))
			end, name)
			if marks == nil then
				t.pending(name .. " parser unavailable")
			end
			t.eq(GOLDEN[name], marks)
		end)
	end

	t.it("falls back to the source filetype when highlighting is not active", function()
		local res = n.exec_lua(function()
			local marks, ft = _G.header_marks("lua", false)
			return marks and { marks = marks, ft = ft }
		end)
		if res == nil then
			t.pending("lua parser unavailable")
		end
		-- Only the underline of the last row: no code colors.
		t.eq({ { 1, 0, 2, 0, "BeastTreesitterContextBottom", 4096 } }, res.marks)
		t.eq("lua", res.ft)
	end)
end)
