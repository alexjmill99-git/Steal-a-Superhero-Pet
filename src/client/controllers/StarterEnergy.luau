-- World-space ribbons and secondary emissions use the cast's own Niagara flipbook.
-- The single invisible carrier owns all attachments and expires with the accepted cast.
local Sheets = require(game.ReplicatedStorage.Shared.Pets.StarterSheets)
local Energy = {}
local up = Vector3.yAxis
local tau = math.pi * 2
local firstBeat = { 0 }
local amber = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 248, 197)),
	ColorSequenceKeypoint.new(0.32, Color3.fromRGB(255, 197, 59)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(240, 72, 22)),
})
local prism = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(240, 255, 255)),
	ColorSequenceKeypoint.new(0.32, Color3.fromRGB(87, 240, 255)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(137, 72, 255)),
})
local taper = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.06),
	NumberSequenceKeypoint.new(0.62, 0.22),
	NumberSequenceKeypoint.new(1, 1),
})

local function init(s, position)
	if s.energy then
		return s.energy
	end
	local anchor = Instance.new("Part")
	anchor.Name = "Energy"
	anchor.Anchored = true
	anchor.Transparency = 1
	anchor.CanCollide, anchor.CanTouch, anchor.CanQuery, anchor.CastShadow = false, false, false, false
	anchor.Size = Vector3.one * 0.05
	anchor.Position = position
	anchor.Parent = s.folder
	local e = { anchor = anchor, ribbons = {}, used = 0, markers = {}, spring = s.pet.Id == "S01" }
	s.energy = e
	return e
end

local function spray(s, point, axis, size, speed, life, count, spread)
	local e = init(s, point)
	local a = Instance.new("Attachment")
	a.CFrame = e.anchor.CFrame:ToObjectSpace(
		CFrame.lookAlong(point, axis, if math.abs(axis.Y) > 0.98 then Vector3.xAxis else up)
	)
	a.Parent = e.anchor
	local p = Instance.new("ParticleEmitter")
	p.Name = "Niagara_" .. s.move.id
	p.Texture = Sheets[s.move.id]
	p.Rate = 0
	p.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
	p.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	p.FlipbookStartRandom = false
	p.EmissionDirection = Enum.NormalId.Front
	p.SpreadAngle = Vector2.new(spread, spread)
	p.Speed = NumberRange.new(speed * 0.65, speed)
	p.Drag = 1.5
	p.Lifetime = NumberRange.new(life * 0.85, life)
	p.Rotation = NumberRange.new(-20, 20)
	p.RotSpeed = NumberRange.new(-68, 68)
	p.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size * 0.46),
		NumberSequenceKeypoint.new(0.24, size),
		NumberSequenceKeypoint.new(1, size * 0.72),
	})
	p.LightEmission = 0.62
	p.LightInfluence = 0
	p.LockedToPart = not s.release
	p.Parent = a
	p:Emit(if s.reduced then 1 else count)
end

local function ribbon(e, a, b, tangentA, tangentB, curveA, curveB, width, endWidth)
	if (a - b).Magnitude < 0.04 or width < 0.025 then
		return
	end
	e.used += 1
	local line = e.ribbons[e.used]
	if not line then
		line = Instance.new("Beam")
		line.Name = "EnergyRibbon"
		local source = Instance.new("Attachment")
		local tip = Instance.new("Attachment")
		source.Parent, tip.Parent = e.anchor, e.anchor
		line.Attachment0, line.Attachment1 = source, tip
		line.Color = if e.spring then amber else prism
		line.Transparency = taper
		line.FaceCamera = true
		line.Segments = 8
		line.LightEmission = 0.95
		line.LightInfluence = 0
		line.Parent = e.anchor
		e.ribbons[e.used] = line
	end
	local origin = e.anchor.Position
	line.Attachment0.Position = a - origin
	line.Attachment1.Position = b - origin
	line.Attachment0.Axis = tangentA
	line.Attachment1.Axis = tangentB
	line.CurveSize0, line.CurveSize1 = curveA, curveB
	line.Width0, line.Width1 = width, endWidth
	line.Enabled = true
end

function Energy.Gather(s, position)
	spray(s, position, up, if s.move.slot == 1 then 2.5 else 5, 3, 0.32, 3, 55)
end

function Energy.Contact(s, p)
	if p.outcome == "canceled" then
		return
	end
	local lane = s.move.lane ~= nil
	if lane and p.hitsAlreadyShown and p.outcome ~= "wall" then
		return
	end
	local spring = s.pet.Id == "S01"
	local slot = s.move.slot
	local axis = if p.outcome == "wall" then p.normal else up
	local at = p.point
	if p.targets and #p.targets > 0 and not s.move.beats then
		at = p.targets[1].hitPoint
	end
	local size = if slot == 1 then 3.4 elseif slot == 5 then 10 else 6
	spray(
		s,
		at + up * 0.35,
		axis,
		size,
		if spring then 14 else 7,
		if slot == 1 then 0.28 else 0.58,
		if slot == 5 then 8 else 5,
		if spring then 49 else 30
	)
end

