--!nonstrict
-- S57 Sunwheel: signature module for its special aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/S57.md (rows arrive from PetAuraCatalog).
--
-- The rework's cheetah has no shoulder or chest bones: the shoulders are FrontL and FrontR, the face PortraitAim.
-- This module places what the generic builders cannot:
--   row 1   CU.Sundial over GP.Dial: one 20 s print at a time, so the gnomon's shadow moves round in 20 s
--   row 2   a light ripple under a forepaw each time it comes down
--   rows 4, 15  the glow and the light between the shoulders
--   row 5   streaks from two boxes along the flanks at shoulder height, rushing backward even at rest
--   row 7   the paw streaks rush backward too
--   row 8   the chest streaks, low on the chest
--   row 9   the great wheel upright behind the shoulders, facing forward, 1.5H across: it turns once in 6 s and
--           faster with the pet's speed, and its spokes light one after another (a core Beam on the lit spoke).
--           Moving, it leans back 20 degrees. Entrance: it rolls in from behind and stands up
--   row 10  a disc on the outside of each shoulder, wobbling round in 1.5 s
--   row 11  two CU.WheelArc cards in the wheel's plane on opposite halves of the rim, turning with the wheel: the
--           rim's speed blur, shown with speed and in the beat's spin-up. Held in the wheel's plane, never trailing
--   row 12  the crown over the face, wide and low
--   row 13  sparkles orbiting the wheel rim at 0.75H in 3 s, in the wheel's plane
--   row 14  CU.CastShadow fanned on the floor at the beat's peak
-- and runs the 9 s beat: the wheel spins up until the spokes blur (0.8 s), becomes a solid sun disc in core while
-- the cast shadows fan and turn on the floor with a flash (1.4 s), then slows and the spokes reappear (1.5 s).
-- Reduced Effects holds the sun disc without the flash.
local Kit = require(script.Parent.AuraKit)

local Sig = {}

local UP = Vector3.yAxis
local TURN = 6 -- seconds per wheel turn at rest
local SUN_OPACITY = 0.5
local SUNDIAL = 20 -- seconds per gnomon turn (and per CU.Sundial print)
local LEAN = math.rad(20)
local ARC_RIM = 0.432 -- the arc's radius as a fraction of its card (CU.WheelArc bake)
local RIM = 0.47 -- the wheel rim's radius as a fraction of the wheel's width (AK.Wheel8)
local ENTRANCE = 1.6

-- Row 11's rim blur is drawn here as two cards in the wheel's plane; row 13's sparkles orbit in that plane.
Sig.skip = { [11] = true, [13] = true }

local function bone(ctx, name)
	for _, d in ctx.model:GetDescendants() do
		if d.Name == name and d:IsA("Bone") then
			return d
		end
	end
	return nil
end

local function flankBox(ctx, name, x, y, z, len)
	local box = Instance.new("Part")
	box.Name = name
	box.Size = Vector3.new(0.15, 0.22 * ctx.H, len)
	box.Transparency = 1
	box.Anchored = false
	box.CanCollide, box.CanQuery, box.CanTouch, box.CastShadow = false, false, false, false
	box.Massless = true
	box.CFrame = Kit.frame(ctx) * CFrame.new(x, y, z)
	local weld = Instance.new("WeldConstraint")
	weld.Part0, weld.Part1 = box, Kit.skin(ctx)
	weld.Parent = box
	box.Parent = ctx.folder
	return box
end

