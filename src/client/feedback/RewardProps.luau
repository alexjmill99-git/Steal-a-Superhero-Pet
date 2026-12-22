--!nonstrict

-- Reward props presenter: the guardian chest and the home portal as moving objects (catalog L3 and
-- W1; timings stepped from A 02:42.8-02:51.0 and Fresh 05:54.0-05:59.0, see the parity sheet in
-- build/phases/15-feedback-effects-catalog.md).
--
-- Each court's PostKOChestPreview and ReturnBeacon art is replaced on this client by a local double
-- that this module poses every frame. The originals stay where the server put them (the beacon
-- carries the return prompt) with LocalTransparencyModifier = 1. The coffer mesh is split once at runtime into a body
-- and a lid (EditableMesh, faces wholly above the lid spring) so the lid can hinge; the beacon mesh
-- is split into the frame and its two vortex faces so the current can turn. If a split is refused
-- the whole mesh is used and the open reads as a squash pop instead.
--
-- The chest has no prompt. The server opens it Config.ChestOpenDelay (1.4 s) after the K.O.; no
-- recording shows the player pressing anything (Fresh 21:31-21:33: the avatar stands ~10 studs
-- off and the chest still cracks, opens and sprays). Driven by replicated player attributes, so a
-- dropped receipt never strands a pose:
--   ReturnZones          chest shown            (zone newly listed: drop and land, else static)
--   ChestOpenZones       chest open             (newly listed: lid snaps open, else static open)
--   ChestPendingZones    chest has wrappers to reveal; the portal waits until it is opened
-- and by the ChestReady / ChestOpened receipts, which alone carry a repeat kill in a court whose
-- chest already stands open and a full-bag open with nothing in it.
--
-- Timeline (reference → ours):
--   K.O. → land        A 02:42.8 → 02:43.2, Fresh 05:54.3 → 05:54.8 → Loot.ChestDelay (0.4 s).
--   drop               A 02:43.1 airborne one chest height up, landed 02:43.2 → 0.12 s from 8 studs.
--   land               A 02:43.2 squat and whitened, 02:43.3 square, white gone 02:43.5; pale
--                      ground ring to ~1.6 chest widths by 02:43.5 → squash 0.16 s, flash 0.3 s,
--                      ring 5 → 15 studs over 0.35 s.
--   rest → crack       Fresh 21:31.4 land, 21:31.9-21:32.25 a glowing seam opens under the lid
--                      with no input → the lid rattles up to ~7° over a lit interior from 0.4 s
--                      before the expected open (land + 1.0 s) until the server's open arrives.
--   snap               A 02:44.2, Fresh 05:55.8, 21:32.3 (land + 1.0, 1.0, 0.9 s) the lid stands
--                      past vertical with a sky beam (Loot), a white chest
--                      and a ring flash at mid height → 0.09 s to 118°, settle 108°, flash 0.25 s,
--                      ring 4 → 13 studs over 0.3 s; the interior then glows (A 02:45.0-02:46.5).
--   portal             A 02:44.6-02:44.7, Fresh 05:56.2: ~0.4 s after the snap a white streak
--                      leaves the chest and the portal grows from its base, overbright, settling by
--                      A 02:45.0 → streak 0.12 s, grow 0.13 s to 108 % then 0.08 s to 100 %,
--                      flash 0.3 s. Its arrow and swirl loop start then (World).
--   swirl              A 02:49-02:51 the current turns; the frame does not → vortex 1.8 rad/s.
--   teleport           no avatar change before the wash (A 02:49.9-02:50.9) → World/ScreenFx.
--
-- All doubles are anchored with CanCollide, CanQuery and CanTouch off. Reduced effects keeps every
-- motion and halves the white flashes.

local AssetService = game:GetService("AssetService")
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Contract = require(ReplicatedStorage.Shared.Net.FeedbackContract)
local feedback = script.Parent
local Loot = require(feedback:WaitForChild("Loot"))
local Sound = require(feedback:WaitForChild("Sound"))
local Settings = require(feedback:WaitForChild("Settings"))
local World = require(feedback:WaitForChild("World"))

local player = Players.LocalPlayer
local C = Contract.Colors

local RewardProps = {}

-- ── Constants ──────────────────────────────────────────────────────────────────────────────────────

local ART_TAG = "EncounterRewardArt"
local CHEST_NAME, PORTAL_NAME = "PostKOChestPreview", "ReturnBeacon"
local HIDDEN_NAMES = { Coffer = true, TransitPool = true }

local DROP_TIME = 0.12
local DROP_HEIGHT = 8
local SQUASH = Vector3.new(0.12, -0.16, 0.12) -- scale offset at the landing frame
local SQUASH_DAMP, SQUASH_RATE = 18, 30
local LAND_FLASH = 0.3
local LAND_RING = { r0 = 5, r1 = 15, life = 0.35 }

local CRACK_ANGLE = math.rad(7) -- Fresh 21:32.0-21:32.2: a lit line, the lid barely lifted
local CRACK_JITTER, CRACK_HZ = math.rad(2), 14
local CRACK_RATE = 12 -- 1/s toward the target
local OPEN_AFTER_LAND = 1.0 -- expected server open after landing (ChestOpenDelay 1.4 − ChestDelay 0.4)
local CRACK_LEAD = 0.4 -- seam lit Fresh 21:31.9 → open 21:32.3
local CRACK_GIVEUP = 1.5 -- after the expected open, drop the crack if no open has arrived
local SEAM_COLOR = Color3.fromRGB(255, 196, 226)
local SNAP_PEAK, SNAP_REST = math.rad(118), math.rad(108)
local SNAP_TIME, SETTLE_TIME = 0.09, 0.15
local OPEN_FLASH = 0.25
local OPEN_RING = { r0 = 4, r1 = 13, life = 0.3 }
local GLOW_IN = 0.15
local GLOW_COLOR = Color3.fromRGB(255, 236, 196)
local POP = 0.06 -- open fallback when the lid could not be split

