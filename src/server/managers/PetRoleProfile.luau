local Wallet = require(script.Parent.EvolutionWallet)
local CashLedger = require(script.Parent.CashLedger)
local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")
local B = require(game:GetService("ReplicatedStorage").Shared.Pets.Echowing)

local Catalog = require(game:GetService("ReplicatedStorage").Shared.Pets.PackCatalog)
local Progression = require(game:GetService("ReplicatedStorage").Shared.Progression)
local Preferences = require(game:GetService("ReplicatedStorage").Shared.PlayerPreferences)

local Tutorial = require(game:GetService("ReplicatedStorage").Shared.Tutorial)
local Floors = require(game:GetService("ReplicatedStorage").Shared.FloorProgression)

local Profile = {}
-- P10. Keep the underlying cash schema and version fence readable by the prior route.
local TOWER_VERSION = 1
-- Schema 2 (encounter rewards): durable distinct guardian clears, banked wrapper identities,
-- bank receipts, recoverable-loss records, carry-capacity ranks and the per-session encounter
-- cash ledger. Schema 1 profiles migrate on acquire (Profile.Migrate).
local SCHEMA = 7 -- 7: player audio, camera and visual preferences
local BANK_RECEIPTS = 32
local LOSS_RECORDS = 8
local LEASE_MS = 90_000
local CASH_SCALE = 10_000
local MAX_ABSENCE_MS = 24 * 60 * 60 * 1000
local memory = {}
local store

function Profile.Init()
	if not RunService:IsStudio() or workspace:GetAttribute("EchowingPersistInStudio") == true then
		store = DataStoreService:GetDataStore("SuperheroPetGameplay_v1")
	end
end

function Profile.Now()
	return math.floor(workspace:GetServerTimeNow() * 1000)
end

function Profile.New(at)
	return {
		schema = SCHEMA,
		evolution = Wallet.New(),
		preferences = Preferences.Copy(nil),
		tripV2 = {}, -- absent on pre-V2 saves, whose lifetime history is unknown
		onboardingMask = 0, -- lifetime analytics milestones for newly onboarded players
		version = 0,
		revision = 0,
		equipRevision = 0,
		teamCapacity = 1,
		supportSlots = {},
		discovered = {},
		claimed = {},
		creatorCodeCount = 0,
		redeemedCreatorCodes = {},
		owned = {},
		vitality = {},
		places = {},
		packs = { Yard = 0, Guardian = 0 },
		packLots = {},
		clears = {},
		bankReceipts = {},
		bankOrder = {},
		losses = {},
		capacityRanks = 0,
		paidReceipts = {},
		cooldowns = {},
		rewardIds = {},
		rewardOrder = {},
		clientHigh = 0,
		clientReceipts = {},
		power = 0,
		playerLevel = 1,
		xp = 0,
		cashUnits = Progression.StartingCash * CASH_SCALE,
		settledAt = at,
		offlineRate = 0,
		tutorial = 0,
		stationTier = 1,
		upgrades = {},
		trails = { owned = {} },
		auras = { owned = {} },
		rebirths = 0,
		potions = { stock = {}, restockAt = {}, items = {}, active = {} },
		pendingGifts = {},
	}
end

