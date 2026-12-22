local CashLedger = require(script.Parent.CashLedger)
-- Server-only. Session and attempt keys stay local. Never forward these to AnalyticsService.
local Analytics = require(script.Parent.ProgressionAnalytics)
local Shared = game:GetService("ReplicatedStorage").Shared
local Roster = require(Shared.Enemies.Roster)
local Progression = require(Shared.Progression)
local Team = require(Shared.Pets.Team)
local Journey = {}
local visits = setmetatable({}, { __mode = "k" })
local drafts = setmetatable({}, { __mode = "k" })
local ledger = Instance.new("BindableEvent")
Journey.Observed = ledger.Event

local function sample(player, series, zone, result, units, attempt)
	if units and units <= 0 then
		return
	end
	ledger:Fire(player, series, zone, result, units or 1, os.time(), attempt)
	Analytics.Journey(player, series, zone, result, units)
end

local function state(player)
	local row = visits[player]
	if not row then
		row = { sequence = 0 }
		visits[player] = row
	end
	return row
end

-- Each guardian participant starts with a confirmed hit. End the interval when
-- the slot, level or KO state changes. Union simultaneous slots once per threshold.
local function advance(player, fight)
	local now = os.clock()
	local dt = now - fight.sampled
	fight.sampled = now
	local highest = 0
	for id, member in fight.active do
		local bucket = fight.buckets[member.key]
		bucket.seconds += dt
		highest = math.max(highest, member.level)
		if player:GetAttribute("PetDown" .. id) or player:GetAttribute("PetTeamSlot" .. id) ~= member.slot
			or player:GetAttribute("PetLevel" .. id) ~= member.level then
			fight.active[id] = nil
		end
	end
	for _, level in { 2, 3, 5 } do
		if highest >= level then
			fight.union[level] = (fight.union[level] or 0) + dt
		end
	end
end

function Journey.TeamChanged(player)
	local row = visits[player]
	if row and row.fight then
		advance(player, row.fight)
	end
end

function Journey.Hit(enemy, player, info, damage)
	local row = visits[player]
	local fight = row and row.fight
	if not enemy.guardian or not fight or not info or not info.kit or not info.level then return end
	local id = info.kit
	local slot = player:GetAttribute("PetTeamSlot" .. id)
	if not slot or slot < 1 or player:GetAttribute("PetDown" .. id)
		or player:GetAttribute("PetLevel" .. id) ~= info.level then return end
	local key = "Slot" .. slot .. "Lv" .. info.level
	local bucket = fight.buckets[key] or { seconds = 0, damage = 0 }
	fight.buckets[key] = bucket
	bucket.damage += damage
	if not fight.active[id] then
		advance(player, fight)
		fight.active[id] = { key = key, slot = slot, level = info.level }
	end
end

local function finish(player, row, result)
	local fight = row.fight
	if fight then
		advance(player, fight)
		row.fight = nil
		for level, seconds in fight.union do
			sample(player, "EvolvedSeconds", fight.zone, "Lv" .. level, seconds)
		end
		for key, bucket in fight.buckets do
			sample(player, "SlotSeconds", fight.zone, key, bucket.seconds)
			sample(player, "SlotDamage", fight.zone, key, bucket.damage)
		end
		sample(player, "Fight", fight.zone, result, 1, fight)
		Analytics.Journey(player, "FightSeconds", fight.zone, result, os.clock() - fight.start)
	end
end

function Journey.Visit(player, zone, reason)
	local row = state(player)
	if row.zone == zone and not reason then
		return
	end
	if row.fight and (reason or row.fight.zone ~= zone) then
		finish(player, row, reason or "Retreat")
	end
	if row.zone then
		sample(player, "Visit", row.zone, if row.engaged then "Exit" else "BeforeFight")
	end
	row.zone = zone
	row.engaged = row.fight ~= nil
	if zone then
		sample(player, "Visit", zone, "Enter")
	end
end

function Journey.Gate(player, denied, reason)
	local row = state(player)
	if denied and row.blocked ~= denied then
		sample(player, "Gate", denied, reason)
	end
	row.blocked = denied
end

function Journey.Engage(enemy, player)
	if not enemy.guardian or typeof(player) ~= "Instance" or not player:IsA("Player") then
		return
	end
	local row = state(player)
	local zone = enemy.zone.def.index
	if row.fight then
		if row.fight.zone == zone and row.fight.generation == enemy.generation then
			return
		end
		finish(player, row, if row.fight.zone == zone then "Reset" else "Retreat")
	end
	row.sequence += 1
	local now = os.clock()
	row.fight = {
		zone = zone, generation = enemy.generation, sequence = row.sequence, start = now,
		sampled = now, active = {}, buckets = {}, union = {},
	}
	row.engaged = true
	sample(player, "Fight", zone, "Start", 1, row.fight)
end

function Journey.ActiveFight(player)
	return state(player).fight
