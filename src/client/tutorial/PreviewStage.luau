-- Owner 22 Dec: the three starters stand at the player's own base. All three
-- rigs load once and stay loaded. No remotes, hit detection or gameplay actors.
local R = game:GetService("ReplicatedStorage")
local Run = game:GetService("RunService")
local Players = game:GetService("Players")
local controllers = script.Parent.Parent.controllers
local Pets = require(controllers.PetController)
local Director = require(controllers.CastDirector)
local Flipbooks = require(controllers.AbilityFlipbookPlayer)
local Kits = require(R.Shared.Pets.AbilityKits)
local Tokens = require(R.Shared.Pets.FootprintTokens)
local Starters = require(R.Shared.Pets.Starters)
local Focus = require(script.Parent.Parent.ui.PackOpeningFocus)
local Settings = require(script.Parent.Parent.feedback.Settings)
local V, up = Vector3.new, Vector3.yAxis
local FLAT = V(1, 0, 1)
local counter = 0

local SLIDE, BLEND, LEAP = 0.25, 0.15, 0.7
local RING = 10 -- carousel radius: neighbours stand behind and either side
local SIGNATURE = 2
-- Visible height in studs for each pet at rest, then for each ability. The
-- pets share one scale; the lens steps closer for the smaller two.
local REST = { S01 = 15.5, S02 = 15.5, S03 = 18.5 }
local WIDE = {
	S01 = { 32, 38, 30, 34, 62 },
	S02 = { 24, 34, 30, 34, 56 },
	S03 = { 36, 34, 34, 36, 72 },
}
-- Studs the shot leads along the cast.
local AIM = {
	S01 = { 6, 14, 9, 3, 9 },
	S02 = { 6, 3, 10, 4, 3 },
	S03 = { 6, 3, 9, 8, 3 },
}
-- Where the ground under the pet sits on screen, just above its name. Long
-- bodies reach toward the camera, so their centre stands a little higher.
local GROUND = { S01 = 0.525, S02 = 0.575, S03 = 0.55 }

local function ease(k)
	k = math.clamp(k, 0, 1)
	return k * k * (3 - 2 * k)
end

-- Use the same move rows, footprint placement, cast director, rig poses and
-- species layers as the field. Only the edit points are local to the menu.
local function begin(rig, pet, slot, start, origin, dir)
	counter += 1
	local id = "Picker/" .. counter
	local kit = Kits.Get(pet.Id)
	local row = Kits.Row(kit, slot)
	local spec = if slot == 1 then row.beats[1] else row
	local effects = require(controllers.AbilitySpecies[pet.Id])
	local target = origin + dir * 12
	local release = start + spec.windup
	local movement = spec.movement
	local from = if movement then math.max(start, release + (movement.start or 0)) else release
	local finish = if movement then from + movement.duration else release
	local landing = if movement then origin + dir * movement.distance else origin
	local contact = finish + (spec.travel or 0)
	local anchors = { caster = origin, target = target, moveEnd = landing }
	local fp = Tokens.Place(spec.footprint, anchors, dir)
	local parts, hits, last = {}, {}, contact
	for i, shape in fp.parts or { fp } do
		local def = if fp.parts then spec.footprint.parts[i] else spec.footprint
		local beat = contact + (def.at or 0)
		parts[i] = { index = i, at = beat, token = shape.token, sweep = def.sweep }
		last = math.max(last, beat)
		if Tokens.Contains(shape, target, 1.5) then
			local delay = if def.sweep then def.sweep.duration * Tokens.Arrival(shape, CFrame.new(target), V(3, 7, 3), 1) / math.max(1, Tokens.SweepLength(shape)) else 0
			table.insert(hits, beat + delay)
		end
	end
	local data = {
		preview = true, castId = id, kitId = pet.Id, speciesId = pet.Id, slot = row.slot,
		beat = if slot == 1 then 1 else nil, tier = row.tier, name = row.name, moveName = row.name,
		archetype = spec.archetype, token = fp.token, footprint = fp, parts = parts,
		caster = { kind = "pet", userId = 0 }, casterModel = rig.model,
		socket = function() return rig:Socket("CastOrigin") end, origin = origin, direction = dir,
		palette = kit.palette, movement = if movement then { start = from, finish = finish, from = origin, to = landing } else nil,
		windupAt = start, releaseAt = release, contactAt = contact, tailUntil = last + spec.tail,
	}
	local handle = Director.Begin(data)
	local function stop()
		effects.EndPreview(id)
		handle:End()
		Flipbooks.StopCast(id)
	end
	local ok, err = pcall(function()
		effects.Accept({
			castId = id, abilityKit = data, actor = pet.Key, ownerId = 0, solo = true,
			origin = origin, aim = target, acceptedAt = start, releaseAt = release,
		}, handle, rig.model)
		local move = pet.Moves[slot]
		Pets.Pose(0, move.id, start, release, pet.Key, target, true, nil, move.slot, pet.Id, rig)
	end)
	if not ok then stop() error(err) end
	local nextHit = 1
	return {
		slot = slot, start = start, stop = stop, done = last + spec.tail,
		position = function(t)
			if not movement then return origin end
			local k = math.clamp((t - from) / movement.duration, 0, 1)
			return origin:Lerp(landing, k) + up * (4 * k * (1 - k) * (movement.height or 0))
		end,
		contact = function(t)
			while hits[nextHit] and t >= hits[nextHit] do
				handle:Contact(target + up * 2, {}, { phase = nextHit })
				nextHit += 1
			end
		end,
	}
