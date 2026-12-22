local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Catalog = require(ReplicatedStorage.Shared.Pets.PackCatalog)
local Starters = require(ReplicatedStorage.Shared.Pets.Starters)
local Progression = require(ReplicatedStorage.Shared.Progression)
local Sound = require(script.Parent.Parent.feedback.Sound)
local player = Players.LocalPlayer

local changed = Instance.new("BindableEvent")
local opened = Instance.new("BindableEvent")
local PetRoleController = { Changed = changed.Event, Opened = opened.Event }
local remote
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

local function isSnapshot(view)
	return type(view) == "table" and type(view.session) == "string"
		and type(view.revision) == "number" and type(view.sampledAt) == "number"
		and type(view.clientHigh) == "number" and type(view.ready) == "boolean"
		and type(view.roster) == "table" and type(view.places) == "table"
		and type(view.supportSlots) == "table"
end

local function receive(view)
	if not isSnapshot(view) then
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
				protected = row.protected,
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
		evolution = view.evolution,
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

local function playCommittedAction(command, before, after)
	if not after or before.session ~= after.session or before.revision == after.revision then
		return
	end
	local action, species = command.action, command.species
	-- A pen payout can arrive with a purchase. Check the committed item and its quote.
	local purchased = false
	if action == "BuyUpgrade" then
		local rank = command.rank
		purchased = Progression.Rank(after, command.item) > rank and (Progression.UpgradePrice(command.item, rank) or 0) > 0
	elseif action == "BuyStation" then
		purchased = after.stationTier > before.stationTier and Progression.StationPrice(command.rank) > 0
	elseif action == "BuyTeamSlot" then
		purchased = after.teamCapacity > before.teamCapacity
	elseif action == "BuyPotion" then
		local item = command.item
		purchased = (after.potions.items[item] or 0) > (before.potions.items[item] or 0) and Progression.PotionById[item].price > 0
	elseif action == "BuyTrail" or action == "BuyAura" then
		local trail = action == "BuyTrail"
		local slot = if trail then "trails" else "auras"
		local catalog = if trail then Progression.TrailById else Progression.AuraById
		purchased = not before[slot].owned[command.item] and after[slot].owned[command.item] and catalog[command.item].price > 0
	end
	if purchased then
		Sound.Play("UIPurchase")
	end
	local equipmentChanged = false
	if action == "Equip" or action == "PenEquip" or action == "EquipBest"
		or action == "Unequip" or action == "AddSupport" then
		equipmentChanged = before.primary ~= after.primary or before.supportSlots[species] ~= after.supportSlots[species]
	elseif action == "EquipTrail" or action == "UnequipTrail" or action == "BuyTrail" then
		equipmentChanged = before.trails.equipped ~= after.trails.equipped
	elseif action == "EquipAura" or action == "UnequipAura" or action == "BuyAura" then
		equipmentChanged = before.auras.equipped ~= after.auras.equipped
	end
	if equipmentChanged then
		if string.sub(action, 1, 7) == "Unequip" then
			Sound.Play("UIUnequip", { pitch = 0.8 })
		else
			Sound.Play("UIEquip")
		end
	end
end

-- A RemoteFunction may vanish or never reply. Release the waiting panel even
-- then. A late committed action arrives through RoleSnapshot, never by
-- running a second mutation or re-opening a dismissed menu.
local outstanding = {}
local function invoke(target, command, independent)
	local reply = Instance.new("BindableEvent")
	local waiting = true
	local function finish(ok, result)
		if waiting then
			waiting = false
			reply:Fire(ok, result)
		end
	end
	local timer = task.delay(12, finish, false)
	local removed = target.AncestryChanged:Connect(function()
		if not target:IsDescendantOf(ReplicatedStorage) then
			outstanding[command] = nil
			finish(false)
		end
	end)
	task.defer(function()
		if not waiting then
			return
		end
		if not independent then
			outstanding[command] = target
		end
		local ok, result = pcall(target.InvokeServer, target, command)
		outstanding[command] = nil
		finish(ok, result)
	end)
	local ok, result = reply.Event:Wait()
	removed:Disconnect()
	reply:Destroy()
	if coroutine.status(timer) == "suspended" then
		task.cancel(timer)
	end
	return ok, result
end

