local h = require("test.helper")
local t = require("test.testutil")
local n = h.n

-- The cache file of a project's grep index is named from its path (`vim.fs.slug`): readable, and
-- safe for a folder whose name has spaces.

t.describe("finder index cache", function()
	t.before_each(h.clear)

	t.it("names the cache file after the project folder, without spaces", function()
		local out = n.exec_lua(function()
			_G.Toast = function() end -- the build announces itself with a toast
			local root = vim.fn.tempname() .. "/my project"
			vim.fn.mkdir(root, "p")
			vim.fn.writefile({ "hello world" }, root .. "/a.txt")
			local ready
			require("beast.libs.finder.source.live_grep.engine.index").build(root, { max_files = 10, max_file_size = 100000 }, function(index)
				ready = index ~= nil
			end)
			vim.wait(10000, function()
				return ready ~= nil
			end)
			local cache = vim.fn.stdpath("cache") .. "/beast/finder/"
			local made = vim.fn.glob(cache .. "*" .. vim.fs.slug(root):match("my%-project%-%x+") .. ".idx", false, true)
			for _, file in ipairs(made) do
				vim.fn.delete(file)
			end
			return { ready = ready, made = made }
		end)
		t.eq(true, out.ready)
		t.eq(1, #out.made)
		t.eq(true, out.made[1]:match("/[^/ ]+%.idx$") ~= nil)
	end)
end)