end

local Stage = {}
Stage.__index = Stage

-- The plot's own geometry decides the shot: look from the avenue across the
-- arrival pad into the pen. Casts fire along the avenue, toward the tower.
local function site()
	local player = Players.LocalPlayer
	local home = player:GetAttribute("HomeCFrame")
	if typeof(home) ~= "CFrame" then return nil end
	local back = V(if home.X < 0 then -1 else 1, 0, 0)
	local world = workspace:FindFirstChild("WorldReview")
	local hub = world and world:FindFirstChild("Hub")
	local plots = hub and hub:FindFirstChild("Plots")
	for _, plot in if plots then plots:GetChildren() else {} do
		local pen = plot:FindFirstChild("PenFloor")
		if pen and plot:GetAttribute("OwnerUserId") == player.UserId then
			local flat = (pen.Position - home.Position) * FLAT
			if flat.Magnitude > 1 then back = flat.Unit end
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character }
	local start = home.Position - back * 6
	local hit = workspace:Raycast(start + up * 6, -up * 30, params)
	local ground = if hit then hit.Position.Y else home.Y - 3.9
	-- Straight across the shot, on the side the tower is on.
	local along = (home.LookVector - back * home.LookVector:Dot(back)) * FLAT
	along = if along.Magnitude > 0.1 then along.Unit else back:Cross(up)
	return { plots = plots, offers = hub and hub:FindFirstChild("SpawnOffers"), home = home, back = back, along = along, front = V(start.X, ground, start.Z) }
end

