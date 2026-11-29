-- VFX mesh kit review board (pet ability overhaul, package 3). Studio only, private duplicates.
-- Load as a ModuleScript (for example ReplicatedStorage.VfxMeshKitReviewBoard) and call Build().
--   Board.Build()                         Edit mode: meshes loaded with InsertService from the kit models
--   Board.Build({ pool = VfxMeshPool })   Play client: every mesh is served by the client pool as one
--                                         Full-quality cast ("test-board"), so the board proves the pool
-- Every kit mesh stands at a hero size from the design's scale table beside a 5-stud R15 avatar, with
-- its outline shell, in an energy material (or neutral studded brick for the brick pieces, each placed
-- beside or labelled with the energy shape it stands in for).
-- Labels are stud-sized BillboardGuis with zero pixel offsets, no distance enlargement and an explicit
-- MaxDistance (AGENTS.md world-space UI rules). They adorn their own anchor parts, never pooled parts.
local InsertService = game:GetService("InsertService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local MeshKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Vfx"):WaitForChild("MeshKit"))

local Board = {}

Board.Origin = Vector3.new(3000, 200, 0)
Board.CastId = "test-board"
-- Review-board tile label: read which mesh a tile holds from the walkway in front of its row.
Board.LabelMaxDistance = 160
Board.LabelSize = Vector2.new(18, 3.2) -- studs
local OUTLINE = Color3.fromRGB(16, 12, 26)
local NEUTRAL = Color3.fromRGB(200, 200, 204)
local GREY = Color3.fromRGB(190, 190, 190)
local R = math.rad