local PORTAL_DELAY = 0.4
local GROW_TIME, GROW_PEAK, SETTLE_GROW = 0.13, 1.08, 0.08
local PORTAL_FLASH = 0.3
local STREAK_TRAVEL, STREAK_FADE, STREAK_WIDTH = 0.12, 0.15, 0.35
local PORTAL_RING = { r0 = 2, r1 = 7, life = 0.3 }
local VORTEX_SPIN = 1.8 -- rad/s

local HIDE_TIME = 0.2
local ACTIVE_RANGE = 160 -- studs from the camera within which idle spin runs
local CHEST_ARROW_LIFT = 1.6

-- Fractions of the authored meshes (tools/blender_court_assets.py), so placement scale is free.
local COFFER_HEIGHT = 5.24 -- dispatch_coffer total height
local LID_SPRING = 3.13 -- every lid face lies at or above the 3.16 spring; the case tops out at 3.10
local CASE_TOP = 3.05
local GATE_HEIGHT = 10.07655 -- transit_gate total height
local GATE_CENTER = 4.85
local VORTEX_RADIUS = 2.75 -- faces 2.68 + relief; the gilt rim starts at 2.69 but reaches 2.83
local VORTEX_DEPTH = 0.95 -- faces at ±0.70 ± relief; the cradle and rails sit at ±0.92 and beyond

-- ── State ──────────────────────────────────────────────────────────────────────────────────────────

local started = false
local rootFolder
local entries = {} -- [zone] = entry
local splitCache = {} -- [meshId] = { state, groups, waiters, error }
local stepConnection
local counts = { drops = 0, opens = 0, portals = 0, cracks = 0, hides = 0, splitFailures = 0 }

-- Debug.Scrub(t) pins the animation clock for frame-by-frame captures; Debug.Scrub(nil) releases it.
local clockOverride: number? = nil
local function now(): number
	return clockOverride or os.clock()
end

local function folder()
	if rootFolder and rootFolder.Parent then
		return rootFolder
	end
	local world = Workspace:FindFirstChild("FeedbackWorld")
	if not world then
		world = Instance.new("Folder")
		world.Name = "FeedbackWorld"
		world.Parent = Workspace
	end
	rootFolder = world:FindFirstChild("RewardProps") or Instance.new("Folder")
	rootFolder.Name = "RewardProps"
	rootFolder.Parent = world
	return rootFolder
end

local function listed(attribute: string, zone): boolean
	local list = player:GetAttribute(attribute)
	return type(list) == "string"
		and type(zone) == "string"
		and string.find("," .. list .. ",", "," .. zone .. ",", 1, true) ~= nil
end

local function reduced(): boolean
	return Settings.Reduced()
end

local function easeOut(t: number): number
	t = math.clamp(t, 0, 1)
	return 1 - (1 - t) * (1 - t)
end