function Stage.new(order, first, onMove)
	local spot = site()
	if not spot then return nil end
	local camera = workspace.CurrentCamera
	counter += 1
	local self = setmetatable({
		spot = spot, order = order, reduced = Settings.Reduced(), onMove = onMove, rigs = {}, selected = first,
		turn = 0, turnFrom = 0, turnTo = 0, turnAt = -1, seen = {}, idleAt = os.clock() + 0.6,
		binding = "StarterStage" .. counter, connections = {}, focus = Focus.new(),
		camera = camera, old = { camera.CameraType, camera.CFrame, camera.FieldOfView, camera.Focus },
	}, Stage)
	local folder = Instance.new("Folder")
	folder.Name, folder.Parent = "StarterStage", workspace
	self.folder = folder
	local models = {}
	for i, id in order do
		local rig = Pets.DisplayRig(folder, id)
		if not rig then
			folder:Destroy()
			return nil
		end
		local bones = {}
		for _, item in rig.model:GetDescendants() do
			if item:IsA("Bone") then table.insert(bones, item) end
		end
		local shade = Instance.new("Highlight")
		shade.FillColor, shade.FillTransparency, shade.OutlineTransparency = Color3.fromHex("0B1730"), 1, 1
		shade.DepthMode = Enum.HighlightDepthMode.Occluded
		shade.Adornee, shade.Parent = rig.model, folder
		self.rigs[i] = { rig = rig, pet = Starters.Get(id), bones = bones, shade = shade, fade = 0, shown = 0, dim = 0, yaw = nil, offset = Vector3.zero }
		table.insert(models, rig.model)
	end
	task.spawn(function()
		pcall(function() game:GetService("ContentProvider"):PreloadAsync(models) end)
	end)
	-- Load one species' effects per frame now, so the first cast has less to do.
	task.spawn(function()
		for _, id in order do
			task.wait()
			pcall(require, controllers.AbilitySpecies[id])
		end
	end)
	local lens = Instance.new("DepthOfFieldEffect")
	lens.Name, lens.NearIntensity, lens.FarIntensity, lens.InFocusRadius = "StarterFocus", 0, 1, 9
	lens.Parent = camera
	self.lens = lens
	-- Names, prices and the paid pack stands compete with the choice, and long
	-- moves cross the nearest stand. Clear them on this screen until the menu closes.
	local function label(item)
		local face = item:IsA("SurfaceGui") and (item.Adornee or item)
		local offer = spot.offers and (if face then face else item):IsDescendantOf(spot.offers)
		local fx = item:IsA("ParticleEmitter") or item:IsA("Beam") or item:IsA("Trail") or item:IsA("Light")
		local sign = face and (offer or spot.plots and face:IsDescendantOf(spot.plots))
		if item:IsA("BillboardGui") or sign or offer and fx then
			self.focus:mask(item, "Enabled", false)
		elseif offer and (item:IsA("BasePart") or item:IsA("Decal")) then
			self.focus:mask(item, "LocalTransparencyModifier", 1)
		end
	end
	for _, root in { workspace, Players.LocalPlayer:WaitForChild("PlayerGui") } do
		for _, item in root:GetDescendants() do label(item) end
		table.insert(self.connections, root.DescendantAdded:Connect(label))
		table.insert(self.connections, root.DescendantRemoving:Connect(function(item)
			if self.focus.masked[item] then self.focus:release(item) end
		end))
	end
	camera.CameraType = Enum.CameraType.Scriptable
	-- Match the live follower's render priority. Species layers at Character+2
	-- must compose onto the posed rig, never be overwritten by an idle pass.
	Run:BindToRenderStep(self.binding, Enum.RenderPriority.Character.Value + 1, function(dt)
		local ok, err = pcall(self.step, self, dt)
		if not ok then
			warn("Starter stage", err)
			local done = self.finished
			self:Stop()
			if done then done() end
		end
	end)
	return self
end

-- Keep the joints where they are and let the next pose take over from there.
function Stage:hold(row)
	local pose = {}
	for _, bone in row.bones do pose[bone] = bone.Transform end
	row.held, row.heldAt = pose, os.clock()
end

function Stage:cancel(quiet)
	local cast = self.cast
	if not cast then return end
	self.cast = nil
	self:hold(cast.row)
	cast.row.rig.cast = nil
	cast.reel.stop()
	self.idleAt = os.clock()
	if not quiet then self.onMove(nil) end
end

function Stage:Select(index)
	if self.leaving or index == self.selected then return end
	self:cancel()
	local step = (index - self.selected) % 3
	if step == 2 then step = -1 end
	self.selected = index
	self.turnFrom, self.turnTo, self.turnAt = self.turn, self.turnTo + step, os.clock()
	self.idleAt = os.clock() + SLIDE
end

