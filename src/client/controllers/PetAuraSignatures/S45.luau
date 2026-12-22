--!nonstrict
-- S45 Starlace: signature module for its tier IV aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/S45.md (rows arrive from PetAuraCatalog).
--
-- The rig is a pack of four eels; the owned eel (the PrimaryPart skin, at the pivot) carries the ring and the
-- dorsal nodes, so every bone here is looked up under the PrimaryPart only.
--
-- Placed here:
--   row 1   the ring's shadow on the floor, squashed to an ellipse by the ring's tilt
--   row 5   FB.Static at the five dorsal nodes (Node1..Node5), which light in sequence 0.4 s apart
--   row 6   FB.Glow at the same nodes, one glow as each lights
--   row 8   three concentric annuli (1.0, 0.8 and 0.62 of the row's 0.6R) wearing CU.RingGrains round the eel's
--           middle, pitched 26 degrees and wobbling 4 degrees over 8 s; each turns in its own plane at its own speed
--           (MV.Scroll is a lock in the framework: a radial band scrolls by turning)
--   row 9   FB.RingThin lying in the ring's plane, one pulse each time the fifth node lights
--   row 11  the shepherd moon, AK.GemOct, orbiting in the ring's plane every 6 s. The sheet's 0.5R is read as the
--           orbit's diameter (as the sheet's other sizes are), which puts it in the outer band's dark gap, as the
--           row's "in the ring gap" says
-- and runs the 8 s beat: the ring tips up to vertical (0.8 s); it spins like a dynamo while a TX.Arc beam jumps from
-- the ring to each dorsal node in turn, BT.Flash in main (1.2 s); it tilts back to 26 degrees and slows (1.2 s).
-- Reduced Effects holds the vertical pose; the arcs stay off with the flash.
local Kit = require(script.Parent.AuraKit)

local Sig = {}

local TILT = 26
local WOBBLE, WOBBLE_S = 4, 8
local BANDS = { 1.0, 0.8, 0.62 } -- of the row's size, outer to inner
local BAND_TURN = { 24, 15, 10 } -- seconds a turn, outer slowest
local BAND_SHIFT = { 0.012, 0.006, 0 } -- H along the ring normal, so the stacked bands never z-fight
local NODE_GAP = 0.4
local NODES = 5
local ARC_WIDTH = 0.12 -- H

local function leadBone(ctx, name)
	local skin = ctx.model.PrimaryPart
	local b = skin and skin:FindFirstChild(name, true)
	return if b and b:IsA("Bone") then b else nil
end

function Sig.prepare(ctx)
	local d = ctx.data
	local H = ctx.H
	local body = leadBone(ctx, "Body")
	d.body = body
	-- The ring's centre: the lead eel's middle, half its height above the Body bone (which rides low in the skin).
	local skin = ctx.model.PrimaryPart
	local mid = if skin then skin.Size.Y * 0.5 else 0.5 * H
	if body then
		d.centre = Kit.boneAttachment(ctx, body, "AuraRingCentre", Vector3.new(0, math.max(0, mid - Kit.rest(ctx, body).Y), 0))
	else
		d.centre = Kit.pivotAttachment(ctx, "AuraRingCentre", Vector3.new(0, mid, 0))
	end
	ctx.sites[8] = { d.centre }
	ctx.sites[11] = { d.centre }
	-- Row 9's pulse rides its own attachment beside the centre (attachments cannot nest), turned into the ring's
	-- plane each frame.
	d.pulseAt = ctx.attachment(d.centre.Parent, "AuraRingPulse", Vector3.zero)
	d.pulseAt.CFrame = d.centre.CFrame
	ctx.sites[9] = { d.pulseAt }
	-- The five dorsal nodes, head to tail.
	d.nodes = {}
	for i = 1, NODES do
		local n = leadBone(ctx, "Node" .. i)
		if n then
			table.insert(d.nodes, n)
		end
	end
	if #d.nodes > 0 then
		ctx.sites[5] = d.nodes
		ctx.sites[6] = d.nodes
	end
end

-- The ring's orientation, shared by the bands, the moon, the pulse and the shadow.
local function ringFrame(d, extra)
	return CFrame.Angles(math.rad(d.tilt or TILT), 0, 0) * (extra or CFrame.identity)
