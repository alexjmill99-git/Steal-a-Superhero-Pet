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
local Roles = require(script.Parent.PetRoleManager)
local Feedback = require(script.Parent.FeedbackReceipts)

local Rewards = {}

-- ── Tuning ─────────────────────────────────────────────────────────────────────────────────────

local Config = {
	StreakSeconds = 5, -- proposal: build/01 upgrade table, Streak Time base 5 s
	StreakStep = 0.02, -- proposal: build/01, +2 pp per extra kill in the window; a 12× streak reads +22% (matches the filmed counter)
	StreakCap = 1.0, -- proposal: build/01, streak bonus capped at +100%
	LevelStep = 0.08, -- proposal: build/01, ordinary base × (1 + 0.08 × (enemy level − field minimum))
	WrappersPerChest = 1, -- ref: Fresh 01:29.5 (1/5) and 05:54.5 (2/5), one wrapper per eligible K.O.; 2× Boss Loot is not built
	PriorClearPassesLiveGuardian = false, -- proposal: build/02 gate ownership, a live guardian on a new run is fought for clearance
	-- ref: the chest opens itself. K.O. → open = client landing 0.4 s (Loot.ChestDelay) + landing →
	-- open 1.0 s (A 02:43.2→02:44.2, Fresh 05:54.8→05:55.8, Fresh 21:31.4→21:32.3 with the avatar
	-- ~10 studs away and no input). No recording shows a chest prompt.
	ChestOpenDelay = 1.4,
	BeaconReach = 8, -- proposal: same reach as the prior Yard beacon
	-- inferred: a tap. Prompt-to-wash 0.6 s (Fresh 06:26.4→06:27.0), 0.4 s (39:42.8→39:43.2) and
	-- 1.1 s (A 02:49.9→02:51.0) with no hold ring on the key badge.
	BeaconHold = 0,
	TickSeconds = 0.25, -- proposal: hub, gate and admission sampling period
	PushBack = 8, -- proposal: studs in front of a closed gate an uncleared intruder is returned to
}
Rewards.Config = Config

-- Base payouts before modifiers. [zone] = { ordinary cash, ordinary Power, boss cash, boss Power }.
-- Zones 1–4 are the build/01 "Encounter payouts and extraction" table, kept as tuning fixtures.
local FIXTURE = {
	{ 15, 360, 320, 180 }, -- proposal: build/01 (Ruins); boss $320/≈180 Power also read at ref Fresh 01:29.5–01:36
	{ 26, 55, 595, 125 }, -- proposal: build/01 (Forest)
	{ 48, 110, 1610, 760 }, -- proposal: build/01 (Desert)
	{ 95, 420, 3000, 1750 }, -- proposal: build/01 (Frozen Peaks)
}
-- Zones 5–10 extend zone 4 with a labeled proposal curve:
--   cash × CASH_STEP per zone. derived: Fresh 25:23 Infernus pickup +$30.8K ÷ Fresh 15:41 Frigidus
--     +$9.33K ≈ 3.3, both on a modified account; equal cash modifiers are assumed, unverified.
--   Power × 1.15^(level − zone-4 level), the ordinary field minimum or the guardian level. derived:
--     XP fit required(L) = 100 × 1.15^(L−1) (build/01), so a kill stays the same fraction of a level.
-- Rounded to three significant figures. Every 5–10 value is a proposal and stays Open for parity.
local CASH_STEP = 3.3
local POWER_STEP = 1.15

-- Chest wrapper tiers, rolled once per reservation. production/04 §04.3 "Personal wrapper roll".
local Catalog = require(game:GetService("ReplicatedStorage").Shared.Pets.PackCatalog)

local TAG_RETURN_PROMPT = "BatYardReturnPrompt" -- existing client tag; RewardZone scopes it per court
local TAG_ART = "EncounterRewardArt"
local TAG_BARRIER = "EncounterGateBarrier"
local NOTICE_FULL = "Pack bag full — return home" -- ref copy: build/02 full bag

-- ── Payout table ───────────────────────────────────────────────────────────────────────────────