function Sig.prepare(ctx)
	local d = ctx.data
	local H = ctx.H
	local lo, hi = Kit.bounds(ctx)
	d.lo, d.hi = lo, hi
	local fl, fr = bone(ctx, "FrontL"), bone(ctx, "FrontR")
	d.shoulders = { fl, fr }
	local sy = if fl then Kit.rest(ctx, fl).Y else 0.57 * H
	local sz = if fl then Kit.rest(ctx, fl).Z else 0
	d.shoulderY, d.shoulderZ = sy, sz
	-- Rows 4 and 15: between the shoulders.
	local mid = Kit.pivotAttachment(ctx, "AuraShoulders", Vector3.new(0, sy + 0.05 * H, sz))
	ctx.sites[4] = { mid }
	ctx.sites[15] = { mid }
	-- Row 5: two flank boxes at shoulder height.
	local len = (hi.Z - lo.Z) * 0.6
	local cz = (lo.Z + hi.Z) * 0.5 + 0.1 * (hi.Z - lo.Z)
	ctx.sites[5] = {
		flankBox(ctx, "AuraFlankL", lo.X - 0.12, sy, cz, len),
		flankBox(ctx, "AuraFlankR", hi.X + 0.12, sy, cz, len),
	}
	-- Row 2: the forepaws.
	local pl, pr = bone(ctx, "FrontFootL"), bone(ctx, "FrontFootR")
	d.paws = {}
	for _, p in { pl, pr } do
		if p then
			table.insert(d.paws, { bone = p, up = false })
		end
	end
	if #d.paws > 0 then
		ctx.sites[2] = { d.paws[1].bone, if d.paws[2] then d.paws[2].bone else d.paws[1].bone }
	end
	-- Row 8: low on the chest.
	ctx.sites[8] = { Kit.pivotAttachment(ctx, "AuraChestLow", Vector3.new(0, 0.42 * H, lo.Z + 0.3 * (hi.Z - lo.Z))) }
	-- Row 12: over the face.
	local face = bone(ctx, "PortraitAim") or bone(ctx, "Head")
	if face then
		d.crown = Kit.boneAttachment(ctx, face, "AuraCrown", Vector3.new(0, 0.11 * H, 0.03 * H))
	end
	-- Row 9: the wheel's centre, behind the shoulders, its rim clear of the floor.
	local radius = 1.5 * H * 0.5
	d.wheelAt = Vector3.new(0, math.max(radius + 0.06 * H, sy + 0.25 * H), sz + 0.12 * H)
end