function Profile.Copy(current)
	local nextState = table.clone(current)
	nextState.evolution = Wallet.Copy(current.evolution)
	nextState.tripV2 = current.tripV2 and table.clone(current.tripV2)
	nextState.preferences = Preferences.Copy(current.preferences)
	nextState.discovered = table.clone(current.discovered)
	nextState.claimed = table.clone(current.claimed or {})
	nextState.redeemedCreatorCodes = table.clone(current.redeemedCreatorCodes or {})
	nextState.owned = table.clone(current.owned)
	nextState.supportSlots = table.clone(current.supportSlots)
	nextState.vitality = table.clone(current.vitality or {})
	nextState.places = table.clone(current.places)
	nextState.packs = table.clone(current.packs)
	nextState.packLots = table.clone(current.packLots or {})
	nextState.clears = table.clone(current.clears or {})
	nextState.bankReceipts = table.clone(current.bankReceipts or {})
	nextState.bankOrder = table.clone(current.bankOrder or {})
	nextState.losses = table.clone(current.losses or {})
	nextState.paidReceipts = table.clone(current.paidReceipts or {})
	nextState.cooldowns = table.clone(current.cooldowns)
	nextState.rewardIds = table.clone(current.rewardIds)
	nextState.rewardOrder = table.clone(current.rewardOrder)
	nextState.clientReceipts = table.clone(current.clientReceipts)
	nextState.upgrades = table.clone(current.upgrades or {})
	local trails, auras = current.trails or { owned = {} }, current.auras or { owned = {} }
	nextState.trails = { owned = table.clone(trails.owned), equipped = trails.equipped }
	nextState.auras = { owned = table.clone(auras.owned), equipped = auras.equipped }
	local potions = current.potions or {}
	nextState.potions = {
		stock = table.clone(potions.stock or {}),
		restockAt = table.clone(potions.restockAt or {}),
		items = table.clone(potions.items or {}),
		active = table.clone(potions.active or {}),
	}
	nextState.pendingGifts = table.clone(current.pendingGifts or {})
	return nextState
end

-- Upgrade an older saved profile in place on a copy. Returns nil for an unknown or newer schema so
-- an older server never overwrites a profile it cannot read.
function Profile.Migrate(old)
	if type(old) ~= "table" or type(old.schema) ~= "number" or old.schema < 1 or old.schema % 1 ~= 0 or old.schema > 8 or not CashLedger.Valid(old) then
		return nil
	end
	if old.towerVersion ~= nil and old.towerVersion ~= TOWER_VERSION then
		return nil
	end
	local state = table.clone(old)
	if state.schema < 2 then
		-- 1 → 2: encounter rewards. Existing prototype pack counts stay as they are; wrappers banked
		-- from now on also carry their identity in packLots. No clears are inferred from old rewards.
		state.packLots = {}
		state.clears = {}
		state.bankReceipts = {}
		state.bankOrder = {}
		state.losses = {}
		state.capacityRanks = 0
		state.schema = 2
	end
	if state.schema < 3 then
		state.vitality = {}
		state.schema = 3
	end
	if state.schema < 4 then
		-- Existing primary, last kit, health and pen assignments carry over.
		state.teamCapacity = 1
		state.supportSlots = {}
		state.schema = 4
	end
	if state.schema < 5 then
		state.claimed = {}
		state.schema = 5
	end
	if state.schema < 6 then
		-- Economy wiring: everyone starts at lift tier 1 with no ranks or gear; capacityRanks carry over.
		state.stationTier = 1
		state.upgrades = {}
		state.trails = { owned = {} }
		state.auras = { owned = {} }
		state.rebirths = 0
		state.potions = { stock = {}, restockAt = {}, items = {}, active = {} }
		state.pendingGifts = {}
		state.schema = 6
	end
	if state.schema < 7 then
		state.preferences = Preferences.Copy(state.preferences)
		state.schema = 7
	end
	if state.evolution == nil then
		state.evolution = Wallet.New(state.clears)
		state.vitality = table.clone(state.vitality or {})
		for id, v in state.vitality do
			state.vitality[id] = { hp = v.hp, down = v.down, maximum = require(game.ReplicatedStorage.Shared.CompanionTuning).MaxHealth }
		end
	end
	if not Wallet.Valid(state) then return nil end
	-- Count the original claim even if the player has already opened that pack.
	local redeemed = table.clone(state.redeemedCreatorCodes or {})
	if type(state.creatorPack2026) == "string" then
		redeemed[state.creatorPack2026] = true
	end
	state.redeemedCreatorCodes = redeemed
	state.creatorCodeCount = 0
	for _, used in redeemed do
		if used then
			state.creatorCodeCount += 1
		end
	end
	return state
end

function Profile.TeamSlot(state, species)
	return if state.primaryId == species then 1 else state.supportSlots[species] or 0
end

function Profile.Capacity(state, player)
	return Progression.CarryCapacity(math.clamp(state.capacityRanks or 0, 0, Progression.UpgradeByKey.carry.cap), player)
