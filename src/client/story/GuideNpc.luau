--!nonstrict
-- Rook, the story guide: a standard Roblox R15 avatar (ReplicatedStorage.StoryRook, dressed by
-- tools/story_cinematics/rook_model.luau) played as a local actor with no collisions and no gameplay
-- state. His clips are authored in Blender, baked into GuideClips and written to the avatar's own
-- joints; his expressions use the head's FaceControls.
--
--   local rook = Guide.new({ parent = workspace, cframe = groundCFrame, onMark = fn })
--   rook:Play("Talk", { fade = 0.25, speed = 1 })     loops and one-shots; one-shots hold their last frame
--   rook:Overlay("Wave") / rook:Overlay(nil)          drives only the clip's masked joints
--   rook:LookAt(Vector3 | () -> Vector3 | nil)        head and a little chest, within a natural range
--   rook:Express("Smile" | "Open" | "Worried" | "Tired" | "Determined")
--   rook:Speak(true)                                  mouth moves while a line types out
--   rook:RunTo(points, { speed, skid, after })        yields; true on arrival, false if interrupted
--   rook:Turn(direction, seconds) / rook:Place(groundCFrame)
--   rook:Home(groundCFrame, { near })                 idles there and waves when the player passes
--   Guide.Portrait(viewportFrame)                     the same actor framed for a dialogue box
--
-- CFrames given to this module stand on the ground and face along LookVector.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Clips = require(script.Parent.GuideClips)

local Guide = {}
Guide.__index = Guide

local cf, angles, vec = CFrame.new, CFrame.Angles, Vector3.new
local IDENTITY = CFrame.identity
local HEIGHT = Clips.HEIGHT
local RUN_SPEED = 21 -- studs per second at the authored cadence
local SKID_TIME = 0.62 -- the Skid clip's Stop mark
local VIEW_RANGE = 170
local WAVE_TIME = 2.3

-- FaceControls weights; `both` names a Left/Right pair.
local FACES = {
	Smile = { both = { LipCornerPuller = 0.85, CheekRaiser = 0.2 }, JawDrop = 0 },
	Open = { both = { LipCornerPuller = 0.7, InnerBrowRaiser = 0.6, OuterBrowRaiser = 0.6 }, JawDrop = 0.5 },
	Worried = { both = { LipCornerDown = 0.9, InnerBrowRaiser = 1 }, JawDrop = 0 },
	Tired = { both = { EyeClosed = 0.35, InnerBrowRaiser = 0.7 }, JawDrop = 0.6 },
	Determined = { both = { LipCornerPuller = 0.4, BrowLowerer = 0.9 }, JawDrop = 0 },
}
local MUSCLES =
	{ "LipCornerPuller", "LipCornerDown", "CheekRaiser", "InnerBrowRaiser", "OuterBrowRaiser", "BrowLowerer" }

-- ── Clip data ─────────────────────────────────────────────────────────────────────────────────

local JOINTS = Clips.JOINTS
local INDEX = {}
for i, joint in JOINTS do
	INDEX[joint.name] = i
end
local ROOT, WAIST, NECK = INDEX.Root, INDEX.Waist, INDEX.Neck

local digits = {}
do
	local n = 0
	for code = 32, 127 do
		if code ~= 34 and code ~= 92 and n < 94 then
			digits[code] = n
			n += 1
		end
	end
end