-- slot = scale-table slot the size represents; extent/axis or size; rot; lift above the floor.
-- brickFor names the energy shapes a studded brick piece replaces when the move summons an object.
Board.Spec = {
	CrescentThin = { slot = "M1 finisher", extent = 14, axis = "X", lift = 5, color = Color3.fromRGB(140, 230, 255) },
	CrescentThick = { slot = "F", extent = 24, axis = "X", lift = 5, color = Color3.fromRGB(120, 200, 255) },
	CrescentNested = { slot = "E", extent = 26, axis = "X", lift = 5, color = Color3.fromRGB(255, 210, 120) },
	WaveFront = { slot = "E", size = Vector3.new(32, 24, 12), color = Color3.fromRGB(110, 190, 255) },
	WaveCurl = { slot = "E wall", size = Vector3.new(34, 24, 16), color = Color3.fromRGB(90, 220, 230) },
	BladeSickle = { slot = "R", extent = 16, axis = "X", lift = 5, color = Color3.fromRGB(255, 225, 120) },
	ClawCut3 = { slot = "F", extent = 14, axis = "Y", lift = 2, color = Color3.fromRGB(235, 240, 255) },
	CutX = { slot = "M1 finisher", extent = 12, axis = "Y", lift = 2, color = Color3.fromRGB(255, 255, 255) },
	CutLine = { slot = "RUSH lane", extent = 40, axis = "X", lift = 4, color = Color3.fromRGB(230, 240, 255) },
	ConeShock = { slot = "E", extent = 24, axis = "Y", color = Color3.fromRGB(215, 230, 255) },
	ConeRings = { slot = "M1", extent = 14, axis = "Y", color = Color3.fromRGB(160, 120, 255) },
	ConeSpeed = { slot = "F", extent = 18, axis = "Y", color = Color3.fromRGB(190, 255, 160) },
	BeamCylinder = { slot = "E beam", size = Vector3.new(10, 70, 10), rot = CFrame.Angles(0, 0, R(-90)), lift = 4, color = Color3.fromRGB(255, 120, 90) },
	RingTorus = { slot = "tunnel ring", extent = 14, axis = "X", rot = CFrame.Angles(R(90), 0, 0), lift = 1, color = Color3.fromRGB(255, 160, 220) },
	FunnelTornado = { slot = "E", extent = 26, axis = "Y", color = Color3.fromRGB(150, 235, 255) },
	FunnelBands = { slot = "E (nest)", extent = 26, axis = "Y", color = Color3.fromRGB(230, 250, 255) },
	HelixRibbon = { slot = "E", extent = 24, axis = "Y", color = Color3.fromRGB(120, 255, 210) },
	HelixCoil = { slot = "R", extent = 20, axis = "Y", color = Color3.fromRGB(255, 170, 70) },
	DomeHex = { slot = "R dome", extent = 32, axis = "X", color = Color3.fromRGB(110, 210, 255) },
	DomeSmooth = { slot = "R dome", extent = 32, axis = "X", material = Enum.Material.ForceField, outline = "highlight", color = Color3.fromRGB(200, 170, 255) },
	DomeScallop = { slot = "R dome", extent = 28, axis = "X", color = Color3.fromRGB(190, 230, 170) },
	SphereShell = { slot = "R orb", extent = 16, axis = "Max", lift = 2, color = Color3.fromRGB(255, 130, 100) },
	SphereHex = { slot = "R shell", extent = 16, axis = "Max", lift = 2, material = Enum.Material.Glass, color = Color3.fromRGB(150, 230, 255) },
	ShockDisc = { slot = "E ring", extent = 40, axis = "X", color = Color3.fromRGB(255, 255, 255) },
	RingWall = { slot = "Q ring wall", extent = 44, axis = "X", color = Color3.fromRGB(255, 160, 60) },
	DiscRipple = { slot = "R floor", extent = 36, axis = "X", color = Color3.fromRGB(150, 200, 255) },
	SpiralDisc = { slot = "R vortex", extent = 40, axis = "X", color = Color3.fromRGB(180, 120, 255) },
	SigilRing = { slot = "R sigil", extent = 36, axis = "X", color = Color3.fromRGB(255, 225, 110) },
	PillarColumn = { slot = "E pillar", extent = 40, axis = "Y", color = Color3.fromRGB(255, 120, 200) },
	SpikeCluster = { slot = "R fissure", extent = 20, axis = "Y", color = Color3.fromRGB(150, 240, 255) },
	SpikeSingle = { slot = "F spike", extent = 18, axis = "Y", color = Color3.fromRGB(210, 255, 240) },
	BoltStrip = { slot = "F bolt", extent = 32, axis = "Y", color = Color3.fromRGB(255, 240, 120) },
	BoltFork = { slot = "E bolt", extent = 32, axis = "Y", color = Color3.fromRGB(190, 220, 255) },
	WindLines = { slot = "aura", extent = 12, axis = "Y", color = Color3.fromRGB(220, 255, 240) },
	StreakSheaf = { slot = "RUSH", extent = 30, axis = "Z", lift = 4, color = Color3.fromRGB(240, 250, 255) },
	StarBurst = { slot = "contact", extent = 10, axis = "Max", lift = 3, color = Color3.fromRGB(255, 250, 200) },
	CrackPlane = { slot = "M1-E crack", extent = 16, axis = "Max", lift = 2, color = Color3.fromRGB(255, 80, 80) },
	ShardCluster = { slot = "R shatter", extent = 16, axis = "Max", lift = 2, material = Enum.Material.Glass, color = Color3.fromRGB(190, 240, 255) },
	Shard = { slot = "debris", extent = 8, axis = "Y", lift = 1, material = Enum.Material.Glass, color = Color3.fromRGB(190, 240, 255) },
	GlassPane = { slot = "Q pane", extent = 18, axis = "Y", material = Enum.Material.Glass, color = Color3.fromRGB(210, 235, 255) },
	FistGiant = { slot = "E fist", extent = 24, axis = "Z", lift = 2, color = Color3.fromRGB(255, 200, 90) },
	FeatherBlade = { slot = "M1", extent = 12, axis = "Y", color = Color3.fromRGB(255, 140, 60) },
	Tentacle = { slot = "Q (60%)", extent = 30, axis = "Y", color = Color3.fromRGB(150, 90, 255) },
	BrickStudSlab = { slot = "slab", extent = 18, axis = "X", brickFor = "GlassPane, thrown floor" },
	Brick2x4 = { slot = "brick", extent = 8, axis = "Z", brickFor = "constructs" },
	BrickPlate = { slot = "debris", extent = 4, axis = "X", brickFor = "Shard" },
	BrickChunk = { slot = "debris", extent = 6, axis = "X", brickFor = "ShardCluster" },
	StudCluster = { slot = "debris", extent = 4, axis = "X", brickFor = "StarBurst sprinkle" },
	BrickWall = { slot = "wall", extent = 24, axis = "X", brickFor = "WaveCurl wall" },
	CraterRim = { slot = "Q crater", extent = 44, axis = "X", brickFor = "ShockDisc" },
	HexColumns = { slot = "R fissure", extent = 20, axis = "Y", brickFor = "SpikeCluster, Pillar" },
	ChevronSlabs = { slot = "E fissure", extent = 30, axis = "X", brickFor = "CrackPlane" },
	FistGiantBrick = { slot = "E fist", extent = 24, axis = "Z", lift = 2, brickFor = "FistGiant" },
}

