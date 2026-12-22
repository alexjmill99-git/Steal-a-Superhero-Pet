-- Each roster family has a physical leading shape. Sample the same path at an earlier age
-- for the wake, so the tail inherits the turn of the strike and stays in its own footprint.
local Motion = {}
local UP = Vector3.yAxis
-- span, height and depth are proportions of the widest part of the front.
local cuff = {shape = "Block", span = 0.54, height = 0.58, depth = 0.84, tilt = -0.12}
local blade = {shape = "Block", span = 0.83, height = 0.16, depth = 0.38, tilt = -0.3}
local roller = {shape = "Cylinder", span = 0.88, height = 0.45, depth = 0.45, tilt = 0}
local lens = {shape = "Ball", span = 0.50, height = 0.43, depth = 0.94, tilt = 0}
local shard = {shape = "Block", span = 0.28, height = 0.78, depth = 0.38, tilt = -0.48}
local vapor = {shape = "Ball", span = 0.92, height = 0.58, depth = 0.59, tilt = 0}
local plate = {shape = "Block", span = 0.90, height = 0.16, depth = 0.64, tilt = 0.12}
local rim = {shape = "Ball", span = 0.87, height = 0.20, depth = 0.33, tilt = -0.06}

Motion.Profiles = {
	ceramicKnock = cuff, lowArc = blade, dustTrail = roller, gaugeBeam = lens, shockRing = rim,
	toolArc = blade, greenRipple = rim, signalBeam = lens, lampFlash = lens, brassRipple = rim,
	sandWake = blade, dustRing = roller, amberCore = lens, sandEruption = shard,
	frostLine = shard, iceTick = shard, whitePulse = lens, orbitStrike = rim, orbitCollapse = rim,
	emberPuff = cuff, emberRing = roller, flameSeam = blade, pressureFront = vapor, slagDrop = roller,
	greenJet = vapor, vaporBurst = vapor, spikeCrown = shard, cloudSettle = vapor,
	sparkTrail = blade, boltDown = shard, sparkBeam = lens, crownDischarge = shard,
	pressSlam = plate, lightTrace = lens, bandPulse = rim, sealSurge = plate, sealStamp = plate, markerFall = plate,
}

-- Zones 8–10 authored families (2026-11-28). Their physical leading shape is the move's own
-- geometry in EnemyCastFx (shield, shield wall, ram, counterweight, beam head, planets, star shard,
-- lance, seal disc, cleave plane, crown, seal wheel); the profile only sizes the crest and the wake
-- ribs that peel off it. `custom` marks a family whose head is drawn by EnemyCastFx itself.
local shield = {shape = "Block", span = 0.9, height = 1.1, depth = 0.22, tilt = 0, custom = true}
local wall = {shape = "Block", span = 1.0, height = 0.8, depth = 0.18, tilt = 0, custom = true}
local weight = {shape = "Block", span = 0.8, height = 0.7, depth = 0.8, tilt = 0, custom = true}
local beam = {shape = "Ball", span = 0.5, height = 0.5, depth = 0.9, tilt = 0, custom = true}
local planet = {shape = "Ball", span = 0.6, height = 0.6, depth = 0.6, tilt = 0, custom = true}
local lance = {shape = "Block", span = 0.3, height = 0.3, depth = 1.2, tilt = 0, custom = true}
local seal = {shape = "Cylinder", span = 0.9, height = 0.14, depth = 0.9, tilt = 0, custom = true}
for name, profile in {
	braceRam = shield, plateRebound = shield, buttressDrive = wall, counterweight = weight, twinPress = lance,
	pointerCast = beam, surveyRing = planet, meridianSight = beam, steppedOrbit = planet, fallingMarkers = shard,
	sealThrust = lance, twinStamps = seal, sealCleave = wall, recedingCrown = shard, closingSeal = seal,
	closingSealLane = seal,
} do
	Motion.Profiles[name] = profile
end

function Motion.Prepare(fx, part)
	fx.profile = Motion.Profiles[fx.fam.name] or rim
	fx.freeFromSocket = part.anchor ~= "target" and fx.kind ~= "ring"
		and (part.side or 0) == 0 and (part.start or 0) == 0 and (part.forward or 0) == 0
	local breadth = if fx.kind == "lane" then math.min(fx.w - 1.1, fx.l * 0.64)
		elseif fx.kind == "ring" then (fx.outer - fx.inner - 1.1) * 0.65 else fx.outer * 0.60
	fx.breadth = math.clamp(breadth, 0.5, if fx.guardian then 9.4 else 4.4)
	fx.strokeTime = math.clamp(fx.fam.duration * 0.60, 0.24, 0.54)
	local offset = fx.socket - fx.c
	fx.socketAngle = if part.anchor == "target" then 0 else math.atan2(offset:Dot(fx.r), offset:Dot(fx.d))
end

function Motion.BandAngle(fx, age)
	local t = math.clamp(age / fx.strokeTime, 0, 1)
	return fx.socketAngle + 3.7 * (1 - (1 - t)^2)
end

function Motion.Sample(fx, age)
	local t = math.clamp(age / fx.strokeTime, 0, 1)
	local p = 1 - (1 - t)^2
	local swell = 0.32 + 0.68 * math.sin(math.pi * math.min(1, t * 3) * 0.5)
	local width = fx.breadth * swell
	local h = 0.26 + fx.breadth * (0.14 + 0.12 * math.sin(math.pi * t))
	if fx.guardian then
		-- A high crest clears the feet. Keep its footprint fixed while it lifts.
		h += fx.breadth * (0.1 + 0.19 * math.sin(math.pi * t))
	end
	local pos, forward
	if fx.kind == "lane" then
		local inset = 0.55 + width * 0.52
		local along = math.min(fx.l * 0.5, inset) + math.max(0, fx.l - 2 * inset) * p
		forward = fx.d
		local side = if fx.profile == blade then math.sin(t * math.pi) * (fx.w - 1.1 - width) * 0.25 else 0
		pos = fx.c + forward * along + fx.r * side + UP * h
	else
		local sweep = fx.kind == "ring" or fx.fam.name == "lowArc"
		local angle = if sweep then Motion.BandAngle(fx, age) else fx.socketAngle + 0.22 * math.sin(t * math.pi)
		local radial = fx.d * math.cos(angle) + fx.r * math.sin(angle)
		local radius = math.max(0, fx.outer - 0.6 - width * 0.68)
		if fx.kind == "ring" then
			radius = (fx.inner + fx.outer) * 0.5
		else
			radius *= p
		end
		forward = if sweep then fx.r * math.cos(angle) - fx.d * math.sin(angle) else radial
		pos = fx.c + radial * radius + UP * h
	end
	if fx.freeFromSocket then
		-- Ease from the posed socket into the lane or self strike. A target mark, offset lane
		-- or ring is planted independently and can never draw a bridge through safe ground.
		local join = math.min(1, t / 0.49)
		pos = fx.socket:Lerp(pos, join * (2 - join))
	end
	return CFrame.lookAlong(pos, forward), width
end

return Motion