local function sig3(n)
	if n < 1000 then
		return math.floor(n + 0.5)
	end
	local step = 10 ^ (math.floor(math.log10(n)) - 2)
	return math.floor(n / step + 0.5) * step
end

local function minFieldLevel(def)
	local lowest = math.huge
	for _, pocket in def.field.pockets do
		lowest = math.min(lowest, pocket.level)
	end
	return lowest
end

local PAYOUTS = {}
do
	local anchor = Roster.Zones[4]
	local base = FIXTURE[4]
	for index, def in Roster.Zones do
		local fixed = FIXTURE[index]
		if fixed then
			PAYOUTS[index] = {
				ordinaryCash = fixed[1],
				ordinaryPower = fixed[2],
				bossCash = fixed[3],
				bossPower = fixed[4],
				source = "build/01 fixture",
			}
		else
			PAYOUTS[index] = {
				ordinaryCash = sig3(base[1] * CASH_STEP ^ (index - 4)),
				ordinaryPower = sig3(base[2] * POWER_STEP ^ (minFieldLevel(def) - minFieldLevel(anchor))),
				bossCash = sig3(base[3] * CASH_STEP ^ (index - 4)),
				bossPower = sig3(base[4] * POWER_STEP ^ (def.guardian.level - anchor.guardian.level)),
				source = "proposal curve",
			}
		end
	end
end
Rewards.Payouts = PAYOUTS

-- ── State ──────────────────────────────────────────────────────────────────────────────────────

local random = Random.new()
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
local function notice(player, text, tone, code)
	if player.Parent == Players then
		player:SetAttribute("RewardNotice", text)
		player:SetAttribute("RewardNoticeAt", Workspace:GetServerTimeNow())
		Feedback.Emit(player, "Notice", nil, { tone = tone or "info", code = code or "", text = text })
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
			sealed = {}, -- [zone] = true from the K.O. until that chest opens itself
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

local function ordinaryPayout(player, def, level)
	local payout = PAYOUTS[def.index]
	local floorLevel = minFieldLevel(def)
	local scale = 1 + Config.LevelStep * math.max(0, (tonumber(level) or floorLevel) - floorLevel)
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

