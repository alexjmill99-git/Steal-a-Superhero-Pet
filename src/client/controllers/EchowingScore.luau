local Resonance = require(script.Parent.EchowingResonance)
local G = require(script.Parent.EchowingGeometry)
local Templates = require(script.Parent.EchowingVfxTemplates)

local Score = {}
local ICE, AQUA, BLUE, DARK = G.Ice, G.Aqua, G.Blue, G.Shadow
local UP = Vector3.yAxis
local RAD = math.rad
local PI = math.pi
local TAU = 2 * PI

local function ramp(time, duration)
	return math.clamp(time / duration, 0, 1)
end

local function ease(time, duration)
	return 1 - (1 - ramp(time, duration)) ^ 2
end

local function envelope(time, life, attack, hold)
	if time < 0 or time >= life then
		return 0
	end
	return ramp(time, attack or 0.035) * (1 - ramp(time - (hold or 0.08), life - (hold or 0.08))) ^ 1.24
end

local function lerp(from, to, alpha)
	return from + (to - from) * alpha
end

local function frameAt(position, direction)
	if direction.Magnitude < 0.001 then
		direction = -Vector3.zAxis
	end
	return CFrame.lookAlong(position, direction, if math.abs(direction.Unit.Y) > 0.97 then Vector3.xAxis else UP)
end

local function arc(s, key, frame, radius, a, b, pieces, width, color, opacity, style)
	if opacity < 0.013 then
		return
	end
	style = style or {}
	style.width, style.color, style.opacity = width, color, opacity
	G.Arc(s, key, frame, radius, a, b, pieces, style)
end

local function broken(s, key, frame, radius, pieces, offset, sweep, width, color, opacity, perSection, style)
	for index = 1, pieces do
		local a = offset + TAU / pieces * (index - 1)
		arc(s, key .. index .. "_", frame, radius, a, a + sweep, perSection, width, color, opacity, style)
	end
end

local function strokeBand(s, key, frame, radius, first, last, pieces, width, opacity, color, limit)
	if opacity < 0.013 then
		return
	end
	local options = { billboard = true, limit = limit }
	local function taper(angle)
		local portion = (angle - first) / (last - first)
		return width * (0.14 + 0.86 * math.max(0, math.sin(portion * PI)) ^ 0.65), 0
	end
	options.shape = taper
	arc(s, key .. "shadow", frame, radius - width * 0.20, first, last, pieces, width, DARK, opacity * 0.47, options)
	options.shape = function(angle)
		return taper(angle) * 0.82, 0
	end
	arc(
		s,
		key .. "body",
		frame * CFrame.new(0, 0.09, 0),
		radius + width * 0.14,
		first,
		last,
		pieces,
		width,
		color,
		opacity * 0.95,
		options
	)
	options.shape = function(angle)
		return taper(angle) * 1.27, 0
	end
	options.depth, options.brightness = 0.18, 2.45
	arc(
		s,
		key .. "fringe",
		frame * CFrame.new(0, 0.13, 0),
		radius + width * 0.18,
		first,
		last,
		math.max(2, pieces - 2),
		width,
		AQUA,
		opacity * 0.22,
		options
	)
	options.shape = function(angle)
		return taper(angle) * 0.46, 0
	end
	options.depth, options.brightness = 0.27, 2.85
	arc(
		s,
		key .. "edge",
		frame * CFrame.new(0, 0.15, 0),
		radius + width * 0.30,
		first,
		last,
		math.max(2, pieces - 2),
		width,
		ICE,
		opacity,
		options
	)
end

local function ball(s, key, point, direction, w, h, length, color, opacity)
	G.Solid(s, key, "Ball", frameAt(point, direction), Vector3.new(w, h, length), color, opacity)
end

local function kite(s, key, point, direction, width, length, roll, color, opacity)
	local orientation = frameAt(point, direction) * CFrame.Angles(0, 0, roll)
	G.Solid(s, key, "Kite", orientation, Vector3.new(width, width * 0.48, length), color, opacity)
end

local function flecks(s, prefix, basis, time, count, streaks, fullLife, drag, speed, rise, bias)
	if s.quality == 1 or s.reduced or time < 0 or time > fullLife then
		return
	end
	if s.quality == 2 then
		count = math.ceil(count / 2)
		streaks = math.ceil(streaks / 2)
	end
	for index = 1, count + streaks do
		local source = s.scatter[index]
		local angle = source.angle + (bias or 0)
		local elevation = source.height * rise
		local direction = basis:VectorToWorldSpace(Vector3.new(math.cos(angle), elevation, math.sin(angle))).Unit
		local distance = (1 - math.exp(-time * drag)) / drag * speed * source.speed
		local position = basis.Position + direction * distance - UP * time ^ 2 * 2.2
		local fade = envelope(time, fullLife * source.life, 0.018, 0.036)
		local large = count >= 7 or streaks >= 2
		if index > count then
			G.Stroke(
				s,
				prefix .. index,
				position - direction * (0.70 + source.size * (if large then 6 else 4)),
				position,
				0,
				if large then 0.124 else 0.066,
				if index % 2 == 0 then ICE else AQUA,
				0.98 * fade
			)
		else
			kite(
				s,
				prefix .. index,
				position,
				direction,
				source.size * (if large then 0.91 else 0.65),
				source.size * (if large then 2.24 else 1.70),
				angle + time * 8,
				if index % 3 == 0 then BLUE else ICE,
				0.96 * fade
			)
		end
	end
end