local ROWS = {
	{ "CrescentThin", "CrescentThick", "CrescentNested", "BladeSickle", "ClawCut3", "CutX", "CutLine", "StarBurst" },
	{ "WaveFront", "WaveCurl", "FeatherBlade", "Tentacle", "FistGiant", "FistGiantBrick", "GlassPane" },
	{ "ConeShock", "ConeRings", "ConeSpeed", "FunnelTornado", "FunnelBands", "HelixRibbon", "HelixCoil", "WindLines" },
	{ "DomeHex", "DomeSmooth", "DomeScallop", "SphereShell", "SphereHex", "BoltStrip", "BoltFork" },
	{ "ShockDisc", "RingWall", "DiscRipple", "SpiralDisc", "SigilRing", "RingTorus" },
	{ "PillarColumn", "SpikeCluster", "SpikeSingle", "CrackPlane", "ShardCluster", "Shard", "StreakSheaf", "BeamCylinder" },
	{ "BrickStudSlab", "Brick2x4", "BrickPlate", "BrickChunk", "StudCluster", "BrickWall", "CraterRim", "HexColumns", "ChevronSlabs" },
}
Board.Rows = ROWS

local function sizeFor(name, spec)
	return spec.size or MeshKit.SizeFor(name, spec.extent, spec.axis)
end

local function rotatedExtents(rot: CFrame, size: Vector3): Vector3
	local r, u, b = rot.RightVector, rot.UpVector, rot.LookVector
	local h = size / 2
	return Vector3.new(
		math.abs(r.X) * h.X + math.abs(u.X) * h.Y + math.abs(b.X) * h.Z,
		math.abs(r.Y) * h.X + math.abs(u.Y) * h.Y + math.abs(b.Y) * h.Z,
		math.abs(r.Z) * h.X + math.abs(u.Z) * h.Y + math.abs(b.Z) * h.Z
	)
end

local function setup(part: BasePart)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Locked = true
end

-- Stud-sized label on its own invisible anchor part.
local function label(parent: Instance, position: Vector3, text: string)
	local anchor = Instance.new("Part")
	anchor.Name = "LabelAnchor"
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Transparency = 1
	setup(anchor)
	anchor.CFrame = CFrame.new(position)
	anchor.Parent = parent
	local gui = Instance.new("BillboardGui")
	gui.Name = "Label"
	gui.Adornee = anchor
	gui.Size = UDim2.fromScale(Board.LabelSize.X, Board.LabelSize.Y) -- studs; pixel offsets stay zero
	gui.SizeOffset = Vector2.zero
	gui.StudsOffsetWorldSpace = Vector3.zero
	gui.ExtentsOffsetWorldSpace = Vector3.zero
	gui.MaxDistance = Board.LabelMaxDistance
	gui.LightInfluence = 0
	gui.AlwaysOnTop = false
	gui.ResetOnSpawn = false
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.TextScaled = true
	t.Font = Enum.Font.GothamBold
	t.TextColor3 = Color3.new(1, 1, 1)
	t.TextStrokeTransparency = 0.2
	t.Text = text
	t.Parent = gui
	gui.Parent = anchor
	return gui
end

local avatarTemplate
local function avatar(): Model
	if not avatarTemplate then
		local ok, rig = pcall(function()
			return Players:CreateHumanoidModelFromDescription(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R15)
		end)
		if not ok then
			-- Play client fallback: a script-free copy of the local character.
			local character = assert(Players.LocalPlayer and Players.LocalPlayer.Character, "no avatar source")
			character.Archivable = true
			rig = character:Clone()
			for _, d in rig:GetDescendants() do
				if d:IsA("LuaSourceContainer") or d:IsA("Sound") then
					d:Destroy()
				end
			end
		end
		for _, d in rig:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
			elseif d:IsA("Humanoid") then
				d.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			end
		end
		local _, size = rig:GetBoundingBox()
		rig:ScaleTo(rig:GetScale() * 5 / size.Y)
		rig.Name = "Avatar5"
		avatarTemplate = rig
	end
	return avatarTemplate:Clone()
end

