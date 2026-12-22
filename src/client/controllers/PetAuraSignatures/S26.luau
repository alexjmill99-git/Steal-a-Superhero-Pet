--!nonstrict
-- S26 Zephyroo: signature module for its special aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/S26.md (rows arrive from PetAuraCatalog).
--
-- The generic builders make every row; this module places what they cannot:
--   row 1   the print plays CU.Tripwires (straight radial tripwires, no spiral) in place of the shared GP.Web, whose
--           capture rings the row's note rules out. One print every 0.5 s (the row's 2/s), each turned 45 degrees
--           from the last, so the plucked thread runs round the web one at a time and the threads stay on 8 lines
--   row 5   the ear strands sit at the ear tips, not at the ear bones' roots
--   row 6   CU.LatticeSpirit stands behind the pet 0.4R back, its feet on the floor: one 5 s fold in and out after
--           another, the sheet played twice (second alpha-blended at 40%, main additive for the threads and rim)
--   row 7   every 6 s one of the three gems sprays 5 FB.Sparkle (main into core), in turn
--   row 8   the glyphs drift beside the spirit, one each side (2 on screen)
-- Reduced Effects: the gem sprays stop (Orbit particles); the spirit keeps folding (Back figure is kept).
local Kit = require(script.Parent.AuraKit)

local Sig = {}

Sig.skip = { [6] = true }

local FOLD = 5 -- seconds: one fold in and out of the spirit
local SPRAY_EVERY = 6

