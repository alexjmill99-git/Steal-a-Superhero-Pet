-- Private Studio Play server only. All ten production zones are enabled.
local run = game:GetService("RunService")
assert(run:IsStudio() and run:IsRunning() and run:IsServer(), "Use private Studio Play server")
local storage = game:GetService("ReplicatedStorage")
local shared = storage.Shared
local live = require(shared.FloorProgression)
local sounds = require(shared.SoundAssets)
local roster = require(shared.Enemies.Roster)
local result = { pairs = {}, saves = {}, combinations = 0 }

-- Independent P00 order. Keep historical W1 ids even when the template or
-- displayed guardian name differs from them.
local ids = {
	"W1.Custodian",
	"W1.Marshal",
	"W1.Regent",
	"W1.Astronomer",
	"W1.Infernus",
	"W1.Vespertilio",
	"W1.Aureus",
	"W1.Formidulosus",
	"W1.Astra",
	"W1.Empyreus",
}
local names = {}
local all = {}
for index, id in ids do
	local z = live.Zones[index]
	assert(live.Zone(index * 2 - 1) == z and live.Zone(index * 2) == z, "Floor pairing" .. " " .. id)
	assert(z.mobFloor == index * 2 - 1 and z.bossFloor == index * 2, "Floor indexes" .. " " .. id)
	assert(
		z.guardianId == id and z.requires == ids[index - 1] and z.guardian == roster.Zones[index].guardian.template,
		"Guardian order" .. " " .. id
	)
	assert(
		z.packs.guardianId == id and z.packs.region == z.title and z.packs.wrapperPercent,
		"Chest mapping" .. " " .. id
	)
	assert(z.ready, "Incorrect readiness" .. " " .. id)
	assert(
		sounds[z.music] and sounds[z.ambience] and z.lighting and typeof(z.color) == "Color3",
		"Missing presentation" .. " " .. id
	)
	for _, room in { z.mobRoom, z.courtRoom } do
		assert(not names[room], "Duplicate room " .. room)
		names[room] = true
		if z.ready then
			local floor = workspace.Tower.Interiors[room].Floor
			assert(
				floor.Arrival:IsA("Attachment") and floor.Home:IsA("Attachment"),
				"Missing portal anchors" .. " " .. room
			)
		end
	end
	table.insert(result.pairs, {
		key = z.key,
		floors = { z.mobFloor, z.bossFloor },
		rooms = { z.mobRoom, z.courtRoom },
		guardian = z.guardian,
		id = id,
		packs = z.packs.wrapperPercent,
		music = z.music,
		ambience = z.ambience,
		lighting = z.lighting,
		ready = z.ready,
	})
	all[id] = index
end
for _, floor in { -1, 0, 1.5, 21, math.huge, 0 / 0, "3" } do
	assert(not live.Zone(floor) and not live.CanEnter(floor, all), "Malformed floor accepted")
end

-- Every possible subset of the ten historical clear ids, including gaps.
for mask = 0, 2 ^ #ids - 1 do
	local clears = { unrelated = true }
	local frontier, count = 1, 0
	for i, id in ids do
		if bit32.btest(mask, bit32.lshift(1, i - 1)) then
			clears[id] = i
			count += 1
			if i == frontier and i < #ids then
				frontier += 1
			end
		end
	end
	table.freeze(clears)
	local expected = 2 * frontier - 1
	assert(
		live.Count(clears) == count and live.Checkpoint(clears) == expected,
		"Incorrect clear summary" .. " mask " .. mask
	)
	assert(live.Route(0, "Start", clears) == 1, "Start denied" .. " mask " .. mask)
	assert(live.Route(0, "Continue", clears) == expected, "Incorrect Continue" .. " mask " .. mask)
	for f = 1, 20 do
		assert(live.CanEnter(f, clears) == (f <= expected + 1), "Missing predecessor check" .. " mask " .. mask)
		if f % 2 == 0 then
			local up = if f < expected then f + 1 else nil
			local down = if f <= expected + 1 then f - 1 else nil
			assert(live.CanAdvance(f, expected) == (up ~= nil), "Wrong shutter")
			for _, stage in { "Sleep", "FirstWin", "Victory" } do
				assert(live.Route(f, "Continue", clears, stage) == up, stage .. " up")
				assert(live.Route(f, "Previous", clears, stage) == down, stage .. " down")
			end
		else
			-- Mob floors lead one floor down too. Floor 1 keeps only Home.
			local down = if f > 1 and f <= expected + 1 then f - 1 else nil
			for _, stage in { "None", "Sleep" } do
				local at = if stage == "None" then nil else stage
				assert(live.Route(f, "Previous", clears, at) == down, "Mob floor down " .. f .. " mask " .. mask)
			end
		end
	end
	result.combinations += 1
end

