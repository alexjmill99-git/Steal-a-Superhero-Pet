--!nonstrict
-- S56 Longnight: signature module for its tier V aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/S56.md (rows arrive from PetAuraCatalog).
--
-- The black sun hangs upright behind the shoulders, on the far side of the pet from the camera, facing the camera,
-- so the leopard always stands in front of it. One invisible carrier part (the "sun frame", +Z toward the camera)
-- carries every disc-plane layer:
--   row 4   the Bloom, accent, behind the disc (the corona's glow)
--   row 8   AK.Disc, the black sun, dark and unlit
--   row 9   AK.Annulus behind the disc, turning in its plane once in 20 s, with CU.Corona on it. The corona is drawn
--           as a 1.6H camera-facing card stepped through its 64 frames, because a 1.6H particle would break the
--           9-stud particle cap and the bake's bright rim must meet the 1.2H disc's edge
--   row 10  three TX.Loop prominences arcing off the disc rim and back (MV.Grow: rise 2 s, hold 2 s, fall 2 s)
--   row 11  three deep spots drifting across the disc face, 10 s a crossing
--   row 12  sparkles orbiting the disc rim in the disc's plane, 0.6H out, 5 s a turn
-- and on the floor:
--   row 1   CU.LivingShadow, the leopard's own top-down shadow, squashed long and set back so it lies 1.4R away
--           from the feet behind the pet, tinted dark with a deep edge (alpha-blended)
--   row 2   CU.ProwlShadow, a second leopard shadow walking its own 0.8R ring every 9 s: a flat two-sided plate on
--           the floor, its feet on the ring, stepping through the baked 16-frame walk
-- The 9 s beat: the corona brightens on one side (0.7 s); a flare loop whips out to 2R and the ProwlShadow stands up
-- beside the pet at 60% for a second (1.4 s); it pours back into the floor (1.2 s). Reduced Effects holds the peak
-- pose (shadow standing, flare out) without the flash.
local Kit = require(script.Parent.AuraKit)

local Sig = {}
Sig.skip = { [2] = true } -- the walking shadow is a plate card, built here

local TAU = math.pi * 2
local GROW_RISE, GROW_HOLD, GROW_FALL = 2, 2, 2
local SPOT_CROSS = 10
local WALK_FPS = 16

local function bone(ctx, name)
	local skin = ctx.model.PrimaryPart
	local b = skin and skin:FindFirstChild(name, true)
	return if b and b:IsA("Bone") then b else nil
end

local function length(ctx, row, default)
	return row.size and ctx.length(row.size.value, row.size.unit) or default
end

function Sig.prepare(ctx)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	d.body = bone(ctx, "Body")
	-- The shoulders: between the two front leg roots.
	local fl, fr = bone(ctx, "FrontL"), bone(ctx, "FrontR")
	d.shoulder = if fl and fr then (Kit.rest(ctx, fl) + Kit.rest(ctx, fr)) * 0.5 else Vector3.new(0, 0.65 * H, -0.08 * ctx.L)

	-- The sun frame.
	local sun = Instance.new("Part")
	sun.Name = "AuraSunFrame"
	sun.Size = Vector3.new(0.05, 0.05, 0.05)
	sun.Transparency = 1
	sun.Anchored = true
	sun.CanCollide, sun.CanQuery, sun.CanTouch, sun.CastShadow = false, false, false, false
	sun.Massless = true
	sun.Parent = ctx.folder
	d.sun = sun
	ctx.sites[8] = { sun }
	ctx.sites[9] = { sun }
	ctx.sites[12] = { sun }
	ctx.sites[4] = { ctx.attachment(sun, "AuraSunBloom", Vector3.new(0, 0, -0.6)) }
	d.spots = {}
	for i = 1, 3 do
		d.spots[i] = ctx.attachment(sun, "AuraSunSpot", Vector3.new(0, 0, 0.08))
	end
	ctx.sites[11] = d.spots

	-- Row 1: the long shadow's print sits back from the feet.
	for _, a in ctx.ground:GetChildren() do
		if a:IsA("Attachment") and a.Name == "AuraGroundPoint" then
			d.groundPoint = a
		end
	end
	local back = ctx.attachment(ctx.ground, "AuraLongShadow", Vector3.new(0, 0, 0.55 * R))
	if d.groundPoint then
		back.CFrame = d.groundPoint.CFrame + Vector3.new(0, 0, 0.55 * R)
	end
	ctx.sites[1] = { back }
	d.longAt = back
end

function Sig.build(ctx)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	local layers = ctx.layers
	d.discR = length(ctx, layers[8], 1.2 * H) * 0.5
	d.spin = 0

	-- Row 1: tint and stretch the long shadow (alpha-blended, dark fill and deep rim are baked as 0.42 and 1.0).
	for _, item in ctx.items(1) do
		local e = item.instance
		e.Color = ColorSequence.new(ctx.palette.deep)
		e.LightEmission = 0
		e.Squash = NumberSequence.new(0.55)
		e.Rotation = NumberRange.new(0)
		d.long = item
	end

	-- Rows 8 and 9: the disc and the annulus face the camera (their flat axis Y turned onto the frame's +Z).
	ctx.movers["S56.Disc"] = function()
		return CFrame.Angles(math.rad(90), 0, 0), 1, 1
	end
	ctx.movers["S56.Ring"] = function(_s, _t, dt)
		d.spin = (d.spin + (dt or 0) * TAU / 20) % TAU
		return CFrame.new(0, 0, -0.15) * CFrame.Angles(math.rad(90), 0, 0) * CFrame.Angles(0, d.spin, 0), 1, 1
	end
	for _, item in ctx.items(8) do
		item.mover = "S56.Disc"
		d.disc = item
	end
	for _, item in ctx.items(9) do
		item.mover = "S56.Ring"
		item.opacity = item.opacity * 0.55 -- the base of the corona; the baked streamers carry the ring
		d.ring = item
	end
	-- The corona card, behind the annulus.
	local coronaSize = length(ctx, layers[9], 1.6 * H)
	-- Just in front of the disc: a BillboardGui is depth-tested at its one point, so behind the disc the whole card
	-- was hidden. The card's centre is only a faint haze and its rim lands on the disc's edge.
	d.coronaAt = ctx.attachment(d.sun, "AuraCorona", Vector3.new(0, 0, 0.06))
	d.corona = Kit.card(ctx, {
		name = "Aura09_Corona",
		texture = ctx.texture("CU.Corona"),
		size = coronaSize,
		adornee = d.coronaAt,
		brightness = 1.6,
	})

	-- Row 12: the rim sparkles orbit in the disc's plane.
	local orow = layers[12]
	local ol = orow.numbers.lengths and orow.numbers.lengths[1]
	local orbitR = ol and ctx.length(ol.value, ol.unit) or 0.6 * H
	local operiod = (orow.numbers.seconds and orow.numbers.seconds[1]) or 5
	for i, item in ctx.items(12) do
		item.mover = "S56.Rim"
		item.state.phase = (i - 1) * TAU / math.max(1, #ctx.items(12))
	end
	ctx.movers["S56.Rim"] = function(s, t)
		local a = (s.phase or 0) + t * TAU / operiod
		return CFrame.new(math.cos(a) * orbitR, math.sin(a) * orbitR, 0.1), 1, 1
	end

	-- Row 10: three prominences, each a beam between two rim points bulging outward.
	local prow = layers[10]
	local colours, opacity = ctx.colours(10)
	d.loopH = length(ctx, prow, 0.4 * H)
	d.loops = {}
	for i = 1, 3 do
		local centre = (i - 1) * TAU / 3 + 0.6
		local a0 = ctx.attachment(d.sun, "AuraLoopA", Vector3.zero)
		local a1 = ctx.attachment(d.sun, "AuraLoopB", Vector3.zero)
		local beam = Instance.new("Beam")
		beam.Name = "Aura10_Prominence"
		beam.Attachment0, beam.Attachment1 = a0, a1
		beam.Texture = ctx.texture("TX.Loop") or ""
		beam.TextureMode = Enum.TextureMode.Stretch
		beam.TextureSpeed = 0.6
		beam.Color = ColorSequence.new(colours[1] or ctx.palette.accent)
		beam.LightEmission, beam.LightInfluence = 1, 0
		beam.FaceCamera = true
		beam.Segments = 16
		beam.Width0, beam.Width1 = 0.07 * H, 0.07 * H
		beam.Transparency = NumberSequence.new(1)
		ctx.register(10, "beam", beam, { opacity = opacity })
		ctx.own(beam, d.sun)
		d.loops[i] = { a0 = a0, a1 = a1, beam = beam, centre = centre, half = 0.22, phase = (i - 1) * 2, opacity = opacity }
	end

	-- Row 11: the spots.
	for i, item in ctx.items(11) do
		item.instance.Speed = NumberRange.new(0)
		item.instance.LightEmission = 0.4
		d.spotLane = d.spotLane or {}
		d.spotLane[i] = ({ -0.35, 0.1, 0.45 })[i] or 0
	end

	-- Row 2: the walking shadow, a two-sided plate card on the floor.
	local wrow = layers[2]
	local wl = wrow.numbers.lengths and wrow.numbers.lengths[1]
	d.walkR = wl and ctx.length(wl.value, wl.unit) or 0.8 * R
	d.walkPeriod = (wrow.numbers.seconds and wrow.numbers.seconds[1]) or 9
	d.walkSize = length(ctx, wrow, 0.8 * H)
	d.prowl = Kit.card(ctx, {
		name = "Aura02_ProwlShadow",
		texture = ctx.texture("CU.ProwlShadow"),
		size = d.walkSize,
		surface = true,
		colour = ctx.palette.dark,
		brightness = 1,
	})
	d.stand = 0

	-- The beat's one-sided brightening: two accent glows on the flare side of the rim.
	d.flareGlow = ctx.attachment(d.sun, "AuraFlareSide", Vector3.zero)
	local g = ctx.emitter(4, "FB.Glow", d.flareGlow)
	g.Rate = 0
	g.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3 * H), NumberSequenceKeypoint.new(0.4, 0.7 * H), NumberSequenceKeypoint.new(1, 0.5 * H) })
	g.Lifetime = NumberRange.new(1.0, 1.2)
	g.Speed = NumberRange.new(0)
	d.flare = g