local function charge(s, time)
	local a, quality = s.accept, s.quality
	local span = a.releaseAt - a.acceptedAt
	local rampIn = ramp(time, 0.045)
	local rampOut = 1 - ramp(time - span, 0.05)
	local opacity = rampIn * rampOut
	local action = a.slot
	local socketName = if a.actor == "Bat" then "CastOrigin" else "Hand"
	local hand = s:socket(socketName)
	local muzzle = hand
	local forward = frameAt(muzzle.Position, a.aim - muzzle.Position)
	local plane = forward * CFrame.Angles(PI / 2, 0, 0)
	local progress = ramp(time, span)
	if action == 1 then
		-- The hand trail starts with the wind-up and follows the live hand through the swing.
		-- Its slash flipbook and streak sparks fire at release on the cast's server clock.
		local batTurn = a.actor == "Bat"
		local trailHandle = s:play("sweepHand", if batTurn then "SweepBat" else "SweepPlayer", hand, {
			at = a.releaseAt,
			manual = true,
			follow = function()
				local live = s:socket(socketName)
				local toward = Vector3.new(a.aim.X - live.Position.X, 0, a.aim.Z - live.Position.Z)
				return if toward.Magnitude > 0.05 then CFrame.lookAlong(live.Position, toward.Unit) else live
			end,
			scale = if batTurn then 0.75 else 1,
		})
		if trailHandle then
			s.sweepHandle = trailHandle
		end
		arc(
			s,
			"soleCoil",
			plane,
			lerp(0.29, 0.22, progress),
			-0.95,
			2.25,
			4,
			0.134,
			ICE,
			opacity * 0.78,
			{ billboard = true }
		)
		return
	end
	if action == 4 then
		local fan = frameAt(hand.Position, Vector3.new(forward.LookVector.X, 0, forward.LookVector.Z))
		local other = hand * CFrame.new(-0.70, 0, 0)
		local firstPlane = CFrame.new(hand.Position:Lerp(fan.Position, progress)) * fan.Rotation
		local secondPlane = CFrame.new(other.Position:Lerp(fan.Position, progress)) * fan.Rotation
		arc(
			s,
			"drawFanA",
			firstPlane,
			lerp(0.62, 1.72, progress),
			-1.57,
			0.08,
			4,
			0.18,
			AQUA,
			0.88 * opacity,
			{ billboard = true }
		)
		arc(
			s,
			"drawFanB",
			secondPlane,
			lerp(0.62, 1.72, progress),
			-0.08,
			1.57,
			4,
			0.15,
			BLUE,
			0.79 * opacity * s.secondary,
			{ billboard = true }
		)
		return
	end
	local pinch = hand.Position + forward.LookVector * (if action == 3 then 0.38 else 0.65)
	local left = if a.actor ~= "Bat" then hand.Position - hand.RightVector * 0.125 else s:socket("ReceiverL").Position
	local right = if a.actor ~= "Bat" then hand.Position + hand.RightVector * 0.125 else s:socket("ReceiverR").Position
	local ears = (left + right) * 0.5
	local center = if action == 5 then ears:Lerp(pinch, 0.44 + 0.56 * progress) else pinch
	local feed = ramp(time, 0.055) * opacity
	if feed > 0 then
		local beamWidth = if action == 3 then 0.10 else 0.23
		G.Stroke(s, "feedShadowL", left, pinch, beamWidth * 1.75, beamWidth * 0.62, DARK, 0.74 * feed, nil, -0.44)
		G.Stroke(s, "feedL", left, pinch, beamWidth, beamWidth * 0.36, ICE, 0.92 * feed, nil, -0.52)
		if quality >= 2 then
			G.Stroke(s, "feedShadowR", right, pinch, beamWidth * 1.75, beamWidth * 0.62, DARK, 0.74 * feed, nil, 0.44)
			G.Stroke(s, "feedR", right, pinch, beamWidth, beamWidth * 0.36, AQUA, 0.91 * feed, nil, 0.52)
		end
	end
	if action == 3 then
		-- Gather: a pinpoint glint grows at the hand while flecks pull inward to it.
		s:play("needleGather", "NeedleGather", CFrame.new(pinch), {
			at = a.acceptedAt,
			manual = true,
			follow = function()
				local live = s:socket(socketName)
				return CFrame.new(live.Position + forward.LookVector * 0.38)
			end,
		})
		ball(s, "needlePinch", pinch, forward.LookVector, 0.10, 0.10, 0.24, ICE, feed * 0.88)
		return
	end
	local coreRadius = lerp(0.24, 0.68, progress)
	ball(
		s,
		"gatheredHalo",
		center,
		forward.LookVector,
		coreRadius * 2.35,
		coreRadius * 2.35,
		coreRadius * 2.12,
		AQUA,
		0.62 * feed
	)
	ball(
		s,
		"gatheredCore",
		center,
		forward.LookVector,
		coreRadius * 1.42,
		coreRadius * 1.42,
		coreRadius * 1.71,
		ICE,
		0.94 * feed
	)
	if quality >= 2 then
		local rings = if action == 5 then 3 else 2
		for index = 1, rings do
			local pitch = if action == 5 then ({ 30, -30, 0 })[index] else index * 90
			local ring = CFrame.new(center) * plane.Rotation * CFrame.Angles(RAD(pitch), time * (3.0 - index), 0)
			local radius = lerp(1.7 - index * 0.4, 0.65, ease(time - (0.14 + index * 0.10), 0.08))
			for bank = 1, 2 do
				local start = index * 0.47 + PI * (bank - 1)
				strokeBand(
					s,
					"chargeBand" .. index .. "_" .. bank,
					ring,
					radius,
					start,
					start + 2.31,
					4,
					0.34,
					0.92 * feed * s.secondary,
					if index == 1 then AQUA else BLUE
				)
			end
		end
	end
end

-- M1 (owner large-area rule): a 120 degree fan, 18 studs, centred on the avatar and facing the target.
-- Every layer's outer edge stays within 19.8 studs (10% past the server footprint). Stages:
--   anticipation  coil at the active socket and the hand trail (charge)
--   release       0-0.07: the whole fan flashes in at once (edge spokes and interior streaks), so the
--                 damaging footprint is visible at first damage
--   sweep         0-0.10: the crescent front crosses the fan, left to right on the player's turn,
--                 right to left on the bat's; band centre grows 11 -> 16.6
--   peak          dark under-layer, aqua body, ice lip, a raised ridge 1.3 studs up and a floor print:
--                 three heights so the side view has depth
--   decay         body gone by 0.30, raised ridge by 0.36, separated after-ridge and floor print by 0.48
-- The footprint follows the live avatar root while it plays, so a running avatar never walks into it.
-- The bat adds an outer rim 0.04 s late on the player's turn and joins its crescent on its own turn.
local SWEEP_SPREAD = RAD(60)
local SWEEP_RADIUS = 16.6 -- centre of the band
local SWEEP_REACH = 18

local function sweepFront(time, sign)
	local progress = ease(time, 0.10)
	return sign * lerp(-SWEEP_SPREAD, SWEEP_SPREAD, progress)
end

