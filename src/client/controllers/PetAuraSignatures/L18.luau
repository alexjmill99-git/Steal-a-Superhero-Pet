--!nonstrict
-- L18 Goldchirr: signature module for its tier IV aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/L18.md (rows arrive from PetAuraCatalog).
--
-- The generic builders make every row; this module places what they cannot:
--   row 2   the shadow hand lies flat on the GP.Dial print and sweeps round its hub once in 12 s
--   row 5   the gold flakes rise 2H from the box under and round the wings; every 3 s they stop dead for 0.8 s
--   row 7   the front flakes sit below the head
--   row 8   the translucent AK.DialRing stands upright behind the right wing hinge, its face turned out to the
--           right and back, pale at 50%. Its two AK.Hand (second colour) sweep round its centre in 6 s and 0.5 s,
--           sized to the dial's face
--   row 9   CU.GoldSpread lies flat on the floor: each patch turns solid, spreads and flakes away, the drift spot
--           moving every 5 s
--   row 10  the core spark orbits the dial rim (0.55H) in 6 s, in the dial's plane
-- The beat (7 s): a single tick and both hands twitch (0.3 s); everything freezes and the fast hand snaps back
-- a quarter turn (0.9 s); time resumes at double speed, then normal (0.5 s). The shroud rows are the framework's.
local Kit = require(script.Parent.AuraKit)

local Sig = {}

local REF_H = 3.821
local SHADOW_SWEEP = 12
local SLOW_HAND, FAST_HAND = 6, 0.5
local FLAKE_EVERY, FLAKE_HOLD = 3, 0.8
local ORBIT_PERIOD = 6
-- The dial's centre on the reference rig (pivot space), behind and outside the right wing hinge, and its facing.
local DIAL_CENTRE = Vector3.new(2.15, 3.55, -1.2)
local DIAL_FACING = Vector3.new(0.75, 0, 0.66)
local BELOW_HEAD = Vector3.new(0, 1.05, -3.7)

local function bone(ctx, name)
	local skin = ctx.model.PrimaryPart
	local b = skin and skin:FindFirstChild(name, true)
	return if b and b:IsA("Bone") then b else nil
end

