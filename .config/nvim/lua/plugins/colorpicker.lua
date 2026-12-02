return {
	"uga-rosa/ccc.nvim",
	event = { "BufReadPre", "BufNewFile" },
	cmd = { "CccPick", "CccConvert", "CccHighlighterToggle" },
	keys = {
		{ "<leader>cp", "<cmd>CccPick<CR>", desc = "Color picker" },
		{ "<leader>cv", "<cmd>CccConvert<CR>", desc = "Convert color format" },
		{ "<leader>tc", "<cmd>CccHighlighterToggle<CR>", desc = "Toggle color highlight" },
	},
	config = function()
		local ccc = require("ccc")
		local color3 = require("ccc_color3")

		ccc.setup({
			pickers = {
				ccc.picker.hex,
				ccc.picker.css_rgb,
				ccc.picker.css_hsl,
				ccc.picker.css_hwb,
				ccc.picker.css_lab,
				ccc.picker.css_lch,
				ccc.picker.css_oklab,
				ccc.picker.css_oklch,
				unpack(color3.pickers),
			},
			outputs = {
				ccc.output.hex,
				ccc.output.hex_short,
				ccc.output.css_rgb,
				ccc.output.css_hsl,
				unpack(color3.outputs),
			},
			highlighter = {
				auto_enable = true, -- highlight colors on BufEnter
				lsp = true, -- use textDocument/documentColor when the LS provides it
				excludes = { "lazy", "mason", "help", "trouble", "noice", "yazi" },
			},
			recognize = {
				input = true, -- open the picker in the format under the cursor
				output = true, -- write it back in that same format
				pattern = color3.recognize(),
			},
		})

		-- match the #E06C75 casing used elsewhere in this config
		ccc.output.hex.setup({ uppercase = true })
		ccc.output.hex_short.setup({ uppercase = true })
	end,
}