local function sweep(s, time)
	local r, a = s.release, s.accept
	if time > 0.50 then
		if s.sweepHandle then
			s.sweepHandle:Release()
			s.sweepHandle = nil
		end
		return
	end
	local batTurn = a.actor == "Bat"
	local sign = if batTurn then -1 else 1
	local flat = Vector3.new(r.direction.X, 0, r.direction.Z)
	local base = (r.areaOrigin or r.origin) - UP * 0.65
	local mount = frameAt(base, flat)
	local sheet = mount * CFrame.Angles(RAD(3), 0, RAD(4) * sign)
	local limits = s:clip("sweep", mount, SWEEP_REACH + 1.4, -SWEEP_SPREAD, SWEEP_SPREAD, 32, 0.13)
	local startAngle = -sign * SWEEP_SPREAD
	local front = sweepFront(time, sign)
	local low, high = math.min(startAngle, front), math.max(startAngle, front)
	local radius = lerp(11, SWEEP_RADIUS, ease(time, 0.08))
	local fade = envelope(time, 0.30, 0.012, 0.11)
	local pieces = if s.quality == 3 then 22 else 14
	local function taper(angle)
		local p = math.min(1, math.abs(angle) / SWEEP_SPREAD)
		return math.max(0, math.cos(p * PI / 2)) ^ 0.5
	end
	local function leading(angle)
		return 0.45 + 0.55 * math.clamp(1 - math.abs(angle - front) / 0.5, 0, 1)
	end
	local common = { crop = true, limit = limits, billboard = true }

	-- Release: the whole footprint flashes in at once.
	local flash = envelope(time, 0.16, 0.008, 0.035)
	if flash > 0.013 then
		for _, edge in { -SWEEP_SPREAD, SWEEP_SPREAD } do
			local reach = math.min(SWEEP_REACH - 0.4, limits(edge))
			local unit = sheet:VectorToWorldSpace(Vector3.new(math.sin(edge), 0, -math.cos(edge)))
			if reach > 3 then
				G.Stroke(s, "sweepEdgeShade" .. edge, base + unit * 2.5, base + unit * reach, 0.5, 0.9, DARK, flash * 0.55)
				G.Stroke(s, "sweepEdge" .. edge, base + unit * 2.5, base + unit * reach, 0.16, 0.42, ICE, flash)
			end
		end
		if s.quality >= 2 then
			for index = 1, 7 do
				local angle = -SWEEP_SPREAD + (index - 0.5) * (2 * SWEEP_SPREAD / 7)
				local reach = math.min(SWEEP_REACH - 2, limits(angle))
				local unit = sheet:VectorToWorldSpace(Vector3.new(math.sin(angle), 0, -math.cos(angle)))
				local inner = 4 + (index % 3)
				if reach > inner + 1 then
					G.Stroke(
						s,
						"sweepFill" .. index,
						base + unit * inner,
						base + unit * reach,
						0.05,
						0.32,
						if index % 2 == 0 then AQUA else ICE,
						flash * 0.55 * s.secondary
					)
				end
			end
		end
	end

	-- Sweep and peak: under-layer, body, lip.
	if high - low > 0.03 then
		-- Under-layer and body lie flat in the sheet plane so the band reads broad from the chase
		-- camera; camera-facing ribbons at this radius break into a zigzag.
		local under = table.clone(common)
		under.billboard = false
		under.emission, under.depth, under.brightness = 0, -0.12, 1
		under.shape = function(angle)
			return 3.2 * taper(angle), 0
		end
		arc(s, "sweepUnder", sheet * CFrame.new(0, -0.1, 0), radius, low, high, pieces, 3.2, DARK, fade * 0.6, under)
		local body = table.clone(common)
		body.billboard = false
		body.brightness = 2.4
		body.shape = function(angle)
			return 2.6 * taper(angle), 0.22 * taper(angle)
		end
		body.intensity = leading
		arc(s, "sweepBody", sheet, radius, low, high, pieces, 2.6, AQUA, fade * 0.95, body)
		local lip = table.clone(common)
		lip.depth, lip.brightness, lip.intensity = 0.3, 3.4, leading
		lip.shape = function(angle)
			return 0.48 * taper(angle) + 0.05, 0.24 * taper(angle)
		end
		arc(
			s,
			"sweepLip",
			sheet * CFrame.new(0, 0.06, 0),
			radius + 1.15,
			low,
			high,
			pieces,
			0.48,
			ICE,
			envelope(time, 0.20, 0.01, 0.07),
			lip
		)
	end

	-- Sparks thrown off the moving front at three points of the sweep.
	if s.quality >= 2 then
		for index, at in { 0.015, 0.05, 0.085 } do
			if time >= at then
				local angle = sweepFront(at, sign)
				local reach = math.min(SWEEP_RADIUS + 0.8, limits(angle))
				local point = sheet:PointToWorldSpace(Vector3.new(reach * math.sin(angle), 0.3, -reach * math.cos(angle)))
				local tangent = sheet:VectorToWorldSpace(Vector3.new(math.cos(angle) * sign, 0.25, math.sin(angle) * sign))
				s:play("sweepSpark" .. index, "SweepBat", CFrame.lookAlong(point, tangent.Unit), {
					at = r.releaseAt + at,
					scale = 1.5,
				})
			end
		end
	end

	-- Peak depth: a raised ridge 1.3 studs up and a floor print, each with its own decay.
	if s.quality >= 2 then
		local ridgeTime = time - 0.02
		local ridgeFront = sweepFront(math.max(0, ridgeTime), sign)
		local rLow, rHigh = math.min(startAngle, ridgeFront), math.max(startAngle, ridgeFront)
		if rHigh - rLow > 0.03 then
			local ridge = table.clone(common)
			ridge.shape = function(angle)
				return 0.32 * taper(angle), 0
			end
			ridge.brightness = 2.8
			arc(
				s,
				"sweepRidge",
				sheet * CFrame.new(0, 1.3, 0) * CFrame.Angles(0, 0, sign * RAD(8)),
				lerp(8, 13.2, ease(ridgeTime, 0.10)),
				rLow,
				rHigh,
				14,
				0.32,
				BLUE,
				0.85 * envelope(ridgeTime, 0.36, 0.02, 0.10) * s.secondary,
				ridge
			)
		end
		local floor = s:floor("sweepFloor", base, flat, 6)
		local printTime = time - 0.05
		if floor and printTime > 0 then
			local printFade = envelope(printTime, 0.43, 0.03, 0.14)
			arc(
				s,
				"sweepPrint",
				floor,
				lerp(12, SWEEP_REACH - 0.5, ease(printTime, 0.12)),
				-SWEEP_SPREAD,
				SWEEP_SPREAD,
				16,
				0.42,
				AQUA,
				printFade * 0.75 * s.secondary,
				{ limit = limits, visibleAt = function(point, width)
					return s:floorVisible(point, width)
				end }
			)
		end
		-- Decay: a thin after-ridge separates outward from the body as it fades.
		local afterTime = time - 0.14
		if afterTime > 0 then
			arc(
				s,
				"sweepAfter",
				sheet * CFrame.new(0, 0.5, 0),
				lerp(SWEEP_RADIUS - 1, SWEEP_REACH + 0.6, ease(afterTime, 0.25)),
				-SWEEP_SPREAD * 0.92,
				SWEEP_SPREAD * 0.92,
				14,
				0.16,
				ICE,
				0.7 * envelope(afterTime, 0.34, 0.03, 0.08) * s.secondary,
				common
			)
		end
	end

end


local function muzzleRings(s, time, mount, slot)
	local full = s.quality == 3
	if slot == 3 then
		for index = 1, (if full then 2 else 1) do
			local frame = mount * CFrame.new(0, 0, 0.4 * (index - 1)) * CFrame.Angles(PI / 2, 0, 0)
			arc(
				s,
				"needleCollar" .. index,
				frame,
				lerp(0.45, 1.04, ease(time, 0.09)),
				-0.60,
				4.8,
				6,
				0.23,
				if index == 1 then ICE else BLUE,
				0.86 * envelope(time, 0.15, 0.014, 0.040),
				{ billboard = true }
			)
		end
		return
	end
	local templates = {
		{ 0, 1.08, 2.05, 0.73, 0.20, 12 },
		{ 0.7, 0.89, 1.81, 0.27, 0.22, -12 },
		{ 1.4, 0.69, 1.56, 0.13, 0.24, 19 },
	}
	for index = 1, (if full then 3 elseif s.quality == 2 then 2 else 1) do
		local row = templates[index]
		local phase = time - (index - 1) * 0.074
		local opacity = envelope(phase, row[5], 0.016, 0.10)
			* (if index == 1 then 1 else math.max(0.74, 0.96 * s.secondary))
		local height = 0.28
		local front = mount
			* CFrame.new(0, height, row[1] - 0.10)
			* CFrame.Angles(PI / 2 + RAD(row[6]), 0, RAD(10 * index))
		local radius = lerp(row[2], row[3], ease(phase, 0.13))
		local gap = -2.40 + index * 0.15
		local limit = if opacity > 0.02
				and s.hit
				and s.hit.outcome == "wall"
			then s:clip("muzzleLimit" .. index, front, row[3] + 0.4, 0, TAU, 16, 0)
			else nil
		strokeBand(
			s,
			"muzzleBand" .. index,
			front,
			radius,
			gap,
			gap + 4.65,
			if full then 17 else 12,
			row[4],
			opacity,
			if index == 1 then AQUA else BLUE,
			limit
		)
	end

end

-- F, Needle note. A thin, fast, precise lance that leaves the avatar's hand: tail pinned to the
-- live hand for 0.08 s, then released to chase the head so the streak shortens toward its tip.
-- The head follows the server's homing path (targetId in CastReleased). Sonar rings every 5 studs
-- (four at most) are the bat's signature. On a paired cast the bat fires a thinner twin lance from
-- Head.CastOrigin that merges with the main lance 35% of the way to the target. Narrower and
-- quieter than E. Everything is gone by I+0.25.
local NEEDLE_PIN, NEEDLE_CLOSE, NEEDLE_MIN = 0.14, 0.18, 4 -- tuned in Play: 0.08 pin read as a 1-height tick

