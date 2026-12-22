local CashLedger = require(script.Parent.CashLedger)
local Catalog = require(game:GetService("ReplicatedStorage").Shared.Pets.PackCatalog)
local service = game:GetService("AnalyticsService")
local studio = game:GetService("RunService"):IsStudio()
local Analytics = {}
local stages = {
	"First control", "First training grant", "First field KO", "Boss eligible", "Chest revealed",
	"Banked", "Opened", "Pen pet earning", "Next expedition",
}
local prepared = setmetatable({}, { __mode = "k" })
local trace = if studio then Instance.new("BindableEvent") else nil
-- Studio cannot submit to Creator Hub. Native QA listens to these same validated arguments.
Analytics.StudioEvent = if trace then trace.Event else nil
local nextWarning = 0

local health = { attempted = 0, failed = 0, dropped = 0, rejected = 0, throttled = 0 }
function Analytics.Health()
	return table.clone(health)
end

local function deliver(method, ...)
	if trace then
		trace:Fire(method, ...)
	else
		service[method](service, ...)
	end
end

local function emit(method, ...)
	health.attempted += 1
	local ok, err = pcall(deliver, method, ...)
	if not ok then
		health.failed += 1
		if os.clock() >= nextWarning then
			nextWarning = os.clock() + 60
			warn("[Analytics] " .. method .. " failed: " .. tostring(err))
		end
	end
end

-- Separate series keep the three dimensions free for release, stage and route.
local keys = Enum.AnalyticsCustomFieldKeys
local release = "p2-" .. tostring(game.PlaceVersion)
local paths = require(script.Parent.PlayerJourneys)(emit, release)
local function track(callback, ...)
	if not pcall(callback, ...) then
		health.dropped += 1
	end
end

function Analytics.Signal(player, stage)
	track(paths.Signal, player, stage)
end

function Analytics.Journey(player, series, dimension, result, value)
	track(paths.Event, player, series, dimension, result)
	emit("LogCustomEvent", player, "Journey" .. series, value or 1, {
		[keys.CustomField01.Name] = release,
		[keys.CustomField02.Name] = tostring(dimension),
		[keys.CustomField03.Name] = result,
	})
end

local function sendPair(session, cohort, stage, route, at)
	local fields = {
		[keys.CustomField01.Name] = release,
		[keys.CustomField02.Name] = stage,
		[keys.CustomField03.Name] = route,
	}
	local name = "TripV2" .. cohort
	emit("LogCustomEvent", session.player, name .. "Count", 1, fields)
	emit("LogCustomEvent", session.player, name .. "Seconds", at - session.trip.start, fields)
end

local function report(...)
	if not pcall(sendPair, ...) then
		health.dropped += 1
	end
end

function Analytics.Arrive(session)
	if session.trip then return end
	local now = os.clock()
	session.trip = {
		start = now, last = "Join", pending = {}, seen = {},
		window = now, calls = 0,
	}
	report(session, "Connection", "Join", "All", now)
	track(paths.Join, session)
end

function Analytics.Load(session, result)
	local t = session.trip
	if t.cohort then return end
	t.cohort = result
	track(paths.Load, session, result)
	t.last = "Load"
	report(session, "Connection", "Load", result, os.clock())
end

function Analytics.Exit(session, shutdown)
	local t = session.trip
	if t.closed then return end
	Analytics.Load(session, "Unresolved")
	t.closed = true
	track(paths.Exit, session, shutdown)
	if t.started and not t.intro then
		report(session, t.cohort, "Intro", "exit", os.clock())
	end
	report(session, t.cohort, if shutdown then "Shutdown" else "Exit", t.last, os.clock())
end

