--!nonstrict
-- Tower room ambience kit. TowerAmbience/Floors holds one recipe per zone and
-- TowerAmbience.client owns the lifetime. Purely local decoration: no collision,
-- queries, tags or state that combat reads.
--
-- Sheets are the shipped Unreal Niagara bakes: ZoneLife 4x4, CosmeticArt 8x8 and
-- the pet species volumes. Positions are local to the room origin (+Z is the route).
--
-- Layers: "arena" is the air over the playable slab and clears for a fight or a live
-- warning. "wall" lives in the margin or high overhead. "sky" is beyond the windows.
local RunService = game:GetService("RunService")
local shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local art = require(shared:WaitForChild("CosmeticArt"))
local V, C, A = Vector3.new, CFrame.new, CFrame.Angles
local key, nkey = NumberSequence.new, NumberSequenceKeypoint.new
local range = NumberRange.new

local sheets = {
	-- name = { asset, grid, loop fps }
	Leaf = { 109061735057883, 4, 9 },
	Butterfly = { 110407071964252, 4, 24 },
	Seed = { 112631133503674, 4 },
	Gust = { 139667302738396, 4 },
	Ripple = { 76539475030060, 4 },
	Snow = { 96938868027265, 4, 6 },
	Heat = { 125038593277320, 4, 12 },
	Arc = { 138142497009734, 4 },
	Comet = { 139058514231799, 4 },
	Ribbon = { 114609067627686, 4, 5 },
	Feather = { 136327927404829, 4, 10 },
	Shade = { 130240564416614, 4, 3 },
	Flame = { 114616655779884, 4, 16 },
	FlameLick = { 118800870930481, 8 },
	VaporBillow = { 85525433131502, 8 },
	BlizzardSheet = { 128826012417521, 8 },
	MoonRays = { 116498383344532, 8 },
	FacetGlints = { 71078156669417, 8 },
}
for name, id in art.Fx do
	sheets[name] = { tonumber(id:match("%d+")), 8 }
end

local Kit = {}
Kit.__index = Kit
local random = Random.new()

local function hex(value)
	return if typeof(value) == "Color3" then value else Color3.fromHex(value)
end

local function ghost(name, size, cf)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = cf
	return p
end

function Kit.new(room, origin, boss, options)
	local self = setmetatable({}, Kit)
	self.room, self.o, self.boss = room, origin, boss
	self.r, self.h = if boss then 112 else 156, if boss then 94 else 80
	self.W, self.D = if boss then 60 else 92, if boss then 54 else 105 -- half the playable slab
	self.mobile, self.flashes = options.mobile, options.flashes
	self.slab = options.slab
	self.random = random
	self.folder = Instance.new("Folder")
	self.folder.Name = "Ambience"
	self.levels = { arena = 0, wall = 0, sky = 0 }
	self.goals = { arena = 1, wall = 1, sky = 1 }
	self.quality = 1
	self.streams, self.beams, self.movers, self.events, self.tweens, self.pending = {}, {}, {}, {}, {}, {}
	self.bulkParts, self.bulkFrames = {}, {}
	self.anchor = ghost("Anchor", V(0.1, 0.1, 0.1), origin)
	self.anchor.Transparency = 1
	self.anchor.Parent = self.folder
	self.byName, self.byModel = {}, {}
	for _, item in room:GetDescendants() do
		local list = if item:IsA("BasePart") then self.byName elseif item:IsA("Model") then self.byModel else nil
		if list then
			list[item.Name] = list[item.Name] or {}
			table.insert(list[item.Name], item)
		end
	end
	return self
end

-- ── Finding the room's own architecture ─────────────────────────────────────────────

function Kit:at(part)
	return self.o:PointToObjectSpace(part.Position)
end

function Kit:within(p)
	return math.abs(p.X) < self.r - 2 and math.abs(p.Z) < self.r - 2
end

-- side: nil = every match, true = inside the walls, false = beyond them.
function Kit:named(name, side)
	local found = {}
	for _, part in self.byName[name] or {} do
		if side == nil or self:within(self:at(part)) == side then
			table.insert(found, part)
		end
	end
	return found
