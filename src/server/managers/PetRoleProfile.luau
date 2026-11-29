local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")
local B = require(game:GetService("ReplicatedStorage").Shared.Pets.Echowing)

local Catalog = require(game:GetService("ReplicatedStorage").Shared.Pets.PackCatalog)
local Progression = require(game:GetService("ReplicatedStorage").Shared.Progression)

local Profile = {}
-- Schema 2 (encounter rewards): durable distinct guardian clears, banked wrapper identities,
-- bank receipts, recoverable-loss records, carry-capacity ranks and the per-session encounter
-- cash ledger. Schema 1 profiles migrate on acquire (Profile.Migrate).
local SCHEMA = 6 -- 6: lift tier, permanent upgrade ranks, trails, auras and rebirths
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
		version = 0,
		revision = 0,
		equipRevision = 0,
		teamCapacity = 1,
		supportSlots = {},
		discovered = {},
		claimed = {},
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
	nextState.discovered = table.clone(current.discovered)
	nextState.claimed = table.clone(current.claimed or {})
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
	if type(old) ~= "table" or type(old.schema) ~= "number" or old.schema > SCHEMA then
		return nil
	end
	if old.schema == SCHEMA then
		return old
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
	return state
end

function Profile.TeamSlot(state, species)
	return if state.primaryId == species then 1 else state.supportSlots[species] or 0
end

function Profile.Capacity(state)
	return Progression.CarryCapacity(math.clamp(state.capacityRanks or 0, 0, Progression.UpgradeByKey.carry.cap))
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
	local units = state.cashUnits + math.max(0, at - state.settledAt) * Profile.Rate(state) * 10 + (extraUnits or 0)
	return math.floor(units / CASH_SCALE)
end

function Profile.Settle(state, at)
	at = math.max(at, state.settledAt)
	state.cashUnits += (at - state.settledAt) * Profile.Rate(state) * 10
	state.settledAt = at
end

function Profile.PowerProgress(power)
	local level = 1
	local remaining = power
	while true do
		local cost = B.LevelCost(level)
		if remaining < cost then
			return level, remaining
		end
		remaining -= cost
		level += 1
	end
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
			return store:UpdateAsync(tostring(userId), transform)
		end)
	end
	local old = memory[userId]
	local value = transform(old)
	if value then
		memory[userId] = value
	end
	return true, value
end

function Profile.Acquire(userId, token)
	local at = Profile.Now()
	return Profile.Update(userId, function(old)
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
		local elapsed = math.clamp(at - state.settledAt, 0, MAX_ABSENCE_MS)
		local priorCash = math.floor(state.cashUnits / CASH_SCALE)
		state.cashUnits += elapsed * state.offlineRate
		state.offlineReceipt = {
			id = token,
			elapsed = math.floor(elapsed / 1000),
			cash = math.floor(state.cashUnits / CASH_SCALE) - priorCash,
		}
		state.settledAt = math.max(at, state.settledAt)
		state.version += 1
		state.lease = { token = token, untilMs = at + LEASE_MS }
		state.lastOperation = "join:" .. token
		state.clientHigh = 0
		state.clientReceipts = {}
		return state
	end)
end

function Profile.Commit(userId, token, current, draft, operation, closing)
	draft.version = current.version + 1
	draft.lastOperation = operation
	draft.offlineRate = Profile.Rate(draft)
	draft.lease = if closing then nil else { token = token, untilMs = draft.settledAt + LEASE_MS }
	local at = Profile.Now()
	return Profile.Update(userId, function(old)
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
