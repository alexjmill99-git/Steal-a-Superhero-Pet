--!strict
-- Neutral soft-hero sheets, registered by AbilitySoftVolume as AbilityLibrary.Soft (soft-hero retrofit F1, 8 Dec 2026).
-- Hand-written, not generated: these entries reuse textures that are already uploaded, so no pet needs a new Unreal bake
-- for a plain smoke body. AbilityLibrary.luau itself is generated and must not be edited by hand.
--
-- SmokeRoll  = L04 Ashbell's PyroBank dark pass: a dense, centred, churning roll with real alpha, baked mid grey.
--              Tint it about 1.55 x the wanted colour. Reads as smoke, ash, cloud, fog, dust or steam at any cell size.
-- EmberFold  = the same bake's emissive pass: the glow in the folds. Tint it the pet's hot colour; skip it for cold
--              bodies (fog, cloud, steam).
-- Niagara source of both: /Game/AbilityLib/Species/L04/NS_PyroBank (seed 60121), baked in vfx/unreal/Ability-B6.

local SoftSheetsNiagara = {
	SmokeRoll = {
		system = "/Game/AbilityLib/Species/L04/NS_PyroBank",
		seed = 60121,
		version = 2,
		duration = 0.9,
		view = "side",
		pivot = { 0.5, 0.5 },
		studs = 60.0,
		use = "Neutral smoke body for a soft hero (AbilitySoftVolume): dense centred roll, real alpha, mid grey; tint 1.55 x the wanted colour.",
		stages = {
			first = 0,
			peak = 27,
			last = 61,
		},
		dark = {
			textureId = "rbxassetid://135503580988966",
			grid = 8,
			frames = 64,
			lifetime = 0.9,
			cellSize = 128,
		},
	},
	EmberFold = {
		system = "/Game/AbilityLib/Species/L04/NS_PyroBank",
		seed = 60121,
		version = 2,
		duration = 0.9,
		view = "side",
		pivot = { 0.5, 0.5 },
		studs = 60.0,
		use = "Hot folds inside a soft hero (AbilitySoftVolume): the glow between smoke lobes; tint the pet's hot colour.",
		stages = {
			first = 0,
			peak = 27,
			last = 61,
		},
		emissive = {
			textureId = "rbxassetid://113481936842306",
			grid = 8,
			frames = 64,
			lifetime = 0.9,
			cellSize = 128,
		},
	},
}

return SoftSheetsNiagara