end

function Kit:models(name, side)
	local found = {}
	for _, model in self.byModel[name] or {} do
		local cf, size = model:GetBoundingBox()
		local p = self.o:PointToObjectSpace(cf.Position)
		if side == nil or self:within(p) == side then
			table.insert(found, { model = model, at = p, size = size, pivot = self.o:ToObjectSpace(model:GetPivot()) })
		end
	end
	return found
end

-- Wall frames: origin at the wall foot, +Z into the room, -Z out of the window.
function Kit:side(s)
	return A(0, -s * math.pi / 2, 0) * C(0, 0, -self.r)
end

function Kit:front(s)
	return C(0, 0, s * self.r) * A(0, if s == 1 then math.pi else 0, 0)
end

-- Run once a separately scripted part of the room appears.
function Kit:late(name, fn)
	table.insert(self.pending, { name = name, fn = fn, left = 12 })
end

-- ── Particles ───────────────────────────────────────────────────────────────────────

-- w is the drawn width in studs, rate is particles per second. `every` swaps the
-- steady rate for a pulse of `count` on a random interval.
function Kit:air(name, sheet, at, span, drift, o)
	local row = assert(sheets[sheet], sheet)
	local frame = self.o * (if typeof(at) == "Vector3" then C(at) else at)
	local speed = drift.Magnitude
	local up = if speed > 1e-3 then frame:VectorToWorldSpace(drift).Unit
		elseif o.face then frame:VectorToWorldSpace(o.face).Unit
		else Vector3.yAxis
	local right = if math.abs(up:Dot(frame.RightVector)) > 0.9 then frame.LookVector else frame.RightVector
	local axes = CFrame.fromMatrix(Vector3.zero, (right - up * right:Dot(up)).Unit, up)
	local function extent(axis)
		return math.max(
			0.1,
			math.abs(axis:Dot(frame.RightVector)) * span.X
				+ math.abs(axis:Dot(frame.UpVector)) * span.Y
				+ math.abs(axis:Dot(frame.LookVector)) * span.Z
		)
	end
	local part = ghost(name, V(extent(axes.RightVector), extent(axes.UpVector), extent(axes.LookVector)), axes + frame.Position)
	part.Transparency = 1

	local e = Instance.new("ParticleEmitter")
	e.Name = sheet
	e.Enabled = false
	e.Texture = "rbxassetid://" .. row[1]
	e.FlipbookLayout = if row[2] == 4 then Enum.ParticleFlipbookLayout.Grid4x4 else Enum.ParticleFlipbookLayout.Grid8x8
	local fps = o.fps or row[3]
	if fps then
		e.FlipbookMode = Enum.ParticleFlipbookMode.Loop
		e.FlipbookFramerate = range(fps * 0.8, fps)
		e.FlipbookStartRandom = true
	else
		e.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	end
	-- The shared glow cell is mostly soft falloff, so it reads at about half its quad.
	local small = o.w < 3.5
	local half = o.w / 2 * (if sheet == "glow" and o.w < 3 then 2 else 1) * (if small then 1.35 else 1)
	-- Smoke cells are thin, so a recipe's alpha is lifted to read against lit walls.
	local alpha = 1 - math.min(1, (o.alpha or 1) * (if sheet == "smoke" then 1.6 else 1))
	e.Size = if o.grow
		then key({ nkey(0, half * 0.35), nkey(0.6, half * 0.85), nkey(1, half * 1.15) })
		else key({ nkey(0, half * 0.9, half * 0.2), nkey(1, half, half * 0.2) })
	e.Transparency = if o.blink
		then key({ nkey(0, 1), nkey(0.12, alpha), nkey(0.34, 0.82), nkey(0.5, alpha), nkey(0.72, 0.85), nkey(0.86, alpha), nkey(1, 1) })
		elseif o.flash then key({ nkey(0, alpha), nkey(0.55, alpha), nkey(1, 1) })
		else key({ nkey(0, 1), nkey(0.18, alpha), nkey(0.68, alpha), nkey(1, 1) })
	e.Color = if o.tint2 then ColorSequence.new(hex(o.tint), hex(o.tint2)) else ColorSequence.new(hex(o.tint or "FFFFFF"))
	e.LightEmission = o.glow or 0.2
	e.LightInfluence = 0
	e.Brightness = o.bright or (if (o.glow or 0) >= 0.6 then 1.8 else 1)
	e.Speed = if speed > 1e-3 then range(speed * 0.75, speed) else range(if o.flat then 0.02 else 0)
	e.Acceleration = o.fall or Vector3.zero
	e.Drag = o.drag or 0
	e.Lifetime = range(o.life * 0.8, o.life)
	e.Rotation = if o.turn then range(0, 360) else range(o.tilt or 0)
	e.RotSpeed = range(-(o.spin or 0), o.spin or 0)
	local spread = o.spread or 0
	e.SpreadAngle = Vector2.new(spread, spread)
	e.Orientation = if o.flat then Enum.ParticleOrientation.VelocityPerpendicular
		elseif o.streak then Enum.ParticleOrientation.VelocityParallel
		else Enum.ParticleOrientation.FacingCamera
	if o.streak then
		e.Rotation = range(0)
	end
	e.LockedToPart = o.locked == true
	e.ZOffset = o.z or 0
	e.Rate = 0
	e.Parent = part
	part.Parent = self.folder
	local stream = {
		e = e, part = part, layer = o.layer or "arena", rate = o.rate or 0, life = o.life, every = o.every,
		count = o.count or 1, reach = o.reach or (if o.layer == "sky" then 420 else 250), detail = o.detail,
		small = small, manual = o.manual, due = if o.every then random:NextNumber(0.4, o.every[2]) else 0, now = 0,
	}
	table.insert(self.streams, stream)
	return stream