end

-- P06. Bind only one complete, server-awarded Yard set. Retain the original
-- identities across reordering, retries and rejoining. Lots 4–6 stay ordinary.
function Profile.BindStarterPacks(state, lots, ownerId, bankId)
	if state.tutorialPacks or state.starterOpening or state.guaranteedEpic or #state.bankOrder > 0 then
		return
	end
	local ids, reward = {}, nil
	for _, lot in lots do
		if lot.tutorialEpic then
			return
		end
		local index = lot.grantIndex
		if lot.guardianId == "W1.Custodian" and lot.tier == "Apprentice"
			and lot.ownerId == ownerId and lot.earned and not lot.paidDraws
			and type(lot.rewardId) == "string" and lot.rewardId ~= ""
			and (index == 1 or index == 2 or index == 3) then
			if ids[index] or (reward and reward ~= lot.rewardId) then
				return
			end
			ids[index], reward = lot.id, lot.rewardId
		end
	end
	if not (ids[1] and ids[2] and ids[3]) then
		return
	end
	state.tutorialPacks = { starter = state.starter, ids = ids, ownerId = ownerId, rewardId = reward, bankId = bankId }
end

function Profile.StarterIndices(state)
	local lesson = state.tutorialPacks
	if lesson.starter ~= state.starter or not state.owned[state.starter] then
		return nil
	end
	local indices = {}
	for at, lot in state.packLots do
		local index = table.find(lesson.ids, lot.id)
		if index then
			if indices[index] or lot.tier ~= "Apprentice" or lot.tutorialEpic or lot.paidDraws
				or lot.ownerId ~= lesson.ownerId or lot.rewardId ~= lesson.rewardId or lot.grantIndex ~= index then
				return nil
			end
			indices[index] = at
		end
	end
	return if indices[1] and indices[2] and indices[3] then indices else nil
end

function Profile.RecordBank(state, bankId, receipt)
	state.bankReceipts[bankId] = receipt
	table.insert(state.bankOrder, bankId)
	while #state.bankOrder > BANK_RECEIPTS do
		state.bankReceipts[table.remove(state.bankOrder, 1)] = nil
	end
end

function Profile.RecordLoss(state, loss)
	table.insert(state.losses, loss)
	while #state.losses > LOSS_RECORDS do
		table.remove(state.losses, 1)
	end
end

function Profile.PenSlot(state, species)
	for at, resident in state.places do
		if resident == species then
			return tonumber(at)
		end
	end
	return 0
end

function Profile.Rate(state)
	local total = 0
	for _, species in state.places do
		local row = state.owned[species]
		if row and Catalog.Pets[species] then
			total += Catalog.Rate(species, row.level)
		end
	end
	return total * Progression.CashMultiplier(state)
end

function Profile.Cash(state, at, extraUnits)
	return CashLedger.Display(state, math.max(0, at - state.settledAt), Profile.Rate(state), extraUnits)
end

function Profile.Settle(state, at)
	at = math.max(at, state.settledAt)
	CashLedger.Settle(state, at - state.settledAt, Profile.Rate(state), false)
	state.settledAt = at
end

function Profile.PowerProgress(power)
	assert(power >= 0 and power < math.huge, "Expected a finite, nonnegative Power total")
	local level = 1
	while power >= B.PowerAtLevel(level + 1) do
		level += 1
	end
	return level, math.floor(power - B.PowerAtLevel(level))
end

function Profile.SetPower(state, power)
	state.power = power
	state.playerLevel, state.xp = Profile.PowerProgress(power)
end

function Profile.RecordClient(state, sequence, result)
	state.clientHigh = sequence
	state.clientReceipts[tostring(sequence)] = result
	for key in state.clientReceipts do
		if tonumber(key) <= sequence - 24 then
			state.clientReceipts[key] = nil
		end
	end
end

