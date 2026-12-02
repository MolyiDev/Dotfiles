-- C# / Unity. Roslyn LS + Mono debug adapter.
-- Needs: dotnet-sdk, :MasonInstall roslyn-language-server csharpier, :TSInstall c_sharp
-- Unity must emit .sln/.csproj: install https://github.com/walcht/com.walcht.ide.neovim.git
-- via Package Manager, then Edit > Preferences > External Tools > Neovim.

-- Reads the Mono debugger port Unity prints on startup.
local function unity_editor_address()
	local log = vim.fn.expand("~/.config/unity3d/Editor.log")
	if vim.fn.filereadable(log) == 0 then return nil, nil end

	local ip, port
	for line in io.lines(log) do
		local _ip, _port = line:match("^Using monoOptions.*address=(%d+%.%d+%.%d+%.%d+):(%d+)")
		if _ip then
			ip, port = _ip, tonumber(_port)
		end
	end

	return ip, port
end

return {
	{
		"seblyng/roslyn.nvim",
		ft = "cs",
		opts = {
			-- Unity puts a .csproj per assembly definition, scattered under Assets/.
			broad_search = true,
			-- Stops the server re-picking a target every time you enter another asmdef.
			lock_target = true,
		},
		config = function(_, opts)
			vim.lsp.config("roslyn", {
				settings = {
					["csharp|background_analysis"] = {
						-- fullSolution is unusable on a Unity project. Analysis never settles.
						dotnet_analyzer_diagnostics_scope = "openFiles",
						dotnet_compiler_diagnostics_scope = "openFiles",
					},
					["csharp|code_lens"] = {
						dotnet_enable_references_code_lens = true,
					},
					["csharp|completion"] = {
						dotnet_show_completion_items_from_unimported_namespaces = true,
						dotnet_show_name_completion_suggestions = true,
					},
					["csharp|inlay_hints"] = {
						csharp_enable_inlay_hints_for_implicit_object_creation = true,
						csharp_enable_inlay_hints_for_implicit_variable_types = true,
						csharp_enable_inlay_hints_for_lambda_parameter_types = true,
						csharp_enable_inlay_hints_for_types = true,
						dotnet_enable_inlay_hints_for_literal_parameters = true,
						dotnet_enable_inlay_hints_for_other_parameters = true,
						dotnet_enable_inlay_hints_for_parameters = true,
					},
				},
			})

			require("roslyn").setup(opts)
		end,
	},

	{
		"mfussenegger/nvim-dap",
		ft = "cs",
		keys = {
			{ "<leader>db", function() require("dap").toggle_breakpoint() end, desc = "[D]ebug [B]reakpoint" },
			{ "<leader>dc", function() require("dap").continue() end, desc = "[D]ebug [C]ontinue" },
			{ "<leader>di", function() require("dap").step_into() end, desc = "[D]ebug step [I]nto" },
			{ "<leader>do", function() require("dap").step_over() end, desc = "[D]ebug step [O]ver" },
			{ "<leader>dq", function() require("dap").terminate() end, desc = "[D]ebug [Q]uit" },
		},
		config = function()
			local dap = require("dap")

			-- Build from https://github.com/walcht/unity-dap, then put the binary on PATH.
			-- Mono backend only. IL2CPP cannot be debugged.
			dap.adapters.unity = {
				type = "executable",
				command = "unity-debug-adapter",
				args = { "--log-level=warn" },
			}

			dap.configurations.cs = {
				{
					name = "Attach to Unity Editor",
					type = "unity",
					request = "attach",
					address = function()
						local ip = unity_editor_address()
						return ip or "127.0.0.1"
					end,
					port = function()
						local _, port = unity_editor_address()
						return port or tonumber(vim.fn.input("Debug port: "))
					end,
				},
			}
		end,
	},
}
