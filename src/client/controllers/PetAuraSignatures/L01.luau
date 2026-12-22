--!nonstrict
-- L01 Stormray: signature module for its special aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/L01.md (rows arrive from PetAuraCatalog).
--
-- The generic builders make most rows; this module places what they cannot:
--   row 1   the ripple print sends one extra ripple each time a gate opens
--   row 4   the dust falls slowly in a box 1.2R wide and 4H tall standing on the back
--   row 7   six MK.DiscRipple gates on a 150 degree fan of radius 0.9R behind the dorsal spines, 1.2H to 1.8H above
--           the back, standing upright and facing forward, each playing CU.GateRipple facing forward
--   row 8   an AK.Lance in each gate, pointing forward: one gate at a time every 1.4 s it noses out 0.3 studs,
--           glints and withdraws (that is a gate opening: rows 1 and 10 answer it)
--   row 9   CU.DrillHelix at the whip tail tip, its tip pointing along the tail, one turn a second
--   row 10  the floor ring fires once per gate opening instead of on a clock
--   row 11  a TX.Chain beam between gates 2 and 5 that sags and swings
--   row 12  the bolt crosses the three dorsal spines in order every 2.5 s
-- the beat (9 s): gates dim and the dust hangs (0.5 s), all six open with every lance fully out and the helix running
-- the length of the tail (1.2 s), then the gates close one by one from the outside in (1.3 s).
-- States: moving, the gates follow on MV.Lag and the drill leaves its spiral in the world. Entrance: the gates
-- open one at a time left to right.
local Kit = require(script.Parent.AuraKit)

local Sig = {}

local UP = Vector3.yAxis
local GATES = 6
local FAN = math.rad(150)
local NOSE = 0.3 -- studs, the idle lance poke
local EVERY = 1.4 -- seconds between idle pokes
local POKE = 0.6 -- seconds a poke lasts (out, glint, back)

Sig.skip = { [11] = true } -- the chain is built here once its gates have loaded

function Sig.prepare(ctx)
	local d = ctx.data
	local lo, hi = Kit.bounds(ctx)
	d.lo, d.hi = lo, hi
	local back = hi.Y -- top of the body in the pivot frame
	local centreX = (lo.X + hi.X) * 0.5
	local centreZ = (lo.Z + hi.Z) * 0.5
	d.back = back

	-- Row 4: a box 1.2R wide and 4H tall standing on the back.
	local box = Instance.new("Part")
	box.Name = "AuraDustBox"
	box.Size = Vector3.new(1.2 * ctx.R, 4 * ctx.H, 0.6 * ctx.R)
	box.Transparency = 1
	box.Anchored = false
	box.CanCollide, box.CanQuery, box.CanTouch, box.CastShadow = false, false, false, false
	box.Massless = true
	box.CFrame = Kit.frame(ctx) * CFrame.new(centreX, back + 2 * ctx.H, centreZ)
	local weld = Instance.new("WeldConstraint")
	weld.Part0, weld.Part1 = box, Kit.skin(ctx)
	weld.Parent = box
	box.Parent = ctx.folder
	ctx.sites[4] = { box }

	-- Row 7 and 8: the fan's hub sits behind the dorsal line so the top gate is 1.8H above the back and the end
	-- gates (75 degrees down the fan) near 1.2H.
	local radius = 0.9 * ctx.R
	local hubY = back + 1.8 * ctx.H - radius
	local hub = Kit.pivotAttachment(ctx, "AuraGateHub", Vector3.new(centreX, hubY, centreZ + 0.25 * ctx.R))
	d.hub, d.radius = hub, radius
	ctx.sites[7] = { hub }
	ctx.sites[8] = { hub }

	-- Row 12: three dorsal spine points along the back line, front to rear.
	local spines = {}
	for i = 1, 3 do
		local z = centreZ + (i - 2) * 0.22 * (hi.Z - lo.Z)
		spines[i] = Kit.pivotAttachment(ctx, "AuraSpine" .. i, Vector3.new(centreX, back + 0.05 * ctx.H, z))
	end
	d.spines = spines
	ctx.sites[12] = spines

	-- Row 9: the drill's attachment at the tail tip, +Y along the tail (from the tail's base to its tip).
	local tip = ctx.site("tailtip")[1]
	local base = nil
	for _, b in ctx.model:GetDescendants() do
		if b:IsA("Bone") and b.Name == "Tail1" then
			base = b
		end
	end
	if tip then
		local dir = if base then (tip.WorldPosition - base.WorldPosition) else -Kit.frame(ctx).LookVector
		dir = if dir.Magnitude > 1e-3 then dir.Unit else Vector3.zAxis
		local a = ctx.attachment(tip, "AuraDrill", Vector3.zero)
		local right = dir:Cross(UP)
		right = if right.Magnitude > 1e-3 then right.Unit else Vector3.xAxis
		a.WorldCFrame = CFrame.fromMatrix(tip.WorldPosition, right, dir)
		ctx.sites[9] = { a }
		d.tail = { base, tip }
	end