local decoded = {}
local function clipOf(name)
	local clip = decoded[name]
	if clip then
		return clip
	end
	local source = Clips.CLIPS[name]
	assert(source, "Rook has no clip called " .. tostring(name))
	local data, at, span = source.data, 1, 94 * 94 - 1
	local function read(limit)
		local high, low = string.byte(data, at, at + 1)
		at += 2
		return ((digits[high] * 94 + digits[low]) / span * 2 - 1) * limit
	end
	local frames = table.create(source.frames + 1)
	for _ = 0, source.frames do
		local frame = table.create(#JOINTS)
		for i = 1, #JOINTS do
			local px, py, pz = 0, 0, 0
			if i == ROOT then
				px, py, pz = read(Clips.MOVE), read(Clips.MOVE), read(Clips.MOVE)
			end
			local x, y, z = read(1), read(1), read(1)
			frame[i] = cf(px, py, pz, x, y, z, math.sqrt(math.max(0, 1 - x * x - y * y - z * z)))
		end
		table.insert(frames, frame)
	end
	local mask
	if source.mask then
		mask = {}
		for _, joint in source.mask do
			table.insert(mask, INDEX[joint])
		end
	end
	clip = {
		name = name,
		length = source.length,
		loop = source.loop,
		marks = source.marks,
		mask = mask,
		frames = frames,
		rate = source.frames / source.length,
	}
	decoded[name] = clip
	return clip
end

-- ── Model ─────────────────────────────────────────────────────────────────────────────────────

local function buildModel()
	local template = ReplicatedStorage:FindFirstChild("StoryRook")
	assert(template, "ReplicatedStorage.StoryRook is missing")
	local model = template:Clone()
	model.Name = "Rook"
	-- Motor6D and the newer AnimationConstraint avatars both take a Transform.
	local joints = table.create(#JOINTS)
	for _, item in model:GetDescendants() do
		if item:IsA("Motor6D") or item:IsA("AnimationConstraint") then
			local index = INDEX[item.Name]
			if index then
				joints[index] = item
			end
		end
	end
	for i, joint in JOINTS do
		assert(joints[i], "Rook's avatar has no " .. joint.name .. " joint")
	end
	model.PrimaryPart.Anchored = true
	return model, joints, model:FindFirstChildWhichIsA("FaceControls", true)
end

-- ── Actor ─────────────────────────────────────────────────────────────────────────────────────

local live = {}
local connection

local function stepAll(dt)
	for actor in live do
		local ok, problem = pcall(actor._step, actor, math.min(dt, 0.1))
		if not ok then
			-- One bad frame must not stop every later one, or spam the log.
			if not actor.faulted then
				actor.faulted = true
				warn("[Rook] " .. tostring(problem))
			end
		end
	end
	if not next(live) and connection then
		connection:Disconnect()
		connection = nil
	end
end

function Guide.new(options)
	options = options or {}
	local viewport = options.viewport == true
	local self = setmetatable({}, Guide)
	self.viewport = viewport
	self.model, self.joints, self.face = buildModel()
	self.root = self.model.PrimaryPart
	self.onMark = options.onMark
	self.frame = (options.cframe or cf()) * cf(0, HEIGHT, 0)
	self.layers = {}
	self.pose = table.create(#JOINTS, IDENTITY)
	self.overlayWeight = 0
	self.gazeYaw, self.gazePitch, self.gazeWeight = 0, 0, 0
	self.speed = 0
	self.blinkAt = 1.4
	self.clock = 0
	self.express = FACES.Smile
	self.muscles = {}
	for _, name in MUSCLES do
		self.muscles[name] = FACES.Smile.both[name] or 0
	end
	self.jaw, self.lids, self.speech = 0, 0, 0
	self:Play("Idle", { fade = 0 })
	self:_step(0)
	self.model.Parent = options.parent or workspace
	for _, item in self.model:GetDescendants() do
		-- Parenting a Humanoid's avatar switches its body collisions back on.
		if item:IsA("BasePart") then
			item.CanCollide = false
		end
	end
	live[self] = true
	if not connection then
		connection = RunService.PreSimulation:Connect(stepAll)
	end
	return self
end

function Guide:Destroy()
	if self.destroyed then
		return
	end
	self.destroyed = true
	live[self] = nil
	self:_settle(false)
	self.model:Destroy()
end

function Guide:Play(name, options)
	options = options or {}
	local clip = clipOf(name)
	local top = self.layers[#self.layers]
	if top and top.clip == clip and clip.loop and not options.restart then
		top.speed = options.speed or 1
		return
	end
	table.insert(self.layers, {
		clip = clip,
		time = options.at or 0,
		speed = options.speed or 1,
		weight = if #self.layers == 0 then 1 else 0,
		fade = options.fade or 0.22,
		after = options.after,
	})
end

function Guide:Playing()
	return self.layers[#self.layers].clip.name
end

function Guide:Overlay(name)
	self.overlay = if name then { clip = clipOf(name), time = 0, speed = 1 } else nil
	self.overlayLast = self.overlay or self.overlayLast
end

function Guide:LookAt(target)
	self.look = target
end

function Guide:Express(name)
	self.express = FACES[name] or FACES.Smile
end

function Guide:Speak(on)
	self.speaking = on == true
end

function Guide:HeadPosition()
	return (self.frame * cf(0, 1.6, 0)).Position
end

function Guide:GroundCFrame()
	return self.frame * cf(0, -HEIGHT, 0)
end

function Guide:Place(ground)
	self:_settle(false)
	self.turn = nil
	self.frame = ground * cf(0, HEIGHT, 0)
end

local function flat(direction)
	local d = vec(direction.X, 0, direction.Z)
	return if d.Magnitude > 1e-3 then d.Unit else nil
end

function Guide:Turn(direction, seconds)
	local d = flat(direction)
	if d then
		self.turn = {
			from = self.frame.Rotation,
			to = CFrame.lookAt(Vector3.zero, d),
			time = 0,
			length = math.max(seconds or 0.35, 0.01),
		}
	end
end

-- Wakes whatever is waiting on the current run.
function Guide:_settle(arrived)
	local move = self.move
	self.move = nil
	self.speed = 0
	if move and coroutine.status(move.thread) == "suspended" then
		task.spawn(move.thread, arrived)
	end
end

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude
groundParams.RespectCanCollide = true

local function groundAt(position)
	local ignore = {}
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	groundParams.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(position + vec(0, 5, 0), vec(0, -14, 0), groundParams)
	return if hit then hit.Position.Y else nil
end

function Guide:RunTo(points, options)
	options = options or {}
	self:_settle(false)
	local start = self.frame.Position
	local path, lengths, total = { start }, {}, 0
	for _, p in points do
		local previous = path[#path]
		local length = vec(p.X - previous.X, 0, p.Z - previous.Z).Magnitude
		if length > 0.05 then
			table.insert(path, p)
			table.insert(lengths, length)
			total += length
		end
	end
	if total == 0 then
		return true
	end
	local speed = options.speed or RUN_SPEED
	self.turn = nil
	self.speed = speed
	self.move = {
		path = path,
		lengths = lengths,
		total = total,
		done = 0,
		speed = speed,
		skid = options.skid == true and total > speed * SKID_TIME,
		after = options.after or "Idle",
		thread = coroutine.running(),
	}
	self:Play("Run", { speed = speed / RUN_SPEED, fade = 0.16 })
	return coroutine.yield()
end

local function along(move, distance)
	distance = math.clamp(distance, 0, move.total)
	for i, length in move.lengths do
		if distance <= length or i == #move.lengths then
			return move.path[i]:Lerp(move.path[i + 1], math.min(distance / length, 1))
		end
		distance -= length
	end
end

function Guide:_travel(dt)
	local move = self.move
	if not move then
		local turn = self.turn
		if turn then
			turn.time += dt
			local u = math.min(turn.time / turn.length, 1)
			self.frame = cf(self.frame.Position) * turn.from:Lerp(turn.to, u * u * (3 - 2 * u))
			if u >= 1 then
				self.turn = nil
			end
		end
		return
	end
	local brake = move.speed * SKID_TIME / 2
	if move.skid and not move.braking and move.total - move.done <= brake then
		move.braking = 0
		self:Play("Skid", { fade = 0.07, after = move.after })
	end
	if move.braking then
		move.braking += dt
		self.speed = move.speed * math.max(0, 1 - move.braking / SKID_TIME)
	end
	move.done += self.speed * dt
	local here, ahead = along(move, move.done), along(move, move.done + 2.5)
	local y = groundAt(vec(here.X, self.frame.Position.Y - HEIGHT, here.Z)) or here.Y
	-- Steps and slopes are followed within a couple of frames, never snapped through.
	local current = self.frame.Position.Y - HEIGHT
	y = current + (y - current) * (1 - math.exp(-18 * dt))
	local direction = flat(ahead - here)
	local rotation = self.frame.Rotation
	if direction and not move.braking then
		rotation = rotation:Lerp(CFrame.lookAt(Vector3.zero, direction), 1 - math.exp(-11 * dt))
	end
	self.frame = cf(here.X, y + HEIGHT, here.Z) * rotation
	if move.done >= move.total - 0.01 or (move.braking and move.braking >= SKID_TIME) then
		if not move.braking then
			self:Play(move.after, { fade = 0.2 })
		end
		self:_settle(true)
	end
end

function Guide:Home(ground, options)
	self.home = { near = (options and options.near) or 20, waving = 0, inside = false }
	self:Place(ground)
	self:Play("Idle", { fade = 0.25 })
end

function Guide:_atHome(dt)
	local home = self.home
	if not home or self.move then
		return
	end
	local character = Players.LocalPlayer and Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local offset = root and self.frame:PointToObjectSpace(root.Position)
	local distance = offset and offset.Magnitude or math.huge
	-- Leaving needs a few studs more than arriving, so the edge cannot make him flap.
	local inside = distance < (if home.inside then home.near + 6 else home.near)
	if inside and not home.inside then
		home.waving = WAVE_TIME
		self:Overlay("Wave")
		self:Express("Open")
	end
	home.inside = inside
	self.look = if inside then root.Position + vec(0, 1.5, 0) else nil
	if home.waving > 0 then
		home.waving -= dt
		if home.waving <= 0 then
			self:Overlay(nil)
			self:Express("Smile")
		end
	end
end

local function sample(layer, joint)
	local clip = layer.clip
	local at = math.clamp(layer.time, 0, clip.length) * clip.rate
	local i = math.min(math.floor(at), #clip.frames - 2)
	return clip.frames[i + 1][joint]:Lerp(clip.frames[i + 2][joint], at - i)
end

function Guide:_advance(layer, dt)
	local clip, before = layer.clip, layer.time
	local after = before + dt * layer.speed
	if self.onMark and dt > 0 then
		for name, at in clip.marks do
			if (before <= at and at < after) or (clip.loop and at + clip.length < after) then
				task.spawn(self.onMark, name, clip.name, self)
			end
		end
	end
	layer.time = if clip.loop then after % clip.length else math.min(after, clip.length)
end

function Guide:_step(dt)
	if self.destroyed then
		return
	end
	self.clock += dt
	self:_atHome(dt)
	self:_travel(dt)

	-- Clips: newest on top; anything fully covered is dropped.
	local layers = self.layers
	for i, layer in layers do
		self:_advance(layer, dt)
		if i > 1 then
			layer.weight = if layer.fade <= 0 then 1 else math.min(1, layer.weight + dt / layer.fade)
		end
	end
	local top = layers[#layers]
	if top.after and top.time >= top.clip.length then
		local after = top.after
		top.after = nil
		self:Play(after, { fade = 0.3 })
		top = layers[#layers]
	end
	while #layers > 1 and layers[2].weight >= 1 do
		table.remove(layers, 1)
	end
	layers[1].weight = 1

	if not self.viewport and dt > 0 then
		local camera = workspace.CurrentCamera
		if camera and (camera.CFrame.Position - self.frame.Position).Magnitude > VIEW_RANGE then
			self.root.CFrame = self.frame
			return
		end
	end

	local pose = self.pose
	for j = 1, #JOINTS do
		local value = sample(layers[1], j)
		for i = 2, #layers do
			local w = layers[i].weight
			value = value:Lerp(sample(layers[i], j), w * w * (3 - 2 * w))
		end
		pose[j] = value
	end

	self.overlayWeight = math.clamp(self.overlayWeight + (if self.overlay then dt else -dt) / 0.24, 0, 1)
	local over = self.overlay or self.overlayLast
	if over and self.overlayWeight > 0 then
		self:_advance(over, dt)
		local w = self.overlayWeight * self.overlayWeight * (3 - 2 * self.overlayWeight)
		for _, j in over.clip.mask or {} do
			pose[j] = pose[j]:Lerp(sample(over, j), w)
		end
	end

	self:_gaze(dt)
	self:_emote(dt)
	self:_apply()
end

function Guide:_gaze(dt)
	local target = self.look
	if type(target) == "function" then
		target = target()
	end
	local pose = self.pose
	local yaw, pitch, weight = 0, 0, 0
	if target then
		local waist, neck, root = JOINTS[WAIST], JOINTS[NECK], JOINTS[ROOT]
		local lower = self.frame * cf(root.c0) * pose[ROOT] * cf(-root.c1)
		local chest = lower * cf(waist.c0) * pose[WAIST] * cf(-waist.c1)
		local d = (chest * cf(neck.c0 + vec(0, 0.6, 0))):PointToObjectSpace(target)
		if d.Magnitude > 0.5 then
			yaw = math.atan2(-d.X, -d.Z)
			pitch = math.atan2(d.Y, vec(d.X, 0, d.Z).Magnitude)
			-- A target behind him is ignored rather than wrung round to.
			weight = 1 - math.clamp((math.abs(yaw) - 1.9) / 0.5, 0, 1)
			yaw, pitch = math.clamp(yaw, -1.1, 1.1), math.clamp(pitch, -0.55, 0.6)
		end
	end
	local k = if dt > 0 then 1 - math.exp(-9 * dt) else 1
	self.gazeWeight += (weight - self.gazeWeight) * k
	if weight > 0 then
		self.gazeYaw += (yaw - self.gazeYaw) * k
		self.gazePitch += (pitch - self.gazePitch) * k
	end
	if self.gazeWeight > 0.01 then
		local nod, _, tilt = pose[NECK]:ToEulerAnglesYXZ()
		local aim = CFrame.fromEulerAnglesYXZ(self.gazePitch + nod * 0.3, self.gazeYaw * 0.8, tilt * 0.6)
		pose[NECK] = pose[NECK]:Lerp(aim, self.gazeWeight)
		pose[WAIST] = pose[WAIST] * angles(0, self.gazeYaw * 0.2 * self.gazeWeight, 0)
	end
end

function Guide:_emote(dt)
	local controls, goal = self.face, self.express
	if not controls then
		return
	end
	local k = if dt > 0 then 1 - math.exp(-14 * dt) else 1
	for _, name in MUSCLES do
		local now, want = self.muscles[name], goal.both[name] or 0
		if math.abs(want - now) > 0.004 or dt == 0 then
			now += (want - now) * k
			self.muscles[name] = now
			controls["Left" .. name], controls["Right" .. name] = now, now
		end
	end

	-- Speech opens the mouth in uneven syllables on top of the held expression.
	local t = self.clock
	self.speech += ((if self.speaking then 1 else 0) - self.speech) * k
	local syllable = math.abs(math.sin(t * 13.5)) * (0.65 + 0.35 * math.sin(t * 5.1 + 1))
	local jaw = goal.JawDrop * (1 - self.speech) + self.speech * (0.12 + 0.68 * syllable)
	self.jaw += (jaw - self.jaw) * (if dt > 0 then 1 - math.exp(-26 * dt) else 1)
	controls.JawDrop = self.jaw

	-- Blink every few seconds, sometimes twice.
	if t > self.blinkAt + 0.15 then
		self.blinkAt = t + (if math.random() < 0.2 then 0.12 else 2 + math.random() * 2.6)
	end
	local shut = 1 - math.clamp(math.abs(t - self.blinkAt - 0.075) / 0.075, 0, 1)
	local lids = math.max(goal.both.EyeClosed or 0, shut)
	if math.abs(lids - self.lids) > 0.01 or dt == 0 then
		self.lids = lids
		controls.LeftEyeClosed, controls.RightEyeClosed = lids, lids
	end
end

function Guide:_apply()
	self.root.CFrame = self.frame
	for i, joint in self.joints do
		joint.Transform = self.pose[i]
	end
end

-- ── The player's own avatar ───────────────────────────────────────────────────────────────────

-- Plays one clip over whatever the character is already doing, fading in and out. Returns a stop
-- function, or nil for a body without the fifteen joints.
function Guide.Perform(character, name)
	local joints = {}
	for _, item in character:GetDescendants() do
		if (item:IsA("Motor6D") or item:IsA("AnimationConstraint")) and INDEX[item.Name] then
			joints[INDEX[item.Name]] = item
		end
	end
	for i = 1, #JOINTS do
		if not joints[i] then
			return nil
		end
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local scale = if humanoid and humanoid.HipHeight > 0 then humanoid.HipHeight / 2 else 1
	local layer = { clip = clipOf(name), time = 0 }
	local stepped
	local function stop()
		if stepped then
			stepped:Disconnect()
			stepped = nil
		end
	end
	stepped = RunService.PreSimulation:Connect(function(dt)
		layer.time += dt
		if layer.time >= layer.clip.length or not character.Parent then
			stop()
			return
		end
		local weight = math.min(layer.time / 0.12, (layer.clip.length - layer.time) / 0.3, 1)
		for i, joint in joints do
			local goal = sample(layer, i)
			if i == ROOT then
				goal = cf(goal.Position * scale) * goal.Rotation
			end
			-- The Animator has written this frame's pose already.
			joint.Transform = joint.Transform:Lerp(goal, weight)
		end
	end)
	return stop
end

-- ── Portrait ──────────────────────────────────────────────────────────────────────────────────

function Guide.Portrait(viewport)
	viewport.Ambient = Color3.fromRGB(196, 186, 180)
	viewport.LightColor = Color3.fromRGB(255, 240, 222)
	viewport.LightDirection = vec(-0.5, -0.8, 1)
	-- Joints only move inside a WorldModel.
	local world = Instance.new("WorldModel")
	world.Parent = viewport
	local actor = Guide.new({ viewport = true, parent = world })
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	local head = actor.frame * vec(0, 1.55, 0)
	camera.CFrame = CFrame.lookAt(head + vec(1.5, 0.05, -6.6), head + vec(0, 0.02, 0))
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	actor:LookAt(camera.CFrame.Position + vec(0, 0.3, 0))
	return actor
end

return Guide
