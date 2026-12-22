-- Owner test grant (pet ability overhaul, package 2). STUDIO ONLY: the owner presses Play in Studio on the
-- cloud place and spawns ready to try the new abilities. Started from AbilityMechanics.Bind; inert on live
-- servers (RunService:IsStudio() is checked at start and on every join).
--
-- Switch: ReplicatedStorage attribute AbilityTestGrant.
--   false -> off.
--   true  -> on in any Studio session (template pilots and private tests opt in this way).
--   unset -> on only in the cloud place (game.PlaceId 80629123213061) in Studio; private copies stay unchanged.
-- It is read on join and again once the profile is ready, so setting it to false in the Play server right
-- after pressing Play also turns it off for that session.
--
-- It never writes saved player data:
--   * Every profile write in the game goes through PetRoleProfile.Update. In Studio, PetRoleProfile.Init
--     opens no DataStore (the profile lives in a server-memory table that dies with the Play session)
--     unless Workspace.EchowingPersistInStudio == true at server start. The grant refuses to run when that
--     attribute is true, read both when this module loads (server start, the same moment Init reads it)
--     and on each join. So everything it changes exists only in this Play session.
--   * It changes the profile only through PetRoleManager.SeedStudio and PetRoleManager.StudioSupports, the
--     Studio-only fixtures, whose commits are that same PetRoleProfile.Update. It calls no DataStore itself.
--   * The attributes it sets (the fixture attributes and
--     AbilityTestGrantSummary on the player) live in the Play DataModel only.
--
-- On each join, once the player's profile is ready, it does the following:
--   * gives every real species AbilityKits.IsMigrated reports (pilots S13, S50, S02 first, then the rest
--     by ID), owned at max level: the first as primary, the next ones in the support slots, up to
--     Team.MaxSlots in all;
--   * while no real species is migrated, the Studio fixture kit T00 drives the avatar's manual casts and
--     the primary pet's autonomous casts, on top of the pets the profile already has. A lone primary is
--     raised to max level for the session; a profile with no equipped pet gets a session-only Echowing
--     (S02) at max level as primary to carry it.
-- One Output line says what was given and how to turn it off.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Pets = ReplicatedStorage.Shared.Pets
local Kits = require(Pets.AbilityKits)
local Team = require(Pets.Team)
local Starters = require(Pets.Starters)
local Echowing = require(Pets.Echowing)

local TestGrant = {}

TestGrant.MAX_LEVEL = Echowing.MaxLevel -- the evolution cap PetRoleManager uses (B.MaxLevel)
TestGrant.FALLBACK_KIT = "T00"
TestGrant.CARRIER = "S02" -- owner brief: a session-only Echowing carries the fixture when no pet is equipped
TestGrant.PILOTS = table.freeze({ "S13", "S50", "S02" })
TestGrant.CLOUD_PLACE_ID = 80629123213061 -- Steal a Superhero Pet: the only place where it is on by default
local PROFILE_WAIT = 60 -- seconds to wait for the player's profile to load

local host
local granted = {} -- [player] = summary
-- PetRoleProfile.Init reads this attribute once at server start to decide whether Studio uses the real
-- DataStore. Capture it at the same moment so a later change can never let the grant run against it.
local persistAtStart = Workspace:GetAttribute("EchowingPersistInStudio") == true

-- Returns enabled, reason, quiet. A quiet refusal prints nothing, so other sessions' Output is unchanged.
function TestGrant.Enabled()
	if not RunService:IsStudio() then
		return false, "not Studio", true
	end
	local flag = ReplicatedStorage:GetAttribute("AbilityTestGrant")
	if flag == false then
		return false, "ReplicatedStorage.AbilityTestGrant = false"
	end
	if flag ~= true and game.PlaceId ~= TestGrant.CLOUD_PLACE_ID then
		return false, "not the cloud place and ReplicatedStorage.AbilityTestGrant is not true", true
	end
	if persistAtStart or Workspace:GetAttribute("EchowingPersistInStudio") == true then
		return false, "Workspace.EchowingPersistInStudio = true, so Studio saves to the real DataStore"
	end
	return true
end

-- Real migrated species (never the T00 fixture), pilots first, then the rest by ID.
function TestGrant.MigratedSpecies()
	local list, seen = {}, {}
	local function add(id)
		if not seen[id] and Starters.ById[id] and Kits.IsMigrated(id) then
			seen[id] = true
			table.insert(list, id)
		end
	end
	for _, id in TestGrant.PILOTS do
		add(id)
	end
	local others = {}
	for _, child in Pets.AbilityKits:GetChildren() do
		table.insert(others, child.Name)
	end
	table.sort(others)
	for _, id in others do
		add(id)
	end
	return list
end

local function waitForProfile(player)
	local deadline = os.clock() + PROFILE_WAIT
	while player.Parent == Players and os.clock() < deadline do
		if player:GetAttribute("BatProfileReady") == true then
			return true
		end
		task.wait(0.25)
	end
	return false
end

local function teamOf(player)
	return host.roles.GetCombatTeam(player)
end

-- Studio fixtures refuse while the session is busy committing; retry shortly.
local function retry(call, player, arg)
	for _ = 1, 4 do
		if call(player, arg) then
			return true
		end
		task.wait(0.5)
	end
	return false
end

local function seed(player, fixture)
	return retry(host.roles.SeedStudio, player, fixture)
end

