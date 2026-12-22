--!strict
-- Pen skins, one per guardian. The pen wears the skin of the highest floor its owner has beaten;
-- the badge rail keeps every earlier win on show. Floors whose skin is not built yet fall back to
-- the best finished one below them.
local PenSkins = {}

export type Entry = { id: string, floor: number, name: string, kit: string? }

PenSkins.Order = {
	{ id = "W1.Custodian", floor = 2, name = "Clockwork Yard", kit = "Clockwork" },
	{ id = "W1.Marshal", floor = 4, name = "Signal Treehouse", kit = "Treehouse" },
	{ id = "W1.Regent", floor = 6, name = "Sun Court", kit = "SunCourt" },
	{ id = "W1.Astronomer", floor = 8, name = "Frost Observatory", kit = "Frost" },
	{ id = "W1.Infernus", floor = 10, name = "Warden's Furnace", kit = "Furnace" },
	{ id = "W1.Vespertilio", floor = 12, name = "Toxic Greenhouse", kit = "Greenhouse" },
	{ id = "W1.Aureus", floor = 14, name = "Storm Crown", kit = "Storm" },
	{ id = "W1.Formidulosus", floor = 16, name = "Colossus Keep", kit = "Keep" },
	{ id = "W1.Astra", floor = 18, name = "Starfall Orrery", kit = "Orrery" },
	{ id = "W1.Empyreus", floor = 20, name = "Seraph Throne", kit = "Seraph" },
} :: { Entry }

-- Server time from PenSkinAt to each beat of the change.
PenSkins.Beats = { hover = 1.2, erupt = 1.7, slam = 2.45, wave = 44, badge = 4.3, done = 5.6 }

function PenSkins.Mask(has: (string) -> boolean): number
	local mask = 0
	for index, entry in PenSkins.Order do
		if has(entry.id) then
			mask += bit32.lshift(1, index - 1)
		end
	end
	return mask
end

function PenSkins.Earned(mask: number, index: number): boolean
	return bit32.btest(mask, bit32.lshift(1, index - 1))
end

function PenSkins.Best(mask: number): Entry?
	for index = #PenSkins.Order, 1, -1 do
		local entry = PenSkins.Order[index]
		if entry.kit and PenSkins.Earned(mask, index) then
			return entry
		end
	end
	return nil
end

return PenSkins