-- A thin ring perpendicular to `direction`, drawn with the ribbon renderer. Used while the original
-- ring texture is not uploaded, so the F rings never disappear.
local function ribbonRing(s, key, point, direction, age, fromRadius, toRadius, life, width, color)
	if Templates.HasTexture("EchoRing") or age < 0 or age > life then
		return
	end
	local plane = frameAt(point, direction) * CFrame.Angles(PI / 2, 0, 0)
	arc(
		s,
		key,
		plane,
		lerp(fromRadius, toRadius, ease(age, life * 0.85)),
		0,
		TAU,
		10,
		width,
		color,
		0.9 * (1 - ramp(age - life * 0.35, life * 0.65)),
		{ billboard = true, brightness = 2.6 }
	)
end

local function lanceWidths(handle, scale)
	local model = handle:Model()
	for _, item in model:GetDescendants() do
		if item:IsA("Beam") then
			local base = item:GetAttribute("BaseWidth0")
			if not base then
				item:SetAttribute("BaseWidth0", item.Width0)
				item:SetAttribute("BaseWidth1", item.Width1)
			end
			item.Width0 = item:GetAttribute("BaseWidth0") * scale
			item.Width1 = item:GetAttribute("BaseWidth1") * scale
		end
	end
end

local function placeLance(handle, tail, head, direction, width, quality)
	local root = handle:Part("Root")
	if not root then
		return
	end
	local side = direction:Cross(UP)
	side = if side.Magnitude > 0.01 then side.Unit else Vector3.xAxis
	root.Tail.WorldPosition = tail
	root.Head.WorldPosition = head
	root.HairTail.WorldPosition = tail + side * 0.2 + direction * math.min(1, (head - tail).Magnitude * 0.3)
	root.HairHead.WorldPosition = head + side * 0.2 - direction * 0.15
	lanceWidths(handle, width)
	local visible = width > 0.02 and (head - tail).Magnitude > 0.1
	for _, item in root:GetChildren() do
		if item:IsA("Beam") then
			item.Enabled = visible and (item:GetAttribute("Tier") or 1) <= quality
		end
	end
end

-- F corridor (owner large-area rule): the note scores a lane `r.lane` studs wide and up to 32 long.
-- Stages: release (lane edges snap onto the floor) -> travel (a full-width front ridge bowed
-- forward, dark under-layer, ice lip, a raised after-ridge 3 studs up, ringlet rows across the
-- width every 5 studs) -> contact (NeedleImpact on every enemy crossed, via impact) -> decay (the
-- floor edges and last ringlets fade by I+0.35). The thin needle lance marks the centre line.
local function needleLane(s, time, clock)
	local r, hit = s.release, s.hit
	local gone = if hit then clock - hit.resolvedAt else -1
	if gone > 0.6 then
		return
	end
	local half = r.lane * 0.5
	local direction = Vector3.new(r.direction.X, 0, r.direction.Z)
	direction = if direction.Magnitude > 0.01 then direction.Unit else -Vector3.zAxis
	local right = direction:Cross(UP).Unit
	if s.laneWall == nil then
		local wall = workspace:Raycast(r.origin + UP * 1.5, direction * r.maxDistance, s.params)
		s.laneWall = if wall then wall.Distance else false
	end
	local stop = r.maxDistance
	if s.laneWall then
		stop = math.min(stop, s.laneWall)
	end
	if hit and hit.outcome == "wall" then
		stop = math.min(stop, Vector3.new(hit.point.X - r.origin.X, 0, hit.point.Z - r.origin.Z).Magnitude)
	end
	local front = math.min(r.speed * time, stop)
	local floorY = if r.groundOrigin then r.groundOrigin.Y else r.origin.Y - 3
	local base = Vector3.new(r.origin.X, floorY, r.origin.Z)
	local frontPoint = base + direction * front
	local decay = if gone >= 0 then 1 - ramp(gone, 0.55) else 1
	local quality = s.quality

	-- Travel: the full-width front, bowed forward, at mid height over its own floor shadow.
	local bow = 22
	local span = math.asin(math.min(0.99, half / bow))
	local frontFade = ramp(time, 0.03) * (if front >= stop - 0.05 then 1 - ramp(time - stop / r.speed, 0.12) else 1)
	if frontFade > 0.013 then
		local frame = frameAt(frontPoint - direction * bow + UP * 1.6, direction)
		arc(s, "laneFrontShade", frame * CFrame.new(0, -0.12, 0), bow, -span, span, 14, 1.7, DARK, 0.55 * frontFade, {
			billboard = true,
			emission = 0,
			depth = -0.1,
			brightness = 1,
		})
		arc(s, "laneFront", frame, bow, -span, span, 14, 1.15, AQUA, 0.95 * frontFade, { billboard = true })
		arc(s, "laneFrontLip", frame * CFrame.new(0, 0.05, 0), bow + 0.55, -span, span, 14, 0.38, ICE, frontFade, {
			billboard = true,
			brightness = 3.3,
			depth = 0.3,
		})
		-- Floor copy of the front: lies flat so the full lane width reads from above.
		local floorFrame = frameAt(base + direction * (front - bow) + UP * 0.1, direction)
		arc(s, "laneFrontFloor", floorFrame, bow, -span, span, 14, 1.8, AQUA, 0.6 * frontFade, {
			brightness = 2.2,
			visibleAt = function(point, width)
				return s:floorVisible(point, width)
			end,
		})
		if quality >= 2 then
			local ridge = frameAt(frontPoint - direction * (bow + 2.6) + UP * 3.1, direction)
			arc(s, "laneRidge", ridge, bow, -span * 0.85, span * 0.85, 10, 0.3, BLUE, 0.8 * frontFade * s.secondary, {
				billboard = true,
				brightness = 2.6,
			})
		end
	end

	-- Release and decay: the lane's edges on the floor, from the caster to the front.
	local edgeFade = ramp(time, 0.04) * decay
	if front > 2 and edgeFade > 0.013 then
		for sign = -1, 1, 2 do
			local start = base + right * sign * half + direction * 1.5 + UP * 0.08
			local finish = base + right * sign * half + direction * front + UP * 0.08
			G.Stroke(s, "laneEdgeShade" .. sign, start, finish, 0.55, 0.55, DARK, 0.4 * edgeFade, UP)
			G.Stroke(s, "laneEdge" .. sign, start, finish, 0.22, 0.3, AQUA, 0.75 * edgeFade, UP)
		end
	end

	-- Ringlets across the full width every 5 studs: they reveal the damaging sweep.
	local rows = math.min(4, math.floor(stop / 8))
	local lateral = if quality == 3 then { -0.66, 0.66 } else { 0 }
	for row = 1, rows do
		local distance = row * 8
		if front >= distance then
			for index, offset in lateral do
				local point = base + direction * distance + right * offset * half + UP * 1.6
				local key = "laneRing" .. row .. "_" .. index
				s:play(key, "SonarRing", CFrame.lookAlong(point, direction), {
					at = r.releaseAt + distance / r.speed,
					scale = 1.05,
				})
				ribbonRing(s, key .. "Ribbon", point, direction, time - distance / r.speed, 0.6, 1.9, 0.16, 0.07, AQUA)
			end
		end
	end
end