local function easeInOut(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function quiet(part: BasePart)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
end

-- ── Pivots and mesh splitting ──────────────────────────────────────────────────────────────────────

-- Ground pivot of a mesh: origin at the bottom centre, X along the longer horizontal side, +Z toward
-- `toward` when given. Placed meshes are axis-aligned (blender_asset), so the part frame is exact.
local function groundPivot(mesh: BasePart, toward: Vector3?): (CFrame, number)
	local cf = mesh.CFrame
	local axes = { cf.XVector, cf.YVector, cf.ZVector }
	local sizes = { mesh.Size.X, mesh.Size.Y, mesh.Size.Z }
	local up, best = 1, -1
	for i, axis in axes do
		if math.abs(axis.Y) > best then
			up, best = i, math.abs(axis.Y)
		end
	end
	local others = {}
	for i = 1, 3 do
		if i ~= up then
			table.insert(others, i)
		end
	end
	local long = if sizes[others[1]] >= sizes[others[2]] then others[1] else others[2]
	local flat = Vector3.new(axes[long].X, 0, axes[long].Z).Unit
	local x = flat
	local z = x:Cross(Vector3.yAxis)
	if toward and z:Dot(toward - cf.Position) < 0 then
		x, z = -x, -z
	end
	local height = sizes[up]
	return CFrame.fromMatrix(cf.Position - Vector3.yAxis * height / 2, x, Vector3.yAxis, z), height
end


-- Splits `mesh` by face. classify(points in pivot space) returns a group key or nil (body). Returns
-- { [key] = { editable, center, meshSize, faces } }, `bounds[key]` in pivot space and the centre of
-- the whole mesh in its own coordinates. The uploaded coffer and gate already load centred (Play),
-- but positions are taken relative to the centre so an off-centre asset still maps onto its part.
local function splitNow(mesh: MeshPart, pivot: CFrame, classify, allocated)
	local function loadEditable(uri, fixed)
		local editable = AssetService:CreateEditableMeshAsync(Content.fromUri(uri), { FixedSize = fixed })
		if not editable then
			return nil
		end
		allocated[editable] = true
		return editable
	end
	local uri = mesh.MeshId
	local ratio = mesh.Size / mesh.MeshSize
	local frame = mesh.CFrame
	local probe = loadEditable(uri, true)
	if not probe then return nil, "mesh budget" end
	local lo0, hi0
	for _, vertex in probe:GetVertices() do
		local p = probe:GetPosition(vertex)
		lo0 = if lo0 then lo0:Min(p) else p
		hi0 = if hi0 then hi0:Max(p) else p
	end
	local center0 = if lo0 then (lo0 + hi0) / 2 else Vector3.zero
	local function faceKey(editable, face)
		local points = {}
		for _, vertex in editable:GetFaceVertices(face) do
			local p = editable:GetPosition(vertex) - center0
			table.insert(points, pivot:PointToObjectSpace(frame:PointToWorldSpace(p * ratio)))
		end
		return classify(points) or "body", points
	end
	local keys, bounds = { body = true }, {}
	for _, face in probe:GetFaces() do
		local key, points = faceKey(probe, face)
		keys[key] = true
		local b = bounds[key] or { min = points[1], max = points[1] }
		for _, p in points do
			b.min, b.max = b.min:Min(p), b.max:Max(p)
		end
		bounds[key] = b
	end
	allocated[probe] = nil
	probe:Destroy()
	local groups = {}
	-- Trim the smaller moving piece before allocating the full body.
	local order = {}
	for key in keys do
		if key ~= "body" then
			table.insert(order, key)
		end
	end
	table.insert(order, "body")
	for _, key in order do
		local editable = loadEditable(uri, false)
		if not editable then return nil, "mesh budget" end
		local kept = 0
		for _, face in editable:GetFaces() do
			if faceKey(editable, face) ~= key then
				editable:RemoveFace(face)
			else
				kept += 1
			end
		end
		editable:RemoveUnused()
		local lo, hi
		for _, vertex in editable:GetVertices() do
			local p = editable:GetPosition(vertex)
			lo = if lo then lo:Min(p) else p
			hi = if hi then hi:Max(p) else p
		end
		if kept > 0 and lo then
			-- A MeshPart made from an EditableMesh keeps the editable's origin (Play: an uncentred lid
			-- rendered ~0.7 studs above its slot), so centre each group on the origin first.
			local center = (lo + hi) / 2
			for _, vertex in editable:GetVertices() do
				editable:SetPosition(vertex, editable:GetPosition(vertex) - center)
			end
			-- Finished groups never change topology. Release mutable storage before the next group.
			local ok, compact = pcall(function()
				return AssetService:CreateEditableMeshAsync(Content.fromObject(editable), { FixedSize = true })
			end)
			if ok and compact then
				allocated[editable] = nil
				editable:Destroy()
				editable = compact
				allocated[editable] = true
			end
			groups[key] = { editable = editable, center = center, meshSize = hi - lo, faces = kept }
		else
			allocated[editable] = nil
			editable:Destroy()
		end
	end
	return groups, bounds, center0
end

-- Cached per MeshId; concurrent callers wait for the first split.
local function split(mesh: MeshPart, pivot: CFrame, classify)
	local cache = splitCache[mesh.MeshId]
	if cache and (not cache.retryAt or os.clock() < cache.retryAt) then
		while cache.state == "pending" do
			task.wait()
		end
		return cache
	end
	cache = { state = "pending" }
	splitCache[mesh.MeshId] = cache
	local allocated = {}
	local ok, groups, bounds, center0 = pcall(splitNow, mesh, pivot, classify, allocated)
	if ok and groups and groups.body then
		cache.state, cache.groups, cache.bounds, cache.center = "ok", groups, bounds, center0
	else
		for editable in allocated do
			editable:Destroy()
		end
		if ok and not groups and bounds == "mesh budget" then
			-- Keep the intact mesh this time. Allow a later bind to retry.
			cache.state, cache.error, cache.retryAt = "fallback", bounds, os.clock() + 60
			return cache
		end
		cache.state, cache.error = "failed", if ok then "empty split" else tostring(groups)
		counts.splitFailures += 1
		warn(("[RewardProps] mesh split refused for %s: %s"):format(mesh.Name, cache.error))
	end
	return cache
end

-- A part for one split group, placed where that group sits inside `mesh`.
local function groupPart(mesh: MeshPart, group, center0: Vector3): MeshPart?
	local ok, part = pcall(function()
		return AssetService:CreateMeshPartAsync(
			Content.fromObject(group.editable),
			{ CollisionFidelity = Enum.CollisionFidelity.Box }
		)
	end)
	if not ok or not part then
		warn("[RewardProps] CreateMeshPartAsync failed: " .. tostring(part))
		return nil
	end
	local ratio = mesh.Size / mesh.MeshSize
	part.Name = mesh.Name
	part.Size = group.meshSize * ratio
	part.CFrame = mesh.CFrame * CFrame.new((group.center - center0) * ratio)
	part.TextureID = mesh.TextureID
	part.Color = mesh.Color
	part.Material = mesh.Material
	part.MaterialVariant = mesh.MaterialVariant
	part.CastShadow = mesh.CastShadow
	quiet(part)
	return part
end

-- ── Doubles ────────────────────────────────────────────────────────────────────────────────────────

local function addPiece(double, part: BasePart, group: string)
	local rel = double.pivot:ToObjectSpace(part.CFrame)
	table.insert(double.pieces, {
		part = part,
		rel = rel,
		rot = rel.Rotation,
		size = part.Size,
		ax = Vector3.new(math.abs(rel.XVector.X), math.abs(rel.XVector.Y), math.abs(rel.XVector.Z)),
		ay = Vector3.new(math.abs(rel.YVector.X), math.abs(rel.YVector.Y), math.abs(rel.YVector.Z)),
		az = Vector3.new(math.abs(rel.ZVector.X), math.abs(rel.ZVector.Y), math.abs(rel.ZVector.Z)),
		group = group,
	})
end