function Sig.build(ctx)
	local d = ctx.data
	local H = ctx.H
	-- Row 1: the sundial, one 20 s print at a time, emitted here.
	local centre = ctx.attachment(ctx.ground, "AuraSundial", Vector3.zero)
	local e, opacity = ctx.emitter(1, "CU.Sundial", centre)
	e.Color = ColorSequence.new(ctx.palette.accent)
	e.LightEmission = 0 -- a shadow and engraved lines, not light
	e.Rotation = NumberRange.new(0)
	e.RotSpeed = NumberRange.new(0)
	e.Lifetime = NumberRange.new(SUNDIAL, SUNDIAL)
	e.Rate = 0
	d.sundial = ctx.register(1, "emitter", e, { rate = 0, opacity = opacity })
	d.nextSundial = 0
	-- Row 2: flat ripples, fired on paw falls.
	for _, item in ctx.items(2) do
		local r = item.instance
		r.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
		r.EmissionDirection = Enum.NormalId.Top
		r.Speed = NumberRange.new(0.01)
		r.Rotation = NumberRange.new(0)
		r.RotSpeed = NumberRange.new(0)
		r.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.15 * ctx.R),
			NumberSequenceKeypoint.new(1, 0.5 * ctx.R),
		})
		item.rate = 0
	end
	d.ripples = ctx.items(2)
	-- Rows 5 and 7: streaks rushing backward along the pet.
	for _, index in { 5, 7, 8 } do
		for _, item in ctx.items(index) do
			local s = item.instance
			s.Orientation = Enum.ParticleOrientation.VelocityParallel
			s.EmissionDirection = Enum.NormalId.Back
			s.SpreadAngle = Vector2.new(3, 3)
			s.Speed = NumberRange.new(1.4 * H, 2.2 * H)
			s.Acceleration = Vector3.zero
			s.Lifetime = NumberRange.new(0.25, 0.4)
			s.Rotation = NumberRange.new(0)
			s.RotSpeed = NumberRange.new(0)
		end
	end
	-- Row 9: the wheel; row 10: the shoulder discs; row 12: the crown.
	d.wheel = ctx.items(9)[1]
	if d.wheel then
		Kit.absolute(ctx, d.wheel)
	end
	d.discs = ctx.items(10)
	for _, item in d.discs do
		Kit.absolute(ctx, item)
	end
	d.crownItem = ctx.items(12)[1]
	if d.crownItem then
		Kit.absolute(ctx, d.crownItem)
		d.crownItem.size = d.crownItem.size * Vector3.new(1, 0.5, 1) -- wide and low: flattened, width stays the sheet size
	end
	-- Row 11: the rim's speed blur, two cards in the wheel's plane.
	local wheelWidth = 1.5 * H
	local cardSize = wheelWidth * RIM / ARC_RIM
	d.arcs = {}
	for k = 1, 2 do
		local card = Kit.card(ctx, {
			name = "Aura11_WheelArc" .. k,
			texture = ctx.texture("CU.WheelArc"),
			size = cardSize,
			surface = true,
			colour = ctx.palette.main,
			brightness = 1.6,
		})
		card.alpha(0)
		d.arcs[k] = card
	end
	d.arcFrame = 0
	-- Row 9's lit spoke: a core Beam from the hub to the rim.
	local hub = ctx.attachment(Kit.skin(ctx), "AuraSpoke0", Vector3.zero)
	local rimA = ctx.attachment(Kit.skin(ctx), "AuraSpoke1", Vector3.zero)
	local beam = Instance.new("Beam")
	beam.Name = "Aura09_LitSpoke"
	beam.Attachment0, beam.Attachment1 = hub, rimA
	beam.Color = ColorSequence.new(ctx.palette.core)
	beam.Width0, beam.Width1 = 0.05 * H, 0.03 * H
	beam.FaceCamera = true
	beam.LightEmission, beam.LightInfluence = 1, 0
	beam.Segments = 1
	beam.Parent = ctx.folder
	d.spoke = { beam = beam, a0 = hub, a1 = rimA, item = ctx.register(9, "beam", beam, { opacity = 0.9 }) }
	-- The beat's sun disc (row 9's peak).
	local disc = ctx.mesh("AK.Disc")
	if disc then
		ctx.withMesh("Disc", disc.meshId, function(m)
			m.Name = "Aura09_SunDisc"
			m.Size = disc.nativeSize * 1.5 * H
			m.Color = ctx.palette.core
			-- ForceField, not Neon: a neon disc blooms the cheetah's far half to white; this one shimmers as a
			-- sun and the body reads through it.
			m.Material = Enum.Material.ForceField
			m.Transparency = 1
			m.Anchored = true
			m.CanCollide, m.CanQuery, m.CanTouch, m.CastShadow = false, false, false, false
			m.Massless = true
			m.Parent = ctx.folder
			d.sun = m
		end)
	end
	-- Row 13: sparkles orbiting the rim in the wheel's plane.
	local row = ctx.layers[13]
	d.orbiters = {}
	for k = 1, 3 do
		local a = ctx.attachment(Kit.skin(ctx), "AuraRimSpark", Vector3.zero)
		local s, op = ctx.emitter(13, nil, a)
		s.Speed = NumberRange.new(0)
		s.LockedToPart = true
		local item = ctx.register(13, "emitter", s, { rate = (row.rate or 6) / 3, opacity = op })
		d.orbiters[k] = { attach = a, item = item, phase = (k - 1) / 3 * math.pi * 2 }
	end
	-- Row 14: the fanned cast shadows, one per beat.
	for _, item in ctx.items(14) do
		local c = item.instance
		c.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
		c.EmissionDirection = Enum.NormalId.Top
		c.Speed = NumberRange.new(0.01)
		c.SpreadAngle = Vector2.zero
		c.LightEmission = 0
		c.Rotation = NumberRange.new(0)
		c.RotSpeed = NumberRange.new(0)
		c.Lifetime = NumberRange.new(2, 2)
		c.ZOffset = -0.5
		item.rate = 0
		d.cast = c
	end
	d.angle, d.speed, d.born = 0, 0, os.clock()
