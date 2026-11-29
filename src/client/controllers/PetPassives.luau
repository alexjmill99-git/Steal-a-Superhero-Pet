-- Runs after the rig's pose has been published. The travelling root excludes idle bob and stride.
local Players = game:GetService("Players")
local Catalog = require(game.ReplicatedStorage.Shared.Pets.PetPassiveCatalog)
local Settings = require(script.Parent.Parent.feedback.Settings)
local CollectionService = game:GetService("CollectionService")
local Passives = {}
local cutoff = 92
local cell = Vector2.new(128, 128)
local directions = {
	top = Vector3.yAxis,
	back = Vector3.zAxis,
	front = -Vector3.zAxis,
	left = -Vector3.xAxis,
	right = Vector3.xAxis,
	mid = Vector3.zero,
}

local warnings, nextWarningRead = {}, 0
local function nearWarning(position, now)
	if now >= nextWarningRead then
		table.clear(warnings)
		-- One read per client, shared by the entire pen/team.
		for _, part in CollectionService:GetTagged("EchowingCombatWarning") do
			if part:IsA("BasePart") then
				table.insert(warnings, { part.Position, math.max(part.Size.X, part.Size.Z) * 0.5 + 7 })
			end
		end
		nextWarningRead = now + 0.08
	end
	for _, warning in warnings do
		if (position - warning[1]).Magnitude < warning[2] then
			return true
		end
	end
	return false
end

-- Choose the extremal named piece in rest space. Store the point in that piece's
-- local coordinates, so even a wing folded across the body keeps the same socket.
local function anchor(art, pivot, group, name, edge, side, socketName)
	local folder = art:FindFirstChild(group)
	if not folder then
		return nil
	end
	local axis = pivot:VectorToWorldSpace(if edge == "out" then Vector3.xAxis * side else directions[edge])
	local chosen, point, best = nil, nil, -math.huge
	for _, part in folder:GetChildren() do
		if part.Name == name and part:IsA("BasePart") then
			local unit = part.CFrame:VectorToObjectSpace(axis)
			local half = part.Size * 0.5
			local divisor = math.max(math.abs(unit.X) / half.X, math.abs(unit.Y) / half.Y, math.abs(unit.Z) / half.Z)
			local offset = if divisor > 0 then unit / divisor else Vector3.zero
			local p = part.CFrame:PointToWorldSpace(offset)
			local extent = p:Dot(axis)
			if extent > best then
				chosen, point, best = part, offset, extent
			end
		end
	end
	if chosen then
		local socket = Instance.new("Attachment")
		socket.Name = socketName
		socket.Position = point
		socket.Parent = chosen
		return socket
	end
	return nil
end

