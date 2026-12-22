local React = require(game.ReplicatedStorage.Packages.React)
local Roster = require(game.ReplicatedStorage.Shared.Enemies.Roster)
local K = require(script.Parent.HudKit)
local M = require(script.Parent.MenuKit)
local Art = require(script.Parent.Parent.tutorial.TutorialArt)
local e = React.createElement

-- World 1 atlas, 5 x 2. Key the artwork by rig so reordering zones can't swap faces.
local ATLAS = "rbxassetid://93761047814807"
local cells = {
	YardCustodian = 0, RelayMarshal = 1, SunwellRegent = 2, RimeAstronomer = 3, FurnaceWarden = 4,
	PurgeOverseer = 5, GildedConductor = 6, ButtressColossus = 7, MeridianSeer = 8, SpireSealkeeper = 9,
}
local lime = Color3.fromHex("82FF78")
local slate = Color3.fromHex("23324E")
local function portrait(key, done, width, height, font)
	local cell = cells[key]
	local d = math.floor(math.min(width * 0.82, height - font * 2.4 - 12))
	local badge = math.ceil(d * 0.41)
	local y = math.floor((height - d - font * 2.4 - 4) / 2)
	-- Keep the two-word names on matching baselines, clear of the next portrait.
	local name = Roster.Templates[key].displayName:gsub(" ", "\n", 1)
	return {
		Border = K.frame(math.floor((width - d) / 2), y, d, d, {
			Round = K.corner(10),
			Edge = K.stroke(K.ink, 2),
			Portrait = if cell then e("ImageLabel", {
				Position = UDim2.fromOffset(3, 3),
				Size = UDim2.new(1, -6, 1, -6),
				BackgroundColor3 = slate,
				BorderSizePixel = 0,
				Image = ATLAS,
				-- Leave a gutter inside each 200px cell for downsampling.
				ImageRectOffset = Vector2.new(cell % 5 * 200 + 3, math.floor(cell / 5) * 200 + 3),
				ImageRectSize = Vector2.new(194, 194),
			}, { Round = K.corner(7) }) else nil,
			Check = if done then e("ImageLabel", {
				Position = UDim2.new(1, -badge + 5, 1, -badge + 3),
				Size = UDim2.fromOffset(badge, badge),
				BackgroundTransparency = 1,
				Image = Art.ObjectiveCheck,
				ZIndex = 4,
			}) else nil,
		}, { BackgroundColor3 = if done then lime else K.colors.Inactive, BackgroundTransparency = 0 }),
		Name = K.label(name, 0, y + d + 4, width, math.ceil(font * 2.4), font, {
			TextWrapped = true,
			TextYAlignment = Enum.TextYAlignment.Top,
			TextColor3 = if done then lime else Color3.fromHex("EDF4FF"),
		}),
	}
end

-- Fresh 16:50 / 33:26 and iPhone 01:44 show every boss, including unbeaten ones.
return function(w, h, clears)
	local total, cleared = #Roster.Zones, 0
	local stacked = w < 335
	local top = if stacked then 68 else 45
	local gridW, gridH = w - 24, h - top - 42
	local cols = math.clamp(math.floor(gridW / 82), 1, 5)
	local rows = math.ceil(total / cols)
	local cw = gridW / cols
	local font = math.clamp(math.floor(cw / 6.9), 11, 18)
	local ch = math.max(68 + font * 2.4, math.floor(gridH / rows))
	local tiles = {}
	for i, zone in Roster.Zones do
		local done = clears[zone.guardianId] ~= nil
		if done then cleared += 1 end
		tiles[zone.guardianId] = K.frame((i - 1) % cols * cw, math.floor((i - 1) / cols) * ch, cw, ch,
			portrait(zone.guardian.template, done, cw, ch, font))
	end
	local bar = if stacked then w - 28 else math.floor(w * 0.38)
	return {
		Title = K.label("World 1  ·  Guardians", 14, 0, if stacked then bar else w - bar - 34,
			if stacked then 34 else top, math.clamp(math.floor(w / 23), 15, 24), { TextXAlignment = Enum.TextXAlignment.Left }),
		Progress = K.frame(w - bar - 14, if stacked then 34 else 10, bar, 24, {
			Round = K.corner(12),
			Edge = K.stroke(K.ink, 2),
			Fill = if cleared > 0 then K.frame(0, 0, bar * cleared / total, 24, {
				Round = K.corner(12),
				Shine = e("UIGradient", { Rotation = 90, Color = ColorSequence.new(lime, K.colors.Upgrades) }),
			}, { BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0 }) else nil,
			Count = K.label(cleared .. " / " .. total .. " cleared", 0, 0, bar, 24, 15),
		}, { BackgroundColor3 = slate, BackgroundTransparency = 0 }),
		Inset = K.frame(7, top, w - 14, gridH, {
			Round = K.corner(9),
			Edge = K.stroke(K.ink, 2),
			Studs = e("ImageLabel", {
				Size = UDim2.fromScale(1, 1),
				Image = K.studs,
				ScaleType = Enum.ScaleType.Tile,
				TileSize = UDim2.fromOffset(26, 26),
				BackgroundTransparency = 1,
				ImageTransparency = 0.88,
				ZIndex = 0,
			}, { Round = K.corner(9) }),
			Guardians = M.scroll(3, 0, gridW + 4, gridH, ch * rows, tiles),
		}, { BackgroundColor3 = slate, BackgroundTransparency = 0 }),
		Status = K.label("Current world", 8, h - 40, w - 16, 40, 19, { TextColor3 = lime }),
	}
end