local function hideOriginals(model: Instance, double)
	model:SetAttribute("LocalPresenter", true)
	local function apply(item)
		if item:IsA("BasePart") then
			item.LocalTransparencyModifier = 1
		elseif item:IsA("SurfaceGui") then
			item.Enabled = false
		elseif item:IsA("Light") then
			double.lights[item] = double.lights[item] or item.Brightness
		end
	end
	for _, item in model:GetDescendants() do
		apply(item)
	end
	double.connections = double.connections or {}
	table.insert(double.connections, model.DescendantAdded:Connect(apply))
	-- The mark is client-local and a server attribute replication can drop it (seen in Play: both
	-- arts lost it after binding). Prompts and arrows key on it, so put it back.
	table.insert(
		double.connections,
		model.AttributeChanged:Connect(function()
			if model:GetAttribute("LocalPresenter") ~= true then
				model:SetAttribute("LocalPresenter", true)
			end
		end)
	)
	task.delay(1, function()
		if model.Parent and model:GetAttribute("LocalPresenter") ~= true then
			model:SetAttribute("LocalPresenter", true)
		end
	end)
end

-- Builds the local double for a reward model. Yields while a mesh is split.
local function buildDouble(model: Model, kind: string, toward: Vector3?)
	local mesh
	for _, item in model:GetDescendants() do
		if item:IsA("MeshPart") and not HIDDEN_NAMES[item.Name] then
			mesh = item
			break
		end
	end
	if not mesh then
		return nil
	end
	local pivot, height = groundPivot(mesh, toward)
	local double = {
		kind = kind,
		model = Instance.new("Model"),
		pivot = pivot,
		height = height,
		pieces = {},
		lights = {},
		split = false,
	}
	double.model.Name = model.Name .. "Double"
	local s = if kind == "chest" then height / COFFER_HEIGHT else height / GATE_HEIGHT
	local classify
	if kind == "chest" then
		local spring = LID_SPRING * s
		classify = function(points)
			for _, p in points do
				if p.Y < spring then
					return nil
				end
			end
			return "lid"
		end
	else
		local cy, radius, depth = GATE_CENTER * s, VORTEX_RADIUS * s, VORTEX_DEPTH * s
		classify = function(points)
			for _, p in points do
				if math.abs(p.Z) > depth or Vector2.new(p.X, p.Y - cy).Magnitude > radius then
					return nil
				end
			end
			return "vortex"
		end
	end
	local cache = if mesh:IsA("MeshPart") and string.find(mesh.MeshId, "rbxassetid://", 1, true)
		then split(mesh, pivot, classify)
		else { state = "failed", error = "local preview mesh" }
	local subKey = if kind == "chest" then "lid" else "vortex"
	if cache.state == "ok" and cache.groups[subKey] then
		local body = groupPart(mesh, cache.groups.body, cache.center)
		local sub = groupPart(mesh, cache.groups[subKey], cache.center)
		if body and sub then
			body.Parent, sub.Parent = double.model, double.model
			addPiece(double, body, "body")
			addPiece(double, sub, subKey)
			double.split = true
			local b = cache.bounds[subKey]
			if kind == "chest" then
				-- Hinge on the lid's back bottom edge (the +Z side faces away from the entrance).
				double.hinge = Vector3.new(0, b.min.Y, b.max.Z)
			else
				double.axis = Vector3.new((b.min.X + b.max.X) / 2, (b.min.Y + b.max.Y) / 2, 0)
			end
		elseif body then
			body:Destroy()
		elseif sub then
			sub:Destroy()
		end
	end
	if not double.split then
		local whole = mesh:Clone()
		for _, child in whole:GetChildren() do
			child:Destroy()
		end
		quiet(whole)
		whole.Parent = double.model
		addPiece(double, whole, "body")
		double.splitError = cache.error
	end
	-- The rest of the visible art (beacon plaque and sparks) rides with the body.
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") and item ~= mesh and not HIDDEN_NAMES[item.Name] and item.Transparency < 1 then
			local copy = item:Clone()
			for _, child in copy:GetDescendants() do
				if child:IsA("ProximityPrompt") or child:IsA("LuaSourceContainer") then
					child:Destroy()
				end
			end
			quiet(copy)
			copy.Parent = double.model
			addPiece(double, copy, "body")
		end
	end
	if kind == "chest" and not double.split then
		-- Without a lid split nothing can lift, so a lit seam between the lid seal (tops out at 3.11)
		-- and the lid (from 3.16) carries the crack. With a split the interior glow shows through.
		local seam = Instance.new("Part")
		seam.Name = "LidSeam"
		seam.Material = Enum.Material.Neon
		seam.Color = SEAM_COLOR
		seam.Transparency = 1
		seam.CastShadow = false
		seam.Size = Vector3.new(7.2 * s, 0.12, 4.72 * s)
		seam.CFrame = pivot * CFrame.new(0, 3.14 * s, 0)
		quiet(seam)
		seam.Parent = double.model
		addPiece(double, seam, "body")
		double.seam = seam
	end
	if kind == "chest" and double.split then
		-- Interior glow under the lid, visible once it opens (A 02:45.0-02:46.5). Without a lid
		-- split the chest never shows its inside, so it gets no glow.
		local glow = Instance.new("Part")
		glow.Name = "InteriorGlow"
		glow.Material = Enum.Material.Neon
		glow.Color = GLOW_COLOR
		glow.Transparency = 1
		glow.CastShadow = false
		-- The case is solid (its carved top closes at 3.10), so the glow lies on that top, inside the
		-- lid seal ring, where the lid hides it until it lifts (Play capture: a glow under the top
		-- never showed).
		glow.Size = Vector3.new(6.7 * s, 0.06, 4.2 * s)
		glow.CFrame = pivot * CFrame.new(0, CASE_TOP * s + 0.1 * s, 0)
		quiet(glow)
		local light = Instance.new("PointLight")
		light.Color = GLOW_COLOR
		light.Range = 12
		light.Brightness = 0
		light.Shadows = false
		light.Parent = glow
		glow.Parent = double.model
		addPiece(double, glow, "body")
		double.glow, double.glowLight = glow, light
	end
	local highlight = Instance.new("Highlight")
	highlight.Name = "Flash"
	highlight.FillColor = Color3.new(1, 1, 1)
	highlight.OutlineColor = C.Parchment
	highlight.FillTransparency = 1
	highlight.OutlineTransparency = 1
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Enabled = false
	highlight.Adornee = double.model
	highlight.Parent = double.model
	double.highlight = highlight
	hideOriginals(model, double)
	return double