function Stage:Cast(slot)
	if self.leaving then return end
	local row = self.rigs[self.selected]
	self.seen[self.selected] = true
	self:cancel(true)
	self:hold(row)
	-- Finish a slide in progress so the cast owns one origin.
	self.turn, self.turnFrom = self.turnTo, self.turnTo
	local start = workspace:GetServerTimeNow() + 0.04
	self.cast = { row = row, reel = begin(row.rig, row.pet, slot, start, self.spot.front + row.offset * FLAT, self.spot.along) }
	self.onMove(slot)
end

function Stage:Leave(done)
	if self.leaving then return end
	self:cancel(true)
	self.leaving, self.finished = os.clock(), done
	local row = self.rigs[self.selected]
	self:hold(row)
	self.leapFrom, self.shotFrom = row.at or CFrame.new(self.spot.front), self.camera.CFrame
	self.fovFrom, self.blurFrom = self.camera.FieldOfView, self.lens.FarIntensity
end

local function follower(id)
	local folder = workspace:FindFirstChild("EchowingCompanions")
	for _, model in if folder then folder:GetChildren() else {} do
		if model:GetAttribute("OwnerUserId") == Players.LocalPlayer.UserId and model:GetAttribute("SpeciesId") == id then
			return model
		end
	end
	return nil
end

local function veil(model, amount)
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") or item:IsA("Decal") then item.LocalTransparencyModifier = amount end
	end
end

