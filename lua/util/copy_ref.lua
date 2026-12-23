-- Copies code references in the shape an agent in another terminal can act on:
-- a path relative to the cwd plus line numbers, optionally with the code itself.
local M = {}

local function relative_path(buf)
	local name = vim.api.nvim_buf_get_name(buf or 0)
	if name == "" then
		return nil
	end
	return vim.fn.fnamemodify(name, ":.")
end

-- In visual mode the marks '< and '> still hold the previous selection until the
-- mode is left, so the live range comes from the cursor and the "v" position.
local function line_range()
	local mode = vim.fn.mode()
	if mode == "v" or mode == "V" or mode == "\22" then
		local a, b = vim.fn.line("v"), vim.fn.line(".")
		return math.min(a, b), math.max(a, b)
	end
	local line = vim.fn.line(".")
	return line, line
end

local function reference(path, first, last)
	return first == last and ("%s:%d"):format(path, first) or ("%s:%d-%d"):format(path, first, last)
end

local function copy(text, what)
	vim.fn.setreg("+", text)
	vim.fn.setreg('"', text)
	vim.notify("Copied " .. what, vim.log.levels.INFO)
end

local function leave_visual()
	local esc = vim.api.nvim_replace_termcodes("<Esc>", true, false, true)
	vim.api.nvim_feedkeys(esc, "nx", false)
end

function M.location()
	local path = relative_path()
	if not path then
		return vim.notify("No file open", vim.log.levels.WARN)
	end
	local ref = reference(path, line_range())
	leave_visual()
	copy(ref, ref)
end

function M.location_with_code()
	local path = relative_path()
	if not path then
		return vim.notify("No file open", vim.log.levels.WARN)
	end
	local first, last = line_range()
	local ref = reference(path, first, last)
	local lines = vim.api.nvim_buf_get_lines(0, first - 1, last, false)
	leave_visual()
	copy(("%s\n```%s\n%s\n```"):format(ref, vim.bo.filetype, table.concat(lines, "\n")), ref .. " with code")
end

function M.line_diagnostics()
	local path = relative_path()
	local diagnostics = vim.diagnostic.get(0, { lnum = vim.fn.line(".") - 1 })
	if not path or #diagnostics == 0 then
		return vim.notify("No diagnostics on this line", vim.log.levels.INFO)
	end
	local out = {}
	for _, d in ipairs(diagnostics) do
		local severity = vim.diagnostic.severity[d.severity] or "INFO"
		local source = d.source and (" (" .. d.source .. ")") or ""
		out[#out + 1] = ("%s:%d:%d %s%s: %s"):format(
			path,
			d.lnum + 1,
			d.col + 1,
			severity:lower(),
			source,
			d.message:gsub("%s*\n%s*", " ")
		)
	end
	copy(table.concat(out, "\n"), ("%d diagnostic(s)"):format(#out))
end

function M.quickfix()
	local items = vim.fn.getqflist()
	local out = {}
	for _, item in ipairs(items) do
		if item.valid == 1 and item.bufnr > 0 then
			local path = relative_path(item.bufnr)
			if path then
				out[#out + 1] = ("%s:%d %s"):format(path, item.lnum, vim.trim(item.text or ""))
			end
		end
	end
	if #out == 0 then
		return vim.notify("Quickfix list is empty", vim.log.levels.INFO)
	end
	copy(table.concat(out, "\n"), ("%d quickfix entries"):format(#out))
end

return M