end

function Journey.Position(player, zone, inCourt)
	local row = visits[player]
	if row and row.fight and row.fight.zone == zone and not inCourt then
		finish(player, row, "Retreat")
	end
end

function Journey.EndEncounter(enemy, credited)
	if not enemy.guardian then
		return
	end
	local zone = enemy.zone.def.index
	local witness = nil
	for player, row in visits do
		local fight = row.fight
		if fight and fight.zone == zone and fight.generation == enemy.generation then
			witness = witness or player
			if credited and not credited[player] then
				sample(player, "Reward", zone, "Ineligible")
			end
			finish(player, row, if credited then "Win" else "Reset")
		end
	end
	if credited then
		for player in credited do
			witness = witness or player
			sample(player, "Reward", zone, "Eligible")
		end
		if witness then
			sample(witness, "Reward", zone, "Victory")
		end
	end
end

function Journey.Reward(player, zone, result)
	sample(player, "Reward", zone, result)
end

function Journey.Units(player, wrappers, revealed, result)
	local totals = {}
	for _, item in wrappers do
		if item.revealed == revealed then
			local def = Roster.ZoneByKey[item.zone]
			local zone = if def then def.index else 0
			totals[zone] = (totals[zone] or 0) + 1
		end
	end
	for zone, count in totals do
		sample(player, "Units", zone, result, count)
	end
end

function Journey.Grant(player, zone, first, due, reserved)
	sample(player, "Reward", zone, if first then "First" else "Repeat")
	sample(player, "Units", zone, "Entitled", due)
	sample(player, "Units", zone, "Reserved", reserved)
	sample(player, "Units", zone, "Overflow", due - reserved)
end

function Journey.Death(player, count)
	sample(
		player,
		"Death",
		state(player).zone or 0,
		if count >= 2 then "Multiple" elseif count == 1 then "One" else "Empty"
	)
	Journey.Visit(player, nil, "Death")
end

-- Attach observations to the exact draft retained by commit recovery, never to profile data.
function Journey.Custody(draft, wrappers, result)
	drafts[draft] = { wrappers = wrappers, result = result }
end

function Journey.Quote(session, draft, command)
	local action = command.action
	local family, rank, quote
	if action == "BuyStation" then
		family, rank = "Lift", draft.stationTier or 1
		if rank < Progression.Station.MaxTier then
			quote = Progression.StationPrice(rank)
		end
	elseif action == "BuyUpgrade" and type(command.item) == "string" and Progression.UpgradeByKey[command.item] then
		family = command.item
		rank = Progression.Rank(draft, family)
		quote = Progression.UpgradePrice(family, rank)
	elseif action == "Rebirth" then
		family, rank = "Rebirth", draft.rebirths or 0
	elseif action == "BuyTeamSlot" then
		family, rank = "Team", draft.teamCapacity
		quote = Team.cashOffer(rank, draft.clears)
	else
		return
	end
	local stale = if family == "Team" then command.slot ~= rank + 1 else command.rank ~= rank
	local capped = if family == "Team" then rank >= Team.MaxSlots else family ~= "Rebirth" and not quote
	drafts[draft] = {
		key = family .. "/" .. tostring(math.min(rank, 1000)),
		quote = quote,
		cash = CashLedger.Snapshot(draft),
		seconds = os.clock() - session.trip.start,
		denial = if family == "Team" and capped
			then "Cap"
			elseif stale then "Stale"
			elseif capped then "Cap"
			else "Blocked",
	}
end

function Journey.Decision(draft, ok, message)
	local row = drafts[draft]
	if not row then
		return
	end
	row.result = if ok
		then "Success"
		elseif message:find("Need $", 1, true) or message:find("more Cash", 1, true) then "Insufficient"
		else row.denial
	row.charged = -CashLedger.Change(draft, row.cash)
end

function Journey.Commit(session, draft, saved)
	local player = session.player
	if saved then
		for _, def in Roster.Zones do
			local id = def.guardianId
			if session.pendingClears[id] and saved.clears[id] and not session.state.clears[id] then
				sample(player, "Reward", def.index, "ClearSaved")
			end
		end
	end
	local row = drafts[draft]
	if not row then
		return
	end
	if not saved and row.failed then
		return
	end
	row.failed = not saved
	if saved then
		drafts[draft] = nil
	end
	if row.wrappers then
		if saved then
			Journey.Units(player, row.wrappers, true, row.result)
		end
		return
	end
	local result = if saved then row.result else "SaveFailed"
	sample(player, "Upgrade", row.key, result)
	Analytics.Journey(player, "UpgradeSeconds", row.key, result, row.seconds)
	if row.quote then
		Analytics.Journey(player, "Quote", row.key, result, row.quote)
		if result == "Success" then
			Analytics.Journey(player, "Charged", row.key, result, row.charged)
		end
	end
end

return Journey