end

-- One-off emission for events. Moves the source first when a local position is given.
function Kit:fire(stream, at, count)
	if self.levels[stream.layer] < 0.25 or self.quality < 0.5 then
		return
	end
	if at then
		local p = self.o:PointToWorldSpace(at)
		stream.part.CFrame = stream.part.CFrame.Rotation + p
	end
	stream.e:Emit(math.max(1, math.floor((count or stream.count) * self.quality + 0.5)))
end

-- ── Light ribbons ───────────────────────────────────────────────────────────────────

function Kit:mount(p, carrier)
	local a = Instance.new("Attachment")
	a.Position = p
	a.Parent = carrier or self.anchor
	return a
end

-- A soft strip between two local points. breathe varies its strength over time.
function Kit:ray(name, a, b, o)
	local beam = Instance.new("Beam")
	beam.Name = name
	beam.Attachment0 = self:mount(a, o.carrier)
	beam.Attachment1 = self:mount(b, o.carrier)
	beam.Texture = if o.solid then "" else art.Strip[o.strip or "glow"] -- strips fade along their length
	beam.TextureMode = if o.len then Enum.TextureMode.Wrap else Enum.TextureMode.Stretch
	beam.TextureLength = o.len or 1
	beam.TextureSpeed = o.speed or 0
	beam.Width0, beam.Width1 = o.w0 or 1, o.w1 or o.w0 or 1
	beam.Color = if o.tint2 then ColorSequence.new(hex(o.tint), hex(o.tint2)) else ColorSequence.new(hex(o.tint))
	beam.LightEmission = o.glow or 0.85
	beam.LightInfluence = 0
	beam.Brightness = o.bright or 1
	beam.FaceCamera = true
	beam.Segments = o.segments or 12 -- transparency is sampled per segment
	beam.CurveSize0, beam.CurveSize1 = o.curve0 or 0, o.curve1 or 0
	beam.Enabled = false
	beam.Parent = o.carrier or self.anchor
	local row = {
		beam = beam, layer = o.layer or "wall", alpha = math.min(0.95, (o.alpha or 0.3) * 1.35), breathe = o.breathe or 0,
		rhythm = o.rhythm or random:NextNumber(0.25, 0.55), phase = random:NextNumber(0, 6.28),
		tail = o.tail or 0.12, head = o.head or 0.35, gain = 1, shown = -1,
	}
	table.insert(self.beams, row)
	return row
