--!nonstrict
-- F01 Razorlynx: signature module for its tier VI aura (source character: Goku; idle flame silver-white with a
-- crimson root, gold only in the rare variant).
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/F01.md (rows arrive from PetAuraCatalog).
--
-- Placed here:
--   row 2   CU.DustSkirt gusts: one print every 1.5 s at the row's rate share, played over its 1.5 s bake
--   row 3   eight floor pebbles scattered 0.4R to 1.0R on the ground carrier, each rising 0.2H to 0.9H over 3 s,
--           fading and restarting, staggered so two are always near the top; shaded floor colour
--   row 8   nine tuft licks: four legs, the tail root, two cheek tufts (offset from the head) and the two ears;
--           each points straight up
--   row 9   low on the chest, below the chin
--   row 10  bolts flash 3 frames between random pairs of body anchors every 0.8 to 1.6 s
--   row 11  the paw orb (AK.OrbUV) between the forepaws with FB.Strand streamers pulled inward; only after 2 s idle
--   row 13  the three updraft pebbles take the shaded floor colour
--   row 14  the light flickers on each flame step (the FlameStep bake holds each silhouette 5/12 s)
-- The beat (8 s): BT.Gather 0.4 s (flames shrink to 0.8H, pebbles drop, the dust skirt draws in toward the feet);
-- peak 1.2 s (BT.Burst and BT.Flash, white at the core, flames to 2.2H, a dust ring to 1.6R, pebbles leap, bolts
-- triple); decay 1.5 s. Every fourth beat the flame turns gold with a core-white centre for 3 s and the bolts stay
-- tripled. States: moving leans the flames back 25 degrees and sparks the paws; below half health the claws glow
-- hot and the bolts stay on; entrance is a flash and a first burst.
local Kit = require(script.Parent.AuraKit)

local Sig = {}

local UP = Vector3.yAxis
local STEP = 5 / 12 -- FlameStep silhouette hold
local SKIRT_LIFE = 1.5
local PEBBLES = 8
local VARIANT_EVERY = 4
local VARIANT_TIME = 3

Sig.skip = { [11] = true }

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

-- A mesh item registered on a row and drawn where the signature places it (Kit.absolute).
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

local function floorColour(ctx, origin: Vector3)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { ctx.model, ctx.folder, ctx.ground }
	local hit = workspace:Raycast(origin + UP * 2, -UP * (ctx.H * 4 + 20), params)
	if not hit then
		return nil
	end
	if hit.Instance:IsA("Terrain") then
		local ok, c = pcall(function()
			return workspace.Terrain:GetMaterialColor(hit.Material)
		end)
		return ok and c or nil
	end
	return hit.Instance.Color
end

