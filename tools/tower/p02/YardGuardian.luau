--!nonstrict
-- P02-07. A fitted YardCustodian display, separate from enemy simulation.
-- Pose works before parenting, in Edit and on the client. Play uses the same
-- sampler for review. No tag, target, proximity listener or automatic trigger.
local RunService = game:GetService("RunService")
local Yard = {}
Yard.Keys = table.freeze({ Sleep = "YardCustodian.Sleep.v1", Wake = "YardCustodian.Wake.v1" })
Yard.Duration = table.freeze({ Sleep = 4.8, Wake = 1.90 }) -- proposal: performance timing only

local cf = CFrame.new
local function degrees(x, y, z)
	return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
end

-- proposal: hip rise from seat (0..1), hip travel, ankle reach on floor
-- (fractions of joint-to-joint leg length), boot pitch, lateral stance (% of leg length). Then
-- chest and head XYZ, right and left shoulder pitch / spread / elbow.
-- The head finds the prize first. Rock back, catch weight on the right
-- glove, tuck the heels, drive up past ready and settle behind the plates.
-- stylua: ignore
local wake = {
 {0,0,0,.985,74,10,  12,-9,8, 13,12,7, 18,20,46, 12,23,38},
 {.15,0,0,.980,73,11, 11,-9,9,-22,16,0, 12,26,58, 18,27,41},
 {.36,0,-.03,.935,64,13, 19,-22,12,-19,13,-7, -28,64,39, 52,14,81},
 {.58,.08,.03,.71,36,20, 24,18,-9,-12,-13,5, 63,13,82, -10,78,44},
 {.82,.18,.10,.50,10,21, 30,12,-4, 10,-12,2, 51,9,77, 58,12,79},
 {1.05,.83,.39,.463,0,17, -10,0,0,-21,0,0, 15,86,12, 10,88,9},
 {1.25,.997,.46,.463,0,16, -16,-8,0,-29,8,0, 127,49,28, 137,55,26},
 {1.50,.80,.46,.463,0,15, 17,12,-6,-3,-14,2, 57,13,75, 39,12,80},
 {1.72,.94,.45,.463,0,15, 2,18,-4, 3,-8,-9, 6,42,40, 40,13,43},
 {1.90,.96,.45,.463,0,15, 6,-12,3,-6,12,-3, 36,21,61, 49,21,48},
}
local function slope(a, b, c, col)
	if not a or not c then
		return 0
	end
	local l = (b[col] - a[col]) / (b[1] - a[1])
	local r = (c[col] - b[col]) / (c[1] - b[1])
	return if l * r > 0 then 2 * l * r / (l + r) else 0
end

