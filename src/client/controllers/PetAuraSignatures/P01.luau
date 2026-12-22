--!nonstrict
-- P01 Quasar Red Panda: signature module for its tier IV aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/P01.md (rows arrive from PetAuraCatalog).
--
-- Placed here:
--   row 1   the MK.SpiralDisc lies on the floor in dark under CU.GalaxyArms (baked in colour, played white); both
--           turn once in 14 s. The disc is 2R across: the sheet's 1R is a radius
--   row 5   star motes inside the mist (the torso box)
--   row 6   star motes on the tail tip and two ear points over the head (the rig has no ear bones)
--   row 7   in front of the chest
--   row 8   the core between the forepaws, bobbing
--   row 9   the accretion disc round the core, tilted 30 degrees and turning once in 3 s, dark with a main inner
--           edge (a second, smaller annulus)
--   row 10  two jets (TX.Loop beams) along the disc axis, both ways
--   row 11  the gem circles the ringed tail
--   row 12  the two eye glints
-- The beat (8 s): the core shrinks to a point and a ring pulls in (0.6 s); the jets fire to 2H and the disc flares
-- with BT.Flash (1.0 s); the disc relaxes and the mist drifts back (1.2 s).
local Kit = require(script.Parent.AuraKit)

local Sig = {}

local UP = Vector3.yAxis
local TILT = math.rad(30)
local SCROLL = 3
local TURN = 14

Sig.skip = { [8] = true, [9] = true, [10] = true }

local function bone(ctx, name)
	local skin = ctx.model.PrimaryPart
	local b = skin and skin:FindFirstChild(name, true)
	return if b and b:IsA("Bone") then b else nil
end

local function at(ctx, b, name, p: Vector3)
	if b then
		return Kit.boneAttachment(ctx, b, name, p - Kit.rest(ctx, b))
	end
	return Kit.pivotAttachment(ctx, name, p)
end

local function meshItem(ctx, rowIndex, partId, sizeStuds, opacity, colour, material)
	local entry = ctx.mesh(partId)
	if not entry then
		return nil
	end
	local item = ctx.register(rowIndex, "mesh", nil, {
		site = ctx.bodyBox,
		size = entry.nativeSize * sizeStuds,
		opacity = opacity or 1,
		mover = "MV.Lock",
		state = {},
	})
	Kit.absolute(ctx, item)
	ctx.withMesh(partId:match("^%u+%.(.+)$"), entry.meshId, function(m)
		m.Name = ("Aura%02d_%s"):format(rowIndex, (partId:gsub("%.", "")))
		m.Size = item.size
		m.Color = colour
		m.Material = material or Enum.Material.SmoothPlastic
		m.Transparency = 1
		m.Anchored = true
		m.CanCollide, m.CanQuery, m.CanTouch, m.CastShadow = false, false, false, false
		m.Massless = true
		m.Parent = ctx.folder
		item.instance = m
	end)
	return item
end

function Sig.prepare(ctx)
	local d = ctx.data
	local H, W, L = ctx.H, ctx.W, ctx.L
	local lo, hi = Kit.bounds(ctx)
	d.lo, d.hi = lo, hi
	local head, body = bone(ctx, "Head"), bone(ctx, "Body")
	local h = if head then Kit.rest(ctx, head) else Vector3.new(0, 0.65 * H, -0.25 * L)
	local b = if body then Kit.rest(ctx, body) else Vector3.new(0, 0.4 * H, 0)

	ctx.sites[5] = { ctx.bodyBox }
	local tail = bone(ctx, "TailArc") or bone(ctx, "TailBase")
	local limbs = {}
	if tail then
		table.insert(limbs, Kit.boneAttachment(ctx, tail, "AuraTailTip", Vector3.new(0, 0.08 * H, 0.06 * L)))
	end
	for _, s in { -1, 1 } do
		table.insert(limbs, at(ctx, head, "AuraEar", h + Vector3.new(s * 0.17 * W, 0.17 * H, 0.02 * L)))
	end
	ctx.sites[6] = limbs
	ctx.sites[7] = { at(ctx, body, "AuraChest", Vector3.new(0, b.Y - 0.05 * H, lo.Z + 0.22 * L)) }
	-- The quasar between the forepaws, a little in front of them.
	local pl, pr = bone(ctx, "FrontPawL"), bone(ctx, "FrontPawR")
	local mid = if pl and pr then (Kit.rest(ctx, pl) + Kit.rest(ctx, pr)) * 0.5 else Vector3.new(0, 0, lo.Z + 0.2 * L)
	d.coreRest = Vector3.new(mid.X, 0.2 * H, mid.Z - 0.12 * L)
	d.coreAt = Kit.pivotAttachment(ctx, "AuraQuasar", d.coreRest)
	if tail then
		ctx.sites[11] = { Kit.boneAttachment(ctx, tail, "AuraTailRing", Vector3.zero) }
	end
	local eyes = {}
	for _, s in { -1, 1 } do
		table.insert(eyes, at(ctx, head, "AuraEye", h + Vector3.new(s * 0.1 * W, 0.04 * H, -0.12 * L)))
	end
	ctx.sites[12] = eyes
	ctx.sites[13] = { d.coreAt }
