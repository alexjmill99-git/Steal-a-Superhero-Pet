local Players = game:GetService("Players")
local React = require(game.ReplicatedStorage.Packages.React)
local K = require(script.Parent.HudKit)
local M = require(script.Parent.MenuKit)

return function(p)
	local player = Players.LocalPlayer
	local function read()
		return player:GetAttribute("ShrineUnlocked") == true
	end
	local unlocked, setUnlocked = React.useState(read)
	React.useEffect(function()
		local function update()
			setUnlocked(read())
		end
		local changed = player:GetAttributeChangedSignal("ShrineUnlocked"):Connect(update)
		update()
		return function()
			changed:Disconnect()
		end
	end, {})

	-- Fresh 07:12: a centered panel roughly half a viewport-height wide, with a single status.
	local w = math.min(360, p.width - 24)
	local h = if p.compact then 186 else 248
	local top = if p.compact then 52 else 62
	local icon = if p.compact then 50 else 74
	local message = if unlocked then "Furnace Warden defeated!\nShrine upgrades are still in development."
		else "Defeat the Furnace Warden in Cinder Works.\nShrine upgrades are still in development."
	return M.shell(p, "Pet Shrine", w, h, {
		Status = M.tile(12, top, w - 24, h - top - 12, K.colors.Deep, {
			Symbol = K.icon(if unlocked then "Pets" else "Lock", (w - 24 - icon) / 2, 9, icon, icon),
			Message = K.label(message, 10, icon + 12, w - 44, h - top - icon - 28, if p.compact then 15 else 18, {
				TextColor3 = K.colors.Sand,
				TextWrapped = true,
			}),
		}),
	}, p.back, "Pets")
end
