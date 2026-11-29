--!strict
-- Equipped aura and trail visuals on every avatar (build/03 restyle; phase 16 "Cosmetic visual stack").
--
-- Every texture is a Niagara bake (tools/niagara/cosmetic_niagara.py) in Shared.CosmeticArt: 64-frame OneShot
-- flipbooks (8x8 at 1024², one simulated element per particle life, so the frames spread over Lifetime) and
-- 1024-wide ribbon strips. The look comes from stacking many small simulated elements around the body, each
-- layer with its own job, rather than one big sprite:
--
--   aura   Ring      ring_<id> laid flat under the feet (VelocityPerpendicular), two overlapping at a time
--          Under     shared smoke tinted dark, normal blend, behind the body: holds the aura on bright ground
--          Glow      shared glow, additive, behind the body
--          Flames    body_<id> from the torso volume, locked to the body, behind it
--          Limbs     body_<id> from every arm and leg volume, locked (DevForum "Feedback on first aura": per-limb
--                    emitters with LockedToPart so the aura follows the animation)
--          Front     body_<id>, small and translucent in front so the avatar stays readable
--          Wisps     shared wisp, not locked, so moving sheds a wake (same thread: a separate unlocked emitter)
--          Accent    the motif's shared element (sparkles, shards, bolts, bubbles, smoke)
--          Comets    orbiting attachments carrying short comet Trails and sparkle dust (orbit-with-trail rings)
--          Light     a tinted PointLight
--   trail  Ribbon    the trail's strip on a vertical band behind the hips, capped by Trail.MaxLength
--          Glow      a wider additive band (shared glow strip)
--          Core      a thin hot line (shared core strip)
--          Accent    the trail's shared element shed while running; higher tiers add rising wisps
--
-- Rarity scales density and the comet count; Reduced Effects and lower effect quality cut particle counts,
-- never layers. Other players' gear follows "Others' Trails & Auras" and hides beyond OTHER_RANGE studs.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Progression = require(Shared:WaitForChild("Progression"))
local Art = require(Shared:WaitForChild("CosmeticArt"))
local Settings = require(script.Parent.Parent.feedback.Settings)
-- Until the layered bake is uploaded these tables are absent; emitters then stay blank instead of erroring.
local AuraBody: { [string]: string } = (Art :: any).AuraBody or {}
local AuraRing: { [string]: string } = (Art :: any).AuraRing or {}
local Fx: { [string]: string } = (Art :: any).Fx or {}
local Strip: { [string]: string } = (Art :: any).Strip or {}

local GearFx = {}
local player = Players.LocalPlayer

local OTHER_RANGE = 140 -- proposal: other avatars' gear hides beyond this camera distance (studs)
local TIER = { Common = 1, Uncommon = 2, Rare = 3, Epic = 4, Legendary = 5, Mythic = 6, God = 7, Secret = 8, Cosmic = 9 }

-- Accent element per aura and trail (shared white flipbooks, tinted here). Must match the bake's motifs.
local AURA_ACCENT = {
	A01 = "sparkle", A02 = "wisp", A03 = "shard", A04 = "sparkle", A05 = "bolt", A06 = "sparkle", A07 = "sparkle",
	A08 = "bubble", A09 = "smoke", A10 = "shard", A11 = "sparkle", A12 = "sparkle", A13 = "wisp", A14 = "sparkle",
}
local TRAIL_ACCENT = {
	T01 = "smoke", T02 = "sparkle", T03 = "bubble", T04 = "sparkle", T05 = "shard", T06 = "bubble", T07 = "sparkle",
	T08 = "sparkle", T09 = "sparkle", T10 = "wisp", T11 = "sparkle", T12 = "sparkle", T13 = "bolt", T14 = "sparkle",
}
-- Per-aura body adjustments from the Play check (2026-11-28): Volt's bolts are large, busy and near white, so
-- they emit at about half the rate and are tinted toward the item's yellow.
local BODY_STYLE: { [string]: { rate: number, tint: Color3? } } = {
	A05 = { rate = 0.5, tint = Color3.fromHex("FFE36B") },
}
-- Baked life of each shared element (seconds): the OneShot flipbook plays over the particle's Lifetime.
local FX_LIFE = { glow = 1.2, sparkle = 0.6, smoke = 1.4, wisp = 0.7, bolt = 0.35, shard = 0.8, bubble = 1.0 }
local FX_SIZE = { sparkle = 1.1, smoke = 1.6, wisp = 2.4, bolt = 3.2, shard = 1.5, bubble = 1.1, glow = 3 }