function Sig.prepare(ctx)
	local d = ctx.data
	local lo, hi = Kit.bounds(ctx)
	d.lo, d.hi = lo, hi
	local cx, cz = (lo.X + hi.X) * 0.5, (lo.Z + hi.Z) * 0.5

	-- Row 5: strands at the ear tips. The ear bones sit at the roots; the tips reach just under the rig's top.
	local tips = {}
	for _, ear in ctx.site("ears") do
		local p = Kit.rest(ctx, ear)
		local rise = math.max(0, (hi.Y - 0.12 * ctx.H) - p.Y)
		local out = if p.X >= cx then 1 else -1
		table.insert(tips, Kit.boneAttachment(ctx, ear, "AuraEarTip", Vector3.new(out * 0.06 * ctx.H, rise, 0)))
	end
	if #tips > 0 then
		ctx.sites[5] = tips
	end

	-- Row 6: the spirit's card centre, 0.4R behind the body's centre, its feet on the floor. The card is 1.25H across
	-- (the sheet's size, which is also the height cap); in the baked cell the figure's feet sit 0.329 of the card
	-- below its centre.
	local size = 1.25 * ctx.H
	d.spiritSize = size
	d.spirit = Kit.pivotAttachment(ctx, "AuraLatticeSpirit", Vector3.new(cx, 0.329 * size, cz + 0.4 * ctx.R))

	-- Row 8: one glyph beside the spirit on each side, at its chest.
	local side = 0.42 * size
	ctx.sites[8] = {
		Kit.pivotAttachment(ctx, "AuraGlyphL", Vector3.new(cx - side, 0.62 * size, cz + 0.4 * ctx.R)),
		Kit.pivotAttachment(ctx, "AuraGlyphR", Vector3.new(cx + side, 0.62 * size, cz + 0.4 * ctx.R)),
	}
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
	-- Row 1: the tripwire print replaces the shared web; the signature emits it itself (see step).
	d.prints = {}
	local wires = ctx.texture("CU.Tripwires")
	for _, item in ctx.items(1) do
		if item.instance then
			if wires ~= "" then
				item.instance.Texture = wires
			end
			item.instance.Rotation = NumberRange.new(0)
			item.instance.RotSpeed = NumberRange.new(0)
			item.instance:Clear()
			d.printRate = (d.printRate or 0) + item.rate
			item.rate = 0
			table.insert(d.prints, item.instance)
		end
	end
	d.printDue, d.thread = 0, 0

	-- Row 6: the spirit, one sheet twice: the fill in second (alpha, 40%) and the threads and rim in main (additive).
	local texture = ctx.texture("CU.LatticeSpirit")
	d.spirits = {}
	for k, spec in
		{
			{ colour = ctx.palette.second, light = 0, opacity = 0.4, z = -2.6 },
			{ colour = ctx.palette.main, light = 1, opacity = 0.9, z = -2.5 },
		}
	do
		local e = ctx.emitter(6, nil, d.spirit)
		e.Name = ("Aura06_BackFigure%d"):format(k)
		e.Texture = texture
		e.Rate = 0
		e.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
		e.Lifetime = NumberRange.new(FOLD, FOLD)
		e.Color = ColorSequence.new(spec.colour)
		e.LightEmission = spec.light
		e.Rotation = NumberRange.new(0)
		e.RotSpeed = NumberRange.new(0)
		e.Speed = NumberRange.new(0)
		e.SpreadAngle = Vector2.zero
		e.Acceleration = Vector3.zero
		e.Orientation = Enum.ParticleOrientation.FacingCamera
		e.ZOffset = spec.z * math.max(1, math.max(ctx.L, ctx.W) / 2.5)
		e.Size = NumberSequence.new(d.spiritSize) -- a figure card, not a puff: the 9-stud puff rule does not apply
		e.Transparency = NumberSequence.new(1 - spec.opacity)
		d.spirits[k] = { e = e, opacity = spec.opacity }
	end
	d.spiritDue = 0

	-- Row 7: a sparkle emitter riding each gem once it has loaded.
	d.gems = ctx.items(7)
	d.sprayDue, d.sprayNext = SPRAY_EVERY * 0.5, 1
	setupBack(ctx)
end

local function gemSpray(ctx, item)
	if item.spray or not item.instance then
		return item.spray
	end
	local a = Instance.new("Attachment")
	a.Name = "AuraGemSpray"
	a.Parent = item.instance
	local e = ctx.emitter(7, "FB.Sparkle", a)
	e.Name = "Aura07_GemSpray"
	e.Rate = 0
	e.Color = ColorSequence.new(ctx.palette.main, ctx.palette.core)
	e.Lifetime = NumberRange.new(0.5, 0.7)
	e.Speed = NumberRange.new(0.25 * ctx.H, 0.45 * ctx.H)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Drag = 4
	e.Size = NumberSequence.new(0.09 * ctx.H)
	item.spray = e
	return e
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	placeBack(ctx)
	local live = f.visible ~= false
	local scale = (f.strength or 1) * (f.density or 1)

	-- Row 1: one print every 0.5 s at the rate the framework would give it, each 45 degrees on from the last.
	if live and #d.prints > 0 then
		d.printDue -= dt * (d.printRate or 2) * scale
		if d.printDue <= 0 then
			d.printDue += 1
			d.thread = (d.thread + 1) % 8
			for _, e in d.prints do
				e.Rotation = NumberRange.new(d.thread * 45)
				Kit.emit(ctx, e, 1)
			end
		end
	end

	-- Row 6: the spirit folds in and out every 5 s; it holds off during a cast or a warning (design 4.6), in a pen
	-- beyond the three nearest residents, and when the pet is hidden.
	local backRuns = live and not f.quiet and not f.penHeld
	if backRuns then
		d.spiritDue -= dt
		if d.spiritDue <= 0 then
			d.spiritDue += FOLD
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
	end

	-- Row 7: every 6 s the next gem sprays 5 sparkles (not in Reduced Effects, not held in a pen).
	if live and not f.reduced and not f.penHeld and not f.quiet then
		d.sprayDue -= dt
		if d.sprayDue <= 0 then
			d.sprayDue += SPRAY_EVERY
			local item = d.gems[(d.sprayNext - 1) % math.max(1, #d.gems) + 1]
			d.sprayNext += 1
			local e = item and gemSpray(ctx, item)
			if e then
				Kit.emit(ctx, e, 5)
			end
		end
	end
end

function Sig.destroy(ctx)
	table.clear(ctx.data)
end

return Sig
