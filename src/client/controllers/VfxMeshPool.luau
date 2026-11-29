-- VfxMeshPool: client pool for the shared VFX mesh kit (pet ability overhaul, package 3).
--
--   local h = VfxMeshPool.Acquire(name, { material, color, transparency, outline = true | "highlight" | false,
--                                         outlineColor, quality, castId, size | scale, cframe, lifetime })
--     cframe is the mesh's pivot frame (MeshKit pivot), not its box centre; size is in studs.
--   h:SetSize(size) / h:SetScale(k) / h:PivotTo(cframe) / h:SetColor(c) / h:SetTransparency(t)
--   h:Spin(radiansPerSecond)          -- about the mesh's +Y axis through its pivot
--   h:ScrollUV(uPerSecond, vPerSecond, textureId?)  -- EditableMesh UV scroll, uv meshes only, 4 per cast
--   VfxMeshPool.Release(h)            -- or h:Release()
--   VfxMeshPool.ReleaseCast(castId, delay?)  -- frees every handle of a cast at once (Cast Director End)
--   VfxMeshPool.Shells(name, opts)    -- stacked counter-rotating shells, returns a group handle
--   VfxMeshPool.Prewarm(names?, perName? | "auto")  -- loads templates (yields), parks perName pairs each
--   VfxMeshPool.Counters()
--
-- Pooled parts are anchored, CanCollide/CanQuery/CanTouch/CastShadow false, and parented under one
-- client folder, Workspace.VfxMeshPool. Free parts stay parented, hidden and parked far away.
-- Budgets per cast (energy parts and outline shells both count): Full 120, Reduced 50. Highlights
-- (outline = "highlight", for translucent shells) 12 / 6. EditableMesh UV scrolls: 4.
-- Outlines: the inverted-hull shell is drawn only while the energy part is at most 25% transparent
-- (a translucent hull blackens the mesh). Glass, ForceField and meshes acquired translucent use a
-- Highlight outline instead, within the Highlight budget; past it they go without an outline.
-- Expiry: a cast's geometry is released LIFETIME seconds (default 20, opts.lifetime) after its
-- latest Acquire even if the caller never calls ReleaseCast, so effect geometry cannot outlive a cast.
-- Everything is gated on ReplicatedStorage attribute AbilityOverhaul == true.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local AssetService = game:GetService("AssetService")
local Workspace = game:GetService("Workspace")

local MeshKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Vfx"):WaitForChild("MeshKit"))

local VfxMeshPool = {}

local BUDGET = { Full = 120, Reduced = 50 }
local HIGHLIGHT_BUDGET = { Full = 12, Reduced = 6 }
local SCROLL_BUDGET = 4
local LIFETIME = 20 -- seconds; longer than the longest Q (5.5 s) plus its tail
local PREWARM_PER_NAME = 1 -- parked pairs per kit mesh created when the overhaul switches on
-- Pieces a single cast uses many times (Heavy debris is 14, Ultimate 30; streak and ring bursts)
-- get more parked pairs, so the first cast does not clone dozens of parts mid-release.
local PREWARM_EXTRA = { BrickChunk = 14, StudCluster = 6, BrickPlate = 6, Shard = 6, StreakSheaf = 6, ShockDisc = 3, WindLines = 3, Brick2x4 = 4 }
local PARK = CFrame.new(0, -4096, 0)
local DEFAULT_OUTLINE = Color3.fromRGB(16, 12, 26)
local ENERGY_MATERIALS = { [Enum.Material.Neon] = true, [Enum.Material.Glass] = true, [Enum.Material.ForceField] = true }
local TRANSLUCENT_MATERIALS = { [Enum.Material.Glass] = true, [Enum.Material.ForceField] = true }
local HULL_FADE_LIMIT = 0.25 -- energy transparency above which an inverted-hull outline is hidden
local BRICK_MATERIALS = { [Enum.Material.SmoothPlastic] = true, [Enum.Material.Plastic] = true }
local LOOSE = "_loose"

local templates = {} -- name -> { energy = MeshPart, outline = MeshPart }
local loading = {} -- name -> true while a template loads
local free = {} -- name -> { pair, ... }
local casts = {} -- castId -> { quality, parts, highlights, scrolls, handles = { [handle] = true } }
local spinners = {} -- handle -> true
local highlightPool = {}
local counters = { created = 0, acquired = 0, released = 0, denied = 0, active = 0, peakActive = 0, loadFailures = 0, expired = 0 }
local warned = {}
local folder: Folder? = nil
local stepConnection: RBXScriptConnection? = nil

local Handle = {}
Handle.__index = Handle

local function warnOnce(key: string, message: string)
	if not warned[key] then
		warned[key] = true
		warn("[VfxMeshPool] " .. message)
	end
end

function VfxMeshPool.Enabled(): boolean
	return ReplicatedStorage:GetAttribute("AbilityOverhaul") == true
end

local function getFolder(): Folder
	if folder and folder.Parent then
		return folder
	end
	local existing = Workspace:FindFirstChild("VfxMeshPool")
	if existing and existing:IsA("Folder") then
		folder = existing
	else
		local f = Instance.new("Folder")
		f.Name = "VfxMeshPool"
		f.Parent = Workspace
		folder = f
	end
	return folder :: Folder
end

local function configure(part: MeshPart)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Massless = true
	part.Locked = true
	pcall(function()
		part.EnableFluidForces = false
	end)
	pcall(function()
		(part :: any).AudioCanCollide = false
	end)
	part.Transparency = 1
	part.CFrame = PARK
end