end

function Sig.build(ctx)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	local pal = ctx.palette

	-- Row 1: the disc and the galaxy arms over it.
	d.disc = ctx.items(1)[1]
	if d.disc then
		Kit.absolute(ctx, d.disc)
		d.disc.opacity = 0.55
	end
	local point = ctx.ground:FindFirstChild("AuraGroundPoint")
	local arms, opacity = ctx.emitter(1, "CU.GalaxyArms", point)
	arms.Name = "Aura01_GalaxyArms"
	arms.Color = ColorSequence.new(Color3.new(1, 1, 1))
	arms.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
	arms.EmissionDirection = Enum.NormalId.Top
	arms.Speed = NumberRange.new(0.01)
	arms.Lifetime = NumberRange.new(3.2)
	arms.Rotation = NumberRange.new(0, 360)
	arms.RotSpeed = NumberRange.new(360 / TURN)
	arms.LightEmission = 0.6
	arms.ZOffset = 0.05
	arms.Size = NumberSequence.new(math.min(9, R))
	d.arms = ctx.register(1, "emitter", arms, { rate = ctx.layers[1].rate or 3, opacity = opacity })
	arms:Emit(1)

	-- Row 8: the core.
	local coreSize = ctx.length(ctx.layers[8].size.value, ctx.layers[8].size.unit)
	d.core = meshItem(ctx, 8, "AK.OrbUV", coreSize, 1, pal.core, Enum.Material.Neon)
	-- Row 9: the accretion disc (dark) and its main inner edge.
	local discSize = ctx.length(ctx.layers[9].size.value, ctx.layers[9].size.unit)
	d.ring = meshItem(ctx, 9, "AK.Annulus", discSize, 0.9, pal.dark)
	d.inner = meshItem(ctx, 9, "AK.Annulus", discSize * 0.62, 1, pal.main, Enum.Material.Neon)
	-- Row 10: the jets, both ways along the disc axis.
	d.jetEnds = {}
	d.jets = {}
	local colours, jetOpacity = ctx.colours(10)
	for i, s in { 1, -1 } do
		local a0 = ctx.attachment(d.coreAt, "AuraJetRoot", Vector3.zero)
		local a1 = ctx.attachment(d.coreAt, "AuraJetEnd", Vector3.zero)
		local beam = Instance.new("Beam")
		beam.Name = "Aura10_Jet"
		beam.Attachment0, beam.Attachment1 = a0, a1
		beam.Texture = ctx.texture("TX.Loop")
		beam.TextureMode = Enum.TextureMode.Wrap
		beam.TextureLength = math.max(0.3, 0.3 * H * 0.5)
		beam.TextureSpeed = 2
		beam.Color = ColorSequence.new(colours[1], pal.core)
		beam.Width0, beam.Width1 = 0.07 * H, 0.02 * H
		beam.FaceCamera = true
		beam.LightEmission, beam.LightInfluence = 1, 0
		beam.Transparency = NumberSequence.new(1 - jetOpacity)
		beam.Segments = 4
		beam.Parent = ctx.folder
		ctx.register(10, "beam", beam, { opacity = jetOpacity })
		d.jetEnds[i] = { a1 = a1, s = s }
	end
	-- The anticipation's inward ring at the core.
	local ring = Instance.new("ParticleEmitter")
	ring.Name = "AuraBeatInwardRing"
	ring.Texture = ctx.texture("FB.RingThin")
	ring.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8
	ring.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	ring.Rate = 0
	ring.Speed = NumberRange.new(0)
	ring.Lifetime = NumberRange.new(0.6)
	ring.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5 * H), NumberSequenceKeypoint.new(1, 0.03 * H) })
	ring.Color = ColorSequence.new(pal.second, pal.core)
	ring.LightEmission, ring.LightInfluence = 1, 0
	ring.LockedToPart = true
	ring.Parent = d.coreAt
	d.inRing = ring
	d.mist = ctx.items(4)
	for _, item in d.mist do
		item.baseAccel = item.instance.Acceleration
	end
	d.light = ctx.items(13)[1]
	if d.light then
		d.light.brightness = 0.6
	end
