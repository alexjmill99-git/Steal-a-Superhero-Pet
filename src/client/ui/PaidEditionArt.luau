--!strict
-- Each source print in storefront/paid-pets is a 3 x 2 atlas of 320 x 400 portraits.
local sheets = {
	{ image = "rbxassetid://112670737918003", keys = { "S33", "S52", "S55", "S57", "S51", "Crown Vault" } },
	{ image = "rbxassetid://73310586910334", keys = { "S39", "S40", "S34", "S38", "S50", "Canopy Signal" } },
	{ image = "rbxassetid://74492043385346", keys = { "S26", "S36", "S30", "S31", "S54", "Weatherfront" } },
	{ image = "rbxassetid://71318936549140", keys = { "S42", "S45", "S43", "S44", "S56", "Night Sky" } },
	{ image = "rbxassetid://99870279657217", keys = { "E01", "E02", "E03", "E04", "E05", "E06" } }, -- 12 Dec: E02 cell regenerated with the kit's mortar-amber core light (was 109500503799548)
}
local tiles: { [string]: {image: string, offset: Vector2} } = {}
for _, sheet in sheets do
	for i, key in sheet.keys do
		tiles[key] = { image = sheet.image, offset = Vector2.new((i - 1) % 3 * 320, math.floor((i - 1) / 3) * 400) }
	end
end

local Art = {}
function Art.front(key: string, tall: boolean?)
	local tile = tiles[key]
	if tile then
		local inset = if tall then 27 else 2
		return tile.image, tile.offset + Vector2.new(inset, 2), Vector2.new(320 - 2 * inset, 396)
	end
	return nil
end

function Art.wrapper(key: string)
	return Art.front(key, true)
end

return Art