local function createMeshPart(meshId: string): MeshPart?
	local numeric = tonumber(string.match(meshId, "(%d+)$"))
	local options = { CollisionFidelity = Enum.CollisionFidelity.Box, RenderFidelity = Enum.RenderFidelity.Precise }
	local attempts = {
		function()
			return AssetService:CreateMeshPartAsync(Content.fromAssetId(numeric :: number), options)
		end,
		function()
			return (AssetService :: any):CreateMeshPartAsync(meshId, options)
		end,
		function()
			return (AssetService :: any):CreateMeshPartAsync(meshId)
		end,
	}
	local lastError
	for _, attempt in attempts do
		local ok, result = pcall(attempt)
		if ok and typeof(result) == "Instance" and result:IsA("MeshPart") then
			return result
		end
		lastError = result
	end
	warnOnce("load:" .. meshId, "could not load mesh " .. meshId .. ": " .. tostring(lastError))
	return nil
end

-- Loads (or finds) the energy and outline templates for a kit entry. Yields the first time.
local function ensureTemplate(name: string): boolean
	if templates[name] then
		return true
	end
	while loading[name] do
		task.wait()
	end
	if templates[name] then
		return true
	end
	local entry = MeshKit.Get(name)
	if not entry then
		return false
	end
	loading[name] = true
	local prepared = ReplicatedStorage:FindFirstChild("VfxMeshKitTemplates")
	local energy = prepared and prepared:FindFirstChild(name)
	local outline = prepared and prepared:FindFirstChild(name .. "Outline")
	energy = if energy and energy:IsA("MeshPart") then energy:Clone() else createMeshPart(entry.meshId)
	outline = if outline and outline:IsA("MeshPart") then outline:Clone() else createMeshPart(entry.outlineMeshId)
	loading[name] = nil
	if not energy or not outline then
		counters.loadFailures += 1
		return false
	end
	energy.Name = name
	outline.Name = name .. "Outline"
	configure(energy)
	configure(outline)
	outline.Material = Enum.Material.SmoothPlastic
	outline.Color = DEFAULT_OUTLINE
	templates[name] = { energy = energy, outline = outline }
	return true
end

-- Puts the uploaded asset mesh back on a part that played an EditableMesh UV scroll.
local function restoreMesh(part: MeshPart, name: string)
	local t = templates[name]
	if not t then
		return
	end
	local size = part.Size
	local ok, err = pcall(function()
		part:ApplyMesh(t.energy)
	end)
	part.Size = size
	if not ok then
		warnOnce("restore:" .. name, "could not restore the mesh of " .. name .. ": " .. tostring(err))
	end
end

local function newPair(name: string)
	local t = templates[name]
	local pair = { energy = t.energy:Clone(), outline = t.outline:Clone() }
	pair.energy.Parent = getFolder()
	pair.outline.Parent = getFolder()
	counters.created += 2
	return pair
end

-- perName = parked pairs per mesh; "auto" uses PREWARM_PER_NAME plus PREWARM_EXTRA. Creation is
-- spread over frames so switching the overhaul on never stalls a frame.
function VfxMeshPool.Prewarm(names: { string }?, perName: (number | string)?)
	local list = names or MeshKit.Order
	local pending = #list
	for _, name in list do
		task.spawn(function()
			ensureTemplate(name)
			pending -= 1
		end)
	end
	while pending > 0 do
		task.wait()
	end
	local made = 0
	for _, name in list do
		if templates[name] then
			free[name] = free[name] or {}
			local want = if perName == "auto" then (PREWARM_EXTRA[name] or PREWARM_PER_NAME) else (perName :: number?) or 0
			for _ = #free[name] + 1, want do
				table.insert(free[name], newPair(name))
				made += 1
				if made % 24 == 0 then
					task.wait()
				end
			end
		end
	end
end

local function castState(castId: any, quality: string)
	local c = casts[castId]
	if not c then
		c = { quality = quality, parts = 0, highlights = 0, scrolls = 0, handles = {}, peakParts = 0, deadline = 0 }
		casts[castId] = c
	else
		c.quality = quality
	end
	return c
end

-- Safety net: release a cast whose caller never ended it once its deadline passes.
local function scheduleExpiry(castId: any, cast, lifetime: number)
	cast.deadline = math.max(cast.deadline, os.clock() + lifetime)
	if cast.expiryScheduled or cast.deadline == math.huge then
		return
	end
	cast.expiryScheduled = true
	local function check()
		if casts[castId] ~= cast then
			return
		end
		local remaining = cast.deadline - os.clock()
		if remaining == math.huge then
			cast.expiryScheduled = false
		elseif remaining > 0 then
			task.delay(remaining + 0.05, check)
		else
			counters.expired += 1
			warnOnce("expire:" .. tostring(castId), "cast " .. tostring(castId) .. " was not released; expiring its geometry")
			VfxMeshPool.ReleaseCast(castId)
		end
	end
	task.delay(lifetime + 0.05, check)
end

local function stepper(dt: number)
	local parts, frames = {}, {}
	for h in spinners do
		if h.spin then
			h.angle = (h.angle + h.spin * dt) % (2 * math.pi)
		end
		if h.scroll then
			local s = h.scroll
			s.u = (s.u + s.du * dt) % 1
			s.v = (s.v + s.dv * dt) % 1
			local offset = Vector2.new(s.u, s.v)
			for id, base in s.base do
				s.mesh:SetUV(id, base + offset)
			end
		end
		if h.spin then
			h:_frames(parts, frames)
		end
	end
	if #parts > 0 then
		Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
	if next(spinners) == nil and stepConnection then
		stepConnection:Disconnect()
		stepConnection = nil
	end
end

local function watch(h)
	spinners[h] = true
	if not stepConnection then
		stepConnection = RunService.RenderStepped:Connect(stepper)
	end
end

