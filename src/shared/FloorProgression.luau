--!strict
-- P03. The profile's W1 clear timestamps are the checkpoint. Never write a
-- second cursor on entry, loss, banking, rebirth or an earlier-zone replay.
local storage = game:GetService("ReplicatedStorage")
local roster = require(script.Parent:WaitForChild("Enemies"):WaitForChild("Roster"))
local chests = require(storage:WaitForChild("WorldOneBalance")).bossChests

-- Owner: P01 route and P02 release. A later room pair opens only after its
-- production review. A room in WorldReview or a blockout is not a destination.
local completedZones = 10
-- Derived from the zone title colours in Client.feedback.Toasts, in tower order.
local palette = {
	{ "CalibrationYard", "F6E7C7" },
	{ "RelayGrove", "55D578" },
	{ "SunwellBasin", "F5AB37" },
	{ "RimeArray", "B6E7E4" },
	{ "CinderWorks", "EA596F" },
	{ "ReclaimYard", "D98A66" },
	{ "ConductorTerrace", "A470ED" },
	{ "BulwarkSpan", "31CBCA" },
	{ "MeridianReach", "50AEEC" },
	{ "SealSpire", "90F1CF" },
}

local zones = {}
for index, entry in palette do
	local key = entry[1]
	local def = roster.ZoneByKey[key]
	local pack = chests[index]
	assert(def.index == index and pack.zone == index and def.guardianId == pack.guardianId, key)
	assert(def.requires == (if index == 1 then nil else roster.Zones[index - 1].guardianId), key)
	-- Yard uses the two existing Tower.Interiors children. Reserve unique
	-- names for every later pair so no closed floor aliases the Yard.
	local prefix = if index == 1 then "" else key
	zones[index] = table.freeze({
		index = index,
		key = key,
		title = def.title,
		ready = index <= completedZones,
		mobFloor = 2 * index - 1,
		bossFloor = 2 * index,
		mobRoom = prefix .. "Mob",
		courtRoom = prefix .. "Court",
		field = def.field,
		guardian = def.guardian.template,
		guardianId = def.guardianId,
		requires = def.requires,
		cooldown = def.guardian.respawn,
		-- Existing chest metadata only. EncounterRewards owns grants and odds.
		packs = pack,
		music = "MusicZone" .. index,
		ambience = "AmbienceBedZone" .. index,
		lighting = if index <= completedZones
			then (if index == 1 then "YardRoomLight" else key .. "RoomLight")
			else "ExpeditionColor",
		color = Color3.fromHex(entry[2]),
	})
end

local FloorProgression = { Zones = table.freeze(zones) }
type Clears = { [string]: number | boolean }

function FloorProgression.Zone(floor: number)
	if type(floor) ~= "number" or floor % 1 ~= 0 or floor < 1 or floor > #zones * 2 then
		return nil
	end
	return zones[math.ceil(floor / 2)]
end

-- A legacy gap keeps the later credit and its slot progress, without
-- granting a skip over the missing predecessor.
function FloorProgression.Count(clears: Clears): number
	local count = 0
	for _, zone in zones do
		if clears[zone.guardianId] then
			count += 1
		end
	end
	return count
end

function FloorProgression.Checkpoint(clears: Clears): number
	for _, zone in zones do
		if not clears[zone.guardianId] then
			return zone.mobFloor
		end
	end
	return zones[#zones].mobFloor
end

local function destination(floor: number, clears: Clears): (number?, string?)
	local zone = FloorProgression.Zone(floor)
	if not zone then
		return nil, "InvalidFloor"
	end
	if zone.mobFloor > FloorProgression.Checkpoint(clears) then
		return nil, "MissingClear"
	end
	if not zone.ready then
		return nil, "Unfinished"
	end
	return floor, nil
end

function FloorProgression.CanEnter(floor: number, clears: Clears): boolean
	return destination(floor, clears) ~= nil
end

-- The replicated checkpoint is the first uncleared zone's mob floor.
-- A replay cooldown restricts theft only. Never count a later legacy clear
-- across a gap, or offer an upward exit from the summit.
function FloorProgression.CanAdvance(floor: number, checkpoint: number?): boolean
	local nextZone = FloorProgression.Zone(floor + 1)
	return floor > 0 and floor % 2 == 0 and checkpoint ~= nil and checkpoint > floor
		and nextZone ~= nil and nextZone.ready
end

-- Use the same advice for the onboarding panel and the returning player's goal.
function FloorProgression.Hint(floor: number, stage: string?)
	if floor % 2 == 1 then
		return "Go to Floor " .. (floor + 1), "Farming here is optional"
	elseif stage == "FirstWin" then
		return "Take the Home portal", "Bank your first haul"
	elseif stage == "Victory" then
		return if floor == 20 then "Tower complete! 10/10" else "Guardian defeated!", "Home banks your packs"
	elseif stage == "Fighting" or stage == "Waking" then
		return "Defeat the guardian", "Exits locked during combat"
	end
	return "Floor " .. floor .. " · Guardian", "Steal the pack or head Home"
end

-- Resolve an action from the server's current floor and personal encounter.
-- The caller checks the live socket, character and bank before moving.
function FloorProgression.Route(floor: number, action: string, clears: Clears, stage: string?): (number?, string?)
	if stage == "Fighting" or stage == "Waking" then
		return nil, "Fighting"
	end
	if floor == 0 then
		if stage == nil or stage == "Sleep" then
			if action == "Start" then
				return destination(1, clears)
			elseif action == "Continue" then
				return destination(FloorProgression.Checkpoint(clears), clears)
			end
		end
		return nil, "InvalidAction"
	end

	local source, reason = destination(floor, clears)
	if not source then
		return nil, reason
	end
	local zone = zones[math.ceil(source / 2)]
	local idle = stage == nil or stage == "Sleep"
	if idle or (source == zone.bossFloor and (stage == "FirstWin" or stage == "Victory")) then
		if action == "Home" then
			return 0, nil
		elseif source == zone.mobFloor and action == "Guardian" then
			return destination(zone.bossFloor, clears)
		elseif action == "Previous" and source > 1 then
			return destination(source - 1, clears)
		elseif source == zone.bossFloor and action == "Continue" and zone.index < #zones then
			-- destination checks the saved clear chain again at transfer time.
			return destination(zone.bossFloor + 1, clears)
		end
	end
	return nil, "InvalidAction"
end

return table.freeze(FloorProgression)
