return {
	"folke/which-key.nvim",
	event = "VeryLazy",
	config = function()
		require("which-key").setup({
			preset = "modern",
			layout = {
				width = { min = 20 }, -- min and max width of the columns
				spacing = 1, -- spacing between columns
			},
			icons = {
				mappings = false,
			},
		})
		-- Register your keymaps here
		local wk = require("which-key")
		--  todo: dont require - make session fn's global cmd's
		local session = require("config.sessions")
		local ts = require("util.typescript")
		wk.add({
			-- Group names for normal AND visual mode: a group registered for one mode
			-- shows up in the other as a bare "+2 keymaps".
			{
				mode = { "n", "x" },
				{ "<leader>a", group = "Claude Code: send selection, add file, diffs" },
				{ "<leader>b", group = "Buffer: delete, close others" },
				{ "<leader>d", group = "Diffview: changes, file history, compare branch" },
				{ "<leader>g", group = "Git: hunks, blame, log, stash, pull requests" },
				{ "<leader>l", group = "LSP: rename, actions, imports, format" },
				{ "<leader>s", group = "Search: grep, files, symbols, diagnostics" },
				{ "<leader>S", group = "Session: save, load" },
				{ "<leader>u", group = "Toggle: wrap, numbers, hints, spelling" },
				{ "<leader>Y", group = "Copy: path:line reference, code, diagnostics" },
				{ "<leader>gt", group = "Toggle: line blame, word diff" },
			},
			{ "<leader>q", "<cmd>bdelete<cr>", desc = "Close buffer" },
			{ "<leader>L", "<cmd>Lazy<cr>", desc = "Lazy.nvim" },

			{ "<leader>bo", "<cmd>%bdelete|edit#|bdelete#<cr>", desc = "Close other buffers" },

			{ "<leader>sc", "<cmd>BrowseCommitFiles<cr>", desc = "Browse files in commit" },

			{ "<leader>Ss", session.save_session, desc = "Save Git session" },
			{ "<leader>Sl", session.load_session, desc = "Load Git session" },

			{ "<leader>m", "<cmd>Mason<cr>", desc = "Mason" },

			{ "<leader>lo", ts.organize_imports, desc = "Organize Imports" },
			{ "<leader>ls", ts.sort_imports, desc = "Sort Imports" },
			{ "<leader>lS", "<cmd>LspStart<cr>", desc = "Start LSP" },
			{ "<leader>li", ts.add_missing_imports, desc = "Add Missing Imports" },
			{ "<leader>lF", ts.fix_all, desc = "Fix All" },
			{ "<leader>ll", ts.file_references, desc = "File References" },
			{ "<leader>lu", ts.remove_unused, desc = "Remove unused" },
			{ "<leader>ly", "<cmd>CopyDiag<cr>", desc = "Copy diagnostic" },
			{ "<leader>lI", "<cmd>LspInfo<CR>", desc = "LSP Info" },

			{ "<leader>da", "<cmd>DiffviewOpen<cr>", desc = "Open Diffview (merge conflicts)" },
			{ "<leader>de", "<cmd>DiffviewFileHistory %<cr>", desc = "Browse commits on this file" },
			{ "<leader>dE", "<cmd>DiffviewFileHistory<cr>", desc = "Browse commits on this branch" },
			{ "<leader>db", "<cmd>CompareBranch<cr>", desc = "Compare with branch" },
		})
	end,
}
