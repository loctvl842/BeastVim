local t = require("test.testutil")
local n = require("test.helper").n
local m = require("test.libs.markdown.helper")

--- Each case: the line as written, and as drawn.
local CASES = {
	{ "**bold** __bold__ *it* _it_", "bold bold it it" },
	{ "***both***", "both" },
	{ "~~struck~~ ~5 min", "struck ~5 min" },
	{ "`code` `` a ` b ``", "code a ` b" },
	{ "snake_case 2 * 3", "snake_case 2 * 3" },
	{ "\\*not\\* \\# no", "*not* # no" },
	{ "&amp; &lt; &gt; &quot; &nbsp;|", '& < > "  |' },
	{ "&copy; &#x2713;", "&copy; &#x2713;" },
	{ "[guide](https://a.dev/g)", "guide (https://a.dev/g)" },
	{ '[guide](https://a.dev "Read me")', 'guide (https://a.dev "Read me")' },
	{ "https://a.dev <https://a.dev>", "https://a.dev https://a.dev" },
	{ "<me@a.dev>", "me@a.dev" },
	{ "![logo](logo.png)", "logo (logo.png)" },
	{ "[![ci](b.svg)](https://ci.dev)", "ci (b.svg) (https://ci.dev)" },
	{ "[guide][1] [guide][] [guide]", "[guide][1] [guide][] [guide]" },
	{ "<kbd>Esc</kbd> <br>", "<kbd>Esc</kbd> <br>" },
	{ "Text[^1] $E=mc^2$ [[wiki]]", "Text[^1] $E=mc^2$ [[wiki]]" },
}

t.describe("markdown inline drawing", function()
	t.before_each(function()
		m.clear(60, 4)
	end)

	for _, case in ipairs(CASES) do
		t.it("draws " .. case[1], function()
			m.open({ case[1], "" })
			t.eq({ case[2] }, m.rows())
		end)
	end

	t.it("hides the backslash of a hard line break", function()
		m.open({ "break here\\", "next" })
		t.eq({ "break here", "next" }, m.rows())
	end)

	--- The highlight groups the lib put over the byte `col` of line 1.
	local function groups(col)
		return n.exec_lua(function(c)
			vim.cmd("redraw!")
			local ns = vim.api.nvim_get_namespaces()["beast.libs.markdown"]
			local found = {}
			for _, mark in ipairs(vim.api.nvim_buf_get_extmarks(0, ns, { 0, c }, { 0, c }, { details = true, overlap = true })) do
				if mark[4].hl_group and not mark[4].conceal then
					found[#found + 1] = mark[4].hl_group
				end
			end
			return found
		end, col)
	end

	t.it("colors code, links, bare addresses, struck text and comments", function()
		m.open({ "`c` [a](b) https://x.y. ~~s~~ <!-- n -->" })
		t.eq({ "BeastMarkdownCode" }, groups(1))
		t.eq({ "BeastMarkdownLink" }, groups(5))
		t.eq({ "BeastMarkdownLink" }, groups(12))
		t.eq({}, groups(23))
		t.eq({ "BeastMarkdownStrike" }, groups(26))
		t.eq({ "BeastMarkdownComment" }, groups(31))
	end)

	t.it("shows nothing for the closing run of an empty heading", function()
		m.open({ "# ###", "## ##", "x" })
		local rows = m.rows()
		t.eq(nil, (rows[1] .. rows[2]):find("#", 1, true))
		t.eq("x", rows[3])
	end)
end)
