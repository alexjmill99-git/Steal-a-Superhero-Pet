-- The Sealkeeper takes each hit on the posed shield, then turns the stored energy back.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Shots = require(script.Parent.CinematicShots)
local Actors = { Pet = require(script.Parent.CinematicPetCast).new }
local rad = math.rad

local function rotation(pitch, yaw, roll)
	return CFrame.Angles(rad(pitch), rad(yaw), rad(roll))
end

local function centreOffset(model: Model): CFrame
	local box = model:GetBoundingBox()
	return model:GetPivot():ToObjectSpace(CFrame.new(box.Position))
end

local jointForPart = {
	Torso = "Root",
	LowerTorso = "Root",
	UpperTorso = "Waist",
	Head = "Neck",
	["Left Arm"] = "LeftShoulder",
	LeftUpperArm = "LeftShoulder",
	LeftLowerArm = "LeftElbow",
	LeftHand = "LeftWrist",
	["Right Arm"] = "RightShoulder",
	RightUpperArm = "RightShoulder",
	RightLowerArm = "RightElbow",
	RightHand = "RightWrist",
	["Left Leg"] = "LeftHip",
	LeftUpperLeg = "LeftHip",
	LeftLowerLeg = "LeftKnee",
	LeftFoot = "LeftAnkle",
	["Right Leg"] = "RightHip",
	RightUpperLeg = "RightHip",
	RightLowerLeg = "RightKnee",
	RightFoot = "RightAnkle",
}

local function stageSkeleton(model)
	local root = model:FindFirstChild("HumanoidRootPart")
	local incoming, joints, constraints = {}, {}, {}
	for _, item in model:GetDescendants() do
		if (item:IsA("Motor6D") or item:IsA("AnimationConstraint")) and item.Part0 and item.Part1 then
			incoming[item.Part1] = item
		end
	end
	local function rest(part)
		local motor = incoming[part]
		if motor and part ~= root then
			return rest(motor.Part0) * motor.C0 * motor.C1:Inverse()
		end
		return CFrame.identity
	end
	for part, motor in incoming do
		local name = jointForPart[part.Name]
		if name then
			local basis = (rest(motor.Part0) * motor.C0).Rotation
			local joint = {
				motor = motor,
				rest = motor.C0,
				basis = basis,
				inverse = basis:Inverse(),
				immediate = motor:IsA("Motor6D"),
			}
			joints[name] = joint
			if not joint.immediate then
				table.insert(constraints, joint)
			end
		end
	end
	local holding = false
	local skeleton = { splitTorso = joints.Waist ~= nil }
	local sampledWeight = 0
	-- Upgraded avatars use AnimationConstraints. The Animator can rewrite their Transform after
	-- a render; resubmit the sampled target before physics. Keep the authored rig attachments intact.
	local simulation = if #constraints > 0
		then RunService.PreSimulation:Connect(function()
			if sampledWeight > 0 then
				for _, joint in constraints do
					if joint.target then
						joint.motor.Transform = if sampledWeight == 1
							then joint.target
							else joint.motor.Transform:Lerp(joint.target, sampledWeight)
					end
				end
			end
		end)
		else nil
	function skeleton.Apply(scene, weight, perform)
		sampledWeight = weight
		if weight <= 0 then
			if holding then
				holding = false
				for _, joint in joints do
					if joint.immediate then
						joint.motor.C0 = joint.rest
					end
				end
			end
			return
		end
		holding = true
		perform(scene, function(name, x, y, z)
			local joint = joints[name]
			if joint then
				if joint.immediate then
					-- C0 moves a Motor6D immediately on this render frame, before an effect samples its limb.
					joint.motor.C0 = joint.rest
						* joint.inverse
						* rotation(x * weight, y * weight, z * weight)
						* joint.basis
					if weight == 1 then
						joint.motor.Transform = CFrame.identity
					end
				else
					joint.target = joint.inverse * rotation(x, y, z) * joint.basis
					joint.motor.Transform = if weight == 1
						then joint.target
						else joint.motor.Transform:Lerp(joint.target, weight)
				end
			end
		end, skeleton.splitTorso)
	end
	-- Motor6D.Transform and AnimationConstraint.Transform may not have been applied by physics
	-- yet. Solve the rendered pose from the root on this frame for released and attached effects.
	function skeleton.Frame(part)
		local motor = incoming[part]
		if not motor then
			return part.CFrame
		end
		return skeleton.Frame(motor.Part0) * motor.C0 * motor.Transform * motor.C1:Inverse()
	end
	function skeleton.Destroy()
		if simulation then
			simulation:Disconnect()
		end
	end
	return skeleton
end

-- Advance the stride by distance covered on the dais so a planted guard holds still.
local steps = { 0 }
local route = Shots.actors.Sealkeeper
for i = 2, #route do
	local a, b = route[i - 1], route[i]
	steps[i] = steps[i - 1] + math.sqrt((a[2] - b[2]) ^ 2 + (a[4] - b[4]) ^ 2)
