--!nonstrict
-- S54 Typhoon: signature module for its special aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/S54.md (rows arrive from PetAuraCatalog).
--
-- The generic builders make every row; this module places what they cannot:
--   row 1   two wind layers: the first FB.RingThin flat on the floor, the second lifted 0.3H, each with its own
--           CU.WindRings print; the lower turns one way every 5 s, the upper the other way every 7 s. In a banking
--           turn the lower tightens to 0.8R and the upper opens to 1.4R
--   row 4   the two wind ribbons sit 0.25H apart and scroll opposite ways
--   row 7   CU.SpiritAlbatross 0.3R behind at body height, its wings breathing in the bake's own 6 s loop: the sheet
--           played twice (ocean alpha-blended at 45%, second additive)
--   row 8   the two AK.HaloArc are flat broken halos centred on the body at 0.9H and 1.5H, turning about it every
--           8 s in opposite directions, each with its core outline
--   row 9   CU.ArrowMote rises point-first from the body volume
--   row 10  the glyphs drift either side of the spirit
--   row 11  the wind skirt turns with the lower ring
--   row 12  FB.Static crackles along the arcs, riding them round
-- and runs the 10 s beat: the arcs slow and close toward each other in height (0.8 s); CU.FeatherBurst plays out to
-- 1.5R and stops, then runs back into the body (BT.Reverse) while for 4 frames the arcs join into a full ring and
-- BT.Flash fires (1.6 s); the ring breaks back into two arcs (1.2 s). Entrance: the burst reversed, the feathers
-- flying in to assemble the spirit. Reduced Effects holds the peak pose without the flash.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Kit = require(script.Parent.AuraKit)
local MeshKit = require(ReplicatedStorage.Shared.Vfx.MeshKit)
local SHEET = require(ReplicatedStorage.Shared.Pets.PetAuraCatalog.S54).size

local Sig = {}

Sig.skip = { [7] = true }

local SPIRIT = 6 -- the spirit's baked breath
local HALO = 8 -- the arcs' turn
local LOW_TURN, HIGH_TURN = 5, 7 -- the wind layers' turns
local ARC_LOW, ARC_HIGH, ARC_MEET = 0.9, 1.5, 1.2 -- arc heights, in H
local BURST_REACH = 0.38 -- CU.FeatherBurst's feathers stop at 28 to 36 of the cell's 50 (tips to about 38)
local ENTRANCE = 1.2
local JOIN_FRAMES = 4

-- Sizes come from the sheet's rig, not the live one (owner, 10 Dec 2026). The live Typhoon raises its wings in a V,
-- so its measured H (7.72) is 1.57x the sheet's 4.905 and every H-sized row buried the bird. Each row's size and lift
-- is rescaled here, before the rows are built, so H and R lengths come out at the sheet's studs on any S54 rig. The
-- row tables are the catalog's own; the sheet value is kept once and every bind rescales from it.
local function sheetScale(ctx)
	local kH = SHEET.height / ctx.H
	local kR = SHEET.R / ctx.R
	for _, row in ctx.layers do
		if row.size then
			row.sheetSize = row.sheetSize or row.size
			local k = if row.sheetSize.unit == "R" then kR else kH
			row.size = { value = row.sheetSize.value * k, unit = row.sheetSize.unit }
		end
		if row.lift then
			row.sheetLift = row.sheetLift or row.lift
			row.lift = row.sheetLift * kH
		end
	end
	ctx.H, ctx.R = SHEET.height, SHEET.R
end