local function needle(s, time, clock)
	local r, hit = s.release, s.hit
	if r.lane then
		needleLane(s, time, clock)
	end
	local gone = if hit then clock - hit.resolvedAt else -1
	local quality = s.quality
	local hand = s:launchPoint()
	if gone > 0.25 then
		for _, key in { "needleLance", "needleTwin" } do
			if s.vfx[key] then
				s.vfx[key]:Stop()
			end
		end
		return
	end
	local headTravel = math.min(r.speed * time, r.maxDistance)
	local contactTravel = if hit then math.min(r.speed * math.max(0, hit.resolvedAt - r.releaseAt), r.maxDistance) else nil
	local head, heading = s:flightFromSocket(headTravel)
	if hit and gone >= 0 and hit.outcome ~= "air" then
		head, headTravel = hit.point, contactTravel
	end
	-- Muzzle: flipbook flash and two sonic rings at the hand on the release clock.
	s:play("needleMuzzle", "NeedleMuzzle", CFrame.lookAlong(hand, r.direction), { at = r.releaseAt })
	ribbonRing(s, "needleMuzzleRingA", hand, r.direction, time, 0.4, 1.3, 0.10, 0.07, ICE)
	if quality >= 2 then
		ribbonRing(s, "needleMuzzleRingB", hand + r.direction * 0.5, r.direction, time - 0.03, 0.4, 1.3, 0.10, 0.05, AQUA)
	end
	-- Lance length: pinned to the hand, then the tail chases the head and the gap closes.
	local tail
	if time < NEEDLE_PIN and not (hit and gone >= 0) then
		tail = s:socket(if s.accept.actor == "Bat" then "CastOrigin" else "Hand").Position
	else
		local pinned = r.speed * NEEDLE_PIN + 0.8
		local length = lerp(pinned, NEEDLE_MIN, ease(time - NEEDLE_PIN, NEEDLE_CLOSE))
		if hit and gone >= 0 then
			-- After contact the head stays and the tail keeps chasing until it meets it.
			length *= 1 - ease(gone, 0.18)
		end
		tail = s:flightFromSocket(math.max(0, headTravel - length))
		if hit and gone >= 0 and hit.outcome ~= "air" and (tail - head).Magnitude > length then
			tail = head - (head - tail).Unit * length
		end
	end
	local width = 1
	if hit and hit.outcome == "air" and gone >= 0 then
		width = 1 - ramp(gone, 0.08) -- no contact: head and lance thin out at range
	elseif hit and gone >= 0 then
		width = 1 - ramp(gone - 0.08, 0.16)
	end
	local lance = s:play("needleLance", "NeedleLance", CFrame.new(head), { at = r.releaseAt, manual = true })
	if lance and lance:Alive() then
		placeLance(lance, tail, head, heading, width, quality)
		local dart = lance:Part("Dart")
		if dart then
			local live = not (hit and gone >= 0) or (hit.outcome == "air" and gone < 0.08)
			dart.CFrame = CFrame.lookAlong(head, heading)
			dart.DartTrail.Enabled = live
			if not live then
				dart.Glow.DartGlow:Clear()
			end
		end
	end
	-- Sonar pulses every 5 studs the head passes, four at most.
	if quality >= 2 then
		local limit = math.min(4, math.floor((contactTravel or headTravel) / 5))
		for index = 1, limit do
			if headTravel >= index * 5 then
				local point, direction = s:flight(index * 5)
				s:play("sonar" .. index, "SonarRing", CFrame.lookAlong(point, direction), {
					at = r.releaseAt + index * 5 / r.speed,
				})
				ribbonRing(s, "sonarRibbon" .. index, point, direction, time - index * 5 / r.speed, 0.35, 1.1, 0.12, 0.05, AQUA)
			end
		end
	end

end

local function projectile(s, time, clock)
	local r, hit = s.release, s.hit
	local slot = r.slot
	if slot == 3 then
		return needle(s, time, clock)
	end
	local mount = frameAt(s:launchPoint(), r.direction)
	if time < 0.36 then
		muzzleRings(s, time, mount, slot)
	end
	local gone = if hit then clock - hit.resolvedAt else -1
	local fade = if gone >= 0 then 1 - ramp(gone, if slot == 3 then 0.21 else 0.12) else 1
	if fade < 0.02 then
		return
	end
	local travel = math.min(r.speed * time, r.maxDistance)
	local position, heading = s:flightFromSocket(travel)
	if gone >= 0 then
		position = hit.point
		travel = math.min(r.speed * math.max(0, hit.resolvedAt - r.releaseAt), r.maxDistance)
	end
	local wake = math.min(travel, r.speed * (if slot == 5 then 0.15 else 0.12))
	local flight = frameAt(position, heading)
	if gone < 0 then
		ball(
			s,
			"projectileHull",
			position - r.direction * 0.17,
			r.direction,
			0.91,
			0.88,
			if slot == 5 then 1.50 else 1.09,
			AQUA,
			0.94
		)
		ball(
			s,
			"projectileFront",
			position + r.direction * 0.13,
			r.direction,
			0.63,
			0.63,
			if slot == 5 then 1.05 else 0.77,
			ICE,
			0.98
		)
		local shells = if s.quality >= 2 then (if slot == 5 then 3 else 2) else 1
		if s.quality >= 2 then
			for index = 1, shells do
				local spin = time * RAD(if slot == 5 then 240 else 300) + index * TAU / shells
				local shell = flight * CFrame.Angles(0, 0, spin) * CFrame.Angles(RAD(35 + index * 19), 0, RAD(22))
				arc(
					s,
					"flightShell" .. index,
					shell,
					if slot == 5 then 0.85 else 0.50 + 0.20 * index,
					-2.05,
					1.52,
					5,
					if index == 1 then 0.24 else 0.17,
					if index % 2 == 1 then ICE else BLUE,
					0.92 * s.secondary,
					{ billboard = true }
				)
			end
		end
	end
	local rear = position - heading * wake
	G.Stroke(s, "projectileWakeShade", rear, position, 0, if slot == 5 then 0.78 else 0.70, DARK, 0.78 * fade)
	G.Stroke(s, "projectileWake", rear, position, 0, if slot == 5 then 0.56 else 0.43, AQUA, 0.79 * fade)
	if slot == 5 and s.quality >= 2 then
		G.Stroke(
			s,
			"chorusFilament",
			rear + flight.RightVector * 0.15,
			position - flight.UpVector * 0.30,
			0,
			0.25,
			ICE,
			0.70 * fade * s.secondary,
			nil,
			0.10
		)
	end
end

local function curvePoint(a, b, c, t)
	return a * (1 - t) ^ 2 + b * 2 * t * (1 - t) + c * t ^ 2
end

local function echoCurve(s, key, a, b, c, time, width, color, limit)
	if time <= 0 or time > 0.68 or limit <= 0.01 then
		return
	end
	local travel = 0.38
	local head = math.min(limit, ramp(time, travel))
	local q = curvePoint(a, b, c, head)
	local d2 = (b - a) * (1 - head) + (c - b) * head
	local function trace(suffix, tail, fromWidth, toWidth, shade, opacity, depth, brightness)
		if head <= tail or opacity < 0.013 then
			return
		end
		local p = curvePoint(a, b, c, tail)
		local d1 = (b - a) * (1 - tail) + (c - b) * tail
		local handle = (head - tail) * 2 / 3
		G.Ribbon(s, key .. suffix, p, q, d1, d2, UP, UP, handle * d1.Magnitude, handle * d2.Magnitude, {
			width = fromWidth,
			widthEnd = toWidth,
			color = shade,
			opacity = opacity,
			billboard = true,
			segments = if s.quality >= 2 then 16 else 10,
			depth = depth,
			brightness = brightness,
		})
	end
	local fade = envelope(time, 0.68, 0.035, limit * 0.34 + 0.13)
	local trail = ramp(time - 0.32, 0.52) * 0.54
	trace("outline", trail, width * 0.72, width * 1.40, DARK, fade * 0.88, -0.37, 0.95)
	trace("body", trail, width * 0.51, width * 1.05, color, fade * 0.97, 0.10, 2.15)
	trace("spine", trail, width * 0.25, width * 0.52, ICE, fade, 0.31, 2.85)
	if s.quality >= 2 and not s.reduced then
		trace("lead", math.max(trail, head - 0.48), width * 0.16, width * 0.77, ICE, fade * 0.87, 0.42, 3.25)
	end
	if time < limit * travel + 0.045 then
		ball(s, key .. "Head", q, d2, width * 1.18, width * 1.12, width * 1.82, ICE, fade * 0.93)
	end
