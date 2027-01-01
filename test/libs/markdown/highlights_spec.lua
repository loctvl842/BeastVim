local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

-- The theme's groups and the markdown ones are computed in one pass, before any is applied: what
-- `Function` or `Normal` say then is Neovim's default, or the previous colorscheme's.

t.describe("markdown colors", function()
	t.before_each(h.clear)

	local function colors(kind)
		return n.exec_lua(function(theme_kind)
			-- first: a change of it resets the groups
			vim.o.background = "dark"
			vim.api.nvim_set_hl(0, "Function", { fg = "#111111" })
			vim.api.nvim_set_hl(0, "Normal", { fg = "#eeeeee", bg = "#808080" })
			_G.Theme = {
				kind = function()
					return theme_kind
				end,
				get = function()
					return setmetatable({ accent4 = "#a9dc76", background = "#404040" }, {
						__index = function()
							return "#222222"
						end,
					})
				end,
			}
			local groups = require("beast.libs.markdown.highlights").get()
			return { groups.BeastMarkdownHeading.fg, groups.BeastMarkdownLink.fg, groups.BeastMarkdownCodeBlock.bg }
		end, kind)
	end

	t.it("come from the palette for the config's own colorschemes and Neovim's", function()
		local darker = n.exec_lua([[return Util.colors.blend("#000000", 0.35, "#404040")]])
		for _, kind in ipairs({ "beastvim", "nvim" }) do
			t.eq({ "#a9dc76", "#a9dc76", darker }, colors(kind))
		end
	end)

	t.it("come from the colorscheme's own groups for a plugin one", function()
		local darker = n.exec_lua([[return Util.colors.blend("#000000", 0.35, "#808080")]])
		t.eq({ "#111111", "#111111", darker }, colors("plugin"))
	end)
end)
