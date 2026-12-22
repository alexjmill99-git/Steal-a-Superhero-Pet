--!nonstrict
-- S38 Chimecrest: signature module for its tier IV aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/S38.md (rows arrive from PetAuraCatalog).
--
-- Tell: ink brush strokes writing themselves in the air around a suspended vermilion seal.
-- The rig has no pendant bones (the three throat pendants are rigid on the neck), so the pendants are fixed points
-- in the NeckMid bone's frame, measured on the live skin (PENDANTS below, in H and L of the bound rig).
-- Placed here:
--   row 1   CU.InkWash: one print with each chime (every 2 s), played over 4 s so two always overlap, with normal
--           blending (the bake carries its own wash and paper colours)
--   row 5   the wingtips (the wrists pushed out to the wing's edge)
--   row 6   before the breast
--   row 7   the seal orb (AK.OrbUV, main) hanging in the curve of the neck, bobbing 0.03H every 3 s, with
--           CU.EyeEmblem on its face toward the camera in core
--   row 8   two AK.HaloArc lids above and below the orb that open and close every 4 s
--   row 9   FB.Stroke from each of the three pendants, on the far side from the camera, each emitter drifting within 0.8R (MV.Drift); each pendant
--           writes a different width (0.85, 1 and 1.15 of the row's 0.6H)
--   row 10  FB.RingThin at a pendant as it chimes: every 2 s the three chime in turn, 0.15 s apart
--   row 11  ink flecks orbit the seal orb
-- and runs the 8 s beat: the three pendants' chime rings swing together (0.6 s); three strokes land in sequence and
-- form CU.Seal, 0.9H, behind the crane, with BT.Flash in main then second (1.2 s); the seal runs like wet ink and
-- drips away with FB.Droplet in ink, falling straight down (1.5 s). Reduced Effects holds the peak pose without
-- the flash.
local Kit = require(script.Parent.AuraKit)

local Sig = {}
Sig.skip = {}

-- Throat pendants in the NeckMid bone's frame (y: H, z: L, forward is -z). Measured on ChimecrestSkin.
local PENDANTS = {
	Vector3.new(0, -0.03, -0.14),
	Vector3.new(0, -0.08, -0.15),
	Vector3.new(0, -0.13, -0.15),
}
local WIDTHS = { 0.85, 1.0, 1.15 }
local CHIME = 2 -- s
local WASH_LIFE = 4 -- s
local SEAL = 0.9 -- H
local LID_PERIOD = 4

local function bone(ctx, name)
	local skin = ctx.model.PrimaryPart
	local b = skin and skin:FindFirstChild(name, true)
	return if b and b:IsA("Bone") then b else nil
end

function Sig.prepare(ctx)
	local d = ctx.data
	local H, L, W = ctx.H, ctx.L, ctx.W
	local body, neck, head = bone(ctx, "Body"), bone(ctx, "NeckMid"), bone(ctx, "Head")
	d.body, d.neck, d.head = body, neck, head
	-- Row 5: the wingtips.
	local tips = {}
	for _, s in { "L", "R" } do
		local w = bone(ctx, "Wrist" .. s)
		if w then
			local side = if s == "L" then -1 else 1
			table.insert(tips, Kit.boneAttachment(ctx, w, "AuraWingtip", Vector3.new(side * 0.05 * W, -0.02 * H, 0.06 * L)))
		end
	end
	if #tips > 0 then
		ctx.sites[5] = tips
	end
	if body then
		ctx.sites[6] = { Kit.boneAttachment(ctx, body, "AuraBreast", Vector3.new(0, 0.12 * H, -0.3 * L)) }
	end
	if neck then
		-- Row 7: the orb hangs in the curve of the neck, ahead of and below the neck's middle.
		d.orbAt = Kit.boneAttachment(ctx, neck, "AuraSealOrb", Vector3.new(0, -0.06 * H, -0.2 * L))
		ctx.sites[7] = { d.orbAt }
		ctx.sites[11] = { d.orbAt }
		-- Row 9: the pendants.
		d.pendants = {}
		for i, p in PENDANTS do
			d.pendants[i] = Kit.boneAttachment(ctx, neck, "AuraPendant", Vector3.new(p.X * W, p.Y * H, p.Z * L))
		end
		-- Row 9's strokes leave from their own sites at the pendants; step() pushes those sites to the far side of the
		-- crane from the camera (owner Q2 c, 11 Dec 2026) so the strokes never cross the avatar. The chime rings stay
		-- on the pendants.
		d.strokeSites, d.strokeBase = {}, {}
		for i, p in PENDANTS do
			local base = Vector3.new(p.X * W, p.Y * H, p.Z * L)
			d.strokeSites[i] = Kit.boneAttachment(ctx, neck, "AuraStrokeSite", base)
			d.strokeBase[i] = d.strokeSites[i].Position
		end
		ctx.sites[9] = d.strokeSites
		ctx.sites[10] = d.pendants
	end
end

function Sig.build(ctx)
	local d = ctx.data
	local H, R = ctx.H, ctx.R

	-- Row 1: the wash print, emitted with each chime.
	d.washes = {}
	for _, item in ctx.items(1) do
		local e = item.instance
		if e then
			e.Lifetime = NumberRange.new(WASH_LIFE)
			e.LightEmission = 0
			e.Color = ColorSequence.new(Color3.new(1, 1, 1))
			e:Clear()
			item.rate = 0
			table.insert(d.washes, e)
		end
	end

	-- Row 7: the seal orb is built by the framework; its eye is a card toward the camera.
	d.orb = ctx.items(7)[1]
	local row7 = ctx.layers[7]
	local orbSize = ctx.length(row7.size.value, row7.size.unit)
	d.orbSize = orbSize
	d.eyeAt = ctx.attachment(d.orbAt or ctx.model.PrimaryPart, "AuraSealEye", Vector3.zero)
	local eyeTex = ctx.texture("CU.EyeEmblem")
	d.eye = Kit.card(ctx, { name = "Aura07_EyeEmblem", texture = eyeTex, size = orbSize * 0.95, adornee = d.eyeAt,
		colour = ctx.palette.core, brightness = 1.6 })
	d.glint = Kit.card(ctx, { name = "Aura07_EyeGlint", texture = eyeTex, size = orbSize * 0.95, adornee = d.eyeAt,
		colour = ctx.palette.core, brightness = 2.2 })
	d.eye.set(10)
	d.glint.set(42)

	-- Row 8: the lids, placed here each frame.
	d.lids = {}
	for i, item in ctx.items(8) do
		Kit.absolute(ctx, item)
		d.lids[i] = { item = item, side = if i == 1 then 1 else -1 }
	end

	-- Row 9: each pendant writes a different width; the stroke's life is its draw, hold and break (2.3 s).
	local row9 = ctx.layers[9]
	local base = ctx.length(row9.size.value, row9.size.unit)
	for i, item in ctx.items(9) do
		local e = item.instance
		e.Size = NumberSequence.new(math.min(9, base * (WIDTHS[i] or 1)))
		e.Lifetime = NumberRange.new(2.3)
		e.Rotation = NumberRange.new(-30, 30)
		e.Speed = NumberRange.new(0)
		e.LightEmission = 0
		item.state.period = 2.3
	end

	-- Row 10: the chime rings, emitted here.
	d.rings = {}
	for i, item in ctx.items(10) do
		local e = item.instance
		e.Speed = NumberRange.new(0)
		e.Lifetime = NumberRange.new(0.7)
		local s = ctx.length(ctx.layers[10].size.value, ctx.layers[10].size.unit)
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, s * 0.4), NumberSequenceKeypoint.new(1, s) })
		e.Rotation = NumberRange.new(0)
		d.ringRate = (d.ringRate or 0) + item.rate
		item.rate = 0
		d.rings[i] = e
	end
	d.chimeClock, d.chimeStep = 0, 0

	-- The beat's seal, behind the crane, and its drips.
	d.sealAt = Kit.pivotAttachment(ctx, "AuraSeal", Vector3.new(0, 0.62 * H, 0))
	d.seal = Kit.card(ctx, { name = "Aura07_Seal", texture = ctx.texture("CU.Seal"), size = SEAL * H, adornee = d.sealAt,
		colour = ctx.palette.main, brightness = 1.5 })
	d.seal.alpha(0)
	local drips = Instance.new("Part")
	drips.Name = "AuraSealDrips"
	drips.Transparency = 1
	drips.Anchored = true
	drips.CanCollide, drips.CanQuery, drips.CanTouch, drips.CastShadow = false, false, false, false
	drips.Size = Vector3.new(0.7 * H, 0.05, 0.1)
	drips.Parent = ctx.folder
	local e = ctx.emitter(9, "FB.Droplet", drips)
	e.Name = "Aura09_SealDrips"
	e.Rate = 0
	e.Color = ColorSequence.new(ctx.palette.ink)
	e.Shape = Enum.ParticleEmitterShape.Box
	e.EmissionDirection = Enum.NormalId.Bottom
	e.Speed = NumberRange.new(0.1 * H, 0.2 * H)
	e.SpreadAngle = Vector2.zero
	e.Acceleration = Vector3.new(0, -0.6 * H, 0)
	e.Rotation = NumberRange.new(0)
	e.Size = NumberSequence.new(0.06 * H)
	e.Lifetime = NumberRange.new(0.9, 1.2)
	e.LightEmission = 0
	d.drips, d.dripPart = e, drips
	d.light = ctx.items(12)[1]
	d.bloom = ctx.items(3)[1]