end

local FAN_RADIUS = 18 -- R footprint: forward 180 degree semicircle (owner large-area target)
-- { partner (1 bat, 2 hand), landing bearing (deg), landing distance, delay after release (s),
--   crest height above the floor, ribbon width, colour }
local FAN_VOLLEYS = {
	{ 1, -40, 14, 0.04, 15.2, 1.08, AQUA },
	{ 2, 40, 14, 0.16, 16.2, 1.08, AQUA },
	{ 1, -40, 14, 0.42, 15.4, 0.5, BLUE },
	{ 2, 40, 14, 0.53, 16.4, 0.5, BLUE },
	{ 1, -70, 16.5, 0.70, 12, 0.8, ICE },
	{ 2, 15, 10, 0.80, 13, 0.8, AQUA },
	{ 1, -15, 16, 0.95, 14, 0.75, AQUA },
	{ 2, 70, 16, 1.05, 12.5, 0.75, ICE },
	{ 1, -55, 9, 1.20, 11, 0.65, BLUE },
	{ 2, 50, 11, 1.30, 11.5, 0.65, AQUA },
	{ 1, 0, 17, 1.45, 15, 0.9, ICE },
	{ 2, -30, 13, 1.55, 13, 0.6, BLUE },
	{ 1, 30, 13, 1.62, 13, 0.6, AQUA },
}

local function fan(s, time)
	local r = s.release
	local mount = frameAt(r.groundOrigin or r.origin, Vector3.new(r.direction.X, 0, r.direction.Z))
	local floor = s:floor("fanCenter", mount.Position, mount.LookVector, 11)
	local basis = floor or mount
	local queryFrame = CFrame.new(r.areaOrigin or r.origin) * mount.Rotation
	local terrainLimit = s:clip("fan", queryFrame, FAN_RADIUS, -PI / 2, PI / 2, 32, 0)
	local function limit(angle)
		return math.min(FAN_RADIUS, terrainLimit(angle))
	end
	local visibility = function(point, width)
		return s:floorVisible(point, width)
	end
	-- Keep the full width of the perimeter on the inside of the 18-stud footprint.
	local flightRadius = lerp(3, FAN_RADIUS - 0.9, ease(time, 0.18))
	if floor then
		local fade = envelope(time, 2.2, 0.025, 0.24) * (1 - 0.58 * ease(time - 0.12, 0.30))
		local trace = envelope(time, 2.5, 0.09, 1.1)
		for index = 1, 6 do
			local heading = -PI / 2 + RAD((index - 1) * 30 + 3.5)
			local style = { limit = limit, visibleAt = visibility }
			arc(
				s,
				"fanFloorShade" .. index,
				floor,
				flightRadius - 0.30,
				heading,
				heading + RAD(23),
				6,
				1.9,
				DARK,
				fade * 0.86,
				style
			)
			arc(
				s,
				"fanStroke" .. index,
				floor * CFrame.new(0, 0.025, 0),
				flightRadius,
				heading,
				heading + RAD(23),
				6,
				1.35,
				AQUA,
				fade * 0.94,
				style
			)
			style.brightness = if s.reduced then 2.05 else 2.70
			arc(
				s,
				"fanLeading" .. index,
				floor * CFrame.new(0, 0.075, 0),
				flightRadius + 0.40,
				heading + 0.013,
				heading + RAD(22.5),
				5,
				0.55,
				ICE,
				fade,
				style
			)
			style.brightness = nil
			arc(
				s,
				"fanEtch" .. index,
				floor,
				lerp(3, 13.7, ease(time, 0.27)),
				heading,
				heading + RAD(23),
				3,
				0.45,
				if index % 2 == 0 then BLUE else AQUA,
				trace * (if index % 2 == 0 then 0.79 else 0.88),
				style
			)
			if s.quality >= 2 then
				local angle = heading + RAD(11.5)
				local radial = floor:VectorToWorldSpace(Vector3.new(math.sin(angle), 0, -math.cos(angle)))
				local point = floor.Position + radial * flightRadius
				if limit(angle) >= flightRadius + 0.32 and visibility(point, 0.66) then
					G.Stroke(
						s,
						"fanTick" .. index,
						point - radial * 0.62 + UP * 0.10,
						point + radial * 0.30 + UP * 0.10,
						0.085,
						0.35,
						ICE,
						fade * 0.96,
						floor.UpVector
					)
				end
			end
		end
	else
		arc(
			s,
			"airFan",
			mount,
			flightRadius,
			-PI / 2,
			PI / 2,
			12,
			0.86,
			AQUA,
			0.90 * envelope(time, 0.56, 0.03, 0.22),
			{ limit = limit, billboard = true }
		)
	end
	-- Mid-depth stage: a raised broken pressure rim lifts off the print between the floor band and
	-- the high arcs, so the side view shows three separate heights.
	local liftTime = time - 0.08
	if liftTime > 0 and s.quality >= 2 then
		local lift = envelope(liftTime, 1.5, 0.04, 0.55)
		for index = 1, 5 do
			local heading = -PI / 2 + RAD((index - 1) * 36 + 6)
			arc(
				s,
				"fanRaised" .. index,
				basis * CFrame.new(0, lerp(0.6, 3.2, ease(liftTime, 0.3)), 0) * CFrame.Angles(RAD(-8), 0, 0),
				lerp(5, 12.5, ease(liftTime, 0.26)),
				heading,
				heading + RAD(26),
				4,
				0.5,
				if index % 2 == 0 then BLUE else ICE,
				lift * 0.85 * s.secondary,
				{ limit = limit, billboard = true, brightness = 2.6 }
			)
		end
	end
	-- Echo rain: the two original partner arcs and their returning echoes, then three rain volleys
	-- and a finale landing across the whole semicircle. Visual only: R resolves its one hit at
	-- release. Each landing leaves a ring, a flash, flecks and a lingering mark.
	local volleyCount = if s.quality >= 3 and not s.reduced then #FAN_VOLLEYS elseif s.quality >= 2 then 8 else 2
	for index = 1, volleyCount do
		local volley = FAN_VOLLEYS[index]
		local bearing, reach, delay, crestHeight, width, color =
			RAD(volley[2]), volley[3], volley[4], volley[5], volley[6], volley[7]
		local sign = if bearing < 0 then -1 else 1
		local distance = math.min(reach, limit(bearing) - 0.26)
		local phase = time - delay
		if distance > 1 and phase > -0.02 and phase < 1.2 then
			local terminal =
				basis:PointToWorldSpace(Vector3.new(math.sin(bearing) * distance, 0.09, -math.cos(bearing) * distance))
			local pad = s:floor("fanPad" .. index, terminal + UP * 0.38, mount.LookVector, 3)
			local point = if pad then pad.Position + UP * 0.18 else terminal
			local socket = if r.impactAt then r.strikeCenters[1] else s:launchPoint()
			local lift = UP * (if index > 2 then 0.18 else 0)
			local origin = socket + mount.RightVector * sign * 0.19
			local control = mount:PointToWorldSpace(Vector3.new(-sign * 5.2, 0, -lerp(4.5, 7.6, distance / FAN_RADIUS)))
			local height = basis.Position.Y + crestHeight
			local crest = Vector3.new(control.X, 2 * height - (origin.Y + point.Y) * 0.5, control.Z)
			local key = "v" .. index
			local path = s:pathLimit("fanPath" .. key, origin + lift, crest + lift, point + lift)
			local landingClear = pad and visibility(pad.Position, 1.32)
			if pad and not landingClear then
				path = math.min(path, 0.94)
			end
			echoCurve(
				s,
				"flyFan" .. key,
				origin + lift,
				crest + lift,
				point + lift,
				phase,
				width * (if index == 1 then 0.85 elseif index == 2 then 0.58 else 0.38) * (if s.reduced then 0.76 else 1),
				color,
				path
			)
			if path >= 0.995 and landingClear then
				local landing = phase - 0.38
				local fade = envelope(landing, 0.62, 0.015, 0.16)
				local radius = lerp(0.4, 1.9, ease(landing, 0.18))
				broken(s, "fanLandingShade" .. key, pad, radius, 3, sign * 1.24, 1.65, 0.6, DARK, fade * 0.85, 3, {
					visibleAt = visibility,
				})
				broken(s, "fanLanding" .. key, pad * CFrame.new(0, 0.06, 0), radius + 0.1, 3, sign * 1.24, 1.65, 0.34, ICE, fade, 3, {
					visibleAt = visibility,
				})
				ball(s, "fanLandingFlash" .. key, point + UP * 0.2, UP, 1.3, 1.3, 0.55, ICE, envelope(landing, 0.2, 0.012, 0.07))
				flecks(s, "fanDust" .. key, pad + UP * 0.20, landing, 5, 2, 0.3, 4, 8, 1.3, sign)
				if landing >= 0 and s.quality >= 2 then
					s:play("fanSpark" .. key, "SweepBat", CFrame.lookAlong(point + UP * 0.3, UP), {
						at = (r.impactAt or r.releaseAt) + delay + 0.38,
						scale = 1.4,
					})
				end
			end
		end
	end