local handSignals = {
	HandsShown = "Shown", HandsMissingKit = "MissingKit", HandsMissingDownload = "MissingDownload",
	HandsMissingError = "MissingError", HandsMissingSlow = "MissingSlow",
}
local function visibility(session, signal, ...)
	local t = session.trip
	local now = os.clock()
	if now - t.window >= 1 then
		t.window, t.calls = now, 0
	end
	t.calls += 1
	if t.calls > 6 then
		health.throttled += 1
		return false
	end
	if t.closed or not session.state or not t.cohort or select("#", ...) ~= 0 then return false end
	if signal == "started" and not t.started and not t.intro and not session.state.starter then
		t.started = true
		t.last = "Cinematic"
	elseif signal == "Picker" and not session.state.starter and not t.picker then
		t.picker = true
		Analytics.Signal(session.player, "Picker")
	elseif type(signal) == "string" and handSignals[signal] and not t.hands then
		-- One row per session: did the first pack opening have its gloves, and if not, why.
		t.hands = true
		emit("LogCustomEvent", session.player, "PackOpeningHands", 1, {
			[keys.CustomField01.Name] = release,
			[keys.CustomField02.Name] = handSignals[signal],
		})
	elseif signal == "Control" and session.state.starter and not t.control then
		t.control = true
		t.last = "Control"
		report(session, t.cohort, "Control", "Ready", now)
	elseif (signal == "skipped" or signal == "finished" or signal == "failed" or signal == "mobileBypass")
		and not t.intro and not t.control and (not session.state.starter or t.started) then
		t.intro = true
		t.last = "Intro"
		report(session, t.cohort, "Intro", signal, now)
	else
		return false
	end
	return true
end

function Analytics.Visibility(session, ...)
	if session and not session.leaving and visibility(session, ...) then
		track(paths.Visibility, session, ...)
		return true
	end
	health.rejected += 1
	return false
end

function Analytics.Death(session)
	local t = session and session.trip
	if t and not t.closed and session.state then
		track(paths.Death, session)
	end
	if t and not t.closed and session.state and not t.death then
		t.death = true
		t.last = "Death"
		report(session, t.cohort, "Death", "First", os.clock())
	end
end

-- Live observations belong to the next checkpoint. Mutations belong only to their draft.
local function observe(t, bucket, stage, route)
	if t and not t.closed and not t.seen[stage] and not bucket[stage] then
		bucket[stage] = { at = os.clock(), route = route }
		t.last = stage
	end
end

function Analytics.Progress(session, stage, route)
	local t = session.trip
	if t then
		track(paths.Live, session, stage, route)
		observe(t, t.pending, stage, route)
	end
end

local function freeze(draft, record)
	if draft.tripV2 then
		for stage in record.samples do
			draft.tripV2[stage] = true
		end
	end
end

local function confirm(session, record, saved)
	local t = session.trip
	if not t then return end
	for stage, sample in record.samples do
		t.pending[stage] = nil
		if not t.seen[stage] then
			t.seen[stage] = true
			report(session, t.cohort, stage, sample.route, sample.at)
			local prior = session.state.tripV2
			if prior and not prior[stage] and saved.tripV2 and saved.tripV2[stage] then
				report(session, "Lifetime", stage, sample.route, sample.at)
			end
		end
	end
end

function Analytics.Unconfirmed(session)
	local t = session.trip
	local record = session.recovery and prepared[session.recovery.draft]
	local missing = table.clone(t.pending)
	if record then
		for stage in record.samples do
			missing[stage] = true
		end
	end
	for _ in missing do
		health.dropped += 1
	end
end

local function has(mask, step)
	return bit32.btest(mask, bit32.lshift(1, step - 1))
end

function Analytics.Mark(state, step, source)
	if state.onboardingMask == nil or has(state.onboardingMask, step) then
		return false
	end
	state.onboardingMask = bit32.bor(state.onboardingMask, bit32.lshift(1, step - 1))
	if step == 4 then
		state.bossEligibleSource = source
	end
	return true
end

function Analytics.Observe(session, step, source)
	if step == 5 then
		track(paths.Live, session, "Chest")
	end
	if Analytics.Mark(session, step, source) then
		session.dirtyAt = session.dirtyAt or os.clock()
	end
end

function Analytics.Depart(session)
	track(paths.Live, session, "Depart")
	if session.trip and session.trip.returned and not session.trip.seen.SecondTrip then
		Analytics.Progress(session, "SecondTrip", if session.trip.seen.Bank then "Banked" else "Empty")
		session.dirtyAt = session.dirtyAt or os.clock()
	end
	if session.state.onboardingMask and has(session.state.onboardingMask, 6) and has(session.state.onboardingMask, 8) then
		Analytics.Observe(session, 9)
	end
end

local function packCount(state)
	return state.packs.Guardian + state.packs.Yard
end

