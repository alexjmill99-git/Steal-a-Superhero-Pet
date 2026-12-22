--!nonstrict
-- E03 Fission Newt: signature module for its tier IV aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/E03.md (rows arrive from PetAuraCatalog).
--
-- Placed here:
--   row 4   the rising shimmer (FB.Strand at 20% width) from a footprint box under the whole body
--   row 6   before the snout
--   row 7   three thin electron orbits (MK.RingTorus flattened to ellipses round the long body) at three rolls,
--           0 and +-40 degrees; one AK.GemOct bead in core runs each orbit in 3, 4 and 5 s
--   row 8   the two suns on the rig's own SunL and SunR bones over the shoulders, bobbing, second with a core
--           centre
-- The beat (8 s): BT.Converge, the suns circle closer (0.6 s); BT.Flash, then a stylised cap cloud
-- (MK.DomeScallop on a MK.PillarColumn stem) rises to 1.2H with BT.RingOut at its base (1.0 s); the cloud thins
-- and the suns drift apart (1.5 s).
local Kit = require(script.Parent.AuraKit)

local Sig = {}

local RING_SEGS = 28

local UP = Vector3.yAxis
local ROLLS = { 0, 40, -40 }
local PERIODS = { 3, 4, 5 }

Sig.skip = { [7] = true, [8] = true }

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

function Sig.prepare(ctx)
	local d = ctx.data
	local H, W, L = ctx.H, ctx.W, ctx.L
	local lo, hi = Kit.bounds(ctx)
	d.lo, d.hi = lo, hi
	local head, body = bone(ctx, "Head"), bone(ctx, "Body")
	local h = if head then Kit.rest(ctx, head) else Vector3.new(0, 0.55 * H, lo.Z + 0.15 * L)
	local b = if body then Kit.rest(ctx, body) else Vector3.new(0, 0.3 * H, 0)
	-- Row 4: a welded footprint box under the whole body.
	local skin = ctx.model.PrimaryPart
	local box = Instance.new("Part")
	box.Name = "AuraFootprintBox"
	box.Size = Vector3.new(0.85 * W, 0.15 * H, 0.8 * L)
	box.Transparency = 1
	box.Anchored = false
	box.CanCollide, box.CanQuery, box.CanTouch, box.CastShadow = false, false, false, false
	box.Massless = true
	box.CFrame = ctx.model:GetPivot() * CFrame.new(0, 0.1 * H, (lo.Z + hi.Z) * 0.5)
	local weld = Instance.new("WeldConstraint")
	weld.Part0, weld.Part1 = box, skin
	weld.Parent = box
	ctx.own(box, ctx.folder)
	ctx.sites[4] = { box }
	ctx.sites[6] = { at(ctx, head, "AuraSnout", Vector3.new(h.X, h.Y - 0.05 * H, lo.Z + 0.02 * L)) }
	-- Row 7: the orbit centre over the body.
	d.orbitRest = Vector3.new(0, 0.5 * H, (lo.Z + hi.Z) * 0.5)
	d.orbitAt = at(ctx, body, "AuraOrbits", d.orbitRest)
	-- Row 8: the suns on their own bones.
	d.suns = {}
	for i, name in { "SunL", "SunR" } do
		local bn = bone(ctx, name)
		local p = if bn then Kit.rest(ctx, bn) else Vector3.new((i * 2 - 3) * 0.2 * W, 1.05 * H, h.Z + 0.05 * L)
		d.suns[i] = { a = at(ctx, bn, "AuraSun", p), rest = p }
	end
	d.capRest = Vector3.new(0, b.Y + 0.1 * H, b.Z)
end