function Sig.prepare(ctx)
	local d = ctx.data
	sheetScale(ctx)
	local H, R = ctx.H, ctx.R
	local lo, hi = Kit.bounds(ctx)
	local cx, cy, cz = (lo.X + hi.X) * 0.5, (lo.Y + hi.Y) * 0.5, (lo.Z + hi.Z) * 0.5
	d.cx, d.cy, d.cz = cx, cy, cz

	-- Row 7: the spirit, 0.3R behind, centred at body height. The sheet reads 2.0H but notes "twice the bird's span";
	-- the owner approved twice the sheet's length (14.8 studs, 10 Dec 2026).
	local size = 2.0 * SHEET.length
	d.spiritSize = size
	local back = cz + 0.3 * R
	d.spirit = Kit.pivotAttachment(ctx, "AuraSpiritAlbatross", Vector3.new(cx, cy, back))

	-- Row 10: glyphs either side of the spirit.
	ctx.sites[10] = {
		Kit.pivotAttachment(ctx, "AuraGlyphL", Vector3.new(cx - 0.42 * size, cy + 0.12 * size, back)),
		Kit.pivotAttachment(ctx, "AuraGlyphR", Vector3.new(cx + 0.42 * size, cy + 0.12 * size, back)),
	}

	-- Row 12: one crackle point per arc, moved round its arc in step.
	d.staticAt = {
		Kit.pivotAttachment(ctx, "AuraStaticLow", Vector3.new(cx, ARC_LOW * H, cz)),
		Kit.pivotAttachment(ctx, "AuraStaticHigh", Vector3.new(cx, ARC_HIGH * H, cz)),
	}
	ctx.sites[12] = d.staticAt

	-- The burst card's anchor: the body's centre.
	d.burstAt = Kit.pivotAttachment(ctx, "AuraFeatherBurst", Vector3.new(cx, cy, cz))
end

local function spiritEmitters(ctx)
	local d = ctx.data
	local texture = ctx.texture("CU.SpiritAlbatross")
	d.spirits = {}
	for k, spec in
		{
			{ colour = ctx.palette.ocean or ctx.palette.dark, light = 0, opacity = 0.45, z = -2.6 },
			{ colour = ctx.palette.second or ctx.palette.main, light = 1, opacity = 0.9, z = -2.5 },
		}
	do
		local e = ctx.emitter(7, nil, d.spirit)
		e.Name = ("Aura07_BackFigure%d"):format(k)
		e.Texture = texture
		e.Rate = 0
		e.FlipbookMode = Enum.ParticleFlipbookMode.Loop
		e.FlipbookFramerate = NumberRange.new(64 / SPIRIT)
		e.Lifetime = NumberRange.new(SPIRIT * 2, SPIRIT * 2)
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
end

