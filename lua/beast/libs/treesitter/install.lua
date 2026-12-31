local fs = vim.fs
local uv = vim.uv
local log = Log.get("treesitter")

local M = {}

--- Remove a file or directory tree. Cleanup after a failed step must never raise.
---@param path string
local function rm(path)
	pcall(vim.fs.rm, path, { recursive = true, force = true })
end

--- Remove `dir` when nothing was written into it (a language with no upstream
--- queries); `fs_rmdir` fails harmlessly on a non-empty directory.
---@param dir string
local function rmdir_if_empty(dir)
	uv.fs_rmdir(dir)
end

--- Query files to download from nvim-treesitter (comprehensive Neovim-compatible captures).
local QUERY_FILES = { "highlights.scm", "folds.scm", "indents.scm", "injections.scm", "locals.scm" }
local ALL_QUERY_FILES = vim.list_extend({ "context.scm" }, QUERY_FILES)
local NVIM_TS_QUERY_BASE = "https://raw.githubusercontent.com/nvim-treesitter/nvim-treesitter/main/runtime/queries"

--- Sticky-context queries live in a separate repo (nvim-treesitter-context), not
--- in nvim-treesitter, so they are fetched from their own base URL.
local NVIM_TS_CONTEXT_QUERY_BASE = "https://raw.githubusercontent.com/nvim-treesitter/nvim-treesitter-context/master/queries"

--- Default parser install directory (prepended to runtimepath).
---@return string
function M.get_install_dir()
	return fs.joinpath(vim.fn.stdpath("data") --[[@as string]], "site")
end

--- Get the parser directory.
---@return string
function M.get_parser_dir()
	return fs.joinpath(M.get_install_dir(), "parser")
end

--- Run an async shell command, returning result via callback.
---@param cmd string[]
---@param opts? vim.SystemOpts
---@param on_done fun(ok: boolean, output: string)
local function async_cmd(cmd, opts, on_done)
	vim.system(cmd, opts or {}, function(result)
		vim.schedule(function()
			local ok = result.code == 0
			local output = ok and (result.stdout or "") or (result.stderr or result.stdout or "")
			on_done(ok, output)
		end)
	end)
end