function Sig.prepare(ctx)
	local d = ctx.data
	local k = ctx.H / REF_H
	d.k = k
	local body = bone(ctx, "Body")
	local function onBody(name, p)
		return if body then Kit.boneAttachment(ctx, body, name, p - Kit.rest(ctx, body)) else Kit.pivotAttachment(ctx, name, p)
	end
	-- Row 5: the box under and round the wings (the framework's torso box).
	ctx.sites[5] = { ctx.bodyBox }
	ctx.sites[7] = { onBody("AuraBelowHead", BELOW_HEAD * k) }
	d.dialAt = onBody("AuraDial", DIAL_CENTRE * k)
	d.orbitAt = ctx.attachment(ctx.model.PrimaryPart, "AuraDialRim", Vector3.zero)
	d.clock = { slow = 0, fast = 0, shadow = 0 }
end

function Sig.build(ctx)
	local d = ctx.data
	local H = ctx.H
	-- Row 2: the shadow hand.
	d.shadow = ctx.items(2)
	for _, item in d.shadow do
		Kit.absolute(ctx, item)
	end
	-- Row 8: the dial (first part) and its two hands.
	d.dial, d.hands = nil, {}
	for _, item in ctx.items(8) do
		Kit.absolute(ctx, item)
		if not d.dial then
			d.dial = item
		else
			table.insert(d.hands, item)
			item.opacity = 1 -- the hands are solid second; the 50% is the dial's
		end
	end
	-- Row 5: flakes rise 2H over their life.
	d.flakes = ctx.items(5)
	for _, item in d.flakes do
		local e = item.instance
		local life = e.Lifetime.Max
		e.Speed = NumberRange.new(0.9 * 2 * H / life, 1.1 * 2 * H / life)
		e.SpreadAngle = Vector2.new(12, 12)
		e.Acceleration = Vector3.zero
		e.Drag = 0
	end
	-- Row 9: flat golden patches on the floor, the drift spot kept at floor height.
	if not ctx.movers["L18.FlatDrift"] then
		local drift = ctx.movers["MV.Drift"]
		ctx.movers["L18.FlatDrift"] = function(s, t)
			local cf, scale, alpha = drift(s, t)
			return CFrame.new(cf.X, 0.04, cf.Z), scale, alpha
		end
	end
	for _, item in ctx.items(9) do
		local e = item.instance
		e.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
		e.EmissionDirection = Enum.NormalId.Top
		e.Speed = NumberRange.new(0.01)
		e.SpreadAngle = Vector2.zero
		e.Acceleration = Vector3.zero
		e.LightEmission = 0.4
		e.ZOffset = 0.05
		item.mover = "L18.FlatDrift"
	end
	-- Row 10: the rim spark rides an attachment this module moves round the dial.
	d.rim = ctx.items(10)
	for _, item in d.rim do
		item.instance.Parent = d.orbitAt
		item.mover = "MV.Lock"
		item.attach = nil
	end
	d.timed = {}
	for _, row in { 5, 6, 7, 9, 10 } do
		for _, item in ctx.items(row) do
			table.insert(d.timed, item)
		end
	end
end

local function placeHand(item, entry, cf, scale)
	local native = entry.nativeSize
	local s = item.size * scale
	item.state.place = cf * CFrame.new(-entry.pivot.X / native.X * s.X, -entry.pivot.Y / native.Y * s.Y, 0)
	item.state.k = scale
	item.state.a = 1
end

function Sig.beat(ctx, i, p, f)
	local d = ctx.data
	d.beatStep, d.beatP = i, p
	if i == 3 then
		-- Time resumes at double speed for the first half, then normal.
		local scale = if p < 0.5 then 2 else 1
		for _, item in d.timed do
			if item.instance and item.instance:IsA("ParticleEmitter") then
				item.instance.TimeScale = scale
			end
		end
	end
	if i == 0 then
		d.beatStep = nil
	end
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	local H = ctx.H
	local hand = ctx.mesh("AK.Hand")
	local ring = ctx.mesh("AK.DialRing")
	local pivot = Kit.frame(ctx)
	local beating = ctx.beating()
	local step = if beating then d.beatStep else nil
	-- Hand clocks: normal; a twitch in the anticipation; stopped in the peak; double speed early in the decay.
	local speed = 1
	local twitch = 0
	local snap = 0
	if step == 1 then
		twitch = math.sin((d.beatP or 0) * math.pi * 6) * 0.09
	elseif step == 2 then
		speed = 0
		snap = Kit.smooth(math.min(1, (d.beatP or 0) / 0.25)) * math.pi * 0.5
	elseif step == 3 then
		speed = if (d.beatP or 0) < 0.5 then 2 else 1
		snap = math.pi * 0.5 * (1 - Kit.smooth(d.beatP or 0))
	end
	local c = d.clock
	c.slow += dt * speed / SLOW_HAND * math.pi * 2
	c.fast += dt * speed / FAST_HAND * math.pi * 2
	c.shadow += dt * speed / SHADOW_SWEEP * math.pi * 2

	-- Row 2: flat on the print, sweeping round the hub.
	local g = ctx.ground.CFrame
	for _, item in d.shadow do
		if item.instance and not item.dressed then
			item.dressed = true
			item.instance.Material = Enum.Material.SmoothPlastic
		end
		local hub = g * CFrame.new(0, 0.04, 0) * CFrame.Angles(0, -c.shadow, 0) * CFrame.Angles(-math.rad(90), 0, 0)
		if hand then
			placeHand(item, hand, hub, 1)
		end
	end

	-- Row 8: the dial and its hands.
	local centre = d.dialAt.WorldPosition
	local n = pivot:VectorToWorldSpace(DIAL_FACING.Unit)
	local dialCF = CFrame.lookAt(centre, centre + n) -- its ticked -Z face looks out
	d.dialCF = dialCF
	if d.dial then
		if d.dial.instance and not d.dial.dressed then
			d.dial.dressed = true
			d.dial.instance.Material = Enum.Material.Neon
		end
		d.dial.state.place = dialCF
		d.dial.state.k = 1
		d.dial.state.a = 1
	end
	local radius = d.dial and d.dial.size.X * 0.5 or 0.55 * H
	for i, item in d.hands do
		if item.instance and not item.dressed then
			item.dressed = true
			item.instance.Color = ctx.palette.second
			item.instance.Material = Enum.Material.Metal
		end
		local angle = (if i == 1 then c.slow else c.fast - snap) + twitch
		-- Reach: the slow hand to 0.8 of the inner rim, the fast one to 0.6; the hub sits on the dial's centre.
		local reach = (if i == 1 then 0.8 else 0.6) * 0.8 * radius
		local scale = if hand then reach / ((0.5 - hand.pivot.Y) * item.size.Y) else 0.5
		local cf = dialCF * CFrame.new(0, 0, -0.08 * H - i * 0.02 * H) * CFrame.Angles(0, 0, -angle)
		if hand then
			placeHand(item, hand, cf, scale)
		end
	end

	-- Row 10: the spark round the rim.
	local a = (now / ORBIT_PERIOD) * math.pi * 2
	d.orbitAt.WorldPosition = (dialCF * CFrame.new(math.cos(a) * 0.55 * H, math.sin(a) * 0.55 * H, -0.05 * H)).Position

	-- Row 5: every 3 s the flakes stop dead for 0.8 s (outside the beat, which freezes them itself).
	if not beating then
		local hold = (now % FLAKE_EVERY) < FLAKE_HOLD
		for _, item in d.flakes do
			if item.instance then
				item.instance.TimeScale = if hold then 0 else 1
			end
		end
	end
end

function Sig.destroy(ctx)
	table.clear(ctx.data)
end

return Sig