function Sig.build(ctx)
	local d = ctx.data
	local H = ctx.H
	local pal = ctx.palette

	-- Row 4: the shimmer is thin strands (20% of the cell's width) rising.
	for _, item in ctx.items(4) do
		local e = item.instance
		e.Orientation = Enum.ParticleOrientation.VelocityParallel
		e.Squash = NumberSequence.new(1.6)
		e.Speed = NumberRange.new(0.25 * H, 0.45 * H)
		e.SpreadAngle = Vector2.new(4, 4)
		e.EmissionDirection = Enum.NormalId.Top
		e.Shape = Enum.ParticleEmitterShape.Box
		e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	end
	for _, item in ctx.items(6) do
		local e = item.instance
		e.Orientation = Enum.ParticleOrientation.VelocityParallel
		e.Squash = NumberSequence.new(1.6)
	end

	-- Row 7: three elliptical orbits and their beads.
	local colours, opacity = ctx.colours(7)
	d.rings = {}
	-- A RingTorus scaled to the ellipse keeps its tube in proportion, which drew a thick opaque band over the body
	-- (Play, 12 Dec). The sheet asks for thin orbits, so each orbit is the torus's own centre line drawn as 28 thin
	-- Neon segments, 0.025H thick (decision recorded in the AB13 review with before/after stills).
	d.ringOpacity = opacity
	for i = 1, 3 do
		local segs = {}
		for s = 1, RING_SEGS do
			local seg = Instance.new("Part")
			seg.Name = "Aura07_RingTorus"
			seg.Shape = Enum.PartType.Cylinder
			seg.Material = Enum.Material.Neon
			seg.Color = colours[1]
			seg.Transparency = 1
			seg.Anchored = true
			seg.CanCollide, seg.CanQuery, seg.CanTouch, seg.CastShadow = false, false, false, false
			seg.Massless = true
			seg.Size = Vector3.new(0.1, 0.025 * H, 0.025 * H)
			seg.Parent = ctx.folder
			segs[s] = seg
		end
		local item = { i = i, segs = segs }
		item.bead = meshItem(ctx, 7, "AK.GemOct", 0.08 * H, 1, pal.core, Enum.Material.Neon)
		table.insert(d.rings, item)
	end
	-- The sheet's 1.0R is the orbit's radius along the body; across it the ellipse is 0.9R so it reads as an orbit.
	d.ringA, d.ringB = 0.9 * ctx.R, ctx.R

	-- Row 8: the suns, second with a core centre.
	local sunSize = ctx.length(ctx.layers[8].size.value, ctx.layers[8].size.unit)
	for _, s in d.suns do
		s.shell = meshItem(ctx, 8, "AK.OrbUV", sunSize, 0.75, pal.second, Enum.Material.Neon)
		s.core = meshItem(ctx, 8, "AK.OrbUV", sunSize * 0.55, 1, pal.core, Enum.Material.Neon)
	end
	-- The beat's cap cloud: a dome on a stem, with puffs round the cap.
	local cloud = 1.2 * H
	d.cloudTop = cloud
	d.cap = meshItem(ctx, 8, "MK.DomeScallop", 0.55 * H, 1, pal.accent)
	d.stem = meshItem(ctx, 8, "MK.PillarColumn", 0.7 * H, 1, pal.main)
	d.capAt = Kit.pivotAttachment(ctx, "AuraCapCloud", d.capRest + UP * 0.6 * H)
	local puff = ctx.emitter(2, "FB.MistRise", d.capAt)
	puff.Name = "AuraBeatCapPuff"
	puff.Rate = 0
	puff.Color = ColorSequence.new(pal.accent, pal.main)
	puff.Shape = Enum.ParticleEmitterShape.Sphere
	puff.Speed = NumberRange.new(0.05 * H, 0.15 * H)
	puff.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15 * H), NumberSequenceKeypoint.new(1, 0.3 * H) })
	puff.LightEmission = 0.4
	puff.Lifetime = NumberRange.new(1.2, 1.6)
	d.puff = puff
	local light = ctx.items(10)[1]
	if light then
		light.brightness = 0.6
	end
end