end

function Sig.beat(ctx, i, p, f)
	local d = ctx.data
	if i == 0 then
		d.stage, d.p, d.peaked = nil, nil, nil
		return
	end
	if i == 2 and not d.peaked then
		d.peaked = true
		if d.cast and ctx.frame.visible then
			Kit.emit(ctx, d.cast, 1)
		end
	end
	d.stage, d.p = i, p
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	if not d.arcs then
		return
	end
	if d.stage and not ctx.beating() then
		Sig.beat(ctx, 0, 1, f)
	end
	local t = os.clock()
	local H, R = ctx.H, ctx.R
	local pivot = Kit.frame(ctx)
	local strength = if f.visible then f.strength else 0

	-- Row 1: a fresh sundial print every 20 s, shadow at noon.
	if d.sundial and t >= d.nextSundial and f.visible and not f.penHeld then
		d.nextSundial = t + SUNDIAL
		Kit.emit(ctx, d.sundial.instance, 1)
	end

	-- Speed from the pivot's travel, smoothed.
	local pos = pivot.Position
	if d.lastPos and dt > 0 then
		local v = ((pos - d.lastPos) * Vector3.new(1, 0, 1)).Magnitude / dt
		d.speed += (math.min(v, 60) - d.speed) * math.min(1, dt * 4)
	end
	d.lastPos = pos

	-- Row 2: a ripple under a forepaw when it comes down.
	if f.groundY then
		for k, paw in d.paws do
			local h = paw.bone.WorldPosition.Y - f.groundY
			if h > 0.1 * H then
				paw.up = true
			elseif paw.up and h < 0.05 * H then
				paw.up = false
				local item = d.ripples[k]
				if item and item.instance and f.visible and (paw.last or 0) < t - 0.5 then
					paw.last = t
					Kit.emit(ctx, item.instance, 1)
				end
			end
		end
	end

	-- Wheel turn: once in 6 s at rest, faster with speed; the beat spins it up and slows it again.
	local stage, p = d.stage, d.p or 0
	local spin = 1 + d.speed / 10
	local blur = math.clamp((spin - 1.4) / 1.2, 0, 1)
	local sun = 0
	if stage == 1 then
		spin *= 1 + 6 * Kit.smooth(p)
		blur = math.max(blur, Kit.smooth(p))
	elseif stage == 2 then
		spin *= 7
		blur = 1 - Kit.smooth(p / 0.3) * 0.6
		sun = Kit.smooth(p / 0.25)
	elseif stage == 3 then
		spin *= 1 + 6 * (1 - Kit.smooth(p))
		blur = math.max(blur, 1 - Kit.smooth(p / 0.7))
		sun = 1 - Kit.smooth(p / 0.6)
	end
	d.angle = (d.angle + dt * spin * math.pi * 2 / TURN) % (math.pi * 2)

	-- Entrance: rolls in from behind lying down, then stands up.
	local age = t - d.born
	local e = Kit.smooth(age / ENTRANCE)
	local lean = if f.moving then LEAN else 0
	d.lean = (d.lean or 0) + (lean - (d.lean or 0)) * math.min(1, dt * 5)
	local at = d.wheelAt + Vector3.new(0, 0, (1 - e) * 2.5 * R)
	local lie = (1 - e) * math.rad(90)
	local wheelBase = pivot * CFrame.new(at) * CFrame.Angles(d.lean + lie, 0, 0)
	local roll = if e < 1 then (1 - e) * 6 else 0
	local wheelCF = wheelBase * CFrame.Angles(0, 0, d.angle + roll)
	local w = d.wheel
	if w then
		w.state.place = wheelCF
		w.state.k = math.max(0.001, 0.4 + 0.6 * e)
		w.state.a = e * (1 - 0.75 * sun)
		if w.instance and not w.styled then
			w.styled = true
			w.instance.Material = Enum.Material.Neon
		end
	end
	-- The lit spoke: one after another, eight to a turn plus a chase.
	local radius = 1.5 * H * RIM
	local lit = math.floor(t / 0.22) % 8
	local sa = d.angle + lit * math.pi / 4
	local dir = wheelBase:VectorToWorldSpace(Vector3.new(math.sin(sa), math.cos(sa), 0))
	d.spoke.a0.WorldPosition = wheelCF.Position
	d.spoke.a1.WorldPosition = wheelCF.Position + dir * radius * e
	d.spoke.item.beatAlpha = (1 - blur * 0.8) * (1 - sun) * e
	-- The sun disc.
	if d.sun then
		d.sun.CFrame = wheelBase * CFrame.Angles(math.rad(90), 0, 0)
		local cap = if f.reduceFlashes or f.reduced then 0.75 else 1
		-- The wheel stands across the spine, so a fully solid disc hides the far half of the cheetah. At half
		-- opacity it still reads as one sun while the body shows through it.
		d.sun.Transparency = 1 - SUN_OPACITY * sun * cap * strength
	end
	-- Row 11: the rim blur cards turn with the wheel.
	d.arcFrame = (d.arcFrame + dt * 64) % 64 -- the 1 s bake's 64 cells
	for k, card in d.arcs do
		card.place(wheelBase * CFrame.Angles(0, 0, d.angle + (k - 1) * math.pi) * CFrame.Angles(0, math.rad(90), 0))
		card.set(d.arcFrame)
		card.alpha(blur * 0.85 * strength * e)
	end
	-- Row 10: the shoulder discs, wobbling round.
	for k, item in d.discs do
		local sh = d.shoulders[k]
		if sh then
			local side = if k == 1 then -1 else 1
			local out = pivot.RightVector * side
			local c = sh.WorldPosition + out * 0.18 * H
			local wob = t * math.pi * 2 / 1.5
			local n = (out + pivot.LookVector * 0.18 * math.cos(wob) + UP * 0.18 * math.sin(wob)).Unit
			local right = n:Cross(UP)
			right = if right.Magnitude > 1e-3 then right.Unit else pivot.LookVector
			item.state.place = CFrame.fromMatrix(c, right, n)
			item.state.k = math.max(0.001, e)
			item.state.a = e
			if item.instance and not item.styled then
				item.styled = true
				item.instance.Material = Enum.Material.Neon
			end
		end
	end
	-- Row 12: the crown, wide and low over the face.
	local c = d.crownItem
	if c and d.crown then
		local bob = math.sin(t * math.pi * 2 / 4) * 0.012 * H
		c.state.place = (pivot.Rotation + d.crown.WorldPosition) * CFrame.new(0, bob + c.size.Y * 0.5, 0)
		c.state.k = math.max(0.001, e)
		c.state.a = e
	end
	-- Row 13: three sparkles round the rim, in the wheel's plane, once in 3 s.
	for _, o in d.orbiters do
		local a = o.phase + t * math.pi * 2 / 3
		o.attach.WorldPosition = wheelCF.Position
			+ wheelBase:VectorToWorldSpace(Vector3.new(math.cos(a), math.sin(a), 0)) * 0.75 * H * e
	end
	-- Row 14: the cast shadows turn with the pet.
	if d.cast then
		local _, yaw = pivot:ToOrientation()
		d.cast.Rotation = NumberRange.new(math.deg(-yaw) + 180)
	end
end

function Sig.destroy(ctx)
	local d = ctx.data
	for _, card in d.arcs or {} do
		card.destroy()
	end
	if d.sun then
		d.sun:Destroy()
	end
	table.clear(d)
end

return Sig
