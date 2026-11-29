-- Full-bleed shop illustrations. PetCard supplies the foil and card frame.
local fronts: { [string]: string } = {
	["F01"] = "rbxassetid://103705548398638",
	["L01"] = "rbxassetid://137199137788475",
	["L02"] = "rbxassetid://88431328604537",
	["L03"] = "rbxassetid://86137210470481",
	["L04"] = "rbxassetid://114399977569515",
	["L05"] = "rbxassetid://80824065494474",
	["L06"] = "rbxassetid://125266603557608",
	["L07"] = "rbxassetid://97764742318379",
	["L08"] = "rbxassetid://134134399187112",
	["L09"] = "rbxassetid://116664468972790",
	["L10"] = "rbxassetid://131083625353173",
	["L11"] = "rbxassetid://108802843517806",
	["L12"] = "rbxassetid://101583067008478",
	["L13"] = "rbxassetid://118137404988716",
	["L14"] = "rbxassetid://139945880747820",
	["L15"] = "rbxassetid://136653662596028",
	["L16"] = "rbxassetid://133159376444588",
	["L17"] = "rbxassetid://104424006622118",
	["L18"] = "rbxassetid://122041384235006",
}
local wrappers: { [string]: string } = {
	["Three Tempests"] = "rbxassetid://100350428803121",
	["Bell Tower Court"] = "rbxassetid://81901170719260",
	["Polar Soundings"] = "rbxassetid://140361470836275",
	["Sunfoil Guild"] = "rbxassetid://94704976326133",
}

local Art = {}

function Art.front(id: string, tall: boolean?)
	local image = fronts[id]
	if image and tall then
		return image, Vector2.new(43, 0), Vector2.new(426, 640)
	end
	return image, Vector2.zero, Vector2.zero
end

function Art.wrapper(key: string)
	return wrappers[key], Vector2.zero, Vector2.zero
end

return Art
