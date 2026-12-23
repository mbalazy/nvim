-- Guided code tour: walks through a JSON list of steps, each one a file range with
-- an explanation panel and per-line notes. Tours are written by an agent, not by hand.
--
-- Tour file (JSON):
--   { "title": "...", "root": "/abs/repo/path",
--     "steps": [ { "file": "src/a.ts", "lines": [10, 24], "tag": "ENTRY",
--                  "title": "...", "text": "...", "footer": "...",
--                  "notes": [ { "line": 12, "label": "Guard", "text": "..." } ] } ] }
-- `file` is relative to `root`; `root` defaults to the cwd. `tag`, `text`, `footer`
-- and `notes` are optional.

local M = {}

local ns = vim.api.nvim_create_namespace("user_tour")
local tours_dir = vim.fn.stdpath("state") .. "/tours"
local max_panel_width = 100

---@type table|nil
local state = nil

local function set_highlights()
	local links = {
		TourRange = "CursorLine",
		TourLine = "DiffText",
		TourLabel = "DiagnosticInfo",
		TourHeader = "Comment",
		TourTitle = "Title",
		TourActive = "DiagnosticWarn",
		TourDone = "DiagnosticOk",
		TourPending = "Comment",
		TourKey = "Special",
	}
	for name, target in pairs(links) do
		vim.api.nvim_set_hl(0, name, { link = target, default = true })
	end
end

local function resolve_file(tour, file)
	if file:sub(1, 1) == "/" or file:sub(1, 1) == "~" then
		return vim.fs.normalize(file)
	end
	return vim.fs.normalize(tour.root .. "/" .. file)
end

