local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Starters = require(ReplicatedStorage.Shared.Pets.Starters)
local Catalog = require(ReplicatedStorage.Shared.Pets.PackCatalog)
local rollRandom = Random.new()
local Team = require(ReplicatedStorage.Shared.Pets.Team)
local B = require(ReplicatedStorage.Shared.Pets.Echowing)
local Tuning = require(ReplicatedStorage.Shared.CompanionTuning)
local Progression = require(ReplicatedStorage.Shared.Progression)
local Profile = require(script.Parent.PetRoleProfile)
local Feedback = require(script.Parent.FeedbackReceipts)
local Tutorial = require(ReplicatedStorage.Shared.Tutorial)
-- Profiles that chose a starter before this tutorial existed skip it (tutorial-build-plan §4).
local TUTORIAL_VERSION = 2

local PetRoleManager = {}
local sessions = {}
local emptyTeam = table.freeze({})
local requestRemote
local snapshotEvent
local checkpoint -- forward declaration; defined below the public API
local profileChanged = Instance.new("BindableEvent")
-- Fires (player) after every profile publish; EncounterRewards republishes carry/clear attributes.
PetRoleManager.ProfileChanged = profileChanged.Event
local SESSION_CREDIT_MEMORY = 256
local DIRTY_CHECKPOINT_SECONDS = 10 -- proposal: persist unsaved encounter cash/Power within 10 s

-- Encounter cash earned this session that no saved state includes yet.
local function serverNow()
	return workspace:GetServerTimeNow()
end

local function pendingUnits(session)
	local state = session.state
	if not state then
		return 0
	end
	local applied = state.sessionEarned
	local done = if applied and applied.token == session.token then applied.units else 0
	return math.max(0, session.earnedUnits - done)
end

local function clearsOf(session)
	local result = {}
	if session.state then
		for id, at in session.state.clears do
			result[id] = at
		end
	end
	for id, at in session.pendingClears do
		result[id] = result[id] or at
	end
	return result
end

local function lotTiers(state)
	local tiers = {}
	for _, lot in state.packLots do
		tiers[lot.tier] = (tiers[lot.tier] or 0) + 1
	end
	return tiers
end

local function createRemote(folder, class, name)
	local remote = folder:FindFirstChild(name)
	if not remote then
		remote = Instance.new(class)
		remote.Name = name
		remote.Parent = folder
	end
	return remote
end