-- Freeze the settled ledger before any UI mutation or receipt. Grants made while a save yields
-- belong to the following checkpoint. Unknown save outcomes retain this same draft on retry.
function Analytics.Prepare(session, draft, profile, fieldUnits)
	local old = session.state
	if old.onboardingMask ~= nil then
		draft.onboardingMask = bit32.bor(old.onboardingMask, session.onboardingMask or 0)
		draft.bossEligibleSource = old.bossEligibleSource or session.bossEligibleSource
	end
	local scale = profile.CashUnits(1)
	local pen = (draft.settledAt - old.settledAt) * profile.Rate(old) / 1000
	prepared[draft] = {
		priorCash = CashLedger.Snapshot(draft),
		cash = draft.cashUnits / scale, power = draft.power, level = draft.playerLevel, packs = packCount(draft),
		pen = pen, fieldCash = fieldUnits / scale,
		fieldPower = session.fieldPower or 0, training = session.trainingPower or 0,
		scale = scale,
		trip = session.trip, old = old, profile = profile,
		samples = if session.trip then table.clone(session.trip.pending) else {},
	}
	freeze(draft, prepared[draft])
end

function Analytics.Action(draft, kind, sku, entitlement, action)
	local record = prepared[draft]
	record.kind, record.sku, record.action = kind, sku, action
	record.entitlement = entitlement
	local t = record.trip
	if t then
		local samples = record.samples
		local route = if kind == "Gameplay" then "Free" elseif kind == "Gift" then "Gift" else "Paid"
		if draft.power > record.power then
			observe(t, samples, "Gain", route)
		end
		if record.level < 10 and draft.playerLevel >= 10 then
			observe(t, samples, "Level10", route)
		end
		local old = record.old
		if not old.starter and draft.starter then
			observe(t, samples, "Starter", "Accepted")
		end
		if sku == "Bank" and packCount(draft) > record.packs then
			observe(t, samples, "Bank", "Return")
		end
		if packCount(draft) < record.packs then
			observe(t, samples, "Open", "Pack")
		end
		if next(draft.places) and record.profile.Rate(draft) > 0 and record.profile.Rate(old) == 0 then
			observe(t, samples, "Earning", "Pen")
		end
		local purchase = if kind == "Shop" then "Earned" else route
		if (draft.rebirths or 0) > (old.rebirths or 0) then
			observe(t, samples, "Rebirth", purchase)
		end
		if action == "BuyUpgrade" or action == "BuyStation" or action == "BuyTeamSlot" then
			local raised = (draft.stationTier or 1) > (old.stationTier or 1)
				or draft.teamCapacity > old.teamCapacity or draft.capacityRanks > old.capacityRanks
			for key, rank in draft.upgrades do
				if rank > (old.upgrades[key] or 0) then
					raised = true
				end
			end
			if raised then
				observe(t, samples, "Upgrade", purchase)
			end
		end
		freeze(draft, record)
	end
	if record.level < 10 and draft.playerLevel >= 10 then
		Analytics.Mark(draft, 4, if kind == "Gameplay" then "Free reward" else kind)
	end
end

local function economy(player, currency, delta, balance, category, sku)
	if math.abs(delta) < 0.0001 then
		return
	end
	local flow = if delta > 0 then Enum.AnalyticsEconomyFlowType.Source else Enum.AnalyticsEconomyFlowType.Sink
	emit("LogEconomyEvent", player, flow, currency, math.abs(delta), math.max(0, balance), category, sku)
end

function Analytics.Offline(player, state, profile)
	local receipt = state.offlineReceipt
	if receipt and receipt.cash > 0 then
		economy(player, "Cash", receipt.cash, state.cashUnits / profile.CashUnits(1), "TimedReward", "Offline")
	end
end

local function contiguous(mask)
	local step = 0
	while step < #stages and has(mask or 0, step + 1) do
		step += 1
	end
	return step
end

local badgeService = game:GetService("BadgeService")
local awards = setmetatable({}, { __mode = "k" })

function Analytics.BadgeGoals(saved, opened)
	local mask = saved.onboardingMask or 0
	local species = 0
	for _, found in saved.discovered or {} do
		if found then species += 1 end
		if species >= 5 then break end
	end
	return {
		[1461764570601346] = saved.starter ~= nil and saved.starter ~= false,
		[2081549921903674] = has(mask, 2),
		[2943393612711148] = has(mask, 6) or #(saved.bankOrder or {}) > 0,
		[2462746365348151] = has(mask, 7) or opened,
		[1678439905848464] = species >= 5,
	}