end

local function contactTargets(s, time, direction, targets)
	local slot = s.accept.slot
	for index, target in targets do
		local point = target.hitPoint
		local orientation = frameAt(point, -direction) * CFrame.Angles(PI / 2 + RAD(25), 0, RAD(22))
		if slot ~= 1 and slot ~= 3 then
			local pinFade = envelope(time, 0.057, 0.008, 0.019)
			ball(s, "victimPin" .. index, point - direction * 0.06, direction, 0.24, 0.24, 0.18, ICE, pinFade * 0.97)
		end
		if time < 0.33 and target.damage and target.damage > 0 then
			local lift = 0.48 + ease(time, 0.29) * 1.32 + (index - 1) % 3 * 0.29
			local offset = orientation.RightVector * (if index % 2 == 0 then -0.70 else 0.70)
			local opacity = ramp(time, 0.02) * (1 - ramp(time - 0.17, 0.16))
			-- Pop from 0.7x to 1.15x to 1x in 0.08 s, then drift up. Crits are larger and gold-white.
			local pop = if time < 0.04
				then lerp(0.7, 1.15, time / 0.04)
				elseif time < 0.08 then lerp(1.15, 1, (time - 0.04) / 0.04)
				else 1
			G.DamageNumber(
				s,
				"damageNumber" .. target.enemyId,
				point - direction * 0.18 + UP * lift + offset,
				target.damage,
				target.crit,
				opacity,
				pop * (if target.crit then 1.35 else 1),
				target.enemyId
			)
		end
	end
end

local function needleContacts(s, targets, direction, time, at)
	for index, target in targets do
		if index > (if s.quality == 3 then 8 else 4) then
			break
		end
		local point = target.hitPoint
		s:play("needleImpact" .. target.enemyId, "NeedleImpact", CFrame.lookAlong(point, direction), { at = at })
		ribbonRing(s, "needleImpactRing" .. target.enemyId, point, direction, time, 0.4, 1.6, 0.16, 0.07, ICE)
	end
end