local LIMBS = {
	"LeftUpperArm", "RightUpperArm", "LeftLowerArm", "RightLowerArm",
	"LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg",
	"Left Arm", "Right Arm", "Left Leg", "Right Leg", -- R6
}

-- ── Helpers ─────────────────────────────────────────────────────────────────────────────────────

local function colors(a: Color3, b: Color3): ColorSequence
	return ColorSequence.new({ ColorSequenceKeypoint.new(0, a), ColorSequenceKeypoint.new(1, b) })
end

local function curve(points: { { number } }): NumberSequence
	local keys = {}
	for _, p in points do
		table.insert(keys, NumberSequenceKeypoint.new(p[1], p[2], p[3] or 0))
	end
	return NumberSequence.new(keys)
end

local function density(row: Progression.Gear): number
	local quality = Settings.Quality()
	local scale = if quality >= 3 then 1 elseif quality == 2 then 0.6 else 0.4
	return scale * (0.76 + (TIER[row.rarity] or 1) * 0.06)
end

-- A OneShot flipbook emitter: one baked element per particle life.
local function element(parent: Instance, name: string, texture: string, life: NumberRange): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = name
	e.Texture = texture
	e.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8
	e.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	e.FlipbookStartRandom = false
	e.Lifetime = life
	e.LightInfluence = 0
	e.Brightness = 1
	e.Speed = NumberRange.new(0)
	e.Rotation = NumberRange.new(-6, 6)
	e.Parent = parent
	return e
end

local function attachment(parent: BasePart, name: string, position: Vector3): Attachment
	local a = Instance.new("Attachment")
	a.Name = name
	a.Position = position
	a.Parent = parent
	return a
end

local function footOffset(character: Model, root: BasePart): number
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local hip = if humanoid then humanoid.HipHeight else 2
	return -(root.Size.Y / 2 + hip) + 0.08
end

-- ── Aura ────────────────────────────────────────────────────────────────────────────────────────

type Comet = { a0: Attachment, a1: Attachment, phase: number, speed: number, tilt: CFrame, radius: number }

type Gear = {
	character: Model?,
	trailId: string?,
	auraId: string?,
	owner: Player,
	folder: Folder?,
	extras: { Instance },
	comets: { Comet },
	movers: { ParticleEmitter },
	gated: { Instance },
	root: BasePart?,
	hidden: boolean,
}
local gear: { [Player]: Gear } = {}

local function own(state: Gear, instance: Instance): Instance
	table.insert(state.extras, instance)
	return instance
end

