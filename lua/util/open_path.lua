local M = {}

-- Split a trailing ":line" or ":line:col" (grep output, stack traces) off the path
local function split_position(path)
	local file, line, col = path:match("^(.-):(%d+):(%d+)$")
	if not file then
		file, line = path:match("^(.-):(%d+)$")
	end
	return file, tonumber(line), tonumber(col)
end

local function resolve(path)
	return vim.fn.fnamemodify(vim.fs.normalize(path), ":p")
end

-- Prompt for a file or directory path and open it in a new tab.
-- A directory becomes the tab's cwd and opens in the explorer.
function M.open()
	vim.ui.input({ prompt = "Open in new tab: ", completion = "file" }, function(input)
		if not input then
			return
		end

		local raw = vim.trim(input)
		raw = raw:match("^[\"'`](.*)[\"'`]$") or raw
		if raw == "" then
			return
		end

		local path, line, col = resolve(raw), nil, nil
		if not vim.uv.fs_stat(path) then
			local file
			file, line, col = split_position(raw)
			if file and vim.uv.fs_stat(resolve(file)) then
				path = resolve(file)
			else
				vim.notify("Path not found: " .. raw, vim.log.levels.ERROR)
				return
			end
		end

		if vim.fn.isdirectory(path) == 1 then
			vim.cmd.tabnew()
			vim.cmd.tcd(vim.fn.fnameescape(path))
			-- Same sidebar layout as <leader>E
			Snacks.picker.explorer({
				cwd = path,
				layout = { preset = "sidebar", preview = false, layout = { width = 40, min_width = 40, height = 0 } },
			})
			return
		end

		vim.cmd.tabedit(vim.fn.fnameescape(path))
		if line then
			pcall(vim.api.nvim_win_set_cursor, 0, { line, math.max((col or 1) - 1, 0) })
		end
	end)
end

return M