local loaded = {}
local function parts(name: string)
	if not loaded[name] then
		local entry = assert(MeshKit.Get(name), name)
		local model = InsertService:LoadAsset(tonumber(entry.modelId))
		local e, o
		for _, d in model:GetDescendants() do
			if d:IsA("MeshPart") then
				if d.Name == name then
					e = d
				elseif d.Name == name .. "Outline" then
					o = d
				end
			end
		end
		e.Parent, o.Parent = nil, nil
		model:Destroy()
		loaded[name] = { e, o }
	end
	return loaded[name][1]:Clone(), loaded[name][2]:Clone()
end

local function look(name: string, spec)
	local entry = assert(MeshKit.Get(name), name)
	local material, color, transparency
	if entry.kind == "brick" then
		material = spec.material or Enum.Material.SmoothPlastic
		color = spec.color or NEUTRAL
		transparency = 0
	else
		material = spec.material or Enum.Material.Neon
		color = spec.color or Color3.new(1, 1, 1)
		transparency = if material == Enum.Material.Glass then 0.35 else 0
	end
	local outlineMode = if spec.outline ~= nil then spec.outline else entry.outlineDefault
	return material, color, transparency, outlineMode
end

Board.Handles = {}

-- Places one kit mesh with its outline (or highlight) so its rotated box sits `lift` above floorY.
-- With a pool the mesh comes from VfxMeshPool.Acquire; otherwise from the uploaded kit model.
function Board.Place(parent: Instance, name: string, x: number, z: number, floorY: number, opts, pool)
	local spec = opts or Board.Spec[name] or {}
	local size = sizeFor(name, spec)
	local rot = spec.rot or CFrame.identity
	local ext = rotatedExtents(rot, size)
	local cf = CFrame.new(x, floorY + (spec.lift or 0) + ext.Y, z) * rot
	local material, color, transparency, outlineMode = look(name, spec)
	if pool then
		-- The pool positions a mesh by its pivot; the board positions by the box centre.
		local h = pool.Acquire(name, {
			castId = Board.CastId,
			quality = "Full",
			lifetime = math.huge,
			material = material,
			color = color,
			transparency = transparency,
			outline = outlineMode,
			outlineColor = OUTLINE,
			size = size,
			cframe = cf * CFrame.new(MeshKit.PivotLocal(name, size)),
		})
		assert(h, "pool refused " .. name)
		table.insert(Board.Handles, h)
		return h.Part, size, ext
	end
	local e, o = parts(name)
	setup(e)
	setup(o)
	e.Size = size
	e.CFrame = cf
	e.PivotOffset = CFrame.new(MeshKit.PivotLocal(name, size))
	e.Material = material
	e.Color = color
	e.Transparency = transparency
	e.Parent = parent
	if outlineMode == true then
		local osize, offset = MeshKit.OutlineFrame(name, size)
		o.Size = osize
		o.CFrame = cf * CFrame.new(offset)
		o.Material = Enum.Material.SmoothPlastic
		o.Color = OUTLINE
		o.Parent = parent
	else
		o:Destroy()
		if outlineMode == "highlight" then
			local hl = Instance.new("Highlight")
			hl.Adornee = e
			hl.FillTransparency = 1
			hl.OutlineColor = OUTLINE
			hl.DepthMode = Enum.HighlightDepthMode.Occluded
			hl.Parent = e
		end
	end
	return e, size, ext
end

function Board.Clear(pool)
	local old = workspace:FindFirstChild("VfxMeshKitReview")
	if old then
		old:Destroy()
	end
	if pool then
		pool.ReleaseCast(Board.CastId)
	end
	table.clear(Board.Handles)
end

