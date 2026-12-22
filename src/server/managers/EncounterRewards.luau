-- Encounter rewards: kill payouts, distinct guardian clears, personal chest/return/forward-gate
-- state, carry reservations, banking and loss. Contract: build/phases/12-enemy-runtime-contract.md
-- ("Rewards"). Rules: build/02 §3 (participation, defeat/chest/exit, full bag, gate ownership,
-- physical return, loss), build/01 "Encounter payouts and extraction", production/04 §04.4.
--
-- Durable state (cash, Power, distinct clears, banked wrappers, loss records) goes through
-- PetRoleManager's session/commit layer. Expedition state (return access, run clearance, gate
-- admission, reserved and revealed wrappers) is transient per server and ends on bank, death or
-- leave. Provenance tags follow the gameplay-build skill: ref / derived / proposal / owner.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Roster = require(ReplicatedStorage.Shared.Enemies.Roster)
local Floors = require(ReplicatedStorage.Shared.FloorProgression)
local Journey = require(script.Parent.JourneyMetrics)
local Roles = require(script.Parent.PetRoleManager)
local Feedback = require(script.Parent.FeedbackReceipts)

local Rewards = {}

-- ── Tuning ─────────────────────────────────────────────────────────────────────────────────────

local Config = {
	StreakSeconds = 5, -- proposal: build/01 upgrade table, Streak Time base 5 s
	StreakStep = 0.02, -- proposal: build/01, +2 pp per extra kill in the window; a 12× streak reads +22% (matches the filmed counter)
	StreakCap = 1.0, -- proposal: build/01, streak bonus capped at +100%
	LevelStep = 0.08, -- proposal: build/01, ordinary base × (1 + 0.08 × pocket bonus steps)
	-- ref: the chest opens itself. K.O. → open = client landing 0.4 s (Loot.ChestDelay) + landing →
	-- open 1.0 s (A 02:43.2→02:44.2, Fresh 05:54.8→05:55.8, Fresh 21:31.4→21:32.3 with the avatar
	-- ~10 studs away and no input). No recording shows a chest prompt.
	ChestOpenDelay = 1.4,
	-- The tower chest (BossChest) opens with its own beats: the long show once, then a short one
	TowerChestDelay = { first = 1.2, again = 0.6 },
	BeaconReach = 8, -- proposal: same reach as the prior Yard beacon
	-- inferred: a tap. Prompt-to-wash 0.6 s (Fresh 06:26.4→06:27.0), 0.4 s (39:42.8→39:43.2) and
	-- 1.1 s (A 02:49.9→02:51.0) with no hold ring on the key badge.
	BeaconHold = 0,
	TickSeconds = 0.25, -- proposal: hub, gate and admission sampling period
	PushBack = 8, -- proposal: studs in front of a closed gate an uncleared intruder is returned to
}
Rewards.Config = Config

-- ref: Fresh 25:46.8 unlocks the Shrine on the first defeat of this guardian.
local SHRINE_GUARDIAN = "W1.Infernus"

local Progression = require(ReplicatedStorage.Shared.Progression)
local Catalog = require(game:GetService("ReplicatedStorage").Shared.Pets.PackCatalog)

local TAG_RETURN_PROMPT = "BatYardReturnPrompt" -- existing client tag; RewardZone scopes it per court
local TAG_ART = "EncounterRewardArt"
local TAG_BARRIER = "EncounterGateBarrier"

-- ── Payout table ───────────────────────────────────────────────────────────────────────────────

-- Keep the economy independent of enemy HP and level. Each pocket keeps its previous
-- bonus steps above the ordinary base. LevelStep and the streak multiply that base at grant time.
local function payoutRow(ordinaryCash, ordinaryPower, bossCash, bossPower, pocketSteps, source)
	return {
		ordinaryCash = ordinaryCash, ordinaryPower = ordinaryPower,
		bossCash = bossCash, bossPower = bossPower,
		pocketSteps = pocketSteps, source = source,
	}
end

local PAYOUTS = {
	-- proposal: $27 Yard ordinary cash targets Fresh 01:09–01:26 ($100 to $575).
	-- ref: Fresh 01:29.5–01:36 gives $320 and approximately 180 Power for the first guardian.
	payoutRow(27, 360, 320, 180, { 0, 0, 0 }, "Yard calibration"),
	-- proposal: fund the next earned field from neutral groups. Relay's former 55 Power per mob
	-- missed 14.9K even after 65 s. Fresh 05:57–06:00 supports retaining its guardian payout.
	payoutRow(42, 480, 595, 125, { 0, 2, 4 }, "proposal: Relay field"),
	-- proposal: about 16 Sunwell and 16 Rime first-pocket kills at the first 1.5x aura,
	-- before streaks, bridge the filmed 14.9K → 84.8K → 467K pre-guardian Power checkpoints.
	payoutRow(48, 2900, 1610, 760, { 0, 3, 6 }, "proposal: Sunwell field"),
	payoutRow(95, 16000, 3000, 1750, { 0, 5, 9 }, "proposal: Rime field"),
	-- proposal: prior zone 5–10 outputs, rounded to three significant figures. The old curve
	-- extended Rime by 3.3 per zone for cash and 1.15 per enemy level for Power.
	payoutRow(314, 27800, 9900, 233000, { 0, 5, 10 }, "proposal curve"),
	payoutRow(1030, 3.7e6, 32700, 126e6, { 0, 8, 16 }, "proposal curve"),
	payoutRow(3410, 8.07e9, 108000, 274e9, { 0, 7, 15 }, "proposal curve"),
	payoutRow(11300, 4.35e12, 356000, 297e12, { 0, 8, 16 }, "proposal curve"),
	payoutRow(37200, 4.71e15, 1.17e6, 321e15, { 0, 8, 16 }, "proposal curve"),
	payoutRow(123000, 5.11e18, 3.87e6, 348e18, { 0, 8, 16 }, "proposal curve"),
}
Rewards.Payouts = PAYOUTS

-- ── State ──────────────────────────────────────────────────────────────────────────────────────

local entries = {} -- [zoneKey] = bound court props
local runs = {} -- [player] = expedition
local streaks = {} -- [player] = { count, endsAt, carry }
local credited = {} -- [userId] = { set, order }: per-server dedupe across rejoin
local watched = {} -- [player] = { open = set, zone = index? }: feedback edges sampled in step()
local campus
local enforceOverride -- Studio("Enforce", bool)
local started = false

