--!nonstrict
-- S36 Sirocco: signature module for its special aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/S36.md (rows arrive from PetAuraCatalog).
--
-- The generic builders make every row; this module places what they cannot:
--   row 4   the body sand lifts in streams and pours back down (a falling pull on the rising grains)
--   row 7   CU.HourglassSpirit stands 0.4R behind the bird, its base on the floor, swaying in its own 4 s loop: the
--           sheet played twice (deep alpha-blended at 45%, second additive for the rim and the running grains)
--   row 8   CU.MarkerDot lies on the print at a random spot inside it, blinks faster for 3 s, pops as FB.ShockPop
--           (accent, core centre) and appears somewhere else
--   row 9   two FB.Bubble drift within 1.0R at 0.6H and pop on their own 4 s and 5.5 s timers
--   row 10  three glyphs beside the spirit: either side and above its crest
--   row 11  the orbiting sand is a ribbon: six emitters close together on one 1.0R orbit, so a short arc of grains
--           circles the bird rigidly (nothing trails)
-- Reduced Effects: the ribbon stops (Orbit particles); marker, bubbles (Signature) and spirit are kept.
local Kit = require(script.Parent.AuraKit)

local Sig = {}

Sig.skip = { [7] = true, [8] = true, [9] = true }

local SWAY = 4 -- the spirit's baked loop
local MARKER = 3 -- seconds of blinking before the pop
local BUBBLES = { 4, 5.5 }
local RIBBON = 6 -- emitters along the orbiting arc
local RIBBON_GAP = 0.16 -- radians between neighbours (an arc of about 46 degrees)

