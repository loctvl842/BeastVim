--- The GitLab sources (`gl_mr`, `gl_issue`): the prompt text holds filter flags and free words, turned into
--- the parameters of one `glab api` list request. The picker itself is the shared live source (`live.lua`).
local async = vim.async
local api = require("beast.libs.finder.source.gl.api")
local forge = require("beast.libs.finder.source.forge")
local query = require("beast.libs.finder.source.gl.query")

---@class Beast.Finder.Source.Gl
local M = {}

local TITLES = { mr = "Merge Requests", issue = "Issues" }

---@param kind Beast.Finder.Gl.Kind
---@return Beast.Finder.ASource
function M.create(kind)
	--- One search. A text with a mistake answers at once, an empty answer for a named user first checks
	--- the user exists (GitLab answers an unknown username with an empty list).
	---@param text string
	---@param repo Beast.Git.Remote
	---@param done fun(result: Beast.Finder.Gh.Result)
	---@return Beast.Finder.Gh.Handle
	local function search(text, repo, done)
		local parsed = query.parse(text, kind)
		if parsed.error then
			done({ error = { kind = "other", message = parsed.error, hint = parsed.hint, bare = true } })
			return { close = function() end }
		end

		return forge.start("GitLab", function()
			local result = async.await(function(cb)
				return api.search(kind, parsed.project or repo.slug, parsed.params, repo.host, cb)
			end) --[[@as Beast.Finder.Gh.Result]]
			if not (result.items and #result.items == 0 and #parsed.users > 0) then
				return result
			end
			for _, user in ipairs(parsed.users) do
				local exists = async.await(function(cb)
					return api.user_exists(repo.host, user.name, cb)
				end) --[[@as boolean]]
				if not exists then
					return { error = { kind = "other", message = ('user "%s" was not found'):format(user.name) } }
				end
			end
			return { items = {} }
		end, done)
	end

	return require("beast.libs.finder.source.live").create({
		name = "GitLab",
		title = TITLES[kind],
		initial_query = query.default_text(kind),
		debounce_ms = 400,
		check = api.check,
		scope = function(text, repo)
			local scope = query.scope(text, repo.slug)
			return repo.host == "gitlab.com" and scope or (repo.host .. "/" .. scope)
		end,
		search = search,
	})
end

return M