local function sequenceOf(list)
	local keys = {}
	for i, c in list do
		table.insert(keys, ColorSequenceKeypoint.new(if #list == 1 then 0 else (i - 1) / (#list - 1), c))
	end
	if #keys == 1 then
		table.insert(keys, ColorSequenceKeypoint.new(1, keys[1].Value))
	end
	return ColorSequence.new(keys)
end

function Sig.prepare(ctx)
	local d = ctx.data
	local H, W, L = ctx.H, ctx.W, ctx.L
	local lo, hi = Kit.bounds(ctx)
	d.lo, d.hi = lo, hi
	local head, body = bone(ctx, "Head"), bone(ctx, "Body")
	local h = if head then Kit.rest(ctx, head) else Vector3.new(0, 0.55 * H, -0.1 * L)
	local b = if body then Kit.rest(ctx, body) else Vector3.new(0, 0.35 * H, 0)
	d.bodyRest = b

	-- Row 8: four legs, the tail root, two cheek tufts and two ear tufts.
	local limbs = {}
	for _, name in { "FrontPawL", "FrontPawR", "HindPawL", "HindPawR", "TailBase", "EarL", "EarR" } do
		local bn = bone(ctx, name)
		if bn then
			table.insert(limbs, Kit.boneAttachment(ctx, bn, "AuraTuft", Vector3.zero))
		end
	end
	for _, s in { -1, 1 } do
		table.insert(limbs, at(ctx, head, "AuraCheekTuft", h + Vector3.new(s * 0.2 * W, -0.04 * H, -0.02 * L)))
	end
	ctx.sites[8] = limbs
	-- Row 9: low on the chest, under the chin.
	ctx.sites[9] = { at(ctx, body, "AuraChestLow", Vector3.new(0, b.Y - 0.12 * H, lo.Z + 0.22 * L)) }
	-- Row 10: the bolt's own attachment, moved between anchor pairs at each flash.
	d.boltAt = Kit.pivotAttachment(ctx, "AuraBolt", b)
	ctx.sites[10] = { d.boltAt }
	d.anchors = {}
	for _, name in { "Head", "EarL", "EarR", "FrontPawL", "FrontPawR", "HindPawL", "HindPawR", "TailBase", "Body" } do
		local bn = bone(ctx, name)
		if bn then
			table.insert(d.anchors, bn)
		end
	end
	-- Row 11: between the forepaws.
	local pl, pr = bone(ctx, "FrontFootL") or bone(ctx, "FrontPawL"), bone(ctx, "FrontFootR") or bone(ctx, "FrontPawR")
	local mid = if pl and pr then (Kit.rest(ctx, pl) + Kit.rest(ctx, pr)) * 0.5 else Vector3.new(0, 0, lo.Z + 0.2 * L)
	d.orbAt = Kit.pivotAttachment(ctx, "AuraPawOrb", Vector3.new(mid.X, 0.1 * H, mid.Z - 0.05 * L))
	-- Row 3: eight pebbles on the ground carrier.
	d.pebbles = {}
	for i = 1, PEBBLES do
		local a = (i - 1) / PEBBLES * math.pi * 2 + 0.6 * math.sin(i * 1.7)
		local rr = ctx.R * (0.4 + 0.6 * ((i * 0.618034) % 1))
		d.pebbles[i] = { x = math.cos(a) * rr, z = math.sin(a) * rr, phase = ((i - 1) * 3 / PEBBLES) % 3 }
	end
end

function Sig.build(ctx)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	local pal = ctx.palette

	-- Row 2: the dust skirt plays its own 1.5 s bake, one print per gust.
	d.skirt = ctx.items(2)
	d.skirtSize = math.min(9, ctx.length(ctx.layers[2].size.value, ctx.layers[2].size.unit))
	for _, item in d.skirt do
		local e = item.instance
		e.Lifetime = NumberRange.new(SKIRT_LIFE)
		e.Rotation = NumberRange.new(0, 360)
		item.gustRate = item.rate
		item.rate = 0
	end
	d.nextGust = 0

	-- Row 3: the eight pebbles.
	d.pebbleItems = {}
	local size = ctx.length(ctx.layers[3].size.value, ctx.layers[3].size.unit)
	for i = 1, PEBBLES do
		local item = meshItem(ctx, 3, "MK.BoulderRound", size, 1, pal.dark)
		if item then
			item.i = i
			d.pebbleItems[i] = item
		end
	end

	-- Row 6 and 8: flames; keep their base sizes for the gather and the peak.
	d.flames = {}
	for _, row in { 6, 7, 8 } do
		for _, item in ctx.items(row) do
			local e = item.instance
			local s = math.min(9, ctx.length(ctx.layers[row].size.value, ctx.layers[row].size.unit))
			item.baseSize = s
			item.baseSpeed = e.Speed
			table.insert(d.flames, item)
			if row == 8 then
				e.EmissionDirection = Enum.NormalId.Top
				e.SpreadAngle = Vector2.new(4, 4)
				e.Speed = NumberRange.new(0.15 * H, 0.3 * H)
				item.baseSpeed = e.Speed
			end
		end
	end
	-- Row 5: the sheet's "Transparency 0.7" for the bloom.
	for _, item in ctx.items(5) do
		item.opacity = 0.3
	end
	-- Rows 6 and 7 at full opacity stacked ~40 pale sprites into a white wall over the lynx (Play, 12 Dec). They
	-- fade in and thin out over life like the shroud, at 55% and 45%, so the silhouette and face stay readable
	-- (decision recorded in the AB13 review with before/after stills).
	for row, o in { [6] = 0.55, [7] = 0.45 } do
		for _, item in ctx.items(row) do
			item.opacity = o
			item.instance:SetAttribute("AuraFade", true)
		end
	end
	-- Row 6: tips reach about 1.7H.
	for _, item in ctx.items(6) do
		local e = item.instance
		-- A FlameStep lives 1.67 s and a 0.8H particle already spans 1.6H: a slow rise carries the tips to 1.7H.
		e.Speed = NumberRange.new(0.12 * H, 0.22 * H)
		e.Acceleration = Vector3.zero
		e.SpreadAngle = Vector2.new(10, 10)
		item.baseSpeed = e.Speed
	end
	d.flameColours = {}
	for _, row in { 6, 7, 8, 9 } do
		local list = {}
		for _, c in ctx.layers[row].colours or {} do
			table.insert(list, pal[c.key])
		end
		d.flameColours[row] = list
	end

	-- Row 10: bolts flash from the signature (bursts counted).
	d.bolts = ctx.items(10)
	for _, item in d.bolts do
		item.mover = nil
		item.rate = 0
		local e = item.instance
		e.Lifetime = NumberRange.new(3 / 60 * 4)
		e.Size = NumberSequence.new(math.min(9, 0.5 * H))
		e.LightEmission = 1
		e.Shape = Enum.ParticleEmitterShape.Sphere
		e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	end
	d.nextBolt = 0

	-- Row 11: the paw orb and its inward streamers.
	local orbSize = ctx.length(ctx.layers[11].size.value, ctx.layers[11].size.unit)
	d.orb = meshItem(ctx, 11, "AK.OrbUV", orbSize, 1, pal.core, Enum.Material.Neon)
	local strand = ctx.emitter(11, "FB.Strand", d.orbAt)
	strand.Name = "Aura11_Streamers"
	strand.Texture = ctx.texture("FB.Strand")
	strand.Color = ColorSequence.new(pal.arcs, pal.core)
	strand.Shape = Enum.ParticleEmitterShape.Sphere
	strand.ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward
	strand.Speed = NumberRange.new(-0.5 * orbSize * 4)
	strand.Drag = 3
	strand.Orientation = Enum.ParticleOrientation.VelocityParallel
	strand.Size = NumberSequence.new(orbSize * 0.8)
	strand.LightEmission = 1
	strand.Lifetime = NumberRange.new(0.5, 0.7)
	strand:SetAttribute("AuraFade", true)
	d.strand = ctx.register(11, "emitter", strand, {
		rate = ctx.layers[11].rate or 6,
		opacity = 1,
		mover = "MV.Lock",
		state = ctx.state(ctx.layers[11], 1, 1),
	})
	d.orbShown = 0

	-- Row 12: the claw glint.
	d.claws = ctx.items(12)
	for _, item in d.claws do
		item.baseRate = item.rate
	end
	-- Row 13: updraft pebbles.
	d.updraft = ctx.items(13)
	-- Row 14: the light.
	d.light = ctx.items(14)[1]
	if d.light then
		d.light.brightness = 0.9
		d.lightBase = 0.9
	end

	-- The beat's dust ring (BT.RingOut): main dust out to 1.6R.
	local point = ctx.ground:FindFirstChild("AuraGroundPoint")
	local ring = point and point:FindFirstChild("AuraRingOut")
	if ring then
		ring.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, math.min(9, 0.4 * R)),
			NumberSequenceKeypoint.new(1, math.min(9, 1.6 * R)),
		})
		ring.Color = ColorSequence.new(pal.main)
	end
	-- Paw sparks while moving (locked to the paws, so nothing is left behind).
	d.scuffs = {}
	for _, name in { "FrontFootL", "FrontFootR", "HindPawL", "HindPawR" } do
		local bn = bone(ctx, name)
		if bn then
			local a = Kit.boneAttachment(ctx, bn, "AuraScuff", Vector3.zero)
			local e = ctx.emitter(12, "FB.Sparkle", a)
			e.Name = "Aura12_Scuff"
			e.Color = ColorSequence.new(pal.hot)
			e.Rate = 0
			e.Speed = NumberRange.new(0.05 * H, 0.15 * H)
			e.SpreadAngle = Vector2.new(60, 60)
			e.EmissionDirection = Enum.NormalId.Top
			table.insert(d.scuffs, ctx.register(12, "emitter", e, { rate = 0, opacity = 1 }))
		end
	end
	d.entered = false
	d.beats = 0