local function sockets(model, spec, layer)
	local out = {}
	local art = model:FindFirstChild("BlockArt")
	if not art or spec == "" then
		return out
	end
	for _, descriptor in string.split(spec, ",") do
		local group, name, edge = descriptor:match("^([^/]+)/([^@]+)@(%w+)$")
		local paired = group:sub(-1) == "*" or edge == "pair"
		for i = 1, if paired then 2 else 1 do
			local side = if i == 2 then 1 else -1
			local limb = group:gsub("%*", if side == -1 then "L" else "R")
			local at = if edge == "pair" then (if side == -1 then "left" else "right") else edge
			local sock = anchor(art, model:GetPivot(), limb, name, at, side, layer .. tostring(#out + 1))
			if sock then
				table.insert(out, sock)
			end
		end
	end
	return out
end

function Passives.bind(model, id, seed, worldRoot)
	local style = Catalog.species[id]
	if not style or style.aura == "" then
		return nil
	end
	local idle, wake = sockets(model, style.aura, "PassiveAura"), sockets(model, style.trail, "PassiveTrail")
	local body = model.BlockArt:FindFirstChild("Body")
	local torso = body and body:FindFirstChild("Torso Core")
	if not torso and body then
		local volume = 0
		for _, p in body:GetChildren() do
			if p:IsA("BasePart") and p.Size.X * p.Size.Y * p.Size.Z > volume then
				volume, torso = p.Size.X * p.Size.Y * p.Size.Z, p
			end
		end
	end
	local length = if torso then math.max(torso.Size.X, torso.Size.Z) else 1
	local folder = Instance.new("Folder")
	folder.Name, folder.Parent = "PetPassives", model
	local marks = Instance.new("Folder")
	marks.Name, marks.Parent = id .. " Passive Marks", worldRoot or workspace.Terrain
	folder.Destroying:Once(function()
		marks:Destroy()
	end)
	return {
		id = id,
		style = style,
		idle = idle,
		wake = wake,
		folder = folder,
		torso = length,
		worldMarks = marks,
		phase = (seed or 0) % 1,
		images = {},
		accents = {},
		marks = {},
		pool = {},
		previous = {},
		travel = 0,
		carry = 0,
		sequence = 0,
	}
end

local function billboard(s, adornee, label)
	local gui = Instance.new("BillboardGui")
	gui.Name = label
	gui.Adornee = adornee
	gui.MaxDistance = cutoff
	gui.Size = UDim2.fromScale(1, 1)
	gui.LightInfluence, gui.AlwaysOnTop = 0, false
	gui.Parent = s.folder
	local image = Instance.new("ImageLabel")
	image.Name = "Niagara"
	image.Size = UDim2.fromScale(1, 1)
	image.BackgroundTransparency = 1
	image.Image, image.ImageRectSize = s.style.sheet, cell
	image.Parent = gui
	return { gui = gui, image = image }
end

local function frame(s, sprite, isTrail, n, lane)
	local paired = s.id == "L03"
	local x = if paired and lane == 2 then 64 else 0
	if sprite.frame == n and sprite.column == x then
		return
	end
	sprite.frame, sprite.column = n, x
	sprite.image.ImageRectSize = if paired then Vector2.new(64, 128) else cell
	sprite.image.ImageRectOffset =
		Vector2.new((if isTrail then 512 else 0) + n % 4 * 128 + x, s.style.row + math.floor(n / 4) * 128)
end

local function releaseMark(s, i, discard)
	local mark = table.remove(s.marks, i)
	mark.gui.Enabled = false
	if discard then
		mark.gui:Destroy()
		mark.part:Destroy()
	else
		table.insert(s.pool, mark)
	end
end

local function reset(s, discard)
	for i = #s.marks, 1, -1 do
		releaseMark(s, i, discard)
	end
	if discard then
		for _, mark in s.pool do
			mark.gui:Destroy()
			mark.part:Destroy()
		end
		table.clear(s.pool)
	end
	table.clear(s.previous)
	s.carry, s.travel, s.sequence = 0, 0, 0
end

local function plant(s, point, tangent, born, distance, width, lane)
	local mark = table.remove(s.pool)
	if not mark then
		local part = Instance.new("Part")
		part.Name = "WorldMark"
		part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
		part.Size, part.Transparency = Vector3.one * 0.04, 1
		part.Parent = s.worldMarks
		mark = billboard(s, part, "Wake")
		mark.part = part
	end
	mark.born, mark.distance, mark.tangent, mark.lane = born, distance, tangent, lane
	mark.frame = nil
	mark.image.ImageColor3 = Color3.new(1, 1, 1)
	mark.part.Position = point
	mark.gui.Size = UDim2.fromScale(width, width)
	mark.gui.Enabled = true
	table.insert(s.marks, mark)
	return mark
end

local function crossing(s, point, from, lane)
	local direction = point - from
	local squared = direction:Dot(direction)
	if squared < 0.0001 then
		return nil
	end
	for i = #s.marks, 1, -1 do
		local m = s.marks[i]
		if m.lane ~= lane and m.lane ~= 0 then
			local other = m.part.Position
			local nearest = from + direction * math.clamp((other - from):Dot(direction) / squared, 0, 1)
			if (nearest - other).Magnitude < s.torso * 0.12 then
				return nearest:Lerp(other, 0.5)
			end
		end
	end
	return nil
end

function Passives.step(s, root, moving, role, penSlot, snap, casting, owner, now, dt, previewCamera)
	if not s then
		return
	end
	local cam = previewCamera or workspace.CurrentCamera
	local remote = owner ~= Players.LocalPlayer
	local far = if cam then (cam.CFrame.Position - root.Position).Magnitude else math.huge
	local visible = far < cutoff and not (remote and Settings.Get("SettingOthersCosmetics") == false)
	local reduced = Settings.Quality() == 1 or (remote and far > 44)
	local delta = if s.root then (root.Position - s.root).Magnitude else 0
	local transferred = role ~= s.role or penSlot ~= s.slot
	if snap or transferred or reduced ~= s.reduced or delta > math.max(6, s.torso * 1.8) or not visible then
		reset(s, not visible)
		delta = 0
	end
	s.role, s.slot, s.reduced, s.root = role, penSlot, reduced, root.Position
	for _, sprite in s.images do
		sprite.gui.Enabled = visible
	end
	for _, sprite in s.accents do
		sprite.gui.Enabled = visible and not reduced
	end
	if not visible then
		return
	end
	local band = s.style.band
	local rank = band.rank
	local cycle = (now * 0.25 + s.phase) % 1
	local limit = band.reach * s.torso * (if reduced then 0.5 else 1)
	local life = band.life * (if reduced then 0.5 else 1)
	local quiet = casting or (not previewCamera and nearWarning(root.Position, os.clock()))
	s.strength = (s.strength or 1) + ((if quiet then 0.19 else 1) - (s.strength or 1)) * math.min(dt * 15, 1)
	for i, socket in s.idle do
		local sprite = s.images[i]
		if not sprite then
			sprite = billboard(s, socket, "IdleAura")
			s.images[i] = sprite
		end
		local pulse = (cycle + (i - 1) * 0.15) % 1
		local subtle = if rank <= 2 then (0.18 + 0.60 * math.max(0, 1 - math.abs(pulse - 0.55) * 5)) else 1
		local width = s.torso * (0.21 + rank * 0.052) * (if reduced then 0.88 else 1)
		sprite.gui.Size = UDim2.fromScale(width, width)
		local side = if i % 2 == 0 then 1 else -1
		local lift = if s.id == "L03" then 0.31 elseif s.id == "L02" then 0.22 elseif s.id == "F01" then 0.20 else 0.12
		local sway = if rank >= 4 and not reduced then math.sin(pulse * math.pi * 2) * 0.038 else 0
		local lateral = if s.id == "F01" then 0.27 elseif s.id == "L03" then 0.12 elseif s.id == "L02" then 0.085 else 0
		sprite.gui.StudsOffsetWorldSpace = Vector3.yAxis * (width * lift)
			+ root.RightVector * ((lateral + sway) * width * side)
		if s.id == "F01" then
			sprite.gui.StudsOffsetWorldSpace -= root.LookVector * (width * 0.15)
		end
		sprite.image.ImageTransparency = 1 - s.strength * subtle * 0.94
		frame(s, sprite, false, if reduced then 4 else math.floor(pulse * 16), i)
		-- A second plane peeks out from behind the posed contour. Phase separation and
		-- the height of the return beat increase from Legendary through Ancient.
		if rank >= 5 and not reduced and s.id ~= "L03" then
			local echo = s.accents[i]
			if not echo then
				echo = billboard(s, socket, "AuraAccent")
				s.accents[i] = echo
			end
			local beat = (pulse + 0.12 + 0.027 * (rank - 5)) % 1
			local liftBeat = 0.5 - 0.5 * math.cos(beat * math.pi * 2)
			local extent = 0.14 + 0.022 * (rank - 5)
			echo.gui.StudsOffsetWorldSpace = sprite.gui.StudsOffsetWorldSpace
				+ root.RightVector * (side * extent * width * math.cos(beat * math.pi * 2))
				- root.LookVector * extent * width
				+ Vector3.yAxis * (width * extent * liftBeat)
			echo.gui.Size = UDim2.fromScale(width * 0.65, width * 0.65)
			echo.image.ImageTransparency = 1 - s.strength * (0.22 + 0.18 * liftBeat)
			frame(s, echo, false, math.floor(beat * 16), i)
		end
	end
	local stride = if moving and delta > 0.0001 then delta else 0
	local gap = if rank <= 2
		then s.torso * (if rank == 1 then 0.48 else 0.32)
		else limit / (if reduced then 2.1 else 3 + rank * 0.38)
	local travel = s.travel
	s.travel += stride
	-- Interpolate the posed endpoints only between consecutive samples. Old marks never follow a joint.
	local nextAt = gap - s.carry
	while nextAt <= stride do
		local f = nextAt / stride
		s.sequence += 1
		for i, socket in s.wake do
			local old = s.previous[i]
			local chosen = if rank <= 2 or reduced then (s.sequence - 1) % #s.wake + 1 == i else true
			if chosen and old then
				local pos = socket.WorldPosition
				local tangent = pos - old
				if tangent.Magnitude > 0.0001 then
					local width = math.min(s.torso * (0.20 + 0.04 * rank), math.max(gap * 1.75, limit * 0.62))
					local point = old:Lerp(pos, f)
					if s.id == "L03" and not reduced and (not s.lastKnot or now - s.lastKnot > life * 0.4) then
						local knot = crossing(s, point, old, i)
						if knot then
							local dot = plant(s, knot, Vector3.yAxis, now, travel + nextAt, width * 0.48, 0)
							dot.image.ImageColor3 = Color3.fromRGB(190, 141, 255)
							s.lastKnot = now
						end
					end
					plant(s, point, tangent.Unit, now - (1 - f) * dt, travel + nextAt, width, i)
				end
			end
		end
		nextAt += gap
	end
	s.carry = (s.carry + stride) % gap
	for i, socket in s.wake do
		s.previous[i] = socket.WorldPosition
	end
	for i = #s.marks, 1, -1 do
		local mark = s.marks[i]
		local tail = math.max((now - mark.born) / life, (s.travel - mark.distance) / limit)
		if tail >= 1 then
			releaseMark(s, i, false)
		else
			local view = cam.CFrame:VectorToObjectSpace(mark.tangent)
			mark.image.Rotation = if mark.lane == 0 then 0 else math.deg(math.atan2(-view.Y, view.X))
			mark.image.ImageTransparency = 1 - s.strength * (1 - tail * tail) * 0.89
			frame(
				s,
				mark,
				mark.lane ~= 0,
				if reduced then 5 else math.min(15, math.floor(math.max(0, tail) * 16)),
				if mark.lane == 0 then 2 else mark.lane
			)
		end
	end
end

return Passives
