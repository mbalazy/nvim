-- Claude Code runs in its own terminal tab; Neovim only serves the IDE protocol
-- (live selection, @-mentions, diagnostics, "open this file"). The CLI attaches
-- with `/ide` or `claude --ide` - nothing here starts or manages a terminal.
return {
	"coder/claudecode.nvim",
	-- The server must be up before the CLI looks for an editor, so no cmd/keys lazy-loading.
	event = "VeryLazy",
	opts = {
		terminal = { provider = "none" },
		-- A proposed edit must not rearrange the windows being read.
		diff_opts = { open_in_new_tab = true },
	},
	keys = {
		{ "<leader>as", "<cmd>ClaudeCodeSend<cr>", mode = "v", desc = "Send selection to Claude" },
		{ "<leader>ab", "<cmd>ClaudeCodeAdd %<cr>", desc = "Add current file to Claude" },
		{ "<leader>as", "<cmd>ClaudeCodeTreeAdd<cr>", desc = "Add file to Claude", ft = { "snacks_picker_list" } },
		{ "<leader>aa", "<cmd>ClaudeCodeDiffAccept<cr>", desc = "Accept Claude diff" },
		{ "<leader>ad", "<cmd>ClaudeCodeDiffDeny<cr>", desc = "Deny Claude diff" },
		{ "<leader>ai", "<cmd>ClaudeCodeStatus<cr>", desc = "Claude connection status" },
	},
}
