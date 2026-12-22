local Starters = require(game.ReplicatedStorage.Shared.Pets.Starters)

local sheets = { "rbxassetid://139511752111499", "rbxassetid://126796739007310" }
local rectSize = Vector2.new(62, 62)
-- Atlas order matches world/art/AbilityButtons/Atlases. Fifty full pets fit on each sheet.
local families = { { "S", 58 }, { "L", 18 }, { "F", 1 }, { "P", 2 }, { "E", 6 } }
local starterLabels = {
	S01 = { "Jab", "Wave", "Ratchet", "Wind", "Unstrung" },
	S02 = { "Sweep", "Burst", "Needle", "Fan", "Chorus" },
	S03 = { "Ram", "Split", "Hinge", "Clamp", "Vault" },
}

local bySpecies = {}
local moves = {}
local petIndex = 0
for _, family in families do
	for number = 1, family[2] do
		local id = string.format("%s%02d", family[1], number)
		local pet = Starters.ById[id]
		local slots = {}
		for slot = 1, 5 do
			local cell = (petIndex % 50) * 5 + slot - 1
			local icon = {
				image = sheets[math.floor(petIndex / 50) + 1],
				offset = Vector2.new(cell % 16 * 64 + 1, math.floor(cell / 16) * 64 + 1),
				rectSize = rectSize,
				label = starterLabels[id] and starterLabels[id][slot],
			}
			slots[slot] = icon
			if pet and pet.Moves[slot] then
				moves[pet.Moves[slot].id] = icon
			end
		end
		bySpecies[id] = slots
		petIndex += 1
	end
end

return {
	Image = sheets[1],
	RectSize = rectSize,
	Moves = moves,
	BySpecies = bySpecies,
}