end

function Sig.beat(ctx, i, p, f)
	local d = ctx.data
	if i == 0 then
		d.stage, d.p, d.pulled = nil, nil, nil
		return
	end
	d.stage, d.p = i, p
	if i == 1 and not d.pulled then
		d.pulled = true
		if d.inRing and not f.penHeld then
			Kit.emit(ctx, d.inRing, 1)
		end
	end
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	local H = ctx.H
	if d.stage and not ctx.beating() then
		Sig.beat(ctx, 0, 1, f)
	end
	local stage, p = d.stage, d.p or 0
	local t = os.clock()
	local pivot = Kit.frame(ctx)

	-- Row 1: the disc turns with the arms.
	if d.disc then
		d.disc.state.place = ctx.ground.CFrame * CFrame.new(0, 0.02, 0) * CFrame.Angles(0, -t * math.pi * 2 / TURN, 0)
		d.disc.state.k, d.disc.state.a = 2, 1
	end

	-- Core size: shrinks to a point in the anticipation, swells a little at the peak.
	local coreK = 1
	if stage == 1 then
		coreK = 1 - 0.9 * Kit.smooth(p)
	elseif stage == 2 then
		coreK = 0.1 + 1.2 * Kit.smooth(math.clamp(p / 0.25, 0, 1)) - 0.1 * Kit.smooth(math.clamp((p - 0.25) / 0.75, 0, 1))
	end
	local flare = 1
	if stage == 2 then
		flare = 1 + 0.4 * math.sin(math.clamp(p, 0, 1) * math.pi)
	elseif stage == 3 then
		flare = 1 + 0.1 * (1 - Kit.smooth(p))
	end
	local bob = math.sin(t * math.pi * 2 / 4) * 0.03 * H
	local centre = d.coreAt.WorldPosition + UP * bob
	local axis = pivot.Rotation * CFrame.Angles(TILT, 0, 0)
	if d.core then
		d.core.state.place = CFrame.new(centre)
		d.core.state.k, d.core.state.a = math.max(0.05, coreK), 1
	end
	local spin = CFrame.Angles(0, t * math.pi * 2 / SCROLL, 0)
	if d.ring then
		d.ring.state.place = CFrame.new(centre) * axis * spin
		d.ring.state.k, d.ring.state.a = flare, 1
	end
	if d.inner then
		d.inner.state.place = CFrame.new(centre) * axis * spin * CFrame.new(0, 0.004 * H, 0)
		d.inner.state.k, d.inner.state.a = flare, 1
	end

	-- Row 10: the jets along the disc's axis, 0.3H idle, out to 2H at the peak.
	local len = 0.3 * H
	if stage == 2 then
		len = 0.3 * H + 1.7 * H * math.sin(math.clamp(p, 0, 1) * math.pi * 0.5)
	elseif stage == 3 then
		len = 2 * H - 1.7 * H * Kit.smooth(p)
	end
	local up = axis.UpVector
	for _, j in d.jetEnds do
		j.a1.WorldPosition = centre + up * j.s * len
		local root = j.a1.Parent:FindFirstChild("AuraJetRoot")
		if root then
			root.WorldPosition = centre
		end
	end

	-- Decay: the mist drifts back (a little backward acceleration), then settles.
	local drift = if stage == 3 then (1 - p) else 0
	for _, item in d.mist do
		local e = item.instance
		if e and e.Parent then
			e.Acceleration = (item.baseAccel or Vector3.zero) - pivot.LookVector * (0.3 * H * drift)
		end
	end
end

function Sig.destroy(ctx)
	table.clear(ctx.data)
end

return Sig
