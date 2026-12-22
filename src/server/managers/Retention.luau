-- Owner: first-session-retention-plan.md. Live flags are folded into the same
-- drafts as encounter progress. Do not advance from an unconfirmed UI press.
local Shared = game:GetService("ReplicatedStorage").Shared
local Tutorial = require(Shared.Tutorial)
local Progression = require(Shared.Progression)
local Team = require(Shared.Pets.Team)
local Starters = require(Shared.Pets.Starters)
local Analytics = require(script.Parent.ProgressionAnalytics)
local Profile = require(script.Parent.PetRoleProfile)
local Retention = {}

function Retention.HasPack(state)
	for _, lot in state.packLots do
		if lot.tutorialEpic and not state.guaranteedEpic then return true end
	end
	return false
end

function Retention.Load(session, state)
	-- Some pre-picker owners only recorded a roster and loadout. Use an
	-- existing identity as their marker. Never mint, equip or reset a pet.
	if not state.starter and next(state.owned) then
		local promised = (state.tutorialPacks and state.tutorialPacks.starter) or state.keepStarter
		local candidate = promised or state.primaryId or state.lastKitId
		if candidate and state.owned[candidate] then
			state.starter = candidate
		else
			for _, id in Starters.CombatOrder do
				if state.owned[id] then
					state.starter = id
					break
				end
			end
		end
		if state.starter then
			session.dirtyAt = os.clock()
			if not promised then
				state.tutorialVersion, state.tutorial = Tutorial.Version, Tutorial.Complete
			end
		end
	end
	session.tutorialStep = Tutorial.Resume(state)
	session.scouts = state.scouts or 0
	session.tipSeen = table.clone(state.tipSeen or {})
	session.pendingTips = {}
	session.purchased = table.clone(state.statPurchased or {})
	for _, row in Progression.Upgrades do
		if Progression.Rank(state, row.key) > (if row.freeFirst then 1 else 0) then
			session.purchased[row.key] = true
		end
	end
	if state.tutorialVersion ~= Tutorial.Version then
		session.dirtyAt = os.clock()
	end
	session.player:SetAttribute("RelayScouts", session.scouts)
end

function Retention.Merge(session, draft)
	draft.scouts = session.scouts or 0
	draft.tipSeen = table.clone(session.tipSeen or {})
	draft.statPurchased = table.clone(session.purchased or {})
	if session.regentGrant then draft.regentGrant = session.regentGrant end
	if session.yardReward then draft.yardReward = true end
end

function Retention.Purchases(draft)
	for _, row in Progression.Upgrades do
		if Progression.Rank(draft, row.key) > (if row.freeFirst then 1 else 0) then
			draft.statPurchased[row.key] = true
		end
	end
end

function Retention.Saved(session, saved)
	for key in saved.statPurchased or {} do
		if not session.purchased[key] then
			session.purchased[key] = true
			Analytics.Signal(session.player, "Bought_" .. key)
		end
	end
end

function Retention.CanAssign(state)
	for id in state.owned do
		if Starters.ById[id] and Profile.TeamSlot(state, id) == 0 then return true end
	end
	return false
end

function Retention.Notice(player, text, code)
	require(script.Parent.FeedbackReceipts).Emit(player, "Notice", nil, {
		tone = "milestone", text = text, code = code,
	})
end

function Retention.Unlock(session, id)
	for slot, gate in Team.Gates do
		if gate.id == id and slot > session.state.teamCapacity and slot > 2 then
			local price = Team.SlotPrices[slot]
			if price then
				local cash = tostring(price):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
				Retention.Notice(session.player, "Third pet slot available · $" .. cash .. " in Upgrades", "TeamEligible")
			end
		end
	end
end

-- All trigger state is session-local. Only acknowledged impressions and purchase
-- history are permanent. No event is collected while the last lesson is open.
local function eligible(session, key, affordable)
	local rank = Progression.Rank(session.state, key)
	local price = Progression.UpgradePrice(key, rank)
	return price and price > 0 and not session.tipSeen[key] and not session.purchased[key]
		and (not affordable or (session.player:GetAttribute("BatCash") or 0) >= price)
end

function Retention.Trigger(session, key)
	if not session or not session.armed or session.tipSpent then return end
	if not eligible(session, key, key == "cash") then return end
	session.pendingTips[key] = os.clock()
	Analytics.Signal(session.player, "Trigger_" .. key)
end

function Retention.Depart(session)
	table.clear(session.pendingTips)
	session.retry = nil
	session.player:SetAttribute("UpgradeSuggestion", nil)
end

function Retention.Combat(session, move, reason)
	if not session then return end
	if not reason then
		Analytics.Signal(session.player, "Attack")
		if session.state.primaryId and next(session.state.supportSlots) and session.inField then
			Analytics.Signal(session.player, "DuoCombat")
		end
	end
	if not session.armed or not session.inField or session.tipSpent then return end
	local now = os.clock()
	if not reason or reason == "cooldown" then
		if not session.lastCombat or now - session.lastCombat > 10 then session.retry = nil end
		session.lastCombat = now
		if reason == "cooldown" and move.slot > 1 then
			session.retry = session.retry or {}
			if session.retry[move.id] then Retention.Trigger(session, "cooldown") end
			session.retry[move.id] = true
		end
	end
end

function Retention.Suggest(session)
	local latest, candidate = -1, nil
	if session.armed and not session.tipSpent and session.hub and not session.packOffer then
		for key, at in session.pendingTips do
			if at > latest and eligible(session, key, true) and (key ~= "carry" or session.bankedAt and session.bankedAt >= at) then
				latest, candidate = at, key
			end
		end
	end
	if session.player:GetAttribute("UpgradeSuggestion") ~= candidate then
		session.player:SetAttribute("UpgradeSuggestion", candidate)
	end
end

function Retention.Signal(session, name, key)
	if not session or not session.state or session.leaving then return end
	local state, player = session.state, session.player
	if name == "DailyPanel" and session.tutorialStep == Tutorial.Index.Daily then
		Analytics.Signal(player, "DailyPanel")
	elseif name == "Arm" and not session.armed and Tutorial.Done(state.tutorial or 0)
		and state.tutorialVersion == Tutorial.Version and Tutorial.Done(session.tutorialStep) then
		session.armed = os.clock()
		player:SetAttribute("TipsReady", true)
	elseif name == "PenClosed" and session.armed and session.penOpened and session.hub and Profile.Rate(state) > 0 then
		session.penOpened = nil
		Retention.Trigger(session, "cash")
	elseif name == "Displayed" and session.armed and not session.tipSpent and session.hub and session.pendingTips[key]
		and player:GetAttribute("UpgradeSuggestion") == key and eligible(session, key, true) then
		session.tipSeen[key], session.tipSpent = true, key
		session.dirtyAt = os.clock()
		table.clear(session.pendingTips)
		Analytics.Signal(player, "Display_" .. key)
	elseif name == "Viewed" and session.tipSpent and session.tipSpent == key then
		Analytics.Signal(player, "View_" .. key)
	end
end

return Retention
