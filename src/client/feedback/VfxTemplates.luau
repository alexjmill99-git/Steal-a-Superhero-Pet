--!nonstrict

-- Feedback effect templates (build/phases/15a §11; catalog "Niagara systems to author"), built
-- into ReplicatedStorage.FeedbackVFX and played through VfxPlayer (FeedbackDirector registers the
-- folder with VfxPlayer.AddLibrary).
--
-- One Model per catalog system, named FB_<Family>_<System> (e.g. FB_Loot_LootSpark). Each model:
--   Lifetime        seconds until VfxPlayer may recycle the clone (≥ every stage's delay + life)
--   NiagaraSystem   "/Game/FeedbackVFX/<Family>/NS_<System>"
--   NiagaraBake     "blocked" (Roblox placeholder playing the catalog stage timing), "baked"
--                   (FeedbackVfxSheets ids, Grid4x4 flipbook layers that replace the placeholder)
--                   or "local" (Studio-only rbxasset sheets from install_feedback_sheets.py)
--   Loop            true for looping systems (PackShimmer, PortalSwirl, GateRunes, VendorRing)
-- Each emitter carries the VfxPlayer attributes Tier, EmitCount, EmitDelay and Fleck. Every catalog
-- stage has a Tier-1 emitter, so quality 1 keeps every stage's silhouette with fewer particles;
-- Tier 2/3 add the dark under-layer and spark accents. A "blocked" system is reported
-- Placeholder-awaiting-Niagara, never Done.
--
-- Loops: Play with { manual = true }, then VfxTemplates.SetLooping(handle, true, quality). Always
-- SetLooping(handle, false) before handle:Stop()/Release(): VfxPlayer recycles by clearing, not
-- by disabling, so an enabled loop would keep emitting at the park position.
--
-- Colours are our art tokens and HudKit colours (FeedbackContract.Colors), never reference ones.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Contract = require(ReplicatedStorage.Shared.Net.FeedbackContract)
local Sheets = require(script.Parent.FeedbackVfxSheets)

local VfxTemplates = {}

local FOLDER = "FeedbackVFX"
-- Engine particle sprites (Roblox client content, not Creator Store assets) hold each layer's
-- shape until the Niagara sheet lands.
local GLOW = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"

local C = Contract.Colors
local WHITE = Color3.new(1, 1, 1)

local function seq(...)
	local points = { ... }
	if #points == 1 then
		return NumberSequence.new(points[1])
	end
	local keys = {}
	for index = 1, #points, 2 do
		table.insert(keys, NumberSequenceKeypoint.new(points[index], points[index + 1]))
	end
	return NumberSequence.new(keys)
end

local function colors(a, b)
	return if b then ColorSequence.new(a, b) else ColorSequence.new(a)
end

local function range(a, b)
	return NumberRange.new(a, b or a)
end

-- ── Stage presets ──────────────────────────────────────────────────────────────────────────────
-- Each returns emitter props; a stage's overrides are merged on top.

local PRESETS = {}

function PRESETS.flash()
	return {
		Texture = GLOW,
		Size = seq(0, 2.4, 1, 1.4),
		Transparency = seq(0, 0, 1, 1),
		Lifetime = range(0.14),
		Brightness = 3,
		ZOffset = 1.5,
	}
end

function PRESETS.under()
	return {
		Texture = GLOW,
		Color = colors(C.Navy),
		LightEmission = 0,
		Brightness = 1,
		Size = seq(0, 2.2, 1, 3),
		Transparency = seq(0, 0.5, 1, 1),
		Lifetime = range(0.25),
		ZOffset = 0.2,
		Tier = 2,
	}
end

-- Flat ring on the ground (perpendicular to an upward velocity).
function PRESETS.groundRing()
	return {
		Texture = GLOW,
		Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
		EmissionDirection = Enum.NormalId.Top,
		Speed = range(0.01),
		Size = seq(0, 1, 1, 6),
		Transparency = seq(0, 0.1, 0.7, 0.5, 1, 1),
		Lifetime = range(0.45),
		Brightness = 2.4,
	}
end

-- Camera-facing ring (screen-ish reveals such as rarity rings).
function PRESETS.faceRing()
	return {
		Texture = GLOW,
		Size = seq(0, 2, 1, 3.6),
		Transparency = seq(0, 0.05, 0.6, 0.35, 1, 1),
		Lifetime = range(0.32),
		Brightness = 2.6,
		ZOffset = 0.8,
	}
end

-- Tall upright column (squash stretches the sprite vertically).
function PRESETS.pillar()
	return {
		Texture = GLOW,
		Orientation = Enum.ParticleOrientation.FacingCameraWorldUp,
		EmissionDirection = Enum.NormalId.Top,
		Squash = seq(-2.6),
		Speed = range(0.5, 1),
		Size = seq(0, 2.5, 0.3, 4, 1, 3),
		Transparency = seq(0, 0.2, 0.7, 0.4, 1, 1),
		Lifetime = range(0.5),
		Brightness = 2.2,
		ZOffset = 0.4,
	}
end

function PRESETS.motes()
	return {
		Texture = GLOW,
		EmissionDirection = Enum.NormalId.Top,
		Size = seq(0, 0.35, 1, 0.08),
		Transparency = seq(0, 0, 0.7, 0.2, 1, 1),
		Lifetime = range(0.5, 0.8),
		Speed = range(3, 6),
		SpreadAngle = Vector2.new(40, 40),
		Acceleration = Vector3.new(0, 4, 0),
		Drag = 1.5,
		EmitCount = 8,
		Brightness = 2,
		ZOffset = 0.6,
	}
end

function PRESETS.sparks()
	return {
		Texture = GLOW,
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Squash = seq(0, -1.8, 1, -1.2),
		Size = seq(0, 0.3, 1, 0.06),
		Transparency = seq(0, 0, 1, 1),
		Lifetime = range(0.15, 0.3),
		Speed = range(14, 22),
		SpreadAngle = Vector2.new(180, 180),
		Drag = 5,
		EmitCount = 8,
		Brightness = 2.6,
		ZOffset = 0.9,
		Fleck = true,
		Tier = 3,
	}
end

function PRESETS.puff()
	return {
		Texture = SMOKE,
		LightEmission = 0.25,
		Brightness = 1.2,
		EmissionDirection = Enum.NormalId.Top,
		Size = seq(0, 0.8, 1, 2.2),
		Transparency = seq(0, 0.35, 1, 1),
		Lifetime = range(0.45, 0.6),
		Speed = range(1, 2.5),
		SpreadAngle = Vector2.new(30, 30),
		RotSpeed = range(-40, 40),
		Rotation = range(0, 360),
		EmitCount = 3,
		ZOffset = 0.3,
	}
end

-- Gems and coins thrown up under gravity.
function PRESETS.gems()
	return {
		Texture = GLOW,
		EmissionDirection = Enum.NormalId.Top,
		Size = seq(0, 0.45, 1, 0.3),
		Transparency = seq(0, 0, 0.8, 0.1, 1, 1),
		Lifetime = range(1.0, 1.3),
		Speed = range(12, 18),
		SpreadAngle = Vector2.new(35, 35),
		Acceleration = Vector3.new(0, -32, 0),
		RotSpeed = range(-180, 180),
		EmitCount = 14,
		Brightness = 2.2,
		ZOffset = 0.5,
	}
end

-- Slow flat swirl for loops.
function PRESETS.swirl()
	return {
		Texture = GLOW,
		Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
		EmissionDirection = Enum.NormalId.Top,
		Speed = range(0.01),
		Size = seq(0, 4, 0.5, 4.6, 1, 4),
		Transparency = seq(0, 1, 0.3, 0.3, 0.7, 0.3, 1, 1),
		Rotation = range(0, 360),
		RotSpeed = range(120, 180),
		Lifetime = range(1.1),
		Brightness = 2,
		LoopRate = 2,
	}
end

-- Shrinking sphere (compression / shrink-to-core).
function PRESETS.implode()
	return {
		Texture = GLOW,
		Size = seq(0, 4.5, 1, 0.4),
		Transparency = seq(0, 0.6, 0.5, 0.15, 1, 0.4),
		Lifetime = range(0.3),
		Brightness = 2.6,
		ZOffset = 1,
	}
end

-- ── Builders ───────────────────────────────────────────────────────────────────────────────────

local function emitter(parent, name, props)
	local e = Instance.new("ParticleEmitter")
	e.Name = name
	e.Enabled = false
	e.Rate = props.LoopRate or 0
	e.LightInfluence = 0
	e.Brightness = props.Brightness or 2
	e.LightEmission = props.LightEmission or 1
	e.Texture = props.Texture or GLOW
	e.Color = props.Color or colors(WHITE)
	e.Size = props.Size or seq(0.5)
	e.Transparency = props.Transparency or seq(0, 0, 1, 1)
	e.Lifetime = props.Lifetime or range(0.3)
	e.Speed = props.Speed or range(0)
	e.SpreadAngle = props.SpreadAngle or Vector2.zero
	e.Drag = props.Drag or 0
	e.Acceleration = props.Acceleration or Vector3.zero
	e.Rotation = props.Rotation or range(0)
	e.RotSpeed = props.RotSpeed or range(0)
	e.ZOffset = props.ZOffset or 0
	e.Orientation = props.Orientation or Enum.ParticleOrientation.FacingCamera
	e.EmissionDirection = props.EmissionDirection or Enum.NormalId.Top
	e.Shape = Enum.ParticleEmitterShape.Box
	if props.Squash then
		e.Squash = props.Squash
	end
	e:SetAttribute("EmitCount", props.EmitCount or 1)
	e:SetAttribute("EmitDelay", props.EmitDelay or 0)
	e:SetAttribute("Tier", props.Tier or 1)
	if props.Fleck then
		e:SetAttribute("Fleck", true)
	end
	if props.LoopRate then
		e:SetAttribute("LoopRate", props.LoopRate)
	end
	if props.Stage then
		e:SetAttribute("Stage", props.Stage)
	end
	e.Parent = parent
	return e
end

-- stage(preset, name, overrides): one catalog stage (Tier 1 unless overridden).
local function stage(preset, name, overrides)
	local props = PRESETS[preset]()
	for key, value in overrides or {} do
		props[key] = value
	end
	props.Stage = props.Stage or name
	return { name = name, props = props }
end

local function tint(a, b)
	return colors(a, b)
end

-- ── Catalog systems ────────────────────────────────────────────────────────────────────────────
-- { family, system, lifetime (catalog timing), loop?, sheetSize?, stages }

local SYSTEMS = {}

local function add(family, system, lifetime, stages, extra)
	local row = { family = family, system = system, lifetime = lifetime, stages = stages }
	for key, value in extra or {} do
		row[key] = value
	end
	table.insert(SYSTEMS, row)
end

-- Loot (L1, L2, L3, L7)
add("Loot", "LootSpark", 0.6, {
	stage("flash", "SpawnFlash", { Color = tint(C.Parchment, C.Cash), Size = seq(0, 2.2, 1, 1.2) }),
	stage("motes", "Motes", { Color = tint(C.Cash, C.Power), EmitDelay = 0.02, EmitCount = 10 }),
	stage("under", "Under", {}),
	stage("sparks", "Sparks", { Color = tint(WHITE, C.Cash), EmitCount = 6, Speed = range(10, 16) }),
}, { sheetSize = 4 })
add("Loot", "PickupPop", 0.35, {
	stage("flash", "ContactPop", { Color = tint(WHITE, C.Cash), Size = seq(0, 1.2, 1, 0.5), Lifetime = range(0.1) }),
	stage(
		"groundRing",
		"SmallRing",
		{ Color = tint(C.PaleIce), Size = seq(0, 0.4, 1, 1.8), Lifetime = range(0.25), EmitDelay = 0.02 }
	),
	stage("sparks", "Glints", { Color = tint(WHITE), EmitCount = 4, Speed = range(6, 10), Tier = 2 }),
}, { sheetSize = 2 })
add("Loot", "ChestBeam", 2.2, {
	stage(
		"pillar",
		"Ignition",
		{ Color = tint(WHITE, C.Brass), Size = seq(0, 3.5, 0.2, 6, 1, 5), Lifetime = range(0.3), Brightness = 3.2 }
	),
	stage("pillar", "Hold", {
		Color = tint(C.Parchment, C.Brass),
		Size = seq(0, 5, 1, 5),
		Lifetime = range(1.2),
		Transparency = seq(0, 0.3, 0.8, 0.35, 1, 1),
		EmitDelay = 0.2,
	}),
	stage(
		"pillar",
		"Thin",
		{ Color = tint(C.Brass), Size = seq(0, 4.5, 1, 1.5), Lifetime = range(0.6), EmitDelay = 1.3, Squash = seq(-3) }
	),
	stage("groundRing", "Disc", {
		Color = tint(C.Parchment),
		Size = seq(0, 3, 1, 3.4),
		Lifetime = range(1.6),
		Transparency = seq(0, 0.5, 0.8, 0.55, 1, 1),
		EmitDelay = 0.1,
	}),
	stage("under", "Under", { Lifetime = range(0.6) }),
	stage(
		"motes",
		"Lift",
		{ Color = tint(C.Brass), EmitDelay = 0.3, EmitCount = 10, Lifetime = range(0.9, 1.2), Tier = 2 }
	),
}, { sheetSize = 7 })
add("Loot", "ChestBurst", 2.0, {
	stage("flash", "CrackFlash", { Color = tint(WHITE, C.Brass), Size = seq(0, 3, 1, 1.6), Lifetime = range(0.2) }),
	stage("gems", "GemFountain", { Color = tint(C.Milestone, C.Power), EmitDelay = 0.05, EmitCount = 16 }),
	stage(
		"groundRing",
		"FloorSparkle",
		{ Color = tint(C.Parchment, C.Cash), Size = seq(0, 2, 1, 4), Lifetime = range(0.8), EmitDelay = 0.6 }
	),
	stage("under", "Under", {}),
	stage("sparks", "Sparks", { Color = tint(WHITE, C.Brass), EmitCount = 8 }),
}, { sheetSize = 5 })
add("Loot", "ChestOpen", 2.0, {
	stage("faceRing", "LidFlash", { Color = tint(WHITE, C.Brass), Size = seq(0, 1.5, 1, 4.5), Lifetime = range(0.2) }),
	stage("gems", "Spill", {
		Color = tint(C.Cash, C.Milestone),
		EmitDelay = 0.1,
		EmitCount = 12,
		Speed = range(8, 13),
		Lifetime = range(1.2, 1.5),
	}),
	stage(
		"motes",
		"Sparkle",
		{ Color = tint(C.Parchment), EmitDelay = 0.25, EmitCount = 8, Lifetime = range(0.8, 1.1) }
	),
	stage("under", "Under", {}),
	stage("sparks", "Sparks", { Color = tint(WHITE), EmitCount = 6 }),
}, { sheetSize = 4 })
add("Loot", "PackShimmer", 1.0, {
	stage("motes", "Shimmer", {
		Color = tint(C.PaleIce, WHITE),
		EmitCount = 3,
		Speed = range(0.5, 1.2),
		SpreadAngle = Vector2.new(180, 180),
		Lifetime = range(0.5, 0.8),
		LoopRate = 6,
	}),
	stage("faceRing", "Halo", {
		Color = tint(C.PaleIce),
		Size = seq(0, 1.6, 0.5, 1.9, 1, 1.6),
		Transparency = seq(0, 1, 0.5, 0.55, 1, 1),
		Lifetime = range(0.9),
		LoopRate = 1.2,
	}),
}, { loop = true, sheetSize = 2 })
add("Loot", "PenTick", 0.8, {
	stage("puff", "RisingPuff", { Color = tint(WHITE), EmitCount = 2, Size = seq(0, 0.5, 1, 1.4) }),
	stage(
		"flash",
		"CoinGlint",
		{ Color = tint(C.Cash, WHITE), Size = seq(0, 0.7, 1, 0.2), Lifetime = range(0.18), EmitDelay = 0.1 }
	),
}, { sheetSize = 2 })

-- Progress (F5, W6)
add("Progress", "LevelUpRing", 0.6, {
	stage(
		"groundRing",
		"GroundRing",
		{ Color = tint(C.Brass, C.Parchment), Size = seq(0, 1.5, 1, 6.5), Lifetime = range(0.4) }
	),
	stage(
		"pillar",
		"Pillar",
		{ Color = tint(C.Parchment, C.Brass), Size = seq(0, 3, 1, 2.2), Lifetime = range(0.35), EmitDelay = 0.06 }
	),
	stage("motes", "Motes", { Color = tint(C.Brass), EmitDelay = 0.12, EmitCount = 10, Lifetime = range(0.35, 0.45) }),
	stage("under", "Under", { Lifetime = range(0.3) }),
}, { sheetSize = 6 })
add("Progress", "RebirthBurst", 1.8, {
	stage("implode", "Compression", { Color = tint(C.PaleIce, WHITE) }),
	stage(
		"flash",
		"WhiteFlash",
		{ Color = tint(WHITE), Size = seq(0, 6, 1, 3), Lifetime = range(0.2), EmitDelay = 0.28 }
	),
	stage("groundRing", "RisingRings", {
		Color = tint(C.PaleIce, C.Brass),
		EmitCount = 3,
		Speed = range(4, 7),
		Size = seq(0, 2, 1, 5),
		Lifetime = range(0.6),
		EmitDelay = 0.3,
	}),
	stage("faceRing", "Glyph", {
		Color = tint(C.Brass),
		Size = seq(0, 2.4, 1, 2.8),
		Transparency = seq(0, 0.2, 0.8, 0.4, 1, 1),
		Lifetime = range(1.0),
		EmitDelay = 0.5,
	}),
	stage("under", "Under", { Lifetime = range(0.5) }),
	stage("sparks", "Sparks", { Color = tint(WHITE, C.PaleIce), EmitDelay = 0.3, EmitCount = 10 }),
}, { sheetSize = 7 })

-- Travel (W1, W2, T3)
add("Travel", "PortalSwirl", 1.2, {
	stage("swirl", "Swirl", { Color = tint(C.PaleIce, WHITE) }),
	stage("faceRing", "Core", {
		Color = tint(WHITE),
		Size = seq(0, 1.6, 0.5, 2, 1, 1.6),
		Transparency = seq(0, 1, 0.4, 0.5, 1, 1),
		Lifetime = range(1.0),
		LoopRate = 1.5,
	}),
	stage("motes", "Rise", { Color = tint(C.PaleIce), EmitCount = 2, Lifetime = range(0.8, 1.1), LoopRate = 5 }),
}, { loop = true, sheetSize = 5 })
add("Travel", "TeleportCore", 0.9, {
	stage("implode", "ShrinkCore", { Color = tint(C.PaleIce, WHITE), Size = seq(0, 4, 1, 0.6) }),
	stage(
		"flash",
		"WashBurst",
		{ Color = tint(WHITE), Size = seq(0, 7, 1, 4), Lifetime = range(0.18), EmitDelay = 0.3 }
	),
	stage(
		"groundRing",
		"Ring",
		{ Color = tint(C.PaleIce), Size = seq(0, 1, 1, 7), Lifetime = range(0.4), EmitDelay = 0.3 }
	),
	stage("sparks", "Sparks", { Color = tint(WHITE, C.PaleIce), EmitDelay = 0.3, EmitCount = 10 }),
}, { sheetSize = 6 })
add("Travel", "GateRunes", 1.6, {
	stage("motes", "Runes", {
		Color = tint(C.PaleIce, C.Milestone),
		EmitCount = 2,
		Speed = range(1.5, 2.5),
		SpreadAngle = Vector2.new(10, 10),
		Lifetime = range(1.2, 1.5),
		LoopRate = 4,
	}),
	stage("swirl", "ArchSwirl", {
		Color = tint(C.Milestone, C.PaleIce),
		Orientation = Enum.ParticleOrientation.FacingCamera,
		Size = seq(0, 3, 0.5, 3.4, 1, 3),
		RotSpeed = range(40, 60),
		Lifetime = range(1.5),
		LoopRate = 0.8,
	}),
}, { loop = true, sheetSize = 6 })
add("Travel", "GateOpenPulse", 1.4, {
	stage("flash", "BaseFlash", { Color = tint(WHITE, C.Milestone), Size = seq(0, 3, 1, 1.5), Lifetime = range(0.18) }),
	stage("pillar", "PulseUp", {
		Color = tint(C.Milestone, C.PaleIce),
		Speed = range(14, 18),
		Size = seq(0, 2, 1, 1.4),
		Lifetime = range(0.6),
		EmitCount = 2,
		EmitDelay = 0.05,
	}),
	stage("motes", "Motes", { Color = tint(C.Milestone), EmitDelay = 0.2, EmitCount = 10, Lifetime = range(0.8, 1.1) }),
	stage("under", "Under", {}),
}, { sheetSize = 6 })

-- Station (W3)
add("Station", "RepPuff", 0.45, {
	stage("flash", "RepGlint", { Color = tint(WHITE), Size = seq(0, 1.4, 1, 0.6), Lifetime = range(0.12) }),
	stage(
		"puff",
		"Puff",
		{ Color = tint(WHITE), EmitCount = 2, Size = seq(0, 0.6, 1, 1.4), Lifetime = range(0.3, 0.4), EmitDelay = 0.03 }
	),
}, { sheetSize = 2 })
add("Station", "DismountShock", 0.9, {
	stage("flash", "Flash", { Color = tint(WHITE), Size = seq(0, 3, 1, 1.5), Lifetime = range(0.12) }),
	stage(
		"groundRing",
		"ShockRing",
		{ Color = tint(WHITE, C.PaleIce), Size = seq(0, 1.5, 1, 11), Lifetime = range(0.5), EmitDelay = 0.03 }
	),
	stage("sparks", "Streaks", {
		Color = tint(WHITE),
		SpreadAngle = Vector2.new(5, 180),
		EmissionDirection = Enum.NormalId.Front,
		Speed = range(22, 30),
		EmitCount = 10,
		Tier = 1,
		Fleck = false,
	}),
	stage("puff", "Dust", {
		Color = tint(C.Parchment),
		EmitCount = 4,
		Speed = range(4, 6),
		SpreadAngle = Vector2.new(80, 80),
		EmitDelay = 0.05,
		Tier = 2,
	}),
}, { sheetSize = 8 })

-- World (W5)
add("World", "VendorRing", 2.0, {
	stage("groundRing", "PulseRing", {
		Color = tint(C.PaleIce),
		Size = seq(0, 5, 0.5, 5.6, 1, 6),
		Transparency = seq(0, 1, 0.3, 0.45, 1, 1),
		Lifetime = range(1.8),
		LoopRate = 0.6,
	}),
}, { loop = true, sheetSize = 7 })

-- Collection (P4, P7, P8, P9)
local rarityLifetime = 0.7
for index, tier in Contract.Rarities do
	local hue = Contract.RarityColors[tier]
	local stages = {
		stage(
			"faceRing",
			"RingExpand",
			{ Color = tint(WHITE, hue), Size = seq(0, 2, 1, 2 * 1.75), Lifetime = range(0.3) }
		),
		stage("sparks", "StarSparks", {
			Color = tint(WHITE, hue),
			EmitCount = if index >= 3 then 8 else 4,
			Speed = range(8, 14),
			Tier = 1,
			Fleck = false,
			EmitDelay = 0.04,
		}),
	}
	-- Each step up adds a layer rather than only recolouring (catalog rarity escalation).
	if index >= 3 then
		table.insert(
			stages,
			stage(
				"faceRing",
				"SecondRing",
				{ Color = tint(hue), Size = seq(0, 1.6, 1, 4.2), Lifetime = range(0.36), EmitDelay = 0.08 }
			)
		)
	end
	if index >= 5 then
		table.insert(
			stages,
			stage("flash", "Halo", {
				Color = tint(hue, WHITE),
				Size = seq(0, 3.2, 1, 4.2),
				Transparency = seq(0, 0.4, 1, 1),
				Lifetime = range(0.5),
				EmitDelay = 0.05,
			})
		)
	end
	if index >= 6 then
		table.insert(
			stages,
			stage(
				"flash",
				"HotFlash",
				{ Color = tint(WHITE, C.Rust), Size = seq(0, 4.5, 1, 2), Lifetime = range(0.16) }
			)
		)
	end
	if index >= 7 then
		table.insert(
			stages,
			stage(
				"motes",
				"Orbit",
				{ Color = tint(hue, C.PaleIce), SpreadAngle = Vector2.new(180, 180), EmitCount = 12, EmitDelay = 0.1 }
			)
		)
	end
	table.insert(stages, stage("under", "Under", {}))
	add("Collection", "RarityRing_" .. tier, rarityLifetime, stages, { sheetSize = 4 })
end
add("Collection", "LegendaryRays", 1.3, {
	stage("sparks", "Rays", {
		Color = tint(C.Brass, C.Parchment),
		Size = seq(0, 1.2, 1, 0.8),
		Squash = seq(-3),
		Speed = range(1.5, 2.5),
		Drag = 0,
		Lifetime = range(1.0),
		Transparency = seq(0, 0.4, 0.3, 0.1, 1, 1),
		RotSpeed = range(0),
		EmitCount = 12,
		Tier = 1,
		Fleck = false,
	}),
	stage(
		"flash",
		"Glow",
		{ Color = tint(C.Brass), Size = seq(0, 3.5, 1, 4), Transparency = seq(0, 0.5, 1, 1), Lifetime = range(0.8) }
	),
	stage("under", "Under", {}),
}, { sheetSize = 6 })
add("Collection", "PlacementLand", 0.9, {
	stage(
		"groundRing",
		"FloorRing",
		{ Color = tint(C.PaleIce, C.SeaGreen), Size = seq(0, 1, 1, 4.5), Lifetime = range(0.4) }
	),
	stage(
		"motes",
		"RisingMotes",
		{ Color = tint(C.PaleIce), EmitDelay = 0.08, EmitCount = 10, Lifetime = range(0.6, 0.8) }
	),
	stage("under", "Under", {}),
}, { sheetSize = 4 })
add("Collection", "EvolveBurst", 1.3, {
	stage("implode", "Compression", { Color = tint(C.Power, WHITE) }),
	stage(
		"flash",
		"Flash",
		{ Color = tint(WHITE), Size = seq(0, 4.5, 1, 2.4), Lifetime = range(0.18), EmitDelay = 0.3 }
	),
	stage(
		"faceRing",
		"RevealRing",
		{ Color = tint(C.Power, C.PaleIce), Size = seq(0, 2, 1, 5), Lifetime = range(0.45), EmitDelay = 0.34 }
	),
	stage(
		"motes",
		"RevealMotes",
		{ Color = tint(C.Parchment, C.Power), EmitDelay = 0.36, EmitCount = 12, Lifetime = range(0.6, 0.9) }
	),
	stage("under", "Under", { Lifetime = range(0.5) }),
	stage("sparks", "Sparks", { Color = tint(WHITE, C.Power), EmitDelay = 0.3, EmitCount = 10 }),
}, { sheetSize = 5 })

-- Combat (L3, C1, C6)
add("Combat", "BossKOFlash", 0.6, {
	stage("groundRing", "KORing", { Color = tint(C.Brass, WHITE), Size = seq(0, 2, 1, 9), Lifetime = range(0.3) }),
	stage("flash", "Flash", { Color = tint(WHITE, C.Brass), Size = seq(0, 5, 1, 2.5), Lifetime = range(0.16) }),
	stage("under", "Under", {}),
	stage("sparks", "Sparks", { Color = tint(WHITE, C.Brass), EmitCount = 10 }),
}, { sheetSize = 8 })
add("Combat", "HitSpark", 0.35, {
	stage("flash", "Flash", { Color = tint(WHITE, C.Warning), Size = seq(0, 1.3, 1, 0.6), Lifetime = range(0.08) }),
	stage("sparks", "Sparks", {
		Color = tint(WHITE, C.Warning),
		EmitCount = 4,
		Speed = range(14, 20),
		SpreadAngle = Vector2.new(50, 50),
		Tier = 1,
		Fleck = true,
	}),
	stage("under", "Under", { Size = seq(0, 1, 1, 1.5), Lifetime = range(0.12) }),
}, { sheetSize = 2 })
add("Combat", "DeathBurst", 1.1, {
	stage("flash", "PaleFlash", { Color = tint(WHITE, C.PaleIce), Size = seq(0, 4, 1, 2), Lifetime = range(0.2) }),
	stage(
		"groundRing",
		"RingBurst",
		{ Color = tint(WHITE, C.PaleIce), Size = seq(0, 1.5, 1, 8), Lifetime = range(0.5), EmitDelay = 0.05 }
	),
	stage("motes", "Motes", { Color = tint(C.PaleIce), EmitDelay = 0.1, EmitCount = 12, Lifetime = range(0.7, 0.95) }),
	stage("under", "Under", {}),
}, { sheetSize = 5 })

VfxTemplates.Systems = SYSTEMS

-- ── Building ───────────────────────────────────────────────────────────────────────────────────

function VfxTemplates.Name(family: string, system: string): string
	return ("FB_%s_%s"):format(family, system)
end

-- Sheet layers for a system: { { spec, texture } }, fps, loop, bake state. An installed entry
-- (a table written by tools/niagara/install_feedback_sheets.py) lists its layers: Body (upright,
-- <System>.png) and optionally Ground (flat print, <System>_Ground.png), each with its stud size,
-- lift above the template pivot and orientation. In Studio with FeedbackVfxLocalSheets, every
-- layer reads rbxasset://textures/SuperheroPetFeedbackVFX/<file>.png; elsewhere it uses its id.
local function sheetFor(system: string)
	local entry = Sheets[system]
	local specs, fps, loop, installed
	if type(entry) == "table" then
		fps, loop, installed = entry.fps, entry.loop, true
		specs = entry.layers or { { key = "Body", file = system, id = entry.id } }
	else
		specs = { { key = "Body", file = system, id = entry } }
	end
	local useLocal = false
	-- The chest's approved take-04 uploads are available in Studio too.
	-- Local preview paths disappear when Studio installs a new version.
	local chest = system == "ChestBeam" or system == "ChestBurst" or system == "ChestOpen"
	if installed and not chest and RunService:IsStudio() then
		local net = ReplicatedStorage:FindFirstChild(Contract.Folder)
		useLocal = net ~= nil and net:GetAttribute("FeedbackVfxLocalSheets") == true
	end
	-- The local file is the same sheet as the upload, so Studio with the flag reads it first: it is
	-- always on disk, while a fresh upload serves nothing until moderation clears. Clear the flag
	-- in Studio to test the uploaded ids; live servers never set it.
	-- A long system chains several 16-cell sheets per layer (spec.chain); a layer counts only when
	-- every sheet in its chain has a texture.
	local layers, uploaded = {}, 0
	for _, spec in specs do
		local parts = { { file = spec.file or system, id = spec.id } }
		for _, part in spec.chain or {} do
			table.insert(parts, part)
		end
		local textures = {}
		for _, part in parts do
			if useLocal then
				table.insert(textures, ("rbxasset://textures/SuperheroPetFeedbackVFX/%s.png"):format(part.file))
			elseif type(part.id) == "string" and part.id ~= "" then
				table.insert(textures, part.id)
			end
		end
		if #textures == #parts then
			uploaded += if useLocal then 0 else 1
			table.insert(layers, { spec = spec, texture = textures[1], textures = textures })
		end
	end
	if uploaded == #specs and uploaded > 0 then
		return layers, fps or 30, loop, "baked"
	elseif useLocal and #layers == #specs and #layers > 0 then
		return layers, fps or 30, loop, "local"
	end
	return {}, nil, nil, "blocked"
end

-- Seconds a chained sheet outlives its handoff (one 30 fps frame plus margin).
local HANDOFF = 0.035

local SHEET_ORIENT = {
	flat = Enum.ParticleOrientation.VelocityPerpendicular,
	up = Enum.ParticleOrientation.FacingCameraWorldUp,
	face = Enum.ParticleOrientation.FacingCamera,
}

local function buildSystem(folder, row)
	local model = Instance.new("Model")
	model.Name = VfxTemplates.Name(row.family, row.system)
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(0.2, 0.2, 0.2)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanTouch = false
	root.CanQuery = false
	root.CastShadow = false
	root.Parent = model
	model.PrimaryPart = root
	local emit = Instance.new("Attachment")
	emit.Name = "Emit"
	emit.Parent = root
	local lifetime = row.lifetime
	local layers, fps, loop, bake = sheetFor(row.system)
	if #layers == 0 then
		-- No Niagara sheet: the Roblox placeholder plays the catalog stage timing.
		for _, item in row.stages do
			emitter(emit, item.name, item.props)
			local delay = item.props.EmitDelay or 0
			local life = item.props.Lifetime or range(0.3)
			lifetime = math.max(lifetime, delay + life.Max)
		end
	end
	for _, layer in layers do
		-- The Niagara take carries every stage, so it replaces the placeholder emitters. Each layer
		-- is a run of Tier-1 Grid4x4 flipbooks on its own attachment (Ground lies on the floor, Body
		-- stands). Sheet k of a one-shot is emitted (k - 1) passes late so the run plays back to back;
		-- a looping chain is cycled by SetLooping instead of the emitter Rate.
		local spec = layer.spec
		local pass = 16 / fps -- one pass of a 16-cell sheet
		local count = #layer.textures
		local looping = row.loop or loop
		local key = spec.key or "Body"
		local flat = spec.orient == "flat"
		local holder = Instance.new("Attachment")
		holder.Name = "Sheet" .. key
		holder.Position = Vector3.new(0, spec.lift or 0, 0)
		holder.Parent = root
		for k, texture in layer.textures do
			local name = "NiagaraSheet" .. key .. (if k > 1 then "_" .. k else "")
			-- The next sheet is emitted on the first Heartbeat after its moment (measured 3-11 ms late
			-- at 60 fps), so a sheet that hands over lives HANDOFF longer and fades over that tail:
			-- the two overlap instead of leaving an empty frame. The 16 cells stretch by under 6%.
			local handsOver = count > 1 and (looping or k < count)
			local life = if handsOver then pass + HANDOFF else pass
			local sheet = emitter(holder, name, {
				Texture = texture,
				Size = seq(spec.size or row.sheetSize or 4),
				Transparency = if handsOver then seq(0, 0, 1 - HANDOFF / life, 0, 1, 1) else seq(0),
				Lifetime = range(life),
				LightEmission = if flat then 0.2 else 0.4,
				Brightness = 1.1,
				ZOffset = if flat then 0.2 else 0.6,
				Orientation = SHEET_ORIENT[spec.orient or "up"] or SHEET_ORIENT.up,
				EmissionDirection = Enum.NormalId.Top,
				Speed = if flat then range(0.01) else nil,
				EmitDelay = if looping then nil else (k - 1) * pass,
				LoopRate = if looping and count == 1 then 1 / pass else nil,
				Stage = name,
			})
			sheet.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
			sheet.FlipbookMode = if looping and count == 1
				then Enum.ParticleFlipbookMode.Loop
				else Enum.ParticleFlipbookMode.OneShot
			sheet.FlipbookFramerate = NumberRange.new(fps)
			sheet:SetAttribute("Flipbook", true)
			if looping and count > 1 then
				sheet:SetAttribute("ChainLoop", true)
				sheet:SetAttribute("ChainIndex", k)
				sheet:SetAttribute("ChainPeriod", pass)
			end
		end
		lifetime = math.max(lifetime, count * pass)
	end
	model:SetAttribute("Lifetime", lifetime)
	model:SetAttribute("NiagaraSystem", ("/Game/FeedbackVFX/%s/NS_%s"):format(row.family, row.system))
	model:SetAttribute("NiagaraBake", bake)
	model:SetAttribute("Family", row.family)
	model:SetAttribute("System", row.system)
	if row.loop then
		model:SetAttribute("Loop", true)
	end
	model.Parent = folder
	return model
end

-- Build every missing template into ReplicatedStorage.FeedbackVFX (hand-tuned ones are kept).
function VfxTemplates.Ensure()
	local folder = ReplicatedStorage:FindFirstChild(FOLDER)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = FOLDER
		folder:SetAttribute("Source", "src/client/feedback/VfxTemplates.luau")
		folder.Parent = ReplicatedStorage
	end
	for _, row in SYSTEMS do
		if not folder:FindFirstChild(VfxTemplates.Name(row.family, row.system)) then
			buildSystem(folder, row)
		end
	end
	return folder
end

-- Edit-mode authoring entry point: replaces ReplicatedStorage.FeedbackVFX.
function VfxTemplates.Build(parent)
	parent = parent or ReplicatedStorage
	local existing = parent:FindFirstChild(FOLDER)
	if existing then
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = FOLDER
	folder:SetAttribute("Source", "src/client/feedback/VfxTemplates.luau")
	for _, row in SYSTEMS do
		buildSystem(folder, row)
	end
	folder.Parent = parent
	return folder
end

-- Template names with their bake state, for review logs.
function VfxTemplates.Report()
	local result = {}
	for _, row in SYSTEMS do
		local _, _, _, bake = sheetFor(row.system)
		table.insert(result, { name = VfxTemplates.Name(row.family, row.system), bake = bake })
	end
	return result
end

-- Chained loop sheets (ChainLoop) are emitted in turn, one pass each, by a cycle per model; the
-- token stops a cycle when the loop is turned off or the pooled model starts another one.
local chainTokens = setmetatable({}, { __mode = "k" })

local function cycleChain(handle, model, groups, period: number, q: number)
	local token = (chainTokens[model] or 0) + 1
	chainTokens[model] = token
	task.spawn(function()
		local start = os.clock()
		local step = 0
		while chainTokens[model] == token and handle:Alive() do
			for _, item in groups[step % #groups + 1] do
				if (item:GetAttribute("Tier") or 1) <= q then
					item:Emit(1)
				end
			end
			step += 1
			local wait = start + step * period - os.clock()
			if wait < -period then
				-- After a hitch, restart the beat instead of firing the missed passes at once.
				start = os.clock() - step * period
				wait = 0
			end
			task.wait(math.max(0, wait))
		end
	end)
end

-- Start or stop a loop template played with { manual = true }. Respects the emitter Tier.
function VfxTemplates.SetLooping(handle, on: boolean, quality: number?)
	if not (handle and handle:Alive()) then
		return
	end
	local q = quality or 3
	local model = handle:Model()
	local chains = {} -- [attachment] = { sheets sorted by ChainIndex }
	for _, item in model:GetDescendants() do
		if item:IsA("ParticleEmitter") and item:GetAttribute("ChainLoop") then
			chains[item.Parent] = chains[item.Parent] or {}
			table.insert(chains[item.Parent], item)
		elseif item:IsA("ParticleEmitter") and item:GetAttribute("LoopRate") then
			local tier = item:GetAttribute("Tier") or 1
			local rate = item:GetAttribute("LoopRate")
			item.Rate = if q == 2 then rate * 0.5 else rate
			item.Enabled = on and tier <= q
		end
	end
	chainTokens[model] = (chainTokens[model] or 0) + 1 -- stops any running cycle on this model
	if on then
		for _, sheets in chains do
			table.sort(sheets, function(a, b)
				return a:GetAttribute("ChainIndex") < b:GetAttribute("ChainIndex")
			end)
		end
		-- One cycle per model: every layer's sheet k is emitted together so Ground and Body agree.
		local first = next(chains)
		if first then
			local layered = {}
			for _, sheets in chains do
				table.insert(layered, sheets)
			end
			local period = chains[first][1]:GetAttribute("ChainPeriod")
			local steps = #chains[first]
			local merged = {}
			for k = 1, steps do
				merged[k] = {}
				for _, sheets in layered do
					if sheets[k] then
						table.insert(merged[k], sheets[k])
					end
				end
			end
			cycleChain(handle, model, merged, period, q)
		end
	end
end

return VfxTemplates