-- Own each migrated species at max level; the first becomes primary and the rest fill the support slots.
-- Each seed resets the team, so the primary is seeded last and the supports are added after it.
local function grantMigrated(player, species)
	local ok = true
	-- Session-only inventory: keep just the migrated (updated-ability) pets.
	local keepOnly = {}
	for _, id in species do
		keepOnly[id] = true
	end
	for index = #species, 1, -1 do
		ok = seed(player, {
			keepOnly = keepOnly,
			species = species[index],
			level = TestGrant.MAX_LEVEL,
			count = 1,
			role = if index == 1 then "Primary" else "Unassigned",
			clearCooldowns = index == 1,
		}) and ok
	end
	-- Every migrated pet is owned; only the first Team.MaxSlots are equipped (primary plus supports).
	local supports = table.move(species, 2, math.min(#species, Team.MaxSlots), 1, {})
	if #supports > 0 then
		ok = (host.roles.StudioSupports ~= nil and retry(host.roles.StudioSupports, player, supports)) and ok
	end
	return { mode = "migrated", species = species, ok = ok, equipped = table.clone(teamOf(player)) }
end

local function pointFixture(player)
	local primary = teamOf(player)[1]
	player:SetAttribute("AbilityFixturePet", primary)
end

-- No real species migrated yet: the fixture kit drives the avatar's manual casts and the primary's casts.
-- The primary is raised to max level so every slot (R at Lv 3, Q at Lv 5) unlocks. A team with supports
-- is left as it is, because the Studio seed rebuilds the team around one primary.
local function grantFixture(player)
	local carried, raised, ok = false, nil, true
	local team = teamOf(player)
	if #team == 0 then
		ok = seed(player, {
			species = TestGrant.CARRIER,
			level = TestGrant.MAX_LEVEL,
			count = 1,
			role = "Primary",
			clearCooldowns = true,
		})
		carried = ok
	elseif #team == 1 and (player:GetAttribute("PetLevel" .. team[1]) or 1) < TestGrant.MAX_LEVEL then
		ok = seed(player, {
			species = team[1],
			level = TestGrant.MAX_LEVEL,
			count = 1,
			role = "Primary",
			clearCooldowns = true,
		})
		raised = if ok then team[1] else nil
	end
	player:SetAttribute("AbilityFixtureKit", TestGrant.FALLBACK_KIT)
	player:SetAttribute("AbilityFixturePetKit", TestGrant.FALLBACK_KIT)
	player:SetAttribute("AbilityFixtureHold", nil)
	pointFixture(player)
	return {
		mode = "fixture",
		kit = TestGrant.FALLBACK_KIT,
		ok = ok,
		carrier = if carried then TestGrant.CARRIER else nil,
		raised = raised,
		equipped = table.clone(teamOf(player)),
	}
end

local function describe(summary)
	local equipped = if #summary.equipped > 0 then table.concat(summary.equipped, ", ") else "none"
	if summary.mode == "migrated" then
		return ("gave %s at level %d, team %s"):format(table.concat(summary.species, ", "), TestGrant.MAX_LEVEL, equipped)
	end
	local extra = ""
	if summary.carrier then
		extra = ("; added a session-only Echowing at level %d as primary"):format(TestGrant.MAX_LEVEL)
	elseif summary.raised then
		extra = ("; %s raised to level %d for this session"):format(summary.raised, TestGrant.MAX_LEVEL)
	end
	return ("no species is migrated yet, so your casts and your primary pet's casts use the %s fixture kit (team: %s)%s"):format(
		summary.kit,
		equipped,
		extra
	)
end

local function refuse(player, why, quiet)
	if not quiet then
		print(("[AbilityTestGrant] Off for %s: %s. Nothing was granted."):format(player.Name, why))
	end
	return nil
end

function TestGrant.Run(player)
	local enabled, why, quiet = TestGrant.Enabled()
	if not enabled then
		return refuse(player, why, quiet)
	end
	if not host or not host.roles or not waitForProfile(player) then
		warn(("[AbilityTestGrant] %s's profile was not ready within %d s; nothing was granted."):format(player.Name, PROFILE_WAIT))
		return nil
	end
	enabled, why, quiet = TestGrant.Enabled() -- the switch may have been set in the Play server meanwhile
	if not enabled then
		return refuse(player, why, quiet)
	end
	local species = TestGrant.MigratedSpecies()
	local summary = if #species > 0 then grantMigrated(player, species) else grantFixture(player)
	granted[player] = summary
	player:SetAttribute("AbilityTestGrantSummary", ("%s|%s"):format(summary.mode, table.concat(summary.equipped, ",")))
	local line = ("[AbilityTestGrant] Studio only, nothing is saved. %s. On by default only in the cloud place; ReplicatedStorage attribute AbilityTestGrant = false turns it off, true turns it on in any Studio copy."):format(describe(summary))
	if summary.ok then
		print(line)
	else
		warn(line .. " (a Studio fixture was refused; the grant may be incomplete)")
	end
	return summary
end

function TestGrant.Summary(player)
	return granted[player]
end

-- host = the AbilityMechanics host (PetCombatManager); needs host.roles (PetRoleManager).
function TestGrant.Start(boundHost)
	if not RunService:IsStudio() then
		return
	end
	host = boundHost
	Players.PlayerAdded:Connect(function(player)
		TestGrant.Run(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		granted[player] = nil
	end)
	if host and host.roles and host.roles.ProfileChanged then
		-- Fixture mode follows the current primary when the team changes during the session.
		host.roles.ProfileChanged:Connect(function(player)
			local summary = granted[player]
			if summary and summary.mode == "fixture" and player:GetAttribute("AbilityFixturePet") ~= teamOf(player)[1] then
				pointFixture(player)
			end
		end)
	end
	for _, player in Players:GetPlayers() do
		task.spawn(TestGrant.Run, player)
	end
end

return TestGrant