end

local function scaleOf(piece, S: Vector3): Vector3
	return Vector3.new(piece.ax:Dot(S), piece.ay:Dot(S), piece.az:Dot(S))
end

-- Writes one pose. S scales about the ground pivot, lift raises it, angle opens the lid, spin turns
-- the vortex.
local function pose(double, S: Vector3, lift: number, angle: number, spin: number)
	local base = double.pivot * CFrame.new(0, lift, 0)
	for _, piece in double.pieces do
		local p = piece.rel.Position
		local cf
		if piece.group == "lid" and double.hinge then
			local h = double.hinge
			cf = base * CFrame.new(h * S) * CFrame.Angles(angle, 0, 0) * CFrame.new((p - h) * S) * piece.rot
		elseif piece.group == "vortex" and double.axis then
			local a = double.axis
			cf = base * CFrame.new(a * S) * CFrame.Angles(0, 0, spin) * CFrame.new((p - a) * S) * piece.rot
		else
			cf = base * CFrame.new(p * S) * piece.rot
		end
		piece.part.Size = piece.size * scaleOf(piece, S)
		piece.part.CFrame = cf
	end
end

local function setFlash(double, alpha: number)
	local h = double.highlight
	if alpha <= 0.001 then
		h.Enabled = false
		return
	end
	local strength = if reduced() then alpha * 0.5 else alpha
	h.Enabled = true
	h.FillTransparency = 1 - 0.85 * strength
	h.OutlineTransparency = 1 - 0.6 * strength
end

local function setShown(double, shown: boolean)
	double.model.Parent = if shown then folder() else nil
	for light, brightness in double.lights do
		light.Enabled = shown
		light.Brightness = brightness
	end
end

-- ── Entries ────────────────────────────────────────────────────────────────────────────────────────

local function entryFor(zone: string)
	local entry = entries[zone]
	if not entry then
		entry = { zone = zone, crack = 0 }
		entries[zone] = entry
	end
	return entry
end

local function courtOf(model: Instance): Instance?
	return model.Parent
end

-- The tutorial follows the visible prop, while prompts stay on the server model.
function RewardProps.VisibleModel(model: Instance): Model?
	local entry = entries[model:GetAttribute("RewardZone")]
	if entry then
		local double = if model == entry.chestModel then entry.chest
			elseif model == entry.portalModel then entry.portal else nil
		if double and double.model.Parent then
			return double.model
		end
	end
	return nil
end

local function gatePosition(model: Instance): Vector3?
	local court = courtOf(model)
	local gate = court and court:FindFirstChild("ForwardGate")
	if gate and gate:IsA("Model") then
		return gate:GetPivot().Position
	end
	return nil
end

local function ensureStep()
	if stepConnection then
		return
	end
	stepConnection = RunService.Heartbeat:Connect(function()
		RewardProps._step()
	end)
end

local function bindModel(model: Instance)
	if not model:IsA("Model") then
		return
	end
	local zone = model:GetAttribute("RewardZone")
	if type(zone) ~= "string" then
		return
	end
	local entry = entryFor(zone)
	local kind = if model.Name == CHEST_NAME then "chest" elseif model.Name == PORTAL_NAME then "portal" else nil
	if not kind or entry[kind .. "Model"] == model then
		return
	end
	entry[kind .. "Model"] = model
	task.spawn(function()
		local double = buildDouble(model, kind, if kind == "chest" then gatePosition(model) else nil)
		if not double or entry[kind .. "Model"] ~= model then
			return
		end
		if entry[kind] then
			entry[kind].model:Destroy()
		end
		entry[kind] = double
		if kind == "chest" then
			local coffer = model:FindFirstChild("Coffer")
			if coffer and coffer:IsA("BasePart") then
				entry.coffer = coffer
			end
		else
			entry.portalArt = model
		end
		RewardProps._sync(true)
	end)
end

local function markOpen(entry, clock: number, settled: boolean?)
	entry.openAt = if settled then clock - 10 else math.max(clock, entry.landAt or clock)
	entry.awaitOpen = nil
	entry.ringOpen = settled == true
	entry.snapFrom = entry.crack * CRACK_ANGLE
	if not settled then
		counts.opens += 1
	end
end