-- An acknowledged sequence belongs to one gesture only. Do not mistake a
-- late receipt for a different request when a reply was lost.
local unconfirmed
function PetRoleController.Request(action, slot, expectedView, species, options)
	-- Dismount must remain available during a yielding upgrade. It has no profile sequence.
	local independent = action == "StopTraining" or action == "Snapshot"
	if pending and not independent then
		return false, { message = "Pet action in progress" }
	end
	local target = remote
	if not target or not target:IsA("RemoteFunction") or not target:IsDescendantOf(ReplicatedStorage) then
		return false, { message = "Loading your pets…" }
	end
	if not independent then
		pending = true
	end
	local before = profile
	local view = expectedView or profile
	local command = {
		action = action,
		pack = options and options.pack,
		receiptId = options and options.receiptId,
		band = options and options.band,
		indexClaimAll = options and options.indexClaimAll,
		quantity = options and options.quantity,
		quote = options and options.quote,
		intent = options and options.intent,
		best = options and options.best,
		item = options and options.item,
		rank = options and options.rank,
		preference = options and options.preference,
		value = options and options.value,
		slot = slot,
		session = profile.session,
		sequence = profile.clientHigh + 1,
		revision = view.revision,
		species = species or view.species or "S02",
		expected = if slot then view.places[tostring(slot)] or "" else "",
	}
	local prior = unconfirmed
	if not independent then
		-- A timed-out call may still be executing after a successful snapshot.
		-- Skip its number until it returns. Never outrun the server's window.
		for issued, endpoint in outstanding do
			if endpoint == target and issued.session == command.session then
				command.sequence = math.max(command.sequence, issued.sequence + 1)
			end
		end
		if prior and prior.session == command.session then
			command.sequence = math.max(command.sequence, prior.sequence + 1)
		end
		if command.sequence > profile.clientHigh + 32 then
			pending = false
			task.defer(PetRoleController.Request, "Snapshot")
			return false, { message = "Your pets are still syncing. Try again shortly." }
		end
	end
	local ok, result = invoke(target, command, independent)
	if not independent then
		pending = false
	end
	if not ok or target ~= remote or type(result) ~= "table" or type(result.ok) ~= "boolean"
		or (result.ok or result.snapshot ~= nil) and not isSnapshot(result.snapshot)
		or (profile.session ~= before.session and result.snapshot and result.snapshot.session ~= profile.session)
	then
		if not independent and target == remote and before.session then
			unconfirmed = command
			task.defer(PetRoleController.Request, "Snapshot")
		end
		return false, { message = "No reply from the pet profile. Check your pets and try again." }
	end
	receive(result.snapshot)
	if action == "Snapshot" and result.ok and prior == unconfirmed then
		unconfirmed = nil
	end
	if result.ok and not result.replayed then
		playCommittedAction(command, before, result.snapshot)
	end
	if result.ok and action == "OpenPen" then
		opened:Fire("Pen")
	end
	return result.ok, result
end

-- Robux shortcut or gift: the server quotes the grant, picks the product and opens the purchase prompt.
-- request = { kind = "lift" | "upgrade" | "trail" | "aura" | "potion" | "rebirthSkip", key?, gift? = userId }
function PetRoleController.Buy(request)
	-- Commerce may arrive after the first profile, or be replaced on reconnect.
	-- Resolve it for this gesture only. Never retry a prompt on a later frame.
	local folder = ReplicatedStorage:FindFirstChild("CommerceNet")
	local commerceRemote = folder and folder:FindFirstChild("Request")
	if not commerceRemote or not commerceRemote:IsA("RemoteFunction") then
		return false, "Store is loading"
	end
	local ok, result = pcall(commerceRemote.InvokeServer, commerceRemote, request)
	if not ok or type(result) ~= "table" then
		return false, "No reply from the store. Try again."
	end
	return result.ok == true, result.message
end

-- Fire-and-forget checkout surfaces share feedback for failures before a server
-- reply. Never replay a request when a remote appears or a prompt is closed.
function PetRoleController.Checkout(request)
	task.spawn(function()
		local ok, message = PetRoleController.Buy(request)
		if not ok and (message == "Store is loading" or message == "No reply from the store. Try again.") then
			require(script.Parent.Parent.feedback.Toasts).Push("warning", message)
		end
	end)
end

-- Open a HUD route from the world (vendor counters, plot fixtures).
-- `tab` asks the opened menu for one of its tabs (Rewards: "Free"); the menu takes it once.
local pendingTab: { route: string, tab: string, at: number }? = nil
function PetRoleController.Open(name, tab)
	pendingTab = if tab then { route = name, tab = tab, at = os.clock() } else nil
	opened:Fire(name)
end

function PetRoleController.TakeTab(route)
	local pending = pendingTab
	if pending and pending.route == route and os.clock() - pending.at < 2 then
		pendingTab = nil
		return pending.tab
	end
	return nil
end

function PetRoleController.Init() end

local started = false
function PetRoleController.Start()
	if started then
		return
	end
	started = true
	require(script.Parent.TrainingController).Start(PetRoleController)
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

	-- Either endpoint can replicate first or be replaced while a menu is open.
	local signal, connection
	local function recover(updates)
		-- Allow staggered replication before requesting another connection. Never
		-- replay a player's action. The normal refresh issues a read on discovery.
		for _, delay in { 1.5, 4, 8 } do
			task.wait(delay)
			if updates ~= signal or remote or not updates:IsDescendantOf(ReplicatedStorage) then
				return
			end
			updates:FireServer("Reconnect")
		end
	end
	local function refresh()
		local folder = ReplicatedStorage:FindFirstChild("EchowingNet")
		local request = folder and folder:FindFirstChild("RoleRequest")
		local recovery = folder and folder:FindFirstChild("RoleRecovery")
		if not request or not request:IsA("RemoteFunction") or (recovery and remote == recovery) then
			request = if recovery and recovery:IsA("RemoteFunction") then recovery else nil
		end
		local updates = folder and folder:FindFirstChild("RoleSnapshot")
		if request == remote and updates == signal then
			return
		end
		remote = request
		if updates ~= signal then
			if connection then
				connection:Disconnect()
				connection = nil
			end
			signal = updates
			if signal and signal:IsA("RemoteEvent") then
				connection = signal.OnClientEvent:Connect(receive)
			end
		end
		if remote then
			PetRoleController.Request("Snapshot")
		elseif connection then
			task.spawn(recover, signal)
		end
	end
	local function endpointChanged(instance)
		if instance.Name == "RoleRequest" or instance.Name == "RoleRecovery"
			or instance.Name == "RoleSnapshot" or instance.Name == "EchowingNet" then
			task.defer(refresh)
		end
	end
	ReplicatedStorage.DescendantAdded:Connect(endpointChanged)
	ReplicatedStorage.DescendantRemoving:Connect(endpointChanged)
	task.defer(refresh)
end

return PetRoleController