--- Parse `; inherits: lang1,lang2` directives from a query file.
--- Only the leading comment block is scanned (stops at first non-comment line).
---@param path string
---@return string[]
local function parse_inherits(path)
	local langs = {}
	local f = io.open(path, "r")
	if not f then
		return langs
	end
	for line in f:lines() do
		local inherited = line:match("^;%s*inherits:%s*(.+)$")
		if inherited then
			for lang in inherited:gmatch("[^,%s]+") do
				langs[#langs + 1] = lang
			end
			break
		end
		if not line:match("^%s*;") and line:match("%S") then
			break
		end
	end
	f:close()
	return langs
end

--- Whether the query file at `path` compiles against the parser for `lang`.
--- True when there is no parser to check against (virtual languages such as
--- `ecma`, which only exist to be inherited).
---@param lang string
---@param path string
---@return boolean ok
---@return string? err
local function compiles(lang, path)
	if not vim.treesitter.language.add(lang) then
		return true
	end
	local ok, err = pcall(function()
		vim.treesitter.query.parse(lang, table.concat(vim.fn.readfile(path), "\n"))
	end)
	return ok, not ok and tostring(err) or nil
end

--- Download a single query file. Upstream queries track their own grammar
--- versions, which the parser at hand (e.g. one bundled with Neovim) may not
--- match, so the file is installed only if it compiles. A failed request (e.g. a
--- 404 for a language that has no such query upstream) or a rejected query
--- leaves no file, so the install dir never shadows a builtin query.
--- `on_done(ok)` reports whether the file was written.
---@param lang string
---@param url string
---@param target string
---@param on_done fun(ok: boolean)
local function download_query(lang, url, target, on_done)
	local part = target .. ".part"
	vim.net.request(url, { outpath = part }, function(err)
		vim.schedule(function()
			local ok = not err
			if ok then
				local valid, parse_err = compiles(lang, part)
				if valid then
					ok = uv.fs_rename(part, target) == true
				else
					ok = false
					log.debug("query does not fit parser", { name = lang, path = target, err = parse_err })
				end
			end
			if not ok then
				uv.fs_unlink(part)
			end
			on_done(ok)
		end)
	end)
end

--- Delete installed query files that no longer compile, e.g. left by an earlier
--- version of this installer or outdated by a Neovim upgrade.
---@param lang string
---@return boolean removed
function M.prune_queries(lang)
	local dir = fs.joinpath(M.get_install_dir(), "queries", lang)
	local removed = false
	for _, filename in ipairs(ALL_QUERY_FILES) do
		local path = fs.joinpath(dir, filename)
		if uv.fs_stat(path) then
			local ok, err = compiles(lang, path)
			if not ok then
				uv.fs_unlink(path)
				removed = true
				log.warn("stale query removed", { name = lang, path = path, err = err })
			end
		end
	end
	if removed then
		rmdir_if_empty(dir)
	end
	return removed
end

--- Download the sticky-context query for a single language into the install
--- dir's `queries/<lang>/context.scm`. `on_done(ok)` reports whether a non-empty
--- file now exists.
---@param lang string
---@param on_done? fun(ok: boolean)
function M.install_context_query(lang, on_done)
	on_done = on_done or function() end
	local query_dst = fs.joinpath(M.get_install_dir(), "queries", lang)
	vim.fs.mkdir(query_dst, { parents = true })
	download_query(lang, string.format("%s/%s/context.scm", NVIM_TS_CONTEXT_QUERY_BASE, lang), fs.joinpath(query_dst, "context.scm"), on_done)
end

-- Languages whose query set has already been ensured this session, so we only
-- probe/download once per language.
---@type table<string, true>
local ensured = {}

--- Ensure the full upstream query set (highlights/folds/indents/injections/
--- locals + context) exists in the install dir for `lang`, downloading any
--- missing files from nvim-treesitter. This lets beast use the richer upstream
--- queries instead of Neovim's bundled subset, even for parsers Neovim ships
--- built-in (where the per-parser install path never runs). `on_done(changed)`
--- reports whether any new file was written, so callers can refresh consumers.
---
--- Also resolves `; inherits: X` directives in the downloaded highlights.scm so
--- virtual-language query bases (e.g. ecma, jsx) are present in the install dir
--- and Neovim can find them when resolving query inheritance.
---@param lang string
---@param on_done? fun(changed: boolean)
function M.ensure_queries(lang, on_done)
	on_done = on_done or function() end
	if ensured[lang] then
		on_done(false)
		return
	end
	ensured[lang] = true

	local pruned = M.prune_queries(lang)
	local query_dst = fs.joinpath(M.get_install_dir(), "queries", lang)

	-- Collect the files that are not already present.
	local pending = {} ---@type { url: string, target: string }[]
	for _, filename in ipairs(QUERY_FILES) do
		local target = fs.joinpath(query_dst, filename)
		if vim.fn.filereadable(target) ~= 1 then
			pending[#pending + 1] = { url = string.format("%s/%s/%s", NVIM_TS_QUERY_BASE, lang, filename), target = target }
		end
	end
	local need_context = vim.fn.filereadable(fs.joinpath(query_dst, "context.scm")) ~= 1

	if #pending == 0 and not need_context then
		-- Even if nothing changed for this lang, inherited langs may be missing.
		local inherited = parse_inherits(fs.joinpath(query_dst, "highlights.scm"))
		if #inherited == 0 then
			on_done(pruned)
			return
		end
		local any_changed = pruned
		local rem = #inherited
		for _, inh_lang in ipairs(inherited) do
			M.ensure_queries(inh_lang, function(c)
				any_changed = any_changed or c
				rem = rem - 1
				if rem == 0 then
					on_done(any_changed)
				end
			end)
		end
		return
	end

	vim.fs.mkdir(query_dst, { parents = true })

	local changed = pruned
	local remaining = #pending + (need_context and 1 or 0)
	local function tick(ok)
		changed = changed or ok
		remaining = remaining - 1
		if remaining ~= 0 then
			return
		end
		rmdir_if_empty(query_dst)
		-- All downloads done — resolve any `; inherits:` dependencies.
		local inherited = parse_inherits(fs.joinpath(query_dst, "highlights.scm"))
		if #inherited == 0 then
			on_done(changed)
			return
		end
		local rem = #inherited
		for _, inh_lang in ipairs(inherited) do
			M.ensure_queries(inh_lang, function(c)
				changed = changed or c
				rem = rem - 1
				if rem == 0 then
					on_done(changed)
				end
			end)
		end
	end

	for _, item in ipairs(pending) do
		download_query(lang, item.url, item.target, tick)
	end
	if need_context then
		M.install_context_query(lang, tick)
	end
end

--- Download comprehensive query files from nvim-treesitter, falling back to grammar repo queries.
--- Downloads all QUERY_FILES (plus the sticky-context query) in parallel; resolves
--- any `; inherits:` dependencies; then calls on_done.
---@param lang string
---@param compile_dir string Path to the extracted grammar source (has queries/ subdir)
---@param on_done fun()
local function install_queries(lang, compile_dir, on_done)
	local query_dst = fs.joinpath(M.get_install_dir(), "queries", lang)
	vim.fs.mkdir(query_dst, { parents = true })

	-- First, copy whatever the grammar repo ships as a baseline
	local query_src = fs.joinpath(compile_dir, "queries")
	if uv.fs_stat(query_src) then
		for name in vim.fs.dir(query_src) do
			uv.fs_copyfile(fs.joinpath(query_src, name), fs.joinpath(query_dst, name))
		end
	end

	-- Then overlay with nvim-treesitter's more comprehensive queries plus the
	-- sticky-context query (parallel downloads).
	local remaining = #QUERY_FILES + 1
	local function tick()
		remaining = remaining - 1
		if remaining ~= 0 then
			return
		end
		rmdir_if_empty(query_dst)
		-- Mark ensured so a later ensure_queries() call is a no-op.
		ensured[lang] = true

		-- Resolve `; inherits:` dependencies (e.g. typescript → ecma).
		local inherited = parse_inherits(fs.joinpath(query_dst, "highlights.scm"))
		if #inherited == 0 then
			on_done()
			return
		end
		local rem = #inherited
		for _, inh_lang in ipairs(inherited) do
			M.ensure_queries(inh_lang, function()
				rem = rem - 1
				if rem == 0 then
					on_done()
				end
			end)
		end
	end

	for _, filename in ipairs(QUERY_FILES) do
		local url = string.format("%s/%s/%s", NVIM_TS_QUERY_BASE, lang, filename)
		local target = fs.joinpath(query_dst, filename)
		download_query(lang, url, target, tick)
	end
	M.install_context_query(lang, tick)
end

--- Install a parser for a language from a GitHub URL.
--- Flow: curl tarball → extract → tree-sitter build → copy .so
---@param lang string
---@param url string GitHub repo URL
---@param revision? string Git ref (tag, branch, or commit SHA). Defaults to "main".
---@param opts? { location?: string, generate?: boolean }
---@param on_done? fun(ok: boolean, err?: string)
function M.install(lang, url, revision, opts, on_done)
	on_done = on_done or function() end
	opts = opts or {}
	revision = revision or "HEAD"

	local cache_dir = vim.fn.stdpath("cache") --[[@as string]]
	local parser_dir = M.get_parser_dir()
	local project_name = "tree-sitter-" .. lang
	local tarball = fs.joinpath(cache_dir, project_name .. ".tar.gz")
	local extract_dir = fs.joinpath(cache_dir, project_name .. "-extract")
	local source_dir = fs.joinpath(cache_dir, project_name)

	-- Ensure parser directory exists
	vim.fs.mkdir(parser_dir, { parents = true })

	url = url:gsub("%.git$", "")
	local tarball_url = string.format("%s/archive/%s.tar.gz", url, revision)

	Toast(string.format("Installing %s parser...", lang), vim.log.levels.INFO, { title = "Treesitter" })
	log.info("parser installing", { name = lang })

	-- Step 1: Download tarball
	vim.net.request(tarball_url, { outpath = tarball }, function(err)
		if err then
			on_done(false, "Download failed: " .. err)
			return
		end

		-- Step 2: Extract tarball
		vim.fs.mkdir(extract_dir, { parents = true })
		async_cmd({ "tar", "-xzf", tarball, "-C", extract_dir }, nil, function(ok2, output2)
			-- Clean up tarball
			pcall(uv.fs_unlink, tarball)

			if not ok2 then
				rm(extract_dir)
				on_done(false, "Extraction failed: " .. output2)
				return
			end

			-- Find the extracted directory (GitHub archives as {repo}-{ref}/)
			local extracted = nil
			for name, type in vim.fs.dir(extract_dir) do
				if type == "directory" then
					extracted = fs.joinpath(extract_dir, name)
					break
				end
			end

			if not extracted then
				rm(extract_dir)
				on_done(false, "Could not find extracted directory")
				return
			end

			-- Rename to a clean path
			rm(source_dir)
			uv.fs_rename(extracted, source_dir)
			rm(extract_dir)

			-- Determine compile location
			local compile_dir = source_dir
			if opts.location then
				compile_dir = fs.joinpath(source_dir, opts.location)
			end

			-- Step 3: Compile with tree-sitter build (after `generate` for grammars
			-- that do not ship a generated parser.c)
			local parser_output = fs.joinpath(compile_dir, "parser.so")
			local function build()
				async_cmd({ "tree-sitter", "build", "-o", parser_output }, { cwd = compile_dir }, function(ok3, output3)
					if not ok3 then
						rm(source_dir)
						on_done(false, "Compilation failed: " .. output3)
						return
					end

					-- Step 4: Copy parser.so to install dir
					local target = fs.joinpath(parser_dir, lang .. ".so")
					local copy_ok, copy_err = uv.fs_copyfile(parser_output, target)

					if not copy_ok then
						rm(source_dir)
						on_done(false, "Copy failed: " .. tostring(copy_err))
						return
					end

					-- Step 5: Install query files then finish
					install_queries(lang, compile_dir, function()
						rm(source_dir)
						Toast(string.format("Parser installed: %s", lang), vim.log.levels.INFO, { title = "Treesitter" })
						log.info("parser installed", { name = lang })
						on_done(true)
					end)
				end)
			end

			if opts.generate then
				async_cmd({ "tree-sitter", "generate" }, { cwd = compile_dir }, function(okg, outg)
					if not okg then
						rm(source_dir)
						on_done(false, "Generate failed: " .. outg)
						return
					end
					build()
				end)
			else
				build()
			end
		end)
	end)
end

return M
