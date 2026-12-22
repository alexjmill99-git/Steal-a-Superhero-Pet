-- Team cast lane: one per player. A team pet's special (slots 2-5: E, F, R, Q) starts only when the
-- owner's lane is free, so a team reads as a string of attacks and not five casts at once.
-- Plan: reference-analysis/build/production/pet-team-hud-plan.md, section 4.
--
-- A cast holds the lane until its first contact plus Gap. A cast never waits longer than MaxWait, and
-- the caller credits the wait back to that move's cooldown, so casts per minute do not drop.
-- Basics (slot 1) skip the lane; they are only kept off the same server tick as another pet's basic.
-- Workspace attribute TeamCastLane = false turns the lane off (before/after recordings).
local Workspace = game:GetService("Workspace")

local Lane = {}

Lane.Tuning = {
	Gap = 0.45, -- after a special's first contact, before the next special may start (owner 10 Dec: was 0.2, less clutter)
	QGap = 1.2, -- after a Q's first contact, before the next Q (matches CastDirector Q_STAGGER)
	MaxHold = 1.2, -- a long travel or caster move never holds the lane longer than this
	MaxWait = 2.0, -- a waiting cast fires anyway after this long (raised with Gap so the wider spacing holds)
	PlayerHold = 0.2, -- the owner's manual cast keeps pet specials back this long so its hit reads first
	BasicGap = 0.04, -- two pets' basics never start on the same 0.05 s tick
	Stale = 0.9, -- a waiter not re-requested within this time has given up (it casts basics while it waits)
	Fresh = 0.12, -- only a waiter that asked this recently can hold the lane's turn against another pet
}

local function laneOf(state)
	local lane = state.teamLane
	if not lane then
		lane = { freeAt = 0, qFreeAt = 0, basicAt = 0, waiting = {}, next = nil }
		state.teamLane = lane
	end
	return lane
end

function Lane.Enabled()
	return Workspace:GetAttribute("TeamCastLane") ~= false
end

-- The waiter whose turn it is. `fresh` limits the choice to pets asking right now: a waiter that is
-- busy with a basic must not hold the free lane against a pet that is ready.
local function first(lane, now, fresh)
	local best, bestKey
	for key, waiter in lane.waiting do
		if now - waiter.seen > Lane.Tuning.Stale then
			lane.waiting[key] = nil
		elseif fresh and now - waiter.seen > Lane.Tuning.Fresh then
			continue
		elseif not best
			or (waiter.q and not best.q)
			or (waiter.q == best.q and (waiter.since < best.since or (waiter.since == best.since and key < bestKey)))
		then
			best, bestKey = waiter, key
		end
	end
	return best
end

local function publish(player, lane, now)
	-- The species whose special is next: the HUD strip shows a pip on it.
	local best = first(lane, now, false)
	local id = if best then best.pet else nil
	if lane.next ~= id then
		lane.next = id
		player:SetAttribute("TeamLaneNext", id)
	end
	return best
end

-- May this pet start the move in `slot` (1-5) now? Call for the move the advisor actually chose.
function Lane.Allow(player, state, petId, slot, now)
	if not Lane.Enabled() then
		return true
	end
	local lane = laneOf(state)
	local tuning = Lane.Tuning
	if slot == 1 then
		return now - lane.basicAt >= tuning.BasicGap
	end
	local key = petId .. ":" .. slot
	local waiter = lane.waiting[key]
	if not waiter then
		waiter = { pet = petId, since = now, q = slot == 5 }
		lane.waiting[key] = waiter
	end
	waiter.seen = now
	publish(player, lane, now)
	if now - waiter.since >= tuning.MaxWait then
		return true
	end
	if now < lane.freeAt or (waiter.q and now < lane.qFreeAt) then
		return false
	end
	return first(lane, now, true) == waiter
end

-- The accepted cast takes the lane. Returns the seconds it waited, for the caller to credit back to
-- the move's cooldown.
function Lane.Commit(player, state, petId, slot, now, contactAt)
	if not Lane.Enabled() then
		return 0
	end
	local lane = laneOf(state)
	local tuning = Lane.Tuning
	if slot == 1 then
		lane.basicAt = now
		return 0
	end
	local key = petId .. ":" .. slot
	local waiter = lane.waiting[key]
	lane.waiting[key] = nil
	local contact = math.min(math.max(contactAt or now, now), now + tuning.MaxHold)
	lane.freeAt = math.max(lane.freeAt, contact + tuning.Gap)
	if slot == 5 then
		lane.qFreeAt = math.max(lane.qFreeAt, contact + tuning.QGap)
	end
	publish(player, lane, now)
	return if waiter then math.min(now - waiter.since, tuning.MaxWait) else 0
end

-- The owner's own cast: pets hold their specials briefly. The owner's input itself never waits.
function Lane.PlayerCast(state, now)
	if Lane.Enabled() then
		local lane = laneOf(state)
		lane.freeAt = math.max(lane.freeAt, now + Lane.Tuning.PlayerHold)
	end
end

return Lane