local function buildAura(state: Gear, folder: Folder, character: Model, root: BasePart, row: Progression.Gear)
	local light, deep = row.colors[1], row.colors[2]
	local n = density(row)
	local tier = TIER[row.rarity] or 1
	local body = AuraBody[row.id] or ""
	local style = BODY_STYLE[row.id]
	local bodyRate = if style then style.rate else 1
	local function styleBody(e: ParticleEmitter)
		e.Rate *= bodyRate
		if style and style.tint then
			e.Color = ColorSequence.new(style.tint)
		end
	end
	local feet = own(state, attachment(root, "GearAuraFeet", Vector3.new(0, footOffset(character, root), 0))) :: Attachment
	local center = own(state, attachment(root, "GearAuraCenter", Vector3.new(0, -0.3, 0))) :: Attachment

	-- Ring: flat under the feet, two overlapping; the bake already orbits motes and comets around it.
	local ring = own(state, element(feet, "GearAuraRing", AuraRing[row.id] or "", NumberRange.new(1.6))) :: ParticleEmitter
	ring.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
	ring.EmissionDirection = Enum.NormalId.Top
	ring.Speed = NumberRange.new(0.01)
	ring.Rate = 1.25
	ring.Size = NumberSequence.new(7.6)
	ring.Rotation = NumberRange.new(0, 360)
	ring.LightEmission = 0.55
	ring.LockedToPart = true
	ring:Emit(1)

	-- Under: dark smoke behind the body, normal blend, so additive layers hold on grass, sand and snow.
	local under = own(state, element(root, "GearAuraUnder", Fx.smoke or "", NumberRange.new(1.2, 1.4))) :: ParticleEmitter
	under.Shape = Enum.ParticleEmitterShape.Box
	under.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	under.Rate = 7 * n
	under.Size = curve({ { 0, 3.8, 0.5 }, { 1, 5.2, 0.5 } })
	under.Color = colors(deep:Lerp(Color3.new(), 0.6), deep:Lerp(Color3.new(), 0.75))
	under.Transparency = NumberSequence.new(0.15)
	under.LightEmission = 0
	under.Speed = NumberRange.new(0.3, 0.8)
	under.EmissionDirection = Enum.NormalId.Top
	under.RotSpeed = NumberRange.new(-20, 20)
	under.Rotation = NumberRange.new(0, 360)
	under.ZOffset = -1.6
	under.LockedToPart = true

	-- Glow: a soft tinted bloom behind the avatar.
	local glow = own(state, element(center, "GearAuraGlow", Fx.glow or "", NumberRange.new(1.2))) :: ParticleEmitter
	glow.Rate = 1.7
	glow.Size = NumberSequence.new(7)
	glow.Color = colors(deep, light)
	glow.Transparency = NumberSequence.new(0.7)
	glow.LightEmission = 1
	glow.ZOffset = -2
	glow.Rotation = NumberRange.new(0, 360)
	glow.LockedToPart = true
	glow:Emit(1)

	-- Flames from the torso volume, behind the body.
	local flames = own(state, element(root, "GearAuraFlames", body, NumberRange.new(0.9, 1.1))) :: ParticleEmitter
	flames.Shape = Enum.ParticleEmitterShape.Box
	flames.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	flames.Rate = 16 * n
	flames.Size = curve({ { 0, 5.0, 0.7 }, { 1, 5.0, 0.7 } })
	flames.Speed = NumberRange.new(0.6, 1.4)
	flames.EmissionDirection = Enum.NormalId.Top
	flames.SpreadAngle = Vector2.new(8, 8)
	flames.Acceleration = Vector3.new(0, 1.5, 0)
	flames.LightEmission = 0.35 -- low enough that the licks keep their colour on bright grass and sand
	flames.ZOffset = -0.9
	flames.LockedToPart = true
	styleBody(flames)

	-- Limbs: smaller licks from every arm and leg so the aura follows the run and attack animations.
	for _, limbName in LIMBS do
		local limb = character:FindFirstChild(limbName)
		if limb and limb:IsA("BasePart") then
			local lick = own(state, element(limb, "GearAuraLimb", body, NumberRange.new(0.8, 1.0))) :: ParticleEmitter
			lick.Shape = Enum.ParticleEmitterShape.Box
			lick.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
			lick.Rate = (if limbName:find("Lower") then 2.6 else 3.6) * n
			lick.Size = curve({ { 0, 2.9, 0.5 }, { 1, 2.9, 0.5 } })
			lick.Speed = NumberRange.new(0.4, 1.0)
			lick.EmissionDirection = Enum.NormalId.Top
			lick.LightEmission = 0.35
			lick.ZOffset = -0.4
			lick.LockedToPart = true
			styleBody(lick)
		end
	end

	-- Front: a few small translucent licks in front of the body.
	local chest = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso") or root
	if chest:IsA("BasePart") then
		local front = own(state, element(chest, "GearAuraFront", body, NumberRange.new(0.8, 1.0))) :: ParticleEmitter
		front.Shape = Enum.ParticleEmitterShape.Box
		front.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		front.Rate = 3.5 * n
		front.Size = curve({ { 0, 2.5, 0.4 }, { 1, 2.5, 0.4 } })
		front.Speed = NumberRange.new(0.4, 1.0)
		front.EmissionDirection = Enum.NormalId.Top
		front.Transparency = NumberSequence.new(0.35)
		front.LightEmission = 0.5
		front.ZOffset = 0.6
		front.LockedToPart = true
		styleBody(front)
	end

	-- Wisps: rising traces that are left behind while moving.
	local wisps = own(state, element(root, "GearAuraWisps", Fx.wisp or "", NumberRange.new(0.7))) :: ParticleEmitter
	wisps.Shape = Enum.ParticleEmitterShape.Box
	wisps.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	wisps.Rate = 3 * n
	wisps.Size = curve({ { 0, 2.6, 0.5 }, { 1, 2.6, 0.5 } })
	wisps.Orientation = Enum.ParticleOrientation.FacingCameraWorldUp
	wisps.Rotation = NumberRange.new(0)
	wisps.Speed = NumberRange.new(2, 4)
	wisps.EmissionDirection = Enum.NormalId.Top
	wisps.Color = colors(light, deep)
	wisps.LightEmission = 1
	wisps.ZOffset = -0.5

	-- Accent: the motif's element around the body.
	local accentName = AURA_ACCENT[row.id] or "sparkle"
	local accentLife = FX_LIFE[accentName]
	local accent = own(state, element(root, "GearAuraAccent", Fx[accentName] or "",
		NumberRange.new(accentLife * 0.9, accentLife * 1.1))) :: ParticleEmitter
	accent.Shape = Enum.ParticleEmitterShape.Box
	accent.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	accent.Rate = (if accentName == "bolt" then 2.5 elseif accentName == "smoke" then 3 else 4.5) * n
	accent.Size = curve({ { 0, FX_SIZE[accentName], 0.3 }, { 1, FX_SIZE[accentName], 0.3 } })
	accent.Speed = if accentName == "bolt" then NumberRange.new(0) else NumberRange.new(1, 2.5)
	accent.SpreadAngle = Vector2.new(180, 180)
	accent.Rotation = if accentName == "bolt" then NumberRange.new(-40, 40) else NumberRange.new(0, 360)
	accent.Color = colors(light, deep)
	accent.LightEmission = if accentName == "smoke" then 0.2 else 1
	accent.LockedToPart = accentName == "bolt"
	accent.ZOffset = 0.2

	-- Comets: tilted orbits with short trails (one per two rarity tiers, up to three).
	local count = math.clamp(math.ceil(tier / 3), 1, 3)
	for i = 1, count do
		local a0 = own(state, attachment(root, "GearComet" .. i .. "A", Vector3.zero)) :: Attachment
		local a1 = own(state, attachment(root, "GearComet" .. i .. "B", Vector3.zero)) :: Attachment
		local streak = Instance.new("Trail")
		streak.Name = "GearAuraComet"
		streak.Attachment0, streak.Attachment1 = a0, a1
		streak.Texture = Strip.comet or ""
		streak.TextureMode = Enum.TextureMode.Stretch
		streak.Lifetime = 0.42
		streak.MaxLength = 7
		streak.MinLength = 0.05
		streak.FaceCamera = true
		streak.LightEmission = 1
		streak.LightInfluence = 0
		streak.Color = colors(light, deep)
		streak.Transparency = curve({ { 0, 0 }, { 0.6, 0.35 }, { 1, 1 } })
		streak.WidthScale = curve({ { 0, 1 }, { 1, 0.15 } })
		streak.Parent = folder
		local dust = own(state, element(a0, "GearCometDust", Fx.sparkle or "", NumberRange.new(0.5, 0.7))) :: ParticleEmitter
		dust.Rate = 9 * n
		dust.Size = curve({ { 0, 0.55, 0.15 }, { 1, 0.55, 0.15 } })
		dust.Color = colors(Color3.new(1, 1, 1), light)
		dust.LightEmission = 1
		dust.Speed = NumberRange.new(0.2, 0.6)
		dust.SpreadAngle = Vector2.new(180, 180)
		dust.Rotation = NumberRange.new(0, 360)
		local tilt = CFrame.Angles(math.rad(18 + 22 * (i - 1)), math.rad(120 * (i - 1)), math.rad(-14 + 12 * i))
		table.insert(state.comets, {
			a0 = a0,
			a1 = a1,
			phase = (i - 1) * math.pi * 2 / count,
			speed = 3.0 + 0.5 * i,
			tilt = tilt,
			radius = 2.5 + 0.25 * (i - 1),
		})
	end

	local lamp = own(state, Instance.new("PointLight")) :: PointLight
	lamp.Name = "GearAuraLight"
	lamp.Color = light
	lamp.Range = 7 + tier * 0.3
	lamp.Brightness = 0.55 + tier * 0.07 -- Play check: 0.12 per tier tinted Cosmic avatars solid pink
	lamp.Shadows = false
	lamp.Parent = root

	for _, item in state.extras do
		if item:IsA("ParticleEmitter") or item:IsA("PointLight") then
			table.insert(state.gated, item)
		end
	end