function Stage:step(dt)
	local clock, now = os.clock(), workspace:GetServerTimeNow()
	local spot, cast = self.spot, self.cast
	self.reduced = Settings.Reduced()
	local quick = if self.reduced then 1 else 1 - math.exp(-dt * 11)
	if cast and now >= cast.reel.done then
		self:cancel()
		cast = nil
	end
	if not cast and not self.leaving and not self.reduced and not self.seen[self.selected] and clock - self.idleAt > 0.9 then
		self:Cast(SIGNATURE)
		cast = self.cast
	end
	self.turn = self.turnFrom + (self.turnTo - self.turnFrom) * (if self.reduced then 1 else ease((clock - self.turnAt) / SLIDE))
	local leap = if self.leaving then math.clamp((clock - self.leaving) / (if self.reduced then 0.2 else LEAP), 0, 1) else 0
	local right = spot.back:Cross(up)
	local center = spot.front + spot.back * RING
	local rest = (-spot.back + spot.along * 0.42).Unit
	for i, row in self.rigs do
		local chosen = i == self.selected
		local angle = (i - 2 - self.turn) * math.pi * 2 / 3 + (self.base or 0)
		local at = center + (right * math.sin(angle) - spot.back * math.cos(angle)) * RING
		local casting = cast and cast.row == row
		local want = if casting then spot.along else rest
		row.yaw = if row.yaw then row.yaw:Lerp(want, if self.reduced then 1 else 1 - math.exp(-dt * 20)).Unit else want
		if casting then
			row.offset = cast.reel.position(now) - spot.front
		else
			row.offset *= 1 - quick
		end
		local frame = CFrame.lookAlong(at + row.offset, row.yaw)
		if chosen and self.leaving then
			local real = follower(row.pet.Id)
			local root = Players.LocalPlayer.Character and Players.LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
			local land = spot.home * CFrame.new(5, 0, 2)
			local goal = CFrame.lookAlong(V(land.X, spot.front.Y, land.Z), spot.along)
			if real then
				local pivot = real:GetPivot()
				goal = CFrame.lookAlong(V(pivot.X, if root then math.min(pivot.Y, root.Position.Y - 3) else spot.front.Y, pivot.Z), pivot.LookVector * FLAT)
				veil(real, 1)
				self.real = real
			end
			frame = self.leapFrom:Lerp(goal, ease(leap)) + up * (if self.reduced then 0 else 5.5 * 4 * leap * (1 - leap))
		end
		row.at = frame
		row.rig:Step(frame, now, dt)
		if row.held then
			local k = ease((clock - row.heldAt) / BLEND)
			if k >= 1 then
				row.held = nil
			else
				for bone, pose in row.held do bone.Transform = pose:Lerp(bone.Transform, k) end
			end
		end
		-- Neighbours step out of the shot while a power plays.
		local gone = if chosen then 0 elseif cast or self.leaving then 1 else 0
		row.fade += (gone - row.fade) * (if self.reduced then 1 else 1 - math.exp(-dt * 16))
		row.dim += ((if chosen then 0 else 1) - row.dim) * quick
		row.shade.FillTransparency = 1 - 0.5 * row.dim * (1 - row.fade)
		local clear = if row.fade > 0.99 then 1 elseif row.fade < 0.01 then 0 else row.fade
		if clear ~= row.shown then
			row.shown = clear
			veil(row.rig.model, clear)
		end
	end
	if cast then cast.reel.contact(now) end
	local character = Players.LocalPlayer.Character
	if character then veil(character, if leap > 0.45 then 1 - ease((leap - 0.45) / 0.4) else 1) end

	local camera = self.camera
	local size = camera.ViewportSize
	local aspect = size.X / math.max(1, size.Y)
	local row = self.rigs[self.selected]
	local tall, focus, line = REST[row.pet.Id] * math.max(1, 1.5 / aspect), Vector3.zero, GROUND[row.pet.Id]
	if cast then
		local slot = cast.reel.slot
		tall = WIDE[row.pet.Id][slot] * math.max(1, 1.6 / aspect)
		focus = spot.along * AIM[row.pet.Id][slot]
	end
	local pace = if self.reduced or not self.tall then 1 else 1 - math.exp(-dt * (if cast then 5.5 else 8))
	self.tall = (self.tall or tall) + (tall - (self.tall or tall)) * pace
	self.aim = (self.aim or focus):Lerp(focus, pace)
	self.line = (self.line or line) + (line - (self.line or line)) * pace
	-- Stay on the avenue. Widen the lens once the camera reaches the far kerb.
	local distance = math.min(self.tall / (2 * math.tan(math.rad(18))), 46)
	local fov = 2 * math.atan(self.tall / (2 * distance))
	local subject = spot.front + self.aim
	local view = CFrame.lookAt(subject - spot.back * distance + up * distance * 0.16, subject)
	view *= CFrame.lookAlong(Vector3.zero, V(0, (0.5 - self.line) * self.tall, -distance).Unit):Inverse()
	fov = math.deg(fov)
	if self.leaving then
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local stand = if root then root.CFrame else spot.home
		-- The follower waits straight behind the avatar. Come in over the shoulder
		-- so both are in view with the tower ahead.
		local goal = CFrame.lookAt(stand * V(11.5, 8.5, 9), stand * V(0, 1, -5))
		local k = ease(leap)
		view = self.shotFrom:Lerp(goal, k)
		fov = self.fovFrom + (self.old[3] - self.fovFrom) * k
		self.lens.FarIntensity = self.blurFrom * (1 - k)
	else
		self.lens.FarIntensity = 1
	end
	self.lens.FocusDistance = distance * 0.85
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView, camera.CFrame, camera.Focus = fov, view, CFrame.new(subject)
	if leap >= 1 then
		local done = self.finished
		self:Stop(true)
		if done then done() end
	end
end

function Stage:Stop(landed)
	if self.stopped then return end
	self.stopped = true
	Run:UnbindFromRenderStep(self.binding)
	for _, connection in self.connections do connection:Disconnect() end
	self:cancel(true)
	self.focus:restore()
	self.lens:Destroy()
	self.folder:Destroy()
	if self.real and self.real.Parent then veil(self.real, 0) end
	local character = Players.LocalPlayer.Character
	if character then veil(character, 0) end
	local camera = self.camera
	camera.CameraType, camera.FieldOfView = self.old[1], self.old[3]
	if camera.CameraType == Enum.CameraType.Scriptable then camera.CameraType = Enum.CameraType.Custom end
	if not landed then camera.CFrame, camera.Focus = self.old[2], self.old[4] end
end

return Stage
