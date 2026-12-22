--!strict
-- One delivery per successful return to campus, not per chest roll.
-- Apply only to the bank's private draft. A failed save discards everything.
local Shared = game:GetService("ReplicatedStorage").Shared
local Catalog = require(Shared.Pets.PackCatalog)
local Roster = require(Shared.Enemies.Roster)
local random = Random.new()
local Christmas = {}
local DAY = 86400000
local GOAL = 3
-- 8 PM Dec 16 to 7 PM Dec 27, 2026 Eastern. Exclusive end.
local START = DateTime.fromUniversalTime(2026, 12, 17, 1).UnixTimestampMillis
local FINISH = DateTime.fromUniversalTime(2026, 12, 28, 0).UnixTimestampMillis

function Christmas.active(at: number): boolean
	return at >= START and at < FINISH
end

-- Keep long-running servers in sync, including players already in the hub.
function Christmas.start()
	local now = workspace:GetServerTimeNow() * 1000
	workspace:SetAttribute("ChristmasActive", Christmas.active(now))
	if now < FINISH then
		local boundary = if now < START then START else FINISH
		task.delay(math.max(0.05, (boundary - now) / 1000), Christmas.start)
	end
end

-- Owner, Dec 16: scale the tree gift to the player's zone. At the bank
-- the player is in the hub, so use the server's pack origins. For mixed
-- deliveries use the furthest qualifying zone on the trip that lights the star.
local function deliveryChest(wrappers)
	local best
	for _, w in wrappers do
		if not (w.revealed and w.earned and w.rewardId and w.guardianId and w.zone) then
			continue
		end
		local zone = Roster.ZoneByKey[w.zone]
		local chest = zone and Catalog.Chests[zone.index]
		if chest and chest.guardianId == w.guardianId and (not best or chest.zone > best.zone) then
			best = chest
		end
	end
	return best
end

function Christmas.deposit(draft, wrappers, at: number, version)
	if not Christmas.active(at) then
		return
	end
	local chest = deliveryChest(wrappers)
	if not chest then
		return
	end
	local day = math.floor(at / DAY)
	local n = if draft.treeDay == day then draft.treeLights or 0 else 0
	if n >= GOAL or (draft.treeDay and draft.treeDay > day) then
		return
	end
	draft.treeDay, draft.treeLights, draft.treeGift = day, n + 1, nil
	if n + 1 == GOAL then
		-- One ordinary chest roll. No first-clear guarantees or extra boss credit.
		local tier = Catalog.RollTier(chest.wrapperPercent, random)
		draft.treeGift = tier
		table.insert(draft.packLots, {
			id = "winter26:" .. day,
			tier = tier,
			catalogVersion = version,
			at = at,
		})
		draft.packs.Guardian += 1
	end
end
function Christmas.publish(player: Player, state)
	if not state then
		return
	end
	-- Keep the receipt after opening the gift, including across reconnects.
	player:SetAttribute("ChristmasGift", state.treeGift)
	player:SetAttribute("ChristmasDelivery", (state.treeDay or 0) * 10 + (state.treeLights or 0))
end
return Christmas