-- Reads the attributes and starts transitions. `quietStart` lands every listed zone in its final
-- pose without motion (first sample, or a double that just finished building).
function RewardProps._sync(quietStart: boolean?)
	local clock = now()
	for zone, entry in entries do
		for _, kind in { "chest", "portal" } do
			local model = entry[kind .. "Model"]
			if entry[kind] and model and model:GetAttribute("LocalPresenter") ~= true then
				model:SetAttribute("LocalPresenter", true)
			end
		end
		local shown = listed("ReturnZones", zone)
		local open = shown and listed("ChestOpenZones", zone)
		local pending = shown and listed("ChestPendingZones", zone)
		local settled = quietStart or entry.sampled ~= true
		if shown and not entry.shown then
			entry.shown, entry.hideAt = true, nil
			if settled then
				entry.landAt = clock - 10
			else
				entry.landAt = clock + Loot.ChestDelay
				counts.drops += 1
			end
			entry.ringLand, entry.ringOpen, entry.ringPortal = settled, true, true
			entry.openAt, entry.portalAt, entry.awaitOpen, entry.crack = nil, nil, nil, 0
		elseif not shown and entry.shown then
			entry.shown = false
			entry.hideAt = clock
			counts.hides += 1
		end
		-- Pending covers every chest the server has not opened yet, full bag included, so a shown
		-- chest that is no longer pending has opened even when it revealed nothing.
		if (open or (shown and not pending)) and not entry.openAt and not entry.awaitOpen then
			markOpen(entry, clock, settled)
		end
		if shown and not pending and entry.openAt and not entry.portalAt then
			entry.portalAt = if settled then clock - 10 else math.max(clock, entry.openAt) + PORTAL_DELAY
			entry.portalSoundPlayed = settled
			entry.ringPortal = settled
			if not settled then
				counts.portals += 1
			end
		end
		entry.pending = pending
		entry.sampled = true
	end
	ensureStep()
end

local function camera(): Vector3?
	local cam = Workspace.CurrentCamera
	return cam and cam.CFrame.Position
end

local function chestPose(entry, double, clock: number)
	local land = entry.landAt
	local S, lift, angle, flash = Vector3.one, 0, 0, 0
	local busy = false
	if clock < land then
		local into = clock - (land - DROP_TIME)
		if into < 0 then
			return false, true -- not dropped yet: hidden
		end
		local u = into / DROP_TIME
		lift = DROP_HEIGHT * (1 - u * u)
		busy = true
	else
		local t = clock - land
		if t < 0.25 then
			local k = math.exp(-SQUASH_DAMP * t) * math.cos(SQUASH_RATE * t)
			S = Vector3.one + SQUASH * k
			busy = true
		end
		if t < LAND_FLASH then
			flash = 1 - t / LAND_FLASH
			busy = true
		end
		if not entry.ringLand then
			entry.ringLand = true
			local ground = double.pivot.Position + Vector3.new(0, 0.12, 0)
			World.RingShell(ground, {
				r0 = LAND_RING.r0,
				r1 = LAND_RING.r1,
				life = LAND_RING.life,
				color = Color3.new(1, 1, 1),
				color2 = C.Parchment,
				alpha0 = 0.15,
				thickness = 0.5,
				height = 0.1,
			})
		end
	end
	-- Lid: crack while held, snap on open, then rest.
	if entry.openAt and clock >= entry.openAt then
		local t = clock - entry.openAt
		if t < SNAP_TIME then
			angle = entry.snapFrom + (SNAP_PEAK - entry.snapFrom) * easeOut(t / SNAP_TIME)
			busy = true
		elseif t < SNAP_TIME + SETTLE_TIME then
			angle = SNAP_PEAK + (SNAP_REST - SNAP_PEAK) * easeInOut((t - SNAP_TIME) / SETTLE_TIME)
			busy = true
		else
			angle = SNAP_REST
		end
		if not double.split and t < 0.2 then
			S = S * (1 + POP * math.sin(math.pi * t / 0.2))
			busy = true
		end
		if t < OPEN_FLASH then
			flash = math.max(flash, 1 - t / OPEN_FLASH)
			busy = true
		end
		if not entry.ringOpen then
			entry.ringOpen = true
			World.RingShell(double.pivot.Position + Vector3.new(0, double.height * 0.45, 0), {
				r0 = OPEN_RING.r0,
				r1 = OPEN_RING.r1,
				life = OPEN_RING.life,
				color = Color3.new(1, 1, 1),
				color2 = C.Brass,
				alpha0 = 0.1,
				thickness = 0.6,
				height = 0.12,
			})
		end
		if double.seam then
			double.seam.Transparency = 1 - (entry.snapFrom / CRACK_ANGLE) * 0.8 * math.clamp(1 - t / 0.1, 0, 1)
		end
		if double.glow then
			double.glow.Color, double.glowLight.Color = GLOW_COLOR, GLOW_COLOR
			local g = math.clamp(t / GLOW_IN, 0, 1)
			local pulse = 0.5 + 0.5 * math.sin(clock * 3)
			double.glow.Transparency = 1 - g * (0.75 + 0.1 * pulse)
			double.glowLight.Brightness = g * (1.2 + 0.4 * pulse)
		end
	else
		-- The chest rests, then cracks on its own ahead of the expected open (no prompt).
		local expected = land + OPEN_AFTER_LAND
		local target = if clock >= expected - CRACK_LEAD and clock < expected + CRACK_GIVEUP then 1 else 0
		if clock < expected + CRACK_GIVEUP then
			busy = true
		end
		if target > 0 and entry.crack == 0 then
			counts.cracks += 1
		end
		local dt = math.min(clock - (entry.lastStep or clock), 0.1)
		entry.crack += (target - entry.crack) * math.clamp(dt * CRACK_RATE, 0, 1)
		if entry.crack < 0.002 then
			entry.crack = 0
		end
		local wobble = math.sin(clock * math.pi * 2 * CRACK_HZ)
		if entry.crack > 0 then
			angle = entry.crack * (CRACK_ANGLE + CRACK_JITTER * wobble)
			if not double.split then
				S = S * (1 + 0.02 * entry.crack * wobble)
			end
			busy = true
		end
		if double.seam then
			double.seam.Transparency = 1 - entry.crack * (0.8 + 0.15 * wobble)
		end
		if double.glow then
			double.glow.Color = SEAM_COLOR
			double.glow.Transparency = 1 - entry.crack * (0.85 + 0.1 * wobble)
			double.glowLight.Color = SEAM_COLOR
			double.glowLight.Brightness = entry.crack * 1.2
		end
	end
	pose(double, S, lift, angle, 0)
	setFlash(double, flash)
	return busy, false