end

-- A wheel of rays turning slowly behind a landmark.
function Kit:halo(name, at, inner, outer, count, o)
	local carrier = ghost(name, V(0.1, 0.1, 0.1), self.o * at)
	carrier.Transparency = 1
	carrier.Parent = self.folder
	o.carrier = carrier
	for i = 1, count do
		local d = V(math.cos(i / count * 2 * math.pi), math.sin(i / count * 2 * math.pi), 0)
		local reach = if i % 2 == 0 then outer else inner + (outer - inner) * 0.68
		o.rhythm = nil
		self:ray(name, d * inner, d * reach, o)
	end
	local turn = o.turn or 0.12
	self:move(function(t)
		self:place(carrier, at * A(0, 0, t * turn))
	end)
	return carrier
end

-- ── Moving bodies ───────────────────────────────────────────────────────────────────

function Kit:solid(name, size, tint, o)
	o = o or {}
	local p = if o.wedge then Instance.new("WedgePart") else Instance.new("Part")
	if o.shape then
		p.Shape = o.shape
	end
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Size = size
	p.Color = hex(tint)
	p.Material = if o.lit then Enum.Material.Neon elseif o.metal then Enum.Material.Metal else Enum.Material.SmoothPlastic
	p.Transparency = o.clear or 0
	p.CFrame = self.o * (o.at or C(0, -60, 0))
	p.Parent = self.folder
	return p
end

function Kit:move(fn)
	table.insert(self.movers, fn)
end

function Kit:place(part, cf)
	table.insert(self.bulkParts, part)
	table.insert(self.bulkFrames, self.o * cf)
end

-- Existing room parts that turn or slide together about a local pivot.
function Kit:rig(parts, pivot)
	local world = self.o * pivot
	local rest = {}
	for i, part in parts do
		rest[i] = world:ToObjectSpace(part.CFrame)
	end
	return function(cf)
		for i, part in parts do
			self:place(part, cf * rest[i])
		end
	end
end