-- Returns the tour and a list of problems; a tour with problems is not played,
-- because a note pointing at the wrong line explains the wrong code.
local function load(path)
	local fd = io.open(path, "r")
	if not fd then
		return nil, { "cannot read " .. path }
	end
	local raw = fd:read("*a")
	fd:close()

	local ok, tour = pcall(vim.json.decode, raw, { luanil = { object = true, array = true } })
	if not ok or type(tour) ~= "table" then
		return nil, { "invalid JSON: " .. tostring(tour) }
	end

	local problems = {}
	tour.root = vim.fs.normalize(tour.root or vim.fn.getcwd())
	if type(tour.steps) ~= "table" or #tour.steps == 0 then
		return nil, { "tour has no steps" }
	end

	local line_counts = {}
	for i, step in ipairs(tour.steps) do
		local where = ("step %d"):format(i)
		if type(step.file) ~= "string" then
			problems[#problems + 1] = where .. ": missing file"
		elseif type(step.lines) ~= "table" or type(step.lines[1]) ~= "number" then
			problems[#problems + 1] = where .. ": lines must be [start, end]"
		else
			step.path = resolve_file(tour, step.file)
			step.lines[2] = step.lines[2] or step.lines[1]
			step.notes = step.notes or {}
			if line_counts[step.path] == nil then
				local readable = vim.fn.filereadable(step.path) == 1
				line_counts[step.path] = readable and #vim.fn.readfile(step.path) or false
			end
			local count = line_counts[step.path]
			if not count then
				problems[#problems + 1] = ("%s: file not found: %s"):format(where, step.file)
			elseif step.lines[1] < 1 or step.lines[2] > count or step.lines[1] > step.lines[2] then
				problems[#problems + 1] = ("%s: lines %d-%d outside %s (%d lines)"):format(
					where,
					step.lines[1],
					step.lines[2],
					step.file,
					count
				)
			else
				for j, note in ipairs(step.notes) do
					if type(note.line) ~= "number" or note.line < step.lines[1] or note.line > step.lines[2] then
						problems[#problems + 1] = ("%s note %d: line %s outside range %d-%d"):format(
							where,
							j,
							tostring(note.line),
							step.lines[1],
							step.lines[2]
						)
					end
				end
			end
		end
	end
	return tour, problems
end

local function wrap(text, width)
	local out = {}
	for _, paragraph in ipairs(vim.split(text, "\n", { plain = true })) do
		local line = ""
		for word in paragraph:gmatch("%S+") do
			if line ~= "" and vim.fn.strdisplaywidth(line .. " " .. word) > width then
				out[#out + 1] = line
				line = word
			else
				line = line == "" and word or (line .. " " .. word)
			end
		end
		out[#out + 1] = line
	end
	return out
end

-- Builds the panel text for the current position. Returns lines and a list of
-- { row, col_start, col_end, hl_group } with 0-based rows.
local function build_panel(width)
	local tour, step = state.tour, state.tour.steps[state.step]
	local inner = width - 2
	local lines, marks = {}, {}

	local function add(text, hl)
		lines[#lines + 1] = " " .. text
		if hl then
			marks[#marks + 1] = { #lines - 1, 0, -1, hl }
		end
	end

	local range = step.lines[1] == step.lines[2] and ("L%d"):format(step.lines[1])
		or ("L%d-%d"):format(step.lines[1], step.lines[2])
	local counter = ("%02d / %02d"):format(state.step, #tour.steps)
	local tag = step.tag and ("   " .. vim.fn.toupper(step.tag)) or ""
	add(("%s%s   %s   %s"):format(counter, tag, step.file, range), "TourHeader")
	add(step.title or "", "TourTitle")

	if step.text and step.text ~= "" then
		add("")
		for _, l in ipairs(wrap(step.text, inner)) do
			add(l)
		end
	end

	if #step.notes > 0 then
		add("")
		local label_width = 0
		for _, note in ipairs(step.notes) do
			label_width = math.max(label_width, vim.fn.strdisplaywidth(note.label or ""))
		end
		for i, note in ipairs(step.notes) do
			local icon, hl = "·", "TourPending"
			if i < state.note then
				icon, hl = "✓", "TourDone"
			elseif i == state.note then
				icon, hl = "▶", "TourActive"
			end
			local label = note.label or ""
			local prefix = ("%s %4d  %s%s  "):format(
				icon,
				note.line,
				label,
				(" "):rep(label_width - vim.fn.strdisplaywidth(label))
			)
			local indent = (" "):rep(vim.fn.strdisplaywidth(prefix))
			-- Notes not reached yet show only their label, so the panel reads top to bottom.
			local body = i <= state.note and wrap(note.text or "", inner - #indent) or { "" }
			for k, l in ipairs(body) do
				add((k == 1 and prefix or indent) .. l, hl)
			end
		end
	end

	local on_last_note = state.note >= #step.notes
	if step.footer and step.footer ~= "" and on_last_note then
		add("")
		for _, l in ipairs(wrap(step.footer, inner)) do
			add(l)
		end
	end

	add("")
	local keys = "SPACE next   b back   N/B step   q exit"
	add(keys, "TourHeader")
	for key in keys:gmatch("%u[%u/]*") do
		local s = keys:find(key, 1, true)
		marks[#marks + 1] = { #lines - 1, s, s + #key, "TourKey" }
	end

	return lines, marks
end

local function clear_code_marks()
	for _, buf in ipairs(vim.api.nvim_list_bufs()) do
		if vim.api.nvim_buf_is_valid(buf) then
			vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
		end
	end
end

local function render()
	local tour, step = state.tour, state.tour.steps[state.step]
	local win = state.code_win
	if not vim.api.nvim_win_is_valid(win) then
		M.stop()
		return
	end

	local buf = vim.fn.bufadd(step.path)
	if vim.api.nvim_win_get_buf(win) ~= buf then
		vim.api.nvim_win_call(win, function()
			vim.cmd.edit(vim.fn.fnameescape(step.path))
		end)
		buf = vim.api.nvim_win_get_buf(win)
	end

	clear_code_marks()
	local note = step.notes[state.note]
	local focus = note and note.line or step.lines[1]
	for l = step.lines[1], step.lines[2] do
		vim.api.nvim_buf_set_extmark(
			buf,
			ns,
			l - 1,
			0,
			{ line_hl_group = l == focus and note and "TourLine" or "TourRange" }
		)
	end
	if note then
		vim.api.nvim_buf_set_extmark(buf, ns, note.line - 1, 0, {
			virt_text = { { "  ← " .. (note.label or ""), "TourLabel" } },
			virt_text_pos = "eol",
			sign_text = "▶",
			sign_hl_group = "TourActive",
		})
	end

	local win_width = vim.api.nvim_win_get_width(win)
	local win_height = vim.api.nvim_win_get_height(win)
	local width = math.max(40, math.min(max_panel_width, win_width - 6))
	local lines, marks = build_panel(width)
	local height = math.min(#lines, math.max(5, win_height - 8))

	vim.bo[state.panel_buf].modifiable = true
	vim.api.nvim_buf_set_lines(state.panel_buf, 0, -1, false, lines)
	vim.bo[state.panel_buf].modifiable = false
	vim.api.nvim_buf_clear_namespace(state.panel_buf, ns, 0, -1)
	for _, m in ipairs(marks) do
		vim.api.nvim_buf_set_extmark(state.panel_buf, ns, m[1], m[2], {
			end_col = m[3] == -1 and #lines[m[1] + 1] or m[3],
			hl_group = m[4],
		})
	end

	local config = {
		relative = "win",
		win = win,
		anchor = "SW",
		row = win_height,
		col = math.max(0, math.floor((win_width - width) / 2) - 1),
		width = width,
		height = height,
		style = "minimal",
		border = "rounded",
		title = " " .. (tour.title or "Tour") .. " ",
		title_pos = "left",
	}
	if state.panel_win and vim.api.nvim_win_is_valid(state.panel_win) then
		vim.api.nvim_win_set_config(state.panel_win, config)
	else
		state.panel_win = vim.api.nvim_open_win(state.panel_buf, true, config)
		vim.wo[state.panel_win].wrap = false
		vim.wo[state.panel_win].cursorline = false
	end
	vim.api.nvim_win_set_cursor(state.panel_win, { 1, 0 })

	-- The panel covers the bottom of the code window, so place the range in the part
	-- that stays visible and keep the focused line inside it on long ranges.
	local visible = math.max(3, win_height - height - 2)
	local top = math.max(1, step.lines[1] - 2)
	if focus - top > visible - 2 then
		top = focus - visible + 2
	end
	vim.api.nvim_win_call(win, function()
		vim.cmd(("silent! %d,%dfoldopen!"):format(step.lines[1], step.lines[2]))
		vim.fn.winrestview({ topline = top, lnum = focus, col = 0 })
	end)
end

function M.next()
	local step = state.tour.steps[state.step]
	if state.note < #step.notes then
		state.note = state.note + 1
	elseif state.step < #state.tour.steps then
		state.step = state.step + 1
		state.note = math.min(1, #state.tour.steps[state.step].notes)
	else
		vim.notify("End of tour - q to exit", vim.log.levels.INFO)
		return
	end
	render()
end

function M.back()
	if state.note > 1 then
		state.note = state.note - 1
	elseif state.step > 1 then
		state.step = state.step - 1
		state.note = #state.tour.steps[state.step].notes
	else
		return
	end
	render()
end

function M.jump_step(delta)
	local target = state.step + delta
	if target < 1 or target > #state.tour.steps then
		return
	end
	state.step = target
	state.note = math.min(1, #state.tour.steps[target].notes)
	render()
end

-- Leaves the cursor on the line the tour was explaining, so the conversation can
-- continue from that spot.
function M.stop()
	if not state then
		return
	end
	local s = state
	state = nil
	pcall(vim.api.nvim_del_augroup_by_name, "user_tour")
	clear_code_marks()
	if s.panel_win and vim.api.nvim_win_is_valid(s.panel_win) then
		vim.api.nvim_win_close(s.panel_win, true)
	end
	if vim.api.nvim_buf_is_valid(s.panel_buf) then
		vim.api.nvim_buf_delete(s.panel_buf, { force = true })
	end
	if vim.api.nvim_win_is_valid(s.code_win) then
		vim.api.nvim_set_current_win(s.code_win)
	end
end

-- Newest tour whose root contains the cwd, else the newest tour of any project.
local function latest_tour()
	local cwd = vim.fs.normalize(vim.fn.getcwd())
	local best, best_here
	for name, kind in vim.fs.dir(tours_dir) do
		if kind == "file" and name:match("%.json$") then
			local path = tours_dir .. "/" .. name
			local mtime = vim.uv.fs_stat(path).mtime.sec
			if not best or mtime > best.mtime then
				best = { path = path, mtime = mtime }
			end
			local tour = load(path)
			if tour and vim.startswith(cwd .. "/", tour.root .. "/") and (not best_here or mtime > best_here.mtime) then
				best_here = { path = path, mtime = mtime }
			end
		end
	end
	local pick = best_here or best
	return pick and pick.path
end

local function resolve_tour_path(arg)
	if not arg or arg == "" then
		return latest_tour()
	end
	local expanded = vim.fs.normalize(arg)
	if vim.uv.fs_stat(expanded) then
		return expanded
	end
	local named = ("%s/%s"):format(tours_dir, arg:match("%.json$") and arg or (arg .. ".json"))
	return vim.uv.fs_stat(named) and named or nil
end

function M.start(arg)
	local path = resolve_tour_path(arg)
	if not path then
		vim.notify("Tour not found: " .. (arg ~= "" and arg or "no tours in " .. tours_dir), vim.log.levels.ERROR)
		return
	end
	local tour, problems = load(path)
	if not tour or #problems > 0 then
		vim.notify("Tour " .. path .. " is broken:\n" .. table.concat(problems, "\n"), vim.log.levels.ERROR)
		return
	end

	M.stop()
	set_highlights()
	vim.cmd("normal! m'")

	local panel_buf = vim.api.nvim_create_buf(false, true)
	vim.bo[panel_buf].bufhidden = "wipe"
	vim.bo[panel_buf].filetype = "tour"
	state = {
		tour = tour,
		step = 1,
		note = math.min(1, #tour.steps[1].notes),
		code_win = vim.api.nvim_get_current_win(),
		panel_buf = panel_buf,
	}

	local function map(keys, fn)
		for _, key in ipairs(keys) do
			vim.keymap.set("n", key, fn, { buffer = panel_buf, nowait = true, silent = true })
		end
	end
	map({ "<Space>", "n", "l", "<Right>", "<CR>" }, M.next)
	-- Two quick presses arrive as one typeahead chunk, where the longer global
	-- <leader><leader> mapping would win over the buffer-local <Space>.
	map({ "<Space><Space>" }, function()
		M.next()
		if state then
			M.next()
		end
	end)
	map({ "b", "h", "<Left>", "<BS>" }, M.back)
	map({ "N" }, function()
		M.jump_step(1)
	end)
	map({ "B" }, function()
		M.jump_step(-1)
	end)
	map({ "q", "<Esc>" }, M.stop)

	local group = vim.api.nvim_create_augroup("user_tour", { clear = true })
	vim.api.nvim_create_autocmd("WinClosed", {
		group = group,
		callback = function(ev)
			if state and tonumber(ev.match) == state.panel_win then
				vim.schedule(M.stop)
			end
		end,
	})
	vim.api.nvim_create_autocmd("VimResized", {
		group = group,
		callback = function()
			if state then
				render()
			end
		end,
	})

	render()
end

-- For the authoring side: validates a tour without a UI. Returns the problem list.
function M.check(path)
	local _, problems = load(vim.fs.normalize(path))
	return problems
end

vim.api.nvim_create_user_command("Tour", function(opts)
	M.start(opts.args)
end, {
	nargs = "?",
	desc = "Play a code tour (newest for this project when no name is given)",
	complete = function(lead)
		local names = {}
		for name, kind in vim.fs.dir(tours_dir) do
			if kind == "file" and name:match("%.json$") and vim.startswith(name, lead) then
				names[#names + 1] = name:gsub("%.json$", "")
			end
		end
		return names
	end,
})

return M
