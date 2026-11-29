-- Loader for migrated ability kits (pet ability overhaul). A species is migrated when a child module
-- named for its ID exists here and IsMigrated(id) returns true. Seam:
-- reference-analysis/build/production/pet-ability-overhaul/foundation-interfaces.md ("Gating").
-- Every new path also needs ReplicatedStorage attribute AbilityOverhaul == true (Kits.Enabled()).
-- T00 is a Studio-only fixture; no real species is migrated in Phases 0 and 1.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Tokens = require(script.Parent.FootprintTokens)

local Kits = {}

-- Request slot order matches the legacy move tables: 1 basic, 2 E, 3 F, 4 R, 5 Q.
Kits.SLOTS = table.freeze({ "M1", "E", "F", "R", "Q" })
Kits.SLOT_INDEX = table.freeze({ M1 = 1, E = 2, F = 3, R = 4, Q = 5 })
Kits.LEVELS = table.freeze({ M1 = 1, E = 1, F = 1, R = 3, Q = 5 }) -- owner: MB1/E/F at Lv 1, R at Lv 3, Q at Lv 5
Kits.TIERS = table.freeze({ M1 = "Light", F = "Medium", R = "Medium", E = "Heavy", Q = "Ultimate" }) -- design: scale-by-slot juice tier
Kits.TEMPOS = table.freeze({ Rapid = true, Standard = true, Heavy = true })
Kits.ARCHETYPES = table.freeze({
	BEAM = "Lane", WAVE = "Lane", RUSH = "Lane", FISSURE = "Lane", BARRAGE = "Lane", WALL = "Lane", RETURN = "Lane", CHAIN = "Lane",
	METEOR = "Area", PILLAR = "Area", RAIN = "Area", DOMAIN = "Area", VORTEX = "Area", NOVA = "Area", ERUPT = "Area", MARK = "Area",
	ORBIT = "Area", STAMP = "Area", SPIN = "Area", CAGE = "Area",
	BLINK = "Movement", LEAP = "Movement", DIVE = "Movement", CLONES = "Movement",
	TOTEM = "Persistent", ROAMER = "Persistent",
	COLOSSUS = "Set piece", SKY = "Set piece", TIME = "Set piece", CHARGE = "Set piece",
})

-- Ground residue style for package 5's marks (coordinator, 29 Nov). Per kit (`kit.residue`), optionally per
-- move (`row.residue`) or per M1 beat (`beat.residue`); published as CastAccepted.abilityKit.residue. Add a
-- value here when a roster power needs one, and tell package 5 (it defaults unknown values to energy).
Kits.RESIDUES = table.freeze({ energy = true, fire = true, electric = true, ice = true, ink = true, sand = true })
Kits.DEFAULT_RESIDUE = "energy"

local STUDIO_ONLY = { T00 = true }
local cache = {}

function Kits.Enabled()
	return ReplicatedStorage:GetAttribute("AbilityOverhaul") == true
end

function Kits.IsMigrated(id)
	if type(id) ~= "string" or id == "" then
		return false
	end
	if STUDIO_ONLY[id] and not RunService:IsStudio() then
		return false
	end
	local module = script:FindFirstChild(id)
	return module ~= nil and module:IsA("ModuleScript")
end

local function check(condition, message)
	if not condition then
		error("[AbilityKits] " .. message, 3)
	end
end

local function prepareRow(kit, row, slot, id)
	check(Kits.SLOT_INDEX[slot], id .. ": unknown slot " .. tostring(slot))
	check(type(row.name) == "string", id .. ": name missing")
	check(Kits.ARCHETYPES[row.archetype], id .. ": unknown archetype " .. tostring(row.archetype))
	row.id = row.id or id
	row.slot = slot
	row.index = Kits.SLOT_INDEX[slot]
	row.level = row.level or Kits.LEVELS[slot]
	row.tempo = row.tempo or kit.tempo or "Standard"
	check(Kits.TEMPOS[row.tempo], id .. ": unknown tempo " .. tostring(row.tempo))
	row.tier = row.tier or Kits.TIERS[slot]
	check(row.residue == nil or Kits.RESIDUES[row.residue], id .. ": unknown residue " .. tostring(row.residue))
	if slot == "M1" then
		check(type(row.beats) == "table" and (#row.beats == 3 or #row.beats == 4), id .. ": M1 needs a three- or four-beat string")
		local seen = {}
		for index, beat in row.beats do
			check(Tokens.IsToken(beat.footprint and beat.footprint.token), id .. " beat " .. index .. ": footprint token missing")
			local shape = beat.footprint.token .. ":" .. tostring(beat.archetype or row.archetype)
			check(not seen[shape], id .. ": every beat needs a different shape")
			check(beat.residue == nil or Kits.RESIDUES[beat.residue], id .. " beat " .. index .. ": unknown residue " .. tostring(beat.residue))
			seen[shape] = true
			beat.finisher = index == #row.beats
		end
	else
		check(Tokens.IsToken(row.footprint and row.footprint.token), id .. ": footprint token missing")
		check(type(row.damage) == "number", id .. ": damage multiplier missing")
	end
	if row.movement then
		check(({ Dash = true, Blink = true, Leap = true, Dive = true })[row.movement.kind], id .. ": unknown movement kind")
	end
	if not row.reach then
		local spec = row.footprint or row.beats[1].footprint
		local anchored = spec.anchor or "caster"
		row.reach = if row.movement then row.movement.distance
			elseif anchored == "caster" then Tokens.Reach(spec)
			else 30
	end
	return row
end

local function prepare(kit, id)
	check(kit.id == id, "module " .. id .. " declares id " .. tostring(kit.id))
	check(type(kit.palette) == "table", id .. ": palette missing")
	kit.residue = kit.residue or Kits.DEFAULT_RESIDUE
	check(Kits.RESIDUES[kit.residue], id .. ": unknown residue " .. tostring(kit.residue))
	kit.bySlot = {}
	for slot, row in kit.rows do
		local prepared = prepareRow(kit, row, slot, id .. "." .. slot)
		kit.bySlot[prepared.index] = prepared
	end
	kit.byId = {}
	for _, row in kit.bySlot do
		kit.byId[row.id] = row
	end
	for name, row in kit.variants or {} do
		local prepared = prepareRow(kit, row, row.slot, id .. ".V." .. name)
		prepared.variant = name
		kit.byId[prepared.id] = prepared
	end
	return kit
end

function Kits.Get(id)
	if not Kits.IsMigrated(id) then
		return nil
	end
	local kit = cache[id]
	if not kit then
		kit = prepare(require(script[id]), id)
		cache[id] = kit
	end
	return kit
end

-- slot: "M1".."Q" or the request index 1..5.
function Kits.Row(kit, slot)
	if type(slot) == "number" then
		return kit.bySlot[slot]
	end
	return kit.bySlot[Kits.SLOT_INDEX[slot] or 0]
end

function Kits.Variant(kit, name)
	return kit.variants and kit.variants[name]
end

return Kits