end

function Sig.beat(ctx, i, p, f)
	local d = ctx.data
	if i == 0 then
		d.stage, d.p, d.brightened = nil, nil, nil
		return
	end
	d.stage, d.p = i, p
end

-- A loop's height through its own rise / hold / fall cycle.
local function growOf(t)
	local cycle = GROW_RISE + GROW_HOLD + GROW_FALL
	local u = t % cycle
	if u < GROW_RISE then
		return Kit.smooth(u / GROW_RISE)
	elseif u < GROW_RISE + GROW_HOLD then
		return 1
	end
	return 1 - Kit.smooth((u - GROW_RISE - GROW_HOLD) / GROW_FALL)
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	if d.stage and not ctx.beating() then
		Sig.beat(ctx, 0, 1, f)
	end
	local stage, p = d.stage, d.p or 0
	if f.reduced and stage then
		stage, p = 2, 0.5
	end
	local pivot = ctx.model:GetPivot()
	local camera = workspace.CurrentCamera

	-- The sun frame: behind the shoulders on the far side from the camera, +Z toward the camera.
	-- Centred on the shoulder height itself, so the 1.6H annulus's top stays under the sheet's 1.8H cap.
	local shoulder = pivot:PointToWorldSpace(d.shoulder)
	local toCam = if camera then camera.CFrame.Position - shoulder else pivot.LookVector * -10
	local flat = Vector3.new(toCam.X, 0, toCam.Z)
	flat = if flat.Magnitude > 1e-3 then flat.Unit else -pivot.LookVector
	local centre = shoulder - flat * (0.5 * ctx.W + 0.35 * H)
	local face = if toCam.Magnitude > 1e-3 then toCam.Unit else flat
	d.sun.CFrame = CFrame.lookAt(centre, centre - face)

	-- Dress the disc and the ring once loaded.
	local disc = d.disc and d.disc.instance
	if disc and not d.disc.dressed then
		d.disc.dressed = true
		disc.Color = ctx.palette.dark
		disc.Material = Enum.Material.SmoothPlastic
		disc.Reflectance = 0
	end
	local ring = d.ring and d.ring.instance
	if ring and not d.ring.dressed then
		d.ring.dressed = true
		ring.Color = ctx.palette.accent
		-- Not Neon: at its 45% transparency Neon still read as a solid yellow hoop; plastic stays amber.
		ring.Material = Enum.Material.SmoothPlastic
	end

	-- The corona card steps through its 64 frames (3.2 s), brighter through the beat.
	if d.corona then
		d.corona.set(math.floor(now * 20) % 64)
		local boost = if stage == 1 then 0.25 * p elseif stage == 2 then 0.25 elseif stage == 3 then 0.25 * (1 - p) else 0
		d.corona.alpha((0.85 + boost) * f.strength)
	end
	-- The flare side: the first loop's side of the rim.
	local flareA = d.loops[1] and d.loops[1].centre or 0
	if stage == 1 and not d.brightened and not f.reduced then
		d.brightened = true
		d.flareGlow.Position = Vector3.new(math.cos(flareA), math.sin(flareA), 0) * d.discR * 0.95 + Vector3.new(0, 0, -0.4)
		Kit.emit(ctx, d.flare, 2)
	end

	-- Prominences.
	for i, l in d.loops do
		local h = d.loopH * growOf(now + l.phase)
		if i == 1 and stage == 2 then
			h = math.max(h, 2 * R * Kit.smooth(math.min(1, p * 3)))
		elseif i == 1 and stage == 3 then
			h = math.max(h, 2 * R * (1 - Kit.smooth(p)))
		end
		for k, a in { l.a0, l.a1 } do
			local ang = l.centre + (if k == 1 then -l.half else l.half)
			local out = Vector3.new(math.cos(ang), math.sin(ang), 0)
			local pos = out * d.discR * 0.98 + Vector3.new(0, 0, 0.05)
			a.CFrame = CFrame.fromMatrix(pos, out, Vector3.new(-out.Y, out.X, 0))
		end
		l.beam.CurveSize0, l.beam.CurveSize1 = h * 1.3, -h * 1.3
		local show = math.clamp(h / math.max(d.loopH, 1e-3), 0, 1)
		l.beam.Transparency = NumberSequence.new(1 - l.opacity * show * f.strength)
		l.beam.Width0 = 0.07 * H * (1 + math.min(2, h / math.max(d.loopH, 1e-3)) * 0.3)
		l.beam.Width1 = l.beam.Width0
	end

	-- Spots crossing the disc face.
	for i, a in d.spots do
		local lane = (d.spotLane and d.spotLane[i] or 0) * d.discR
		local chord = math.sqrt(math.max(0, d.discR ^ 2 - lane ^ 2)) * 0.85
		local u = ((now + i * SPOT_CROSS / 3) % SPOT_CROSS) / SPOT_CROSS
		a.Position = Vector3.new(chord * (2 * u - 1), lane, 0.08)
	end

	-- The walking shadow: feet on its ring, walking round, flat on the floor; it stands up in the peak.
	if d.prowl and d.prowl.plate then
		local stand = 0
		if stage == 2 then
			stand = Kit.smooth(math.min(1, p * 3))
		elseif stage == 3 then
			stand = 1 - Kit.smooth(math.min(1, p * 1.5))
		end
		d.stand = stand
		local groundY = if f.groundY then f.groundY else pivot.Position.Y
		local a = -now * TAU / d.walkPeriod
		local out = pivot:VectorToWorldSpace(Vector3.new(math.cos(a), 0, math.sin(a)))
		local up = Vector3.yAxis
		local feet = Vector3.new(pivot.Position.X, groundY + 0.04, pivot.Position.Z) + out * d.walkR
		-- Standing: beside the pet at its flank, facing the camera's side.
		local y = (out * math.cos(stand * math.pi * 0.5) + up * math.sin(stand * math.pi * 0.5)).Unit
		local tangent = up:Cross(out).Unit
		local x = y:Cross(tangent).Unit
		d.prowl.place(CFrame.fromMatrix(feet + y * d.walkSize * 0.5, x, y))
		d.prowl.set(math.floor(now * WALK_FPS) % 64)
		local alpha = 0.8 * (1 - stand) + 0.6 * stand
		d.prowl.alpha(alpha * f.strength)
	end
end

function Sig.destroy(ctx)
	local d = ctx.data
	if d.corona then
		d.corona.destroy()
	end
	if d.prowl then
		d.prowl.destroy()
	end
	table.clear(d)
end

return Sig