function Sig.beat(ctx, i, p, f)
	local d = ctx.data
	if i == 0 then
		d.stage, d.p, d.puffed = nil, nil, nil
		return
	end
	d.stage, d.p = i, p
	if i == 2 and p > 0.35 and not d.puffed then
		d.puffed = true
		if d.puff and not f.penHeld then
			Kit.emit(ctx, d.puff, if f.reduced then 2 else 5)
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
	local shown = f.visible and not f.penHeld

	-- Row 7: the orbits and beads.
	local centre = d.orbitAt.WorldPosition
	for _, ring in d.rings do
		local roll = math.rad(ROLLS[ring.i])
		local precess = t * 0.15 + ring.i
		local frame = CFrame.new(centre) * pivot.Rotation * CFrame.Angles(0, math.sin(precess) * math.rad(8), roll)
		local alpha = if shown then d.ringOpacity * f.strength else 0
		local n = #ring.segs
		for s, seg in ring.segs do
			local a0, a1 = (s - 1) / n * math.pi * 2, s / n * math.pi * 2
			local p0 = frame * Vector3.new(math.cos(a0) * d.ringA, 0, math.sin(a0) * d.ringB)
			local p1 = frame * Vector3.new(math.cos(a1) * d.ringA, 0, math.sin(a1) * d.ringB)
			local len = (p1 - p0).Magnitude
			seg.Size = Vector3.new(len * 1.08, seg.Size.Y, seg.Size.Z)
			seg.CFrame = CFrame.lookAt((p0 + p1) * 0.5, p1) * CFrame.Angles(0, math.pi * 0.5, 0)
			seg.Transparency = 1 - alpha
		end
		local bead = ring.bead
		if bead then
			local a = t * math.pi * 2 / PERIODS[ring.i] + ring.i * 2.1
			bead.state.place = frame * CFrame.new(math.cos(a) * d.ringA, 0, math.sin(a) * d.ringB) * CFrame.Angles(0, a, 0)
			bead.state.k, bead.state.a = 1, 1
		end
	end

	-- Row 8: the suns bob; they circle closer in the converge and drift apart in the decay.
	local close = 0
	if stage == 1 then
		close = Kit.smooth(p)
	elseif stage == 2 then
		close = 1
	elseif stage == 3 then
		close = 1 - Kit.smooth(p)
	end
	local mid = (d.suns[1].a.WorldPosition + d.suns[2].a.WorldPosition) * 0.5
	for i, s in d.suns do
		local home = s.a.WorldPosition
		local bob = math.sin(t * math.pi * 2 / 4 + i * math.pi) * 0.03 * H
		local rel = home - mid
		local ang = close * math.pi * 1.2
		local turned = CFrame.Angles(0, ang, 0):VectorToWorldSpace(rel) * (1 - 0.55 * close)
		local pos = mid + turned + UP * (bob + close * 0.1 * H)
		for _, m in { s.shell, s.core } do
			if m then
				m.state.place = CFrame.new(pos)
				m.state.k, m.state.a = 1, 1
			end
		end
	end

	-- The cap cloud rises at the peak and thins in the decay.
	local rise, alpha = 0, 0
	if stage == 2 then
		rise = Kit.smooth(math.clamp((p - 0.15) / 0.7, 0, 1))
		alpha = math.min(1, math.max(0, (p - 0.1) / 0.2))
	elseif stage == 3 then
		rise, alpha = 1, 1 - Kit.smooth(p)
	end
	if f.reduced and stage == 2 then
		rise, alpha = 1, 1
	end
	local base = pivot:PointToWorldSpace(d.capRest)
	local top = base + UP * (d.cloudTop * rise)
	if d.stem then
		local len = math.max(0.05, (top - base).Magnitude - 0.1 * H)
		d.stem.state.place = CFrame.new(base + UP * (len * 0.5)) * pivot.Rotation
		d.stem.state.k = math.max(0.05, len / (0.7 * H))
		d.stem.state.a = alpha * 0.85
	end
	if d.cap then
		d.cap.state.place = CFrame.new(top) * pivot.Rotation
		d.cap.state.k = math.max(0.05, 0.4 + 0.6 * rise)
		d.cap.state.a = alpha * 0.9
	end
	d.capAt.WorldPosition = top
end

function Sig.destroy(ctx)
	table.clear(ctx.data)
end

return Sig