local function plainPart(m, name, colour, parent)
	m.Name = name
	m.Anchored = true
	m.CanCollide, m.CanQuery, m.CanTouch, m.CastShadow = false, false, false, false
	m.Massless = true
	m.Color = colour
	m.Material = Enum.Material.Neon
	m.Transparency = 1
	m.Parent = parent
	return m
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

	-- Row 1: two wind layers.
	local ground = ctx.ground:FindFirstChild("AuraGroundPoint") or ctx.ground
	d.upper = ctx.attachment(ctx.ground, "AuraWindUpper", Vector3.new(0, 0.3 * H, 0))
	d.layers = {}
	local rings = ctx.items(1)
	local wind = ctx.texture("CU.WindRings")
	-- The row's 4 prints a second shared by its four emitters (a ring and a wind print per layer).
	local share = (ctx.layers[1].rate or 4) / 4
	for _, item in rings do
		item.rate = share
	end
	for k, spec in { { at = ground, period = LOW_TURN, dir = 1 }, { at = d.upper, period = HIGH_TURN, dir = -1 } } do
		local layer = { emitters = {}, base = math.min(9, 1.15 * R) }
		local ring = rings[k]
		if ring and ring.instance then
			ring.instance.Parent = spec.at
			table.insert(layer.emitters, ring.instance)
		end
		if wind ~= "" then
			local e = ctx.emitter(1, "CU.WindRings", spec.at)
			e.Name = ("Aura01_WindRings%d"):format(k)
			e.Texture = wind
			local item = ctx.register(1, "emitter", e, { rate = share, opacity = 1 })
			e:Emit(1)
			table.insert(layer.emitters, e)
			layer.item = item
		end
		for _, e in layer.emitters do
			e.RotSpeed = NumberRange.new(spec.dir * 360 / spec.period)
			e.Rotation = NumberRange.new(0, 360)
		end
		d.layers[k] = layer
	end
	-- Row 11: the wind skirt turns with the lower ring.
	for _, item in ctx.items(11) do
		if item.instance then
			item.instance.RotSpeed = NumberRange.new(360 / LOW_TURN)
		end
	end
	d.bank = 0

	-- Row 4: the wind ribbons 0.25H apart, scrolling opposite ways, out along both wings. The live wings rise in a V
	-- from the shoulder to the wrist and the bones' own axes run along the body, so each ribbon is anchored at its
	-- wing's wrist and turned every step to flow out along the shoulder-to-wrist line (Play check 10 Dec: ribbons on
	-- the shoulder bone streamed through the bird and over its head).
	d.ribbons = {}
	for i, item in ctx.items(4) do
		local e = item.instance
		if e then
			local shoulder = e.Parent
			local wrist
			for _, c in shoulder:GetChildren() do
				if c:IsA("Bone") and c.Name:match("^Wrist") then
					wrist = c
				end
			end
			local lift = ctx.attachment(wrist or shoulder, "AuraRibbon" .. i, Vector3.zero)
			table.insert(d.ribbons, {
				at = lift,
				shoulder = shoulder,
				wrist = wrist,
				up = if i % 2 == 0 then 0.25 * H else 0,
				out = if i % 2 == 0 then -1 else 1, -- Left emitters flow along -X
			})
			e.Parent = lift
			e.EmissionDirection = if i % 2 == 0 then Enum.NormalId.Left else Enum.NormalId.Right
			e.Speed = NumberRange.new(0.3 * H, 0.45 * H)
			e.SpreadAngle = Vector2.new(6, 6)
			e.Acceleration = Vector3.zero
		end
	end

	-- Row 9: arrow motes rising point-first from the body volume.
	for _, item in ctx.items(9) do
		local e = item.instance
		if e then
			e.Parent = ctx.bodyBox
			e.Shape = Enum.ParticleEmitterShape.Box
			e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
			e.EmissionDirection = Enum.NormalId.Top
			e.SpreadAngle = Vector2.new(12, 12)
			e.Speed = NumberRange.new(0.35 * H, 0.6 * H)
			e.Rotation = NumberRange.new(0)
			e.RotSpeed = NumberRange.new(0)
			e.Orientation = Enum.ParticleOrientation.FacingCamera
			e.Lifetime = NumberRange.new(1.4, 1.4)
		end
	end

	-- Row 12: the crackle rides the arcs; this module moves its points.
	for _, item in ctx.items(12) do
		item.mover, item.attach = nil, nil
	end

	-- Row 7: the spirit.
	spiritEmitters(ctx)

	-- Row 8: the arcs, placed by this module, each with its core outline.
	local entry = MeshKit.Get("HaloArc")
	d.arcs = {}
	for i, item in ctx.items(8) do
		local state = Kit.absolute(ctx, item)
		local arc = { item = item, state = state, dir = if i == 1 then 1 else -1, height = if i == 1 then ARC_LOW else ARC_HIGH }
		arc.angle = (i - 1) * math.pi
		d.arcs[i] = arc
		if entry and entry.outlineMeshId then
			ctx.withMesh("HaloArcOutline", entry.outlineMeshId, function(m)
				arc.outline = plainPart(m, ("Aura08_HaloEdge%d"):format(i), ctx.palette.core, ctx.folder)
			end)
		end
	end
	d.arcEntry = entry
	d.arcSpeed = 1

	-- Beat: the full ring for the join, and the feather burst card.
	local torus = MeshKit.Get("RingTorus")
	if torus then
		ctx.withMesh("RingTorus", torus.meshId, function(m)
			d.ring = plainPart(m, "AuraBeat_JoinRing", ctx.palette.core, ctx.folder)
			d.ringNative = torus.nativeSize
		end)
	end
	d.burstSize = 1.5 * R / BURST_REACH
	d.burst = Kit.card(ctx, {
		name = "AuraBeat_FeatherBurst",
		texture = ctx.texture("CU.FeatherBurst"),
		size = d.burstSize,
		adornee = d.burstAt,
		colour = ctx.palette.second or ctx.palette.main,
	})
	d.burst.alpha(0)
	d.born = nil
	setupBack(ctx)