end

function Sig.beat(ctx, i, p, f)
	local d = ctx.data
	if i == 0 then
		d.stage, d.p = nil, nil
		return
	end
	d.stage, d.p = i, p
	if i == 1 and not d.swung then
		d.swung = true
		-- The three pendants swing together: all three ring at once.
		for _, e in d.rings or {} do
			Kit.emit(ctx, e, 1)
		end
	elseif i ~= 1 then
		d.swung = nil
	end
	if i == 3 and not d.dripping then
		d.dripping = true
		d.dripDue, d.dripsLeft = 0, 12
	elseif i ~= 3 then
		d.dripping = nil
	end
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	local live = f.visible ~= false
	local strength = f.strength or 1
	local pivot = ctx.model:GetPivot()
	local cam = workspace.CurrentCamera
	if d.stage and not ctx.beating() then
		Sig.beat(ctx, 0, 1, f)
	end

	-- Row 9: the stroke sites sit beyond the drift radius on the side away from the camera, so the whole MV.Drift
	-- disc stays behind the crane.
	if d.strokeSites then
		local away = -pivot.LookVector
		if cam then
			local v = (pivot.Position - cam.CFrame.Position) * Vector3.new(1, 0, 1)
			if v.Magnitude > 0.1 then
				away = v.Unit
			end
		end
		local push = away * (0.8 * R + 0.1 * H)
		for i, at in d.strokeSites do
			local bone = at.Parent
			local frame = if bone and bone:IsA("Bone") then bone.TransformedWorldCFrame else pivot
			at.Position = d.strokeBase[i] + frame:VectorToObjectSpace(push)
		end
	end

	-- Rows 1 and 10: every 2 s the pendants chime in turn, 0.15 s apart; the first starts a wash ripple.
	if live then
		d.chimeClock += dt
		if d.chimeClock >= CHIME then
			d.chimeClock -= CHIME
			d.chimeStep = 0
			for _, e in d.washes do
				Kit.emit(ctx, e, 1)
			end
		end
		while d.chimeStep < 3 and d.chimeClock >= d.chimeStep * 0.15 do
			d.chimeStep += 1
			local e = d.rings[d.chimeStep]
			if e and not f.quiet then
				Kit.emit(ctx, e, 1)
			end
		end
	end

	-- Row 7: the eye on the orb's face toward the camera.
	local orb = d.orb and d.orb.instance
	if orb and cam then
		local toCam = (cam.CFrame.Position - orb.Position)
		toCam = if toCam.Magnitude > 0.01 then toCam.Unit else Vector3.zAxis
		d.eyeAt.WorldPosition = orb.Position + toCam * d.orbSize * 0.52
		orb.Material = Enum.Material.Neon
	end
	if d.eye then
		local a = if live and orb then (1 - orb.Transparency) else 0
		d.eye.alpha(a)
		d.glint.alpha(a)
	end

	-- Row 8: the lids. Two arcs stand upright facing the camera above and below the orb; they close over it
	-- (lean in) and open (lean back) every 4 s.
	if orb then
		local open = 0.5 + 0.5 * math.cos(now * math.pi * 2 / LID_PERIOD)
		local face = if cam then CFrame.lookAt(orb.Position, cam.CFrame.Position) else orb.CFrame
		for _, lid in d.lids do
			local item = lid.item
			-- HaloArc lies in XZ centred on -Z: turn it upright (about X) so its arc bows up (top) or down.
			local tilt = math.rad(70 * (1 - open))
			local cf = face
				* CFrame.Angles(0, 0, if lid.side > 0 then 0 else math.pi)
				* CFrame.new(0, d.orbSize * (0.25 + 0.25 * open), 0)
				* CFrame.Angles(math.pi / 2 - tilt, 0, 0)
			item.state.place, item.state.k, item.state.a = cf, 1, 1
		end
	end

	-- The beat's seal.
	local stage, p = d.stage, d.p or 0
	if d.seal then
		local frame, shown = 0, 0
		if stage == 2 then
			frame, shown = math.floor(p * 43), 1
			if f.reduced then
				frame = 40
			end
		elseif stage == 3 then
			frame, shown = 44 + math.floor(p * 19.99), 1
		end
		-- behind the crane, on the side away from the camera
		local away = -pivot.LookVector
		if cam then
			local v = (pivot.Position - cam.CFrame.Position) * Vector3.new(1, 0, 1)
			if v.Magnitude > 0.1 then
				away = v.Unit
			end
		end
		local at = pivot.Position + away * 0.35 * R + Vector3.yAxis * 0.62 * H
		d.sealAt.WorldPosition = at
		d.seal.set(frame)
		d.seal.alpha(if live then shown * strength else 0)
		if d.dripPart then
			d.dripPart.CFrame = CFrame.lookAt(at - Vector3.yAxis * 0.4 * H, at - Vector3.yAxis * 0.4 * H + away)
		end
		-- BT.Flash in main, then second.
		local col = ctx.palette.main
		if stage == 2 and p > 0.5 and not f.reduced then
			col = ctx.palette.second
		end
		if d.light and d.light.instance then
			d.light.instance.Color = col
		end
	end
	if d.dripping and d.dripsLeft and d.dripsLeft > 0 and live and not f.reduced then
		d.dripDue -= dt
		if d.dripDue <= 0 then
			d.dripDue += 1.3 / 12
			d.dripsLeft -= 1
			Kit.emit(ctx, d.drips, 1)
		end
	end
end

function Sig.destroy(ctx)
	local d = ctx.data
	for _, c in { d.eye, d.glint, d.seal } do
		if c then
			c.destroy()
		end
	end
	table.clear(d)
end

return Sig