function VfxMeshPool.Acquire(name: string, opts: { [string]: any }?)
	local o = opts or {}
	if not VfxMeshPool.Enabled() then
		return nil
	end
	local entry = MeshKit.Get(name)
	if not entry then
		warnOnce("name:" .. name, "unknown kit mesh " .. tostring(name))
		return nil
	end
	local quality = if o.quality == "Reduced" then "Reduced" else "Full"
	local castId = if o.castId ~= nil then o.castId else LOOSE
	local cast = castState(castId, quality)
	local limit = BUDGET[quality]
	local outlineMode = o.outline
	if outlineMode == nil then
		outlineMode = entry.outlineDefault
	end
	local hull = outlineMode == true or outlineMode == "hull"
	local highlight = outlineMode == "highlight"
	local material = o.material
	local allowed = if entry.kind == "brick" then BRICK_MATERIALS else ENERGY_MATERIALS
	if material == nil or not allowed[material] then
		if material ~= nil then
			warnOnce("mat:" .. tostring(material) .. entry.kind, tostring(material) .. " is not a " .. entry.kind .. " material; using the default")
		end
		material = if entry.kind == "brick" then Enum.Material.SmoothPlastic else Enum.Material.Neon
	end
	-- An inverted hull only renders while both it and its energy part are opaque (see SetTransparency).
	-- Glass, ForceField and parts that start translucent get the Highlight outline instead.
	if hull and (TRANSLUCENT_MATERIALS[material] or (o.transparency or 0) > HULL_FADE_LIMIT) then
		hull, highlight = false, true
	end
	if cast.parts + 1 > limit then
		counters.denied += 1
		return nil
	end
	if hull and cast.parts + 2 > limit then
		hull = false
	end
	if highlight and cast.highlights + 1 > HIGHLIGHT_BUDGET[quality] then
		highlight = false
	end
	if not ensureTemplate(name) then
		if next(cast.handles) == nil and casts[castId] == cast then
			casts[castId] = nil
		end
		return nil
	end
	local list = free[name]
	local pair = if list and #list > 0 then table.remove(list) else newPair(name)
	local h = setmetatable({
		Name = name,
		Entry = entry,
		Part = pair.energy,
		Outline = if hull then pair.outline else nil,
		Highlight = nil,
		CastId = castId,
		Size = entry.nativeSize,
		Pivot = PARK,
		angle = 0,
		spin = nil,
		scroll = nil,
		pair = pair,
		count = if hull then 2 else 1,
		released = false,
		transparency = 0,
	}, Handle)
	pair.energy.Material = material
	pair.energy.Color = o.color or (if entry.kind == "brick" then Color3.fromRGB(200, 200, 204) else Color3.new(1, 1, 1))
	pair.energy.Reflectance = 0
	pair.outline.Material = Enum.Material.SmoothPlastic
	pair.outline.Color = o.outlineColor or DEFAULT_OUTLINE
	if highlight then
		local hl = table.remove(highlightPool) or Instance.new("Highlight")
		hl.FillTransparency = 1
		hl.OutlineTransparency = 0
		hl.OutlineColor = o.outlineColor or DEFAULT_OUTLINE
		hl.DepthMode = Enum.HighlightDepthMode.Occluded
		hl.Adornee = pair.energy
		hl.Enabled = true
		hl.Parent = pair.energy
		h.Highlight = hl
		cast.highlights += 1
	end
	cast.parts += h.count
	cast.peakParts = math.max(cast.peakParts, cast.parts)
	cast.handles[h] = true
	scheduleExpiry(castId, cast, o.lifetime or LIFETIME)
	counters.acquired += 1
	counters.active += h.count
	counters.peakActive = math.max(counters.peakActive, counters.active)
	local size = o.size or (if o.scale then entry.nativeSize * o.scale else entry.nativeSize * 8)
	h.Size = size
	h:_resize()
	h:SetTransparency(o.transparency or 0)
	h:PivotTo(o.cframe or CFrame.new())
	return h
end

function Handle:_resize()
	local e = self.Entry
	local k = self.Size / e.nativeSize
	self.pivotLocal = e.pivot * k
	self.Part.Size = self.Size
	self.Part.PivotOffset = CFrame.new(self.pivotLocal)
	if self.Outline then
		self.Outline.Size = e.outlineNativeSize * k
		self.outlineLocal = e.outlineOffset * k
	end
end

function Handle:_frames(parts, frames)
	local cf = self.Pivot * CFrame.Angles(0, self.angle, 0) * CFrame.new(-self.pivotLocal)
	table.insert(parts, self.Part)
	table.insert(frames, cf)
	if self.Outline then
		table.insert(parts, self.Outline)
		table.insert(frames, cf * CFrame.new(self.outlineLocal))
	end
end

function Handle:PivotTo(cframe: CFrame)
	if self.released then
		return
	end
	self.Pivot = cframe
	local parts, frames = {}, {}
	self:_frames(parts, frames)
	Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

function Handle:GetPivot(): CFrame
	return self.Pivot
end

function Handle:SetSize(size: Vector3)
	if self.released then
		return
	end
	self.Size = size
	self:_resize()
	self:PivotTo(self.Pivot)
end

function Handle:SetScale(k: number)
	self:SetSize(self.Entry.nativeSize * k)
end

function Handle:SetColor(color: Color3)
	self.Part.Color = color
end

function Handle:SetOutlineColor(color: Color3)
	self.pair.outline.Color = color
	if self.Highlight then
		self.Highlight.OutlineColor = color
	end
end