local function character(player)
	local model = player.Character
	local root = model and model:FindFirstChild("HumanoidRootPart")
	local humanoid = model and model:FindFirstChildOfClass("Humanoid")
	if root and root:IsA("BasePart") and humanoid and humanoid.Health > 0 then
		return root, humanoid
	end
	return nil
end

local function contains(floor, position)
	if not floor then
		return false
	end
	local p = floor.CFrame:PointToObjectSpace(position)
	local half = floor.Size * 0.5
	return math.abs(p.X) <= half.X and math.abs(p.Z) <= half.Z and p.Y > -8 and p.Y < 60
end

local function enforcing()
	if enforceOverride ~= nil then
		return enforceOverride
	end
	return not RunService:IsStudio() or Workspace:GetAttribute("EncounterGateEnforceInStudio") == true
end

local function setAttribute(player, name, value)
	if player:GetAttribute(name) ~= value then
		player:SetAttribute(name, value)
	end
end

-- tone: "info" | "error" | "milestone" | "warning" | "hint" (FeedbackContract.Tones). The attributes
-- stay for compatibility; the client presents the Notice receipt only.
local function notice(player, text, tone, code, encounterId, detail)
	if player.Parent == Players then
		player:SetAttribute("RewardNotice", text)
		player:SetAttribute("RewardNoticeAt", Workspace:GetServerTimeNow())
		Feedback.Emit(player, "Notice", nil, { tone = tone or "info", code = code or "", text = text,
			encounterId = encounterId, detail = detail })
	end
end

local function rootPosition(player)
	local model = player.Character
	local root = model and model:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root.Position else nil
end

local function cofferPosition(zoneKey)
	local entry = entries[zoneKey]
	local coffer = entry and entry.coffer
	return if coffer and coffer.Parent then coffer.Position else nil
end

local function tierList(wrappers)
	local tiers = {}
	for _, wrapper in wrappers do
		table.insert(tiers, wrapper.tier)
	end
	return tiers
end

local function remember(userId, rewardId)
	local memo = credited[userId]
	if not memo then
		memo = { set = {}, order = {} }
		credited[userId] = memo
	end
	if not memo.set[rewardId] then
		memo.set[rewardId] = true
		table.insert(memo.order, rewardId)
		if #memo.order > 512 then
			memo.set[table.remove(memo.order, 1)] = nil
		end
	end
end

local function seen(userId, rewardId)
	local memo = credited[userId]
	return memo ~= nil and memo.set[rewardId] == true
end

local function ensureRun(player)
	local run = runs[player]
	if not run then
		run = {
			id = HttpService:GenerateGUID(false),
			returnZones = {},
			cleared = {},
			admitted = {},
			wrappers = {},
			sealed = {}, -- [zone] = award receipt from the K.O. until that chest opens itself
			banking = false,
		}
		runs[player] = run
	end
	return run
end

local function counts(run)
	local carried, reserved = 0, 0
	for _, wrapper in (if run then run.wrappers else {}) do
		if wrapper.revealed then
			carried += 1
		else
			reserved += 1
		end
	end
	return carried, reserved
end

local function joinZones(set)
	local keys = {}
	if set then
		for _, def in Roster.Zones do
			if set[def.key] then
				table.insert(keys, def.key)
			end
		end
	end
	return table.concat(keys, ",")
end

local function clearSummary(clears)
	local ids, count = {}, 0
	for _, def in Roster.Zones do
		if clears[def.guardianId] then
			count += 1
			table.insert(ids, def.guardianId)
		end
	end
	-- Deepest zone whose preceding clear is held. Four distinct clears → CinderWorks.
	local nextZone = Roster.Zones[1].key
	for _, def in Roster.Zones do
		if not def.requires or clears[def.requires] then
			nextZone = def.key
		end
	end
	return count, table.concat(ids, ","), nextZone
end

local function capacityOf(player)
	local ledger = Roles.Ledger(player)
	return if ledger then ledger.capacity else 5
end

