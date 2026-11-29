local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Catalog = require(ReplicatedStorage.Shared.Pets.PackCatalog)
local Starters = require(ReplicatedStorage.Shared.Pets.Starters)
local Progression = require(ReplicatedStorage.Shared.Progression)
local player = Players.LocalPlayer

local changed = Instance.new("BindableEvent")
local opened = Instance.new("BindableEvent")
local PetRoleController = { Changed = changed.Event, Opened = opened.Event }
local remote
local commerceRemote
local pending = false
local profile = {
	ready = false,
	status = "Loading",
	owned = false,
	level = 0,
	count = 0,
	role = "Unassigned",
	slot = 0,
	revision = 0,
	sampledAt = 0,
	power = 0,
	playerLevel = 1,
	xp = 0,
	cash = 0,
	rate = 0,
	places = {},
	teamCapacity = 1,
	supportSlots = {},
	packCount = 0,
	yardPacks = 0,
	guardianPacks = 0,
	clientHigh = 0,
	tutorial = 0,
}

local function receive(view)
	if not view then
		return
	end
	if
		profile.session == view.session
		and (
			view.revision < profile.revision
			or view.clientHigh < profile.clientHigh
			or view.sampledAt < profile.sampledAt
		)
	then
		return
	end
	profile = view
	changed:Fire(profile)
end

function PetRoleController.Snapshot()
	return profile
end

function PetRoleController.Collection(view)
	local primary = view.primary and Catalog.ViewKey(view.primary)
	local teamCount = if primary then 1 else 0
	local pets = {}
	local packs = table.clone(view.packTiers or {})
	local discovered = {}
	for id in view.discovered or {} do
		discovered[Catalog.ViewKey(id)] = true
	end
	local order = {}
	for _, id in Catalog.Order do
		local row = view.roster and view.roster[id]
		if row then
			local slot = 0
			for spot, resident in view.places do
				if id == resident then
					slot = tonumber(spot)
					break
				end
			end
			local key = Catalog.ViewKey(id)
			local support = view.supportSlots[id]
			if support then
				teamCount += 1
			end
			pets[key] = {
				level = row.level,
				count = row.count,
				pen = slot > 0,
				slot = slot,
				species = id,
				support = support,
				playable = Starters.ById[id] ~= nil,
			}
			table.insert(order, key)
		end
	end
	packs.Yard = view.yardPacks
	packs.Guardian = view.guardianPacks
	-- Potion bottles bought at the Supply counter, keyed by display name for the binder's Items tab.
	local items = {}
	local held = view.potions and view.potions.items or {}
	for _, row in Progression.Potions do
		if (held[row.id] or 0) > 0 then
			items[row.name] = held[row.id]
		end
	end
	return {
		pets = pets,
		packs = packs,
		primary = primary,
		teamCount = teamCount,
		teamCapacity = view.teamCapacity,
		order = order,
		items = items,
		claimed = view.claimed or {},
		discovered = discovered,
		bonus = Catalog.Bonus(view.claimed),
		luck = view.luck or 1,
	}
end

function PetRoleController.markViewed(slot)
	PetRoleController.InspectedSlot = slot
end

function PetRoleController.Request(action, slot, expectedView, species, options)
	if pending then
		return false, { message = "Pet action in progress" }
	end
	if not remote then
		return false, { message = "Loading your pets…" }
	end
	pending = true
	local view = expectedView or profile
	local command = {
		action = action,
		pack = options and options.pack,
		band = options and options.band,
		quantity = options and options.quantity,
		item = options and options.item,
		rank = options and options.rank,
		slot = slot,
		session = profile.session,
		sequence = profile.clientHigh + 1,
		revision = view.revision,
		species = species or view.species or "S02",
		expected = if slot then view.places[tostring(slot)] or "" else "",
	}
	local ok, result = pcall(remote.InvokeServer, remote, command)
	if not ok then
		ok, result = pcall(remote.InvokeServer, remote, command)
	end
	pending = false
	if not ok then
		return false, { message = "No reply from the pet profile. Try again." }
	end
	receive(result.snapshot)
	if result.ok and action == "OpenPen" then
		opened:Fire("Pen")
	end
	return result.ok, result
end

-- Robux shortcut or gift: the server quotes the grant, picks the product and opens the purchase prompt.
-- request = { kind = "lift" | "upgrade" | "trail" | "aura" | "potion" | "rebirthSkip", key?, gift? = userId }
function PetRoleController.Buy(request)
	if not commerceRemote then
		return false, "Store is loading"
	end
	local ok, result = pcall(commerceRemote.InvokeServer, commerceRemote, request)
	if not ok or type(result) ~= "table" then
		return false, "No reply from the store. Try again."
	end
	return result.ok == true, result.message
end

-- Open a HUD route from the world (vendor counters, plot fixtures).
function PetRoleController.Open(name)
	opened:Fire(name)
end

function PetRoleController.Init() end

function PetRoleController.Start()
	task.spawn(function()
		local folder = ReplicatedStorage:WaitForChild("EchowingNet")
		remote = folder:WaitForChild("RoleRequest")
		task.spawn(function()
			commerceRemote = ReplicatedStorage:WaitForChild("CommerceNet"):WaitForChild("Request")
		end)
		folder:WaitForChild("RoleSnapshot").OnClientEvent:Connect(receive)
		local fields = { cash = "BatCash", power = "BatPower", playerLevel = "BatPlayerLevel", xp = "BatXP" }
		for key, name in fields do
			player:GetAttributeChangedSignal(name):Connect(function()
				local value = player:GetAttribute(name)
				if profile.ready and value ~= nil and value ~= profile[key] then
					local nextView = table.clone(profile)
					nextView[key] = value
					profile = nextView
					changed:Fire(profile)
				end
			end)
		end
		PetRoleController.Request("Snapshot")
	end)
end

return PetRoleController