local function travel(s, e, t)
	local m = s.move
	local reach = s.release.maxDistance
	local speed = s.release.speed
	local dist = math.clamp(t * speed, 0, reach)
	local back = m.returning and t * speed >= reach
	if back then
		dist = math.clamp(2 * reach - t * speed, 0, reach)
	end
	local dur = s.stoppedAge or reach / speed * (if m.returning then 2 else 1)
	local fade = 1 - math.clamp((t - dur) / 0.30, 0, 1)
	local roller = m.id == "PressureWave"
	local hinge = m.id == "FacetHinge"
	local width = m.lane * 0.5
	local forward = if m.returning then s.headDirection else s.direction
	local right = forward:Cross(up)
	local base = if m.returning then s.tetherTip else s.base + forward * dist
	local layers = if s.reduced then 3 else (if roller then 7 else 5)
	for i = 1, layers do
		local n = (i - 1) / (layers - 1) * 2 - 1
		local y = if roller
			then 1.5 + 3.5 * math.sqrt(1 - n * n)
			elseif hinge then 0.6 + 3.5 * (1 - math.abs(n))
			else 0
		local nose = base + right * (n * width * (if m.returning and not back then 0.18 else 0.94)) + up * y
		local length = math.min(
			if back then reach - dist else dist,
			(if roller then 12 elseif hinge then 8 else 6) + 3 * math.cos(i)
		)
		local detach = math.clamp((t - 0.035 - 0.075 * math.abs(n)) / 0.16, 0, 1)
		length *= detach
		local endPoint = nose - forward * length + up * ((if hinge then 2 else 0.6) * detach)
		local bend = math.sin(t * 12 + i) * 1.5
		ribbon(
			e,
			nose,
			endPoint,
			(-forward + up * (0.4 + bend * 0.12)).Unit,
			(-forward + right * (n * 0.2)).Unit,
			length * 0.66,
			length * 0.26,
			(if m.returning and not back then 0.21 else 0.86) * fade * detach * (1 - 0.46 * math.abs(n)),
			0.08
		)
	end
	local stamp = math.floor(t / 0.16)
	if e.markers.travel ~= stamp and t <= dur then
		e.markers.travel = stamp
		local side = if stamp % 2 == 0 then -1 else 1
		local x = width * side * (if m.returning and not back then 0.12 else 0.72)
		spray(
			s,
			base + right * x + up * (if roller then 1.8 elseif m.returning then 0 else 1),
			(-forward + up * 0.45).Unit,
			if roller then 6.2 else 4.2,
			9,
			0.42,
			3,
			23
		)
	end
end

local function strikes(s, e, age)
	local m = s.move
	for beat, at in m.beats or firstBeat do
		local t = age - at
		local duration = if m.slot == 1 then 0.30 elseif m.slot == 5 then 1.10 else 0.65
		if t < 0 or t >= duration then
			continue
		end
		local c = if m.beats and s.release.strikeCenters then s.release.strikeCenters[beat] - up * 1.4 else s.base
		local radius = if m.beatRadius then m.beatRadius[beat] else m.disc or m.distance
		local fan = m.sector and math.rad(m.sector) or tau
		local n = if s.reduced then 4 else (if m.slot == 5 then 10 else 7)
		local phase = math.clamp(t / duration, 0, 1)
		local soft = (1 - phase) ^ 0.65
		for i = 1, n do
			local a = fan * ((i - 0.5) / n - 0.5)
			local dir = s.direction * math.cos(a) + s.right * math.sin(a)
			local key = "energy" .. beat .. "_" .. i
			if not s.clearance[key] then
				local hit = workspace:Raycast(c + up * 1.2, dir * radius, s.ray)
				s.clearance[key] = if hit then math.max(0, hit.Distance - 0.2) else radius
			end
			local r = s.clearance[key]
			local u = 1 - (1 - phase) ^ 3
			local h = if m.slot == 1 then 2.4 elseif m.slot == 5 then 8 + beat * 2 else 5.5
			local rim = c + dir * r * (0.47 + 0.53 * u) + up * 0.45
			local start = rim
			local ending = c + dir * r * (0.16 + 0.32 * u) + up * (h * math.sin(math.pi * phase))
			local tangent = (-dir + up * 1.4).Unit
			if not e.spring then
				-- A planar diagonal reflection sweeps across cut glass. Keep the upper facet open.
				ending = c + dir * r * (0.2 + 0.4 * (1 - u)) + up * (h * (1 - phase) + 0.5)
				tangent = (ending - start).Unit
			end
			local peel = math.clamp((t - 0.028 - 0.055 * math.abs(math.sin(a))) / 0.12, 0, 1)
			ribbon(
				e,
				start,
				start:Lerp(ending, peel),
				tangent,
				-dir,
				if e.spring then h * 1.2 * soft else 0,
				if e.spring then h * 0.4 else 0,
				(if m.slot == 1 then 0.52 else 0.93) * soft * peel,
				0.10 * soft
			)
			if not e.markers[beat] and (i % 2 == 0 or s.reduced and i == 1) then
				spray(
					s,
					c + dir * (r * 0.72) + up * 0.42,
					(up + dir * 0.28).Unit,
					if m.slot == 5 then 7.2 else 4.6,
					if e.spring then 13 else 6,
					duration * 0.77,
					2,
					22
				)
			end
		end
		e.markers[beat] = true
	end
end

function Energy.Render(s, now)
	if not s.release then
		return
	end
	local e = init(s, s.base)
	e.used = 0
	local t = now - (s.release.impactAt or s.release.releaseAt)
	if s.flightPoint then
		local mark = s.flightBeat * 8 + math.floor(s.flightPhase * (if s.reduced then 2 else 4))
		if e.markers.flight ~= mark then
			e.markers.flight = mark
			spray(s, s.flightPoint, -s.flightDirection, if s.move.slot == 1 then 2.9 else 4.1, 5, 0.24, 2, 16)
		end
	end
	if s.move.lane then
		travel(s, e, math.max(0, t))
	elseif t >= 0 then
		strikes(s, e, t)
	end
	for i = e.used + 1, #e.ribbons do
		e.ribbons[i].Enabled = false
	end
end
return Energy
