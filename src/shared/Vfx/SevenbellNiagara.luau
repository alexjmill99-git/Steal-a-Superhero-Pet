--!strict
-- S50 Sevenbell species Niagara bakes (pet ability overhaul, Phase 2 pilot, claude-ability-s50-1129).
-- Sources: /Game/AbilityLib/Species/S50/NS_<Effect> authored from D:\Roblox\SuperheroPets\ability\S50\niagara\species_s50.py
-- (built with tools/niagara/ability_lib/ability_niagara.py, baked by bake_ability_lib.py, packed by pack_ability_lib.py)
-- in the S50 project copy D:\Roblox\SuperheroPets\vfx\unreal\Ability-S50, engine 5.8.4.
-- Entries use the AbilityLibrary schema. Register() adds them to Shared.Vfx.AbilityLibrary as the library
-- "Species/S50" so AbilityFlipbookPlayer.Burst("Species/S50", effect, ...) plays them. It only adds a new
-- library key; existing libraries are untouched. (Package 4 can fold these rows into the generated manifest.)

local Library = require(script.Parent.AbilityLibrary)

local LIBRARY = "Species/S50"

local Entries: { [string]: any } = {
	HammerHelix = {
		system = "/Game/AbilityLib/Species/S50/NS_HammerHelix",
		seed = 5011,
		version = 2,
		duration = 0.5,
		view = "side",
		pivot = { 0.5, 0.5 },
		studs = 16.0,
		use = "S50 E Hammer throw: spinning disc of light inside a two-strand lightning helix; loops on the flying hammer.",
		loop = 0.5,
		stages = {
			first = 0,
			peak = 4,
			last = 63,
		},
		core = {
			textureId = "rbxassetid://114565572555618",
			grid = 8,
			frames = 64,
			lifetime = 0.5,
			cellSize = 128,
		},
		emissive = {
			textureId = "rbxassetid://73135876169099",
			grid = 8,
			frames = 64,
			lifetime = 0.5,
			cellSize = 128,
		},
		dark = {
			textureId = "rbxassetid://133661696501451",
			grid = 8,
			frames = 64,
			lifetime = 0.5,
			cellSize = 128,
		},
	},
	Thunderhead = {
		system = "/Game/AbilityLib/Species/S50/NS_Thunderhead",
		seed = 5127,
		version = 2,
		duration = 2.0,
		view = "side",
		pivot = { 0.5, 0.5 },
		studs = 57.2,
		use = "S50 Q God of thunder: boiling storm cloud lit from inside by lightning; loops. Ring of large particles at cloud height.",
		loop = 2.0,
		stages = {
			first = 0,
			peak = 50,
			last = 63,
		},
		core = {
			textureId = "rbxassetid://111212605824733",
			grid = 8,
			frames = 64,
			lifetime = 2.0,
			cellSize = 128,
		},
		emissive = {
			textureId = "rbxassetid://92164708538318",
			grid = 8,
			frames = 64,
			lifetime = 2.0,
			cellSize = 128,
		},
		dark = {
			textureId = "rbxassetid://90222964020094",
			grid = 8,
			frames = 64,
			lifetime = 2.0,
			cellSize = 128,
		},
	},
}

local SevenbellNiagara = { Library = LIBRARY, Entries = Entries }

function SevenbellNiagara.Registered(): boolean
	return (Library :: any)[LIBRARY] ~= nil
end

function SevenbellNiagara.Register(): boolean
	if next(Entries) == nil then
		return false
	end
	if (Library :: any)[LIBRARY] == nil then
		(Library :: any)[LIBRARY] = Entries
	end
	return true
end

SevenbellNiagara.Register()

return SevenbellNiagara
