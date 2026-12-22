local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

-- Lists the finder builds without repeats (`vim.list.unique`): the files a chain greps, the bigram
-- keys of a query, and the colorschemes (the first of each name wins).

t.describe("finder dedupe", function()
	t.before_each(h.clear)

	t.it("greps every file of a list once, and skips rows that are not files", function()
		t.eq(
			{ files = { "/a", "/b" }, title = "2 Files › Live Grep" },
			n.exec_lua(function()
				for _, edge in ipairs(require("beast.libs.finder.chains")) do
					if edge.id == "files|live_grep" then
						return edge.open({ items = { { file = "/a" }, { file = "/b" }, { file = "/a" }, { text = "no file" } } })
					end
				end
			end)
		)
	end)

	t.it("counts a repeated bigram once", function()
		t.eq(
			{ 1, 1, 2 },
			n.exec_lua(function()
				local base = "beast.libs.finder.source.live_grep.engine"
				local bigram, extract = require(base .. ".bigram"), require(base .. ".extract")
				return { #bigram.keys_of("aaaa"), #extract.keys("ab.ab"), #bigram.keys_of("abab") }
			end)
		)
	end)

	t.it("lists a colorscheme name once, from the first runtimepath entry that has it", function()
		t.eq(
			{ names = { "bar", "foo" }, foo_from_first = true },
			n.exec_lua(function()
				local dirs = {}
				for i = 1, 2 do
					dirs[i] = vim.fn.tempname()
					vim.fn.mkdir(dirs[i] .. "/colors", "p")
					vim.fn.writefile({}, dirs[i] .. "/colors/foo.lua")
				end
				vim.fn.writefile({}, dirs[2] .. "/colors/bar.vim")
				local paths = {}
				package.loaded["beast.libs.finder.source.colorscheme_swatches"] = {
					get = function(name, path)
						paths[name] = path
					end,
					ensure = function() end,
				}
				local colorschemes = require("beast.libs.finder.source.colorschemes")
				vim.o.runtimepath = dirs[1] .. "," .. dirs[2]
				local names = {}
				for i, item in ipairs(colorschemes.get()) do
					names[i] = item.text
				end
				return { names = names, foo_from_first = vim.startswith(paths.foo, dirs[1]) }
			end)
		)
	end)
end)