function Profile.Update(userId, transform)
	if store then
		return pcall(function()
			-- The store envelope fences off pre-rollout writers. Keep the cash ledger's
			-- 7/8 discriminator and optimistic version independent inside this boundary.
			local function decode(raw)
				if raw and raw.schema == 9 then
					local state = table.clone(raw)
					state.schema, state.cashSchema = raw.cashSchema, nil
					return state
				end
				return raw
			end
			local result = store:UpdateAsync(tostring(userId), function(raw)
				local nextState = transform(decode(raw))
				if not nextState then return nil end
				local saved = table.clone(nextState)
				saved.cashSchema, saved.schema = saved.schema, 9
				return saved
			end)
			return decode(result)
		end)
	end
	local old = memory[userId]
	local value = transform(old)
	if value then
		memory[userId] = value
	end
	return true, value
end

-- Process-local health. Keep identities private, including for unresolved writes.
local unresolved, outcomes = {}, {}
local deliveryErrors = 0
local function report(userId, kind, status, elapsed)
	if RunService:IsStudio() then return end
	local player = game:GetService("Players"):GetPlayerByUserId(userId)
	if not player then return end
	local keys = Enum.AnalyticsCustomFieldKeys
	local fields = {
		[keys.CustomField01.Name] = "p2-" .. tostring(game.PlaceVersion),
		[keys.CustomField02.Name] = kind,
		[keys.CustomField03.Name] = status,
	}
	local analytics = game:GetService("AnalyticsService")
	analytics:LogCustomEvent(player, "SaveAttemptCount", 1, fields)
	analytics:LogCustomEvent(player, "SaveAttemptSeconds", elapsed, fields)
end
local function observe(userId, operation, kind, transform)
	local started = os.clock()
	local key = tostring(userId) .. ":" .. operation
	local prior = unresolved[key]
	local ok, result = Profile.Update(userId, transform)
	local elapsed = os.clock() - started
	local status = if not ok then "Unknown" elseif result then "Saved" else "Rejected"
	local label = kind .. "/" .. status
	local row = outcomes[label] or { count = 0, seconds = 0, retries = 0 }
	row.count += 1
	row.seconds += elapsed
	if prior then
		row.retries += 1
	end
	outcomes[label] = row
	if not pcall(report, userId, kind, status, elapsed) then
		deliveryErrors += 1
	end
	if ok then
		unresolved[key] = nil
	elseif not prior then
		unresolved[key] = started
		warn("[Save] Unknown result", kind)
	end
	return ok, result
end

function Profile.Health()
	local rows, oldest, count = {}, 0, 0
	for label, row in outcomes do
		rows[label] = table.clone(row)
	end
	for _, started in unresolved do
		count += 1
		oldest = math.max(oldest, os.clock() - started)
	end
	return { analyticsErrors = deliveryErrors, outcomes = rows, unresolved = count, oldestSeconds = oldest }
end

-- Owner-controlled campaigns. Keep old rows for returning players. Only after the
-- owner's release instruction set cutoff to the saved milestone's 'at' (Unix seconds).
-- A new goal gets its own key. No client or vote response can release a pack.
local campaigns = {
	{ key = "likes100", pack = "Night Sky", cutoff = nil },
}

local function communityJoin(state, at)
	local entries = table.clone(state.communityEntries or {})
	state.communityEntries = entries
	for _, campaign in campaigns do
		local first = entries[campaign.key]
		if not campaign.cutoff then
			entries[campaign.key] = first or at
		elseif type(first) == "number" and first <= campaign.cutoff * 1000 then
			table.insert(state.packLots, {
				id = "community:" .. campaign.key, tier = campaign.pack,
				catalogVersion = Catalog.Version, at = at,
			})
			state.packs.Guardian += 1
			entries[campaign.key] = "delivered"
		end
	end
end

-- The original clear timestamps remain the checkpoint. Record the first
-- missing predecessor for review without granting progress or adding a cursor.
local function checkClears(state)
	local missing
	state.clearGap = nil
	for _, zone in Floors.Zones do
		if not state.clears[zone.guardianId] then
			missing = missing or zone.guardianId
		elseif missing then
			state.clearGap = missing
			break
		end
	end
end