-- A light that travels a polyline of local points, trailing a comet strip.
function Kit:runner(name, points, o)
	local carrier = ghost(name, V(0.2, 0.2, 0.2), self.o * C(points[1]))
	carrier.Transparency = 1
	carrier.Parent = self.folder
	local w = (o.w or 1.4) * 1.5
	local trail = Instance.new("Trail")
	trail.Attachment0 = self:mount(V(0, w / 2, 0), carrier)
	trail.Attachment1 = self:mount(V(0, -w / 2, 0), carrier)
	trail.Texture = art.Strip.glow
	trail.TextureMode = Enum.TextureMode.Stretch
	trail.Color = ColorSequence.new(hex(o.tint))
	trail.Transparency = key({ nkey(0, 0.1), nkey(1, 1) })
	trail.WidthScale = key({ nkey(0, 1), nkey(1, 0.15) })
	trail.LightEmission, trail.LightInfluence = 1, 0
	trail.Lifetime = o.tail or 0.6
	trail.FaceCamera = true
	trail.Enabled = false
	trail.Parent = carrier
	local head = self:air(name .. "Head", "glow", points[1], V(0.1, 0.1, 0.1), Vector3.zero, {
		w = w * 3.2, life = 0.3, rate = 14, tint = o.tint, glow = 1, layer = o.layer or "wall", locked = true, flash = true,
	})
	head.e.Parent = carrier
	head.part:Destroy()
	head.part = carrier
	head.e.Enabled = false
	local lengths = {}
	local function measure()
		for i = 2, #points do
			lengths[i] = math.max(0.1, (points[i] - points[i - 1]).Magnitude)
		end
	end
	measure()
	local row = { wait = o.first or random:NextNumber(0.5, 3), leg = nil }
	head.gate = function()
		return row.leg ~= nil
	end
	self:move(function(_, dt)
		if not row.leg then
			row.wait -= dt
			if row.wait > 0 or self.levels[o.layer or "wall"] < 0.2 or (o.ready and not o.ready()) then
				return
			end
			measure() -- ready() may have chosen a new line
			row.leg, row.along = 2, 0
			carrier.CFrame = self.o * C(points[1])
			trail:Clear()
			if o.arrive then
				o.arrive(1)
			end
			return
		end
		trail.Enabled = true
		row.along += dt * o.speed
		while row.along >= lengths[row.leg] do
			row.along -= lengths[row.leg]
			if o.arrive then
				o.arrive(row.leg)
			end
			row.leg += 1
			if row.leg > #points then
				if o.loop then
					row.leg = 2
				else
					row.leg, row.wait = nil, random:NextNumber(o.gap[1], o.gap[2])
					self:place(carrier, C(points[#points]))
					trail.Enabled = false
					return
				end
			end
		end
		local from, to = points[row.leg - 1], points[row.leg]
		self:place(carrier, C(from:Lerp(to, row.along / lengths[row.leg])))
	end)
	return row
end

-- Small winged silhouettes on a looping local path. path(t, index) returns a point.
function Kit:flock(name, count, path, o)
	local birds = {}
	local k = (o.size or 1) * 1.35
	for i = 1, count do
		birds[i] = {
			body = self:solid(name, V(0.55, 0.5, 2.1) * k, o.tint),
			tail = self:solid(name, V(0.9, 0.12, 0.9) * k, o.wing or o.tint),
			left = self:solid(name, V(2.3, 0.13, 1) * k, o.wing or o.tint),
			right = self:solid(name, V(2.3, 0.13, 1) * k, o.wing or o.tint),
			beat = random:NextNumber(0, 6), pace = random:NextNumber(0.85, 1.15),
		}
	end
	self:move(function(t)
		for i, bird in birds do
			local p, ahead = path(t, i), path(t + 0.2, i)
			local f = if (ahead - p).Magnitude > 1e-3 then CFrame.lookAt(p, ahead) else C(p)
			-- Flap in runs, then hold a shallow glide.
			local effort = math.clamp(math.sin(t * 0.7 * bird.pace + bird.beat) * 2 + 0.8, 0.06, 1)
			local lift = 0.16 + math.sin(t * (o.flap or 9) * bird.pace + bird.beat) * 0.85 * effort
			f *= C(0, -0.35 * k * math.sin(t * (o.flap or 9) * bird.pace + bird.beat) * effort, 0)
			self:place(bird.body, f)
			self:place(bird.tail, f * C(0, 0.05 * k, 1.3 * k))
			self:place(bird.left, f * C(-0.2 * k, 0.12 * k, -0.15 * k) * A(0, 0, -lift) * C(-1.15 * k, 0, 0))
			self:place(bird.right, f * C(0.2 * k, 0.12 * k, -0.15 * k) * A(0, 0, lift) * C(1.15 * k, 0, 0))
		end
	end)
end

-- Neon parts whose color follows level(index, t) between two tints, at 10 Hz.
function Kit:lamps(parts, cold, hot, level)
	local a, b = hex(cold), hex(hot)
	local last, clock = {}, 0
	self:move(function(t, dt)
		clock += dt
		if clock < 0.1 then
			return
		end
		clock = 0
		for i, part in parts do
			local v = math.floor(math.clamp(level(i, t), 0, 1) * 12 + 0.5) / 12
			if last[i] ~= v then
				last[i] = v
				part.Color = a:Lerp(b, v)
			end
		end
	end)
end

function Kit:tween(seconds, step, done)
	table.insert(self.tweens, { time = 0, seconds = seconds, step = step, done = done })
end

-- A signature moment. Never starts in a fight, under Reduced Effects or a live warning.
function Kit:event(first, min, max, fn)
	table.insert(self.events, { due = first, min = min, max = max, fn = fn })
end

-- ── Lifetime ────────────────────────────────────────────────────────────────────────

-- Bring every room to a similar number of live particles. Only fine motes scale: a room
-- full of fires gets fewer sparks, a sparse one gets fuller air.
function Kit:balance()
	local fine = self:peak(true)
	local bulk = self:peak() - fine
	local boost = math.clamp(((if self.boss then 360 else 460) - bulk) / math.max(1, fine), 0.7, 2.6)
	for _, s in self.streams do
		if s.small and not s.manual and not s.every then
			s.rate *= boost
		end
	end
end

function Kit:peak(fine)
	local total = 0
	for _, s in self.streams do
		total += if fine and not s.small then 0 elseif s.manual then 0 elseif s.every then s.count * s.life / s.every[1] else s.rate * s.life * 0.9
	end
	return math.floor(total)
end

function Kit:update(dt, eye)
	for name, goal in self.goals do
		local level = self.levels[name]
		self.levels[name] = if goal < level then math.max(goal, level - dt * 3) else math.min(goal, level + dt * 0.9)
	end
	for i = #self.pending, 1, -1 do
		local row = self.pending[i]
		local found = self.room:FindFirstChild(row.name)
		row.left -= dt
		if found or row.left <= 0 then
			table.remove(self.pending, i)
			if found then
				row.fn(found)
			end
		end
	end
	for _, s in self.streams do
		if s.manual then
			continue
		end
		local level = self.levels[s.layer] * self.quality
		local near = s.part.CFrame:PointToObjectSpace(eye):Abs() - s.part.Size / 2
		if near:Max(Vector3.zero).Magnitude > s.reach or (s.detail and self.quality < 0.5) or (s.gate and not s.gate()) then
			level = 0
		end
		if s.every then
			s.due -= dt * math.max(level, 0.05)
			if s.due <= 0 then
				s.due = random:NextNumber(s.every[1], s.every[2])
				if level > 0.2 then
					s.e:Emit(s.count)
				end
			end
		else
			local rate = s.rate * level
			if math.abs(rate - s.now) > s.rate * 0.02 or (rate == 0 and s.now ~= 0) then
				s.now = rate
				s.e.Rate = rate
				s.e.Enabled = rate > 0
			end
		end
	end
end

function Kit:glow(t)
	for _, row in self.beams do
		local level = self.levels[row.layer] * row.gain * (if self.quality < 0.5 then 0.6 else 1)
		if level > 0.02 and row.breathe > 0 then
			level *= 1 - row.breathe * (0.5 + 0.5 * math.sin(t * row.rhythm * 2 + row.phase))
		end
		level = math.floor(level * 48 + 0.5) / 48
		if level ~= row.shown then
			row.shown = level
			row.beam.Enabled = level > 0
			if level > 0 then
				local a = 1 - row.alpha * level
				row.beam.Transparency = key({ nkey(0, 1), nkey(row.tail, a), nkey(1 - row.head, a), nkey(1, 1) })
			end
		end
	end
end

function Kit:step(t, dt)
	for _, fn in self.movers do
		fn(t, dt)
	end
	for i = #self.tweens, 1, -1 do
		local row = self.tweens[i]
		row.time += dt
		local u = math.min(1, row.time / row.seconds)
		row.step(u, dt)
		if u == 1 then
			table.remove(self.tweens, i)
			if row.done then
				row.done()
			end
		end
	end
	if self.levels.wall > 0.7 and self.levels.arena > 0.5 then
		for _, row in self.events do
			row.due -= dt
			if row.due <= 0 then
				row.due = random:NextNumber(row.min, row.max)
				row.fn()
			end
		end
	end
	if #self.bulkParts > 0 then
		workspace:BulkMoveTo(self.bulkParts, self.bulkFrames, Enum.BulkMoveMode.FireCFrameChanged)
		table.clear(self.bulkParts)
		table.clear(self.bulkFrames)
	end
end

function Kit:stop()
	table.clear(self.movers)
	table.clear(self.events)
	table.clear(self.tweens)
	self.folder:Destroy()
end

assert(RunService:IsClient(), "Tower ambience is client decoration")
return Kit
