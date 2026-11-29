local cellSize = 256
local bleed = 2

-- Left to right and top to bottom in world/art/PetAbilityIcons.png.
local entries = {
	-- Springback
	{ "SpringJab", "Jab" },
	{ "PressureWave", "Wave" },
	{ "RatchetReturn", "Ratchet" },
	{ "DoubleWind", "Wind" },
	{ "Unstrung", "Unstrung" },
	-- Echowing
	{ "EchoSweep", "Sweep" },
	{ "ResonantBurst", "Burst" },
	{ "NeedleNote", "Needle" },
	{ "EchoFan", "Fan" },
	{ "OverdriveChorus", "Chorus" },
	-- Prismhorn
	{ "PrismRam", "Ram" },
	{ "SplitBarrier", "Split" },
	{ "FacetHinge", "Hinge" },
	{ "BevelLock", "Clamp" },
	{ "VaultOfFacets", "Vault" },
}

local moves = {}
for index, entry in entries do
	local cell = index - 1
	moves[entry[1]] = {
		label = entry[2],
		offset = Vector2.new((cell % 4) * cellSize + bleed, math.floor(cell / 4) * cellSize + bleed),
	}
end

return {
	Image = "rbxassetid://85851788376056",
	RectSize = Vector2.new(cellSize - 2 * bleed, cellSize - 2 * bleed),
	Moves = moves,
}