local function grantGuardian(player, def, rewardId, firstClear)
	local run = ensureRun(player)
	run.returnZones[def.key] = true
	run.cleared[def.key] = true
	run.sealed[def.key] = true
	local capacity = capacityOf(player)
	local entitled = Config.WrappersPerChest
	local fit = math.clamp(capacity - #run.wrappers, 0, entitled)
	local granted = {}
	for grantIndex = 1, fit do
		local chest = Catalog.Chests[def.index]
		local tier = Catalog.RollTier(if firstClear and chest.firstClear then chest.firstClear else chest.wrapperPercent, random)
		table.insert(granted, tier)
		table.insert(run.wrappers, {
			id = ("%s:%d:%d"):format(rewardId, player.UserId, grantIndex),
			rewardId = rewardId,
			grantIndex = grantIndex,
			tier = tier,
			zone = def.key,
			guardianId = def.guardianId,
			revealed = false,
		})
	end
	-- A chest drops on every K.O., even with a full bag (Fresh 21:31.4 at 5/5): it still opens and
	-- the home portal still follows. The full-bag notice arrives with the open (Fresh 21:33.5).
	local carried, reserved = counts(run)
	Feedback.Emit(player, "ChestReady", rewardId .. ":chest", {
		zoneKey = def.key,
		origin = cofferPosition(def.key),
		wrappers = granted,
		carried = carried + reserved,
		capacity = capacity,
	})
	if fit > 0 and fit < entitled then
		notice(player, ("Bag space for %d of %d packs — return home"):format(fit, entitled), "warning", "BagPartial")
	elseif fit > 0 then
		local template = Roster.Templates[def.guardian.template]
		notice(
			player,
			("%s defeated"):format(if template then template.displayName else def.title),
			"milestone",
			"GuardianDefeated"
		)
	end
	local runId = run.id
	task.delay(Config.ChestOpenDelay, function()
		local current = runs[player]
		if current and current.id == runId and player.Parent == Players then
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
	if type(grant) ~= "table" then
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
	local payout = PAYOUTS[def.index]
	local cash, power, streak
	if guardian then
		cash, power = payout.bossCash, payout.bossPower
	else
		cash, power, streak = ordinaryPayout(player, def, grant.level)
	end
	local ok, info = Roles.CreditEncounter(player, rewardId, {
		cash = cash,
		power = power,
		guardianId = if guardian then def.guardianId else nil,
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
		grantGuardian(player, def, rewardId, info.firstClear)
	end
	publish(player)
	return true
end

function Rewards.HasClear(player, guardianId)
	return Roles.HasClear(player, guardianId)
end

-- ── Chest, bank and loss ───────────────────────────────────────────────────────────────────────

local function describe(wrappers)
	local order, tally = {}, {}
	for _, wrapper in wrappers do
		if not tally[wrapper.tier] then
			table.insert(order, wrapper.tier)
		end
		tally[wrapper.tier] = (tally[wrapper.tier] or 0) + 1
	end
	local parts = {}
	for _, tier in order do
		table.insert(parts, ("%s ×%d"):format(if Catalog.Packs[tier] then Catalog.Packs[tier].name else tier, tally[tier]))
	end
	return table.concat(parts, ", ")
end

-- The automatic open (Config.ChestOpenDelay after the K.O.) marks this court's reservations
-- revealed. A full bag still opens the chest, empty; a replay (Studio) reports what it held.
function openChest(player, zoneKey)
	local run = runs[player]
	if not run or not run.returnZones[zoneKey] or run.banking then
		return false
	end
	run.sealed[zoneKey] = nil
	local fresh, earlier = {}, {}
	for _, wrapper in run.wrappers do
		if wrapper.zone == zoneKey then
			if wrapper.revealed then
				table.insert(earlier, wrapper)
			else
				wrapper.revealed = true
				table.insert(fresh, wrapper)
			end
		end
	end
	local carried, reserved = counts(run)
	local capacity = capacityOf(player)
	if #fresh > 0 then
		Feedback.Emit(player, "ChestOpened", ("%s:open:%s:%s"):format(run.id, zoneKey, fresh[1].rewardId or ""), {
			zoneKey = zoneKey,
			origin = cofferPosition(zoneKey),
			wrappers = tierList(fresh),
			carried = carried + reserved,
			capacity = capacity,
		})
		notice(
			player,
			("%s · %d/%d carried"):format(describe(fresh), carried + reserved, capacity),
			"info",
			"ChestOpened"
		)
	elseif carried + reserved >= capacity then
		-- L5: an empty ChestOpened tells the client to leave the uncollectable pack on the ground.
		Feedback.Emit(player, "ChestOpened", ("%s:full:%s:%d"):format(run.id, zoneKey, os.clock() * 10 // 1), {
			zoneKey = zoneKey,
			origin = cofferPosition(zoneKey),
			wrappers = {},
			carried = carried + reserved,
			capacity = capacity,
		})
		notice(player, NOTICE_FULL, "warning", "BagFull")
	elseif #earlier > 0 then
		notice(player, ("Chest already opened · %s"):format(describe(earlier)), "info", "ChestAlreadyOpened")
	else
		notice(player, "This chest has nothing for you", "info", "ChestEmpty")
	end
	publish(player)
	return #fresh > 0
end

local resolveLoss

-- Bank every revealed wrapper once, release unopened reservations and end the expedition.
local function bank(player)
	local run = runs[player]
	if not run or run.banking then
		return false
	end
	local revealed = {}
	for _, wrapper in run.wrappers do
		if wrapper.revealed then
			table.insert(revealed, wrapper)
		end
	end
	local ok = true
	if #revealed > 0 then
		run.banking = true
		ok = Roles.BankWrappers(player, "bank:" .. run.id, revealed)
		run.banking = false
	end
	if runs[player] ~= run then
		return ok
	end
	if not ok then
		if run.died then
			resolveLoss(player, run)
		else
			run.bankRetryAt = os.clock() + 5
			notice(player, "Banking could not be saved. Try again.", "error", "BankFailed")
		end
		return false
	end
	endRun(player)
	if #revealed > 0 then
		local ledger = Roles.Ledger(player)
		local packs = ledger and ledger.packs
		Feedback.Emit(player, "Banked", "bank:" .. run.id, {
			count = #revealed,
			tiers = tierList(revealed),
			packCount = if packs then (packs.Yard or 0) + (packs.Guardian or 0) else 0,
		})
		notice(player, ("Banked %s"):format(describe(revealed)), "info", "Banked")
	end
	return true, not run.died
end

-- fromDeath: the Death receipt already told the player (C6 toast), so skip the duplicate notice.
function resolveLoss(player, run, fromDeath)
	if runs[player] == run then
		runs[player] = nil
	end
	local revealed = {}
	for _, wrapper in run.wrappers do
		if wrapper.revealed then
			table.insert(revealed, wrapper)
		end
	end
	publish(player)
	if #revealed > 0 then
		if not fromDeath then
			notice(
				player,
				("Lost %d carried pack%s"):format(#revealed, if #revealed == 1 then "" else "s"),
				"error",
				"PacksLost"
			)
		end
		task.spawn(Roles.RecordLoss, player, "loss:" .. run.id, revealed)
	end
end

local function onDeath(player)
	streaks[player] = nil
	publishStreak(player, nil)
	local run = runs[player]
	-- A bank in flight resolves first, so its packs are not reported lost here.
	local lost = 0
	if run and not run.banking then
		for _, wrapper in run.wrappers do
			if wrapper.revealed then
				lost += 1
			end
		end
	end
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
	resolveLoss(player, run, true)
end

local function returnHome(player, zoneKey, skipReach)
	local root = character(player)
	local run = runs[player]
	local entry = entries[zoneKey]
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

local function guardianAlive(zoneKey, cache)
	if cache[zoneKey] ~= nil then
		return cache[zoneKey]
	end
	local actors = Workspace:FindFirstChild("EnemyActors")
	local folder = actors and actors:FindFirstChild(zoneKey)
	local id = Roster.SlotId(zoneKey)
	local alive = false
	for _, model in (if folder then folder:GetChildren() else {}) do
		if model:GetAttribute("EnemyId") == id then
			alive = model:GetAttribute("EnemyDefeated") ~= true
			break
		end
	end
	cache[zoneKey] = alive
	return alive
end

local function gateOpen(player, def, cache)
	local run = runs[player]
	if run and (run.cleared[def.key] or run.admitted[def.key]) then
		return true
	end
	if Roles.HasClear(player, def.guardianId) then
		return Config.PriorClearPassesLiveGuardian or not guardianAlive(def.key, cache)
	end
	return false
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
	-- (not on Studio admission or when a shared guardian's respawn flips the gate).
	local run = runs[player]
	local function cleared(def)
		return (run ~= nil and run.cleared[def.key] == true) or Roles.HasClear(player, def.guardianId) == true
	end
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
	local cache = {}
	for _, player in Players:GetPlayers() do
		local root = character(player)
		local run = runs[player]
		local zoneNow = nil
		if root then
			local position = root.Position
			if campus and contains(campus, position) then
				-- Physical return: entering the hub on foot banks revealed wrappers (build/01).
				if run and not run.banking and not (run.bankRetryAt and os.clock() < run.bankRetryAt) then
					if #run.wrappers > 0 then
						task.spawn(bank, player)
					else
						endRun(player)
					end
				end
			else
				local index = zoneIndexAt(position)
				zoneNow = index
				if index and index >= 2 then
					local previous = Roster.Zones[index - 1]
					if not (run and run.admitted[previous.key]) then
						if gateOpen(player, previous, cache) or not enforcing() then
							run = ensureRun(player)
							for j = 1, index - 1 do
								run.admitted[Roster.Zones[j].key] = true
							end
						else
							pushBack(player, root, previous)
							zoneNow = nil -- pushed back: never title a zone the player can't enter
						end
					end
				end
			end
		end
		local open = {}
		for _, def in Roster.Zones do
			if gateOpen(player, def, cache) then
				open[def.key] = true
			end
		end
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
		table.insert(wrappers, { id = wrapper.id, tier = wrapper.tier, zone = wrapper.zone, revealed = wrapper.revealed })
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
