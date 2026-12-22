--!nonstrict
-- S31 Blueflash: signature module for its special aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/S31.md (rows arrive from PetAuraCatalog).
--
-- The generic builders make every row; this module places what they cannot:
--   row 1   the dial print plays CU.DialRing, GP.Dial with its minor ticks masked out ("mask the ticks to 12")
--   row 2   six CU.StoredFlash placed around at 1.3R, 0.3H to 1.0H; each sits dim and brightens over its own 3 to
--           7 s delay (the OneShot sheet stretched over that delay), then resets with a new delay
--   rows 4, 11, 12  the lantern (the Abdomen's CastOrigin): Bloom and Light pulse together every 1.2 s like a
--           firefly (Light 0.4 to 0.9), the Orbit motes circle it
--   row 8   CU.BeetleSpirit stands 0.5R behind, its feet on the floor, breathing in the bake's own 4 s loop: the
--           sheet played twice (dark alpha-blended at 55%, main additive)
--   row 9   the twelve streaks leave the spirit's two fists together, fanned forward: a 0.6 s flurry every 4 s
--   row 10  the glyphs drift either side of the spirit
-- and runs the 8 s beat: the lantern dims and CU.DrainRing spreads from the floor (0.6 s); every emitter freezes
-- and the ring holds at 1.8R with the aura's colours drained to grey (1 s); everything resumes and all six stored
-- flashes pop at once in FB.ShockPop, main (0.8 s). Reduced Effects holds the peak pose without the pops.
local Kit = require(script.Parent.AuraKit)

local Sig = {}

Sig.skip = { [8] = true }

local SPIRIT = 4 -- the spirit's baked breath
local PULSE = 1.2 -- the lantern's firefly pulse
local FLURRY = 0.6 -- row 9's flurry window
local DRAIN = 2.4 -- CU.DrainRing's baked life: anticipation, peak and decay
local DRAIN_FILL = 0.94 -- the ring's diameter at full spread, as a fraction of the cell
local HEIGHTS = { 0.3, 0.65, 1.0, 0.45, 0.85, 0.55 } -- row 2's six flashes, in H

-- Mask geometry of CU.BeetleSpirit (pet-auras/AB4/silhouettes S31_beetle, drawn at 92% of the cell):
-- feet at 0.914 of the card from its top, fists at +-0.359 of its width and 0.288 from its top.
local FEET, FIST_X, FIST_Y = 0.914, 0.359, 0.288

local function lantern(ctx)
	local found
	for _, d in ctx.model:GetDescendants() do
		if d.Name == "CastOrigin" and (d:IsA("Attachment") or d:IsA("Bone")) then
			return d
		elseif d:IsA("Bone") and d.Name == "Abdomen" then
			found = d
		end
	end
	return found
end

function Sig.prepare(ctx)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	local lo, hi = Kit.bounds(ctx)
	local cx, cz = (lo.X + hi.X) * 0.5, (lo.Z + hi.Z) * 0.5
	d.cx, d.cz = cx, cz

	-- Rows 4, 11, 12: the lantern.
	local light = lantern(ctx)
	if light then
		d.lantern = light
		ctx.sites[4] = { light }
		ctx.sites[11] = { light }
		ctx.sites[12] = { light }
	end

	-- Row 2: six stored flashes around at 1.3R.
	d.flashSites = {}
	for i = 1, 6 do
		local a = math.rad(30 + 60 * (i - 1))
		local p = Vector3.new(cx + math.cos(a) * 1.3 * R, HEIGHTS[i] * H, cz + math.sin(a) * 1.3 * R)
		d.flashSites[i] = Kit.pivotAttachment(ctx, ("AuraStoredFlash%d"):format(i), p)
	end
	ctx.sites[2] = d.flashSites

	-- Row 8: the spirit, 0.5R behind the body's centre, its feet on the floor.
	local size = 1.6 * H
	local back = cz + 0.5 * R
	d.spiritSize = size
	d.spirit = Kit.pivotAttachment(ctx, "AuraBeetleSpirit", Vector3.new(cx, (FEET - 0.5) * size, back))

	-- Row 9: the spirit's fists. Each fist's six streaks get a fixed bearing in the forward fan.
	local fistY = (FEET - FIST_Y) * size
	ctx.sites[9] = {
		Kit.pivotAttachment(ctx, "AuraFistL", Vector3.new(cx - FIST_X * size, fistY, back)),
		Kit.pivotAttachment(ctx, "AuraFistR", Vector3.new(cx + FIST_X * size, fistY, back)),
	}

	-- Row 10: glyphs either side of the spirit.
	ctx.sites[10] = {
		Kit.pivotAttachment(ctx, "AuraGlyphL", Vector3.new(cx - 0.55 * size, 0.6 * size, back)),
		Kit.pivotAttachment(ctx, "AuraGlyphR", Vector3.new(cx + 0.55 * size, 0.6 * size, back)),
	}
end

local function grey(seq: ColorSequence): ColorSequence
	local keys = {}
	for _, k in seq.Keypoints do
		local c = k.Value
		local y = 0.3 * c.R + 0.59 * c.G + 0.11 * c.B
		table.insert(keys, ColorSequenceKeypoint.new(k.Time, Color3.new(y, y, y)))
	end
	return ColorSequence.new(keys)
end

-- The back figure stands behind the pet as the camera sees it: each frame its card is placed on the far side of the
-- body from the camera (its sheet distance behind the body's centre), its glyph and fist anchors kept beside it along
-- the camera's right. The pet's near surfaces are then always in front of the card, so the card needs only a small
-- ZOffset; a large one pushed it into the floor and cut its lower half (Play check 10 Dec, S26). Rigid with the pet:
-- nothing trails.
local function setupBack(ctx)
	local d = ctx.data
	if not d.spirit then
		return
	end
	local pivot = ctx.model:GetPivot()
	local s = pivot:PointToObjectSpace(d.spirit.WorldPosition)
	local lo, hi = Kit.bounds(ctx)
	local cz = (lo.Z + hi.Z) * 0.5
	local back = { centre = Vector3.new(s.X, s.Y, cz), dist = math.max(0, s.Z - cz), sats = {} }
	for _, a in d.spirit.Parent:GetChildren() do
		if a:IsA("Attachment") and (a.Name:match("^AuraGlyph") or a.Name:match("^AuraFist")) then
			local p = pivot:PointToObjectSpace(a.WorldPosition)
			table.insert(back.sats, { a = a, x = p.X - s.X, y = p.Y - s.Y })
		end
	end
	for k, sp in d.spirits do
		sp.e.ZOffset = if k == 1 then -0.6 else -0.5 -- the fill under the outline
	end
	d.back = back
end

local function placeBack(ctx)
	local d = ctx.data
	local b = d.back
	if not b then
		return
	end
	local pivot = ctx.model:GetPivot()
	local centre = pivot:PointToWorldSpace(b.centre)
	local cam = workspace.CurrentCamera
	local away = if cam then (centre - cam.CFrame.Position) * Vector3.new(1, 0, 1) else Vector3.zero
	if away.Magnitude < 0.05 then
		away = -pivot.LookVector * Vector3.new(1, 0, 1)
	end
	away = away.Unit
	local p = centre + away * b.dist
	-- the small ZOffset still sinks the card by about 0.6 x the slope of the camera's ray to the floor under it
	local lift = 0.02 * d.spiritSize
	if cam then
		local ray = Vector3.new(p.X, ctx.ground.Position.Y, p.Z) - cam.CFrame.Position
		if ray.Magnitude > 0.1 then
			lift += 0.6 * math.max(0, -ray.Unit.Y)
		end
	end
	p += Vector3.yAxis * lift
	d.spirit.WorldPosition = p
	local right = away:Cross(Vector3.yAxis)
	for _, s in b.sats do
		s.a.WorldPosition = p + right * s.x + Vector3.yAxis * s.y
	end
end

function Sig.build(ctx)
	local d = ctx.data
	local H, R = ctx.H, ctx.R

	-- Row 1: the dial with 12 ticks.
	local dial = ctx.texture("CU.DialRing")
	if dial ~= "" then
		for _, item in ctx.items(1) do
			if item.instance then
				item.instance.Texture = dial
				item.instance:Clear()
				item.instance:Emit(1)
			end
		end
	end

	-- Row 2: the stored flashes emit on their own delays, not on a rate.
	d.flashes = {}
	for i, item in ctx.items(2) do
		local e = item.instance
		item.rate = 0
		e.Rate = 0
		e.Rotation = NumberRange.new(0)
		e.RotSpeed = NumberRange.new(0)
		e.Speed = NumberRange.new(0)
		e.Orientation = Enum.ParticleOrientation.FacingCamera
		local pop = ctx.emitter(2, "FB.ShockPop", e.Parent)
		pop.Name = ("AuraBeat_FlashPop%d"):format(i)
		pop.Rate = 0
		pop.Color = ColorSequence.new(ctx.palette.main)
		pop.Lifetime = NumberRange.new(0.35, 0.35)
		pop.Size = NumberSequence.new(0.45 * H)
		pop.Rotation = NumberRange.new(0)
		d.flashes[i] = { item = item, e = e, pop = pop, due = 0.4 * i }
	end

	-- Row 9: all twelve streaks share one 0.6 s window every 4 s, two per streak per flurry (6/s over the cycle),
	-- each on its own bearing in a forward fan from its fist.
	local streaks = ctx.items(9)
	for i, item in streaks do
		local s = item.state
		s.phase = 0
		s.frames = FLURRY * 60
		item.rate = 2 / FLURRY
		local e = item.instance
		local k = (i - 1) // 2 -- six bearings per fist
		local side = if i % 2 == 1 then -1 else 1
		local yaw = side * (6 + 11 * k)
		local pitch = 8 - 4 * (k % 3)
		if item.attach then
			item.attach.Orientation = Vector3.new(pitch, yaw, 0)
		end
		e.EmissionDirection = Enum.NormalId.Front
		e.SpreadAngle = Vector2.new(3, 3)
		e.Orientation = Enum.ParticleOrientation.VelocityParallel
		e.Rotation = NumberRange.new(0)
		e.RotSpeed = NumberRange.new(0)
		e.Speed = NumberRange.new(1.6 * R, 2.2 * R)
		e.Drag = 3
		e.Lifetime = NumberRange.new(0.4, 0.5)
	end

	-- Row 8: the spirit, one sheet twice.
	local texture = ctx.texture("CU.BeetleSpirit")
	d.spirits = {}
	for k, spec in
		{
			{ colour = ctx.palette.dark, light = 0, opacity = 0.55, z = -2.6 },
			{ colour = ctx.palette.main, light = 1, opacity = 0.9, z = -2.5 },
		}
	do
		local e = ctx.emitter(8, nil, d.spirit)
		e.Name = ("Aura08_BackFigure%d"):format(k)
		e.Texture = texture
		e.Rate = 0
		e.FlipbookMode = Enum.ParticleFlipbookMode.Loop
		e.FlipbookFramerate = NumberRange.new(64 / SPIRIT)
		e.Lifetime = NumberRange.new(SPIRIT * 3, SPIRIT * 3)
		e.Rotation = NumberRange.new(0)
		e.RotSpeed = NumberRange.new(0)
		e.Speed = NumberRange.new(0)
		e.SpreadAngle = Vector2.zero
		e.Acceleration = Vector3.zero
		e.Size = NumberSequence.new(d.spiritSize)
		e.Color = ColorSequence.new(spec.colour)
		e.LightEmission = spec.light
		e.Orientation = Enum.ParticleOrientation.FacingCamera
		e.ZOffset = spec.z * math.max(1, math.max(ctx.L, ctx.W) / 2.5)
		e.Transparency = NumberSequence.new(1 - spec.opacity)
		d.spirits[k] = { e = e, opacity = spec.opacity }
	end
	d.spiritDue = 0

	-- Beat: the drain ring, flat on the floor, reaching 1.8R at the end of its spread.
	local ring = ctx.emitter(1, nil, ctx.ground:FindFirstChild("AuraGroundPoint") or ctx.ground)
	ring.Name = "AuraBeat_DrainRing"
	ring.Texture = ctx.texture("CU.DrainRing")
	ring.Rate = 0
	ring.Color = ColorSequence.new(Color3.new(1, 1, 1))
	ring.LightEmission = 0
	ring.Lifetime = NumberRange.new(DRAIN, DRAIN)
	ring.Size = NumberSequence.new(2 * 1.8 * R / DRAIN_FILL)
	ring.Rotation = NumberRange.new(0)
	ring.Transparency = NumberSequence.new(0)
	d.drain = ring
	setupBack(ctx)
end

local function setGrey(ctx, on)
	local d = ctx.data
	if on == (d.greyed == true) then
		return
	end
	d.greyed = on
	for index = 1, #ctx.layers do
		for _, item in ctx.items(index) do
			local e = item.instance
			if item.kind == "emitter" and e then
				if on then
					item.trueColour = e.Color
					e.Color = grey(e.Color)
				elseif item.trueColour then
					e.Color = item.trueColour
					item.trueColour = nil
				end
			end
		end
	end
	for _, s in d.spirits do
		if on then
			s.trueColour = s.e.Color
			s.e.Color = grey(s.e.Color)
		elseif s.trueColour then
			s.e.Color, s.trueColour = s.trueColour, nil
		end
	end
end

local function freezeAll(ctx, on)
	local d = ctx.data
	local k = if on then 0 else 1
	for index = 1, #ctx.layers do
		for _, item in ctx.items(index) do
			if item.kind == "emitter" and item.instance then
				item.instance.TimeScale = k
			elseif item.kind == "mesh" then
				item.frozen = on or nil
			end
		end
	end
	for _, s in d.spirits do
		s.e.TimeScale = k
	end
end

local function resetFlash(fl)
	fl.e:Clear()
	fl.due = 0
end

function Sig.beat(ctx, i, p, f)
	local d = ctx.data
	if i == 0 then
		if d.stage then
			freezeAll(ctx, false)
			setGrey(ctx, false)
		end
		d.stage, d.p, d.drained, d.popped = nil, nil, nil, nil
		return
	end
	d.stage, d.p = i, p
	if i == 1 then
		if not d.drained and d.drain then
			d.drained = true
			Kit.emit(ctx, d.drain, 1)
		end
	elseif i == 2 then
		freezeAll(ctx, p > 0 and p < 1)
		setGrey(ctx, true)
	elseif i == 3 then
		freezeAll(ctx, false)
		setGrey(ctx, false)
		if not d.popped then
			d.popped = true
			for _, fl in d.flashes do
				if not f.reduced then
					Kit.emit(ctx, fl.pop, 1)
				end
				resetFlash(fl)
			end
		end
	end
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	placeBack(ctx)
	local live = f.visible ~= false
	if d.stage and not ctx.beating() then
		Sig.beat(ctx, 0, 1, f)
	end
	local strength = f.strength or 1
	local frozen = d.stage == 2

	-- Row 8: the spirit.
	local backRuns = live and not f.quiet and not f.penHeld
	if backRuns then
		d.spiritDue -= dt
		if d.spiritDue <= 0 then
			d.spiritDue += SPIRIT * 3
			for _, s in d.spirits do
				Kit.emit(ctx, s.e, 1)
			end
		end
	elseif not d.spiritCleared then
		for _, s in d.spirits do
			s.e:Clear()
		end
		d.spiritDue = 0
	end
	d.spiritCleared = not backRuns
	if not d.shownStrength or math.abs(d.shownStrength - strength) > 0.04 then
		d.shownStrength = strength
		for _, s in d.spirits do
			s.e.Transparency = NumberSequence.new(math.clamp(1 - s.opacity * strength, 0, 1))
		end
	end

	-- Row 2: each stored flash brightens over its own 3 to 7 s delay, then a fresh one starts.
	local flashRuns = live and not f.penHeld
	for _, fl in d.flashes do
		if not flashRuns then
			if fl.e:GetAttribute("Live") then
				fl.e:SetAttribute("Live", nil)
				resetFlash(fl)
			end
			continue
		end
		if frozen then
			continue
		end
		fl.due -= dt
		if fl.due <= 0 then
			local delay = 3 + 4 * math.random()
			fl.due = delay
			fl.e.Lifetime = NumberRange.new(delay, delay)
			fl.e:Clear()
			Kit.emit(ctx, fl.e, 1)
			fl.e:SetAttribute("Live", true)
		end
	end

	-- Rows 4 and 12: the lantern pulses every 1.2 s; it dims in the anticipation and stays dim through the freeze.
	local pulse = 0.5 - 0.5 * math.cos(now * math.pi * 2 / PULSE)
	local bright
	if d.stage == 1 then
		bright = 1 - 0.75 * Kit.smooth(d.p or 0)
	elseif d.stage == 2 then
		bright = 0.25
	elseif d.stage == 3 then
		bright = 0.25 + 0.75 * Kit.smooth(d.p or 0)
	end
	for _, item in ctx.items(4) do
		item.beatBright = (bright or 1) * (0.6 + 0.8 * pulse)
	end
	for _, item in ctx.items(12) do
		-- brightness 0.4 (the row's base) to 0.9
		item.beatBright = (bright or 1) * (1 + 1.25 * pulse)
	end
end

function Sig.destroy(ctx)
	table.clear(ctx.data)
end

return Sig