end

local function streak(entry, from: Vector3, to: Vector3, t: number)
	local part = entry.streak
	if not part then
		part = Instance.new("Part")
		part.Name = "PortalStreak"
		part.Shape = Enum.PartType.Cylinder
		part.Material = Enum.Material.Neon
		part.Color = Color3.new(1, 1, 1)
		part.CastShadow = false
		quiet(part)
		entry.streak = part
	end
	local total = STREAK_TRAVEL + STREAK_FADE
	if t < 0 or t > total then
		part.Parent = nil
		return t <= total
	end
	local span = to - from
	local head = math.clamp(t / STREAK_TRAVEL, 0, 1)
	local tail = math.clamp((t - STREAK_TRAVEL * 0.4) / STREAK_TRAVEL, 0, 1) * 0.6
	local a, b = from + span * tail, from + span * head
	local length = math.max((b - a).Magnitude, 0.05)
	local mid = (a + b) / 2
	local width = STREAK_WIDTH * (if t > STREAK_TRAVEL then 1 - (t - STREAK_TRAVEL) / STREAK_FADE else 1)
	part.Size = Vector3.new(length, math.max(width, 0.02), math.max(width, 0.02))
	part.CFrame = CFrame.lookAt(mid, b) * CFrame.Angles(0, math.pi / 2, 0)
	part.Transparency = if t > STREAK_TRAVEL then 0.1 + 0.9 * (t - STREAK_TRAVEL) / STREAK_FADE else 0.1
	part.Parent = folder()
	return true
end

local function portalPose(entry, double, clock: number)
	local at = entry.portalAt
	local t = clock - at
	if not entry.portalSoundPlayed and t >= -STREAK_TRAVEL then
		entry.portalSoundPlayed = true
		if t < GROW_TIME + SETTLE_GROW then
			Sound.Play("PortalOpen", { origin = double.pivot.Position })
		end
	end
	local busy = false
	if entry.chest and entry.chest.model.Parent then
		local from = entry.chest.pivot.Position + Vector3.new(0, entry.chest.height * 0.85, 0)
		local to = double.pivot.Position + Vector3.new(0, double.height * 0.48, 0)
		busy = streak(entry, from, to, t + STREAK_TRAVEL) or busy
	end
	if t < 0 then
		return busy, true
	end
	local scale
	if t < GROW_TIME then
		scale = 0.04 + (GROW_PEAK - 0.04) * easeOut(t / GROW_TIME)
		busy = true
	elseif t < GROW_TIME + SETTLE_GROW then
		scale = GROW_PEAK + (1 - GROW_PEAK) * easeInOut((t - GROW_TIME) / SETTLE_GROW)
		busy = true
	else
		scale = 1
	end
	if t < PORTAL_FLASH then
		busy = true
	end
	if not entry.ringPortal then
		entry.ringPortal = true
		World.RingShell(double.pivot.Position + Vector3.new(0, 0.12, 0), {
			r0 = PORTAL_RING.r0,
			r1 = PORTAL_RING.r1,
			life = PORTAL_RING.life,
			color = Color3.new(1, 1, 1),
			color2 = C.PaleIce,
			alpha0 = 0.15,
			thickness = 0.35,
		})
	end
	if entry.portalArt and entry.portalArt:GetAttribute("PortalShown") ~= true then
		entry.portalArt:SetAttribute("PortalShown", true)
		World.RefreshBeacons()
	end
	pose(double, Vector3.one * scale, 0, 0, clock * VORTEX_SPIN)
	setFlash(double, if t < PORTAL_FLASH then 1 - t / PORTAL_FLASH else 0)
	return busy, false
end

local function hidePose(entry, double, clock: number): boolean
	local t = (clock - entry.hideAt) / HIDE_TIME
	if t >= 1 then
		setShown(double, false)
		return false
	end
	local s = 1 - easeInOut(t)
	pose(double, Vector3.one * math.max(s, 0.02), 0, if double == entry.chest and entry.openAt then SNAP_REST else 0, 0)
	setFlash(double, 0)
	return true
end