-- A translucent inverted hull sorts over its own translucent energy part (and over any translucent
-- mesh inside it) and turns the whole silhouette black, measured in Play on 29 Nov. So the hull stays
-- opaque through the first HULL_FADE_LIMIT of a fade, where the energy blends over its dark interior,
-- and then drops out; the energy part keeps fading alone. A Highlight outline fades with the part.
function Handle:SetTransparency(t: number)
	if self.released then
		return
	end
	self.transparency = t
	self.Part.Transparency = t
	if self.Outline then
		self.Outline.Transparency = if t <= HULL_FADE_LIMIT then 0 else 1
	end
	if self.Highlight then
		self.Highlight.OutlineTransparency = t
	end
end

function Handle:Spin(radiansPerSecond: number)
	if self.released then
		return
	end
	self.spin = radiansPerSecond
	watch(self)
end

function Handle:StopSpin()
	self.spin = nil
	if not self.scroll then
		spinners[self] = nil
	end
end

-- EditableMesh UV scrolling for entries with uv = true. Costs CPU every frame; at most four per cast.
function Handle:ScrollUV(uPerSecond: number, vPerSecond: number, textureId: string?): boolean
	if self.released or self.scroll then
		return self.scroll ~= nil
	end
	if not self.Entry.uv then
		warnOnce("uv:" .. self.Name, self.Name .. " has no clean UVs for scrolling")
		return false
	end
	local cast = casts[self.CastId]
	if cast.scrolls >= SCROLL_BUDGET then
		return false
	end
	-- Reserve the slot before yielding so two scrolls in one frame cannot exceed the budget.
	cast.scrolls += 1
	local numeric = tonumber(string.match(self.Entry.meshId, "(%d+)$"))
	local ok, mesh = pcall(function()
		return AssetService:CreateEditableMeshAsync(Content.fromAssetId(numeric :: number))
	end)
	if not ok or not mesh then
		cast.scrolls -= 1
		warnOnce("em:" .. self.Name, "EditableMesh unavailable for " .. self.Name .. ": " .. tostring(mesh))
		return false
	end
	local base = {}
	for _, id in mesh:GetUVs() do
		base[id] = mesh:GetUV(id)
	end
	-- MeshContent is read-only to scripts: build a live MeshPart from the EditableMesh and ApplyMesh it.
	-- The asset's vertices are already centred on its bounding box, so the part does not shift.
	local size = self.Part.Size
	local applied, err = pcall(function()
		local live = AssetService:CreateMeshPartAsync(Content.fromObject(mesh))
		self.Part:ApplyMesh(live)
		live:Destroy()
	end)
	if not applied then
		mesh:Destroy()
		cast.scrolls -= 1
		warnOnce("mc:" .. self.Name, "could not apply the EditableMesh: " .. tostring(err))
		return false
	end
	if self.released then
		-- Released while the mesh loaded: put the asset mesh back before the part is reused.
		restoreMesh(self.Part, self.Name)
		mesh:Destroy()
		cast.scrolls -= 1
		return false
	end
	self.Part.Size = size
	if textureId then
		self.Part.TextureID = textureId
	end
	self.scroll = { mesh = mesh, base = base, u = 0, v = 0, du = uPerSecond, dv = vPerSecond }
	watch(self)
	return true
end

function Handle:_stopScroll()
	local s = self.scroll
	if not s then
		return
	end
	self.scroll = nil
	restoreMesh(self.Part, self.Name)
	self.Part.TextureID = ""
	s.mesh:Destroy()
	local cast = casts[self.CastId]
	if cast then
		cast.scrolls -= 1
	end
end

function Handle:Release()
	VfxMeshPool.Release(self)
end

function VfxMeshPool.Release(h)
	if not h or h.released then
		return
	end
	h:_stopScroll()
	h.released = true
	h.spin = nil
	spinners[h] = nil
	local pair = h.pair
	pair.energy.Transparency = 1
	pair.outline.Transparency = 1
	local hadHighlight = h.Highlight ~= nil
	if h.Highlight then
		h.Highlight.Enabled = false
		h.Highlight.Adornee = nil
		h.Highlight.Parent = nil
		table.insert(highlightPool, h.Highlight)
		h.Highlight = nil
	end
	Workspace:BulkMoveTo({ pair.energy, pair.outline }, { PARK, PARK }, Enum.BulkMoveMode.FireCFrameChanged)
	free[h.Name] = free[h.Name] or {}
	table.insert(free[h.Name], pair)
	local cast = casts[h.CastId]
	if cast then
		cast.parts -= h.count
		if hadHighlight then
			cast.highlights -= 1
		end
		cast.handles[h] = nil
		if next(cast.handles) == nil then
			casts[h.CastId] = nil
		end
	end
	counters.released += 1
	counters.active -= h.count
end

function VfxMeshPool.ReleaseCast(castId: any, delay: number?)
	if delay and delay > 0 then
		local scheduled = casts[castId]
		task.delay(delay, function()
			if scheduled and casts[castId] == scheduled then
				VfxMeshPool.ReleaseCast(castId)
			end
		end)
		return
	end
	local cast = casts[castId]
	if not cast then
		return
	end
	local list = {}
	for h in cast.handles do
		table.insert(list, h)
	end
	for _, h in list do
		VfxMeshPool.Release(h)
	end
	casts[castId] = nil
end

