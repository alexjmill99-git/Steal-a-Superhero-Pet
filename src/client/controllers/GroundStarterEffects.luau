-- Ground starters share their server's cast clock. The Niagara one-shot supplies the animated
-- discharge. World-space strokes show its real reach even with reduced effects enabled.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")
local Pets = require(script.Parent.PetController)
local BodyProfiles = require(game.ReplicatedStorage.Shared.Pets.StarterBodyProfile)
local AreaFlight = require(game.ReplicatedStorage.Shared.Pets.AreaFlight)
local Sheets = require(game.ReplicatedStorage.Shared.Pets.StarterSheets)

local Pangolin = require(script.Parent.PangolinEffects)
local Energy = require(script.Parent.StarterEnergy)
local CastDirector = require(script.Parent.CastDirector) -- migrated casts only (AbilityOverhaul gate)

local Sound = require(script.Parent.Parent.feedback.Sound)
local CastAudio = require(game.ReplicatedStorage.Shared.Pets.CastSoundPalettes)
CastAudio.Register(Sound)

local Effects = {}
local predictions, active = {}, {}
local indigo, ice = Color3.fromRGB(128, 120, 251), Color3.fromRGB(137, 250, 248)
local bevel = Color3.fromRGB(59, 57, 154)
local up = Vector3.yAxis