end

local function awardProgress(player, saved, record)
	if studio or not player or game.GameId ~= 10779405190 then return end
	local sent = awards[player] or {}
	awards[player] = sent
	local opened = record.packs and saved.packs and packCount(saved) < record.packs
		and (record.action == "OpenPack" or record.action == "OpenGuardianPack" or record.action == "OpenYardPack")
	for id, earned in Analytics.BadgeGoals(saved, opened) do
		if earned and not sent[id] then
			sent[id] = true
			task.defer(function()
				for attempt = 1, 3 do
					if player.Parent ~= game.Players then return end
					local ok, done = pcall(function()
						return badgeService:UserHasBadgeAsync(player.UserId, id)
							or badgeService:AwardBadgeAsync(player.UserId, id)
					end)
					if ok and done then return end
					if attempt < 3 then task.wait(5 * attempt) end
				end
				warn("Badge award failed after retries", id)
			end)
		end
	end
end

function Analytics.Committed(session, draft, saved)
	local record = prepared[draft]
	if not record then
		return
	end
	prepared[draft] = nil
	local player = session.player
	local old = session.state
	if saved.version <= old.version then
		return
	end
	track(paths.Saved, session, record, saved)
	local wallet = saved.evolution
	local receipt = wallet and wallet.history[#wallet.history]
	if receipt and receipt.id == saved.lastOperation then
		local balance = old.evolution.balance
		-- Report credits before a simultaneous debit so intermediate balances remain valid.
		for _, source in { "Guardian", "Region", "DailyWins", "FirstPacks", "Calendar", "Recycle", "Substitution" } do
			local delta = receipt.changes and receipt.changes[source]
			if delta then
				balance += delta
				economy(player, "EvolutionShards", delta, balance, "Gameplay", source)
			end
		end
		local total = 0
		for _, row in receipt.outcomes or {} do
			if row.level > row.from then
				total += 1
			end
			if row.spend > 0 then
				local policy = Catalog.Policies[row.species]
				Analytics.Journey(player, "Substitutions", policy.band, "Lv" .. row.level, row.spend / policy.price)
			end
		end
		if total > 0 then
			Analytics.Journey(player, "Evolved", receipt.version, "Committed", total)
		end
		Analytics.Journey(player, "ShardBalance", receipt.version, "Committed", wallet.balance)
	end
	awardProgress(player, saved, record)
	confirm(session, record, saved)
	for step = contiguous(old.onboardingMask) + 1, contiguous(saved.onboardingMask) do
		local fields = if step == 4 and saved.bossEligibleSource
			then { [Enum.AnalyticsCustomFieldKeys.CustomField01.Name] = saved.bossEligibleSource } else nil
		emit("LogOnboardingFunnelStepEvent", player, step, stages[step], fields)
	end
	if saved.onboardingMask then
		session.onboardingMask = bit32.bor(session.onboardingMask or 0, saved.onboardingMask)
		session.bossEligibleSource = saved.bossEligibleSource or session.bossEligibleSource
	end
	session.fieldPower = math.max(0, (session.fieldPower or 0) - record.fieldPower)
	session.trainingPower = math.max(0, (session.trainingPower or 0) - record.training)
	economy(player, "Cash", record.pen, record.cash - record.fieldCash, "TimedReward", "Pen")
	economy(player, "Cash", record.fieldCash, record.cash, "Gameplay", "Field")
	economy(player, "Power", record.fieldPower, record.power - record.training, "Gameplay", "Field")
	economy(player, "Power", record.training, record.power, "Gameplay", "Training")
	if record.kind then
		local cash = saved.cashUnits / record.scale
		local packs = packCount(saved)
		economy(player, "Cash", CashLedger.Change(saved, record.priorCash), cash, record.kind, record.sku)
		economy(player, "Power", saved.power - record.power, saved.power, record.kind, record.sku)
		economy(player, "Packs", packs - record.packs, packs, record.kind, record.sku)
		if record.entitlement then
			emit("LogCustomEvent", player, "EntitlementGranted", 1, {
				[Enum.AnalyticsCustomFieldKeys.CustomField01.Name] = record.kind,
				[Enum.AnalyticsCustomFieldKeys.CustomField02.Name] = record.sku,
			})
		end
	end
end

return Analytics