-- Stacked shells that counter-rotate: shell i is (1 + step * i) times the base size, alternates
-- direction and turns faster outward. Only the innermost shell gets an outline unless outlineAll.
function VfxMeshPool.Shells(name: string, opts: { [string]: any }?)
	local o = opts or {}
	local entry = MeshKit.Get(name)
	if not entry then
		return nil
	end
	local count = o.count or 3
	local step = o.step or 0.12
	local rate = o.rate or 1.1
	local base = o.size or entry.nativeSize * (o.scale or 8)
	local group = { handles = {}, factors = {}, alphas = {} }
	for i = 0, count - 1 do
		local f = 1 + step * i
		local h = VfxMeshPool.Acquire(name, {
			material = o.material,
			color = o.color,
			transparency = math.min(0.95, (o.transparency or 0.15) + i * (o.transparencyStep or 0.2)),
			outline = if i == 0 or o.outlineAll then o.outline else false,
			outlineColor = o.outlineColor,
			quality = o.quality,
			castId = o.castId,
			lifetime = o.lifetime,
			size = base * f,
			cframe = o.cframe,
		})
		if h then
			h:Spin(rate * (if i % 2 == 0 then 1 else -1) * (1 + 0.35 * i))
			table.insert(group.handles, h)
			table.insert(group.factors, f)
			table.insert(group.alphas, h.transparency)
		end
	end
	-- Fades every shell together, keeping the outer shells proportionally fainter.
	function group:SetTransparency(t: number)
		for i, h in self.handles do
			h:SetTransparency(1 - (1 - t) * (1 - self.alphas[i]))
		end
	end
	function group:PivotTo(cframe: CFrame)
		for _, h in self.handles do
			h:PivotTo(cframe)
		end
	end
	function group:SetSize(size: Vector3)
		for i, h in self.handles do
			h:SetSize(size * self.factors[i])
		end
	end
	function group:Release()
		for _, h in self.handles do
			VfxMeshPool.Release(h)
		end
		table.clear(self.handles)
	end
	return group
end

function VfxMeshPool.Counters()
	local freeCount, castCount, templateCount = 0, 0, 0
	for _, list in free do
		freeCount += #list * 2
	end
	for _ in casts do
		castCount += 1
	end
	for _ in templates do
		templateCount += 1
	end
	local perCast = {}
	for id, c in casts do
		perCast[tostring(id)] = {
			quality = c.quality,
			parts = c.parts,
			peakParts = c.peakParts,
			budget = BUDGET[c.quality],
			highlights = c.highlights,
			scrolls = c.scrolls,
		}
	end
	return {
		active = counters.active,
		free = freeCount,
		created = counters.created,
		acquired = counters.acquired,
		released = counters.released,
		denied = counters.denied,
		expired = counters.expired,
		peakActive = counters.peakActive,
		loadFailures = counters.loadFailures,
		templates = templateCount,
		casts = castCount,
		perCast = perCast,
		folderChildren = if folder then #folder:GetChildren() else 0,
	}
end

