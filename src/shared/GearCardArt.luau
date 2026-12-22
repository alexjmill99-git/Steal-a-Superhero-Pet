--!strict
-- Shop artwork only. Each 1024px sheet holds four transparent previews in reading order.
-- Inset the samples to keep neighboring cells out of the smaller mip levels.
local cards: { [string]: { image: string, offset: Vector2 } } = {}
local function sheet(asset: string, ids: { string })
	for index, id in ids do
		local cell = index - 1
		cards[id] = {
			image = "rbxassetid://" .. asset,
			offset = Vector2.new(512 * (cell % 2) + 3, 512 * math.floor(cell / 2) + 3),
		}
	end
end

sheet("130337663559644", { "T01", "T02", "T03", "T04" })
sheet("122381920420664", { "T05", "T06", "T07", "T12" })
sheet("71070074822666", { "T08", "T09", "T10", "T11" })
sheet("128826781979482", { "A01", "A02", "A03", "A04" })
sheet("118527554848551", { "A05", "A06", "A11", "A12" })
sheet("122130189483081", { "A07", "A08", "A09", "A10" })
sheet("140603191903309", { "T13", "T14", "A13", "A14" })

return table.freeze(cards)