-- Builds the whole board. Returns a summary with each tile's centre for camera framing.
function Board.Build(options)
	assert(RunService:IsStudio(), "Studio only")
	local o = options or {}
	local pool = o.pool
	Board.Clear(pool)
	if pool then
		pool.Prewarm(nil, 0)
	end
	local root = Instance.new("Model")
	root.Name = "VfxMeshKitReview"
	local origin = o.origin or Board.Origin
	local floorY = origin.Y
	local tiles = {}
	local z = origin.Z
	local maxWidth = 0
	local rowsInfo = {}
	for r, row in ROWS do
		local x = origin.X
		local depth = 0
		local rowFolder = Instance.new("Folder")
		rowFolder.Name = string.format("Row%d", r)
		rowFolder.Parent = root
		local rowStart = x
		local rowHeight = 0
		for _, name in row do
			local spec = Board.Spec[name]
			local size = sizeFor(name, spec)
			local ext = rotatedExtents(spec.rot or CFrame.identity, size)
			local width = 2 * ext.X + 16
			local cx = x + 8 + ext.X
			local tile = Instance.new("Model")
			tile.Name = name
			tile.Parent = rowFolder
			Board.Place(tile, name, cx, z, floorY, spec, pool)
			local av = avatar()
			av.Parent = tile
			local box, avSize = av:GetBoundingBox()
			local target = Vector3.new(cx - ext.X - 4, floorY + avSize.Y / 2, z - ext.Z * 0.2)
			av:PivotTo(av:GetPivot() + (target - box.Position))
			local top = 2 * ext.Y + (spec.lift or 0)
			local entry = MeshKit.Get(name) :: any
			local text = string.format("%s  ·  %s  ·  %.0f x %.0f x %.0f", name, spec.slot, size.X, size.Y, size.Z)
			if spec.brickFor then
				text ..= "  ·  brick for " .. spec.brickFor
			elseif entry.symmetric then
				text ..= "  ·  spins"
			end
			label(tile, Vector3.new(cx, floorY + top + 3, z), text)
			tiles[name] = { centre = Vector3.new(cx, floorY + top / 2, z), extents = ext, top = top }
			x += width
			depth = math.max(depth, 2 * ext.Z)
			rowHeight = math.max(rowHeight, top)
		end
		rowsInfo[r] = { z = z, x0 = rowStart, x1 = x, height = rowHeight, depth = depth }
		maxWidth = math.max(maxWidth, x - origin.X)
		z += depth + 26
		if pool then
			task.wait()
		end
	end
	local floor = Instance.new("Part")
	floor.Name = "Floor"
	floor.Anchored = true
	floor.Locked = true
	floor.Material = Enum.Material.SmoothPlastic
	floor.Color = Color3.fromRGB(78, 82, 92)
	floor.Size = Vector3.new(maxWidth + 40, 1, z - origin.Z + 40)
	floor.CFrame = CFrame.new(origin.X + maxWidth / 2, floorY - 0.5, origin.Z + (z - origin.Z) / 2 - 30)
	floor.Parent = root
	root.Parent = workspace
	local count = 0
	for _ in tiles do
		count += 1
	end
	return {
		tiles = tiles,
		rows = rowsInfo,
		count = count,
		width = maxWidth,
		depth = z - origin.Z,
		pool = if pool then pool.Counters() else nil,
	}
end

local function boardMeshParts(): { MeshPart }
	local list = {}
	if #Board.Handles > 0 then
		for _, h in Board.Handles do
			table.insert(list, h.Part)
		end
		return list
	end
	local root = workspace:FindFirstChild("VfxMeshKitReview")
	if root then
		for _, d in root:GetDescendants() do
			if d:IsA("MeshPart") and not string.find(d.Name, "Outline$") then
				table.insert(list, d)
			end
		end
	end
	return list
end

-- Greyscale pass for the contact sheet: neutral clay everywhere, outlines kept dark.
function Board.Greyscale(on: boolean)
	for _, d in boardMeshParts() do
		if on then
			if d:GetAttribute("ReviewColor") == nil then
				d:SetAttribute("ReviewColor", d.Color)
				d:SetAttribute("ReviewMaterial", d.Material.Name)
				d:SetAttribute("ReviewTransparency", d.Transparency)
			end
			d.Color = GREY
			d.Material = Enum.Material.SmoothPlastic
			d.Transparency = 0
		elseif d:GetAttribute("ReviewColor") then
			d.Color = d:GetAttribute("ReviewColor")
			d.Material = Enum.Material[d:GetAttribute("ReviewMaterial")]
			d.Transparency = d:GetAttribute("ReviewTransparency")
			d:SetAttribute("ReviewColor", nil)
			d:SetAttribute("ReviewMaterial", nil)
			d:SetAttribute("ReviewTransparency", nil)
		end
	end
end

-- Spins every radially symmetric mesh on the board about its axis (pool boards only).
function Board.Spin(rate: number?)
	for _, h in Board.Handles do
		if h.Entry.symmetric then
			if rate == 0 then
				h:StopSpin()
			else
				h:Spin(rate or 0.8)
			end
		end
	end
end

return Board
