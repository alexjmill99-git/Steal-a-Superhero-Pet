local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Starters = require(ReplicatedStorage.Shared.Pets.Starters)
local BodyProfiles = require(ReplicatedStorage.Shared.Pets.StarterBodyProfile)
local NativePetRig = require(ReplicatedStorage.Shared.Pets.NativePetRig)
local InkwakePose = require(ReplicatedStorage.Shared.Pets.InkwakePose)
local RosterPoses = require(ReplicatedStorage.Shared.Pets.RosterCastPoses)
local BodyPlanPose = require(ReplicatedStorage.Shared.Pets.BodyPlanPose)
local AtlasPetRig = require(ReplicatedStorage.Shared.Pets.AtlasPetRig)
local Kit7Poses = require(ReplicatedStorage.Shared.Pets.Kit7Poses)
local Catalog = require(ReplicatedStorage.Shared.Pets.PackCatalog)
local EvolutionScale = require(ReplicatedStorage.Shared.Pets.EvolutionScale)
local blockArtModule = ReplicatedStorage.Shared.Pets:FindFirstChild("StarterBlockArt")
local BlockArt = blockArtModule and require(blockArtModule)
local Tuning = require(ReplicatedStorage.Shared.CompanionTuning)
local Roles = require(script.Parent.PetRoleController)
local PetNameplate = require(script.Parent.PetNameplate)
local PetLocomotionAudio = require(script.Parent.PetLocomotionAudio)
local PetAura = require(script.Parent.PetAura)
local Combat = require(script.Parent.BatCombatController)
local AvatarCast = require(script.Parent.AvatarCastAnimator)

local PetController = {}
local records = {}
local folder, template, plotContainer
local nativeTemplates = {}
local tau, rad = math.pi * 2, math.rad
local identity = CFrame.identity
local waypoints = { Vector2.zero, Vector2.new(1.5, 1), Vector2.new(-1, 1.6), Vector2.new(-1.5, -1) }
local shadowColor = Color3.fromRGB(75, 67, 72)
-- Pen resident label sizing and body range follow the world UI distance table.
local PEN_RATE_CUTOFF = 32
local PEN_RATE_SIZE = Vector2.new(4.2, 1.1)
-- Inspected own resident: gate or station to the rear pen slot plus third-person camera.
local PEN_RATE_INSPECTED_CUTOFF = 60