end

function Sig.build(ctx)
	local d = ctx.data
	local f = Kit.frame(ctx)
	-- Gates (row 7) and lances (row 8) are placed by this module each frame.
	d.gates = {}
	for i, item in ctx.items(7) do
		Kit.absolute(ctx, item)
		d.gates[i] = { item = item, open = 0, poke = 0 }
	end
	d.lances = {}
	for i, item in ctx.items(8) do
		Kit.absolute(ctx, item)
		d.lances[i] = item
	end
	-- Row 7's CU.GateRipple: one emitter per gate, facing forward, built when the gate mesh loads.
	d.rippleRate = (ctx.layers[7].rate or 12) / GATES
	-- Row 4: box volume, slow fall.
	for _, item in ctx.items(4) do
		local e = item.instance
		e.Shape = Enum.ParticleEmitterShape.Box
		e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		e.EmissionDirection = Enum.NormalId.Bottom
		e.Speed = NumberRange.new(0.02 * ctx.H, 0.06 * ctx.H)
		e.Acceleration = Vector3.new(0, -0.01 * ctx.H, 0)
		e.Lifetime = NumberRange.new(4.5, 6)
	end
	-- Row 9: the drill's tip points along the tail.
	for _, item in ctx.items(9) do
		local e = item.instance
		e.Orientation = Enum.ParticleOrientation.VelocityParallel
		e.EmissionDirection = Enum.NormalId.Top
		e.Speed = NumberRange.new(0.01)
		e.Rotation = NumberRange.new(0)
		e.RotSpeed = NumberRange.new(0)
		e.SpreadAngle = Vector2.zero
		e.Lifetime = NumberRange.new(1, 1)
		d.drill = item
	end
	-- Row 10: flat rings, fired by gate openings.
	for _, item in ctx.items(10) do
		local e = item.instance
		e.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
		e.EmissionDirection = Enum.NormalId.Top
		e.Speed = NumberRange.new(0.01)
		e.LockedToPart = true
		item.rate = 0
		d.ring = e
	end
	-- Row 1: one extra ripple per gate opening.
	d.print = ctx.items(1)[1]
	-- Row 12: the bolt is fired in order across the spines.
	d.bolts = ctx.items(12)
	for _, item in d.bolts do
		item.rate = 0
		item.mover = nil
	end
	d.light = ctx.items(13)[1]
	d.born = os.clock()
	d.nextPoke = os.clock() + 1.6
	d.pokeGate = 0
	d.nextBolt = os.clock() + 1.2
	d.forward = f.LookVector
end

local function gateOpened(ctx, d)
	if d.print and d.print.instance then
		Kit.emit(ctx, d.print.instance, 1)
	end
	if d.ring then
		Kit.emit(ctx, d.ring, 1)
	end
end

-- Once a gate's disc has loaded: its CU.GateRipple emitter (row 7's second part), facing forward.
local function dressGate(ctx, d, g, i)
	local part = g.item.instance
	g.dressed = true
	part.Material = Enum.Material.Neon
	local a = Instance.new("Attachment")
	a.Name = "AuraGateFace"
	a.Parent = part
	local e, opacity = ctx.emitter(7, "CU.GateRipple", a)
	e.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
	e.EmissionDirection = Enum.NormalId.Top -- the disc's +Y is turned to face forward (see place)
	e.Speed = NumberRange.new(0.01)
	e.SpreadAngle = Vector2.zero
	e.Rotation = NumberRange.new(0)
	e.RotSpeed = NumberRange.new(0)
	e.LockedToPart = true
	e.Lifetime = NumberRange.new(1.6, 1.6)
	e.Size = NumberSequence.new(0.3 * ctx.R * 1.08)
	e.ZOffset = 0.3
	g.ripple = ctx.register(7, "emitter", e, { rate = d.rippleRate, opacity = opacity })
	g.face = a