function Sig.prepare(ctx)
	local d = ctx.data
	local lo, hi = Kit.bounds(ctx)
	local cx, cz = (lo.X + hi.X) * 0.5, (lo.Z + hi.Z) * 0.5
	d.cx, d.cz = cx, cz

	-- Row 7: the card is 1.4H (the sheet's size and the height cap); the figure's base sits 0.36 of the card below
	-- its centre in the baked cell.
	local size = 1.4 * ctx.H
	d.spiritSize = size
	local back = cz + 0.4 * ctx.R
	d.spirit = Kit.pivotAttachment(ctx, "AuraHourglassSpirit", Vector3.new(cx, 0.36 * size, back))

	-- Row 10: glyphs left and right of the spirit's chest and one above its crest.
	ctx.sites[10] = {
		Kit.pivotAttachment(ctx, "AuraGlyphL", Vector3.new(cx - 0.36 * size, 0.62 * size, back)),
		Kit.pivotAttachment(ctx, "AuraGlyphR", Vector3.new(cx + 0.36 * size, 0.62 * size, back)),
		Kit.pivotAttachment(ctx, "AuraGlyphTop", Vector3.new(cx + 0.12 * size, 0.92 * size, back)),
	}

	-- Row 11: six emitters on one orbit at mid-body height.
	local mid = Kit.pivotAttachment(ctx, "AuraRibbonCentre", Vector3.new(cx, (lo.Y + hi.Y) * 0.5, cz))
	local list = {}
	for i = 1, RIBBON do
		list[i] = mid
	end
	ctx.sites[11] = list
end

local function card(ctx, rowIndex, parent, spec)
	local e = ctx.emitter(rowIndex, nil, parent)
	e.Rate = 0
	e.FlipbookMode = spec.mode or Enum.ParticleFlipbookMode.OneShot
	e.Lifetime = NumberRange.new(spec.life, spec.life)
	e.Rotation = NumberRange.new(0)
	e.RotSpeed = NumberRange.new(0)
	e.Speed = NumberRange.new(0)
	e.SpreadAngle = Vector2.zero
	e.Acceleration = Vector3.zero
	e.Size = NumberSequence.new(spec.size)
	return e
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

	-- Row 4: grains lift and pour back down.
	for _, item in ctx.items(4) do
		local e = item.instance
		if e then
			e.Speed = NumberRange.new(0.35 * H, 0.6 * H)
			e.Acceleration = Vector3.new(0, -1.1 * H, 0)
			e.SpreadAngle = Vector2.new(14, 14)
		end
	end

	-- Row 7: the spirit, one sheet twice.
	local texture = ctx.texture("CU.HourglassSpirit")
	d.spirits = {}
	for k, spec in
		{
			{ colour = ctx.palette.deep, light = 0, opacity = 0.45, z = -2.6 },
			{ colour = ctx.palette.second, light = 1, opacity = 0.9, z = -2.5 },
		}
	do
		local e = card(ctx, 7, d.spirit, { life = SWAY * 3, size = d.spiritSize, mode = Enum.ParticleFlipbookMode.Loop })
		e.FlipbookFramerate = NumberRange.new(64 / SWAY) -- Loop plays at this rate: one sway every 4 s
		e.Name = ("Aura07_BackFigure%d"):format(k)
		e.Texture = texture
		e.Color = ColorSequence.new(spec.colour)
		e.LightEmission = spec.light
		e.Orientation = Enum.ParticleOrientation.FacingCamera
		e.ZOffset = spec.z * math.max(1, math.max(ctx.L, ctx.W) / 2.5)
		e.Transparency = NumberSequence.new(1 - spec.opacity)
		d.spirits[k] = { e = e, opacity = spec.opacity }
	end
	d.spiritDue = 0

	-- Row 8: the marker and its pop share one point on the ground carrier.
	d.markerAt = ctx.attachment(ctx.ground, "AuraMarker", Vector3.new(0, 0.02 * H, 0))
	local marker = card(ctx, 8, d.markerAt, { life = MARKER, size = 0.1 * H })
	marker.Name = "Aura08_Marker"
	marker.Texture = ctx.texture("CU.MarkerDot")
	marker.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
	marker.EmissionDirection = Enum.NormalId.Top
	marker.Speed = NumberRange.new(0.01)
	marker.Color = ColorSequence.new(ctx.palette.accent)
	marker.LightEmission = 1
	marker.Transparency = NumberSequence.new(0)
	local pop = card(ctx, 8, d.markerAt, { life = 0.35, size = 0.1 * H * 2.2 })
	pop.Name = "Aura08_MarkerPop"
	pop.Texture = ctx.texture("FB.ShockPop")
	pop.Color = ColorSequence.new(ctx.palette.accent, ctx.palette.core)
	pop.LightEmission = 1
	pop.Orientation = Enum.ParticleOrientation.FacingCamera
	d.marker, d.pop = marker, pop
	d.markerDue = 0.5

	-- Row 9: two bubbles, each on its own drifting point and its own timer.
	d.bubbles = {}
	for i, life in BUBBLES do
		local a = ctx.attachment(ctx.ground, "AuraBubble" .. i, Vector3.new(0, 0.6 * H, 0))
		local e = card(ctx, 9, a, { life = life, size = 0.2 * H })
		e.Name = ("Aura09_Bubble%d"):format(i)
		e.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
		d.bubbles[i] = { a = a, e = e, life = life, due = (i - 1) * 1.7, from = Vector3.zero, to = Vector3.zero, t = 0 }
	end

	-- Row 11: close the six orbiting emitters into one short arc.
	for i, item in ctx.items(11) do
		if item.state then
			item.state.phase = ctx.data.ribbonPhase or item.state.phase
			ctx.data.ribbonPhase = ctx.data.ribbonPhase or item.state.phase
			item.state.phase = ctx.data.ribbonPhase + (i - 1) * RIBBON_GAP
		end
	end
	_ = R
	setupBack(ctx)
end

local function randomIn(radius: number, rng)
	local a = rng:NextNumber() * math.pi * 2
	local r = radius * math.sqrt(0.15 + 0.85 * rng:NextNumber())
	return math.cos(a) * r, math.sin(a) * r
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	placeBack(ctx)
	d.rng = d.rng or Random.new(#ctx.id * 977 + math.floor(ctx.H * 100))
	local live = f.visible ~= false
	local H, R = ctx.H, ctx.R

	-- Row 7: the spirit loops; it holds off in a cast or near a warning, and for residents held in a pen.
	local backRuns = live and not f.quiet and not f.penHeld
	if backRuns then
		d.spiritDue -= dt
		if d.spiritDue <= 0 then
			d.spiritDue += SWAY * 3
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
	local strength = f.strength or 1
	if not d.shownStrength or math.abs(d.shownStrength - strength) > 0.04 then
		d.shownStrength = strength
		for _, s in d.spirits do
			s.e.Transparency = NumberSequence.new(math.clamp(1 - s.opacity * strength, 0, 1))
		end
		local w = math.clamp(1 - strength, 0, 1)
		d.marker.Transparency = NumberSequence.new(w)
		for _, b in d.bubbles do
			b.e.Transparency = NumberSequence.new(math.clamp(1 - 0.5 * strength, 0, 1))
		end
	end

	-- Row 8: blink 3 s, pop, move.
	if live then
		d.markerDue -= dt
		if d.markerDue <= 0 then
			if d.markerShown then
				Kit.emit(ctx, d.pop, 1)
			end
			d.markerDue += MARKER
			local x, z = randomIn(0.85 * R, d.rng)
			d.markerAt.Position = Vector3.new(x, 0.02 * H, z)
			d.marker:Clear()
			Kit.emit(ctx, d.marker, 1)
			d.markerShown = true
		end
	end

	-- Row 9: each bubble drifts to a new point within 1.0R at 0.6H over its life and pops at the end of it.
	for _, b in d.bubbles do
		if live then
			b.due -= dt
			if b.due <= 0 then
				b.due += b.life
				b.from = b.a.Position
				local x, z = randomIn(1.0 * R, d.rng)
				b.to = Vector3.new(x, 0.6 * H, z)
				b.t = 0
				Kit.emit(ctx, b.e, 1)
			end
			b.t = math.min(1, b.t + dt / b.life)
			b.a.Position = b.from:Lerp(b.to, Kit.smooth(b.t))
		end
	end
	_ = now
end

function Sig.destroy(ctx)
	table.clear(ctx.data)
end

return Sig
