--- What differs between the code hosts the finder reads from (GitHub, GitLab). The shared sources, the
--- preview and the chains ask here instead of naming a host; an item without `provider` is GitHub's.

---@class Beast.Finder.Forge
local M = {}

local MODULE = { github = "beast.libs.finder.source.gh.api", gitlab = "beast.libs.finder.source.gl.api" }
local NAME = { github = "GitHub", gitlab = "GitLab" }

local AUTH_TIMEOUT_MS = 5000

---@param item { provider?: string }
---@return string
local function provider(item)
	return item.provider or "github"
end

--- The API module that reads for this item.
---@param item { provider?: string }
---@return Beast.Finder.Gh.Api
function M.api(item)
	return require(MODULE[provider(item)])
end

--- "GitHub" / "GitLab", for the messages shown to the user.
---@param item { provider?: string }
---@return string
function M.name(item)
	return NAME[provider(item)]
end

--- How the item is numbered in the host's own words: "#30", "!412".
---@param item { ref?: string, number: integer }
---@return string
function M.ref(item)
	return item.ref or ("#" .. item.number)
end

--- What the host calls a change request ("PR" / "MR").
---@param item { provider?: string }
---@return string
function M.review(item)
	return provider(item) == "gitlab" and "MR" or "PR"
end

--- What the host calls the place a change request lives in ("Repo" / "Project").
---@param item { provider?: string }
---@return string
function M.project(item)
	return provider(item) == "gitlab" and "Project" or "Repo"
end

--- Run the command that asks a host's CLI whether you are logged in, and wait for it. Blocks the editor,
--- so it gives up after 5 seconds; CTRL-C while waiting raises "interrupted" (0.13) and cancels it.
---@param cmd string[]
---@param name string "GitHub" or "GitLab", for the message
---@return vim.SystemCompleted? res nil when cancelled or timed out
---@return string? err why it timed out; nil when the user cancelled
function M.wait_auth(cmd, name)
	local ok, res = pcall(function()
		return vim.system(cmd, { text = true }):wait(AUTH_TIMEOUT_MS)
	end)
	if not ok then
		if tostring(res):find("interrupted", 1, true) then
			return nil
		end
		error(res, 0)
	end
	if res.code == 124 then
		return nil, name .. " did not answer in time"
	end
	return res
end

return M