local function sample(clip, t)
	if clip == "Sleep" then
		local p = table.clone(wake[1])
		local angle = t * math.pi * 2 / Yard.Duration.Sleep
		local breath = (1 - math.cos(angle + 0.21 * math.sin(angle))) * 0.5
		local nod = math.max(0, -math.sin(angle)) ^ 8
		p[8] += 7 * math.sin(angle)
		p[11] -= 6 * math.sin(angle)
		p[14] += breath * 9
		p[17] += breath * 7
		p[7] += 5.2 * breath
		p[9] += 1.6 * breath
		p[10] += 2 * breath - 4.5 * nod
		p[12] -= nod * 2.5
		p[15] -= 4 * breath
		p[18] -= 3 * breath
		return p
	end
	assert(clip == "Wake", "Expected Sleep or Wake")
	-- Monotone Hermite interpolation carries velocity across intermediate
	-- keys without pushing a heel through the floor or overextending a knee.
	for i = 2, #wake do
		local a, b = wake[i - 1], wake[i]
		if t <= b[1] then
			local d = b[1] - a[1]
			local u = math.clamp((t - a[1]) / d, 0, 1)
			local p = { t }
			for j = 2, #a do
				local x = slope(wake[i - 2], a, b, j)
				local y = slope(a, b, wake[i + 1], j)
				p[j] = a[j] + (b[j] - a[j]) * u * u * (3 - 2 * u) + d * u * (1 - u) * ((1 - u) * x - u * y)
			end
			return p
		end
	end
	return wake[#wake]
end

-- Land a rotated rectangular boot exactly on its lowest edge. Solve the
-- thigh and shin angles from the fitted pivots. Feet lock from .94 onward.
local function legAngles(leg, hipY, travel, p, length)
	local pitch = math.rad(p[5])
	local gap = leg.sole * math.cos(pitch) + leg.heel * math.sin(pitch)
	local down = hipY - gap
	local reach = (p[4] - travel) * leg.length
	local forward = math.min(reach, math.sqrt(math.max(0, length ^ 2 - down ^ 2)))
	local d = math.sqrt(down ^ 2 + forward ^ 2)
	local a, b = length - leg.shin, leg.shin
	local flex = math.acos(math.clamp((d * d - a * a - b * b) / (2 * a * b), -1, 1))
	local hip = math.atan2(forward, down) + math.atan2(b * math.sin(flex), a + b * math.cos(flex))
	return hip, hip - flex, pitch
end

local function around(point, rotation)
	return cf(point) * rotation * cf(-point)
end

local function prepLeg(bind, pivot, side)
	local hip, knee, ankle = pivot[side .. "UpperLeg"], pivot[side .. "LowerLeg"], pivot[side .. "Foot"]
	local foot = bind[side .. "Foot"]
	local thigh, shin = (hip - knee).Magnitude, (knee - ankle).Magnitude
	return {
		thigh = thigh,
		shin = shin,
		length = thigh + shin,
		sole = ankle.Y - foot.at.Y + foot.part.Size.Y / 2,
		heel = foot.at.Z - ankle.Z + foot.part.Size.Z / 2,
	}
end

-- Use the original fitted bind pose, saved on the staged parts so another
-- client can scrub the model without knowing or rebuilding its catalog rig.
local displays = setmetatable({}, { __mode = "k" })
local function readDisplay(model)
	local bind, pivot, costume = {}, {}, {}
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			local carrier = part:GetAttribute("YardCarrier")
			local entry = { part = part, at = part:GetAttribute("YardBind"), carrier = carrier }
			if carrier then
				table.insert(costume, entry)
			elseif entry.at then
				bind[part.Name] = entry
				pivot[part.Name] = part:GetAttribute("YardPivot")
			end
		end
	end
	local leg = prepLeg(bind, pivot, "Right")
	local state = {
		bind = bind,
		pivot = pivot,
		costume = costume,
		leg = leg,
		seat = bind.RightUpperLeg.part.Size.Z * 0.54,
		floor = model:GetAttribute("YardFloor"),
	}
	displays[model] = state
	return state
end

-- Keep the last *rendered* local display sample, including interrupted breath.
-- Never hand a spectator, a second spawn or a late stream-in this pose.
local release
local pending = setmetatable({}, { __mode = "k" })
local function remember(_model, state)
	if state.clip ~= "Wake" or not RunService:IsClient() then
		return
	end
	local parts = {}
	for name, entry in state.bind do
		parts[name] = entry.part.CFrame
	end
	release = { at = workspace:GetServerTimeNow(), frames = parts }
end
function Yard.Receive(rig)
	local pose = release
	if not pose or workspace:GetServerTimeNow() - pose.at > 0.25 then
		return
	end
	release = nil
	local from = pose.frames
	from.HumanoidRootPart = rig.HumanoidRootPart.CFrame
	local offsets = {}
	for _, part in rig:GetDescendants() do
		if part:IsA("BasePart") then
			local carrier = part:GetAttribute("YardCarrier")
			if part.Name == "HelmetGauge" then
				carrier = "Head"
			end
			if part.Name == "Handle" then
				local w = part:FindFirstChildOfClass("Weld")
				if w and w.Part1 and w.Part0 then
					carrier = (if w.Part0 == part then w.Part1 else w.Part0).Name
				end
			end
			if carrier and from[carrier] then
				offsets[part] = from[carrier] * rig[carrier].CFrame:ToObjectSpace(part.CFrame)
			end
		end
	end
	-- Initialize before parenting. There is no bind-pose frame between the display and the view.
	for name, frame in from do
		local part = rig:FindFirstChild(name)
		if part and part:IsA("BasePart") and part ~= rig.PrimaryPart then
			part.CFrame = frame
		end
	end
	for part, frame in offsets do
		part.CFrame = frame
	end
	pending[rig] = pose
end
function Yard.Blend(rec, now)
	local pose = pending[rec.model]
	if not pose then
		return
	end
	pose.start = pose.start or now
	local u = math.clamp((now - pose.start) / 0.32, 0, 1)
	if u >= 1 then
		pending[rec.model] = nil
		return
	end
	u = u * u * (3 - 2 * u)
	local from = pose.frames
	from.HumanoidRootPart = rec.root.CFrame
	for _, j in rec.joints do
		local a, b = from[j.Part0.Name], from[j.Part1.Name]
		if a and b then
			local initial = (a * j.C0):ToObjectSpace(b * j.C1)
			j.Transform = initial:Lerp(j.Transform, u)
		end
	end
end
local function draw(model, p)
	local state = displays[model] or readDisplay(model)
	state.pose = p
	local face = model.Head:FindFirstChildOfClass("FaceControls")
	if face then
		local shut = if state.clip == "Sleep" then 1 else math.max(0, 1 - (p[1] or 0) / 0.16)
		if state.clip == "Wake" and p[2] > 0 then
			shut = 0
		end
		face.LeftEyeClosed = shut
		face.RightEyeClosed = shut
	end
	local bind, pivot, leg = state.bind, state.pivot, state.leg
	-- The thigh opens the stance while each shin tracks over a planted boot.
	local spread = math.asin(p[6] * 0.01 * leg.length / leg.thigh)
	local length = leg.thigh * math.cos(spread) + leg.shin
	local hipY = state.seat + p[2] * (length + leg.sole - state.seat)
	local base = state.floor * cf(0, hipY, -p[3] * leg.length)
	local chest = base * around(pivot.UpperTorso, degrees(p[7], p[8], p[9]))
	local frames = {
		LowerTorso = base,
		HumanoidRootPart = base,
		UpperTorso = chest,
		Head = chest * around(pivot.Head, degrees(p[10], p[11], p[12])),
	}
	local hip, shin, pitch = legAngles(leg, hipY, p[3], p, length)
	for s, side in { "Left", "Right" } do
		local sign = if s == 2 then 1 else -1
		local upper, lower, hand = side .. "UpperArm", side .. "LowerArm", side .. "Hand"
		local i = if s == 2 then 13 else 16
		frames[upper] = chest * around(pivot[upper], degrees(p[i], sign * 6, sign * p[i + 1]))
		frames[lower] = frames[upper] * around(pivot[lower], degrees(p[i + 2], sign * 9, 0))
		frames[hand] = frames[lower] * around(pivot[hand], degrees(-p[i + 2] * 0.23, 0, -sign * 6))

		local thigh, calf, boot = side .. "UpperLeg", side .. "LowerLeg", side .. "Foot"
		local outward = CFrame.Angles(0, 0, sign * spread)
		local inward = CFrame.Angles(0, 0, -sign * spread)
		frames[thigh] = base * around(pivot[thigh], CFrame.Angles(hip, 0, 0) * outward)
		frames[calf] = frames[thigh] * around(pivot[calf], inward * CFrame.Angles(shin - hip, 0, 0))
		frames[boot] = frames[calf]
			* around(pivot[boot], CFrame.Angles(-shin, 0, 0) * degrees(0, -sign * 10, 0) * CFrame.Angles(pitch, 0, 0))
	end
	for name, entry in bind do
		entry.part.CFrame = frames[name] * entry.at
	end
	for _, item in state.costume do
		item.part.CFrame = frames[item.carrier] * item.at
	end
	remember(model, state)
end

function Yard.Pose(model: Model, clip: string, seconds: number)
	draw(model, sample(clip, seconds))
	displays[model].clip = clip
end

local playing = setmetatable({}, { __mode = "k" })
function Yard.Play(model: Model, clip: string, began: number?)
	assert(Yard.Keys[clip], "Expected Sleep or Wake")
	if playing[model] then
		playing[model].stop()
	end
	local elapsed = if began then math.max(0, workspace:GetServerTimeNow() - began) else 0
	local connection
	local function stop()
		if connection then
			connection:Disconnect()
			connection = nil
			playing[model] = nil
		end
	end
	-- Preserve the live breath offset on an interrupt, including a mid-nod wake.
	local state = displays[model]
	local breath = clip == "Wake" and state and state.clip == "Sleep" and state.pose
	local function render()
		if breath and elapsed < wake[2][1] then
			local p = sample("Wake", elapsed)
			local u = elapsed / wake[2][1]
			for j = 7, #p do
				p[j] += (breath[j] - wake[1][j]) * (1 - u * u * (3 - 2 * u))
			end
			draw(model, p)
			state.clip = clip
		else
			Yard.Pose(model, clip, elapsed)
		end
	end
	render()
	connection = RunService.PreSimulation:Connect(function(dt)
		if not model.Parent then
			stop()
			return
		end
		elapsed = if began then math.max(elapsed, workspace:GetServerTimeNow() - began) else elapsed + dt
		render()
		if clip == "Wake" and elapsed >= Yard.Duration.Wake then
			stop()
		end
	end)
	playing[model] = { stop = stop }
	return stop
end

-- Both stock and catalog R15 have the same segment names. The catalog
-- uses paired attachments. The offline fallback stores a local joint pivot.
local sockets = {
	Head = "Neck",
	UpperTorso = "Waist",
	RightUpperArm = "RightShoulder",
	RightLowerArm = "RightElbow",
	RightHand = "RightWrist",
	LeftUpperArm = "LeftShoulder",
	LeftLowerArm = "LeftElbow",
	LeftHand = "LeftWrist",
	RightUpperLeg = "RightHip",
	RightLowerLeg = "RightKnee",
	RightFoot = "RightAnkle",
	LeftUpperLeg = "LeftHip",
	LeftLowerLeg = "LeftKnee",
	LeftFoot = "LeftAnkle",
}
local function jointPosition(part)
	local socket = sockets[part.Name] and part:FindFirstChild(sockets[part.Name] .. "RigAttachment")
	if socket then
		return socket.WorldPosition
	end
	for _, joint in part:GetChildren() do
		if joint:IsA("Motor6D") and joint.Part1 == part then
			return part.CFrame:PointToWorldSpace(joint.C1.Position)
		elseif joint:IsA("AnimationConstraint") then
			local attachment = joint.Attachment1
			if attachment and attachment.Parent == part then
				return attachment.WorldPosition
			end
		end
	end
	return nil
end

local function carrierFor(handle, rig)
	local acc = handle:FindFirstAncestorOfClass("Accessory")
	if not acc then
		if handle.Name == "HelmetGauge" then
			return "Head"
		end
		return handle:GetAttribute("YardCarrier")
	end
	for _, target in acc:GetDescendants() do
		if target:IsA("Weld") then
			for _, part in { target.Part0, target.Part1 } do
				if part and part.Parent == rig then
					return part.Name
				end
			end
		elseif target:IsA("Attachment") then
			for _, part in rig:GetChildren() do
				if part:IsA("BasePart") and part:FindFirstChild(target.Name) then
					return part.Name
				end
			end
		end
	end
	error("No fitted carrier for " .. acc.Name)
end

-- Bright steel knuckles and cuffs stay with the posed forearms. Retain
-- the actual hat, gauge, work shirt and shoulder accessories.
local function sleeves(rig, fit)
	for _, side in { "Left", "Right" } do
		local forearm = rig[side .. "LowerArm"]
		local hand = rig[side .. "Hand"]
		hand.Color = Color3.fromRGB(184, 194, 211)
		hand.Material = Enum.Material.Metal
		for index, fraction in { 0, -0.38 } do
			local band = Instance.new("Part")
			band.Name = side .. (if index == 1 then "Vambrace" else "WristBand")
			local width = if index == 1 then 1.045 else 1.09
			band.Size = forearm.Size * Vector3.new(width, if index == 1 then 0.97 else 0.19, width)
			band.CFrame = forearm.CFrame * cf(0, fraction * forearm.Size.Y, 0)
			band.Color = if index == 1 then Color3.fromRGB(193, 205, 219) else Color3.fromRGB(100, 118, 141)
			band.Material = Enum.Material.Metal
			band:SetAttribute("YardCarrier", forearm.Name)
			if fit then
				fit(band, forearm)
			else
				band.Parent = rig
			end
		end
		-- The approval take has a dark plate over a bright steel wrist. Give that
		-- wrist a narrow safety stripe so it separates from a boot in side view.
		local stripe = Instance.new("Part")
		stripe.Name = side .. "CuffReflector"
		stripe.Size = forearm.Size * Vector3.new(1.105, 0.081, 1.105)
		stripe.CFrame = forearm.CFrame * cf(0, -0.366 * forearm.Size.Y, 0)
		stripe.Color = Color3.fromHex("FFAD24")
		stripe.Material = Enum.Material.SmoothPlastic
		stripe.CastShadow = false
		stripe:SetAttribute("YardCarrier", forearm.Name)
		if fit then
			fit(stripe, forearm)
		else
			stripe.Parent = rig
		end
	end
	local gauge = rig:FindFirstChild("HelmetGauge")
	if not gauge then
		return
	end
	local unit = gauge.Size.Y
	local function dial(name, size, offset, color, round)
		local part = Instance.new("Part")
		part.Name = name
		if round then
			part.Shape = Enum.PartType.Cylinder
		end
		part.Size = size * unit
		part.Color = Color3.fromHex(color)
		part.Material = Enum.Material.SmoothPlastic
		part.CastShadow = false
		part.CFrame = gauge.CFrame * offset
		part:SetAttribute("YardCarrier", "Head")
		if fit then
			fit(part, rig.Head)
		else
			part.Parent = rig
		end
	end
	dial("GaugeFace", Vector3.new(0.04, 0.82, 0.82), cf(0.115 * unit, 0, 0), "16263A", true)
	for i = -2, 2 do
		local angle = math.rad(i * 34)
		dial(
			"GaugeTick",
			Vector3.new(0.022, 0.1, 0.047),
			CFrame.Angles(angle, 0, 0) * cf(0.145 * unit, 0.31 * unit, 0),
			if i == 2 then "FF6733" else "FFEB99",
			false
		)
	end
	dial(
		"GaugeNeedle",
		Vector3.new(0.038, 0.35, 0.061),
		CFrame.Angles(0.48, 0, 0) * cf(0.16 * unit, 0.1 * unit, 0),
		"FFC546",
		false
	)
end

-- P02 workwear now follows the posed limbs of a local combat clone.
-- Attach before PersonalEnemies indexes transparency so ghosts fade too.
function Yard.Dress(rig: Model, key: string, master: Model?)
	local function fit(part, carrier)
		part.Anchored = false
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.Massless = true
		part:SetAttribute("EnemyCostume", true)
		local weld = Instance.new("WeldConstraint")
		weld.Name = "CostumeWeld"
		weld.Part0, weld.Part1 = carrier, part
		weld.Parent = part
		part.Parent = rig
	end
	if key == "YardCustodian" then
		sleeves(rig, fit)
		return
	elseif key ~= "Pusher" and key ~= "Charger" and key ~= "Sweeper" then
		return
	end
	local hat = master and master:FindFirstChild("Meshes/HardHatAccessory")
	local handle = hat and hat:FindFirstChild("Handle")
	if handle and handle:IsA("MeshPart") then
		local helmet = handle:Clone()
		helmet:ClearAllChildren()
		helmet.Name = "HardHat"
		local ratio = rig.Head.Size.Y / master.Head.Size.Y * 1.12
		local offset = master.Head.CFrame:ToObjectSpace(handle.CFrame)
		helmet.CFrame = rig.Head.CFrame * cf(offset.Position * ratio) * offset.Rotation
		helmet.Size *= ratio
		helmet.TextureID = ""
		helmet.Color = Color3.fromHex(if key == "Charger" then "F8FBFF" else "FFB11D")
		fit(helmet, rig.Head)
	end
	for _, arm in { rig.LeftLowerArm, rig.RightLowerArm } do
		local function cuff(name, scale, height, color)
			local part = Instance.new("Part")
			part.Name = name
			part.Size = arm.Size * scale
			part.CFrame = arm.CFrame * cf(0, height, 0)
			part.Material = Enum.Material.SmoothPlastic
			part.Color = Color3.fromHex(color)
			part.CastShadow = false
			fit(part, arm)
		end
		cuff("Glove", Vector3.new(1.07, 0.85, 1.07), -0.17, "172F53")
		cuff("Reflector", Vector3.new(1.08, 0.14, 1.08), 0.15, "E2A344")
	end
end

-- Pass a fresh, unparented EnemyRigs.Build("YardCustodian") clone.
-- floor is an upright world frame below the seated hips, -Z faces forward.
function Yard.Stage(rig: Model, floor: CFrame, parent: Instance): Model
	assert(
		rig.Parent == nil and rig:GetAttribute("EnemyTemplate") == "YardCustodian",
		"Stage requires a fresh YardCustodian clone"
	)
	local hull = rig:FindFirstChild("EnemyQueryHull")
	if hull then
		hull:Destroy()
	end
	rig.Name = "SleepingCustodian"
	rig:SetAttribute("EnemyTemplate", nil)
	rig:SetAttribute("YardFloor", floor)
	rig:SetAttribute("SleepKey", Yard.Keys.Sleep)
	rig:SetAttribute("WakeKey", Yard.Keys.Wake)
	rig.Humanoid.EvaluateStateMachine = false
	sleeves(rig)
	local hip = assert(jointPosition(rig.RightUpperLeg), "Missing right hip")
	local origin = cf((hip + assert(jointPosition(rig.LeftUpperLeg), "Missing left hip")) * 0.5)
	for _, item in rig:GetDescendants() do
		if item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide = false
			item.CanTouch = false
			item.CanQuery = false
			item:SetAttribute("YardBind", origin:ToObjectSpace(item.CFrame))
			local carrier = carrierFor(item, rig)
			if carrier then
				item:SetAttribute("YardCarrier", carrier)
			elseif item.Name ~= "HumanoidRootPart" and item.Name ~= "LowerTorso" then
				local point = assert(jointPosition(item), "Missing pivot for " .. item.Name)
				item:SetAttribute("YardPivot", origin:PointToObjectSpace(point))
			end
		elseif item:IsA("JointInstance") or item:IsA("Constraint") then
			item.Enabled = false
		end
	end
	Yard.Pose(rig, "Sleep", 0)
	rig.Parent = parent
	return rig
end

return table.freeze(Yard)