end

local function placeArc(ctx, arc, cf, alpha, shown)
	local d = ctx.data
	local item = arc.item
	local entry = d.arcEntry
	local scale = item.size and item.size.X or 1
	local pivot = if entry then entry.pivot else Vector3.zero
	local at = cf * CFrame.Angles(0, arc.angle, 0)
	arc.state.place = at * CFrame.new(-pivot * scale)
	arc.state.a = alpha
	if arc.outline and entry then
		local o = arc.outline
		o.Size = entry.outlineNativeSize * scale
		o.CFrame = at * CFrame.new((-pivot + entry.outlineOffset) * scale)
		o.Transparency = if shown then 1 - 0.85 * alpha else 1
	end
end

function Sig.beat(ctx, i, p, f)
	local d = ctx.data
	if i == 0 then
		d.stage, d.p, d.joinFrames = nil, nil, nil
		return
	end
	d.stage, d.p = i, p
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	placeBack(ctx)
	local H, R = ctx.H, ctx.R
	local live = f.visible ~= false
	local strength = f.strength or 1
	if d.stage and not ctx.beating() then
		Sig.beat(ctx, 0, 1, f)
	end
	d.born = d.born or now
	local age = now - d.born
	local pivot = ctx.model:GetPivot()
	for _, rb in d.ribbons do
		local up = pivot.UpVector
		local from = rb.shoulder.WorldPosition
		local to = if rb.wrist then rb.wrist.WorldPosition else from + pivot.RightVector * rb.out
		local along = (to - from).Unit * rb.out -- the emitter's +X, so its Right or Left face points out the wing
		local y = (up - along * along:Dot(up)).Unit
		rb.at.WorldCFrame = CFrame.fromMatrix(to + up * rb.up, along, y)
	end

	-- Entrance: the burst reversed at the spirit, the spirit fading in as the feathers arrive.
	local entering = age < ENTRANCE and live
	local assemble = Kit.smooth((age - ENTRANCE * 0.6) / (ENTRANCE * 0.4))

	-- Row 7: the spirit.
	local backRuns = live and not f.quiet and not f.penHeld
	if backRuns then
		d.spiritDue -= dt
		if d.spiritDue <= 0 then
			d.spiritDue += SPIRIT * 2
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
	local shown = strength * assemble
	if not d.shownStrength or math.abs(d.shownStrength - shown) > 0.04 then
		d.shownStrength = shown
		for _, s in d.spirits do
			s.e.Transparency = NumberSequence.new(math.clamp(1 - s.opacity * shown, 0, 1))
		end
	end

	-- Row 1: banking turns. The yaw rate (degrees a second) sets how far the lower ring tightens and the upper opens.
	local _, yaw = pivot:ToOrientation()
	local rate = 0
	if d.lastYaw then
		local dy = (yaw - d.lastYaw + math.pi) % (math.pi * 2) - math.pi
		rate = math.abs(math.deg(dy)) / math.max(dt, 1e-3)
	end
	d.lastYaw = yaw
	local want = if f.moving then math.clamp((rate - 20) / 70, 0, 1) else 0
	d.bank += (want - d.bank) * math.min(1, dt * 4)
	if not d.shownBank or math.abs(d.shownBank - d.bank) > 0.02 then
		d.shownBank = d.bank
		for k, layer in d.layers do
			local target = if k == 1 then 0.8 / 1.15 else 1.4 / 1.15
			local s = math.min(9, layer.base * (1 + (target - 1) * d.bank))
			for _, e in layer.emitters do
				e.Size = NumberSequence.new(s)
			end
		end
	end

	-- Row 8: the arcs turn about the body; the beat slows them, brings them together and joins them.
	local stage, p = d.stage, d.p or 0
	local speed, low, high = 1, ARC_LOW, ARC_HIGH
	local together = 0
	if stage == 1 then
		together = Kit.smooth(p) * 0.6
		speed = 1 - 0.7 * Kit.smooth(p)
	elseif stage == 2 then
		together, speed = 1, 0.3
	elseif stage == 3 then
		together = 1 - Kit.smooth(p)
		speed = 0.3 + 0.7 * Kit.smooth(p)
	end
	low = ARC_LOW + (ARC_MEET - ARC_LOW) * together
	high = ARC_HIGH + (ARC_MEET - ARC_HIGH) * together
	local centre = pivot * CFrame.new(d.cx, 0, d.cz)
	local arcsShown = live and not f.penHeld
	for k, arc in d.arcs do
		if not arc.item.frozen then
			arc.angle = (arc.angle + arc.dir * dt * speed * math.pi * 2 / HALO) % (math.pi * 2)
		end
		if together >= 0.999 then
			-- met: opposite each other at one height, so the two broken arcs read as one halo
			arc.angle = d.arcs[1].angle + (k - 1) * math.pi
		end
		local h = (if k == 1 then low else high) * H
		placeArc(ctx, arc, centre + Vector3.yAxis * h, strength * assemble, arcsShown)
	end

	-- Row 12: crackle points ride their arcs, jumping along the 150 degree span.
	for k, a in d.staticAt do
		local arc = d.arcs[k]
		if arc then
			local scale = arc.item.size and arc.item.size.X or R
			local along = arc.angle + math.rad(-75 + 150 * math.random())
			local h = (if k == 1 then low else high) * H
			-- the arc's band is centred on its local -Z, so a point along it sits at -Z turned by the angle
			local world = (centre + Vector3.yAxis * h) * CFrame.Angles(0, along, 0) * CFrame.new(0, 0, -0.5 * scale)
			a.WorldPosition = world.Position
		end
	end

	-- Beat peak: the burst out and back, and the 4-frame join ring.
	local frame, burstAlpha = nil, 0
	if entering then
		frame = 63 * (1 - math.clamp(age / (ENTRANCE * 0.8), 0, 1))
		burstAlpha = 1 - Kit.smooth((age - ENTRANCE * 0.7) / (ENTRANCE * 0.3))
		d.burstAt.WorldPosition = d.spirit.WorldPosition
	elseif stage == 2 and live then
		d.burstAt.WorldPosition = (pivot * CFrame.new(d.cx, d.cy, d.cz)).Position
		if p < 0.45 then
			frame = 63 * (p / 0.45)
		elseif p < 0.55 then
			frame = 63
		else
			frame = 63 * (1 - (p - 0.55) / 0.45)
		end
		burstAlpha = 1
		if f.reduced then
			frame = 63
		end
	end
	if frame then
		d.burst.set(frame)
		d.burst.alpha(burstAlpha * strength)
	else
		d.burst.alpha(0)
	end

	local ring = d.ring
	if ring then
		local join = stage == 2 and p >= 0.5 and not f.reduced and not f.reduceFlashes
		if join then
			d.joinFrames = (d.joinFrames or 0) + 1
		end
		if join and d.joinFrames <= JOIN_FRAMES and live then
			local dia = d.arcs[1] and d.arcs[1].item.size and d.arcs[1].item.size.X or 1.2 * R
			ring.Size = Vector3.new(dia, d.ringNative.Y * dia * 0.35, dia)
			ring.CFrame = centre + Vector3.yAxis * (ARC_MEET * H)
			ring.Transparency = 1 - 0.85 * strength
		else
			ring.Transparency = 1
		end
	end
end

function Sig.destroy(ctx)
	local d = ctx.data
	if d.burst then
		d.burst.destroy()
	end
	table.clear(d)
end

return Sig