local route = live.Route
assert(live.Route(0, "Continue", {}) == 1, "Fresh Continue")
assert(live.Route(1, "Guardian", {}) == 2, "Zero kill passage")
assert(live.Route(1, "Home", {}) == 0 and live.Route(2, "Home", {}, "Sleep") == 0, "Pre-theft Home")
assert(route(2, "Previous", {}, "Sleep") == 1, "Pre-theft Previous")
assert(not route(2, "Continue", {}, "Sleep"), "Uncleared Continue")
assert(route(2, "Continue", all, "Sleep") == 3, "Previously cleared Continue")
assert(not route(2, "Continue", {}, "Victory"), "Victory without credit")
assert(not route(3, "Guardian", {}), "Unreachable origin")
assert(not route(1, "Continue", all), "Guardian skipped")
assert(not route(2, "Start", all, "Victory"), "Mid-run restart")
assert(not route(2, "Home", all, "Unknown"), "Unknown encounter")
for _, action in { "Start", "Continue", "Guardian", "Previous", "Home" } do
	assert(not route(2, action, all, "Fighting"), "Fight lock" .. " " .. action)
	assert(not route(2, action, all, "Waking"), "Wake lock " .. action)
	assert(not route(3, action, all, "Fighting"), "Mob floor fight lock " .. action)
	assert(not route(3, action, all, "Waking"), "Mob floor wake lock " .. action)
end
for _, z in live.Zones do
	assert(route(z.mobFloor, "Guardian", all) == z.bossFloor, "Guardian destination" .. " " .. z.key)
	assert(route(z.bossFloor, "Previous", all, "Victory") == z.mobFloor, "Previous destination" .. " " .. z.key)
	assert(
		route(z.mobFloor, "Previous", all) == (if z.index == 1 then nil else z.mobFloor - 1),
		"Mob floor down destination" .. " " .. z.key
	)
	if z.index > 1 then
		local slab = workspace.Tower.Interiors[z.mobRoom].Floor
		assert(slab.Previous:IsA("Attachment"), "Missing down socket " .. z.key)
		assert((slab.Previous.Position - slab.Home.Position * Vector3.new(-1, 1, 1)).Magnitude < 0.05, "Down socket " .. z.key)
	end
	assert(route(z.bossFloor, "Home", all, "Victory") == 0, "Bank route" .. " " .. z.key)
	assert(
		route(z.bossFloor, "Continue", all, "Victory") == (if z.index == 10 then nil else z.bossFloor + 1),
		"Next zone or summit" .. " " .. z.key
	)
end
assert(live.Route(2, "Continue", all, "Victory") == 3 and live.Route(4, "Continue", all, "Victory") == 5, "P08 portals")
local target, reason = live.Route(6, "Continue", all, "Victory")
assert(target == 7 and not reason, "Floor 7 entry")
assert(live.Route(0, "Continue", all) == 19, "Summit retry")

-- Isolated real profile codec and in-memory lease. Never call Init or use a
-- player id. Loss and rebirth are draft fixtures, not live combat or economy.
local source = game.ServerScriptService.Server.managers.PetRoleProfile
local clone = source:Clone()
clone.Name = "P03IsolatedProfile"
clone.Parent = source.Parent
local ok, profile = pcall(require, clone)
clone:Destroy()
assert(ok, profile)
profile.Now = function()
	return 10000
end
local uid = -303
local acquired, initial = profile.Acquire(uid, "first")
assert(acquired and initial and live.Checkpoint(initial.clears) == 1, "Isolated profile creation")
local function snapshot(label, state)
	table.insert(result.saves, {
		label = label,
		version = state.version,
		rebirths = state.rebirths,
		power = state.power,
		clears = table.clone(state.clears),
		checkpoint = live.Checkpoint(state.clears),
	})
end
local function commit(before, draft, label, closing)
	local saved, state = profile.Commit(uid, "first", before, draft, label, closing)
	assert(
		saved and state and state.clears[ids[1]] == 10000 and live.Count(state.clears) == 1,
		"Unexpected save or clear count" .. " " .. label
	)
	assert(live.Checkpoint(state.clears) == 3, "Checkpoint regressed" .. " " .. label)
	snapshot(label, state)
	return state
end
snapshot("fresh", initial)
local win = profile.Copy(initial)
win.clears[ids[1]] = 10000
profile.SetPower(win, 10000)
profile.RecordBank(win, "firstBank", { accepted = true })
local won = commit(initial, win, "Yard bank")
assert(route(0, "Continue", won.clears) == 3 and route(3, "Guardian", won.clears) == 4, "Yard to Relay")
local lost = profile.Copy(won)
profile.RecordLoss(lost, { id = "floor4" })
local retry = commit(won, lost, "Floor 4 loss")
assert(
	route(0, "Continue", retry.clears) == 3 and route(3, "Guardian", retry.clears) == 4,
	"Retry after losing floor 4"
)
assert(route(0, "Start", retry.clears) == 1 and route(1, "Guardian", retry.clears) == 2, "Earlier zone replay")
local replay = profile.Copy(retry)
replay.clears[ids[1]] = replay.clears[ids[1]] or 20000
local earlier = commit(retry, replay, "Yard replay")
local reset = profile.Copy(earlier)
reset.rebirths += 1
profile.SetPower(reset, 0)
commit(earlier, reset, "Rebirth fixture and leave", true)
local rejoined, loaded = profile.Acquire(uid, "second")
assert(
	rejoined and loaded and loaded.rebirths == 1 and loaded.power == 0 and loaded.playerLevel == 1,
	"Rejoin after rebirth fixture"
)
assert(loaded.bankReceipts.firstBank.accepted and loaded.losses[1].id == "floor4", "Receipt or loss missing")
assert(live.Count(loaded.clears) == 1 and loaded.clears[ids[1]] == 10000, "Rejoin clear history")
assert(route(0, "Continue", loaded.clears) == 3 and route(3, "Guardian", loaded.clears) == 4, "Rejoin retry route")
snapshot("Rejoin", loaded)
return game:GetService("HttpService"):JSONEncode(result)