function RewardProps._step()
	local clock = now()
	local eye = camera()
	local anyBusy = false
	for _, entry in entries do
		local chest, portal = entry.chest, entry.portal
		if entry.shown then
			if chest then
				local busy, hidden = chestPose(entry, chest, clock)
				setShown(chest, not hidden)
				anyBusy = anyBusy or busy or hidden
				if entry.chestArrow == nil and entry.coffer then
					entry.chestArrow = World.BuildArrow(entry.coffer, "ChestArrow")
				end
				local arrow = entry.chestArrow
				if arrow then
					local visible = not hidden and clock >= entry.landAt and entry.pending and not entry.openAt
					arrow.Enabled = visible == true
					if visible then
						local top = chest.pivot.Position.Y + chest.height - entry.coffer.Position.Y
						local wave = math.abs(math.sin(clock * 3.2))
						arrow.StudsOffsetWorldSpace = Vector3.new(0, top + CHEST_ARROW_LIFT + wave * 0.9, 0)
						anyBusy = true
					end
				end
			end
			if portal then
				if entry.portalAt then
					local near = eye and (eye - portal.pivot.Position).Magnitude <= ACTIVE_RANGE
					local busy, hidden = portalPose(entry, portal, clock)
					setShown(portal, not hidden)
					anyBusy = anyBusy or busy or hidden or near == true
				else
					setShown(portal, false)
				end
			end
		else
			if entry.chestArrow then
				entry.chestArrow.Enabled = false
			end
			if entry.portalArt and entry.portalArt:GetAttribute("PortalShown") then
				entry.portalArt:SetAttribute("PortalShown", nil)
				World.RefreshBeacons()
			end
			if entry.streak then
				entry.streak.Parent = nil
			end
			if entry.hideAt then
				local busy = false
				if chest and chest.model.Parent then
					busy = hidePose(entry, chest, clock) or busy
				end
				if portal and portal.model.Parent then
					busy = hidePose(entry, portal, clock) or busy
				end
				if not busy then
					entry.hideAt = nil
					entry.openAt, entry.portalAt, entry.landAt = nil, nil, nil
					entry.crack, entry.awaitOpen = 0, nil
				end
				anyBusy = anyBusy or busy
			else
				if chest then
					setShown(chest, false)
				end
				if portal then
					setShown(portal, false)
				end
			end
		end
		entry.lastStep = clock
	end
	if not anyBusy and stepConnection then
		stepConnection:Disconnect()
		stepConnection = nil
	end
end

-- ── Lifecycle ──────────────────────────────────────────────────────────────────────────────────────

function RewardProps.Start()
	if started then
		return
	end
	started = true
	CollectionService:GetInstanceAddedSignal(ART_TAG):Connect(bindModel)
	for _, model in CollectionService:GetTagged(ART_TAG) do
		bindModel(model)
	end
	-- One publish changes several attributes; sync once they have all arrived.
	local queued = false
	for _, attribute in { "ReturnZones", "ChestOpenZones", "ChestPendingZones" } do
		player:GetAttributeChangedSignal(attribute):Connect(function()
			if not queued then
				queued = true
				task.defer(function()
					queued = false
					RewardProps._sync(false)
				end)
			end
		end)
	end
	RewardProps._sync(true)
	-- The step idles when nothing moves; wake it when the camera comes back within range of a portal.
	task.spawn(function()
		while true do
			task.wait(0.5)
			local eye = camera()
			if eye and not stepConnection then
				for _, entry in entries do
					local portal = entry.portal
					if entry.shown and entry.portalAt and portal then
						if (eye - portal.pivot.Position).Magnitude <= ACTIVE_RANGE then
							ensureStep()
							break
						end
					end
				end
			end
		end
	end)
end

-- Routed on ChestReady / ChestOpened. The attributes drive first drops and opens; the receipts add
-- what the attributes cannot show: a repeat kill where the court's chest already stands open (a new
-- chest drops; the portal stays) and an open with nothing in it (full bag, Fresh 21:32.3 at 5/5).
function RewardProps.Present(receipt)
	RewardProps.Start()
	local zone = type(receipt) == "table" and receipt.zoneKey
	local entry = type(zone) == "string" and entries[zone]
	if not entry or not entry.shown then
		return
	end
	local clock = now()
	if receipt.kind == "ChestReady" and entry.openAt then
		entry.landAt = clock + Loot.ChestDelay
		entry.openAt, entry.awaitOpen = nil, true
		entry.ringLand, entry.ringOpen, entry.crack = false, true, 0
		counts.drops += 1
		-- If this drop's open never comes back, fall back to the attributes. The token keeps an
		-- earlier drop's timer from ending a later wait (Play: back-to-back kills opened on landing).
		local token = (entry.dropToken or 0) + 1
		entry.dropToken = token
		task.delay(Loot.ChestDelay + OPEN_AFTER_LAND + 2, function()
			if entry.awaitOpen and entry.dropToken == token then
				entry.awaitOpen = nil
				RewardProps._sync(false)
			end
		end)
		ensureStep()
	elseif receipt.kind == "ChestOpened" and not entry.openAt then
		markOpen(entry, clock, false)
		RewardProps._sync(false)
	end
end

RewardProps.Debug = {
	Scrub = function(t: number?)
		clockOverride = t
		if t then
			RewardProps._step()
		end
	end,
	Now = function()
		return os.clock()
	end,
}

function RewardProps.DebugState()
	local zones = {}
	for zone, entry in entries do
		zones[zone] = {
			shown = entry.shown == true,
			pending = entry.pending == true,
			landAt = entry.landAt,
			openAt = entry.openAt,
			portalAt = entry.portalAt,
			crack = entry.crack,
			chest = entry.chest and {
				split = entry.chest.split,
				splitError = entry.chest.splitError,
				pieces = #entry.chest.pieces,
				hinge = entry.chest.hinge,
				visible = entry.chest.model.Parent ~= nil,
			},
			portal = entry.portal and {
				split = entry.portal.split,
				splitError = entry.portal.splitError,
				pieces = #entry.portal.pieces,
				axis = entry.portal.axis,
				visible = entry.portal.model.Parent ~= nil,
			},
		}
	end
	local splits = {}
	for meshId, cache in splitCache do
		local faces = {}
		for key, group in cache.groups or {} do
			faces[key] = group.faces
		end
		splits[meshId] = { state = cache.state, error = cache.error, faces = faces }
	end
	return {
		started = started,
		stepping = stepConnection ~= nil,
		zones = zones,
		splits = splits,
		counts = table.clone(counts),
		chestDelay = Loot.ChestDelay,
	}
end

return RewardProps