local function impact(s, time)
	local hit, slot = s.hit, s.hit.slot
	local direction = s.release and s.release.direction or hit.direction
	local normal = if hit.normal.Magnitude > 0.1 then hit.normal.Unit else -direction
	local contact = hit.point
	if not hit.hitsAlreadyShown then
		contactTargets(s, time, direction, hit.targets)
	end
	if slot == 1 or slot == 4 then
		return
	elseif slot == 3 then
		-- Enemy: contact flash, streak spray continuing along travel out the far side, one ring.
		-- Wall: two short reflected ticks and three sparks along the surface. Air: nothing here.
		if hit.outcome == "enemy" and not hit.hitsAlreadyShown then
			needleContacts(s, hit.targets, direction, time, hit.resolvedAt)
		elseif hit.outcome == "wall" then
			s:play("needleWall", "NeedleWall", CFrame.lookAlong(contact + normal * 0.05, normal), { at = hit.resolvedAt })
		end
		return
	end
	local wall = hit.outcome == "wall"
	local high = s.quality == 3
	local chorus = slot == 5
	local burstCenter = hit.blastCenter or contact
	local verticalPlane = frameAt(burstCenter, if wall then normal else -direction)
		* CFrame.Angles(if wall then -PI / 2 else PI / 2, 0, 0)
	if hit.outcome == "air" then
		arc(
			s,
			"dissolve",
			verticalPlane,
			lerp(0.42, 1.1, ease(time, 0.13)),
			0.52,
			5.87,
			7,
			0.075,
			BLUE,
			0.61 * envelope(time, 0.15, 0.018, 0.04),
			{ billboard = true }
		)
		flecks(s, "dissolveDust", verticalPlane, time, 3, 0, 0.15, 5, 5, 0.2)
		return
	end
	local surface = if wall
		then verticalPlane
		else s:floor("impactFloor", burstCenter, direction, if chorus then 19 else 15)
	if wall then
		surface += normal * 0.065
	end
	local surfaceLayer = surface or verticalPlane * CFrame.Angles(0, RAD(26), RAD(-18))
	local visibleAt = if surface and (not wall or normal.Y > 0.35)
		then function(point, width)
			return s:floorVisible(point, width)
		end
		else nil
	local originBasis = CFrame.new(burstCenter) * surfaceLayer.Rotation
	local largeRadius = if chorus then 19 else 15 -- owner large-area bursts: Q 19, E 15
	local limit = s:clip("burstRim", surfaceLayer, largeRadius, 0, TAU, 32, 0)
	local printDelay = if chorus then 0.12 else 0
	local printTime = time - printDelay
	local printRadius = if chorus then lerp(5, 18.4, ease(printTime, 0.26)) else lerp(1.5, 14.4, ease(printTime, 0.23))
	local printFade = if chorus then envelope(printTime, 0.95, 0.028, 0.36) else envelope(printTime, 0.8, 0.026, 0.3)
	local printCount = if chorus then 8 else 6
	local clip = { limit = limit, visibleAt = visibleAt, billboard = not surface or wall and normal.Y <= 0.35 }
	broken(
		s,
		"burstFloorShadow",
		surfaceLayer,
		printRadius - 0.25,
		printCount,
		if chorus then 0.11 else 0.42,
		TAU / printCount * 0.81,
		if chorus then 1.6 else 1.4,
		DARK,
		0.83 * printFade,
		if high then 4 else 2,
		clip
	)
	broken(
		s,
		"burstFloorBody",
		surfaceLayer * CFrame.new(0, 0.07, 0),
		printRadius,
		printCount,
		if chorus then 0.11 else 0.42,
		TAU / printCount * 0.81,
		if chorus then 1.0 else 0.85,
		AQUA,
		0.93 * printFade,
		if high then 4 else 2,
		clip
	)
	broken(
		s,
		"burstFloorEdge",
		surfaceLayer * CFrame.new(0, 0.13, 0),
		printRadius + 0.22,
		printCount,
		if chorus then 0.12 else 0.44,
		TAU / printCount * 0.74,
		if chorus then 0.29 else 0.21,
		ICE,
		0.94 * printFade,
		if high then 4 else 2,
		clip
	)
	if s.quality >= 2 then
		local ghost = envelope(time - 0.14, if chorus then 0.8 else 0.66, 0.047, 0.26) * s.secondary
		broken(
			s,
			"burstFloorEcho",
			surfaceLayer * CFrame.new(0, 0.11, 0),
			printRadius * 0.77,
			printCount,
			if chorus then 0.36 else 0.63,
			TAU / printCount * 0.57,
			if chorus then 0.40 else 0.30,
			BLUE,
			0.83 * ghost,
			if high then 4 else 2,
			clip
		)
	end
	local pinFade = envelope(time, if chorus then 0.15 else 0.12, 0.008, 0.033)
	local pin = contact + normal * (if wall then 0.32 else 0.16)
	local pinScale = if chorus then 1.30 else 1
	ball(s, "impactHalo", pin, direction, 2.75 * pinScale, 2.16 * pinScale, 1.35 * pinScale, AQUA, pinFade * 0.58)
	ball(s, "impactPin", pin, direction, 1.73 * pinScale, 1.63 * pinScale, 0.96 * pinScale, ICE, pinFade)
	if s.quality >= 2 and time < 0.21 then
		local flashFrame = verticalPlane + normal * 0.22
		local flashLimit = s:clip("flashSpokes", flashFrame, 6.6, 0, TAU, 16, 0)
		local count = if chorus then 9 else 7
		local tipFade = envelope(time, 0.20, 0.009, 0.064)
		for index = 1, count do
			local angle = index * TAU / count + 0.28
			local unit = flashFrame:VectorToWorldSpace(Vector3.new(math.sin(angle), 0, -math.cos(angle)))
			local reach = math.min(flashLimit(angle), lerp(0.8, if chorus then 6.2 else 4.8, ease(time, 0.11)))
			if reach > 0.48 then
				local first = pin + unit * 0.30
				local last = pin + unit * reach
				G.Stroke(s, "flashSpokeBody" .. index, first, last, 0.26, 0.035, BLUE, tipFade * 0.81)
				G.Stroke(s, "flashSpokeTip" .. index, first, last, 0.13, 0.015, ICE, tipFade * 0.98)
			end
		end
	end
	if s.canLight and time < 0.18 then
		local intensity = envelope(time, if chorus then 0.18 else 0.14, 0.018, 0.035)
		G.Light(s, pin, if chorus then 17 else 11, (if chorus then 2.8 else 2.1) * intensity)
	end
	if s.quality >= 2 then
		local count = if high then 3 else 2
		for index = 1, count do
			local start = if chorus then (index - 1) * 0.06 else 0.02 + (index - 1) * 0.029
			local phase = time - start
			local duration = if chorus then 0.46 + index * 0.05 else 0.4 + 0.03 * index
			local fade = envelope(phase, duration, 0.020, 0.11) * (if index == 1 then 1 else s.secondary)
			if fade < 0.013 then
				continue
			end
			local turn = if chorus then ({ 65, 30, 13 })[index] else ({ 82, 30, 31 })[index]
			local heading = if index == 2 then -58 else 16 + index * 16
			local shell = originBasis
				* CFrame.new(0, if wall then 0.40 * index else 0.32 * index, 0)
				* CFrame.Angles(0, RAD(heading), 0)
				* CFrame.Angles(RAD(turn), 0, RAD(4 * (index - 1)))
			local radius = if chorus
				then lerp(index * 1.3, ({ 5.2, 10.4, 13.4 })[index], ease(phase, 0.04 + index * 0.05))
				else lerp(1, if index == 1 then 4.4 else 6.6, ease(phase, 0.16 + index * 0.027))
			local shellLimit = s:clip("surfaceShell" .. index, shell, largeRadius, -1.56, 1.56, 12, 0)
			-- The open underside preserves the target silhouette between the crossing ridges.
			strokeBand(
				s,
				"impactShell" .. index,
				shell,
				radius,
				-1.52,
				1.51,
				if high then 12 else 7,
				if index == 1 then 1.7 else 1.25,
				fade * (if index == 1 then 0.99 else 0.91),
				if index == 2 then BLUE else AQUA,
				shellLimit
			)
		end
	end
	-- Elevated stage: a broken pressure ring lifts above the print and expands after the peak, so
	-- floor print, mid-height ring and the high shells read at three depths.
	if s.quality >= 2 then
		local ringTime = time - (if chorus then 0.10 else 0.06)
		local ringFade = envelope(ringTime, if chorus then 0.7 else 0.58, 0.03, 0.2) * s.secondary
		if ringFade > 0.013 then
			broken(
				s,
				"burstRaisedRing",
				originBasis * CFrame.new(0, lerp(0.8, if chorus then 4.2 else 3.2, ease(ringTime, 0.3)), 0),
				lerp(2, largeRadius * 0.72, ease(ringTime, 0.28)),
				if chorus then 7 else 5,
				0.3,
				TAU / (if chorus then 7 else 5) * 0.62,
				0.45,
				ICE,
				ringFade * 0.9,
				if high then 4 else 2,
				{ limit = limit, billboard = true, brightness = 2.8 }
			)
		end
	end
	local scatterPlane = (if wall and normal.Y < 0.35 then verticalPlane else surfaceLayer) + UP * 0.78
	flecks(
		s,
		"burstScatter",
		scatterPlane,
		time,
		if chorus then 18 else 14,
		if chorus then 6 else 4,
		if chorus then 0.46 else 0.40,
		4,
		if chorus then 19 else 15,
		1.45
	)
end

function Score.Render(s, now)
	local a, r, hit = s.accept, s.release, s.hit
	Resonance.Render(s, now)
	if a.slot == 2 then
		if hit and hit.outcome ~= "canceled" and now >= hit.resolvedAt then
			contactTargets(s, now - hit.resolvedAt, if r then r.direction else hit.direction, hit.targets)
		end
		return
	end
	local windup = now - a.acceptedAt
	if windup >= 0 and now < a.releaseAt + 0.05 then
		charge(s, windup)
	end
	if r and now >= (r.impactAt or r.releaseAt) then
		local afterRelease = now - (r.impactAt or r.releaseAt)
		if r.slot == 1 then
			sweep(s, afterRelease)
		elseif r.slot == 4 then
			fan(s, afterRelease)
		else
			projectile(s, afterRelease, now)
		end
	end
	if hit and hit.outcome ~= "canceled" and now >= hit.resolvedAt then
		impact(s, now - hit.resolvedAt)
	end
	if s.laneContacts then
		for _, pulse in s.laneContacts do
			local age = now - pulse.impactAt
			if age >= 0 and age < 0.35 then
				needleContacts(s, pulse.targets, r.direction, age, pulse.impactAt)
				contactTargets(s, age, r.direction, pulse.targets)
			end
		end
	end
end

return Score