end
local function footwork(t)
	for i = 2, #route do
		local a, b = route[i - 1], route[i]
		if t <= b[1] then
			local duration = b[1] - a[1]
			local u = math.clamp((t - a[1]) / duration, 0, 1)
			local distance = steps[i] - steps[i - 1]
			local stride = (steps[i - 1] + distance * u) * math.pi / 6
			local weight = math.min(1, distance / (duration * 17)) * math.sin(math.pi * u)
			return math.sin(stride) * weight, math.abs(math.cos(stride)) * weight
		end
	end
	return 0, 0
end

local function guardianDuel(t, pose)
	local air = math.sin(math.pi * math.clamp((t - 12.79) / 0.92, 0, 1))
	local step = footwork(t) * (1 - air)
	local dive = math.sin(math.pi * math.clamp((t - 13.38) / 0.62, 0, 1))
	local block, recoil, counter, brace = 0, 0, 0, 0
	for _, beat in Shots.openingStrikes do
		local u = math.clamp((t - beat.windup) / (beat.release - beat.windup), 0, 1)
		local recover = math.clamp(1 - (t - beat.hit) / 0.65, 0, 1)
		if beat.who == "Sealkeeper" then
			if beat.move ~= "Plunge" then
				counter = math.max(counter, u * recover)
			end
		else
			block = math.max(block, u * recover)
			-- Snap back first, then fold forward under the weight of the landing.
			local age = t - beat.hit
			local duration = if beat.size >= 25 then 0.86 elseif beat.size >= 18 then 0.59 else 0.42
			local phase = math.clamp(age / duration, 0, 1)
			local power = math.min(1, beat.size / 20)
			recoil = math.max(recoil, power * math.sin(math.pi * math.min(1, phase * 2.3)) ^ 2)
			brace = math.max(brace, power * math.sin(math.pi * math.clamp((phase - 0.23) / 0.77, 0, 1)) ^ 2)
		end
	end
	block *= 1 - math.max(recoil, brace)
	local triumph = math.clamp((t - 17) / 2, 0, 1)
	pose("Root", -5 + 25 * recoil - 18 * brace - 12 * counter, -16 * block + 24 * counter, 3 * math.sin(t * 2))
	pose("Neck", 5 + 17 * recoil - 23 * brace - 9 * triumph, 12 * block, 0)
	pose(
		"LeftShoulder",
		32 + 113 * air - 26 * dive - 39 * brace - 22 * recoil + 39 * block + 68 * counter,
		-15 + 21 * recoil,
		-16 - 30 * recoil - 28 * counter
	)
	pose(
		"RightShoulder",
		12 + 65 * air + 18 * dive - 32 * recoil + 40 * brace + 42 * counter + 73 * triumph,
		14,
		13 + 42 * recoil + 32 * triumph
	)
	pose("LeftHip", 13 + 49 * air + 35 * dive + 40 * brace - 12 * recoil + 28 * step, -6, -8 - 9 * step)
	pose("RightHip", -12 - 35 * air - 18 * dive - 24 * brace + 12 * recoil - 28 * step, 8, 9 + 9 * step)
end

function Actors.Sealkeeper(parent: Instance)
	local template = ReplicatedStorage:WaitForChild("SealkeeperStage", 6)
	if not (template and template:IsA("Model")) then
		return nil
	end
	local model = template:Clone()
	model.Name = "StageSealkeeper"
	local root = model:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		root.Anchored = true
	end
	local offset = centreOffset(model)
	model.Parent = parent

	local skeleton = stageSkeleton(model)
	local arm = model:FindFirstChild("Left Arm")
	local shield = model:FindFirstChild("SealShieldBoss", true) or model:FindFirstChild("SealShieldFace", true)
	local plateMount = if arm and shield
		then arm.CFrame:ToObjectSpace(shield.CFrame) * CFrame.new(shield.Size.X * 0.5, 0, 0) * CFrame.Angles(
			0,
			-math.pi / 2,
			0
		)
		else CFrame.identity
	local hidden = false
	local actor = { Model = model }

	function actor.Step(centre: CFrame, _now: number, _dt: number, scene: number?)
		if hidden then
			return
		end
		local _, lift = footwork(scene)
		model:PivotTo(centre * offset:Inverse() + Vector3.new(0, lift * 0.45, 0))
		skeleton.Apply(scene, 1, guardianDuel)
	end

	-- Both thrown seals and intercepted blows use the raised disc on the left arm.
	function actor.Socket(_name: string): CFrame?
		return if arm then skeleton.Frame(arm) * plateMount else nil
	end

	function actor.Hide(value: boolean)
		if hidden ~= value then
			hidden = value
			model.Parent = if value then nil else parent
		end
	end

	function actor.Cut() end

	function actor.Destroy()
		skeleton.Destroy()
		model:Destroy()
	end

	return actor
end

return Actors