local function publish(player)
	if player.Parent ~= Players then
		return
	end
	local run = runs[player]
	local ledger = Roles.Ledger(player)
	local capacity = if ledger then ledger.capacity else 5
	local carried, reserved = counts(run)
	setAttribute(player, "CarriedPacks", carried)
	setAttribute(player, "ReservedPacks", reserved)
	setAttribute(player, "PackCapacity", capacity)
	setAttribute(player, "BagFull", carried + reserved >= capacity)
	local zones = joinZones(run and run.returnZones)
	setAttribute(player, "ReturnZones", zones)
	-- Chest state per court for the client props: pending = wrappers still sealed in the chest,
	-- open = the chest has been opened. The home portal appears only after the open (A 02:44.6,
	-- Fresh 05:56.2), so a court with a pending chest has no beacon yet.
	local pending, opened = {}, {}
	for _, wrapper in (if run then run.wrappers else {}) do
		if wrapper.revealed then
			opened[wrapper.zone] = true
		else
			pending[wrapper.zone] = true
		end
	end
	for zone in (if run then run.sealed else {}) do
		pending[zone] = true -- full bag: nothing reserved, but the chest has not opened yet
	end
	setAttribute(player, "ChestPendingZones", joinZones(pending))
	setAttribute(player, "ChestOpenZones", joinZones(opened))
	setAttribute(player, "BatYardReturnReady", if zones ~= "" then true else nil)
	setAttribute(player, "RunId", if run then run.id else nil)
	if ledger then
		local count, ids, nextZone = clearSummary(ledger.clears)
		setAttribute(player, "GuardianClears", count)
		setAttribute(player, "ClearedGuardians", ids)
		setAttribute(player, "NextZoneUnlocked", nextZone)
		setAttribute(player, "WorldComplete", count == #Roster.Zones)
		setAttribute(player, "ShrineUnlocked", ledger.clears[SHRINE_GUARDIAN] ~= nil)
	end
end

local function endRun(player)
	runs[player] = nil
	publish(player)
end

-- ── Payout arithmetic ──────────────────────────────────────────────────────────────────────────


-- Streak window from the player's Streak time rank (Shared.Progression via PetRoleManager); base 5 s.
local function streakSeconds(player)
	local seconds = player:GetAttribute("StreakSeconds")
	return if type(seconds) == "number" and seconds > 0 then seconds else Config.StreakSeconds
end

local function ordinaryPayout(player, def, pocket)
	local payout = PAYOUTS[def.index]
	local scale = 1 + Config.LevelStep * (payout.pocketSteps[pocket or 1] or 0)
	local now = os.clock()
	local streak = streaks[player]
	local count = if streak and now <= streak.endsAt then streak.count + 1 else 1
	local bonus = math.min(Config.StreakCap, Config.StreakStep * (count - 1))
	local multiplier = scale * (1 + bonus)
	-- Whole Power per grant with the fraction carried to the next kill (build/01 fractional carry).
	local carry = if streak then streak.carry else 0
	local rawPower = payout.ordinaryPower * multiplier + carry
	local power = math.floor(rawPower)
	return payout.ordinaryCash * multiplier, power, { count = count, endsAt = now + streakSeconds(player), carry = rawPower - power, bonus = bonus }
end

local function publishStreak(player, streak)
	setAttribute(player, "KillStreak", if streak then streak.count else 0)
	setAttribute(player, "KillStreakBonus", if streak then streak.bonus else 0)
	setAttribute(player, "KillStreakEndsAt", if streak then Workspace:GetServerTimeNow() + streakSeconds(player) else nil)
end

-- ── Guardian grant: clearance, return access and reservations ─────────────────────────────────

local openChest

-- One transient theft per expedition. The prior wrappers remain untouched
-- throughout wake and combat. Only a confirmed kill may spend this reservation.
function Rewards.TowerAttempt(player)
	local run = runs[player]
	return run and run.theft
end

function Rewards.BeginTower(player, floor, root, onFinish)
	local state = Rewards.TowerState(player)
	if not state.ready or state.locked or state.won then
		return
	end
	local run = ensureRun(player)
	local a = {
		id = HttpService:GenerateGUID(false),
		floor = floor,
		root = root,
		wakeAt = Workspace:GetServerTimeNow(),
		phase = "Waking",
		pending = Catalog.GuardianAward(floor / 2)[1],
		onFinish = onFinish,
	}
	run.theft = a
	publish(player)
	return a
end

local function finishTheft(player, a, result)
	local run = runs[player]
	if not run or run.theft ~= a then
		return
	end
	run.theft = nil
	a.outcome = result
	a.onFinish(player, a, result)
end

-- A failed actor start or exhausted server credit retry must not forfeit the bag.
function Rewards.CancelTower(player, id)
	local a = Rewards.TowerAttempt(player)
	if a and a.id == id then
		finishTheft(player, a, "Canceled")
	end
end

-- Allocate the whole award at once. Original bag order breaks ties, then the
-- original grant index. Sorting never renumbers a stolen pack or its bonuses.
local function rankAward(held, incoming, capacity)
	local candidates = table.clone(held)
	for _, item in incoming do
		table.insert(candidates, item)
	end
	local order, rank = {}, {}
	for i, item in candidates do
		order[item] = i
		rank[item] = if item.tutorialEpic then math.huge else table.find(Catalog.PackOrder, item.tier) or 0
	end
	table.sort(candidates, function(a, b)
		if rank[a] == rank[b] then
			return order[a] < order[b]
		end
		return rank[a] > rank[b]
	end)
	-- Owner P00 C: losing eligibility cannot shrink an existing haul. A
	-- stronger award can still trade up, but cannot grow an over-capacity bag.
	local keep = {}
	for i = 1, math.min(#candidates, math.max(#held, capacity)) do
		keep[candidates[i]] = true
	end
	local bag, displaced, added = {}, {}, {}
	for _, item in held do
		table.insert(if keep[item] then bag else displaced, item)
	end
	for _, item in incoming do
		if keep[item] then
			table.insert(bag, item)
			table.insert(added, item)
		end
	end
	return bag, displaced, added
end

local function prizeOrigin(def, theft)
	if theft then
		local room = Workspace.Tower.Interiors:FindFirstChild(Floors.Zones[def.index].courtRoom)
		local floor = room and room:FindFirstChild("Floor")
		local pedestal = floor and floor:FindFirstChild("Pedestal")
		if pedestal then
			return pedestal.WorldPosition
		end
	end
	return cofferPosition(def.key)
end

local function grantGuardian(player, def, rewardId, info, earned, theft)
	local run = ensureRun(player)
	run.returnZones[def.key] = true
	run.cleared[def.key] = true
	if player:GetAttribute("TowerFloor") == 2 * def.index then
		run.wonFloor = 2 * def.index
	end
	local capacity = capacityOf(player)
	local doubled = Progression.HasDoubleBossLoot(player)
	local award = Catalog.GuardianAward(def.index)
	if theft then
		award[1] = theft.pending
	end
	if doubled then
		for _, tier in Catalog.GuardianAward(def.index) do
			table.insert(award, tier)
		end
	end
	local incoming = {}
	for index, tier in award do
		table.insert(incoming, {
			id = ("%s:%d:%d"):format(rewardId, player.UserId, index),
			ownerId = player.UserId,
			rewardId = rewardId,
			grantIndex = index,
			earned = earned,
			tier = tier,
			zone = def.key,
			guardianId = def.guardianId,
			revealed = false,
		})
	end
	local bag, displaced, added = rankAward(run.wrappers, incoming, capacity)
	run.wrappers = bag
	local receipt = {
		rewardId = rewardId,
		zoneKey = def.key,
		origin = prizeOrigin(def, theft),
		award = award,
		haul = tierList(bag),
		wrappers = tierList(added),
		replaced = tierList(displaced),
		excess = #incoming - #added,
		doubled = doubled,
		first = info.firstClear == true,
		carried = #bag,
		capacity = capacity,
		cash = info.cash,
		power = info.power,
	}
	run.sealed[def.key] = receipt
	run.lastAward = receipt
	if receipt.excess > 0 or #displaced > 0 then
		Roles.Tip(player, "carry")
	end
	Journey.Grant(player, def.index, info.firstClear, #incoming, #added)
	Feedback.Emit(player, "ChestReady", rewardId .. ":chest", receipt)
	local template = Roster.Templates[def.guardian.template]
	notice(
		player,
		("%s defeated"):format(if template then template.displayName else def.title),
		"milestone",
		"GuardianDefeated",
		rewardId
	)
	if info.firstClear and def.guardianId == SHRINE_GUARDIAN then
		notice(player, "First Cinder Works clear!", "milestone", "ShrineUnlocked")
	end
	local tower = Config.TowerChestDelay
	task.delay(if not theft then Config.ChestOpenDelay elseif info.firstClear then tower.first else tower.again, function()
		if runs[player] == run and run.sealed[def.key] == receipt and player.Parent == Players then
			openChest(player, def.key)
		end
	end)
end

-- Credit one eligible contributor once per (player, rewardId). grant fields: rewardId, zoneKey,
-- zoneIndex, pocket (nil for a guardian), guardian, guardianId, level, maxHp. Returns true when the
-- payout is credited now or was already credited. Does not yield.
function Rewards.CreditKill(player, grant)
	if typeof(player) ~= "Instance" or not player:IsA("Player") or player.Parent ~= Players then
		return false
	end
	if type(grant) ~= "table" or grant.ownerId ~= player.UserId then
		return false
	end
	local rewardId = grant.rewardId
	if type(rewardId) ~= "string" or #rewardId == 0 or #rewardId > 120 then
		return false
	end
	local def = Roster.ZoneByKey[grant.zoneKey] or Roster.Zones[grant.zoneIndex]
	if not def then
		return false
	end
	if seen(player.UserId, rewardId) then
		return true
	end
	local guardian = grant.guardian == true
	local run = runs[player]
	if guardian and run and (run.banking or run.sealed[def.key]) then
		return false
	end
	local theft = Rewards.TowerAttempt(player)
	if grant.towerAttempt or (guardian and theft) then
		if not guardian or not theft or theft.id ~= grant.towerAttempt or theft.floor ~= def.index * 2 then
			return false
		end
		-- Claim the final hit before handing off credit. Only that receipt
		-- may retry. A stale hit cannot settle a later visit or follow surrender.
		if theft.rewardId then
			if theft.rewardId ~= rewardId then
				return false
			end
		elseif theft.removed or theft.phase ~= "Fighting" or character(player) ~= theft.root
			or player:GetAttribute("TowerFloor") ~= theft.floor then
			return false
		else
			theft.rewardId = rewardId
		end
	elseif guardian and (player:GetAttribute("TowerFloor") or 0) > 0
		and not (RunService:IsStudio() and grant.fixture) then
		return false
	end
	local payout = PAYOUTS[def.index]
	local cash, power, streak
	if guardian then
		cash, power = payout.bossCash, payout.bossPower
	else
		cash, power, streak = ordinaryPayout(player, def, grant.pocket)
	end
	local ok, info = Roles.CreditEncounter(player, rewardId, {
		cash = cash,
		power = power,
		guardianId = if guardian then def.guardianId else nil,
		scout = not guardian and def.key == "RelayGrove",
		salvager = not guardian and def.key == "SunwellBasin",
		defeatedAt = grant.defeatedAt,
	})
	if not ok then
		return false
	end
	remember(player.UserId, rewardId)
	if info.duplicate then
		return true
	end
	cash, power = info.cash, info.power
	if not guardian then
		streak.eligible = player:GetAttribute("TipsReady") == true
		streaks[player] = streak
		publishStreak(player, streak)
	end
	-- Kill reward before the guardian chest so the client sees the payout, then the chest.
	local ledger = Roles.Ledger(player)
	local active = streaks[player]
	local live = active ~= nil and os.clock() <= active.endsAt
	Feedback.Emit(player, "KillReward", rewardId, {
		enemyId = grant.enemyId,
		guardian = guardian,
		origin = if typeof(grant.origin) == "Vector3" then grant.origin else rootPosition(player),
		cash = cash,
		power = power,
		streak = if live then active.count else 0,
		streakBonus = if live then active.bonus else 0,
		streakEndsAt = if live then player:GetAttribute("KillStreakEndsAt") else nil,
		cashTotal = if ledger then ledger.cash else player:GetAttribute("BatCash") or 0,
		powerTotal = if ledger then ledger.power else player:GetAttribute("BatPower") or 0,
	})
	if guardian then
		grantGuardian(player, def, rewardId, info, grant.defeatedAt ~= nil and not grant.fixture, theft)
		if theft then
			finishTheft(player, theft, "Win")
		end
	end
	publish(player)
	return true
end

function Rewards.HasClear(player, guardianId)
	return Roles.HasClear(player, guardianId)
end

-- ── Chest, bank and loss ───────────────────────────────────────────────────────────────────────

local function describe(wrappers, compact)
	local order, tally = {}, {}
	for _, wrapper in wrappers do
		if not tally[wrapper.tier] then
			table.insert(order, wrapper.tier)
		end
		tally[wrapper.tier] = (tally[wrapper.tier] or 0) + 1
	end
	local parts = {}
	for _, tier in order do
		local name = if Catalog.Packs[tier] then Catalog.Packs[tier].name else tier
		table.insert(parts, if compact then ("+%d %s"):format(tally[tier], name) else ("%s ×%d"):format(name, tally[tier]))
	end
	return table.concat(parts, ", ")
end

-- Fresh 21:31.4–21:33.5. The chest is presentation only, even at capacity.
-- A stale timer cannot open the next chest or issue another receipt.
function openChest(player, zoneKey)
	local run = runs[player]
	local receipt = run and run.sealed[zoneKey]
	if not receipt or run.banking then
		return false
	end
	run.sealed[zoneKey] = nil
	for _, wrapper in run.wrappers do
		if wrapper.rewardId == receipt.rewardId then
			wrapper.revealed = true
		end
	end
	local fresh = {}
	for _, item in run.wrappers do
		if item.rewardId == receipt.rewardId then
			table.insert(fresh, item)
		end
	end
	Journey.Units(player, fresh, true, "Reveal")
	Feedback.Emit(player, "ChestOpened", run.id .. ":open:" .. receipt.rewardId, receipt)
	local parts = { if receipt.doubled then "2× loot" else "Loot" }
	table.insert(parts, ("%d kept"):format(#receipt.wrappers))
	if #receipt.replaced > 0 then
		table.insert(parts, ("%d replaced"):format(#receipt.replaced))
	end
	if receipt.excess > 0 then
		table.insert(parts, ("%d left"):format(receipt.excess))
	end
	table.insert(parts, ("%d/%d"):format(#run.wrappers, capacityOf(player)))
	local detail = table.concat(parts, " · ")
	notice(player, detail, "info", "ChestOpened", receipt.rewardId, detail)
	publish(player)
	return #receipt.wrappers > 0
end

local resolveLoss

-- Hold this exact manifest while a write is unresolved. Only a confirmed
-- receipt clears it. A late acknowledgement never initiates travel.
local function bank(player)
	local run = runs[player]
	if not run or run.theft or run.banking or next(run.sealed) then
		return false
	end
	local manifest = run.wrappers
	local bankId = "bank:" .. run.id
	run.banking = true
	local function settle(ok, receipt)
		if runs[player] ~= run or not run.banking then
			return false
		end
		run.banking = false
		if not ok then
			Journey.Units(player, manifest, true, "BankFailed")
			if run.died then
				resolveLoss(player, run)
			else
				run.bankRetryAt = os.clock() + 5
				notice(player, "Banking could not be saved. Try again.", "error", "BankFailed")
			end
			return false
		end
		endRun(player)
		if not run.died then
			Roles.NoteReturn(player)
		end
		if #manifest > 0 then
			local ledger = Roles.Ledger(player)
			local packs = ledger and ledger.packs
			Feedback.Emit(player, "Banked", bankId, {
				count = receipt.count,
				ids = receipt.ids,
				tiers = tierList(manifest),
				packCount = if packs then (packs.Yard or 0) + (packs.Guardian or 0) else 0,
			})
			notice(player, ("Banked %s"):format(describe(manifest)), "info", "Banked")
		end
		return true, not run.died
	end
	if #manifest == 0 then
		return settle(true)
	end
	local ok, receipt, pending = Roles.BankWrappers(player, bankId, manifest, settle)
	if pending then
		notice(player, "Checking bank receipt…", "info", "BankPending")
		return false, false, true
	end
	return settle(ok, receipt)
end

-- The death cue reports the loss immediately. Recovery always waits for a choice.
function resolveLoss(player, run, reportedLoss)
	if runs[player] ~= run then return end
	runs[player] = nil
	-- Won items are recoverable during the reveal too. The theft never entered this array.
	local revealed = run.wrappers
	for _, item in revealed do
		item.revealed = true
	end
	Journey.Units(player, revealed, true, "Lost")
	publish(player)
	if #revealed > 0 then
		task.spawn(function()
			local saved, pending = Roles.RecordLoss(player, "loss:" .. run.id, revealed, true)
			local packs = ("%d pack%s"):format(#revealed, if #revealed == 1 then "" else "s")
			if pending then
				return
			elseif not saved then
				Journey.Units(player, revealed, true, "LossFailed")
				notice(player, "Couldn’t confirm pack recovery.", "error", "LossFailed")
			elseif not reportedLoss then
				notice(player, "Lost " .. packs, "error", "PacksLost")
			end
		end)
	end
end

-- Surrender is loss without a synthetic Humanoid death. Actual deaths
-- and character resets go through the same idempotent run removal.
function Rewards.ForfeitTower(player, id, reason)
	local a = Rewards.TowerAttempt(player)
	if not a or a.id ~= id or a.rewardId or (a.removed and reason ~= "Reset") then
		return false
	end
	local run = runs[player]
	finishTheft(player, a, reason)
	resolveLoss(player, run)
	return true
end

local function onDeath(player)
	local a = Rewards.TowerAttempt(player)
	if a then
		if a.rewardId then
			return -- final hit already owns the outcome
		end
		finishTheft(player, a, "Death")
	end
	Roles.NoteDeath(player)
	streaks[player] = nil
	publishStreak(player, nil)
	local run = runs[player]
	Journey.Death(player, counts(run))
	-- A bank in flight resolves first, so its packs are not reported lost here.
	local lost = if run and not run.banking then #run.wrappers else 0
	local lossId = if run and lost > 0 then "loss:" .. run.id else nil
	Feedback.Emit(player, "Death", lossId, { origin = rootPosition(player), lost = lost, lossId = lossId })
	if not run then
		return
	end
	if run.banking then
		-- A bank already submitted resolves first; a failed one falls back to the loss.
		run.died = true
		return
	end
	resolveLoss(player, run, lost > 0)
end

-- Only TowerService chooses and validates destinations. The session owns access,
-- the expedition owns cargo, and a court visit owns its victory exits.
function Rewards.TowerState(player)
	local profile = Roles.TowerProfile(player)
	local clears = {}
	if profile then
		for _, def in Roster.Zones do
			if profile.clears[def.guardianId] then
				clears[def.guardianId] = true
			end
		end
	end
	local run = runs[player]
	local floor = player:GetAttribute("TowerFloor") or 0
	local won = run ~= nil and run.wonFloor == floor
	return {
		ready = profile ~= nil and profile.ready,
		clears = clears,
		slots = if profile then profile.slots else 1,
		won = won,
		needsBank = profile ~= nil and profile.needsBank,
		firstWin = won and floor == 2 and profile ~= nil and profile.needsBank,
		settling = won and next(run.sealed) ~= nil,
		locked = (run ~= nil and run.theft ~= nil) or Journey.ActiveFight(player) ~= nil
			or (run ~= nil and (run.banking or run.died == true or next(run.sealed) ~= nil)),
	}
end

function Rewards.TowerHome(player)
	local state = Rewards.TowerState(player)
	if not state.ready or state.locked or not character(player) then
		return false
	end
	if not runs[player] then
		Roles.NoteReturn(player)
		return true
	end
	local saved, alive, pending = bank(player)
	return saved == true and alive == true, pending
end

local function returnHome(player, zoneKey, skipReach)
	local root = character(player)
	local run = runs[player]
	local entry = entries[zoneKey]
	if (player:GetAttribute("TowerFloor") or 0) > 0 then
		return false -- legacy beacon must not bypass the tower or its travel lock
	end
	if not root or not run or not run.returnZones[zoneKey] or run.banking then
		return false
	end
	if not skipReach then
		local transit = entry and entry.transit
		if not transit or (root.Position - transit.Position).Magnitude > Config.BeaconReach + 2 then
			return false
		end
		-- The beacon is not there until this court's chest has opened itself (see publish).
		if run.sealed[zoneKey] then
			return false
		end
	end
	local home = player:GetAttribute("HomeCFrame")
	if typeof(home) ~= "CFrame" then
		notice(player, "No home plot to return to", "error", "NoHome")
		return false
	end
	local ok, alive = bank(player)
	if ok and alive ~= false and character(player) then
		local from = character(player)
		Feedback.Emit(player, "Teleport", "home:" .. run.id, {
			from = if from then from.Position else nil,
			to = home,
			reason = "Beacon",
		})
		player.Character:PivotTo(home)
	end
	return ok
end

-- ── Forward gates ──────────────────────────────────────────────────────────────────────────────

-- Owner: a credited guardian is permanent, independent of the current run or respawn.
local function gateOpen(player, def)
	return Roles.HasClear(player, def.guardianId) == true
end

-- Also checked at combat time, before the periodic gate pushback can run.
function Rewards.CanFight(player, index)
	if index == 1 or not enforcing() then
		return true
	end
	local previous = Roster.Zones[index - 1]
	return previous ~= nil and gateOpen(player, previous)
end

local function zoneIndexAt(position)
	for index, def in Roster.Zones do
		local entry = entries[def.key]
		if entry and (contains(entry.courtFloor, position) or contains(entry.fieldFloor, position)) then
			return index
		end
	end
	return nil
end

local function pushBack(player, root, def)
	local entry = entries[def.key]
	local barrier = entry and entry.barrier
	local floor = entry and entry.courtFloor
	if not (barrier and floor) then
		return
	end
	local run = runs[player]
	local now = os.clock()
	if run and run.pushedAt and now - run.pushedAt < 1 then
		return
	end
	local toward = (floor.Position - barrier.Position) * Vector3.new(1, 0, 1)
	toward = if toward.Magnitude > 0.01 then toward.Unit else Vector3.new(0, 0, -1)
	local spot = Vector3.new(barrier.Position.X, floor.Position.Y + floor.Size.Y * 0.5 + 3, barrier.Position.Z)
		+ toward * Config.PushBack
	root.Parent:PivotTo(CFrame.lookAlong(spot, toward))
	ensureRun(player).pushedAt = now
	notice(
		player,
		("Defeat the %s to pass"):format(Roster.Templates[def.guardian.template].displayName),
		"error",
		"GateLocked"
	)
end

-- Feedback edges: a gate newly open for this player, a zone newly entered. The first sample after
-- the profile is ready only records state, so joining never replays earlier unlocks.
local function watchEdges(player, open, zoneNow)
	local ledger = Roles.Ledger(player)
	if not (ledger and ledger.ready) then
		return
	end
	-- T3 is a milestone: announce a gate once per session, only when its guardian is cleared
	-- (not on Studio admission or when their guardian's respawn flips the gate).
	local run = runs[player]
	local function cleared(def)
		return (run ~= nil and run.cleared[def.key] == true) or Roles.HasClear(player, def.guardianId) == true
	end
	Journey.Visit(player, zoneNow)
	local memo = watched[player]
	if not memo then
		local announced = {}
		for _, def in Roster.Zones do
			if cleared(def) then
				announced[def.key] = true
			end
		end
		watched[player] = { open = open, zone = zoneNow, announced = announced }
		return
	end
	for _, def in Roster.Zones do
		if open[def.key] and not memo.announced[def.key] and cleared(def) then
			memo.announced[def.key] = true
			local nextZone = Floors.Zones[def.index + 1]
			if player:GetAttribute("TowerFloor") ~= nil and (not nextZone or not nextZone.ready) then
				continue -- A saved checkpoint need not be an open destination.
			end
			local entry = entries[def.key]
			local barrier = entry and entry.barrier
			Feedback.Emit(player, "GateOpened", nil, {
				zoneKey = def.key,
				origin = if barrier and barrier.Parent
					then barrier.Position - Vector3.yAxis * (barrier.Size.Y * 0.5)
					else nil,
			})
		end
	end
	memo.open = open
	if zoneNow ~= memo.zone then
		memo.zone = zoneNow
		local def = zoneNow and Roster.Zones[zoneNow]
		if def then
			Feedback.Emit(player, "ZoneEntered", nil, { zoneKey = def.key, title = def.title, biome = def.key })
		end
	end
end

local function step()
	for _, player in Players:GetPlayers() do
		local root = character(player)
		local run = runs[player]
		local denied, denial
		local zoneNow = nil
		local home = false
		local streak = streaks[player]
		if streak and not streak.expired and os.clock() >= streak.endsAt then
			streak.expired = true
			if player:GetAttribute("TipsReady") and streak.eligible then Roles.Tip(player, "streak") end
		end
		local floor = player:GetAttribute("TowerFloor") or 0
		if root and floor > 0 then
			-- Separate rooms have their own authoritative location. Never infer
			-- Home or grant an automatic bank from a streamed room's coordinates.
			zoneNow = math.ceil(floor / 2)
		elseif root then
			local position = root.Position
			local plots = campus and campus.Parent:FindFirstChild("Plots")
			local plot = plots and plots:FindFirstChild(("Plot%02d"):format(player:GetAttribute("PlotNumber") or 0))
			home = contains(campus, position) or (plot ~= nil and plot:GetAttribute("OwnerUserId") == player.UserId
				and (contains(plot:FindFirstChild("PlotApron"), position) or contains(plot:FindFirstChild("PenFloor"), position)))
			if campus and contains(campus, position) then
				-- Physical return: entering the hub on foot banks revealed wrappers (build/01).
				if run and not run.banking and not (run.bankRetryAt and os.clock() < run.bankRetryAt) then
					if #run.wrappers > 0 then
						task.spawn(bank, player)
					else
						endRun(player)
						Roles.NoteReturn(player)
					end
				end
			else
				local index = zoneIndexAt(position)
				zoneNow = index
				if index and index >= 2 then
					local previous = Roster.Zones[index - 1]
					if not (run and run.admitted[previous.key]) then
						if Rewards.CanFight(player, index) then
							run = ensureRun(player)
							for j = 1, index - 1 do
								run.admitted[Roster.Zones[j].key] = true
							end
						else
							denied = previous.index
							denial = if Roles.HasClear(player, previous.guardianId) then "GuardianAlive" else "MissingClear"
							pushBack(player, root, previous)
							zoneNow = nil -- pushed back: never title a zone the player can't enter
						end
					end
				end
			end
		end
		local open = {}
		for _, def in Roster.Zones do
			if gateOpen(player, def) then
				open[def.key] = true
			end
		end
		-- Locked client barriers normally prevent crossing the floor boundary.
		-- Count entry into the narrow contact band once, including a server pushback.
		local def = zoneNow and Roster.Zones[zoneNow]
		if floor == 0 and root and def and not open[def.key] and enforcing() then
			local barrier = entries[def.key].barrier
			if barrier then
				local pos = barrier.CFrame:PointToObjectSpace(root.Position)
				local half = barrier.Size * 0.5
				if math.abs(pos.X) <= half.X and math.abs(pos.Y) <= half.Y and math.abs(pos.Z) <= half.Z + 2 then
					denied = def.index
					denial = if Roles.HasClear(player, def.guardianId) then "GuardianAlive" else "MissingClear"
				end
			end
		end
		Roles.Location(player, zoneNow, home and not runs[player], Journey.ActiveFight(player))
		Journey.Gate(player, denied, denial)
		setAttribute(player, "OpenGates", joinZones(open))
		watchEdges(player, open, zoneNow)
	end
end

-- ── Court binding ──────────────────────────────────────────────────────────────────────────────

local function firstPart(model, name)
	local part = model:FindFirstChild(name)
	if part and part:IsA("BasePart") then
		return part
	end
	if model:IsA("Model") and model.PrimaryPart then
		return model.PrimaryPart
	end
	return model:FindFirstChildWhichIsA("BasePart", true)
end

local function makePrompt(parent, zoneKey, tag, action, object, reach, hold)
	-- Default prompt style, so no custom world artwork; reach is the interaction range.
	local prompt = Instance.new("ProximityPrompt")
	prompt:SetAttribute("RewardZone", zoneKey)
	prompt.Name = "RewardPrompt"
	prompt.ActionText = action
	prompt.ObjectText = object
	prompt.MaxActivationDistance = reach
	prompt.HoldDuration = hold
	prompt.RequiresLineOfSight = false
	prompt.Parent = parent
	CollectionService:AddTag(prompt, tag)
	return prompt
end

local function makeBarrier(gate, zoneKey)
	local left, right = gate:FindFirstChild("PierHull-1"), gate:FindFirstChild("PierHull1")
	local frame, size
	if left and right and left:IsA("BasePart") and right:IsA("BasePart") then
		local axis = right.Position - left.Position
		local width = axis.Magnitude - (left.Size.X + right.Size.X) * 0.5
		local height = math.max(left.Size.Y, right.Size.Y)
		local middle = (left.Position + right.Position) * 0.5
		frame = CFrame.fromMatrix(middle, axis.Unit, Vector3.yAxis)
		size = Vector3.new(width + 0.4, height, 1.2)
	else
		local box, extent = gate:GetBoundingBox()
		frame, size = box, Vector3.new(extent.X, extent.Y, 1.2)
	end
	local barrier = Instance.new("Part")
	barrier.Name = "ClearanceBarrier"
	barrier.Anchored = true
	barrier.CanCollide = true
	barrier.CanQuery = false
	barrier.CanTouch = false
	barrier.CastShadow = false
	barrier.Material = Enum.Material.ForceField
	barrier.Color = Color3.fromRGB(110, 205, 255)
	barrier.Size = size
	barrier.CFrame = frame
	barrier:SetAttribute("RewardZone", zoneKey)
	barrier.Parent = gate
	CollectionService:AddTag(barrier, TAG_BARRIER)
	return barrier
end

local bindZone

local function watch(entry, instance, field)
	if entry[field] ~= instance then
		entry[field] = instance
		instance.ChildAdded:Connect(function()
			task.defer(bindZone, entry.def)
		end)
	end
end

function bindZone(def)
	local entry = entries[def.key] or { def = def }
	entries[def.key] = entry
	local world = Workspace:FindFirstChild("WorldReview")
	local regions = world and world:FindFirstChild("Regions")
	local region = regions and regions:FindFirstChild(def.key)
	if not region then
		return
	end
	watch(entry, region, "watchedRegion")
	local field = region:FindFirstChild("Field")
	entry.fieldFloor = field and field:FindFirstChild("Floor")
	local court = region:FindFirstChild("Court")
	if not court then
		return
	end
	watch(entry, court, "watchedCourt")
	court:SetAttribute("BatLiveEncounter", true)
	entry.courtFloor = court:FindFirstChild("Floor")

	-- The chest has no prompt: it opens itself (Config.ChestOpenDelay).
	local chest = court:FindFirstChild("PostKOChestPreview")
	local coffer = chest and firstPart(chest, "Coffer")
	if coffer and not entry.coffer then
		chest:SetAttribute("RewardZone", def.key)
		CollectionService:AddTag(chest, TAG_ART)
		entry.coffer = coffer
	end

	local beacon = court:FindFirstChild("ReturnBeacon")
	local transit = beacon and firstPart(beacon, "TransitPool")
	if transit and not entry.returnPrompt then
		beacon:SetAttribute("RewardZone", def.key)
		CollectionService:AddTag(beacon, TAG_ART)
		local prompt = makePrompt(
			transit,
			def.key,
			TAG_RETURN_PROMPT,
			"Return home",
			"Home beacon",
			Config.BeaconReach,
			Config.BeaconHold
		)
		prompt.Triggered:Connect(function(player)
			task.spawn(returnHome, player, def.key, false)
		end)
		entry.returnPrompt = prompt
		entry.transit = transit
	end

	local gate = court:FindFirstChild("ForwardGate")
	if gate and not entry.barrier then
		entry.barrier = makeBarrier(gate, def.key)
	end
end

local function bindAll()
	for _, def in Roster.Zones do
		bindZone(def)
	end
end

local function hookCharacter(player, model)
	local humanoid = model:FindFirstChildOfClass("Humanoid") or model:WaitForChild("Humanoid", 10)
	if humanoid and humanoid:IsA("Humanoid") then
		humanoid.Died:Connect(function()
			if player.Character == model then
				onDeath(player)
			end
		end)
	end
end

local function joined(player)
	for _, key in { "DoubleBossLoot", "PaidLuckEligible" } do
		player:GetAttributeChangedSignal(key):Connect(function()
			publish(player)
		end)
	end
	player:GetAttributeChangedSignal("TowerFloor"):Connect(function()
		local run = runs[player]
		if run and run.wonFloor ~= player:GetAttribute("TowerFloor") then
			run.wonFloor = nil -- Previous / Continue retain the wrappers, not the victory screen.
		end
	end)
	player.CharacterAdded:Connect(function(model)
		hookCharacter(player, model)
	end)
	if player.Character then
		task.spawn(hookCharacter, player, player.Character)
	end
	publish(player)
end

-- Runs before the encounter service starts (contract). Safe to call once.
function Rewards.Init()
	if started then
		return
	end
	started = true
	local world = Workspace:FindFirstChild("WorldReview")
	local function attach(root)
		local hub = root:FindFirstChild("Hub")
		campus = hub and hub:FindFirstChild("CampusFloor")
		local regions = root:FindFirstChild("Regions")
		if regions then
			regions.ChildAdded:Connect(function(child)
				local def = Roster.ZoneByKey[child.Name]
				if def then
					task.defer(bindZone, def)
				end
			end)
		end
		bindAll()
	end
	if world then
		attach(world)
	else
		local connection
		connection = Workspace.ChildAdded:Connect(function(child)
			if child.Name == "WorldReview" then
				connection:Disconnect()
				task.defer(attach, child)
			end
		end)
	end
	Roles.ProfileChanged:Connect(publish)
	Players.PlayerAdded:Connect(joined)
	for _, player in Players:GetPlayers() do
		joined(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		local a = Rewards.TowerAttempt(player)
		if a then
			finishTheft(player, a, "Disconnect")
		end
		Journey.Visit(player, nil, "Disconnect")
		local run = runs[player]
		if run then
			Journey.Units(player, run.wrappers, false, "Release")
			if not run.banking then
				Journey.Units(player, run.wrappers, true, "Abandoned")
			end
		end
		-- Disconnect abandons transient cargo and releases reservations (build/01 proposal).
		runs[player] = nil
		streaks[player] = nil
		watched[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(Config.TickSeconds)
			local ok, err = pcall(step)
			if not ok then
				warn("[EncounterRewards] step failed: " .. tostring(err))
			end
		end
	end)
end

-- ── Studio test seam ───────────────────────────────────────────────────────────────────────────

local function ledgerOf(player)
	local ledger = Roles.Ledger(player)
	local run = runs[player]
	local carried, reserved = counts(run)
	local wrappers = {}
	for _, wrapper in (if run then run.wrappers else {}) do
		table.insert(wrappers, table.clone(wrapper))
	end
	local count, ids, nextZone = clearSummary(if ledger then ledger.clears else {})
	local streak = streaks[player]
	return {
		ready = ledger ~= nil and ledger.ready,
		cash = ledger and ledger.cash,
		power = ledger and ledger.power,
		playerLevel = ledger and ledger.playerLevel,
		packs = ledger and ledger.packs,
		packLots = ledger and ledger.packLots,
		packTiers = ledger and ledger.packTiers,
		losses = ledger and ledger.losses,
		lastLoss = ledger and ledger.lastLoss,
		capacity = if ledger then ledger.capacity else 5,
		carried = carried,
		reserved = reserved,
		wrappers = wrappers,
		banks = ledger and ledger.banks,
		lastAward = run and run.lastAward,
		clears = count,
		cleared = ids,
		nextZone = nextZone,
		runId = run and run.id,
		returnZones = joinZones(run and run.returnZones),
		runCleared = joinZones(run and run.cleared),
		admitted = joinZones(run and run.admitted),
		openGates = player:GetAttribute("OpenGates"),
		streak = if streak then streak.count else 0,
		enforcing = enforcing(),
	}
end

-- Studio("Ledger", player) → ledger table
-- Studio("Credit", player, grant) → CreditKill (rewardId defaults to a fresh studio ID)
-- Studio("Clears", player, n | { guardianId }) → durable clears = first n roster guardians or the list
-- Studio("Capacity", player, ranks) · Studio("ClearBank", player) · Studio("Reveal", player, zoneKey)
-- Studio("Return", player, zoneKey) (no reach check) · Studio("Bank", player) · Studio("Die", player)
-- Studio("EndRun", player) · Studio("Enforce", bool | nil) · Studio("Payouts")
function Rewards.Studio(command, ...)
	if not RunService:IsStudio() then
		return nil
	end
	local player = ...
	if command == "Payouts" then
		local rows = {}
		for index, def in Roster.Zones do
			local row = table.clone(PAYOUTS[index])
			row.zone = def.key
			row.guardianId = def.guardianId
			rows[index] = row
		end
		return rows
	elseif command == "Enforce" then
		enforceOverride = select(1, ...)
		return enforcing()
	end
	if typeof(player) ~= "Instance" or not player:IsA("Player") then
		return nil
	end
	if command == "Ledger" then
		return ledgerOf(player)
	elseif command == "Credit" then
		local grant = table.clone(select(2, ...) or {})
		grant.fixture = true
		grant.ownerId = grant.ownerId or player.UserId
		grant.rewardId = grant.rewardId or ("studio:%s"):format(HttpService:GenerateGUID(false))
		local def = Roster.ZoneByKey[grant.zoneKey] or Roster.Zones[grant.zoneIndex or 1]
		grant.zoneKey = def.key
		grant.zoneIndex = def.index
		if grant.guardian then
			grant.guardianId = def.guardianId
			grant.level = grant.level or def.guardian.level
		else
			grant.pocket = grant.pocket or 1
			grant.level = grant.level or def.field.pockets[grant.pocket].level
		end
		return Rewards.CreditKill(player, grant), grant.rewardId
	elseif command == "Clears" then
		local value = select(2, ...)
		local ids = {}
		if type(value) == "number" then
			for index = 1, math.clamp(value, 0, #Roster.Zones) do
				table.insert(ids, Roster.Zones[index].guardianId)
			end
		elseif type(value) == "table" then
			ids = value
		end
		local ok = Roles.StudioRewards(player, { clears = ids })
		publish(player)
		return ok
	elseif command == "Capacity" then
		local ok = Roles.StudioRewards(player, { capacityRanks = select(2, ...) or 0 })
		publish(player)
		return ok
	elseif command == "ClearBank" then
		return Roles.StudioRewards(player, { clearLots = true, clearLosses = true })
	elseif command == "Reveal" then
		return openChest(player, select(2, ...))
	elseif command == "Return" then
		return returnHome(player, select(2, ...), true)
	elseif command == "Bank" then
		return bank(player)
	elseif command == "Die" then
		local _, humanoid = character(player)
		if humanoid then
			humanoid.Health = 0
		end
		return humanoid ~= nil
	elseif command == "EndRun" then
		endRun(player)
		return true
	end
	return nil
end

return Rewards