local function ease(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function part(parent, name)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanQuery, p.CanTouch, p.CanCollide, p.CastShadow = false, false, false, false
	p.Material = Enum.Material.Neon
	p.Parent = parent
	return p
end

local function burst(s, position, size, duration)
	local root = part(s.folder, "Niagara_" .. s.move.id)
	root.Transparency = 1
	root.Size = Vector3.one * 0.05
	root.Position = position
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = Sheets[s.move.id]
	emitter.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
	emitter.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	emitter.FlipbookStartRandom = false
	emitter.Lifetime = NumberRange.new(duration)
	emitter.Speed = NumberRange.new(0)
	emitter.LightEmission = 0.7
	emitter.LightInfluence = 0
	emitter.Size = NumberSequence.new(size)
	emitter.Rate = 0
	emitter.Parent = root
	emitter:Emit(1)
	Debris:AddItem(root, duration + 0.10)
end

local function pose(p)
	Pets.Pose(p.ownerId, p.action, p.acceptedAt, p.releaseAt, p.actor, p.aim, p.solo, p.targetId)
end

function Effects.Predict(p)
	predictions[p.sequence] = p
	pose(p)
	task.delay(2, function()
		if predictions[p.sequence] == p then
			predictions[p.sequence] = nil
		end
	end)
end

function Effects.CancelPrediction(sequence)
	local p = predictions[sequence]
	if p then
		Pets.CancelPose(p.ownerId, p.acceptedAt)
		predictions[sequence] = nil
	end
end

local function stroke(s, a, b, width, color, alpha)
	s.used += 1
	local p = s.lines[s.used]
	if not p then
		p = part(s.folder, "Front")
		s.lines[s.used] = p
	end
	local span = (b - a).Magnitude
	if span < 0.012 then
		p.Transparency = 1
		return
	end
	p.Size = Vector3.new(width, width, span + width * 0.25)
	p.CFrame = CFrame.lookAt((a + b) * 0.5, b)
	p.Color, p.Transparency = color, math.clamp(alpha, 0, 1)
end

local function radial(s, radius, halfAngle, sides, height, width, color, alpha)
	local center, forward, right = s.base, s.direction, s.right
	local last
	for i = 0, sides do
		local angle = -halfAngle + 2 * halfAngle * i / sides
		local dir = forward * math.cos(angle) + right * math.sin(angle)
		local limit = s.clearance[angle]
		if not limit then
			local range = s.move.disc or s.move.distance
			local hit = workspace:Raycast((s.release.areaOrigin or s.release.origin) + up, dir * range, s.ray)
			limit = if hit then hit.Distance else range
			s.clearance[angle] = limit
		end
		local point = center + dir * math.min(radius, limit) + up * height
		if last then
			stroke(s, last, point, width, color, alpha)
		end
		last = point
	end
end

local function pane(s, frame, size, color, transparency)
	s.used += 1
	local p = s.lines[s.used]
	if not p then
		p = part(s.folder, "Facet")
		s.lines[s.used] = p
	end
	p.Size, p.CFrame, p.Color = size, frame, color
	p.Transparency = math.clamp(transparency, 0, 1)
end

local function crystal(s, frame, size, color, fade)
	if fade >= 1 then
		return
	end
	s.crystalCount += 1
	local obj = s.crystals[s.crystalCount]
	if not obj then
		obj = Instance.new("WedgePart")
		obj.Name = "HardLightFacet"
		obj.Anchored = true
		obj.CanCollide, obj.CanTouch, obj.CanQuery, obj.CastShadow = false, false, false, false
		obj.Parent = s.folder
		s.crystals[s.crystalCount] = obj
	end
	obj.CFrame, obj.Size, obj.Color, obj.Transparency = frame, size, color, math.clamp(fade, 0, 1)
	obj.Material = if color == bevel then Enum.Material.SmoothPlastic else Enum.Material.Glass
end

local function lane(s, age)
	local m = s.move
	local w = m.lane / 2
	local reach = s.release.maxDistance
	local oneWay = reach / s.release.speed
	local t = math.clamp(age * s.release.speed, 0, reach)
	local side = s.right * w
	local center = s.base + s.direction * t
	local fade = math.clamp((age - oneWay) / 0.16, 0, 1)
	local lead, tint, lip = ice, indigo, 0.35
	local pivot = math.sin(math.pi * t / math.max(1, reach))
	local unfold = ease(age / 0.14)
	local crest = center + up * (0.7 + 2.5 * pivot)
	local left, right = center - side, center + side
	stroke(s, left, crest, lip, lead, 0.12 + fade)
	stroke(s, crest, right, lip, lead, 0.12 + fade)
	stroke(s, left, right, lip * 0.65, tint, 0.24 + fade)
	do
		local angle = ease(t / math.max(1, reach)) * math.pi / 2
		local hinge = CFrame.lookAlong(center + (s.launch - s.base) * (1 - unfold), s.direction)
			* CFrame.Angles(-angle, 0, 0)
		crystal(s, hinge * CFrame.new(0, 0.50, 1.8), Vector3.new(m.lane * 0.94, 1.35, 3.6), bevel, 0.19 + fade)
		pane(s, hinge * CFrame.new(0, 0, 1.8), Vector3.new(m.lane, 0.12, 3.6), ice, 0.69 + fade)
	end
	for _, sign in { -1, 1 } do
		local edge = side * sign
		stroke(s, s.base + edge, s.base + edge + s.direction * t, 0.08, tint, 0.62 + fade)
		if not s.reduced then
			local trail = -s.direction * math.min(t, 3.0)
			stroke(s, center + edge, center + edge + trail + up * 0.65, 0.19, lead, 0.35 + fade)
		end
	end
end

local function field(s, age)
	local m = s.move
	local beats = m.beats
	local since = age
	if beats then
		for _, at in beats do
			if age >= at then
				since = age - at
			end
		end
	end
	local visibleTime = if m.slot == 1 then 0.32 elseif m.slot == 5 then 0.91 else 0.56
	local t = math.clamp(since / visibleTime, 0, 1)
	local fade = math.clamp((t - 0.45) / 0.55, 0, 1)
	local radius = m.disc or m.distance
	local halfAngle = if m.sector then math.rad(m.sector / 2) else math.pi
	local sides = if m.slot == 4 then 4 elseif m.slot == 5 then 8 else 6
	local baseColor, edge = indigo, ice
	radial(s, radius, halfAngle, if m.disc then 24 else sides, 0.08, 0.13, baseColor, 0.45 + 0.55 * fade)
	local front = radius * (0.20 + 0.80 * (1 - (1 - t) ^ 2))
	radial(s, front, halfAngle, sides, 0.25, 0.35, edge, 0.04 + fade)
	if m.sector then
		for _, sign in { -1, 1 } do
			local dir = s.direction * math.cos(halfAngle) + s.right * (math.sin(halfAngle) * sign)
			stroke(s, s.base, s.base + dir * radius, 0.09, baseColor, 0.48 + fade)
		end
	end
	if m.id == "SplitBarrier" then
		local open = ease(since / 0.17)
		local offset = radius * ease(t)
		local half = math.sqrt(math.max(0, radius ^ 2 - offset ^ 2)) * (0.09 + 0.91 * open)
		for _, sign in { -1, 1 } do
			local mid = s.fieldStart:Lerp(s.base, open) + s.right * offset * sign
			crystal(
				s,
				CFrame.lookAlong(mid + up * (2.2 * (1 - t)), s.direction) * CFrame.Angles(0, 0, sign * 0.25),
				Vector3.new(0.8, math.max(0.1, 4.8 * (1 - t)), math.max(0.1, half * 1.8)),
				if sign == 1 then bevel else ice,
				(if sign == 1 then 0.21 else 0.35) + fade
			)
			pane(
				s,
				CFrame.lookAlong(mid + up * (1 - t), s.direction),
				Vector3.new(0.12, math.max(0.1, 2 * (1 - t)), math.max(0.1, 2 * half)),
				indigo,
				0.72 + fade
			)
			stroke(s, mid + s.direction * half, mid + up * (2.4 * (1 - t)), 0.29, ice, 0.1 + fade)
			stroke(s, mid + up * (2.4 * (1 - t)), mid - s.direction * half, 0.29, ice, 0.1 + fade)
		end
	else
		local rise = ease(since / (if m.slot == 1 then 0.065 else 0.16))
		local height = (if m.id == "VaultOfFacets" then 8.5 else 2.8) * (0.12 + 0.88 * rise) * (1 - t)
		local inner = if m.id == "BevelLock" then radius * (1 - t) else front * 0.55
		radial(s, inner, halfAngle, sides, height, 0.23, ice, 0.26 + fade)
		for i = 0, sides - 1, if s.reduced then 2 else 1 do
			local angle = -halfAngle + 2 * halfAngle * i / sides
			local dir = s.direction * math.cos(angle) + s.right * math.sin(angle)
			local extent = s.clearance[angle] or radius
			local tip = math.min(if m.sector then front else inner, extent)
			local mid = s.base + dir * math.max(0, tip - 1.3) + up * (height * 0.52)
			-- A central facet carries the hand motion out. Its smaller reflections follow.
			local open = ease((since - 0.04 * math.abs(math.sin(angle))) / (if m.slot == 1 then 0.08 else 0.17))
			local frame = CFrame.lookAlong(s.fieldStart:Lerp(mid, open), dir)
				* CFrame.Angles(if m.slot == 5 then -0.52 else -0.19, 0, 0)
			crystal(
				s,
				frame,
				Vector3.new(if m.slot == 1 then 2.2 else 4.2, math.max(0.3, height), if m.slot == 5 then 6 else 3)
					* (0.15 + 0.85 * open),
				if i == 0 or i == math.floor(sides / 2) then bevel elseif i % 2 == 0 then indigo else ice,
				0.24 + fade
			)
			stroke(
				s,
				s.base + dir * math.min(radius, extent),
				s.base + dir * tip + up * height,
				0.15,
				indigo,
				0.26 + fade
			)
		end
	end
end

local function close(id)
	local s = active[id]
	if s then
		if not s.audioResolved then
			CastAudio.Stop(s.castVoices)
		end
		s.folder:Destroy()
		active[id] = nil
	end
end

local function socketFor(s)
	local p = s.accept
	return Pets.GetSocket(p.ownerId, if p.actor == "Player" then "Hand" else "CastOrigin", s.pet.Id)
end

local function guard(s, socket)
	local owner = Players:GetPlayerByUserId(s.accept.ownerId)
	if not owner then
		return
	end
	local root = owner.Character and owner.Character:FindFirstChild("HumanoidRootPart")
	local frame = if s.accept.actor == "Player" then root and root.CFrame else owner:GetAttribute("PetFrame" .. s.pet.Id)
	if frame then
		if not socket then
			pane(s, frame * CFrame.new(0, 0, -2), Vector3.new(3.5, 2.7, 0.12), ice, 0.77)
		else
			local scale = if s.accept.actor == "Player" then 1 else BodyProfiles[s.pet.Id].Scale
			local center = socket.Position
			pane(s, CFrame.new(center) * frame.Rotation * CFrame.new(0, 0, -0.45 * scale),
				Vector3.new(2.5 * scale, 2 * scale, 0.12), ice, 0.77)
		end
	end
end

local function render()
	local now = workspace:GetServerTimeNow()
	for id, s in active do
		s.used, s.crystalCount = 0, 0
		if now > s.expires then
			close(id)
			continue
		end
		local attached = not s.release or s.move.returning or (s.move.guard and now < s.accept.acceptedAt + s.move.guard)
		local socket = if attached then socketFor(s) else nil
		if socket and not s.release then
			for _, voice in s.chargeVoices do
				voice.SetPosition(socket.Position)
			end
		end
		if not s.release and socket and s.energy then
			s.energy.anchor.Position = socket.Position
		end
		if s.move.guard and now < s.accept.acceptedAt + s.move.guard then
			guard(s, socket)
		end
		if s.release and s.release.impactAt then
			s.flightPoint, s.flightDirection, s.flightPhase, s.flightBeat =
				AreaFlight.Sample(s.release, s.move, s.launch, now)
		end
		if s.pet.Id == "S01" then
			Pangolin.Render(s, now, socket, burst)
		elseif s.release then
			local age = now - (s.release.impactAt or s.release.releaseAt)
			if s.move.lane then
				lane(s, math.max(0, age))
			elseif s.flightPoint then
				-- Carry the gathered facet out of the hand. Its split, lock or vault
				-- opens only once this leading piece reaches the planted point.
				local slot, u = s.move.slot, s.flightPhase
				local cf = CFrame.lookAlong(s.flightPoint, s.flightDirection,
					if math.abs(s.flightDirection.Y) > 0.98 then Vector3.xAxis else up)
				local spread = (if slot == 1 then 1.3 elseif slot == 5 then 3.1 else 2.1) * (0.5 + 0.5 * u)
				for _, sign in { -1, 1 } do
					local face = cf * CFrame.Angles(0, 0, sign * (if slot == 4 then u * 1.5 else 0.5))
						* CFrame.new(sign * spread * 0.35, 0, 0)
					crystal(s, face, Vector3.new(spread, spread * 0.74, 2 + spread), if sign == 1 then ice else bevel, 0.14)
				end
			elseif age >= 0 then
				field(s, age)
			end
		else
			local p = s.accept
			if socket then
				local t = math.clamp((now - p.acceptedAt) / math.max(0.01, p.releaseAt - p.acceptedAt), 0, 1)
				local size = 0.35 + 1.35 * ease(t)
				local aim = p.aim - socket.Position
				local mount = if aim.Magnitude > 0.01 then CFrame.lookAlong(socket.Position, aim.Unit) else socket
				crystal(s, mount * CFrame.Angles(0, 0, 0.72 * (1 - t)),
					Vector3.new(size, size * 0.65, size * 1.65), ice, 0.23)
			end
		end
		Energy.Render(s, now)
		for i = s.crystalCount + 1, #s.crystals do
			s.crystals[i].Transparency = 1
		end
		for i = s.used + 1, #s.lines do
			s.lines[i].Transparency = 1
		end
	end
end

local bound = false
function Effects.Event(kind, p, pet)
	-- Pet ability overhaul: events of a migrated cast go to the Cast Director only (no legacy draw).
	if CastDirector.IsMigrated(p) then
		CastDirector.Event(kind, p, { speciesId = pet.Id })
		return
	end
	if kind == "CastAccepted" then
		if p.replay or active[p.castId] then
			return
		end
		local prediction = predictions[p.sequence]
		if prediction and p.token == prediction.token then
			Pets.AdoptPose(p.ownerId, prediction.acceptedAt, p.acceptedAt, p.releaseAt, p.aim, p.targetId)
			predictions[p.sequence] = nil
		else
			pose(p)
		end
		local folder = Instance.new("Folder")
		folder.Name = p.action
		folder:SetAttribute("CastId", p.castId)
		folder:SetAttribute("Caster", p.actor)
		folder:SetAttribute("OwnerUserId", p.ownerId)
		folder.Parent = workspace
		local cam = workspace.CurrentCamera
		local reduced = Players.LocalPlayer:GetAttribute("ReducedEffects") == true
			or (cam and (cam.CFrame.Position - p.origin).Magnitude > 75)
		active[p.castId] = {
			pet = pet,
			move = pet.Moves[p.slot],
			accept = p,
			folder = folder,
			lines = {},
			chargeVoices = {}, castVoices = {}, audioBeats = {},
			crystals = {},
			clearance = {},
			expires = p.releaseAt + 2,
			reduced = reduced,
		}
		local socket = Pets.GetSocket(p.ownerId, if p.actor == "Player" then "Hand" else "CastOrigin", pet.Id)
		CastAudio.Phase(Sound, active[p.castId], "Riser", if socket then socket.Position else p.origin)
		Energy.Gather(active[p.castId], if socket then socket.Position else p.origin)
		if not bound then
			bound = true
			RunService:BindToRenderStep("GroundStarterCasts", Enum.RenderPriority.Character.Value + 3, render)
		end
		return
	end
	local s = active[p.castId]
	if not s then
		return
	end
	if kind == "CastReleased" then
		local excluded = { workspace:FindFirstChild("EnemyActors") }
		for _, player in Players:GetPlayers() do
			if player.Character then
				table.insert(excluded, player.Character)
			end
		end
		s.ray = RaycastParams.new()
		s.ray.FilterDescendantsInstances = excluded
		s.ray.RespectCanCollide = true
		s.release, s.base = p, (p.groundOrigin or p.origin) + up * 0.13
		s.direction, s.right = p.direction, p.direction:Cross(up).Unit
		local socket = socketFor(s)
		local source = part(s.folder, "Release")
		source.Transparency = 1
		source.Position = if socket then socket.Position else p.origin
		s.launch = source.Position
		s.fieldStart = if p.impactAt then p.strikeCenters[1] else s.launch
		if s.move.lane then
			s.expires = p.releaseAt + p.maxDistance / p.speed * (if s.move.returning then 2 else 1) + 1
		elseif p.impactAt then
			s.expires = p.impactAt + (if s.move.beats then s.move.beats[#s.move.beats] else 0) + 2
		end
		CastAudio.Stop(s.chargeVoices)
		CastAudio.Phase(Sound, s, "Crack", source.Position)
		CastAudio.Phase(Sound, s, "Sting", source.Position)
		burst(s, if socket then socket.Position else p.origin, if s.move.slot == 1 then 3.2 else 5.2, 0.24)
	elseif kind == "CastPulse" or kind == "CastResolved" then
		if p.outcome == "canceled" then
			close(p.castId)
			return
		end
		if s.move.returning and kind == "CastResolved" and p.normal.Magnitude > 0 then
			s.stoppedAt = p.point
			s.stoppedAge = p.resolvedAt - s.release.releaseAt
		end
		local beat = p.beat or 1
		if p.point and not s.audioBeats[beat] then
			s.audioBeats[beat] = true
			CastAudio.Phase(Sound, s, "Thump", p.point)
		end
		if kind == "CastResolved" and p.point then
			s.audioResolved = true
			CastAudio.Phase(Sound, s, "Tail", p.point)
		end
		Energy.Contact(s, p)
		if kind == "CastPulse" or not s.move.lane then
			burst(
				s,
				p.point + up * 0.7,
				if pet.Id == "S01" and s.move.beats then 9 + s.move.slot else (if s.move.slot == 1 then 4 else 7),
				0.35
			)
		elseif p.outcome == "wall" then
			burst(s, p.point, 3.6, 0.22)
		end
		for i, target in if p.hitsAlreadyShown then {} else p.targets do
			if i > (if s.reduced then 2 else 6) then
				break
			end
			burst(s, target.hitPoint, if target.crit then 4 else 2.8, 0.22)
		end
		if kind == "CastResolved" then
			s.expires = workspace:GetServerTimeNow()
				+ (
					if pet.Id == "S01"
						then Pangolin.Tail(s.move.slot)
						else (if s.move.slot == 5 then 1.1 elseif s.move.slot == 1 then 0.38 else 0.68)
				)
		end
	end
end

return Effects