end

function Sig.build(ctx)
	local d = ctx.data
	local H = ctx.H
	d.angle = { 0, 0, 0 }
	d.moonAngle = 0
	d.spin = 1
	d.tilt = TILT

	-- Row 8: three bands, each its own size and speed, turned by the ring mover.
	d.bands = {}
	for i, item in ctx.items(8) do
		local k = BANDS[i] or 1
		item.size = item.size * k
		if item.instance then
			item.instance.Size = item.size
		end
		item.state.band = i
		item.mover = "S45.Band"
		-- The stacked bands would make a solid plate round the eel: draw them at 65% so the body reads through.
		item.opacity = item.opacity * 0.65
		d.bands[i] = item
	end
	ctx.movers["S45.Band"] = function(s, _t, dt)
		local i = s.band or 1
		d.angle[i] = (d.angle[i] + (dt or 0) * math.pi * 2 / (BAND_TURN[i] or 12) * d.spin) % (math.pi * 2)
		return ringFrame(d, CFrame.new(0, (BAND_SHIFT[i] or 0) * H, 0) * CFrame.Angles(0, d.angle[i], 0)), 1, 1
	end

	-- Row 11: the shepherd moon in the ring's plane, at the outer band's gap.
	local row = ctx.layers[11]
	local l = row.numbers.lengths and row.numbers.lengths[1]
	local orbit = (l and ctx.length(l.value, l.unit) or 0.5 * ctx.R) * 0.5
	local period = (row.numbers.seconds and row.numbers.seconds[1]) or 6
	for _, item in ctx.items(11) do
		item.mover = "S45.Moon"
		d.moon = item
	end
	ctx.movers["S45.Moon"] = function(_s, _t, dt)
		d.moonAngle = (d.moonAngle + (dt or 0) * math.pi * 2 / period * d.spin) % (math.pi * 2)
		local a = d.moonAngle
		return ringFrame(d, CFrame.new(math.cos(a) * orbit, 0.02 * H, math.sin(a) * orbit) * CFrame.Angles(a, a * 0.5, 0)), 1, 1
	end

	-- Row 1: the shadow, squashed with the tilt in step.
	d.shadow = ctx.items(1)[1]

	-- Rows 5 and 6: per-node share of the row's rate, given to the lit node only.
	d.static, d.glow = {}, {}
	for i, item in ctx.items(5) do
		d.static[i] = { item = item, rate = item.rate }
		item.rate = 0
	end
	for i, item in ctx.items(6) do
		d.glow[i] = item
		item.rate = 0
	end

	-- Row 9: the ring pulse, a flat ring particle lying in the ring's plane.
	for _, item in ctx.items(9) do
		local e = item.instance
		e.Parent = d.pulseAt
		e.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
		e.EmissionDirection = Enum.NormalId.Top
		e.Speed = NumberRange.new(0.01)
		e.SpreadAngle = Vector2.zero
		e.Acceleration = Vector3.zero
		e.Drag = 0
		e.Rotation = NumberRange.new(0)
		e.RotSpeed = NumberRange.new(0)
		e.ZOffset = 0.2
		item.rate = 0
		d.pulse = item
	end

	-- The beat's arc: one beam from a point on the ring to the lit node.
	local tex = ctx.texture("TX.Arc")
	local a0 = ctx.attachment(d.centre.Parent, "AuraArcFrom", Vector3.zero)
	local beam = Instance.new("Beam")
	beam.Name = "AuraNodeArc"
	beam.Attachment0 = a0
	beam.Texture = tex or ""
	beam.TextureMode = Enum.TextureMode.Stretch
	beam.TextureSpeed = 3
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.FaceCamera = true
	beam.Segments = 12
	beam.Width0, beam.Width1 = ARC_WIDTH * H, ARC_WIDTH * H * 0.6
	beam.CurveSize0, beam.CurveSize1 = 0.3 * H, -0.3 * H
	beam.Color = ColorSequence.new(ctx.palette.core, ctx.palette.main)
	beam.Transparency = NumberSequence.new(1)
	beam.Enabled = false
	ctx.own(beam, a0)
	d.arc, d.arcFrom = beam, a0
