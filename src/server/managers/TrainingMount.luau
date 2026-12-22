-- The server owns both the mounted character and the Power clock.
local Progression = require(game:GetService("ReplicatedStorage").Shared.Progression)
local TrainingMount = {}
local lift = Instance.new("Animation")
lift.AnimationId = "rbxassetid://84953819292231" -- Group 4515569, tools/cinematic/author_deadlift.py

function TrainingMount.Stop(session)
	local training = session.training
	if not training then
		return
	end
	session.training = nil
	for _, connection in training.connections do
		connection:Disconnect()
	end
	if training.track then
		training.track:Stop(0.08)
		training.track:Destroy()
	end
	for _, object in training.constraints do
		object:Destroy()
	end
	if training.humanoid.Parent then
		training.humanoid.AutoRotate = training.autoRotate
		training.humanoid.WalkSpeed = Progression.WalkSpeed(session.state)
	end
	session.player:SetAttribute("BatTraining", false)
	session.player:SetAttribute("LiftStartedAt", nil)
end

function TrainingMount.Start(session, deck)
	if session.training then
		return true
	end
	local player = session.player
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if
		not deck
		or not deck:IsA("BasePart")
		or not root
		or not root:IsA("BasePart")
		or not humanoid
		or humanoid.Health <= 0
		or humanoid.Sit
		or root.Anchored
	then
		return false
	end
	local standHeight = humanoid.HipHeight + root.Size.Y / 2
	if humanoid.RigType == Enum.HumanoidRigType.R6 then
		local leg = character:FindFirstChild("Left Leg")
		standHeight += if leg then leg.Size.Y else 2
	end
	-- Authored mat and bar coordinates from blender_training_assets.py, facing into the pen.
	local pose = deck.CFrame * CFrame.new(0, deck.Size.Y / 2 + standHeight, -1.34) * CFrame.Angles(0, math.pi, 0)
	local training = {
		character = character,
		humanoid = humanoid,
		autoRotate = humanoid.AutoRotate,
		connections = {},
		constraints = {},
		nextTick = os.clock(),
	}
	session.training = training
	humanoid.AutoRotate = false
	humanoid.WalkSpeed = 0
	root.CFrame = pose
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	local attachment = Instance.new("Attachment")
	attachment.Name = "TrainingGrip"
	attachment.Parent = root
	local position = Instance.new("AlignPosition")
	position.Mode = Enum.PositionAlignmentMode.OneAttachment
	position.Attachment0 = attachment
	position.Position = pose.Position
	position.ApplyAtCenterOfMass = true
	-- Hold laterally. Gravity and jump stay with the Humanoid.
	position.ForceLimitMode = Enum.ForceLimitMode.PerAxis
	position.MaxAxesForce = Vector3.new(1, 0, 1) * root.AssemblyMass * 600
	position.MaxVelocity = 10
	position.Responsiveness = 35
	position.Parent = root
	local orientation = Instance.new("AlignOrientation")
	orientation.Mode = Enum.OrientationAlignmentMode.OneAttachment
	orientation.Attachment0 = attachment
	orientation.CFrame = pose.Rotation
	orientation.MaxTorque = root.AssemblyMass * 2000
	orientation.Responsiveness = 35
	orientation.Parent = root
	training.constraints = { orientation, position, attachment }
	local function stop()
		if session.training == training then
			TrainingMount.Stop(session)
		end
	end
	training.connections = {
		humanoid.Died:Connect(stop),
		humanoid.Jumping:Connect(function(active)
			if active then
				stop()
			end
		end),
		player.CharacterRemoving:Connect(stop),
		deck.Destroying:Connect(stop),
	}
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = humanoid
	end
	player:SetAttribute("LiftStartedAt", workspace:GetServerTimeNow())
	player:SetAttribute("BatTraining", true)
	if humanoid.RigType == Enum.HumanoidRigType.R15 then
		task.defer(function()
			if session.training ~= training then
				return
			end
			local ok, track = pcall(animator.LoadAnimation, animator, lift)
			if not ok then
				warn("Deadlift animation unavailable", track)
				return
			end
			if session.training ~= training then
				track:Destroy()
				return
			end
			training.track = track
			track.Priority = Enum.AnimationPriority.Action3
			track.Looped = true
			-- One second of authored motion covers four 0.25 s grants (Fresh 00:55.9–00:59.9).
			track:Play(0.08, 1, 1 / (4 * Progression.Station.Interval))
		end)
	end
	return true
end

return TrainingMount
