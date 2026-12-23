-- Neovim built-in messages/cmdline UI ("ui2", experimental) - replaces noice.nvim.
-- Messages beyond 'cmdheight' collapse to a "[+x]" spill indicator: press <CR> right
-- after the command, or g< at any time, to see the full text. :messages opens the pager.
local ok, ui2 = pcall(require, "vim._core.ui2")
if ok then
	ui2.enable({
		enable = true,
		msg = {
			targets = "cmd",
			dialog = { height = 0.5 },
			msg = { height = 0.5 },
			pager = { height = 1 },
		},
	})
	-- Since 0.13 the message timeout and the expanded cmdline height live in
	-- 'messagesopt' (maxheight defaults to 50%), not in the ui2 config.
	vim.opt.messagesopt:append("timeout:4000")
end