end

function Sig.beat(ctx, i, p, f)
	local d = ctx.data
	if i == 0 then
		d.stage, d.p = nil, nil
		return
	end
	d.stage, d.p = i, p
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	local H = ctx.H
	if d.stage and not ctx.beating() then
		Sig.beat(ctx, 0, 1, f)
	end
	local stage, p = d.stage, d.p or 0
	local rest = TILT + WOBBLE * math.sin(now * math.pi * 2 / WOBBLE_S)
	-- Tilt and spin through the beat.
	local tilt, spin = rest, 1
	if stage == 1 then
		tilt = rest + (90 - rest) * Kit.smooth(p)
	elseif stage == 2 then
		tilt, spin = 90, 1 + 5 * math.sin(math.min(1, p) * math.pi)
	elseif stage == 3 then
		tilt, spin = 90 + (rest - 90) * Kit.smooth(p), 1 + 1.5 * (1 - p)
	end
	if f.reduced and stage then
		tilt, spin = 90, 1
	end
	d.tilt, d.spin = tilt, spin

	-- Dress the bands once loaded: the baked grain map, white so it shows its own colours.
	local grains = ctx.texture("CU.RingGrains")
	for _, item in d.bands or {} do
		local m = item.instance
		if m and not item.dressed then
			item.dressed = true
			m.Size = item.size
			m.Color = Color3.new(1, 1, 1)
			m.Material = Enum.Material.SmoothPlastic
			if grains then
				m.TextureID = grains
			end
		end
	end
	if d.moon and d.moon.instance and not d.moon.dressed then
		d.moon.dressed = true
		d.moon.instance.Material = Enum.Material.Neon
	end
	-- Row 1: the shadow is the ring seen from above.
	local sh = d.shadow and d.shadow.instance
	if sh then
		local k = math.max(0.12, math.abs(math.cos(math.rad(tilt))))
		local want = d.shadow.size * Vector3.new(1, 1, k)
		if (sh.Size - want).Magnitude > 0.01 then
			sh.Size = want
		end
	end

	-- Dorsal nodes: one lit at a time, 0.4 s apart, head to tail; the fifth sends a pulse round the ring.
	local n = #d.nodes
	if n > 0 then
		local lit = math.floor(now / NODE_GAP) % n + 1
		if lit ~= d.lit then
			d.lit = lit
			for i, s in d.static do
				s.item.rate = if i == lit then s.rate * n else 0
			end
			local g = d.glow[lit]
			if g and g.instance then
				Kit.emit(ctx, g.instance, 1)
			end
			if lit == n and d.pulse and d.pulse.instance and not f.reduced then
				Kit.emit(ctx, d.pulse.instance, 1)
			end
		end
	end
	-- The pulse lies in the ring's plane.
	if d.pulseAt then
		d.pulseAt.CFrame = d.centre.CFrame * ringFrame(d)
	end

	-- The arc: jumps from the ring to each node in turn through the peak.
	local beam = d.arc
	if beam then
		local on = stage == 2 and not f.reduced and n > 0
		if on then
			local k = math.clamp(math.floor(p * n) + 1, 1, n)
			local node = d.nodes[k]
			beam.Attachment1 = node
			-- From the outer band's rim on the side facing the node.
			local centre = d.centre.WorldPosition
			local toward = node.WorldPosition - centre
			local ringCF = d.centre.WorldCFrame * ringFrame(d)
			local flat = ringCF:VectorToObjectSpace(toward) * Vector3.new(1, 0, 1)
			local r = (d.bands[1] and d.bands[1].size.X or 0.6 * ctx.R) * 0.5
			local from = if flat.Magnitude > 1e-3 then flat.Unit * r else Vector3.new(0, 0, -r)
			d.arcFrom.CFrame = d.centre.CFrame * ringFrame(d) * CFrame.new(from)
			local flick = 0.25 + 0.75 * math.abs(math.sin(now * 37))
			beam.Transparency = NumberSequence.new(1 - flick * f.strength)
		end
		beam.Enabled = on
	end
end

function Sig.destroy(ctx)
	table.clear(ctx.data)
end

return Sig