end

-- ── Trail ───────────────────────────────────────────────────────────────────────────────────────

local function band(state: Gear, root: BasePart, name: string, half: number): (Attachment, Attachment)
	local top = own(state, attachment(root, name .. "Top", Vector3.new(0, half, 0.5))) :: Attachment
	local bottom = own(state, attachment(root, name .. "Bottom", Vector3.new(0, -half, 0.5))) :: Attachment
	return top, bottom
end

local function ribbon(folder: Folder, name: string, a0: Attachment, a1: Attachment, texture: string): Trail
	local t = Instance.new("Trail")
	t.Name = name
	t.Attachment0, t.Attachment1 = a0, a1
	t.Texture = texture
	t.TextureMode = Enum.TextureMode.Stretch
	t.TextureLength = 1
	t.MinLength = 0.05
	t.FaceCamera = true -- reads from the high follow camera (trails docs; Play check 2026-11-28)
	t.LightInfluence = 0
	t.Parent = folder
	return t
end

local function buildTrail(state: Gear, folder: Folder, character: Model, root: BasePart, row: Progression.Gear)
	local light, deep = row.colors[1], row.colors[2]
	local n = density(row)
	local tier = TIER[row.rarity] or 1

	local mainTop, mainBottom = band(state, root, "GearTrail", 1.4)
	local main = ribbon(folder, "GearTrail", mainTop, mainBottom, Art.Trail[row.id] or "")
	main.Lifetime = 0.6
	main.MaxLength = 16 -- caps the ribbon at any speed (Trail.MaxLength, studs)
	main.LightEmission = 0.12 -- mostly normal blend so the ribbon keeps its colour on bright ground
	main.Brightness = 1.6
	main.Color = colors(Color3.new(1, 1, 1), Color3.new(1, 1, 1))
	main.Transparency = curve({ { 0, 0 }, { 0.7, 0.1 }, { 1, 1 } })
	main.WidthScale = curve({ { 0, 1 }, { 1, 0.35 } })

	local glowTop, glowBottom = band(state, root, "GearTrailGlow", 2.0)
	local glow = ribbon(folder, "GearTrailGlow", glowTop, glowBottom, Strip.glow or "")
	glow.Lifetime = 0.45
	glow.MaxLength = 11
	glow.LightEmission = 0.3
	glow.Color = colors(deep, deep:Lerp(Color3.new(), 0.25))
	glow.Transparency = curve({ { 0, 0.3 }, { 1, 1 } })
	glow.WidthScale = curve({ { 0, 1 }, { 1, 0.5 } })

	local coreTop, coreBottom = band(state, root, "GearTrailCore", 0.32)
	local core = ribbon(folder, "GearTrailCore", coreTop, coreBottom, Strip.core or "")
	core.Lifetime = 0.32
	core.MaxLength = 8
	core.LightEmission = 0.6
	core.Color = colors(Color3.new(1, 1, 1), light)
	core.Transparency = curve({ { 0, 0 }, { 1, 1 } })
	core.WidthScale = curve({ { 0, 1 }, { 1, 0.2 } })

	-- Accent shed while running (enabled from the root's speed each frame).
	local accentName = TRAIL_ACCENT[row.id] or "sparkle"
	local life = FX_LIFE[accentName]
	local accent = own(state, element(root, "GearTrailAccent", Fx[accentName] or "",
		NumberRange.new(life * 0.9, life * 1.1))) :: ParticleEmitter
	accent.Shape = Enum.ParticleEmitterShape.Box
	accent.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	accent.Rate = (if accentName == "bolt" then 4 else 10) * n
	accent.Size = curve({ { 0, FX_SIZE[accentName] * 0.8, 0.25 }, { 1, FX_SIZE[accentName] * 0.8, 0.25 } })
	accent.Speed = NumberRange.new(0.5, 1.5)
	accent.SpreadAngle = Vector2.new(60, 60)
	accent.EmissionDirection = Enum.NormalId.Back
	accent.Rotation = NumberRange.new(0, 360)
	accent.Color = colors(light, deep)
	accent.LightEmission = if accentName == "smoke" then 0.3 else 1
	accent.Enabled = false
	table.insert(state.movers, accent)
	if tier >= 5 then
		local feet = own(state, attachment(root, "GearTrailFeet", Vector3.new(0, footOffset(character, root) + 0.4, 0.3))) :: Attachment
		local rise = own(state, element(feet, "GearTrailWisps", Fx.wisp or "", NumberRange.new(0.7))) :: ParticleEmitter
		rise.Rate = 6 * n
		rise.Size = curve({ { 0, 2.2, 0.4 }, { 1, 2.2, 0.4 } })
		rise.Orientation = Enum.ParticleOrientation.FacingCameraWorldUp
		rise.Rotation = NumberRange.new(0)
		rise.Speed = NumberRange.new(1, 2)
		rise.EmissionDirection = Enum.NormalId.Top
		rise.Color = colors(light, deep)
		rise.LightEmission = 1
		rise.Enabled = false
		table.insert(state.movers, rise)
	end
	for _, item in state.extras do
		if item:IsA("ParticleEmitter") and not table.find(state.gated, item) then
			table.insert(state.gated, item)
		end
	end
end

-- ── Lifecycle ───────────────────────────────────────────────────────────────────────────────────

local function clear(state: Gear)
	if state.folder then
		state.folder:Destroy()
	end
	for _, item in state.extras do
		item:Destroy()
	end
	state.folder, state.root = nil, nil
	state.extras, state.comets, state.movers, state.gated = {}, {}, {}, {}
	state.hidden = false
end

local function visible(owner: Player): boolean
	return owner == player or Settings.Get("SettingOthersCosmetics") ~= false
end

local function refresh(owner: Player)
	local state = gear[owner]
	if not state then
		return
	end
	local character = owner.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local trailId = owner:GetAttribute("TrailEquipped")
	local auraId = owner:GetAttribute("AuraEquipped")
	local show = visible(owner)
	if
		state.folder
		and state.character == character
		and state.trailId == trailId
		and state.auraId == auraId
		and (state.folder.Parent ~= nil) == show
	then
		return
	end
	clear(state)
	state.character, state.trailId, state.auraId = character, trailId, auraId
	if not show or not character or not root or not root:IsA("BasePart") or (trailId == nil and auraId == nil) then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "EquippedGear"
	local trail = if type(trailId) == "string" then Progression.TrailById[trailId] else nil
	local aura = if type(auraId) == "string" then Progression.AuraById[auraId] else nil
	if aura then
		buildAura(state, folder, character, root, aura)
	end
	if trail then
		buildTrail(state, folder, character, root, trail)
	end
	state.root = root
	folder.Parent = character
	state.folder = folder
end

local function track(owner: Player)
	if gear[owner] then
		return
	end
	gear[owner] = {
		owner = owner,
		extras = {},
		comets = {},
		movers = {},
		gated = {},
		hidden = false,
	}
	local function update()
		task.defer(refresh, owner)
	end
	owner:GetAttributeChangedSignal("TrailEquipped"):Connect(update)
	owner:GetAttributeChangedSignal("AuraEquipped"):Connect(update)
	owner.CharacterAdded:Connect(function(character)
		character:WaitForChild("HumanoidRootPart", 10)
		update()
	end)
	update()
end

local clock = 0
local cull = 0
local function step(dt: number)
	clock += dt
	cull += dt
	local camera = workspace.CurrentCamera
	local checkRange = cull >= 0.5
	if checkRange then
		cull = 0
	end
	for owner, state in gear do
		if owner.Parent ~= Players then
			clear(state)
			gear[owner] = nil
			continue
		end
		local root = state.root
		if not root or not root.Parent then
			continue
		end
		if checkRange and owner ~= player and camera then
			local far = (camera.CFrame.Position - root.Position).Magnitude > OTHER_RANGE
			if far ~= state.hidden then
				state.hidden = far
				for _, item in state.gated do
					(item :: any).Enabled = not far
				end
				local folder = state.folder
				if folder then
					for _, t in folder:GetChildren() do
						if t:IsA("Trail") then
							t.Enabled = not far
						end
					end
				end
			end
		end
		if state.hidden then
			continue
		end
		local moving = root.AssemblyLinearVelocity.Magnitude > 6
		for _, mover in state.movers do
			mover.Enabled = moving
		end
		for _, comet in state.comets do
			local angle = comet.phase + clock * comet.speed
			local offset = comet.tilt * Vector3.new(math.cos(angle) * comet.radius, 0, math.sin(angle) * comet.radius)
			local up = comet.tilt.UpVector * 0.16
			comet.a0.Position = Vector3.new(0, -0.2, 0) + offset + up
			comet.a1.Position = Vector3.new(0, -0.2, 0) + offset - up
		end
	end
end

function GearFx.Start()
	Players.PlayerAdded:Connect(track)
	for _, owner in Players:GetPlayers() do
		track(owner)
	end
	-- Quality, Reduced Effects and the others' cosmetics toggle change counts or visibility: rebuild.
	Settings.Changed:Connect(function()
		for owner, state in gear do
			clear(state)
			state.character = nil
			refresh(owner)
		end
	end)
	RunService.Heartbeat:Connect(step)
end

return GearFx