-- Studio-only test entry points, callable from execute_luau in the Play client context:
--   require(controllers.VfxMeshPool).Test("cast", { quality = "Full" | "Reduced", hold = seconds })
--                    fills one cast to its part budget and reports the counters
--   .Test("fullcast", { quality })  plays a Heavy E choreography (2 s) and samples the counters per stage
--   .Test("spin")    spawns the symmetric meshes spinning beside the local character
--   .Test("scroll", { textureId })  EditableMesh UV scrolling on BeamCylinder
--   .Test("verify")  checks every loaded template's mesh ID and mesh size against the manifest
--   .Test("expire")  shows the lifetime safety net releasing a cast nobody ended
--   .Test("clear")   releases every test cast
local testHandles = {}
function VfxMeshPool.Test(action: string, args: { [string]: any }?)
	assert(RunService:IsStudio(), "VfxMeshPool.Test runs only in Studio")
	local a = args or {}
	local player = game:GetService("Players").LocalPlayer
	local root = player and player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local origin = if a.origin then a.origin elseif root then (root :: BasePart).CFrame * CFrame.new(0, -3, -30) else CFrame.new(0, 0, -30)
	origin = CFrame.new(origin.Position) * CFrame.fromEulerAnglesYXZ(0, select(2, origin:ToEulerAnglesYXZ()), 0)
	if action == "clear" then
		for _, id in { "test-cast", "test-spin", "test-scroll", "test-fullcast", "test-board" } do
			VfxMeshPool.ReleaseCast(id)
		end
		for _, g in testHandles do
			g:Release()
		end
		table.clear(testHandles)
		return VfxMeshPool.Counters()
	elseif action == "cast" then
		local quality = a.quality or "Full"
		local t0 = os.clock()
		VfxMeshPool.Prewarm(nil, 0)
		local loadSeconds = os.clock() - t0
		local acquired, i = {}, 0
		while true do
			local name = MeshKit.Order[(i % #MeshKit.Order) + 1]
			i += 1
			local col, row = (i - 1) % 12, (i - 1) // 12
			local h = VfxMeshPool.Acquire(name, {
				castId = "test-cast", quality = quality, scale = 6, lifetime = math.huge,
				color = Color3.fromHSV((i * 0.07) % 1, 0.7, 1),
				cframe = origin * CFrame.new((col - 5.5) * 9, 4, -row * 9),
			})
			if not h then
				break
			end
			table.insert(acquired, h)
			if i > 400 then
				break
			end
		end
		local during = VfxMeshPool.Counters()
		task.wait(a.hold or 0)
		VfxMeshPool.ReleaseCast("test-cast")
		local after = VfxMeshPool.Counters()
		return { quality = quality, handles = #acquired, loadSeconds = loadSeconds, during = during, after = after }
	elseif action == "spin" then
		local q = a.quality or "Full"
		local layout = {
			{ "FunnelTornado", 26, Color3.fromRGB(120, 230, 255), 1.6 },
			{ "RingWall", 30, Color3.fromRGB(255, 170, 60), 1.0 },
			{ "ConeSpeed", 18, Color3.fromRGB(190, 255, 150), 2.2 },
			{ "PillarColumn", 30, Color3.fromRGB(255, 120, 200), 1.4 },
			{ "SpiralDisc", 30, Color3.fromRGB(170, 120, 255), -1.2 },
			{ "SigilRing", 26, Color3.fromRGB(255, 230, 120), 0.6 },
			{ "HelixRibbon", 22, Color3.fromRGB(120, 255, 210), 2.0 },
			{ "ShockDisc", 30, Color3.fromRGB(255, 255, 255), 0.8 },
			{ "ConeShock", 20, Color3.fromRGB(200, 220, 255), 1.5 },
			{ "DomeHex", 24, Color3.fromRGB(110, 200, 255), 0.5 },
		}
		VfxMeshPool.Prewarm({ "FunnelTornado", "FunnelBands", "SphereShell", "RingWall", "ConeSpeed", "PillarColumn",
			"SpiralDisc", "SigilRing", "HelixRibbon", "ShockDisc", "ConeShock", "DomeHex" }, 0)
		for n, row in layout do
			local name, extent, color, rate = row[1], row[2], row[3], row[4]
			local x = ((n - 1) % 5 - 2) * 34
			local z = -((n - 1) // 5) * 40
			local h = VfxMeshPool.Acquire(name, {
				castId = "test-spin", quality = q, lifetime = math.huge, color = color,
				size = MeshKit.SizeFor(name, extent, "Max"),
				material = if name == "DomeHex" then Enum.Material.ForceField else Enum.Material.Neon,
				cframe = origin * CFrame.new(x, 0, z),
			})
			if h then
				h:Spin(rate)
			end
			if name == "FunnelTornado" and h then
				local bands = VfxMeshPool.Acquire("FunnelBands", {
					castId = "test-spin", quality = q, lifetime = math.huge, color = Color3.fromRGB(230, 250, 255),
					size = (MeshKit.Get("FunnelBands") :: any).nativeSize * (h.Size.Y / (MeshKit.Get("FunnelTornado") :: any).nativeSize.Y),
					cframe = origin * CFrame.new(x, 0, z),
				})
				if bands then
					bands:Spin(-2.4)
				end
			end
		end
		local shells = VfxMeshPool.Shells("SphereShell", {
			castId = "test-spin", quality = q, lifetime = math.huge, count = 3, scale = 12, material = Enum.Material.ForceField,
			color = Color3.fromRGB(255, 120, 90), outline = false, cframe = origin * CFrame.new(0, 10, -80),
		})
		if shells then
			table.insert(testHandles, shells)
		end
		return VfxMeshPool.Counters()
	elseif action == "scroll" then
		VfxMeshPool.Prewarm({ "BeamCylinder" }, 0)
		local h = VfxMeshPool.Acquire("BeamCylinder", {
			castId = "test-scroll", size = Vector3.new(10, 60, 10), color = Color3.fromRGB(255, 200, 120),
			lifetime = math.huge,
			cframe = origin * CFrame.new(0, 6, 0) * CFrame.Angles(-math.pi / 2, 0, 0),
		})
		local ok = h and h:ScrollUV(0, 1.5, a.textureId)
		-- A fifth scroll in the same cast must be refused (four per cast).
		local extra = {}
		for k = 1, 4 do
			local e = VfxMeshPool.Acquire("RingWall", {
				castId = "test-scroll", scale = 14, lifetime = math.huge,
				cframe = origin * CFrame.new(-30 + k * 12, 0, -30),
			})
			table.insert(extra, e and e:ScrollUV(1, 0, a.textureId) or false)
		end
		return { scrolling = ok, extraScrolls = extra, counters = VfxMeshPool.Counters() }
	elseif action == "expire" then
		-- A cast whose caller never calls ReleaseCast is released by its lifetime.
		local before = counters.expired
		local h = VfxMeshPool.Acquire("ShockDisc", { castId = "test-expire", lifetime = 0.5, scale = 10, cframe = origin })
		local acquired = h ~= nil and casts["test-expire"] ~= nil
		task.wait(0.8)
		return {
			acquired = acquired,
			releasedByExpiry = h ~= nil and h.released and casts["test-expire"] == nil,
			expiredCounter = counters.expired - before,
		}
	elseif action == "verify" then
		VfxMeshPool.Prewarm(nil, 0)
		local bad, checked, worst = {}, 0, 0
		for _, name in MeshKit.Order do
			local t = templates[name]
			local entry = MeshKit.Get(name) :: any
			if not t then
				table.insert(bad, name .. ": template missing")
				continue
			end
			checked += 1
			local expectE = entry.nativeSize * 8
			local expectO = entry.outlineNativeSize * 8
			local de = (t.energy.MeshSize - expectE).Magnitude
			local dO = (t.outline.MeshSize - expectO).Magnitude
			worst = math.max(worst, de, dO)
			if t.energy.MeshId ~= entry.meshId or t.outline.MeshId ~= entry.outlineMeshId then
				table.insert(bad, name .. ": mesh id " .. t.energy.MeshId .. " / " .. t.outline.MeshId)
			end
			if de > 0.01 or dO > 0.01 then
				table.insert(bad, string.format("%s: mesh size off by %.4f / %.4f", name, de, dO))
			end
		end
		return { checked = checked, problems = bad, worstSizeError = worst, loadFailures = counters.loadFailures }
	elseif action == "fullcast" then
		-- A Heavy E modelled on the design's floor frame (Fresh 25:15): ground sigil and rising wind at
		-- wind-up, then an erupting helix column inside a counter-rotating funnel, a dome of arcs,
		-- expanding shock rings, a contact star, a floor crack, radial streaks and brick debris.
		-- Timeline 0.6 s wind-up, 0.1 s release, 1.3 s tail, then ReleaseCast, as the Cast Director's End.
		local quality = a.quality or "Full"
		local reduced = quality == "Reduced"
		local id = "test-fullcast"
		VfxMeshPool.ReleaseCast(id)
		VfxMeshPool.Prewarm({ "SigilRing", "WindLines", "PillarColumn", "HelixRibbon", "FunnelTornado", "FunnelBands",
			"SphereShell", "DomeSmooth", "ShockDisc", "StarBurst", "CrackPlane", "StreakSheaf", "BrickChunk" }, 0)
		local floor = origin
		if root then
			local params = RaycastParams.new()
			params.FilterDescendantsInstances = { player.Character :: Model, getFolder() }
			local hit = Workspace:Raycast((root :: BasePart).Position, Vector3.new(0, -60, 0), params)
			local y = if hit then hit.Position.Y else (root :: BasePart).Position.Y - 3
			local look = (root :: BasePart).CFrame.LookVector * Vector3.new(1, 0, 1)
			local at = (root :: BasePart).Position + look.Unit * 26
			floor = CFrame.lookAt(Vector3.new(at.X, y, at.Z), Vector3.new(at.X, y, at.Z) + look)
		end
		local gold, core, hot = Color3.fromRGB(255, 196, 72), Color3.fromRGB(255, 120, 40), Color3.fromRGB(255, 250, 225)
		local opts = function(extra)
			extra.castId = id
			extra.quality = quality
			return extra
		end
		local t0 = os.clock()
		local samples = {}
		local frames, frameTime, worstFrame = 0, 0, 0
		local frameConn = RunService.RenderStepped:Connect(function(dt)
			frames += 1
			frameTime += dt
			worstFrame = math.max(worstFrame, dt)
		end)
		local function sample(stage: string)
			local c = VfxMeshPool.Counters()
			local pc = c.perCast[id]
			table.insert(samples, {
				stage = stage,
				t = math.round((os.clock() - t0) * 100) / 100,
				castParts = if pc then pc.parts else 0,
				budget = if pc then pc.budget else BUDGET[quality],
				active = c.active,
				free = c.free,
				folderChildren = c.folderChildren,
				denied = c.denied,
			})
		end
		local function run(duration: number, step: (number) -> ())
			local start = os.clock()
			while true do
				local alpha = math.min(1, (os.clock() - start) / duration)
				step(alpha)
				if alpha >= 1 then
					break
				end
				RunService.RenderStepped:Wait()
			end
		end
		sample("before")
		-- Wind-up: sigil opens on the floor, wind lines rise around the caster.
		local sigil = VfxMeshPool.Acquire("SigilRing", opts({ color = gold, size = MeshKit.SizeFor("SigilRing", 8, "X"),
			cframe = floor * CFrame.new(0, 0.1, 0), transparency = 1 }))
		if sigil then
			sigil:Spin(1.4)
		end
		local winds = {}
		for k = 1, (if reduced then 1 else 3) do
			local w = VfxMeshPool.Acquire("WindLines", opts({ color = hot, material = Enum.Material.Neon,
				size = MeshKit.SizeFor("WindLines", 14, "Y"), cframe = floor * CFrame.Angles(0, k * 2.1, 0), transparency = 1 }))
			if w then
				w:Spin(if k % 2 == 0 then -3 else 3)
				table.insert(winds, w)
			end
		end
		run(0.6, function(u)
			if sigil then
				sigil:SetSize(MeshKit.SizeFor("SigilRing", 8 + 26 * u, "X"))
				sigil:SetTransparency(1 - 0.9 * u)
			end
			for k, w in winds do
				w:SetTransparency(1 - 0.75 * u)
				w:SetSize(MeshKit.SizeFor("WindLines", 10 + 8 * u + k, "Y"))
			end
		end)
		sample("windup end")
		-- Release: everything big lands within 0.1 s.
		local pillar = VfxMeshPool.Acquire("PillarColumn", opts({ color = core, cframe = floor, size = Vector3.new(14, 4, 14) }))
		local helix = VfxMeshPool.Acquire("HelixRibbon", opts({ color = hot, cframe = floor, size = MeshKit.SizeFor("HelixRibbon", 6, "Y") }))
		local funnel = VfxMeshPool.Acquire("FunnelTornado", opts({ color = gold, material = Enum.Material.Neon,
			cframe = floor, size = MeshKit.SizeFor("FunnelTornado", 6, "Y"), transparency = 0.2 }))
		local bands = if reduced then nil else VfxMeshPool.Acquire("FunnelBands", opts({ color = hot, cframe = floor,
			size = MeshKit.SizeFor("FunnelBands", 6, "Y") }))
		local dome = if reduced then nil else VfxMeshPool.Acquire("DomeSmooth", opts({ color = Color3.fromRGB(255, 236, 190),
			material = Enum.Material.ForceField, outline = "highlight", cframe = floor, size = MeshKit.SizeFor("DomeSmooth", 20, "X") }))
		local shells = if reduced then nil else VfxMeshPool.Shells("SphereShell", { castId = id, quality = quality, count = 3,
			material = Enum.Material.ForceField, color = core, outline = false, size = MeshKit.SizeFor("SphereShell", 10, "Max"),
			cframe = floor * CFrame.new(0, 30, 0), rate = 2 })
		local rings = {}
		for k = 1, (if reduced then 1 else 2) do
			local r = VfxMeshPool.Acquire("ShockDisc", opts({ color = if k == 1 then hot else gold, cframe = floor * CFrame.new(0, 0.2 * k, 0),
				size = MeshKit.SizeFor("ShockDisc", 12, "X") }))
			if r then
				r:Spin(if k == 1 then 0.8 else -0.6)
				table.insert(rings, r)
			end
		end
		local star = VfxMeshPool.Acquire("StarBurst", opts({ color = hot, size = MeshKit.SizeFor("StarBurst", 16, "X"),
			cframe = floor * CFrame.new(0, 8, 0) * CFrame.Angles(0, math.pi, 0) }))
		local crack = VfxMeshPool.Acquire("CrackPlane", opts({ color = core, size = MeshKit.SizeFor("CrackPlane", 30, "X"),
			cframe = floor * CFrame.new(0, 0.15, 0) * CFrame.Angles(-math.pi / 2, 0, 0) }))
		local streaks = {}
		if not reduced then
			for k = 1, 6 do
				local s = VfxMeshPool.Acquire("StreakSheaf", opts({ color = hot, size = MeshKit.SizeFor("StreakSheaf", 26, "Z"),
					cframe = floor * CFrame.Angles(0, k * math.pi / 3, 0) * CFrame.new(0, 3, -24) }))
				if s then
					table.insert(streaks, s)
				end
			end
		end
		local debris = {}
		if not reduced then
			for k = 1, 14 do
				local ang = k * 2.39996
				local d = VfxMeshPool.Acquire("BrickChunk", opts({ color = Color3.fromRGB(150, 140, 128),
					material = Enum.Material.SmoothPlastic, size = MeshKit.SizeFor("BrickChunk", 2 + (k % 3), "X"),
					cframe = floor * CFrame.new(math.cos(ang) * 6, 1, math.sin(ang) * 6) }))
				if d then
					table.insert(debris, { h = d, ang = ang, v = 30 + (k % 5) * 6 })
				end
			end
		end
		run(0.1, function(u)
			local e = 1 - (1 - u) ^ 3
			if pillar then
				pillar:SetSize(Vector3.new(14, 4 + 40 * e, 14))
			end
			if helix then
				helix:SetSize(MeshKit.SizeFor("HelixRibbon", 6 + 26 * e, "Y"))
			end
			if funnel then
				funnel:SetSize(MeshKit.SizeFor("FunnelTornado", 6 + 22 * e, "Y"))
			end
			if bands and funnel then
				-- Same scale factor as the funnel, so the bands nest 6% outside it.
				local k = funnel.Size.Y / (MeshKit.Get("FunnelTornado") :: any).nativeSize.Y
				bands:SetSize((MeshKit.Get("FunnelBands") :: any).nativeSize * k)
			end
			if crack then
				crack:SetSize(MeshKit.SizeFor("CrackPlane", 14 + 26 * e, "X"))
			end
		end)
		for _, h in { pillar, helix, funnel, bands } do
			if h then
				h:Spin(if h == bands then -2.6 else (if h == funnel then 1.8 else 2.4))
			end
		end
		sample("release peak")
		-- Tail: rings expand, debris flies, layers fade; the floor crack outlives the column.
		run(1.3, function(u)
			local fade = u * u
			for k, r in rings do
				r:SetSize(MeshKit.SizeFor("ShockDisc", 12 + (60 + 20 * k) * (1 - (1 - u) ^ 2), "X"))
				r:SetTransparency(fade)
			end
			for _, h in { pillar, helix, funnel, bands, sigil } do
				if h then
					h:SetTransparency(math.min(1, 0.1 + fade * 1.05))
				end
			end
			for _, w in winds do
				w:SetTransparency(math.min(1, 0.25 + u * 1.5))
			end
			if dome then
				dome:SetSize(MeshKit.SizeFor("DomeSmooth", 20 + 30 * u, "X"))
				dome:SetTransparency(0.2 + 0.8 * u)
			end
			if shells then
				shells:SetTransparency(0.1 + 0.9 * u)
			end
			if star then
				star:SetTransparency(math.min(1, u * 4))
				star:SetSize(MeshKit.SizeFor("StarBurst", 16 + 14 * u, "X"))
			end
			if crack then
				crack:SetTransparency(0.6 * fade)
			end
			for k, s in streaks do
				s:PivotTo(floor * CFrame.Angles(0, k * math.pi / 3, 0) * CFrame.new(0, 3, -24 - 30 * u))
				s:SetTransparency(math.min(1, u * 1.6))
			end
			local tt = u * 1.3
			for _, d in debris do
				local r = 6 + 14 * tt
				local y = 1 + d.v * tt - 0.5 * 60 * tt * tt
				d.h:PivotTo(floor * CFrame.new(math.cos(d.ang) * r, math.max(0.5, y), math.sin(d.ang) * r) * CFrame.Angles(tt * 5, d.ang, tt * 3))
			end
			if u > 0.45 and not samples[4] then
				sample("tail")
			end
		end)
		sample("tail end")
		VfxMeshPool.ReleaseCast(id)
		frameConn:Disconnect()
		sample("after ReleaseCast")
		return {
			quality = quality,
			samples = samples,
			avgFrameMs = math.round(frameTime / math.max(1, frames) * 100000) / 100,
			worstFrameMs = math.round(worstFrame * 100000) / 100,
		}
	end
	error("unknown test " .. tostring(action))
end

if VfxMeshPool.Enabled() then
	task.defer(VfxMeshPool.Prewarm, nil, "auto")
end
ReplicatedStorage:GetAttributeChangedSignal("AbilityOverhaul"):Connect(function()
	if VfxMeshPool.Enabled() then
		task.defer(VfxMeshPool.Prewarm, nil, "auto")
	else
		-- Switched off mid-session: hide every live cast's geometry at once.
		local ids = {}
		for id in casts do
			table.insert(ids, id)
		end
		for _, id in ids do
			VfxMeshPool.ReleaseCast(id)
		end
	end
end)

return VfxMeshPool