local function snapshot(session)
	local state = session.state
	local ready = state ~= nil and session.status == "Ready" and not session.leaving
	local species = state and (state.lastKitId or state.starter) or B.Id
	local row = state and state.owned[species]
	local slot = if state then Profile.PenSlot(state, species) else 0
	local teamSlot = if state then Profile.TeamSlot(state, species) else 0
	local guardian = if state then state.packs.Guardian else 0
	local yard = if state then state.packs.Yard else 0
	local at = Profile.Now()
	return {
		ready = ready,
		species = species,
		roster = if state then state.owned else {},
		discovered = if state then state.discovered else {},
		claimed = if state then state.claimed else {},
		luck = Catalog.Luck(session.player),
		primary = state and state.primaryId,
		teamCapacity = if state then state.teamCapacity else 1,
		supportSlots = if state then state.supportSlots else {},
		status = session.status,
		session = session.token,
		owned = row ~= nil,
		level = if row then row.level else 0,
		count = if row then row.count else 0,
		role = if teamSlot == 1
			then "Primary"
			elseif teamSlot > 1 then "Support"
			elseif slot > 0 then "Pen"
			else "Unassigned",
		slot = slot,
		revision = if state then state.revision else 0,
		sampledAt = at,
		clientHigh = if state then state.clientHigh else 0,
		power = if not state then 0
			elseif session.rebirthing then session.trainedPower
			else math.max(state.power, session.trainedPower),
		playerLevel = session.playerLevel or 1,
		xp = session.xp or 0,
		cash = if state then Profile.Cash(state, at, pendingUnits(session)) else 0,
		rate = if state then Profile.Rate(state) else 0,
		places = if state then state.places else {},
		tutorial = session.tutorialStep or (if state then state.tutorial else 0),
		dailyClaims = if state then state.dailyClaims or 0 else 0,
		dailyDay = if state then state.dailyDay else nil,
		packCount = yard + guardian,
		yardPacks = yard,
		guardianPacks = if state then math.max(0, guardian - #state.packLots) else 0,
		packTiers = if state then lotTiers(state) else {},
		capacity = if state then Profile.Capacity(state) else 5,
		offline = state and state.offlineReceipt,
		stationTier = if state then state.stationTier or 1 else 1,
		upgrades = if state then state.upgrades or {} else {},
		capacityRanks = if state then state.capacityRanks or 0 else 0,
		trails = if state then state.trails or { owned = {} } else { owned = {} },
		auras = if state then state.auras or { owned = {} } else { owned = {} },
		rebirths = if state then state.rebirths or 0 else 0,
		potions = if state then state.potions else nil,
		serverNow = serverNow(),
	}
end

-- ── First-session tutorial (shared/Tutorial.luau, tutorial-build-plan §4) ──────────────────────
-- session.tutorialStep is the live step; mergeProgress writes it into every committed draft and a
-- change marks the session dirty, so attribute-driven advances persist at the next checkpoint.
-- Steps derive from durable facts plus the step index, so an early fact counts when its step comes up.

local function attr(player, name, default)
	local value = player:GetAttribute(name)
	if value == nil then
		return default
	end
	return value
end

local function tutorialMet(session, id, event)
	local state, player = session.state, session.player
	local level = session.playerLevel or 1
	local carried = attr(player, "CarriedPacks", 0)
	local opened = attr(player, "ChestOpenZones", "") ~= ""
	if id == "Train" then
		return level >= 2 -- Fresh 01:00.7: the bench objective checks at Level 2
	elseif id == "Level10" then
		return level >= 10
	elseif id == "Guardian" then
		return attr(player, "ChestPendingZones", "") ~= "" or opened or carried > 0 or event == "Banked"
	elseif id == "Loot" then
		return carried > 0 or opened or event == "Banked"
	elseif id == "Bank" then
		return event == "Banked"
	elseif id == "Open" then
		return event == "Opened"
	elseif id == "EquipBest" then
		return event == "Equipped"
	elseif id == "Pen" then
		return next(state.places) ~= nil
	elseif id == "Station" then
		return (state.stationTier or 1) >= 2
	elseif id == "Health" then
		return Progression.Rank(state, "health") >= 1
	elseif id == "Trail" then
		return next((state.trails or { owned = {} }).owned) ~= nil
	elseif id == "Aura" then
		return next((state.auras or { owned = {} }).owned) ~= nil
	elseif id == "Daily" then
		return (state.dailyClaims or 0) >= 1
	end
	return false
end

-- Re-evaluate after a fact or event. event: "Banked" | "Opened" | "Equipped" | nil.
local function tutorialAdvance(session, event)
	local state, player = session.state, session.player
	if not state or not state.starter or session.leaving or player.Parent ~= Players then
		return
	end
	local start = session.tutorialStep or state.tutorial or 0
	local step = start
	if step < 1 or Tutorial.Done(step) then
		return
	end
	while not Tutorial.Done(step) and tutorialMet(session, Tutorial.Steps[step].id, event) do
		step += 1
	end
	-- Lost or abandoned cargo sends the bank objective back to the guardian (build/01 §1.5).
	-- A short grace covers the moment between the bank commit and the cargo attributes clearing.
	if step == Tutorial.Index.Loot or step == Tutorial.Index.Bank then
		local idle = attr(player, "CarriedPacks", 0) == 0
			and attr(player, "ReservedPacks", 0) == 0
			and attr(player, "ChestPendingZones", "") == ""
			and attr(player, "ChestOpenZones", "") == ""
		if not idle then
			session.tutorialIdleSince = nil
		elseif not session.tutorialIdleSince then
			session.tutorialIdleSince = os.clock()
		elseif os.clock() - session.tutorialIdleSince > 3 then
			session.tutorialIdleSince = nil
			step = Tutorial.Index.Guardian
		end
	end
	if step ~= start then
		session.tutorialStep = step
		session.dirtyAt = session.dirtyAt or os.clock()
		player:SetAttribute("TutorialStep", step)
	end
end

-- ── Derived stats on the avatar and plot (lift tier, upgrades, trail, aura) ────────────────────

-- Max HP from level × health rank × aura, walk speed from the equipped trail. A raised maximum adds
-- the difference to current HP; a lowered one clamps (build/01 health policy).
local function applyCharacter(session)
	local state = session.state
	local character = session.player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not state or not humanoid or humanoid.Health <= 0 then
		return
	end
	local maxHealth = Progression.MaxHealth(state, session.playerLevel or 1, serverNow())
	if humanoid.MaxHealth ~= maxHealth then
		local before, health = humanoid.MaxHealth, humanoid.Health
		humanoid.MaxHealth = maxHealth
		humanoid.Health = if maxHealth > before then math.min(maxHealth, health + maxHealth - before) else math.min(health, maxHealth)
	end
	local speed = Progression.WalkSpeed(state)
	if humanoid.WalkSpeed ~= speed then
		humanoid.WalkSpeed = speed
	end
end

local function publishEconomy(session)
	local player, state = session.player, session.state
	if not state then
		return
	end
	local tier = state.stationTier or 1
	player:SetAttribute("StationTier", tier)
	player:SetAttribute("Rebirths", state.rebirths or 0)
	player:SetAttribute("CashMultiplier", Progression.CashMultiplier(state))
	player:SetAttribute("PowerMultiplier", Progression.PowerMultiplier(state, serverNow()))
	local active = state.potions and state.potions.active or {}
	-- Catalog.Luck reads LuckPotionUntil; the HUD reads all three for its timers.
	player:SetAttribute("LuckPotionUntil", active.luck)
	player:SetAttribute("PowerPotionUntil", active.power)
	player:SetAttribute("HealthPotionUntil", active.health)
	player:SetAttribute("CritChance", Progression.CritChance(Progression.Rank(state, "crit")))
	player:SetAttribute("BatCooldownMultiplier", Progression.CooldownMultiplier(Progression.Rank(state, "cooldown")))
	player:SetAttribute("StreakSeconds", Progression.StreakSeconds(Progression.Rank(state, "streak")))
	player:SetAttribute("TrailEquipped", state.trails and state.trails.equipped)
	player:SetAttribute("AuraEquipped", state.auras and state.auras.equipped)
	local plot = B.Plot(player:GetAttribute("PlotNumber"))
	if plot and plot:GetAttribute("OwnerUserId") == player.UserId then
		plot:SetAttribute("StationTier", tier)
	end
	applyCharacter(session)
end

local function publish(session)
	local player = session.player
	if player.Parent ~= Players then
		return
	end
	local view = snapshot(session)
	player:SetAttribute("BatProfileReady", view.ready)
	player:SetAttribute("BatProfileStatus", view.status)
	player:SetAttribute("BatOwned", view.owned)
	player:SetAttribute("BatKit", if view.owned then view.species else nil)
	local published = {}
	local slots = {}
	for id, row in view.roster do
		if Starters.ById[id] then
			local slot = Profile.TeamSlot(session.state, id)
			if slot > 0 then
				slots[slot] = id
			end
			local vitals = session.vitality[id]
			player:SetAttribute("PenSlot" .. id, Profile.PenSlot(session.state, id))
			player:SetAttribute("PetTeamSlot" .. id, slot)
			player:SetAttribute("PetLevel" .. id, row.level)
			player:SetAttribute("PetHP" .. id, if vitals then vitals.hp else Tuning.MaxHealth)
			player:SetAttribute("PetDown" .. id, vitals ~= nil and vitals.down)
			published[id] = true
		end
	end
	for id in session.publishedPets or {} do
		if not published[id] then
			for _, prefix in { "PenSlot", "PetTeamSlot", "PetLevel", "PetHP", "PetDown" } do
				player:SetAttribute(prefix .. id, nil)
			end
		end
	end
	session.publishedPets = published
	local team = {}
	for slot = 1, Team.MaxSlots do
		if slots[slot] then
			table.insert(team, slots[slot])
		end
	end
	session.combatTeam = table.freeze(team)
	player:SetAttribute("BatLevel", view.level)
	player:SetAttribute("BatCount", view.count)
	player:SetAttribute("BatRole", view.role)
	player:SetAttribute("BatPenSlot", view.slot)
	player:SetAttribute("BatPower", view.power)
	player:SetAttribute("BatPlayerLevel", view.playerLevel)
	player:SetAttribute("BatXP", view.xp)
	player:SetAttribute("BatCash", view.cash)
	player:SetAttribute("BatRate", view.rate)
	player:SetAttribute("BatEquipRevision", if session.state then session.state.equipRevision else 0)
	player:SetAttribute("BatRevision", view.revision)
	publishEconomy(session)
	snapshotEvent:FireClient(player, view)
	profileChanged:Fire(player)
end

local function publishLedger(session)
	local player, state = session.player, session.state
	if player.Parent == Players and session.status == "Ready" then
		player:SetAttribute("BatCash", Profile.Cash(state, Profile.Now(), pendingUnits(session)))
	end
end

local function mergeProgress(session, draft)
	draft.vitality = table.clone(session.vitality)
	if session.tutorialStep then
		draft.tutorial = session.tutorialStep
		draft.tutorialVersion = TUTORIAL_VERSION
	end
	if session.trainedPower > draft.power then
		Profile.SetPower(draft, session.trainedPower)
	end
	-- Encounter cash is a monotonic per-session total, so merging any draft is idempotent.
	local applied = draft.sessionEarned
	local done = if applied and applied.token == session.token then applied.units else 0
	if session.earnedUnits > done then
		draft.cashUnits += session.earnedUnits - done
		draft.sessionEarned = { token = session.token, units = session.earnedUnits }
	end
	for id, at in session.pendingClears do
		draft.clears[id] = draft.clears[id] or at
	end
	for rewardId in session.pendingRewardIds do
		if not draft.rewardIds[rewardId] then
			draft.rewardIds[rewardId] = true
			table.insert(draft.rewardOrder, rewardId)
			if #draft.rewardOrder > 128 then
				draft.rewardIds[table.remove(draft.rewardOrder, 1)] = nil
			end
		end
	end
	for slot, expires in session.cooldowns do
		draft.cooldowns[slot] = math.max(expires, draft.cooldowns[slot] or 0)
	end
	for slot, expires in draft.cooldowns do
		if expires <= draft.settledAt / 1000 then
			draft.cooldowns[slot] = nil
		end
	end
end

local function commit(session, draft, operation, closing)
	local ok, saved
	for attempt = 1, 3 do
		ok, saved = Profile.Commit(session.player.UserId, session.token, session.state, draft, operation, closing)
		if ok then
			break
		end
		session.status = "Saving"
		publish(session)
		if attempt < 3 then
			task.wait(attempt)
		end
	end
	if ok and saved then
		session.state = saved
		session.trainedPower = math.max(session.trainedPower, saved.power)
		session.status = "Ready"
		for id in session.pendingClears do
			if saved.clears[id] then
				session.pendingClears[id] = nil
			end
		end
		for rewardId in session.pendingRewardIds do
			if saved.rewardIds[rewardId] then
				session.pendingRewardIds[rewardId] = nil
			end
		end
		return true
	end
	if ok then
		session.status = "Session unavailable"
	else
		session.status = "Saving"
		session.recovery = { draft = draft, operation = operation, closing = closing }
	end
	publish(session)
	return false
end

local function reconcile(session)
	local recovery = session.recovery
	if not recovery then
		return
	end
	session.recovery = nil
	if commit(session, recovery.draft, recovery.operation, recovery.closing) then
		publish(session)
	end
end

local function active(session)
	local lease = session.state and session.state.lease
	return lease and session.status == "Ready" and not session.leaving and lease.untilMs > Profile.Now()
end

local function ownPlot(player)
	local plot = B.Plot(player:GetAttribute("PlotNumber"))
	return if plot and plot:GetAttribute("OwnerUserId") == player.UserId then plot else nil
end

function PetRoleManager.GetCombatTeam(player)
	local session = sessions[player]
	return if session then session.combatTeam or emptyTeam else emptyTeam
end

local function setVitals(session, id, hp, down)
	session.vitality[id] = { hp = hp, down = down }
	session.player:SetAttribute("PetHP" .. id, hp)
	session.player:SetAttribute("PetDown" .. id, down)
	session.dirtyAt = session.dirtyAt or os.clock()
end

function PetRoleManager.DamagePet(player, id, damage)
	local session = sessions[player]
	if not session or not active(session) or Profile.TeamSlot(session.state, id) == 0 then
		return false
	end
	local vitals = session.vitality[id]
	if vitals and vitals.down then
		return false
	end
	local hp = math.max(0, (if vitals then vitals.hp else Tuning.MaxHealth) - damage)
	setVitals(session, id, hp, hp == 0)
	return true
end

-- Only elapsed time with a living owner inside their own plot counts toward recovery.
function PetRoleManager.HealAtPlot(player, root, elapsed)
	local session = sessions[player]
	if not session or not active(session) or not next(session.vitality) then
		return
	end
	local plot = ownPlot(player)
	local apron = plot and plot:FindFirstChild("PlotApron")
	if not apron or not root then
		player:SetAttribute("PetHealingAtHome", false)
		return
	end
	local p = apron.CFrame:PointToObjectSpace(root.Position)
	local atHome = math.abs(p.X) <= apron.Size.X / 2 and math.abs(p.Z) <= apron.Size.Z / 2 and p.Y >= -1 and p.Y <= 12
	player:SetAttribute("PetHealingAtHome", atHome)
	if not atHome then
		return
	end
	for id, vitals in session.vitality do
		if session.state.owned[id] and vitals.hp < Tuning.MaxHealth then
			local hp = math.min(Tuning.MaxHealth, vitals.hp + elapsed * Tuning.MaxHealth / Tuning.HealSeconds)
			setVitals(session, id, hp, vitals.down and hp < Tuning.MaxHealth)
		end
	end
end

local function near(player, target, distance)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return target
		and target:IsA("BasePart")
		and humanoid
		and humanoid.Health > 0
		and root
		and root:IsA("BasePart")
		and (root.Position - target.Position).Magnitude <= distance
end

local function nearPen(player)
	local plot = ownPlot(player)
	return if plot then near(player, B.Dispatch(plot), B.PenReach) or near(player, B.Gate(plot), B.PenReach) else false
end

local function nearTraining(player)
	local plot = ownPlot(player)
	return plot and near(player, B.TrainingDeck(plot), B.PenReach)
end

-- ── Feedback receipts (presentation only; emitted after the result is applied) ────────────────

local function rootPosition(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root.Position else nil
end

local function trainingOrigin(player)
	local plot = ownPlot(player)
	local deck = plot and B.TrainingDeck(plot)
	return if deck and deck:IsA("BasePart") then deck.Position else rootPosition(player)
end

-- Level receipt when playerLevel rose from `before`. firstOfSession marks the first level-up
-- after join (the full sting in the F5 cue policy).
local function noteLevel(session, before, origin)
	local after = session.playerLevel
	if type(before) ~= "number" or type(after) ~= "number" or after <= before then
		return
	end
	local first = not session.levelNotified
	session.levelNotified = true
	-- A per-session counter keeps ids unique after a rebirth resets playerLevel.
	session.levelReceipts = (session.levelReceipts or 0) + 1
	Feedback.Emit(session.player, "Level", ("level:%s:%d:%d"):format(session.token, after, session.levelReceipts), {
		from = before,
		to = after,
		firstOfSession = first,
		origin = origin,
	})
end

-- Placed / Evolved receipts from a committed RoleRequest, by diffing the pre-commit state.
local function noteCommit(session, action, before, after, sequence)
	local player, token = session.player, session.token
	if action == "Assign" or action == "AssignBest" then
		local places = {}
		for spot = 1, B.PlaceCount do
			local key = tostring(spot)
			local species = after.places[key]
			if species and species ~= before.places[key] then
				table.insert(places, { place = spot, species = species })
			end
		end
		if #places > 0 then
			Feedback.Emit(player, "Placed", ("placed:%s:%d"):format(token, sequence), {
				places = places,
				best = action == "AssignBest",
			})
		end
	elseif action == "Evolve" or action == "EvolveAll" then
		for _, id in Catalog.Order do
			local old, new = before.owned[id], after.owned[id]
			if old and new and new.level > old.level then
				Feedback.Emit(player, "Evolved", ("evolved:%s:%d:%s"):format(token, sequence, id), {
					species = id,
					fromLevel = old.level,
					toLevel = new.level,
					all = action == "EvolveAll",
				})
			end
		end
	end
end

-- Economy receipts from a committed RoleRequest (kinds proposed to FeedbackContract; until the
-- contract lists them FeedbackReceipts warns once and drops them, and the Notice toast still plays).
local function noteEconomy(session, action, before, after, sequence)
	local player, token = session.player, session.token
	local id = ("econ:%s:%s"):format(token, tostring(sequence))
	if action == "BuyStation" then
		Feedback.Emit(player, "Upgraded", id, {
			key = "station",
			fromRank = before.stationTier or 1,
			toRank = after.stationTier or 1,
			origin = trainingOrigin(player),
		})
	elseif action == "BuyUpgrade" then
		for _, row in Progression.Upgrades do
			local from, to = Progression.Rank(before, row.key), Progression.Rank(after, row.key)
			if to > from then
				Feedback.Emit(player, "Upgraded", id .. ":" .. row.key, { key = row.key, fromRank = from, toRank = to })
			end
		end
	elseif action == "BuyPotion" or action == "UsePotion" then
		return
	elseif action == "Rebirth" then
		Feedback.Emit(player, "Reborn", id, {
			count = after.rebirths or 0,
			multiplier = Progression.RebirthMultiplier(after.rebirths or 0),
		})
	else
		local trail = string.find(action, "Trail") ~= nil
		local was = if trail then before.trails else before.auras
		local now = if trail then after.trails else after.auras
		Feedback.Emit(player, "GearChanged", id, {
			slot = if trail then "Trail" else "Aura",
			item = now.equipped,
			previous = was.equipped,
			unlocked = now.equipped ~= nil and not was.owned[now.equipped],
			origin = rootPosition(player),
		})
	end
end

local function setPrimary(state, species)
	state.primaryId = species
	if species then
		state.lastKitId = species
	end
	state.equipRevision += 1
end

local function removeFromPen(state, species)
	local place = Profile.PenSlot(state, species)
	if place > 0 then
		state.places[tostring(place)] = nil
	end
end

local function equip(state, species)
	local oldPrimary = state.primaryId
	if oldPrimary == species then
		return false
	end
	removeFromPen(state, species)
	local oldSupportSlot = state.supportSlots[species]
	state.supportSlots[species] = nil
	if oldSupportSlot and oldPrimary then
		state.supportSlots[oldPrimary] = oldSupportSlot
	end
	setPrimary(state, species)
	return true
end

local function removeFromTeam(state, species)
	local slot = Profile.TeamSlot(state, species)
	if slot == 0 then
		return false
	end
	if slot > 1 then
		state.supportSlots[species] = nil
	else
		local nextPrimary, firstSlot
		for id, supportSlot in state.supportSlots do
			if not firstSlot or supportSlot < firstSlot then
				nextPrimary, firstSlot = id, supportSlot
			end
		end
		if nextPrimary then
			state.supportSlots[nextPrimary] = nil
		end
		setPrimary(state, nextPrimary)
	end
	return true
end

local function addSupport(state, species)
	if not state.primaryId then
		return false, "Choose a primary first"
	end
	if Profile.TeamSlot(state, species) ~= 0 then
		return false, "This pet is already on your team"
	end
	local taken = {}
	for _, slot in state.supportSlots do
		taken[slot] = true
	end
	for slot = 2, state.teamCapacity do
		if not taken[slot] then
			local earning = if Profile.PenSlot(state, species) > 0
				then Starters.Rate(species, state.owned[species].level)
				else 0
			removeFromPen(state, species)
			state.supportSlots[species] = slot
			local message = Starters.ById[species].Name .. " joined as support"
			if earning > 0 then
				message ..= string.format(" · −$%d/s", earning)
			end
			return true, message, true
		end
	end
	return false, "Your pet team is full"
end

local function buyTeamSlot(state, slot)
	if slot ~= state.teamCapacity + 1 or slot > Team.MaxSlots then
		return false, "Choose the next locked team slot"
	end
	local units = Profile.CashUnits(Team.SlotPrices[slot])
	if state.cashUnits < units then
		return false, "You need more Cash for this team slot"
	end
	state.cashUnits -= units
	state.teamCapacity = slot
	return true, "Team slot " .. slot .. " unlocked", true
end

local function assign(state, place, species)
	local old = Profile.PenSlot(state, species)
	if old == place then
		return false
	end
	if old > 0 then
		state.places[tostring(old)] = nil
	end
	removeFromTeam(state, species)
	state.places[tostring(place)] = species
	return true
end

local function grantLot(state, key, grantId)
	table.insert(state.packLots, { id = grantId, tier = key, catalogVersion = Catalog.Version, at = Profile.Now() })
	state.packs.Guardian += 1
end

local function openPack(state, command, luck)
	local action = command.action
	local key = command.pack
	if action == "OpenYardPack" then
		key = "Yard"
	elseif action == "OpenGuardianPack" then
		key = if state.packs.Guardian > #state.packLots then "Guardian" else state.packLots[1] and state.packLots[1].tier
	end
	local count = command.quantity or 1
	if type(count) ~= "number" or count % 1 ~= 0 or count < 1 or count > 10 then
		return false, "Open up to ten wrappers at once"
	end
	local legacy = key == "Yard" or key == "Guardian"
	local pack = Catalog.Packs[key]
	if legacy then
		local available = state.packs[key] - (if key == "Guardian" then #state.packLots else 0)
		if available < count then
			return false, "No more wrappers of this type"
		end
		state.packs[key] -= count
	else
		if not pack and key ~= "Mystery" then
			return false, "Unknown wrapper"
		end
		local indices = {}
		for i, lot in state.packLots do
			if lot.tier == key then
				table.insert(indices, i)
				if #indices == count then break end
			end
		end
		if #indices < count then
			return false, "No more wrappers of this type"
		end
		for i = #indices, 1, -1 do
			table.remove(state.packLots, indices[i])
		end
		state.packs.Guardian -= count
	end
	if key == "Mystery" then
		local names = {}
		for i = 1, count do
			local tier = Catalog.RollTier(Catalog.Mystery, rollRandom)
			grantLot(state, tier, command.session .. ":m:" .. command.sequence .. ":" .. i)
			table.insert(names, Catalog.Packs[tier].name)
		end
		return true, table.concat(names, ", "), true
	end
	local draws = {}
	local drawCount = if pack then pack.draws elseif key == "Yard" then 1 else 4
	for _ = 1, count * drawCount do
		local id = if pack then Catalog.Roll(pack, luck, rollRandom) else Starters.Order[rollRandom:NextInteger(1, #Starters.Order)]
		local owned = state.owned[id]
		local level = if owned then owned.level else 1
		table.insert(draws, { species = id, level = level, new = not state.discovered[id] })
		state.owned[id] = { count = (if owned then owned.count else 0) + 1, level = level }
		state.discovered[id] = true
	end
	return true, "Added " .. #draws .. " pet cards", true, draws
end

local function mutate(state, command, luck)
	local action = command.action
	-- Owner 2026-11-28: the starter is a one-card pack that always holds Echowing. ChooseStarter
	-- stays as an alias so an older client cannot pick a different starter.
	if action == "OpenStarterPack" or action == "ChooseStarter" then
		local starter = Tutorial.StarterSpecies
		if state.starter then
			return true, "Starter pack already opened", false
		end
		state.starter = starter
		state.tutorial = 1
		state.tutorialVersion = TUTORIAL_VERSION
		state.discovered[starter] = true
		state.owned[starter] = { count = 1, level = 1 }
		equip(state, starter)
		return true, Catalog.Pets[starter].name .. " joined you", true, { { species = starter, level = 1, new = true } }
	end
	if not state.starter then
		return false, "Open your starter pack first"
	end
	if action == "ClaimDaily" then
		-- Proposal: one claim per UTC day; every day grants the Day 1 tier until the seven-day
		-- ladder is wired (Fresh 03:44 "Day 1 claimed! +1 Hero Pack!"; later days open).
		local day = os.time() // 86400
		if state.dailyDay == day then
			return false, "Come back tomorrow for your next reward"
		end
		state.dailyDay = day
		state.dailyClaims = (state.dailyClaims or 0) + 1
		grantLot(state, Tutorial.DailyPack, command.session .. ":daily:" .. day)
		return true, "Day " .. state.dailyClaims .. " claimed! +1 " .. Catalog.Packs[Tutorial.DailyPack].name, true
	end
	local species = command.species
	local name = Catalog.Pets[species].name
	local row = state.owned[species]
	if action == "OpenPack" or action == "OpenGuardianPack" or action == "OpenYardPack" then
		return openPack(state, command, luck)
	end
	if action == "ClaimIndex" then
		local band = command.band
		local percent = Catalog.Bonuses[band]
		if not percent or state.claimed[band] then return false, "Index bonus unavailable" end
		for _, id in Catalog.Bands[band] do
			if not state.discovered[id] then return false, "Discover every pet in this row first" end
		end
		state.claimed[band] = true
		local tier = Catalog.ClaimPacks[band]
		if tier then
			grantLot(state, tier, command.session .. ":index:" .. band)
		end
		return true, band .. " complete · +" .. percent .. "% Cash & Power", true
	end
	if action == "BuyTeamSlot" then
		return buyTeamSlot(state, command.slot)
	end
	if action == "EquipBest" then
		local best = Starters.Best(state.owned)
		if not best then
			return false, "No combat pet is available"
		end
		species, row, name = best, state.owned[best], Starters.ById[best].Name
	end
	if not row then
		return false, "This pet is unavailable"
	end
	if not Starters.ById[species] and (action == "Equip" or action == "AddSupport" or action == "PenEquip" or action == "Assign") then
		return false, "This pet is in your collection. Its world rig is in development."
	end
	if action == "AddSupport" then
		return addSupport(state, species)
	end
	if action == "Equip" or action == "EquipBest" or action == "PenEquip" then
		local earning = if Profile.PenSlot(state, species) > 0 then Starters.Rate(species, row.level) else 0
		local changed = equip(state, species)
		local message = if earning > 0
			then string.format(name .. " joined you · −$%d/s", earning)
			else name .. " is equipped"
		return true, message, changed
	elseif action == "Unequip" then
		local wasPrimary = state.primaryId == species
		local changed = removeFromTeam(state, species)
		local message = if wasPrimary and state.primaryId
			then Starters.ById[state.primaryId].Name .. " is now primary"
			else name .. " is available"
		return true, message, changed
	elseif action == "Assign" then
		local resident = state.places[tostring(command.slot)]
		if resident and resident ~= species then
			return false, "Remove this resident first"
		end
		local changed = assign(state, command.slot, species)
		local message = if changed
			then string.format(name .. " is earning +$%d/s", Starters.Rate(species, row.level))
			else name .. " already lives here"
		return true, message, changed
	elseif action == "Remove" then
		if state.places[tostring(command.slot)] ~= species then
			return false, "This place is empty"
		end
		state.places[tostring(command.slot)] = nil
		return true, name .. " is available", true
	elseif action == "AssignBest" then
		local changed = false
		for _, id in Starters.CombatOrder do
			if state.owned[id] and Profile.TeamSlot(state, id) == 0 and Profile.PenSlot(state, id) == 0 then
				for spot = 1, B.PlaceCount do
					if not state.places[tostring(spot)] then
						assign(state, spot, id)
						changed = true
						break
					end
				end
			end
		end
		return true, if changed then "Pen residents assigned" else "Current assignments kept", changed
	elseif action == "Evolve" then
		if row.level >= B.MaxLevel or row.count < B.EvolutionCopies then
			return false, "Evolution needs five copies and a level below five"
		end
		state.owned[species] = { count = row.count - (B.EvolutionCopies - 1), level = row.level + 1 }
		return true, name .. " evolved to Lv " .. (row.level + 1), true
	elseif action == "EvolveAll" then
		local promotions = 0
		for id, owned in state.owned do
			if owned.level < B.MaxLevel and owned.count >= B.EvolutionCopies then
				state.owned[id] = { level = owned.level + 1, count = owned.count - (B.EvolutionCopies - 1) }
				promotions += 1
			end
		end
		return true, string.format("Evolved %d species", promotions), promotions > 0
	end
	return false, "Unknown pet action"
end

-- ── Economy: training lift, permanent upgrades, trails, auras and rebirth ─────────────────────
-- Each purchase binds to the quoted tier or rank (command.rank) so a stale board or panel can never
-- buy a second step at the first step's price. Prices and effects come from Shared.Progression.

local economyActions = {
	BuyStation = true,
	BuyUpgrade = true,
	BuyTrail = true,
	EquipTrail = true,
	UnequipTrail = true,
	BuyAura = true,
	EquipAura = true,
	UnequipAura = true,
	Rebirth = true,
	BuyPotion = true,
	UsePotion = true,
}

local function spend(state, cash)
	local units = Profile.CashUnits(cash)
	if state.cashUnits < units then
		return false, Progression.Short(math.ceil((units - state.cashUnits) / Profile.CashUnits(1)))
	end
	state.cashUnits -= units
	return true
end

local function nearStation(player)
	local plot = ownPlot(player)
	if not plot then
		return false
	end
	local point = plot:FindFirstChild("TrainingPoint")
	local stand = point and point:FindFirstChild("UpgradeStand")
	local case = stand and stand:FindFirstChild("Case")
	return near(player, B.TrainingDeck(plot), Progression.Station.Reach) or near(player, case, Progression.Station.Reach)
end

local function gearAction(state, kind, verb, id)
	local slot = if kind == "Trail" then state.trails else state.auras
	local row = if kind == "Trail" then Progression.TrailById[id] else Progression.AuraById[id]
	if verb == "Unequip" then
		local current = slot.equipped
		if not current then
			return false, "Nothing is equipped"
		end
		slot.equipped = nil
		local old = if kind == "Trail" then Progression.TrailById[current] else Progression.AuraById[current]
		return true, (if old then old.name else kind) .. " unequipped", true
	end
	if not row then
		return false, "This item is unavailable"
	end
	local effect = if kind == "Trail"
		then string.format("Walk speed %d", Progression.BaseWalkSpeed + (row.speed or 0))
		else string.format("×%g Power & health", row.multiplier or 1)
	if verb == "Equip" or slot.owned[id] then
		if not slot.owned[id] then
			return false, "Buy " .. row.name .. " first"
		end
		if slot.equipped == id then
			return true, row.name .. " is already equipped", false
		end
		slot.equipped = id
		return true, row.name .. " equipped · " .. effect, true
	end
	local paid, short = spend(state, row.price)
	if not paid then
		return false, "Need $" .. short .. " more for " .. row.name
	end
	slot.owned[id] = true
	slot.equipped = id
	return true, row.name .. " unlocked · " .. effect, true
end

local function economy(session, state, command)
	local action = command.action
	local player = session.player
	if action == "BuyStation" then
		local tier = state.stationTier or 1
		if command.rank ~= tier then
			return false, "The lift changed. Check its new price."
		end
		if tier >= Progression.Station.MaxTier then
			return false, "Your lift is at its top level"
		end
		if not nearStation(player) then
			return false, "Stand at your lift to upgrade it"
		end
		local paid, short = spend(state, Progression.StationPrice(tier))
		if not paid then
			return false, "Need $" .. short .. " more to upgrade your lift"
		end
		state.stationTier = tier + 1
		local gain = Progression.StationGain(tier + 1) * Progression.PowerMultiplier(state, serverNow())
		return true,
			string.format("Lift level %d · +%s Power per rep", tier + 1, Progression.Short(math.floor(gain + 0.5))),
			true
	elseif action == "BuyUpgrade" then
		local key = command.item
		local row = if type(key) == "string" then Progression.UpgradeByKey[key] else nil
		if not row then
			return false, "This upgrade is unavailable"
		end
		local rank = Progression.Rank(state, key)
		if command.rank ~= rank then
			return false, "Upgrades changed. Check the new price."
		end
		local price = Progression.UpgradePrice(key, rank)
		if not price then
			return false, row.name .. " is maxed"
		end
		local paid, short = spend(state, price)
		if not paid then
			return false, "Need $" .. short .. " more for " .. row.name
		end
		if key == "carry" then
			state.capacityRanks = rank + 1
		else
			state.upgrades[key] = rank + 1
		end
		return true, row.name .. " · " .. Progression.UpgradeText(key, rank + 1), true
	elseif action == "Rebirth" then
		local done = state.rebirths or 0
		if command.rank ~= done then
			return false, "Rebirth changed. Check the new requirement."
		end
		local need = Progression.RebirthLevel(done)
		if (state.playerLevel or 1) < need then
			return false, "Reach level " .. need .. " to rebirth"
		end
		if (player:GetAttribute("CarriedPacks") or 0) + (player:GetAttribute("ReservedPacks") or 0) > 0 then
			-- proposal: the source never films a rebirth with field cargo; bank first so no wrapper is lost.
			return false, "Bank your carried packs before you rebirth"
		end
		state.rebirths = done + 1
		Profile.SetPower(state, 0)
		return true,
			string.format("Rebirth %d · ×%g Cash & Power", done + 1, Progression.RebirthMultiplier(done + 1)),
			true
	end
	if action == "BuyPotion" or action == "UsePotion" then
		local row = if type(command.item) == "string" then Progression.PotionById[command.item] else nil
		if not row then
			return false, "This potion is unavailable"
		end
		local potions = state.potions
		local now = serverNow()
		if action == "UsePotion" then
			local count = potions.items[row.id] or 0
			if count <= 0 then
				return false, "You have no " .. row.name .. " left"
			end
			potions.items[row.id] = count - 1
			-- ref: a second dose adds five minutes to the running timer (Fresh 24:49–24:56).
			potions.active[row.id] = math.max(now, potions.active[row.id] or 0) + row.seconds
			return true, string.format("%s · ×%g %s", row.name, row.multiplier, row.effect), true
		end
		local stock = Progression.PotionStock(potions, row.id, now)
		if stock <= 0 then
			local wait = math.max(0, (potions.restockAt[row.id] or now) - now)
			return false, string.format("%s is sold out · restocks in %d:%02d", row.name, wait // 60, wait % 60)
		end
		local paid, short = spend(state, row.price)
		if not paid then
			return false, "Need $" .. short .. " more for " .. row.name
		end
		if potions.restockAt[row.id] and now >= potions.restockAt[row.id] then
			potions.restockAt[row.id] = nil
		end
		potions.stock[row.id] = stock - 1
		potions.restockAt[row.id] = potions.restockAt[row.id] or now + Progression.PotionRestockSeconds
		potions.items[row.id] = (potions.items[row.id] or 0) + 1
		return true, row.name .. " added to your items", true
	end
	local kind = if string.find(action, "Trail") then "Trail" else "Aura"
	local verb = string.gsub(action, kind, "")
	return gearAction(state, kind, verb, command.item)
end

-- ── Robux grants (CommerceManager is the only caller) ───────────────────────────────────────────
-- grant = { kind = "lift" | "upgrade" | "trail" | "aura" | "potion" | "rebirthSkip", key? }
-- A grant that can no longer apply (a gear item already owned, a maxed row) pays its cash price instead.

local function applyGrant(state, grant)
	local kind, key = grant.kind, grant.key
	if kind == "lift" then
		local tier = state.stationTier or 1
		if tier >= Progression.Station.MaxTier then
			state.cashUnits += Profile.CashUnits(Progression.StationPrice(tier - 1))
			return "Lift already at its top level · cash refunded", "BuyStation"
		end
		state.stationTier = tier + 1
		return string.format("Lift level %d", tier + 1), "BuyStation"
	elseif kind == "upgrade" then
		local row = Progression.UpgradeByKey[key]
		if not row then
			return nil
		end
		local rank = Progression.Rank(state, key)
		if rank >= row.cap then
			state.cashUnits += Profile.CashUnits(Progression.UpgradePrice(key, rank - 1) or 0)
			return row.name .. " is maxed · cash refunded", "BuyUpgrade"
		end
		if key == "carry" then
			state.capacityRanks = rank + 1
		else
			state.upgrades[key] = rank + 1
		end
		return row.name .. " · " .. Progression.UpgradeText(key, rank + 1), "BuyUpgrade"
	elseif kind == "trail" or kind == "aura" then
		local row = if kind == "trail" then Progression.TrailById[key] else Progression.AuraById[key]
		local slot = if kind == "trail" then state.trails else state.auras
		if not row then
			return nil
		end
		if slot.owned[key] then
			state.cashUnits += Profile.CashUnits(row.price)
			return row.name .. " already owned · $" .. Progression.Short(row.price) .. " instead", "Equip" .. (if kind == "trail" then "Trail" else "Aura")
		end
		slot.owned[key] = true
		slot.equipped = key
		return row.name .. " unlocked", "Buy" .. (if kind == "trail" then "Trail" else "Aura")
	elseif kind == "potion" then
		local row = Progression.PotionById[key]
		if not row then
			return nil
		end
		state.potions.items[key] = (state.potions.items[key] or 0) + 1
		return row.name .. " added to your items", "BuyPotion"
	elseif kind == "rebirthSkip" then
		-- proposal (production/08): a paid skip advances the rebirth count and keeps current Power.
		state.rebirths = (state.rebirths or 0) + 1
		return string.format("Rebirth %d · ×%g Cash & Power", state.rebirths, Progression.RebirthMultiplier(state.rebirths)), "Rebirth"
	end
	return nil
end

-- Read-only check before prompting: can this grant still do something for the player?
function PetRoleManager.QuoteGrant(player, grant)
	local session = sessions[player]
	local state = session and session.state
	if not state or not active(session) then
		return false, "Profile is loading"
	end
	if not state.starter then
		return false, "Choose a starter first"
	end
	local kind, key = grant.kind, grant.key
	if kind == "lift" then
		local tier = state.stationTier or 1
		if tier >= Progression.Station.MaxTier then
			return false, "The lift is at its top level"
		end
		return true, nil, Progression.StationRobux(tier)
	elseif kind == "upgrade" then
		local price = Progression.UpgradeRobux(key, Progression.Rank(state, key))
		return price ~= nil, if price then nil else "No Robux step for this row", price
	elseif kind == "trail" or kind == "aura" then
		local row = if kind == "trail" then Progression.TrailById[key] else Progression.AuraById[key]
		local slot = if kind == "trail" then state.trails else state.auras
		if not row or not row.robux then
			return false, "This item is unavailable"
		end
		if slot.owned[key] then
			return false, "Already owned"
		end
		return true, nil, row.robux
	elseif kind == "potion" then
		local row = Progression.PotionById[key]
		return row ~= nil, if row then nil else "This potion is unavailable", row and row.robux
	elseif kind == "rebirthSkip" then
		return true, nil, Progression.RebirthSkipPrice(state.rebirths or 0)
	end
	return false, "Unknown purchase"
end

-- Apply one verified Robux receipt (or a gift addressed to this player) exactly once. Yields for the
-- commit. Returns saved, message.
function PetRoleManager.ApplyPurchase(player, purchaseId, grant, giftFrom)
	local session = sessions[player]
	if not session or type(purchaseId) ~= "string" or #purchaseId == 0 or #purchaseId > 160 then
		return false
	end
	while session.busy and not session.leaving do
		task.wait()
	end
	if not active(session) or not session.state.starter then
		return false
	end
	if session.state.paidReceipts[purchaseId] then
		return true, "Already applied"
	end
	session.busy = true
	local before = session.state
	local draft = Profile.Copy(before)
	Profile.Settle(draft, Profile.Now())
	mergeProgress(session, draft)
	local message, action = applyGrant(draft, grant)
	if not message then
		session.busy = false
		return false, "Unknown purchase"
	end
	draft.paidReceipts[purchaseId] = true
	draft.revision += 1
	local saved = commit(session, draft, "paid:" .. purchaseId, false)
	session.busy = false
	if saved then
		publish(session)
		noteEconomy(session, action, before, draft, "rbx:" .. purchaseId)
		Feedback.Emit(player, "Notice", "rbx-note:" .. purchaseId, {
			tone = "milestone",
			code = "Purchase",
			text = if giftFrom then giftFrom .. " sent you a gift · " .. message else message,
		})
	end
	return saved, message
end

-- Persist (or clear) the recipient of a pending Robux gift for one product so a receipt processed after a
-- server restart still reaches the intended player. Yields for the commit.
function PetRoleManager.SetGiftIntent(player, productId, targetUserId)
	local session = sessions[player]
	if not session then
		return false
	end
	while session.busy and not session.leaving do
		task.wait()
	end
	if not active(session) then
		return false
	end
	local key = tostring(productId)
	if session.state.pendingGifts[key] == targetUserId then
		return true
	end
	session.busy = true
	local draft = Profile.Copy(session.state)
	Profile.Settle(draft, Profile.Now())
	mergeProgress(session, draft)
	draft.pendingGifts[key] = targetUserId
	local saved = commit(session, draft, "gift-intent:" .. HttpService:GenerateGUID(false), false)
	session.busy = false
	return saved
end

function PetRoleManager.GiftIntent(player, productId)
	local session = sessions[player]
	local state = session and session.state
	return state and state.pendingGifts[tostring(productId)]
end

-- Record that a gift receipt was delivered (to the recipient or their inbox) and clear its intent.
function PetRoleManager.CloseGift(player, purchaseId, productId)
	local session = sessions[player]
	if not session then
		return false
	end
	while session.busy and not session.leaving do
		task.wait()
	end
	if not active(session) then
		return false
	end
	if session.state.paidReceipts[purchaseId] then
		return true
	end
	session.busy = true
	local draft = Profile.Copy(session.state)
	Profile.Settle(draft, Profile.Now())
	mergeProgress(session, draft)
	draft.paidReceipts[purchaseId] = true
	draft.pendingGifts[tostring(productId)] = nil
	local saved = commit(session, draft, "gift-sent:" .. purchaseId, false)
	session.busy = false
	if saved then
		publish(session)
	end
	return saved
end

function PetRoleManager.HasReceipt(player, purchaseId)
	local session = sessions[player]
	return session ~= nil and session.state ~= nil and session.state.paidReceipts[purchaseId] == true
end

local penActions = { OpenPen = true, Assign = true, Remove = true, PenEquip = true, AssignBest = true }
local placeActions = { Assign = true, Remove = true, PenEquip = true }
local clientActions = {
	ChooseStarter = true,
	OpenStarterPack = true,
	ClaimDaily = true,
	Equip = true,
	EquipBest = true,
	Unequip = true,
	AddSupport = true,
	BuyTeamSlot = true,
	Assign = true,
	Remove = true,
	PenEquip = true,
	AssignBest = true,
	Evolve = true,
	EvolveAll = true,
	OpenPack = true,
	ClaimIndex = true,
	OpenYardPack = true,
	OpenGuardianPack = true,
}

local function reply(session, ok, message, packDraws)
	return { ok = ok, message = message, snapshot = session and snapshot(session), packDraws = packDraws }
end

local function handleRequest(player, command)
	local session = sessions[player]
	if not session then
		return reply(nil, false, "Loading your pets…")
	end
	if typeof(command) ~= "table" or type(command.action) ~= "string" then
		return reply(session, false, "Invalid pet action")
	end
	local action = command.action
	if action == "Snapshot" then
		return reply(session, true, "")
	end
	if not active(session) then
		return reply(session, false, "Pet profile is " .. string.lower(session.status))
	end
	if action == "StartTraining" or action == "StopTraining" then
		if action == "StopTraining" or session.training then
			session.training = nil
			player:SetAttribute("BatTraining", false)
			return reply(session, true, "Training stopped")
		end
		if not session.state.starter or not nearTraining(player) then
			return reply(session, false, "Stand at your Deadlift to train")
		end
		session.training = { character = player.Character, nextTick = os.clock() }
		player:SetAttribute("BatTraining", true)
		return reply(session, true, "Training started")
	end
	if
		command.session ~= session.token
		or not Catalog.Pets[command.species]
		or not (clientActions[action] or economyActions[action] or action == "OpenPen")
	then
		return reply(session, false, "Invalid pet action")
	end
	if action == "OpenPen" then
		local allowed = nearPen(player)
		return reply(session, allowed, if allowed then "" else "Stand near your pen to manage places")
	end
	local state = session.state
	local sequence = command.sequence
	if type(sequence) ~= "number" or sequence % 1 ~= 0 or sequence < 1 then
		return reply(session, false, "Invalid request number")
	end
	local recorded = state.clientReceipts[tostring(sequence)]
	if recorded then
		return reply(session, recorded.ok, recorded.message, recorded.packDraws)
	end
	if sequence <= state.clientHigh or sequence > state.clientHigh + 32 then
		return reply(session, false, "Expired request")
	end
	if session.busy then
		return reply(session, false, "Saving pets. Try again.")
	end
	if command.revision ~= state.revision and not economyActions[action] then
		return reply(session, false, "Pets changed. Review the current selection.")
	end
	if economyActions[action] and not state.starter then
		return reply(session, false, "Choose a starter first")
	end
	if penActions[action] and not nearPen(player) then
		return reply(session, false, "Move closer to your pen")
	end
	if action == "BuyTeamSlot" and type(command.slot) ~= "number" then
		return reply(session, false, "Invalid team slot")
	end
	if placeActions[action] then
		local slot = command.slot
		if type(slot) ~= "number" or slot % 1 ~= 0 or slot < 1 or slot > B.PlaceCount then
			return reply(session, false, "Invalid pen place")
		end
		local resident = state.places[tostring(slot)]
		if command.expected ~= (resident or "") or action == "PenEquip" and resident ~= command.species then
			return reply(session, false, "This place changed. Pick a place again.")
		end
	end
	session.busy = true
	local draft = Profile.Copy(state)
	Profile.Settle(draft, Profile.Now())
	mergeProgress(session, draft)
	local ok, message, changed, packDraws
	if economyActions[action] then
		ok, message, changed = economy(session, draft, command)
	else
		ok, message, changed, packDraws = mutate(draft, command, Catalog.Luck(player))
	end
	if changed then
		draft.revision += 1
	end
	Profile.RecordClient(draft, sequence, { ok = ok, message = message, packDraws = packDraws })
	-- A rebirth resets the live Power total before the commit yields, so a training pulse or kill
	-- credited meanwhile lands in the new cycle instead of reviving the old peak.
	local reborn = ok and changed and action == "Rebirth"
	local before = if reborn then { session.trainedPower, session.trainCarry } else nil
	if reborn then
		session.rebirthing = true
		session.trainedPower, session.playerLevel, session.xp, session.trainCarry = 0, 1, 0, 0
	end
	local saved = commit(session, draft, session.token .. ":ui:" .. sequence, false)
	session.busy = false
	if reborn then
		session.rebirthing = nil
		if not saved and before then
			session.trainedPower = before[1] + session.trainedPower
			session.playerLevel, session.xp = Profile.PowerProgress(session.trainedPower)
			session.trainCarry = before[2]
		end
	end
	if not saved then
		return reply(session, false, "Saving could not be confirmed. Try again.")
	end
	if ok and changed and (action == "OpenStarterPack" or action == "ChooseStarter") then
		session.tutorialStep = session.state.tutorial
		player:SetAttribute("TutorialStep", session.tutorialStep)
	end
	if ok and changed then
		local opened = action == "OpenPack" or action == "OpenGuardianPack" or action == "OpenYardPack"
		local equipped = action == "EquipBest" or action == "Equip"
		tutorialAdvance(session, if opened then "Opened" elseif equipped then "Equipped" else nil)
	end
	publish(session)
	if ok and changed then
		if economyActions[action] then
			noteEconomy(session, action, state, draft, sequence)
		else
			noteCommit(session, action, state, draft, sequence)
		end
	end
	return reply(session, ok, message, packDraws)
end

-- Every reply with a message also reaches the player as a Notice receipt. The id includes the
-- request number and message, so a replayed request number dedupes on the client.
local function onRequest(player, command)
	local result = handleRequest(player, command)
	local message = result.message
	-- A successful lift, upgrade, gear or rebirth commit presents through its own receipt
	-- (Upgraded, GearChanged, Reborn); only refusals reach the player as a Notice.
	local economyOk = result.ok and typeof(command) == "table" and economyActions[command.action]
	if type(message) == "string" and message ~= "" and not economyOk then
		local session = sessions[player]
		local action = if typeof(command) == "table" and type(command.action) == "string" then command.action else ""
		local sequence = if typeof(command) == "table" then command.sequence else nil
		local id = if session and type(sequence) == "number" and sequence % 1 == 0
			then ("req:%s:%d:%s"):format(session.token, sequence, message)
			else nil
		Feedback.Emit(player, "Notice", id, {
			tone = if result.ok then "info" else "error",
			code = action,
			text = message,
		})
	end
	return result
end

function PetRoleManager.GetCooldowns(player)
	local result = {}
	local session = sessions[player]
	if session and session.state then
		for slot, expires in session.state.cooldowns do
			result[tonumber(slot) or slot] = expires
		end
		for slot, expires in session.cooldowns do
			result[tonumber(slot) or slot] = math.max(expires, result[tonumber(slot) or slot] or 0)
		end
	end
	return result
end

function PetRoleManager.SetCooldown(player, slot, deadline, lockUntil)
	local session = sessions[player]
	if not session then
		return
	end
	local key = tostring(slot)
	session.cooldowns[key] = math.max(deadline, session.cooldowns[key] or 0)
	if lockUntil then
		session.cooldowns.lockUntil = math.max(lockUntil, session.cooldowns.lockUntil or 0)
	end
end

-- Compatibility: the prototype per-kill pack grant (YardEncounters and the PetCombatManager
-- fallback). New encounter code goes through EncounterRewards → CreditEncounter.
function PetRoleManager.AwardYardPack(player, rewardId, guardian)
	local session = sessions[player]
	if not session or type(rewardId) ~= "string" or #rewardId > 120 or #rewardId == 0 then
		return false
	end
	while session.busy and not session.leaving do
		task.wait()
	end
	if not active(session) or not session.state.starter then
		return false
	end
	if session.state.rewardIds[rewardId] then
		return true
	end
	session.busy = true
	local draft = Profile.Copy(session.state)
	Profile.Settle(draft, Profile.Now())
	mergeProgress(session, draft)
	local pack = if guardian then "Guardian" else "Yard"
	draft.packs[pack] += 1
	draft.revision += 1
	draft.rewardIds[rewardId] = true
	table.insert(draft.rewardOrder, rewardId)
	if #draft.rewardOrder > 128 then
		draft.rewardIds[table.remove(draft.rewardOrder, 1)] = nil
	end
	local saved = commit(session, draft, session.token .. ":reward:" .. rewardId, false)
	session.busy = false
	if saved then
		publish(session)
	end
	return saved
end

-- ── Encounter rewards (EncounterRewards.luau is the only caller) ──────────────────────────────

local function publishProgress(session)
	local player = session.player
	if player.Parent ~= Players or not session.state then
		return
	end
	player:SetAttribute(
		"BatPower",
		if session.rebirthing then session.trainedPower else math.max(session.state.power, session.trainedPower)
	)
	player:SetAttribute("BatPlayerLevel", session.playerLevel)
	player:SetAttribute("BatXP", session.xp)
	player:SetAttribute("BatCash", Profile.Cash(session.state, Profile.Now(), pendingUnits(session)))
	tutorialAdvance(session)
	profileChanged:Fire(player)
end

local function persistSoon(session)
	while session.busy and not session.leaving do
		task.wait()
	end
	if not session.busy and not session.leaving then
		checkpoint(session, false)
	end
end

-- Credit one encounter payout exactly once per (player, rewardId). Never yields: cash and Power
-- land in the session ledger immediately and reach the profile at the next commit. A guardian
-- payout (payout.guardianId) also records the distinct clear and schedules a commit now.
-- Returns ok, { duplicate, firstClear }.
function PetRoleManager.CreditEncounter(player, rewardId, payout)
	local session = sessions[player]
	if not session or type(rewardId) ~= "string" or #rewardId == 0 or #rewardId > 120 or type(payout) ~= "table" then
		return false
	end
	if not active(session) then
		return false
	end
	if session.credited[rewardId] or session.state.rewardIds[rewardId] then
		return true, { duplicate = true }
	end
	session.credited[rewardId] = true
	table.insert(session.creditOrder, rewardId)
	if #session.creditOrder > SESSION_CREDIT_MEMORY then
		session.credited[table.remove(session.creditOrder, 1)] = nil
	end
	local cash = math.round((tonumber(payout.cash) or 0) * Progression.CashMultiplier(session.state))
	local power = math.round((tonumber(payout.power) or 0) * Progression.PowerMultiplier(session.state, serverNow()))
	local levelBefore = session.playerLevel
	if cash > 0 then
		session.earnedUnits += Profile.CashUnits(cash)
	end
	if power > 0 then
		local base = if session.rebirthing
			then session.trainedPower
			else math.max(session.trainedPower, session.state.power)
		session.trainedPower = base + power
		session.playerLevel, session.xp = Profile.PowerProgress(session.trainedPower)
	end
	local firstClear = false
	local guardianId = payout.guardianId
	if type(guardianId) == "string" then
		firstClear = not (session.state.clears[guardianId] or session.pendingClears[guardianId])
		if firstClear then
			session.pendingClears[guardianId] = Profile.Now()
		end
		session.pendingRewardIds[rewardId] = true
		task.spawn(persistSoon, session)
	else
		session.dirtyAt = session.dirtyAt or os.clock()
	end
	publishProgress(session)
	if session.playerLevel ~= levelBefore then
		applyCharacter(session)
	end
	noteLevel(session, levelBefore, rootPosition(player))
	return true, { duplicate = false, firstClear = firstClear, cash = cash, power = power }
end

-- Bank revealed wrappers once per bankId. Each wrapper keeps its identity in packLots and adds
-- one to the aggregate guardian count (older profiles also have untyped wrappers).
-- Returns saved, receipt.
function PetRoleManager.BankWrappers(player, bankId, wrappers)
	local session = sessions[player]
	if not session or type(bankId) ~= "string" or #bankId == 0 or #bankId > 120 then
		return false
	end
	while session.busy and not session.leaving do
		task.wait()
	end
	if not active(session) then
		return false
	end
	if session.state.bankReceipts[bankId] then
		return true, session.state.bankReceipts[bankId]
	end
	session.busy = true
	local draft = Profile.Copy(session.state)
	local at = Profile.Now()
	Profile.Settle(draft, at)
	mergeProgress(session, draft)
	local ids = {}
	for _, wrapper in wrappers do
		table.insert(draft.packLots, {
			id = wrapper.id,
			tier = wrapper.tier,
			catalogVersion = Catalog.Version,
			zone = wrapper.zone,
			guardianId = wrapper.guardianId,
			at = at,
		})
		draft.packs.Guardian += 1
		table.insert(ids, wrapper.id)
	end
	local receipt = { count = #wrappers, at = at, ids = ids }
	Profile.RecordBank(draft, bankId, receipt)
	draft.revision += 1
	local saved = commit(session, draft, "bank:" .. bankId, false)
	session.busy = false
	if saved then
		tutorialAdvance(session, "Banked")
		publish(session)
	end
	return saved, receipt
end

-- Record one recoverable-loss entry (death before bank) once per lossId. Yields for the commit.
function PetRoleManager.RecordLoss(player, lossId, wrappers)
	local session = sessions[player]
	if not session or type(lossId) ~= "string" or #lossId == 0 or #lossId > 120 or #wrappers == 0 then
		return false
	end
	while session.busy and not session.leaving do
		task.wait()
	end
	if not active(session) then
		return false
	end
	for _, loss in session.state.losses do
		if loss.id == lossId then
			return true
		end
	end
	session.busy = true
	local draft = Profile.Copy(session.state)
	local at = Profile.Now()
	Profile.Settle(draft, at)
	mergeProgress(session, draft)
	local lost = {}
	for _, wrapper in wrappers do
		table.insert(
			lost,
			{ id = wrapper.id, tier = wrapper.tier, zone = wrapper.zone, guardianId = wrapper.guardianId }
		)
	end
	-- TODO(recovery): bind a paid recovery intent to this record and restore exactly these wrappers
	-- to the bank once from a verified receipt (build/01 "Full bags, failure and reconnect";
	-- production/04 "Recover / decline / leave"). Out of scope for this pass.
	Profile.RecordLoss(draft, { id = lossId, at = at, wrappers = lost, recovered = false })
	draft.revision += 1
	local saved = commit(session, draft, "loss:" .. lossId, false)
	session.busy = false
	if saved then
		publish(session)
	end
	return saved
end

function PetRoleManager.HasClear(player, guardianId)
	local session = sessions[player]
	return session ~= nil
		and session.state ~= nil
		and (session.state.clears[guardianId] ~= nil or session.pendingClears[guardianId] ~= nil)
end

-- Read-only ledger for EncounterRewards and the Studio seam. nil until the profile is loaded.
function PetRoleManager.Ledger(player)
	local session = sessions[player]
	local state = session and session.state
	if not state then
		return nil
	end
	return {
		ready = active(session) == true,
		cash = Profile.Cash(state, Profile.Now(), pendingUnits(session)),
		power = if session.rebirthing then session.trainedPower else math.max(state.power, session.trainedPower),
		playerLevel = session.playerLevel,
		packs = table.clone(state.packs),
		packLots = #state.packLots,
		packTiers = lotTiers(state),
		clears = clearsOf(session),
		capacity = Profile.Capacity(state),
		losses = #state.losses,
		lastLoss = state.losses[#state.losses],
		banks = #state.bankOrder,
	}
end

-- Bind only to a verified receipt handler or the server-side Studio fixture.
function PetRoleManager.ApplyPaidLevel(player, receiptId)
	local session = sessions[player]
	if not session or type(receiptId) ~= "string" or #receiptId > 120 or #receiptId == 0 then
		return false
	end
	while session.busy and not session.leaving do
		task.wait()
	end
	if not active(session) then
		return false
	end
	if session.state.paidReceipts and session.state.paidReceipts[receiptId] then
		return true
	end
	local species = session.state.lastKitId or session.state.starter
	local row = session.state.owned[species]
	if not row or row.level >= B.MaxLevel then
		return false
	end
	session.busy = true
	local draft = Profile.Copy(session.state)
	Profile.Settle(draft, Profile.Now())
	mergeProgress(session, draft)
	draft.owned[species] = { count = row.count, level = row.level + 1 }
	draft.paidReceipts[receiptId] = true
	draft.revision += 1
	local saved = commit(session, draft, "paid:" .. session.token .. ":" .. receiptId, false)
	session.busy = false
	if saved then
		publish(session)
	end
	return saved
end

function PetRoleManager.SeedStudio(player, fixture)
	local session = sessions[player]
	if not RunService:IsStudio() or not active(session or {}) or session.busy then
		return false
	end
	local species = Starters.Get(fixture.species).Id
	session.busy = true
	local draft = Profile.Copy(session.state)
	Profile.Settle(draft, Profile.Now())
	mergeProgress(session, draft)
	draft.places = {}
	draft.primaryId = nil
	draft.supportSlots = {}
	draft.teamCapacity = 1
	draft.equipRevision += 1
	if fixture.owned == false then
		session.vitality = {}
		draft.vitality = {}
		draft.starter = nil
		draft.lastKitId = nil
		draft.tutorial = 0
		session.tutorialStep = 0
		draft.discovered = {}
		draft.owned = {}
	else
		if fixture.petHP ~= nil then
			local hp = math.clamp(fixture.petHP, 0, Tuning.MaxHealth)
			local vitals = { hp = hp, down = hp == 0 }
			session.vitality[species] = vitals
			draft.vitality[species] = vitals
		end
		draft.starter = species
		draft.lastKitId = species
		draft.tutorial = fixture.tutorial or Tutorial.Complete
		session.tutorialStep = draft.tutorial
		draft.discovered[species] = true
		draft.owned[species] = { count = fixture.count or 1, level = fixture.level or 1 }
		if fixture.role == "Pen" then
			draft.places[tostring(fixture.slot or 1)] = species
		elseif fixture.role ~= "Unassigned" then
			draft.primaryId = species
		end
	end
	if fixture.power ~= nil then
		Profile.SetPower(draft, fixture.power)
		session.trainedPower = fixture.power
		session.playerLevel, session.xp = draft.playerLevel, draft.xp
	end
	if fixture.cash ~= nil then
		draft.cashUnits = Profile.CashUnits(fixture.cash)
	end
	-- Studio economy fixture: { stationTier?, upgrades?, carry?, trails?, auras?, rebirths? }; omitted
	-- fields reset to a new profile's values.
	local economyFixture = fixture.economy
	if type(economyFixture) == "table" then
		draft.stationTier = economyFixture.stationTier or 1
		draft.upgrades = table.clone(economyFixture.upgrades or {})
		draft.capacityRanks = economyFixture.carry or 0
		draft.trails = { owned = table.clone(economyFixture.trails or {}), equipped = economyFixture.trail }
		draft.auras = { owned = table.clone(economyFixture.auras or {}), equipped = economyFixture.aura }
		draft.rebirths = economyFixture.rebirths or 0
		session.trainCarry = 0
	end
	if fixture.yardPacks ~= nil then
		draft.packs.Yard = fixture.yardPacks
	end
	if fixture.guardianPacks ~= nil then
		draft.packs.Guardian = fixture.guardianPacks
	end
	if fixture.clearCooldowns then
		draft.cooldowns = {}
		session.cooldowns = {}
	end
	draft.revision += 1
	local saved = commit(session, draft, "fixture:" .. HttpService:GenerateGUID(false), false)
	session.busy = false
	if saved then
		publish(session)
		if fixture.clearCooldowns then
			local fixtureRevision = player:GetAttribute("BatCombatFixtureRevision") or 0
			player:SetAttribute("BatCombatFixtureRevision", fixtureRevision + 1)
		end
	end
	return saved
end

-- Studio-only, called only by AbilityMechanics/TestGrant: owned species fill the support slots in order.
function PetRoleManager.StudioSupports(player, supports)
	local session = sessions[player]
	if not RunService:IsStudio() or type(supports) ~= "table" or not active(session or {}) or session.busy then
		return false
	end
	session.busy = true
	local draft = Profile.Copy(session.state)
	Profile.Settle(draft, Profile.Now())
	mergeProgress(session, draft)
	draft.teamCapacity = math.clamp(1 + #supports, draft.teamCapacity, Team.MaxSlots)
	for index, species in supports do
		if draft.owned[species] and draft.primaryId ~= species and index + 1 <= draft.teamCapacity then
			removeFromPen(draft, species)
			draft.supportSlots[species] = index + 1
		end
	end
	draft.equipRevision += 1
	draft.revision += 1
	local saved = commit(session, draft, "fixture:" .. HttpService:GenerateGUID(false), false)
	session.busy = false
	if saved then
		publish(session)
	end
	return saved
end

-- Studio-only reward fixture that leaves pets, Power and cash alone. Fields (all optional):
-- clears = { guardianId } (replaces the durable set; {} resets to 0/10), capacityRanks = 0..10,
-- clearLots = true (drop banked wrapper identities and prototype Guardian packs), clearLosses = true.
function PetRoleManager.StudioRewards(player, patch)
	local session = sessions[player]
	if not RunService:IsStudio() or type(patch) ~= "table" or not active(session or {}) or session.busy then
		return false
	end
	session.busy = true
	local draft = Profile.Copy(session.state)
	Profile.Settle(draft, Profile.Now())
	mergeProgress(session, draft)
	if patch.clears ~= nil then
		draft.clears = {}
		table.clear(session.pendingClears)
		for _, id in patch.clears do
			draft.clears[id] = Profile.Now()
		end
	end
	if patch.capacityRanks ~= nil then
		draft.capacityRanks = math.clamp(patch.capacityRanks, 0, 10)
	end
	if patch.clearLots then
		draft.packLots = {}
		draft.packs.Guardian = 0
	end
	if patch.clearLosses then
		draft.losses = {}
	end
	draft.revision += 1
	local saved = commit(session, draft, "fixture:" .. HttpService:GenerateGUID(false), false)
	session.busy = false
	if saved then
		publish(session)
	end
	return saved
end

function checkpoint(session, closing)
	session.busy = true
	session.dirtyAt = nil
	if session.recovery then
		reconcile(session)
	end
	if session.state and session.state.lease and session.status == "Ready" then
		local draft = Profile.Copy(session.state)
		Profile.Settle(draft, if closing then session.departureAt else Profile.Now())
		mergeProgress(session, draft)
		if commit(session, draft, "checkpoint:" .. HttpService:GenerateGUID(false), closing) then
			publish(session)
		end
	end
	session.busy = false
end

local function load(session)
	session.busy = true
	for attempt = 1, 20 do
		if session.leaving and attempt > 1 then
			break
		end
		local ok, state = Profile.Acquire(session.player.UserId, session.token)
		if ok and state then
			-- Studio rig testing: every equippable pet is owned from the start and the starter
			-- tutorial is skipped. Set workspace attribute StudioAllPets = false to play a fresh profile.
			if RunService:IsStudio() and workspace:GetAttribute("StudioAllPets") ~= false then
				for _, id in Starters.CombatOrder do
					if not state.owned[id] then
						state.owned[id] = { count = 1, level = 1 }
					end
					state.discovered[id] = true
				end
				if not state.starter then
					state.starter = Tutorial.StarterSpecies
					state.lastKitId = Tutorial.StarterSpecies
					state.tutorial = Tutorial.Complete
					state.tutorialVersion = TUTORIAL_VERSION
					if not state.primaryId then
						equip(state, Tutorial.StarterSpecies)
					end
				end
			end
			session.state = state
			session.vitality = table.clone(state.vitality)
			session.trainedPower = state.power
			session.playerLevel, session.xp = state.playerLevel, state.xp
			session.status = "Ready"
			-- Starters chosen before this tutorial existed skip it; new profiles resume their step.
			session.tutorialStep = if state.starter and state.tutorialVersion ~= TUTORIAL_VERSION
				then Tutorial.Complete
				else state.tutorial or 0
			session.player:SetAttribute("TutorialStep", session.tutorialStep)
			for _, name in { "CarriedPacks", "ChestPendingZones", "ChestOpenZones" } do
				session.player:GetAttributeChangedSignal(name):Connect(function()
					tutorialAdvance(session)
				end)
			end
			break
		end
		session.status = if ok then "Waiting for previous session" else "Loading"
		publish(session)
		if attempt < 20 then
			task.wait(5)
		end
	end
	if not session.state then
		session.status = "Profile unavailable"
	end
	session.busy = false
	publish(session)
end

local function joined(player)
	if sessions[player] then
		return
	end
	local session = {
		player = player,
		token = HttpService:GenerateGUID(false),
		status = "Loading",
		trainedPower = 0,
		cooldowns = {},
		vitality = {},
		earnedUnits = 0,
		pendingClears = {},
		pendingRewardIds = {},
		credited = {},
		creditOrder = {},
	}
	sessions[player] = session
	session.characterConnection = player.CharacterAdded:Connect(function(character)
		character:WaitForChild("Humanoid", 10)
		if sessions[player] == session then
			applyCharacter(session)
		end
	end)
	publish(session)
	task.spawn(load, session)
end

local function leaving(player)
	local session = sessions[player]
	if not session or session.leaving then
		return
	end
	session.leaving = true
	session.departureAt = Profile.Now()
	session.training = nil
	if session.characterConnection then
		session.characterConnection:Disconnect()
	end
	while session.busy do
		task.wait()
	end
	checkpoint(session, true)
	sessions[player] = nil
end

local function updateTraining(session)
	local training = session.training
	if not training then
		return
	end
	if not active(session) or training.character ~= session.player.Character or not nearTraining(session.player) then
		session.training = nil
		session.player:SetAttribute("BatTraining", false)
		return
	end
	local at = os.clock()
	if at >= training.nextTick then
		training.nextTick += Progression.Station.Interval
		local levelBefore = session.playerLevel
		-- Whole Power per pulse, fraction carried to the next (build/01 fractional carry).
		local raw = Progression.StationGain(session.state.stationTier or 1)
			* Progression.PowerMultiplier(session.state, serverNow())
			+ (session.trainCarry or 0)
		local gain = math.floor(raw)
		session.trainCarry = raw - gain
		session.trainedPower += gain
		session.playerLevel, session.xp = Profile.PowerProgress(session.trainedPower)
		session.player:SetAttribute("BatPower", session.trainedPower)
		session.player:SetAttribute("BatPlayerLevel", session.playerLevel)
		session.player:SetAttribute("BatXP", session.xp)
		session.trainingTicks = (session.trainingTicks or 0) + 1
		local origin = trainingOrigin(session.player)
		Feedback.Emit(session.player, "TrainingTick", ("train:%s:%d"):format(session.token, session.trainingTicks), {
			power = gain,
			powerTotal = session.trainedPower,
			origin = origin,
		})
		if session.playerLevel ~= levelBefore then
			applyCharacter(session)
		end
		noteLevel(session, levelBefore, origin)
	end
end

-- Rojo can create an empty MeshPart when a running Studio session connects for the first time.
-- Built places already contain these meshes. ApplyMesh preserves the authored skeleton and sockets.
local function repairStudioMesh(template, assetId)
	local skin = template.PrimaryPart
	if not skin or skin.MeshId ~= "" then
		return
	end
	local ok, imported = pcall(function()
		return game:GetService("InsertService"):LoadAsset(assetId)
	end)
	if ok then
		local mesh = imported:FindFirstChildWhichIsA("MeshPart", true)
		if mesh and skin.MeshId == "" then
			skin:ApplyMesh(mesh)
		end
		imported:Destroy()
	end
end

function PetRoleManager.Init()
	if RunService:IsStudio() then
		for name, assetId in { SpringbackRig = 88289773930897, PrismhornRig = 108156505380272 } do
			local template = ReplicatedStorage:FindFirstChild(name)
			if template and not template:FindFirstChild("BlockArt") then
				task.spawn(repairStudioMesh, template, assetId)
			end
		end
	end
	Profile.Init()
	local folder = ReplicatedStorage:FindFirstChild("EchowingNet")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "EchowingNet"
		folder.Parent = ReplicatedStorage
	end
	requestRemote = createRemote(folder, "RemoteFunction", "RoleRequest")
	snapshotEvent = createRemote(folder, "RemoteEvent", "RoleSnapshot")
end

function PetRoleManager.Start()
	requestRemote.OnServerInvoke = onRequest
	Players.PlayerAdded:Connect(joined)
	Players.PlayerRemoving:Connect(leaving)
	for _, player in Players:GetPlayers() do
		joined(player)
	end
	task.spawn(function()
		local ledgerAt = os.clock()
		while task.wait(0.1) do
			local at = os.clock()
			local ledgerTick = at >= ledgerAt
			if ledgerTick then
				ledgerAt = at + 1
			end
			for _, session in sessions do
				if not session.leaving then
					updateTraining(session)
					if ledgerTick then
						publishLedger(session)
						applyCharacter(session)
					end
					local lease = session.state and session.state.lease
					local renew = lease
						and session.status == "Ready"
						and Profile.Now() >= lease.untilMs - Profile.LeaseDuration() + 30_000
					local dirty = session.dirtyAt and os.clock() - session.dirtyAt >= DIRTY_CHECKPOINT_SECONDS
					if not session.busy and (renew or ledgerTick and (session.recovery or dirty)) then
						task.spawn(checkpoint, session, false)
					end
				end
			end
		end
	end)
	game:BindToClose(function()
		for player in sessions do
			task.spawn(leaving, player)
		end
		local deadline = os.clock() + 25
		while next(sessions) and os.clock() < deadline do
			task.wait()
		end
	end)
end

return PetRoleManager