local function roam(seconds, slot)
	local cycle = 0
	for i, p in waypoints do
		cycle += 1.2 + (waypoints[i % #waypoints + 1] - p).Magnitude / 2
	end
	local t = seconds % cycle
	local angle = math.pi * 0.5 * (slot % 4)
	local function rotate(v)
		return Vector3.new(
			v.X * math.cos(angle) - v.Y * math.sin(angle),
			0,
			v.X * math.sin(angle) + v.Y * math.cos(angle)
		)
	end
	for i, p in waypoints do
		local q = waypoints[i % #waypoints + 1]
		local travel = (q - p).Magnitude / 2
		if t < 1.2 + travel then
			return rotate(p:Lerp(q, math.clamp((t - 1.2) / travel, 0, 1))), rotate((q - p).Unit), t > 1.2
		end
		t -= 1.2 + travel
	end
	return Vector3.zero, -Vector3.zAxis, false
end

local function hide(r)
	PetLocomotionAudio.Hide(r)
	if r.model then
		PetNameplate.unmount(r.nameplate)
		r.nameplate = nil
		PetAura.destroy(r.aura)
		r.aura = nil
		r.evoScale = nil
		r.model:Destroy()
		r.shadow:Destroy()
		r.model, r.shadow, r.frame, r.nativeRig = nil, nil, nil, nil
		-- Resident records survive unequipping. Release the destroyed rig's descendants
		-- here instead of keeping them until this species is equipped again.
		r.bones, r.sockets, r.sign, r.reading = nil, nil, nil, nil
		r.blockArt, r.inkwakeArms, r.kit7State = nil, nil, nil
	end
end

local function penText(sign, y, height, font, color)
	local label = Instance.new("TextLabel")
	label.Position = UDim2.fromScale(0, y)
	label.Size = UDim2.fromScale(1, height)
	label.BackgroundTransparency = 1
	label.Font = font
	label.TextScaled = true
	label.TextWrapped = false
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.24
	label.Parent = sign
	return label
end

local function spawnPet(r, pet, evoScale)
	-- A species whose BodyPlanProfiles entry names its converted rig spawns it ahead of its NextTen
	-- native template and atlas body (template pilots, 29 Nov; S11 found the native won otherwise).
	local planRig = BodyPlanPose.RigFor(pet.Id)
	local supplied = if planRig then nil else nativeTemplates[pet.Id]
	local rebuilt = planRig or (if pet.Id == "L05" then ReplicatedStorage:FindFirstChild("DuskbellRig") else nil)
	local atlas = if supplied or rebuilt then nil else AtlasPetRig.Build(pet.Id)
	local native = supplied or atlas
	local source = rebuilt or native or (if pet.Id == "S02" then template else ReplicatedStorage:FindFirstChild(pet.Rig or ""))
	if not source or not source.PrimaryPart then
		return false
	end
	if not native and pet.Id ~= "S02" and (not source.PrimaryPart:IsA("MeshPart") or source.PrimaryPart.MeshId == "") then
		return false
	end
	local model = atlas or source:Clone()
	-- Evolution size: grow the whole rig (parts, joints, bones, sockets) before anything binds to it,
	-- so the aura, nameplate and shadow below measure and place themselves on the grown body.
	r.baseScale = model:GetScale()
	evoScale = evoScale or 1
	if evoScale ~= 1 then
		model:ScaleTo(model:GetScale() * evoScale)
	end
	r.evoScale = evoScale
	-- Pets never collide (owner 11 Dec 2026): no part of a follower or resident blocks the player, a wall or a mob.
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanCollide, part.CanTouch = false, false
		end
	end
	r.markings = {}
	if Catalog.Rules.presentation then
		for _, part in model:GetDescendants() do
			local name = string.lower(part.Name)
			if part:IsA("BasePart") and (part.Material == Enum.Material.Neon or name:find("eye")
				or name:find("lens") or name:find("trim") or name:find("marking")) then
				r.markings[part] = part.Color
			end
		end
	end
	r.species = pet.Id
	r.body = EvolutionScale.Profile(BodyProfiles[pet.Id], evoScale)
	model.Name = (if native then pet.Id else (if planRig then planRig.Name else pet.Rig):gsub("Rig$", "")) .. "_" .. r.owner.UserId
	model:SetAttribute("SpeciesId", pet.Id)
	model:SetAttribute("OwnerUserId", r.owner.UserId)
	r.bones, r.sockets = {}, {}
	for _, bone in model:GetDescendants() do
		if native and bone:IsA("Attachment") then
			r.sockets[bone.Name] = bone
		elseif bone:IsA("Bone") then
			local basis = if bone.Name == "Root"
					or bone.Name == "Body"
					or bone.Name == "Head"
					or bone.Name:match("^Ear")
					or bone.Name:match("^Wing")
					or bone.Name:match("^Wrist")
					or bone.Name:match("^Tail")
					or bone.Name:match("^Front")
					or bone.Name:match("^Hind")
					or (BodyPlanPose.Has(pet.Id) and table.find(BodyPlanPose.Get(pet.Id).drives, bone.Name) ~= nil)
				then model:GetPivot():ToObjectSpace(bone.WorldCFrame).Rotation
				else nil
			if basis then
				r.bones[bone.Name] = { joint = bone, basis = basis }
			else
				r.sockets[bone.Name] = bone
			end
		end
	end
	if r.preview then
		r.model = model
		r.nativeRig = if native then NativePetRig.Bind(model) else nil
		r.kit7 = model:FindFirstChild("PoseSet") and model.PoseSet.Value == "Kit7"
		r.blockArt = if native then nil else BlockArt and BlockArt.Bind(model)
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") then
				part.Anchored, part.CanQuery = true, false
			end
		end
		model.Parent = if r.preview ~= true then r.preview else nil
		return true
	end
	local shadow = Instance.new("Part")
	shadow.Name = "HoverShadow"
	shadow.Anchored = true
	shadow.CanQuery, shadow.CanTouch, shadow.CanCollide, shadow.CastShadow = false, false, false, false
	shadow.Shape = Enum.PartType.Cylinder
	shadow.Size = Vector3.new(0.012, r.body.ShadowLength, r.body.ShadowWidth)
	shadow.Color, shadow.Transparency = shadowColor, 0.80
	shadow.Parent = folder
	r.model, r.shadow = model, shadow
	r.nativeRig = if native then NativePetRig.Bind(model) else nil
	-- Kit-7 continuous-skin rigs carry their own species animation (Kit7Poses).
	local poseSet = model:FindFirstChild("PoseSet")
	r.kit7 = poseSet ~= nil and poseSet:IsA("StringValue") and poseSet.Value == "Kit7"
	r.kit7State = nil
	r.inkwakeArms = if pet.Id == "S28" and r.nativeRig then InkwakePose.Bind(model) else nil
	r.blockArt = if native or (rebuilt and not planRig) then nil else BlockArt and BlockArt.Bind(model)
	-- World UI rule: stud-sized root (Scale = studs, zero pixel offsets), text scaled to
	-- that rectangle, occluded by walls, hidden past the pet-income cutoff.
	local sign = Instance.new("BillboardGui")
	sign.Name = "PenRate"
	sign.Adornee = model.PrimaryPart
	local rootOffset = model.PrimaryPart.Position.Y - model:GetPivot().Position.Y
	sign.StudsOffsetWorldSpace = Vector3.new(0, r.body.BarHeight - rootOffset, 0)
	sign.Size = UDim2.fromScale(PEN_RATE_SIZE.X, PEN_RATE_SIZE.Y)
	sign.MaxDistance = PEN_RATE_CUTOFF
	sign.AlwaysOnTop = false
	sign.Enabled = false
	local title = penText(sign, 0, 0.56, Enum.Font.GothamBold, Color3.fromRGB(250, 252, 255))
	title.Name = "PetName"
	title.Text = pet.Name
	local reading = penText(sign, 0.56, 0.44, Enum.Font.GothamMedium, Color3.fromRGB(178, 255, 216))
	reading.Name = "Income"
	sign.Parent = model
	r.sign, r.reading = sign, reading
	r.nameplate = PetNameplate.mount(model, pet, sign.StudsOffsetWorldSpace, evoScale)
	local seed = (r.owner.UserId % 997 + (tonumber(pet.Id:sub(2)) or 0)*23)*0.618034
	-- A special pet whose fitted rig is live wears its aura. The legacy idle sprite and wake trail are gone (11 Dec).
	r.aura = PetAura.bind(model, pet.Id, seed)
	model.Parent = folder
	return true
end

local function penFloor(r)
	if
		r.floor
		and r.floor:IsDescendantOf(workspace)
		and r.floor.Parent:GetAttribute("OwnerUserId") == r.owner.UserId
	then
		return r.floor
	end
	if not plotContainer or not plotContainer:IsDescendantOf(workspace) then
		local world = workspace:FindFirstChild("WorldReview")
		plotContainer = world and world:FindFirstChild("Plots", true)
	end
	if plotContainer then
		for _, plot in plotContainer:GetChildren() do
			if plot:GetAttribute("OwnerUserId") == r.owner.UserId then
				r.floor = plot:FindFirstChild("PenFloor")
				return r.floor
			end
		end
	end
	return nil
end

-- Pen slot position on the floor: x/z grid shared by the roaming resident and the pad VFX.
local function penPad(floor, slot)
	local x = -18 + ((slot - 1) % 5) * 9
	local z = if slot <= 5 then -19 else 3
	return Vector3.new(x, floor.Size.Y / 2 + 0.55, z)
end

-- P7: a newly placed resident rises onto its pedestal (0.3 s). W7: pen residents idle-bob about 2 %
-- of their body height on a 1.5 s period (the income label stays a fixed stud size).
local RISE_TIME, RISE_DEPTH, BOB_PERIOD, BOB_AMPLITUDE = 0.3, 1.1, 1.5, 0.02
local risePending = {} -- [species id] = os.clock() of the Placed receipt
local function penLift(r, now, flying)
	if r.role ~= "Pen" then
		r.riseAt = nil
		return 0
	end
	local clock = os.clock()
	local noted = if r.owner == Players.LocalPlayer then risePending[r.resident] else nil
	if noted and not r.riseAt then
		if clock - noted < 2.5 then
			r.riseAt = clock
		end
		risePending[r.resident] = nil
	end
	local lift = 0
	if r.riseAt then
		local t = math.clamp((clock - r.riseAt) / RISE_TIME, 0, 1)
		if t >= 1 then
			r.riseAt = nil
		else
			lift -= RISE_DEPTH * (1 - (1 - t) ^ 3)
		end
	end
	if not flying and r.body then
		lift += r.body.BarHeight * BOB_AMPLITUDE * math.sin(now * tau / BOB_PERIOD)
	end
	return lift
end

local function look(position, direction)
	local horizontal = Vector3.new(direction.X, 0, direction.Z)
	if horizontal.Magnitude < 0.001 then
		horizontal = -Vector3.zAxis
	end
	return CFrame.lookAt(position, position + horizontal.Unit)
end

-- Pose toward this cast's target. A longer move in the same kit may have a different lock.
local function targetPosition(r)
	local _, hull = Combat.FindEnemy(r.targetId)
	if hull then
		return hull.Position
	end
	return nil
end

local function poseClock(r, now)
	-- Owner-only hit-stop slows the cast pose with the effect clock.
	return if r.owner == Players.LocalPlayer then now - Combat.GetHitLag() else now
end

local function destination(r, now)
	local player = r.owner
	local teamSlot = player:GetAttribute("PetTeamSlot" .. r.resident) or 0
	local role = if teamSlot == 1
		then "Primary"
		elseif teamSlot > 1 then "Support"
		elseif (player:GetAttribute("PenSlot" .. r.resident) or 0) > 0 then "Pen"
		else nil
	if r.resident and player:GetAttribute("PetDown" .. r.resident) then
		local floor = penFloor(r)
		if floor then
			local bed = if teamSlot > 0 then teamSlot else ((table.find(Starters.CombatOrder, r.resident) or 1) - 1) % 5 + 1
			-- Giant bodies (owner 29 Nov: large animals are large pets) rest inside the pen fence.
			local reach = r.body and r.body.BodyRadius or 0
			local bedX = math.max(0, floor.Size.X / 2 - reach)
			local pos = floor.CFrame:PointToWorldSpace(
				Vector3.new(math.clamp((bed - 3) * 7, -bedX, bedX), floor.Size.Y / 2 + 0.32, -floor.Size.Z / 2 + math.max(5, reach))
			)
			return look(pos, floor.CFrame.LookVector), false, pos.Y - 0.32, "Recovery"
		end
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if role == "Pen" then
		local floor = penFloor(r)
		local slot = player:GetAttribute("PenSlot" .. r.resident)
		if not floor or not slot or slot < 1 or slot > 10 then
			return
		end
		local offset, forward, flying = roam(now + player.UserId % 97 + slot, slot)
		-- Giant residents (owner 29 Nov: large animals are large pets) stay inside the pen fence.
		local localPos = penPad(floor, slot) + offset
		local reach = r.body and r.body.BodyRadius or 0
		local limX, limZ = math.max(0, floor.Size.X / 2 - reach), math.max(0, floor.Size.Z / 2 - reach)
		localPos = Vector3.new(math.clamp(localPos.X, -limX, limX), localPos.Y, math.clamp(localPos.Z, -limZ, limZ))
		local pos = floor.CFrame:PointToWorldSpace(localPos)
		local direction = floor.CFrame:VectorToWorldSpace(forward)
		if not flying and root and (root.Position - pos).Magnitude < 7 then
			direction = root.Position - pos
		end
		return look(pos, direction), flying, pos.Y - 0.55, role
	elseif teamSlot > 0 and root then
		local human = character:FindFirstChildOfClass("Humanoid")
		if not human or human.Health <= 0 then
			return
		end
		local frame = player:GetAttribute("PetFrame" .. r.resident)
		if frame then
			return frame, player:GetAttribute("PetMoving" .. r.resident), frame.Y - Tuning.PivotHeight, role
		end
	end
end

local function setBone(r, name, delta)
	local b = r.bones[name]
	if b then
		if delta.Position.Magnitude > 0 then
			delta = CFrame.new(delta.Position * r.body.Scale) * delta.Rotation
		end
		b.joint.Transform = b.basis:Inverse() * delta * b.basis
	end
end

local function smooth(value)
	local t = math.clamp(value, 0, 1)
	return t * t * (3 - 2 * t)
end

local function castWeights(phase, now)
	local windup = math.max(0.03, phase.release - phase.start)
	local lead = math.min(0.145, windup * 0.42)
	local elapsed = now - phase.release
	local before = smooth((now - phase.start) / (windup - lead))
	local through = smooth((elapsed + lead) / (lead + phase.extension))
	local load = before * (1 - through)
	local reach = through * (1 - smooth((elapsed - phase.extension) / (phase.recovery - phase.extension)))
	for _, at in phase.beats or {} do
		if at > 0 then
			local t = elapsed - at
			local recoil = smooth((t + 0.16) / 0.09) * (1 - smooth((t + 0.07) / 0.09))
			local push = smooth((t + 0.07) / 0.14) * (1 - smooth((t - 0.07) / 0.18))
			load, reach = math.max(load, 0.60 * recoil), math.max(reach, 0.82 * push)
		end
	end
	return load, reach
end

local function animateNative(r, now, dt)
	local motion = r.nativeRig.motion
	table.clear(motion)
	if r.role == "Recovery" then
		if r.inkwakeArms then
			InkwakePose.Apply(r.inkwakeArms, motion, r.wingPhase, 0, 0, 0, nil, now, true)
			return
		end
		motion.Body = CFrame.new(0, -0.16 + 0.024 * math.sin(now * 2.5), 0)
		motion.Head = CFrame.Angles(rad(-14), 0, 0)
		return
	end
	local stride = r.flight
	r.wingPhase = (r.wingPhase + dt * tau * (1.15 + stride * 0.8)) % tau
	local cycle = math.sin(r.wingPhase)
	local phase = r.cast
	if phase and now >= phase.release + phase.tail then
		r.cast = nil
		phase = nil
	end
	local load, reach = 0, 0
	if phase then
		load, reach = castWeights(phase, now)
	end
	if r.inkwakeArms then
		InkwakePose.Apply(r.inkwakeArms, motion, r.wingPhase, stride, load, reach, phase and phase.inkwakeAction, now, false)
		return
	end
	local step = (1 - math.max(load, reach)) * cycle * stride
	motion.Body = CFrame.new(0, 0.025 * math.sin(now * 2.6) + 0.075 * math.abs(step), 0)
	for _, side in { "L", "R" } do
		local sign = if side == "L" then 1 else -1
		local angle = rad(21 * step * sign)
		motion["Fore" .. side] = CFrame.Angles(angle, 0, 0)
		motion["Front" .. side] = motion["Fore" .. side]
		motion["Hind" .. side] = CFrame.Angles(-angle, 0, 0)
		motion["Leg" .. side] = CFrame.Angles(angle, 0, 0)
		if r.body.Flying then
			local stroke = cycle * (1 - math.max(load, reach))
			motion["Wing" .. side] = CFrame.Angles(0, rad(5 * sign * stroke), rad(23 * sign * stroke))
			motion["Fin" .. side] = CFrame.Angles(rad(stride * 3), 0, rad(10 * sign * stroke))
		end
	end
	if phase and phase.petPose then
		for group, poses in phase.petPose.joints do
			local base = motion[group] or CFrame.identity
			motion[group] = base * identity:Lerp(poses[1], load) * identity:Lerp(poses[2], reach)
		end
	end
end

local function animate(r, now, dt)
	now = poseClock(r, now)
	if BodyPlanPose.Has(r.species) then
		local phase, load, release = r.cast, 0, 0
		if phase then
			load, release = castWeights(phase, now)
			if now >= phase.release + phase.tail then
				r.cast = nil
			end
		end
		r.bodyPlan = r.bodyPlan or BodyPlanPose.State()
		-- Horizontal ground travel this frame for BodyPlanPose's opt-in distance clock (cycle.stride_studs);
		-- capped at 4 studs so a snap reads as one capped step.
		local animPos = r.frame and r.frame.Position
		local step = if animPos and r.animPos then (animPos - r.animPos) * Vector3.new(1, 0, 1) else Vector3.zero
		local moved = math.min(step.Magnitude, 4)
		local facing = r.frame and r.frame.LookVector * Vector3.new(1, 0, 1)
		-- signed travel along the facing, for kinds that plant feet (bird walk.leg_len)
		local advance = if facing and facing.Magnitude > 1e-3 then math.clamp(step:Dot(facing.Unit), -4, 4) else moved
		r.animPos = animPos
		BodyPlanPose.Apply(r.species, r.bodyPlan, {
			now = now,
			dt = dt,
			travel = r.flight,
			moved = moved,
			advance = advance,
			load = load,
			release = release,
			castName = phase and phase.action,
			role = r.role,
			look = r.frame and r.frame.LookVector,
			scale = r.body and r.body.Scale, -- profile offsets are scaled by this (bird planted-talon drop)
		}, function(name, delta)
			setBone(r, name, delta)
		end)
		return
	end
	if r.kit7 then
		Kit7Poses.Animate(r, now, dt, setBone)
		return
	end
	if r.role == "Recovery" then
		local breath = math.sin(now * tau / 2.5)
		setBone(r, "Body", CFrame.new(0, -0.16 + 0.022 * breath, 0))
		setBone(r, "Head", CFrame.Angles(rad(-16 + 2 * breath), 0, 0))
		for _, side in { "L", "R" } do
			local sign = if side == "L" then -1 else 1
			setBone(r, "Wing" .. side, CFrame.Angles(0, rad(-sign * 32), rad(sign * 7)))
			setBone(r, "Wrist" .. side, CFrame.Angles(0, rad(-sign * 58), 0))
			setBone(r, "Front" .. side, CFrame.Angles(rad(-28), 0, 0))
			setBone(r, "Hind" .. side, CFrame.Angles(rad(22), 0, 0))
		end
		return
	end
	local f = r.flight
	-- Carry the stroke through starts, stops and casts without restarting the wings.
	r.wingPhase = (r.wingPhase + dt * tau * ((1 - f) / 0.72 + f / 0.58)) % tau
	local beat = math.sin(r.wingPhase)
	local wristBeat = math.sin(r.wingPhase - 0.88)
	local listen = math.sin(now * tau / 2.4)
	local phase = r.cast
	local load, release = 0, 0
	if phase then
		load, release = castWeights(phase, now)
		if now >= phase.release + phase.tail then
			r.cast = nil
		end
	end
	if r.species ~= "S02" then
		local step = math.sin(r.wingPhase)
		local plant = 1 - math.max(load, release)
		local breath = 0.025 * listen * plant
		setBone(
			r,
			"Body",
			CFrame.new(0, breath + 0.065 * f * math.abs(step) - 0.15 * load, 0.12 * load - 0.20 * release)
		)
		for _, side in { "L", "R" } do
			local stride = step * (if side == "L" then 1 else -1) * f * plant
			setBone(r, "Front" .. side, CFrame.Angles(rad(24 * stride - 9 * load), 0, 0))
			setBone(r, "Hind" .. side, CFrame.Angles(rad(-22 * stride + 8 * load), 0, 0))
		end
		if r.species == "S01" then
			local extension = if phase and phase.slot == 5 then 1.35 elseif phase and phase.slot == 1 then 0.70 else 1
			setBone(r, "Head", CFrame.Angles(rad(4 * listen - 8 * load + 10 * release), 0, 0))
			setBone(r, "TailBase", CFrame.Angles(rad(4 * listen), rad(24 * load - 54 * release), rad(6 * step)))
			setBone(r, "TailArc", CFrame.Angles(0, rad(12 * load - 30 * release), rad(-18 * load + 38 * release)))
			setBone(r, "TailTip", CFrame.Angles(0, 0, rad(-24 * load + 46 * extension * release)))
		else
			local headCycle = if r.species == "S03" then listen * f else listen
			setBone(r, "Head", CFrame.Angles(rad(-24 * load + 18 * release + 2.5 * headCycle), rad(3 * headCycle * plant), 0))
		end
		return
	end
	local wave = -(0.12 - 0.02 * f) * beat
	setBone(
		r,
		"Body",
		CFrame.new(0, wave - 0.13 * load + 0.11 * release, 0.18 * load - 0.33 * release)
			* CFrame.Angles(rad(-12 * f + 17 * load - 18 * release), 0, 0)
	)
	setBone(r, "Head", CFrame.Angles(rad(-10 * load + 13 * release + beat * 3), rad(listen * 5 * (1 - f)), 0))
	for _, side in { "L", "R" } do
		local sign = if side == "L" then -1 else 1
		local swivel = 9 * listen * (1 - f) - 11 * f - 23 * load + 19 * release
		local lift = 9 - 3 * f + (42 - 5 * f) * beat + 25 * load - 22 * release
		local sweep = 12 - 5 * f + 7 * wristBeat
		sweep *= 1 - release
		local fold = (17 - 7 * f + (13 + 2 * f) * wristBeat + 16 * load) * (1 - release)
		setBone(r, "Ear" .. side, CFrame.Angles(rad(-swivel * 0.23), rad(sign * swivel), rad(sign * swivel * 0.46)))
		setBone(r, "Wing" .. side, CFrame.Angles(0, rad(-sign * sweep), rad(sign * lift)))
		setBone(r, "Wrist" .. side, CFrame.Angles(0, rad(-sign * fold), rad(-sign * lift * 0.22)))
	end
end

-- A display rig never enters the follower registry, team or combat systems.
-- `scale` sizes the whole rig before it binds, as evolution growth does. A nil parent keeps it unparented.
function PetController.DisplayRig(parent, id, scale)
	local r = { owner = Players.LocalPlayer, preview = parent or true, role = "Primary", flight = 0, wingPhase = 0 }
	if not spawnPet(r, Starters.ById[id], scale or 1) then return nil end
	function r:Step(frame, now, dt)
		self.frame = frame + Vector3.yAxis * self.body.GroundLift
		if self.nativeRig then
			animateNative(self, now, dt)
			NativePetRig.Pose(self.nativeRig, self.frame, 0)
		else
			self.model:PivotTo(self.frame)
			animate(self, now, dt)
			if self.blockArt then BlockArt.Pose(self.blockArt, 0) end
		end
	end
	function r:Socket(name)
		local part = self.sockets[name]
		if part then return if part:IsA("Bone") then part.TransformedWorldCFrame else part.WorldCFrame end
		return self.frame * CFrame.new(self.body.CastOrigin)
	end
	return r
end

local function update(r, dt, now)
	local goal, flying, ground, role = destination(r, now)
	if not goal then
		hide(r)
		return
	end
	local pet = Starters.Get(r.resident or r.owner:GetAttribute("BatKit"))
	-- Keep evolution growth when moving between the team and the pen.
	local evoScale = if role == "Recovery" then 1 else EvolutionScale.ForPlayer(r.owner, pet.Id)
	if r.model and r.species ~= pet.Id then
		hide(r)
	end
	if not r.model and not spawnPet(r, pet, evoScale) then
		return
	end
	-- Resize the existing follower in place so pose, kit state and active casts survive.
	if r.evoScale ~= evoScale then
		r.model:ScaleTo(r.baseScale * evoScale)
		r.evoScale = evoScale
		r.body = EvolutionScale.Profile(BodyProfiles[pet.Id], evoScale)
		r.shadow.Size = Vector3.new(0.012, r.body.ShadowLength, r.body.ShadowWidth)
		local rootOffset = r.model.PrimaryPart.Position.Y - r.model:GetPivot().Position.Y
		r.sign.StudsOffsetWorldSpace = Vector3.new(0, r.body.BarHeight - rootOffset, 0)
		PetNameplate.resize(r.nameplate, r.sign.StudsOffsetWorldSpace, evoScale)
		if r.nativeRig then
			r.nativeRig = NativePetRig.Bind(r.model)
		end
	end
	if next(r.markings) and now >= (r.markAt or 0) then
		r.markAt = now + 0.1
		local stage = r.owner:GetAttribute("PetLevel" .. pet.Id) or 1
		local intensity = (stage - 1) * 0.09
		if stage >= 4 and not Players.LocalPlayer:GetAttribute("ReducedEffects") then
			intensity += 0.055 * math.sin(now * 3)
		end
		for part, color in r.markings do
			part.Color = color:Lerp(Color3.new(1,1,1), intensity)
		end
	end
	local planHover = BodyPlanPose.Get(r.species)
	planHover = planHover and planHover.hover and planHover.hover.studs
	planHover = planHover and planHover * (r.evoScale or 1)
	if planHover then -- a resting floater settles onto the floor in Recovery
		goal = CFrame.new(goal.X, ground + (if role == "Recovery" then 0 else planHover), goal.Z) * goal.Rotation
	elseif not r.body.Flying then
		goal = CFrame.new(goal.X, ground + r.body.GroundLift, goal.Z) * goal.Rotation
	end
	local distance = if r.frame then (r.frame.Position - goal.Position).Magnitude else 0
	-- CompanionMotion bumps PetWarp when a blocked follower reappears beside its owner; fade it in there.
	local warp = if role == "Primary" or role == "Support" then r.owner:GetAttribute("PetWarp" .. r.resident) else nil
	local snap = not r.frame or distance > 18 or (role ~= r.role and distance > 12) or warp ~= r.warp
	r.warp = warp
	if snap then
		r.frame, r.arrival = goal, now
	else
		r.frame = r.frame:Lerp(goal, 1 - 2 ^ (-dt / (if role == "Primary" or role == "Support" then 0.045 else 0.11)))
	end
	if role ~= r.role and role == "Pen" then
		r.cast = nil
	end
	r.role = role
	local lift = penLift(r, now, flying)
	local slot = r.resident and r.owner:GetAttribute("PenSlot" .. r.resident)
	local inspected = role == "Pen" and r.owner == Players.LocalPlayer and Roles.InspectedSlot == slot
	-- Use the viewer's character for both residents and followers, including other players' pets.
	local viewer = Players.LocalPlayer
	local root = viewer.Character and viewer.Character:FindFirstChild("HumanoidRootPart")
	local viewerDistance = if root then (root.Position - r.frame.Position).Magnitude else math.huge
	local cutoff = if inspected then PEN_RATE_INSPECTED_CUTOFF else PEN_RATE_CUTOFF
	r.sign:SetAttribute("BodyRange", cutoff)
	r.sign.Enabled = role == "Pen" and viewerDistance <= cutoff
	if r.sign.Enabled then
		local level = r.owner:GetAttribute("PetLevel" .. pet.Id) or 1
		r.reading.Text = string.format("Lv %d · +$%d/s", level, Starters.Rate(pet.Id, level))
	end
	local maximum = r.owner:GetAttribute("PetMaxHP" .. pet.Id) or Tuning.MaxHealth
	local hp = r.owner:GetAttribute("PetHP" .. pet.Id) or maximum
	local healing = role == "Recovery" and r.owner:GetAttribute("PetHealingAtHome") == true
	PetNameplate.update(r.nameplate, role, hp, healing, maximum, viewerDistance)
	r.flight += ((if flying then 1 else 0) - r.flight) * math.min(1, dt / 0.12)
	r.model.PrimaryPart.LocalTransparencyModifier = math.clamp(1 - (now - r.arrival) / 0.14, 0, 1)
	local shown = if lift ~= 0 then r.frame + Vector3.new(0, lift, 0) else r.frame
	if r.nativeRig then
		if r.inkwakeArms then
			InkwakePose.Steer(r.inkwakeArms, shown.LookVector, dt, snap)
		end
		animateNative(r, poseClock(r, now), dt)
		NativePetRig.Pose(r.nativeRig, shown, r.model.PrimaryPart.LocalTransparencyModifier)
	elseif r.blockArt then
		r.model.PrimaryPart:PivotTo(shown)
		animate(r, now, dt)
		BlockArt.Pose(r.blockArt, r.model.PrimaryPart.LocalTransparencyModifier)
	else
		r.model:PivotTo(shown)
		animate(r, now, dt)
	end
	PetLocomotionAudio.Step(r, now, snap)
	r.shadow.CFrame = CFrame.new(r.frame.X, ground + 0.018, r.frame.Z) * CFrame.Angles(0, 0, math.pi / 2)
	if r.aura then
		PetAura.step(r.aura, r.frame, flying == true, role, slot, snap, r.cast ~= nil, r.owner, now, dt, {
			groundY = ground,
			healthFraction = hp / maximum,
		})
	end
end

-- Pad centre (floor level) of one of the local player's pen places, for placement VFX.
function PetController.PenSlotCFrame(slot)
	local record = records[Players.LocalPlayer.UserId]
	if type(slot) ~= "number" or slot < 1 or slot > 10 or not record then
		return nil
	end
	for _, resident in record.residents do
		local floor = penFloor(resident)
		if floor then
			local pad = penPad(floor, slot)
			return CFrame.new(floor.CFrame:PointToWorldSpace(Vector3.new(pad.X, floor.Size.Y / 2 + 0.05, pad.Z)))
		end
	end
	return nil
end

-- Placed receipt: the next time this species shows up in the pen it rises onto its pedestal.
function PetController.NoteRise(species)
	if type(species) == "string" then
		risePending[species] = os.clock()
	end
end

function PetController.GetSocket(ownerId, name, species)
	local r = records[ownerId]
	if r and name == "Hand" then
		local character = r.owner.Character
		local hand = character and (character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm"))
		if hand then
			return hand.CFrame * CFrame.new(0, -hand.Size.Y * 0.40, 0)
		end
	end
	local pet = r and r.residents[species or r.owner:GetAttribute("BatKit")]
	local socket = pet and (pet.role == "Primary" or pet.role == "Support") and pet.model and pet.sockets[name]
	return if not socket then nil elseif socket:IsA("Bone") then socket.TransformedWorldCFrame else socket.WorldCFrame
end

-- slot (optional): the caster's key slot 1-5 (MB1, E, F, R, Q) when the action is not a starter move.
-- casterSpecies (optional): the resident pet a pet-turn pose belongs to (a migrated kit cast names its species;
-- otherwise a starter action's species or the owner's BatKit pet).
function PetController.Pose(ownerId, action, acceptedAt, releaseAt, actor, aimPoint, _solo, targetId, slot, casterSpecies, displayRig)
	local r = if displayRig then { residents = { [casterSpecies] = displayRig } } else records[ownerId]
	if not r then
		return
	end
	local basic = action == "PrismRam"
		or action == "SpringJab"
		or action == "EchoSweep"
		or action == "M1"
		or action == "MB1"
		or action == 1
	local source = string.lower(tostring(actor))
	local petTurn = source ~= "player"
	local species = Starters.ByAction[action]
	local move
	if species then
		for _, candidate in species.Moves do
			if candidate.id == action then
				move = candidate
				break
			end
		end
	end
	basic = basic or (move ~= nil and move.slot == 1)
	local petPose = RosterPoses.Pet[action]
	local recovery = if petPose then petPose.recovery
		elseif action == "OverdriveChorus" or action == 5 then 0.45 elseif basic then 0.21 else 0.26
	local beats = move and move.beats
	local timing = {
		extension = if petPose then petPose.extension elseif basic then 0.065 else 0.09,
		petPose = petPose,
		inkwakeAction = if species and species.Id == "S28" then action else nil,
		start = acceptedAt,
		release = releaseAt,
		recovery = recovery,
		tail = recovery + (if beats then beats[#beats] else 0),
		beats = beats,
		-- The avatar's cast clip is chosen by key slot (AvatarCastClips), never by action.
		slot = slot or (move and move.slot) or (if basic then 1 else nil),
		action = action,
	}
	if petTurn then
		local caster = r.residents[casterSpecies or (if species then species.Id else r.owner:GetAttribute("BatKit"))]
		if caster then
			caster.cast = timing
		end
	else
		r.armCast = timing
		r.aim, r.targetId = aimPoint, targetId
	end
end

-- Remove a predicted pose whose request the server rejected.
function PetController.CancelPose(ownerId, acceptedAt, species)
	local r = records[ownerId]
	if not r then
		return
	end
	if species then
		local caster = r.residents[species]
		if caster and caster.cast and caster.cast.start == acceptedAt then
			caster.cast = nil
		end
	elseif r.armCast and r.armCast.start == acceptedAt then
		r.armCast = nil
	end
end

-- Move a predicted pose onto the server clock once CastAccepted arrives.
function PetController.AdoptPose(ownerId, predictedAt, acceptedAt, releaseAt, aim, targetId)
	local r = records[ownerId]
	if not r then
		return
	end
	for _, key in { "armCast" } do
		local phase = r[key]
		if phase and phase.start == predictedAt then
			phase.start, phase.release = acceptedAt, releaseAt
			r.aim, r.targetId = aim, targetId
		end
	end
end

function PetController.SyncRelease(ownerId, acceptedAt, releaseAt, beatTimes, species)
	local r = records[ownerId]
	local resident = r and species and r.residents[species]
	local phase = if species then resident and resident.cast else r and r.armCast
	if not phase or phase.start ~= acceptedAt then
		return
	end
	phase.release = releaseAt
	local beats = {}
	local last = 0
	for _, at in beatTimes or {} do
		local offset = math.max(0, at - releaseAt)
		table.insert(beats, offset)
		last = math.max(last, offset)
	end
	phase.beats = beats
	phase.tail = phase.recovery + last
end

-- The avatar's cast: the local player plays the key's universal clip (AvatarCastAnimator), which
-- the Animator replicates to everyone; every client adds the aim twist toward that cast's target.
local function updateArm(r, now)
	now = poseClock(r, now)
	local phase = r.armCast
	local character = r.owner.Character
	if r.owner == Players.LocalPlayer then
		if not AvatarCast.Step(r, character, phase, now) then
			r.armCast = nil
		end
	elseif phase and now - phase.release > phase.tail + 0.5 then
		r.armCast = nil
	end
	AvatarCast.Aim(r, character, r.armCast, now, r.armCast and (targetPosition(r) or r.aim))
end

function PetController.Init()
	if RunService:IsStudio() then
		local sheets = require(ReplicatedStorage.Shared.Pets.StarterSheets)
		for action, pet in Starters.ByAction do
			if not table.find(Starters.Order, pet.Id) then
				continue
			end
			if not sheets[action] or sheets[action] == "" then
				warn(("Ability review: %s needs a bound Niagara sheet."):format(action))
			end
		end
	end
	local natives = ReplicatedStorage:WaitForChild("NextTenPets")
	for _, model in natives:GetChildren() do
		local id = model:GetAttribute("SpeciesId")
		if model:IsA("Model") and type(id) == "string" then
			nativeTemplates[id] = model
		end
	end
	template = ReplicatedStorage:WaitForChild("EchowingRig")
	for _, candidate in ReplicatedStorage:GetChildren() do
		if candidate.Name == "EchowingRig" and candidate:IsA("Model") then
			local mesh = candidate.PrimaryPart
			if candidate:FindFirstChild("BlockArt") or (mesh and mesh:IsA("MeshPart") and mesh.MeshId ~= "") then
				template = candidate
				break
			end
		end
	end
	folder = Instance.new("Folder")
	folder.Name = "EchowingCompanions"
	folder.Parent = workspace
end

function PetController.Start()
	PetLocomotionAudio.Start(records)
	local function refresh(record, species)
		local resident = record.residents[species]
		if not resident then
			return
		end
		local owner = record.owner
		local team = (owner:GetAttribute("PetTeamSlot" .. species) or 0) > 0
		PetLocomotionAudio.Team(resident, team)
		if team
			or (owner:GetAttribute("PenSlot" .. species) or 0) > 0
			or owner:GetAttribute("PetDown" .. species)
		then
			record.activeResidents[species] = resident
		else
			record.activeResidents[species] = nil
			hide(resident)
		end
	end
	local function added(player)
		local record = {
			owner = player,
			flight = 0,
			wingPhase = player.UserId % 13 * tau / 13,
			residents = {},
			activeResidents = {},
		}
		records[player.UserId] = record
		for _, id in Starters.CombatOrder do
			local resident = table.clone(record)
			resident.resident = id
			resident.residents = nil
			resident.activeResidents = nil
			record.residents[id] = resident
			refresh(record, id)
		end
		record.populationChanged = player.AttributeChanged:Connect(function(attribute)
			local species = string.match(attribute, "^PetTeamSlot([SLFEP]%d%d)$")
				or string.match(attribute, "^PenSlot([SLFEP]%d%d)$")
				or string.match(attribute, "^PetDown([SLFEP]%d%d)$")
			if species then
				refresh(record, species)
			end
		end)
	end
	for _, player in Players:GetPlayers() do
		added(player)
	end
	Players.PlayerAdded:Connect(added)
	Players.PlayerRemoving:Connect(function(player)
		local r = records[player.UserId]
		if r then
			r.populationChanged:Disconnect()
			for _, resident in r.residents do
				hide(resident)
			end
		end
		records[player.UserId] = nil
	end)
	RunService.PreSimulation:Connect(function()
		local now = workspace:GetServerTimeNow()
		for _, r in records do
			updateArm(r, now)
		end
	end)
	RunService:BindToRenderStep("EchowingCompanions", Enum.RenderPriority.Character.Value + 1, function(dt)
		local now = workspace:GetServerTimeNow()
		for _, r in records do
			for _, resident in r.activeResidents do
				update(resident, dt, now)
			end
		end
	end)
end

return PetController
