-- Roblox Color3 support for ccc.nvim
-- Pickers + outputs for Color3.new / fromRGB / fromHSV / fromHex

local utils = require("ccc.utils")
local convert = require("ccc.utils.convert")
local pattern = require("ccc.utils.pattern")

local M = {}

-- signed int or float, e.g. 255, 0.5, .5, -1
local NUM = [=[[+-]?%(\d+%(\.\d+)?|\.\d+)]=]

-- Color3.<name>(a, b, c) -- the leading guard keeps `myColor3.new(` from matching
local function call_pattern(name)
	return ([=[\v%%(^|[^[:keyword:]])\zsColor3\.%s\(\s*(%s)\s*,\s*(%s)\s*,\s*(%s)\s*\)]=]):format(name, NUM, NUM, NUM)
end

-- Color3.fromHex("#RRGGBB") -- 3 or 6 digits, leading # optional, either quote
local function hex_pattern(quote)
	return ([=[\v%%(^|[^[:keyword:]])\zsColor3\.fromHex\(\s*%s#?(\x{6}|\x{3})%s\s*\)]=]):format(quote, quote)
end

---@param patterns string[]
---@param to_rgb fun(...: string): RGB?
---@return ccc.ColorPicker
local function make_picker(patterns, to_rgb)
	return {
		pattern = patterns,
		parse_color = function(self, s, init)
			init = init or 1
			while init <= #s do
				local start_col, end_col, c1, c2, c3
				for _, pat in ipairs(self.pattern) do
					start_col, end_col, c1, c2, c3 = pattern.find(s, pat, init)
					if start_col then
						break
					end
				end
				if not (start_col and end_col and c1) then
					return
				end
				local rgb = to_rgb(c1, c2, c3)
				if rgb then
					return start_col, end_col, rgb
				end
				init = end_col + 1
			end
		end,
	}
end

-- Components are 0-1; anything else is a mistake, so leave it unhighlighted
local function new_to_rgb(r, g, b)
	local R, G, B = tonumber(r), tonumber(g), tonumber(b)
	if R and G and B and utils.valid_range({ R, G, B }, 0, 1) then
		return { R, G, B }
	end
end

-- Components are 0-255
local function from_rgb_to_rgb(r, g, b)
	local R, G, B = tonumber(r), tonumber(g), tonumber(b)
	if R and G and B and utils.valid_range({ R, G, B }, 0, 255) then
		return { R / 255, G / 255, B / 255 }
	end
end

-- Roblox normalizes hue to 0-1, ccc wants degrees
local function from_hsv_to_rgb(h, s, v)
	local H, S, V = tonumber(h), tonumber(s), tonumber(v)
	if H and S and V and utils.valid_range({ H, S, V }, 0, 1) then
		return convert.hsv2rgb({ H * 360 % 360, S, V })
	end
end

local function from_hex_to_rgb(hex)
	if #hex == 3 then
		hex = hex:gsub("%x", "%0%0") -- FA0 -> FFAA00
	end
	local R = tonumber(hex:sub(1, 2), 16)
	local G = tonumber(hex:sub(3, 4), 16)
	local B = tonumber(hex:sub(5, 6), 16)
	if R and G and B then
		return { R / 255, G / 255, B / 255 }
	end
end

M.picker = {
	new = make_picker({ call_pattern("new") }, new_to_rgb),
	from_rgb = make_picker({ call_pattern("fromRGB") }, from_rgb_to_rgb),
	from_hsv = make_picker({ call_pattern("fromHSV") }, from_hsv_to_rgb),
	from_hex = make_picker({ hex_pattern('"'), hex_pattern("'") }, from_hex_to_rgb),
}

-- 3 decimals, but whole numbers stay short: 1 rather than 1.000
local function num(x)
	x = utils.round(x, 3)
	if x == math.floor(x) then
		return ("%d"):format(x)
	end
	local s = ("%.3f"):format(x):gsub("0+$", "")
	return s
end

M.output = {
	new = {
		name = "Color3",
		str = function(RGB)
			return ("Color3.new(%s, %s, %s)"):format(num(RGB[1]), num(RGB[2]), num(RGB[3]))
		end,
	},
	from_rgb = {
		name = "Color3RGB",
		str = function(RGB)
			return ("Color3.fromRGB(%d, %d, %d)"):format(convert.rgb_format(RGB))
		end,
	},
	from_hsv = {
		name = "Color3HSV",
		str = function(RGB)
			local H, S, V = unpack(convert.rgb2hsv(RGB))
			return ("Color3.fromHSV(%s, %s, %s)"):format(num(H / 360), num(S), num(V))
		end,
	},
	from_hex = {
		name = "Color3Hex",
		str = function(RGB)
			return ('Color3.fromHex("#%02X%02X%02X")'):format(convert.rgb_format(RGB))
		end,
	},
}

M.pickers = { M.picker.new, M.picker.from_rgb, M.picker.from_hsv, M.picker.from_hex }
M.outputs = { M.output.new, M.output.from_rgb, M.output.from_hsv, M.output.from_hex }

-- Map each picker to the slider input and the output it should be written back as
function M.recognize()
	local input = require("ccc").input
	return {
		[M.picker.new] = { input.rgb, M.output.new },
		[M.picker.from_rgb] = { input.rgb, M.output.from_rgb },
		[M.picker.from_hsv] = { input.hsv, M.output.from_hsv },
		[M.picker.from_hex] = { input.rgb, M.output.from_hex },
	}
end

return M