local function migrateTower(state, returning, at)
	checkClears(state)
	if state.towerVersion then
		return
	end
	if returning then
		if state.starter and state.tutorialVersion ~= Tutorial.Version then
			state.tutorial = Tutorial.Resume(state)
			state.tutorialVersion = Tutorial.Version
		end
		-- Do not mark a paused collection as processed.
		if not Catalog.Rules.operations then
			return
		end
		local rows = Wallet.CatchUp(state)
		if #rows > 0 then
			local id = "tower-evolution:" .. TOWER_VERSION
			state.collectionReceipt = { id = id, evolutions = rows }
			state.revision += 1
			Wallet.Seal(state.evolution, id, math.floor(at / 1000))
			Profile.Resize(state.vitality, state.owned)
		end
	end
	state.towerVersion = TOWER_VERSION
end

function Profile.Acquire(userId, token)
	local at = Profile.Now()
	return observe(userId, "join:" .. token, "Join", function(old)
		if old then
			old = Profile.Migrate(old)
			if not old then
				return nil
			end
		end
		if old and old.lease then
			if old.lease.token == token then
				return old
			end
			if old.lease.untilMs > at then
				return nil
			end
		end
		local state = if old then Profile.Copy(old) else Profile.New(at)
		communityJoin(state, at)
		-- Older saves cached level/XP by subtracting a rounded cost at each level.
		-- Total trained Power is authoritative and survives this refresh unchanged.
		state.playerLevel, state.xp = Profile.PowerProgress(state.power)
		Profile.Resize(state.vitality, state.owned)
		local elapsed = math.clamp(at - state.settledAt, 0, MAX_ABSENCE_MS)
		local payout = CashLedger.Settle(state, elapsed, state.offlineRate, true)
		state.offlineReceipt = {
			id = token,
			elapsed = math.floor(elapsed / 1000),
			cash = payout,
		}
		state.settledAt = math.max(at, state.settledAt)
		-- Owner P10. Credit the entire prior absence at the saved rate first.
		migrateTower(state, old ~= nil, at)
		state.offlineRate = Profile.Rate(state)
		state.version += 1
		-- Keep the original acquisition result on a same-token retry after a lost response.
		state.lease = { token = token, untilMs = at + LEASE_MS,
			cohort = if not old then "Fresh" elseif old.tripV2 then "Returning" else "Migrated" }
		state.lastOperation = "join:" .. token
		state.clientHigh = 0
		state.clientReceipts = {}
		return state
	end)
end

function Profile.Resize(vitality, owned)
	for id, v in vitality do
		local row = owned[id]
		if row then
			local maximum = Catalog.Health(row.level)
			local old = v.maximum or maximum
			if maximum ~= v.maximum then
				vitality[id] = { hp = math.clamp(v.hp / old, 0, 1) * maximum, maximum = maximum, down = v.down }
			end
		end
	end
end

function Profile.Commit(userId, token, current, draft, operation, closing)
	if not CashLedger.Valid(draft) or not Wallet.Valid(draft) then
		return true, nil
	end
	Wallet.Seal(draft.evolution, operation, os.time())
	Profile.Resize(draft.vitality, draft.owned)
	checkClears(draft)
	draft.version = current.version + 1
	draft.lastOperation = operation
	draft.offlineRate = Profile.Rate(draft)
	draft.lease = if closing then nil else { token = token, untilMs = draft.settledAt + LEASE_MS }
	local at = Profile.Now()
	local prefix = string.match(operation, "^([^:]+):")
	local kinds = { paid = "Paid", bank = "Bank", loss = "Loss", checkpoint = "Checkpoint",
		["gift-intent"] = "Intent", ["gift-sent"] = "Gift", passpet = "Pass", passslot = "Pass" }
	local kind = if closing then "Close" else kinds[prefix] or "Action"
	return observe(userId, operation, kind, function(old)
		if old and old.lastOperation == operation then
			return old
		end
		if
			not old
			or not old.lease
			or old.lease.token ~= token
			or old.version ~= current.version
			or old.lease.untilMs <= at
		then
			return nil
		end
		return draft
	end)
end

function Profile.LeaseDuration()
	return LEASE_MS
end

function Profile.CashUnits(cash)
	return math.floor(cash * CASH_SCALE + 0.5)
end

return Profile