end

function Sig.beat(ctx, i, p, f)
	local d = ctx.data
	d.stage, d.p = if i == 0 then nil else i, p
	if i == 2 and not d.peaked then
		d.peaked = true
		gateOpened(ctx, d)
		-- The helix runs the length of the tail: drill sprites along the tail bones.
		if d.drill and d.drill.instance and not f.reduced then
			Kit.emit(ctx, d.drill.instance, 4)
		end
	elseif i == 0 then
		d.peaked = nil
	end
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	if d.stage and not ctx.beating() then
		Sig.beat(ctx, 0, 1, f)
	end
	local t = os.clock()
	local pivot = Kit.frame(ctx)
	-- Owner choice, 10 Dec 2026 (height option 3): lower the fan so its top gate sits at the 2.2H cap above the
	-- floor, beats included, instead of the cap flattening the arc. Set once from the measured floor, never raised.
	if not d.hubFitted and f.groundY then
		d.hubFitted = true
		local want = f.groundY + 2.2 * ctx.H - d.radius - 0.17 * ctx.R -- the gate disc is 0.3R across
		local at = d.hub.WorldPosition
		if at.Y > want then
			d.hub.WorldPosition = Vector3.new(at.X, want, at.Z)
		end
	end
	local hub = d.hub.WorldCFrame
	local stage, p = d.stage, d.p or 0

	-- Idle pokes: one gate at a time every 1.4 s, left to right and round again.
	if not stage and t >= d.nextPoke then
		d.nextPoke = t + EVERY
		d.pokeGate = d.pokeGate % GATES + 1
		local g = d.gates[d.pokeGate]
		if g then
			g.pokeAt = t
		end
		gateOpened(ctx, d)
	end
	-- The bolt across the three spines, in order, every 2.5 s.
	if t >= d.nextBolt and not f.quiet then
		d.nextBolt = t + 2.5
		d.boltAt = t
		d.boltIndex = 0
	end
	if d.boltAt then
		local k = math.floor((t - d.boltAt) / 0.08) + 1
		while (d.boltIndex or 0) < math.min(k, 3) do
			d.boltIndex += 1
			local item = d.bolts[d.boltIndex] or d.bolts[1]
			if item and item.instance and ctx.frame.visible then
				Kit.emit(ctx, item.instance, 1)
			end
		end
		if d.boltIndex >= 3 then
			d.boltAt = nil
		end
	end

	-- Entrance: gates open one at a time left to right over the first 1.5 s.
	local age = t - d.born
	local moving = f.moving
	for i, g in d.gates do
		local item = g.item
		if item.instance and not g.dressed then
			dressGate(ctx, d, g, i)
		end
		local u = if GATES == 1 then 0.5 else (i - 1) / (GATES - 1)
		local a = -FAN / 2 + FAN * u
		local idle = math.sin(t * 1.3 + i) * math.rad(3)
		local entrance = Kit.smooth((age - (i - 1) * 0.22) / 0.35)
		-- Open amount: 1 at idle, dims in anticipation, 1.15 at peak, closes outside-in in decay.
		local open, glow = 1, 1
		if stage == 1 then
			glow = 1 - 0.55 * Kit.smooth(p * 2)
		elseif stage == 2 then
			open, glow = 1 + 0.15 * Kit.smooth(p * 5), 1.35
		elseif stage == 3 then
			local order = math.min(i, GATES + 1 - i) -- 1 for the outside pair, 3 for the inside pair
			local closeAt = (order - 1) / 3
			local c = Kit.smooth((p - closeAt) / 0.3)
			open, glow = 1.15 - 0.15 * c, 1.35 - 0.35 * c
		end
		local local_ = CFrame.Angles(0, 0, a + idle) * CFrame.new(0, d.radius, 0)
		local target = hub * local_ * CFrame.Angles(math.rad(90), 0, 0) -- disc upright, its +Y facing forward
		local world = target -- owner rule 10 Dec 2026: the gates move exactly with the ray, nothing trails
		item.state.place = world
		item.state.k = math.max(0.001, entrance * open)
		item.state.a = entrance * math.clamp(glow, 0, 1)
		if g.ripple then
			g.ripple.beatRate = glow * entrance
		end
		g.world = world

		-- The lance in this gate: hidden just behind the disc, nosing out on a poke, fully out at the peak.
		local lance = d.lances[i]
		if lance then
			local len = 0.28 * ctx.R
			local out = 0
			if g.pokeAt then
				local q = (t - g.pokeAt) / POKE
				if q >= 1 then
					g.pokeAt = nil
				else
					out = NOSE * math.sin(q * math.pi)
				end
			end
			local extend = 0
			if stage == 2 then
				extend = Kit.smooth(p * 4)
			elseif stage == 3 then
				local order = math.min(i, GATES + 1 - i)
				extend = 1 - Kit.smooth((p - (order - 1) / 3) / 0.3)
			end
			-- The lance lies along the pet's forward axis; its butt (pivot at -0.5 Y) sits in the disc.
			local fwd = pivot.LookVector
			local centre = world.Position + fwd * (out + extend * len - len * 0.5 + 0.05)
			local look = CFrame.lookAt(centre, centre + fwd) * CFrame.Angles(-math.rad(90), 0, 0) -- +Y forward
			lance.state.place = look
			lance.state.k = math.max(0.001, entrance)
			local shown = math.clamp((out / NOSE) + extend, 0, 1)
			lance.state.a = entrance * (0.35 + 0.65 * shown)
			if lance.instance then
				lance.instance.Material = if shown > 0.5 then Enum.Material.Neon else Enum.Material.SmoothPlastic
			end
		end
	end

	-- Row 11: the chain between gates 2 and 5, sagging and swinging.
	local g2, g5 = d.gates[2], d.gates[5]
	if g2 and g5 and g2.item.instance and g5.item.instance and not d.chain then
		local colours, opacity = ctx.colours(11)
		local a0 = Instance.new("Attachment")
		a0.Name = "AuraChain0"
		a0.Parent = g2.item.instance
		local a1 = Instance.new("Attachment")
		a1.Name = "AuraChain1"
		a1.Parent = g5.item.instance
		local beam = Instance.new("Beam")
		beam.Name = "Aura11_Chain"
		beam.Attachment0, beam.Attachment1 = a0, a1
		beam.Texture = ctx.texture("TX.Chain")
		beam.TextureMode = Enum.TextureMode.Static
		beam.TextureLength = 1
		beam.TextureSpeed = 0
		beam.Color = ColorSequence.new(colours[1])
		beam.Width0, beam.Width1 = 0.07 * ctx.R, 0.07 * ctx.R
		beam.Segments = 20
		beam.FaceCamera = true
		beam.LightEmission, beam.LightInfluence = 0.6, 0
		beam.Transparency = NumberSequence.new(1 - opacity)
		beam.Parent = ctx.folder
		d.chain = ctx.register(11, "beam", beam, { opacity = opacity })
		d.chainA = { a0, a1 }
	end
	if d.chain and d.chainA then
		-- Curve both ends downward (attachment +X points down), swinging forward and back.
		local swing = math.sin(t * math.pi * 2 / 4) * math.rad(25)
		local down = (-UP * math.cos(swing) + pivot.LookVector * math.sin(swing)).Unit
		for k, a in d.chainA do
			local pos = a.WorldPosition
			local side = (if k == 1 then -1 else 1) * pivot.RightVector
			a.WorldCFrame = CFrame.fromMatrix(pos, down, side:Cross(down).Unit)
		end
		local gap = (d.chainA[2].WorldPosition - d.chainA[1].WorldPosition).Magnitude
		d.chain.instance.CurveSize0 = gap * 0.45
		d.chain.instance.CurveSize1 = -gap * 0.45
	end

	-- Moving: the drill leaves its spiral in the world.
	if d.drill and d.drill.instance then
		d.drill.instance.LockedToPart = not moving
	end
end

function Sig.destroy(ctx)
	table.clear(ctx.data)
end

return Sig
