--- Tell the user something, through Toast like the rest of BeastVim.
---
--- `Toast` is published by lua/beast/init.lua after the first `packer.lazy` init has run, and a failing
--- init is reported from here, so until the global exists the message goes through `vim.notify`.
---@param msg string
---@param level integer vim.log.levels.*
return function(msg, level)
	if _G.Toast then
		Toast(msg, level, { title = "BeastVim" })
	else
		vim.notify(msg, level, { title = "BeastVim" })
	end
end
