local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

-- Display names of the buffers in the tabline.
t.describe("tabline names", function()
	t.before_each(function()
		h.clear()
		n.exec_lua(function()
			_G.name = require("beast.libs.tabline.name")
			---Build the display names for fake buffers 1..#raws whose full names are `raws`.
			_G.names_of = function(raws)
				local bufs, by = {}, {}
				for i, raw in ipairs(raws) do
					bufs[i], by[i] = i, raw
				end
				local out = _G.name.build_names(bufs, by)
				return vim.tbl_map(function(i)
					return out[i]
				end, bufs)
			end
		end)
	end)

	t.describe("tail of a buffer name", function()
		t.it("keeps file names, URI names and nameless buffers as before", function()
			t.eq(
				{
					"[No Name]",
					"health",
					"123:zsh",
					"[No Name]",
					"[No Name]",
					"b",
					"plain.lua",
					"health://foo/",
				},
				n.exec_lua(function()
					-- one buffer per call: equal tails would be disambiguated against each other
					local out = {}
					for _, raw in ipairs({
						"",
						"health://",
						"term://~/x//123:zsh",
						"/a/b/",
						"/",
						"fugitive:///a/b",
						"plain.lua",
						"health://foo/",
					}) do
						out[#out + 1] = _G.names_of({ raw })[1]
					end
					return out
				end)
			)
		end)

		t.it("adds the parent folder when two files share a name", function()
			t.eq(
				{ "x/init.lua", "y/init.lua", "other.lua" },
				n.exec_lua(function()
					return _G.names_of({ "/p/x/init.lua", "/p/y/init.lua", "/p/other.lua" })
				end)
			)
		end)
	end)

	t.describe("text width", function()
		t.it("measures ASCII, icons, CJK and combining marks", function()
			t.eq(
				{ 5, 1, 4, 1 },
				n.exec_lua(function()
					local w = require("beast.libs.tabline.truncate").displaywidth
					return { w("hello"), w("\u{f0214}"), w("\u{6d4b}\u{8bd5}"), w("e\u{301}") }
				end)
			)
		end)

		t.it("shortens long multibyte names to the width", function()
			t.eq(
				{ "\u{2026}\u{8bd5}\u{6587}", "\u{6d4b}\u{8bd5}\u{2026}" },
				n.exec_lua(function()
					local name = require("beast.libs.tabline.name")
					return { name.truncate_text("\u{6d4b}\u{8bd5}\u{6587}", 5), name.truncate_text_end("\u{6d4b}\u{8bd5}\u{6587}", 5) }
				end)
			)
		end)

		t.it("does not raise on a name with a NUL byte or invalid UTF-8", function()
			t.eq(
				{ "number", "number" },
				n.exec_lua(function()
					local w = require("beast.libs.tabline.truncate").displaywidth
					return { type(w("\u{e9}\0b")), type(w("a\255b")) }
				end)
			)
		end)
	end)
end)
