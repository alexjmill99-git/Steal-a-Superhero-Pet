--!nonstrict
-- E01 Hollowhoof: signature module for its tier IV aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/E01.md (rows arrive from PetAuraCatalog).
--
-- Placed here:
--   row 1   the fog bank: four FB.MistRise puffs on a ring under the body, each a third of the bank, so the bank
--           reaches 1.4R across (0.45R puffs on a 0.475R ring) and hugs the floor (no rise speed); CU.HoofBurns prints under each hoof, toe forward,
--           burning bright and fading (2 of the row's 10 /s; the fog keeps 8)
--   rows 3, 4   the collar: the top of the empty neck (the Head bone), so the neck opening stays visible
--   row 5   the four hooves
--   row 6   on the chest
--   row 7   MK.Lantern with its LanternGlow inlay and a carved face, figure-eighting 0.15H in 4 s; it throws a
--           moving main glow patch on the ground below it
--   rows 8, 10  the lantern's sparks and its flickering light ride the lantern
--   row 9   three will-o'-wisps on 1.0R, 1.15R and 1.3R orbits in 4, 5 and 6 s
-- The beat (8 s, x1.3 for a large pet): BT.Converge, the wisps swirl in (0.6 s); the lantern's face flares, a mane
-- of flame runs down the neck and the hooves stamp embers (1.0 s); the fog erupts outward as BT.RingOut (1.2 s).
local Kit = require(script.Parent.AuraKit)

local Sig = {}

local UP = Vector3.yAxis
-- Where the lantern hangs, from the collar, in H (pivot axes: +Y up, -Z forward). The rig's own floating pumpkin
-- head already fills the space above the collar, so the lantern swings low in front of the chest, clear of the
-- pumpkin's face and the horse's silhouette (decision recorded in the AB13 review with before/after stills).
local LANTERN_FROM_COLLAR = Vector3.new(0, -0.24, -0.2)

Sig.skip = { [7] = true }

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
	return item, entry
end

-- A carved face on a thin plate in front of the glow inlay: two eyes and a jagged grin (stud-fixed SurfaceGui).
local function carvedFace(ctx, size: number, colour: Color3)
	local plate = Instance.new("Part")
	plate.Name = "AuraLanternFace"
	plate.Size = Vector3.new(size, size, 0.05)
	plate.Transparency = 1
	plate.Anchored = true
	plate.CanCollide, plate.CanQuery, plate.CanTouch, plate.CastShadow = false, false, false, false
	plate.Parent = ctx.folder
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Face"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 60
	gui.LightInfluence = 0
	gui.MaxDistance = Kit.MAX_DISTANCE
	gui.Adornee = plate
	gui.Parent = plate
	local frames = {}
	local function cut(x, y, w, h, rot)
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.fromScale(x, y)
		f.Size = UDim2.fromScale(w, h)
		f.Rotation = rot or 0
		f.BorderSizePixel = 0
		f.BackgroundColor3 = colour
		f.Parent = gui
		table.insert(frames, f)
	end
	-- Eyes: two tilted squares read as triangles' points; nose; a five-tooth grin.
	cut(0.32, 0.36, 0.17, 0.17, 45)
	cut(0.68, 0.36, 0.17, 0.17, 45)
	cut(0.5, 0.52, 0.08, 0.08, 45)
	cut(0.5, 0.7, 0.56, 0.1, 0)
	for k = 0, 4 do
		cut(0.28 + k * 0.11, 0.63 + (k % 2) * 0.12, 0.07, 0.07, 45)
	end
	return plate, gui, frames
end

function Sig.prepare(ctx)
	local d = ctx.data
	local H, W, L, R = ctx.H, ctx.W, ctx.L, ctx.R
	local lo, hi = Kit.bounds(ctx)
	d.lo, d.hi = lo, hi
	local head, body = bone(ctx, "Head"), bone(ctx, "Body")
	local c = if head then Kit.rest(ctx, head) else Vector3.new(0, 0.65 * H, -0.25 * L)
	local b = if body then Kit.rest(ctx, body) else Vector3.new(0, 0.47 * H, 0)
	d.collarRest = c
	d.collar = at(ctx, head, "AuraCollar", c)
	ctx.sites[3] = { d.collar }
	ctx.sites[4] = { d.collar }

	-- Row 1: fog puffs on a ring and a burn under each hoof.
	local fog = {}
	for k = 1, 4 do
		local a = (k - 0.5) / 4 * math.pi * 2
		table.insert(fog, ctx.attachment(ctx.ground, "AuraFog", Vector3.new(math.cos(a) * 0.475 * R, 0.47 * R, math.sin(a) * 0.475 * R)))
	end
	ctx.sites[1] = fog
	-- Hooves: the front feet are bones at the floor; the hind hooves sit below the hock bones.
	local hooves = {}
	for _, spec in { { "FrontFootL", 0 }, { "FrontFootR", 0 }, { "HindPawL", 1 }, { "HindPawR", 1 } } do
		local bn = bone(ctx, spec[1])
		if bn then
			local r = Kit.rest(ctx, bn)
			local foot = if spec[2] == 1 then Vector3.new(r.X, 0.03 * H, r.Z + 0.03 * L) else Vector3.new(r.X, 0.03 * H, r.Z)
			table.insert(hooves, { bone = bn, rest = foot })
		end
	end
	d.hooves = hooves
	local limbs = {}
	for _, hv in hooves do
		table.insert(limbs, Kit.boneAttachment(ctx, hv.bone, "AuraHoof", hv.rest - Kit.rest(ctx, hv.bone)))
	end
	ctx.sites[5] = limbs
	ctx.sites[6] = { at(ctx, body, "AuraChest", Vector3.new(0, b.Y + 0.02 * H, lo.Z + 0.16 * L)) }
	-- The lantern's moving attachment (sparks and light ride it).
	d.lanternAt = Kit.pivotAttachment(ctx, "AuraLantern", c + LANTERN_FROM_COLLAR * H)
	ctx.sites[8] = { d.lanternAt }
	ctx.sites[10] = { d.lanternAt }
	-- The mane: four points down the neck from the collar to the withers.
	d.mane = {}
	for k = 0, 3 do
		local u = k / 3
		local p = c:Lerp(Vector3.new(b.X, b.Y + 0.12 * H, b.Z - 0.12 * L), u) + Vector3.new(0, 0.04 * H, 0.04 * L)
		table.insert(d.mane, at(ctx, head, "AuraMane", p))
	end
end

function Sig.build(ctx)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	local pal = ctx.palette

	-- Row 1: the fog hugs the floor.
	local rate = ctx.layers[1].rate or 10
	for _, item in ctx.items(1) do
		local e = item.instance
		e.Orientation = Enum.ParticleOrientation.FacingCamera
		e.Speed = NumberRange.new(0.02 * H, 0.05 * H)
		e.EmissionDirection = Enum.NormalId.Top
		e.SpreadAngle = Vector2.new(80, 80)
		-- Centred 0.47R up with a 0.45R sprite so the puff's lower edge meets the floor instead of being cut by it
		-- (a hard flat edge at 0.17R and 0.4R; fix round 1). No sinking acceleration for the same reason.
		e.Acceleration = Vector3.zero
		e.Lifetime = NumberRange.new(2.4, 3.0)
		local s = math.min(9, 0.45 * R)
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, s * 0.7), NumberSequenceKeypoint.new(1, s) })
		e.Rotation = NumberRange.new(0, 360)
		e.RotSpeed = NumberRange.new(-10, 10)
		e.LightEmission = 0.2
		e.ZOffset = -0.5
		e.Color = ColorSequence.new(pal.main:Lerp(pal.dark, 0.25), pal.dark)
		item.rate = rate * 0.8 / 4
	end
	-- The hoof burns.
	d.burns = {}
	for _, hv in d.hooves do
		local a = ctx.attachment(ctx.ground, "AuraHoofBurn", Vector3.new(hv.rest.X, 0, hv.rest.Z))
		local e, opacity = ctx.emitter(1, "CU.HoofBurns", a)
		e.Name = "Aura01_HoofBurns"
		e.Color = ColorSequence.new(pal.main)
		e.Rotation = NumberRange.new(0)
		e.RotSpeed = NumberRange.new(0)
		e.Lifetime = NumberRange.new(2.4)
		e.Size = NumberSequence.new(math.min(9, 0.065 * H))
		e.ZOffset = 0.05
		e.LightEmission = 1
		table.insert(d.burns, ctx.register(1, "emitter", e, { rate = rate * 0.2 / #d.hooves, opacity = opacity }))
	end

	-- Row 7: the lantern, its glow inlay and the carved face.
	local size = ctx.length(ctx.layers[7].size.value, ctx.layers[7].size.unit)
	d.lanternSize = size
	d.lantern = meshItem(ctx, 7, "MK.Lantern", size, 1, pal.second)
	local glowEntry = ctx.mesh("MK.LanternGlow")
	if glowEntry then
		local body = (glowEntry.anchors and glowEntry.anchors.bodyScale) or Vector3.new(0.73, 0.73, 0.73)
		d.glow = meshItem(ctx, 7, "MK.LanternGlow", size * body.Y, 1, pal.core, Enum.Material.Neon)
	end
	d.face, d.faceGui, d.faceFrames = carvedFace(ctx, size * 0.42, pal.dark)
	-- The ground patch under the lantern.
	d.patchAt = ctx.attachment(ctx.ground, "AuraLanternPatch", Vector3.zero)
	local patch = ctx.emitter(7, "FB.Glow", d.patchAt)
	patch.Name = "Aura07_LanternPatch"
	patch.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
	patch.EmissionDirection = Enum.NormalId.Top
	patch.Speed = NumberRange.new(0.01)
	patch.Color = ColorSequence.new(pal.main)
	patch.Size = NumberSequence.new(math.min(9, 0.35 * R))
	patch.LightEmission = 1
	patch.ZOffset = 0.1
	d.patch = ctx.register(7, "emitter", patch, { rate = 1.5, opacity = 0.5 })

	-- Row 9: the wisps on their own radii and periods.
	local radii, periods = { 1.0, 1.15, 1.3 }, { 4, 5, 6 }
	for i, item in ctx.items(9) do
		item.state.radius = radii[i] * R
		item.state.period = periods[i] * 1.3
		item.baseRadius = item.state.radius
	end
	d.wisps = ctx.items(9)
	-- Row 10: the lantern light flickers.
	d.light = ctx.items(10)[1]
	if d.light then
		d.light.brightness = 0.6
	end
	-- The mane and the hoof stamp.
	d.maneEmitters = {}
	for _, a in d.mane do
		local e = ctx.emitter(4, "FB.FlamePlume", a)
		e.Name = "AuraBeatMane"
		e.Rate = 0
		e.Size = NumberSequence.new(math.min(9, 0.18 * H))
		e.Speed = NumberRange.new(0.08 * H, 0.15 * H)
		e.Lifetime = NumberRange.new(0.8, 1.0)
		table.insert(d.maneEmitters, e)
	end
	d.stamps = {}
	for _, a in ctx.sites[5] do
		local e = ctx.emitter(8, "FB.Ember", a)
		e.Name = "AuraBeatStamp"
		e.Rate = 0
		e.Speed = NumberRange.new(0.1 * H, 0.25 * H)
		e.SpreadAngle = Vector2.new(50, 50)
		e.EmissionDirection = Enum.NormalId.Top
		e.Color = ColorSequence.new(pal.second, pal.main)
		e.Lifetime = NumberRange.new(0.6, 0.9)
		table.insert(d.stamps, e)
	end
end

function Sig.beat(ctx, i, p, f)
	local d = ctx.data
	if i == 0 then
		d.stage, d.p, d.maned, d.stamped = nil, nil, nil, nil
		return
	end
	d.stage, d.p = i, p
	if i == 2 and not d.stamped then
		d.stamped = true
		if not f.penHeld then
			for _, e in d.stamps do
				Kit.emit(ctx, e, if f.reduced then 2 else 5)
			end
		end
	end
	if i == 2 and not f.penHeld then
		-- The mane runs down the neck: one point after another across the step.
		local k = math.clamp(math.floor(p * 4) + 1, 1, #d.maneEmitters)
		d.maned = d.maned or {}
		if not d.maned[k] and d.maneEmitters[k] then
			d.maned[k] = true
			Kit.emit(ctx, d.maneEmitters[k], if f.reduced then 1 else 3)
		end
	end
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	local H = ctx.H
	local pal = ctx.palette
	if d.stage and not ctx.beating() then
		Sig.beat(ctx, 0, 1, f)
	end
	-- The framework's hover switch rewrites every Ground emitter to the row's 1.4R size on the first frame and on
	-- each hover change. At 7.4 studs the fog puffs and hoof burns, centred at or near the floor, were half cut by
	-- it into flat-bottomed domes (fix round 1). Put back the module's own puff and burn sizes when that happens.
	local k = 1
	for _, item in ctx.items(1) do
		local e = item.instance
		if e and e.Parent then
			local want = k * (if e.Name == "Aura01_HoofBurns" then math.min(9, 0.065 * H) else math.min(9, 0.45 * ctx.R))
			local kp = e.Size.Keypoints
			if math.abs(kp[#kp].Value - want) > 0.01 then
				e.Size = if e.Name == "Aura01_HoofBurns"
					then NumberSequence.new(want)
					else NumberSequence.new({ NumberSequenceKeypoint.new(0, want * 0.7), NumberSequenceKeypoint.new(1, want) })
			end
		end
	end
	local stage, p = d.stage, d.p or 0
	local t = os.clock()
	local pivot = Kit.frame(ctx)

	-- Row 7: the lantern figure-eights 0.15H in 4 s (x1.3 slow) about its hanging point, rigid with the pet.
	local a = t * math.pi * 2 / (4 * 1.3)
	local amp = 0.15 * H * 0.5
	local hang = pivot:PointToWorldSpace(d.collarRest + LANTERN_FROM_COLLAR * H)
	local offset = pivot:VectorToWorldSpace(Vector3.new(math.sin(a) * amp, math.sin(a) * math.cos(a) * amp * 0.6, math.sin(a) * math.cos(a) * amp * 0.4))
	local centre = hang + offset
	local sway = CFrame.Angles(0, 0, math.sin(a) * math.rad(6))
	local frame = CFrame.new(centre) * pivot.Rotation * sway
	local size = d.lanternSize
	d.lanternAt.WorldPosition = centre
	local flare = if stage == 2 then math.sin(math.clamp(p, 0, 1) * math.pi) else 0
	if d.lantern then
		d.lantern.state.place = frame * CFrame.new(0, 0, 0)
		d.lantern.state.k, d.lantern.state.a = 1, 1
	end
	if d.glow then
		d.glow.state.place = frame * CFrame.new(0, -0.03 * size, 0)
		d.glow.state.k, d.glow.state.a = 1, 1
		if d.glow.instance then
			d.glow.instance.Color = pal.second:Lerp(pal.core, 0.35 + 0.65 * flare)
		end
	end
	if d.face then
		-- Facing forward, just in front of the glow's belly.
		d.face.CFrame = frame * CFrame.new(0, -0.02 * size, -0.36 * size)
		local shown = f.visible and not f.penHeld
		d.faceGui.Enabled = shown
		local tc = 0.05 + 0.25 * flare
		for _, fr in d.faceFrames do
			fr.BackgroundTransparency = tc
			fr.BackgroundColor3 = pal.dark:Lerp(pal.main, flare * 0.6)
		end
	end
	-- The ground patch follows the lantern's floor point.
	local floor = ctx.ground.CFrame:PointToObjectSpace(Vector3.new(centre.X, ctx.ground.Position.Y, centre.Z))
	d.patchAt.Position = Vector3.new(floor.X, 0, floor.Z)

	-- Row 9: the wisps swirl in for the converge and drift back out in the decay.
	local pull = 0
	if stage == 1 then
		pull = Kit.smooth(p) * 0.6
	elseif stage == 2 then
		pull = 0.6
	elseif stage == 3 then
		pull = 0.6 * (1 - Kit.smooth(p))
	end
	for _, item in d.wisps do
		item.state.radius = item.baseRadius * (1 - pull)
	end

	-- Row 10: the light flickers.
	if d.light then
		d.light.brightness = 0.6 * (0.8 + 0.2 * math.noise(t * 6, 0.3)) * (1 + 0.6 * flare)
	end
end

function Sig.destroy(ctx)
	table.clear(ctx.data)
end

return Sig