end

function Sig.beat(ctx, i, p, f)
	local d = ctx.data
	if i == 0 then
		d.stage, d.p, d.counted = nil, nil, nil
		return
	end
	if not d.counted then
		d.counted = true
		d.beats += 1
		if d.beats % VARIANT_EVERY == 0 then
			d.variantUntil = os.clock() + VARIANT_TIME
		end
	end
	d.stage, d.p = i, p
end

local function boltFlash(ctx, f, n)
	local d = ctx.data
	local anchors = d.anchors
	if #anchors < 2 or not d.boltAt then
		return
	end
	for _ = 1, n do
		local a = anchors[math.random(1, #anchors)]
		local b = anchors[math.random(1, #anchors)]
		if a == b then
			b = anchors[(table.find(anchors, a) % #anchors) + 1]
		end
		local mid = (a.WorldPosition + b.WorldPosition) * 0.5
		d.boltAt.WorldPosition = mid
		for _, item in d.bolts do
			local e = item.instance
			if e and e.Parent then
				local dist = (a.WorldPosition - b.WorldPosition).Magnitude
				e.Size = NumberSequence.new(math.min(9, 0.5 * ctx.H)) -- the sheet's 0.5H
				Kit.emit(ctx, e, 1)
			end
		end
	end
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	local H = ctx.H
	local pal = ctx.palette
	local pivot = Kit.frame(ctx)
	if d.stage and not ctx.beating() then
		Sig.beat(ctx, 0, 1, f)
	end
	local stage, p = d.stage, d.p or 0
	local t = os.clock()
	local runs = f.visible and not f.penHeld
	local variant = d.variantUntil and t < d.variantUntil
	local hurt = (f.healthFraction or 1) < 0.5

	-- Entrance: a flash and a first burst the first time it is seen.
	if not d.entered and f.visible then
		d.entered = true
		d.entranceAt = t
		for _, item in d.flames do
			if item.instance and item.instance.Parent then
				Kit.emit(ctx, item.instance, if f.reduced then 2 else 4)
			end
		end
	end
	local entrance = d.entranceAt and (t - d.entranceAt) < 0.6
	if entrance and d.light then
		d.light.beatBright = 1 + (if f.reduced or f.reduceFlashes then 0.3 else 0.9) * math.sin((t - d.entranceAt) / 0.6 * math.pi)
		d.entranceLit = true
	elseif d.entranceLit and d.light then
		d.entranceLit = false
		if not ctx.beating() then
			d.light.beatBright = nil
		end
	end

	-- Row 2: gusts 1.5 s apart; in the gather the skirt draws in toward the feet.
	if runs and t >= d.nextGust then
		d.nextGust = t + SKIRT_LIFE
		for _, item in d.skirt do
			local e = item.instance
			if e and e.Parent then
				Kit.emit(ctx, e, 1)
			end
		end
	end
	local inward = stage == 1
	if inward ~= d.skirtIn then
		d.skirtIn = inward
		for _, item in d.skirt do
			local e = item.instance
			if inward then
				e.Size = NumberSequence.new({
					NumberSequenceKeypoint.new(0, d.skirtSize),
					NumberSequenceKeypoint.new(1, d.skirtSize * 0.35),
				})
			else
				e.Size = NumberSequence.new(d.skirtSize)
			end
		end
	end

	-- Floor colour, shaded 35% toward dark, for the pebbles (once a second).
	if not d.nextFloor or t >= d.nextFloor then
		d.nextFloor = t + 1
		local c = floorColour(ctx, pivot.Position) or Color3.fromRGB(120, 110, 100)
		d.stone = c:Lerp(pal.dark, 0.35)
		for _, item in d.pebbleItems do
			if item.instance then
				item.instance.Color = d.stone
			end
		end
		for _, item in d.updraft do
			if item.instance then
				item.instance.Color = d.stone
			end
		end
	end

	-- Row 3: the pebbles rise 0.2H to 0.9H over 3 s, fade and restart; they drop in the gather and leap at the peak.
	local g = ctx.ground.CFrame
	for i, item in d.pebbleItems do
		local s = d.pebbles[i]
		local q = ((t + s.phase) % 3) / 3
		local y = (0.2 + 0.7 * q) * H
		local a = math.min(1, q * 6, (1 - q) * 5)
		if stage == 1 then
			y *= 1 - 0.6 * Kit.smooth(p)
		elseif stage == 2 then
			-- Leap from where the gather left them (a jump back to full height read as a 3.6-stud pop in Play).
			local back = Kit.smooth(math.clamp(p / 0.5, 0, 1))
			y = y * (0.4 + 0.6 * back) + (if f.reduced then 0.15 else 0.3 * math.sin(math.clamp(p, 0, 1) * math.pi)) * H
		end
		item.state.place = g * CFrame.new(s.x, y, s.z) * CFrame.Angles(t * 0.7 + i, t * 0.5, 0)
		item.state.k, item.state.a = 1, if runs then a else 0
	end

	-- Flames: the gather shrinks them toward 0.8H, the peak throws them toward 2.2H, moving leans them back.
	local speedK = 1
	if stage == 1 then
		speedK = 1 - 0.5 * Kit.smooth(p)
	elseif stage == 2 then
		speedK = 1 + 0.65 * math.sin(math.clamp(p, 0, 1) * math.pi)
	end
	local lean = if f.moving then math.tan(math.rad(25)) else 0
	local back = pivot.LookVector * -1
	local key = math.floor(speedK * 20) * 10 + (if f.moving then 1 else 0)
	if key ~= d.flameKey then
		d.flameKey = key
		for _, item in d.flames do
			local e = item.instance
			if e and e.Parent and item.baseSpeed then
				e.Speed = NumberRange.new(item.baseSpeed.Min * speedK, item.baseSpeed.Max * speedK)
			end
		end
		for _, row in { 6, 7, 15 } do
			for _, item in ctx.items(row) do
				local e = item.instance
				if e and e.Parent then
					local up = e.Acceleration.Y
					e.Acceleration = Vector3.new(0, up, 0) + back * (0.6 * H * lean)
				end
			end
		end
	end
	if f.moving then
		-- Keep the lean in the pet's current heading.
		for _, row in { 6, 7, 15 } do
			for _, item in ctx.items(row) do
				local e = item.instance
				if e and e.Parent then
					e.Acceleration = Vector3.new(0, e.Acceleration.Y, 0) + back * (0.6 * H * lean)
				end
			end
		end
	elseif d.wasMoving then
		for _, row in { 6, 7, 15 } do
			for _, item in ctx.items(row) do
				local e = item.instance
				if e and e.Parent then
					e.Acceleration = Vector3.new(0, e.Acceleration.Y, 0)
				end
			end
		end
	end
	d.wasMoving = f.moving

	-- Colours: white at the core at the peak, gold in the rare variant.
	local white = if stage == 2 then math.sin(math.clamp(p, 0, 1) * math.pi) * 0.6 else 0
	-- Fix round 1: at follow distance the peak's burst stacked into a white dome that washed out the lynx's outline.
	-- The body flames thin by up to 65% through the peak (40% was not enough at follow distance), the least change that keeps the sheet's size and white core.
	local thin = 1 - 0.65 * (if stage == 2 then math.sin(math.clamp(p, 0, 1) * math.pi) else 0)
	for row, o in { [6] = 0.55, [7] = 0.45 } do
		for _, item in ctx.items(row) do
			item.opacity = o * thin
		end
	end
	local ckey = (if variant then 1000 else 0) + math.floor(white * 10 + 0.5)
	if ckey ~= d.colourKey then
		d.colourKey = ckey
		for _, row in { 6, 7, 8, 9 } do
			local list = {}
			for k, c in d.flameColours[row] do
				local col = c
				if variant then
					col = if k == #d.flameColours[row] then pal.core else pal.gold
				end
				table.insert(list, col:Lerp(pal.core, white))
			end
			local cs = sequenceOf(list)
			for _, item in ctx.items(row) do
				if item.instance and item.instance:IsA("ParticleEmitter") then
					item.instance.Color = cs
				end
			end
		end
		if d.light and d.light.instance then
			d.light.instance.Color = if variant then pal.gold else pal.main
		end
	end

	-- Row 10: bolts every 0.8 to 1.6 s; tripled at the peak and in the variant; on all the time below half health.
	if runs and not f.quiet and t >= d.nextBolt then
		local tripled = stage == 2 or variant
		local gap = if hurt then 0.35 else 0.8 + 0.8 * math.random()
		if tripled then
			gap = math.min(gap, 0.4)
		end
		d.nextBolt = t + gap
		boltFlash(ctx, f, if tripled then 3 else 1)
	end

	-- Row 11: the paw orb shows after 2 s idle.
	local want = if runs and (f.idleTime or 0) > 2 and not f.quiet then 1 else 0
	d.orbShown += (want - d.orbShown) * math.min(1, dt * 4)
	if d.orb and d.orbAt then
		local bob = math.sin(t * math.pi) * 0.05 * H
		d.orb.state.place = CFrame.new(d.orbAt.WorldPosition + UP * bob)
		d.orb.state.k = math.max(0.05, d.orbShown)
		d.orb.state.a = d.orbShown
		if d.orb.instance and not d.orbDressed then
			d.orbDressed = true
			d.orb.instance.Color = pal.core
		end
	end
	if d.strand then
		d.strand.beatRate = if d.orbShown > 0.5 then 1 else 0
	end

	-- Row 12: claws glow hot below half health; paw sparks while moving.
	for _, item in d.claws do
		item.rate = (item.baseRate or 0) * (if hurt then 3 else 1)
	end
	for _, item in d.scuffs do
		item.rate = if f.moving then 3 else 0
	end

	-- Row 14: the light flickers on each flame step.
	if d.light and d.lightBase then
		local stepIndex = math.floor(t / STEP)
		local flick = 0.85 + 0.15 * ((stepIndex * 0.618034) % 1)
		d.light.brightness = d.lightBase * flick
	end
end

function Sig.destroy(ctx)
	table.clear(ctx.data)
end

return Sig
