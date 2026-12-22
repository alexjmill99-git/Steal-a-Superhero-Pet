--!nonstrict
-- S42 Meridart species layers for the pet ability overhaul (Phase 4 batch 3, claude-ability-s42-1201).
--
-- Kit: Shared.Pets.AbilityKits.S42 (roster-2 "S42 Meridart": folding space, Tier 3, Rapid, chart blue and gold line).
-- This module draws what is specific to the species on top of the Cast Director's shared spectacle stack: the map
-- geometry (chart-blue sheets with gold gridlines and navy-ink studded undersides, built here as plain parts under
-- Workspace.S42Maps), the gold meridian lines of the hook (one registry per client keyed by the server's planted
-- ids), the hero meshes (VfxMeshPool), the Niagara layers (AbilityFlipbookPlayer: shared Energy/Impact bakes plus the
-- species bakes in Shared.Vfx.S42MeridartNiagara) and the cast performance of the AtlasPetRig swallow. The avatar's
-- body belongs to the universal cast clip (AvatarCastAnimator); S42 adds only a gold glint on the casting hand.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "S42". It listens to EchowingNet.CastFX itself (as S50 does); the Cast
-- Director loads it from controllers/AbilitySpecies.
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at, tailUntil,
-- movement start) on CastDirector.Clock(castId), so hit-stop pauses these layers with the rest of the cast. Casts end
-- on the cast clock only (batch 1 G19). Meridian lines live on the server clock for their planted lifetime.
-- Hook (server op `fold`): abilityKit.hook.fold.lines are the meridians this cast plants (drawn from liveAt to
-- expiresAt), .removed the ones the three-line budget retired, .cross a fold crossing (from, to) drawn as a gold
-- pulse along the line at the move start. A folded cast's footprint is already placed from the fold point.
-- Ownership in motion: the hand glint follows the avatar's Hand every frame; ghost birds and heroes are planted at
-- their server positions (footprint origin, direction and parts).
-- Performance: keyed by anatomical channel, re-posed at RenderPriority.Character + 2 after PetController, only while
-- an S42 cast is active. On the skinned MeridartRig (rebuild b05, BodyPlanProfiles S42) BONE_MAP maps channels to bones
-- on the S13 seam (multiplied onto profile.drives, the rest written absolutely and reset); on the atlas raptor body
-- CHANNELS maps them to articulation groups. No floor raycasts: every hero is placed on the server's footprint.
--
-- Studio entry: S42.Debug(), S42.WaitFreeze(slot, field, offset, kind), S42.FreezeAt, S42.Thaw, S42.LayerLog,
-- S42.Bench(n, frames), S42.Lines(), through the S42StudioBridge BindableFunction on the local player.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local S42 = {}

local KIT_ID = "S42"
local LIB = "Meridart" -- species Niagara library (S42MeridartNiagara, injected below as AbilityLibrary.Meridart)
local player = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local UP = Vector3.yAxis
local rad = math.rad
local PARK = CFrame.new(0, -4096, 0)

local function optional(parent, name)
	local module = parent and parent:FindFirstChild(name)
	if not module or not module:IsA("ModuleScript") then
		return nil
	end
	local ok, result = pcall(require, module)
	return if ok then result else nil
end

local controllers = script.Parent and script.Parent.Parent
if not (controllers and controllers:FindFirstChild("CastDirector")) and player then
	-- A Studio hot-reload copy lives outside the controllers folder; find the live one.
	local scripts = player:FindFirstChild("PlayerScripts")
	local client = scripts and scripts:FindFirstChild("Client")
	controllers = client and client:FindFirstChild("controllers") or controllers
end
local Director = optional(controllers, "CastDirector")
local Pool = optional(controllers, "VfxMeshPool")
local Flip = optional(controllers, "AbilityFlipbookPlayer")
local Ground = optional(controllers, "GroundReaction")
local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local Vfx = SharedFolder:FindFirstChild("Vfx")
-- Species Niagara library (generated S42MeridartNiagara, a flat effect table), injected here as AbilityLibrary.Meridart
-- (L13's method). Effects whose sheets are not uploaded yet are simply absent, and their calls are skipped.
local Species = nil
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("S42MeridartNiagara")
	if libModule and mine then
		local ok, lib = pcall(require, libModule)
		local ok2, entries = pcall(require, mine)
		if ok and ok2 and type(lib) == "table" and type(entries) == "table" and next(entries) ~= nil then
			lib.Meridart = lib.Meridart or entries
			Species = entries
		end
	end
end

-- ── Palette (kit) ────────────────────────────────────────────────────────────────────────────────
local CORE = Color3.fromRGB(255, 244, 206) -- white-hot gold
local BLUE = Color3.fromRGB(34, 78, 206) -- chart ultramarine
local CHART = Color3.fromRGB(26, 52, 150) -- deeper chart blue (alternate map tiles)
local GOLD = Color3.fromRGB(240, 190, 70) -- meridian gold
local GOLD_HOT = Color3.fromRGB(255, 220, 128)
local INK = Color3.fromRGB(14, 20, 52) -- navy ink
local INK_SOFT = Color3.fromRGB(24, 34, 86)
local CREAM = Color3.fromRGB(236, 226, 196) -- Tier 3 accent: chart-paper cream
local TINT = { emissive = GOLD, core = CORE, dark = INK }

local casts = {} -- castId -> state
local lines = {} -- meridian id -> line visual
local ghosts = {} -- casterKey -> { source, birds = { model, model } }
local stats = { accepted = 0, ignored = 0, frames = 0, errors = 0, lastError = nil, meshDenied = 0, recent = {}, poseFrames = 0, poseMicros = 0, poseMaxMicros = 0 }
S42.Stats = stats
local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end
local started = false

-- ── Audio envelope hooks (no sounds yet; S42\deliver\audio-cues.md lists the cues) ───────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function S42.SetAudioHook(fn)
	audioHook = if type(fn) == "function" then fn else nil
end

-- ── Small helpers ────────────────────────────────────────────────────────────────────────────────
local function enabled()
	return true
end

local function serverNow()
	return Workspace:GetServerTimeNow()
end

local function clockOf(castId)
	if Director and Director.Clock then
		local ok, value = pcall(Director.Clock, castId)
		if ok and type(value) == "number" then
			return value
		end
	end
	return serverNow()
end

local function clamp01(x)
	return if x < 0 then 0 elseif x > 1 then 1 else x
end

local function smooth(x)
	x = clamp01(x)
	return x * x * (3 - 2 * x)
end

local function easeOut(x, p)
	return 1 - (1 - clamp01(x)) ^ (p or 2.5)
end

local function easeIn(x, p)
	return clamp01(x) ^ (p or 2.5)
end

local function window(t, a, b)
	return clamp01((t - a) / math.max(1e-3, b - a))
end

-- 1 inside [a, b], ramping in over `fin` and out over `fout`.
local function envelope(t, a, b, fin, fout)
	if t < a or t > b then
		return 0
	end
	return math.min(clamp01((t - a) / math.max(1e-3, fin)), clamp01((b - t) / math.max(1e-3, fout)))
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function unitFlat(v, fallback)
	local f = flat(v)
	if f.Magnitude > 1e-3 then
		return f.Unit
	end
	return fallback or -Vector3.zAxis
end

local function rightOf(direction)
	return Vector3.new(-direction.Z, 0, direction.X)
end

local function rot(p, y, r)
	return CFrame.Angles(rad(p or 0), rad(y or 0), rad(r or 0))
end

local function qualityOf(st)
	if Director and Director.Quality then
		local ok, q = pcall(Director.Quality, st.castId)
		if ok and (q == "Full" or q == "Reduced") then
			st.quality = q
			return q
		end
	end
	if player and player:GetAttribute("ReducedEffects") == true then
		return "Reduced"
	end
	return st.quality or "Full"
end

-- ── Per-layer stage log (first visible, peak and last visible, cast-clock seconds after windupAt) ────────────
local layerLogs = {}
local layerOrder = {}
local function stamp(st, name, amount)
	if not st or not st.t or not amount or amount <= 0 then
		return
	end
	local log = st.layerLog
	if not log then
		log = { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, quality = st.quality,
			clocks = { release = st.releaseAt - st.windupAt, contact = st.contactAt - st.windupAt, tail = st.tailUntil - st.windupAt }, layers = {} }
		st.layerLog = log
		layerLogs[st.castId] = log
		table.insert(layerOrder, st.castId)
		if #layerOrder > 24 then
			layerLogs[table.remove(layerOrder, 1)] = nil
		end
	end
	local relative = math.floor((st.t - st.windupAt) * 1000 + 0.5) / 1000
	local row = log.layers[name]
	if not row then
		row = { first = relative, peak = relative, last = relative, peakAmount = amount }
		log.layers[name] = row
	else
		row.last = relative
		if amount > row.peakAmount then
			row.peakAmount, row.peak = amount, relative
		end
	end
end

-- ── Pooled hero meshes ───────────────────────────────────────────────────────────────────────────
local function mesh(st, name, opts, poolId)
	if not Pool then
		return nil
	end
	opts = opts or {}
	opts.castId = poolId or st.castId
	opts.quality = st.quality
	-- The pool's real-time expiry is only a leak guard (120 s, past any gate hold sequence); casts end on the cast clock.
	opts.lifetime = opts.lifetime or 120
	opts.cframe = opts.cframe or PARK
	local ok, h = pcall(Pool.Acquire, name, opts)
	if not ok or not h then
		stats.meshDenied += 1
		return nil
	end
	st.meshes[h] = true
	return h
end

local function free(st, h)
	if h and st.meshes[h] then
		st.meshes[h] = nil
		pcall(function()
			h:Release()
		end)
	end
end

local function hide(h)
	if h then
		h:SetTransparency(1)
	end
end

-- ── Niagara flipbooks ────────────────────────────────────────────────────────────────────────────
local function burst(st, library, effect, opts, poolId)
	if not Flip then
		return nil
	end
	if library == LIB and not (Species and Species[effect]) then
		return nil -- this species sheet is not uploaded yet: the shared layers still play
	end
	opts.castId = poolId or st.castId
	opts.quality = st.quality
	opts.speciesId = KIT_ID
	opts.color = opts.color or TINT
	-- A loop bake holds only as long as its particle lives: a held loop needs lifetime = loopFor.
	if opts.loopFor and not opts.lifetime then
		opts.lifetime = opts.loopFor
	end
	local ok, h = pcall(Flip.Burst, library, effect, opts)
	if not ok then
		stats.errors += 1
		stats.lastError = tostring(h)
		return nil
	end
	if h and st.flips and opts.loopFor then
		table.insert(st.flips, h) -- loops are stopped at the end; one-shots finish their own tail
	end
	return h
end

local function stopFlip(h)
	if h and Flip then
		pcall(Flip.Stop, h)
	end
end

local function cameraFacing(position)
	local camera = Workspace.CurrentCamera
	if not camera then
		return CFrame.new(position)
	end
	return CFrame.lookAt(position, camera.CFrame.Position)
end

-- ── Map geometry: plain parts under Workspace.S42Maps (the gate counts them as species parts) ─────────
local mapFolder
local function mapParent()
	if not mapFolder or not mapFolder.Parent then
		mapFolder = Workspace:FindFirstChild("S42Maps")
		if not mapFolder then
			mapFolder = Instance.new("Folder")
			mapFolder.Name = "S42Maps"
			mapFolder.Parent = Workspace
		end
	end
	return mapFolder
end

local function newPart(name, size, color, material, studs)
	local p = Instance.new("Part")
	p.Name = "S42" .. name
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	if studs == "Top" then
		p.TopSurface = Enum.SurfaceType.Studs
	elseif studs == "Bottom" then
		p.BottomSurface = Enum.SurfaceType.Studs
	end
	p.Transparency = 1
	p.CFrame = PARK
	p.Parent = mapParent()
	return p
end

-- Soft-hero retrofit (G06, 9 Dec): construct parts as pooled kit meshes. Each spec may name `kit` (a MeshKit name,
-- "lens", "none" or false for a plain Part) and `thin` ("X", "Y" or "Z", the box axis a pane is thin along). Defaults:
-- a thin bar (both small sides under 0.3 of its length and at most 2 studs) is a Neon BeamCylinder a third wider; any
-- other Block is a GlassPane on its thinnest axis; a Cylinder disc is a flattened SphereShell lens (4.5% wider); a Ball is
-- a SphereShell at the size a Ball draws (its smallest axis); a Wedge stays a Part. A stand-in answers CFrame, Position,
-- Size, Color, Transparency and Name like a Part; a construct owns one pool castId, released with the construct.
local KitMeshKit = (function()
	local ok, m = pcall(function()
		return require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Vfx"):WaitForChild("MeshKit"))
	end)
	return if ok then m else nil
end)()
local kitSerial = 0
local KitPart = {}
local KIT_FIELDS = { CFrame = "_cf", Size = "_size", Color = "_color", Transparency = "_t", Name = "_name" }

local function kitThin(cf, size, axis)
	local x, y, z = size.X, size.Y, size.Z
	axis = axis or (if z <= x and z <= y then "Z" elseif x <= y then "X" else "Y")
	if axis == "Z" then
		return cf, size
	elseif axis == "X" then
		return CFrame.fromMatrix(cf.Position, cf.ZVector, cf.YVector), Vector3.new(z, y, x)
	end
	return CFrame.fromMatrix(cf.Position, cf.XVector, cf.ZVector), Vector3.new(x, z, y)
end

local function kitLong(cf, size)
	local x, y, z = size.X, size.Y, size.Z
	if y >= x and y >= z then
		return cf, size
	elseif x >= z then
		return CFrame.fromMatrix(cf.Position, cf.YVector, cf.XVector), Vector3.new(y, x, z)
	end
	return CFrame.fromMatrix(cf.Position, cf.XVector, cf.ZVector), Vector3.new(x, z, y)
end

local function kitChoose(spec)
	if spec.kit ~= nil then
		return spec.kit
	end
	local shape = spec.shape or Enum.PartType.Block
	if shape == Enum.PartType.Cylinder then
		return "lens"
	elseif shape == Enum.PartType.Ball then
		return "SphereShell"
	elseif shape ~= Enum.PartType.Block then
		return false
	end
	local s = spec.size
	local long = math.max(s.X, s.Y, s.Z)
	local mid = s.X + s.Y + s.Z - long - math.min(s.X, s.Y, s.Z)
	if mid <= 0.3 * long and mid <= 2 and not spec.thin then
		return "BeamCylinder"
	end
	return "GlassPane"
end

-- Pivot frame and mesh size for a part box (centre cf, size) drawn as kit mesh `name`.
local function kitBox(self, cf, size)
	local name = self._kit
	local f, d
	if name == "lens" then
		local dd = math.max(size.Y, size.Z) * 1.045
		return CFrame.fromMatrix(cf.Position, cf.ZVector, cf.YVector), Vector3.new(dd, dd, math.max(size.X, 0.05))
	elseif name == "SphereShell" then
		local dd = math.min(size.X, size.Y, size.Z)
		return cf, Vector3.new(dd, dd, dd)
	elseif name == "GlassPane" then
		f, d = kitThin(cf, size, self._thin)
	elseif name == "BeamCylinder" then
		f, d = kitLong(cf, size)
		d = Vector3.new(d.X * 1.33, d.Y, d.Z * 1.33)
	else
		f, d = cf, size
	end
	return f * CFrame.new(KitMeshKit.PivotLocal(name, d)), d
end

function KitPart.__index(self, k)
	if k == "Position" then
		return rawget(self, "_cf").Position
	end
	local f = KIT_FIELDS[k]
	if f then
		return rawget(self, f)
	end
	return KitPart[k]
end

function KitPart:Put(cf, size)
	if size then
		rawset(self, "_size", size)
	end
	if cf then
		rawset(self, "_cf", cf)
	end
	local h = rawget(self, "_h")
	if not h then
		return
	end
	local pivot, meshSize = kitBox(self, self._cf, self._size)
	if meshSize ~= rawget(self, "_meshSize") then
		rawset(self, "_meshSize", meshSize)
		h:SetSize(meshSize)
	end
	h:PivotTo(pivot)
end

function KitPart.__newindex(self, k, v)
	if k == "CFrame" then
		self:Put(v, nil)
	elseif k == "Size" then
		self:Put(nil, v)
	elseif k == "Color" then
		rawset(self, "_color", v)
		if self._h then
			self._h:SetColor(v)
		end
	elseif k == "Transparency" then
		rawset(self, "_t", v)
		if self._h then
			self._h:SetTransparency(v)
		end
	else
		rawset(self, k, v)
	end
end

-- A stand-in for one spec, or nil when the spec stays a plain Part (the pool refuses, or kit = false).
local function kitPart(spec, poolId, outline)
	local name = kitChoose(spec)
	if not name or not Pool or not KitMeshKit then
		return nil
	end
	local base = { _shape = spec.shape or Enum.PartType.Block, _cf = PARK, _size = spec.size, _color = spec.color, _t = 1,
		_name = spec.name, _kit = name, _thin = spec.thin }
	if name == "none" then
		return setmetatable(base, KitPart)
	end
	local meshName = if name == "lens" then "SphereShell" else name
	local entry = KitMeshKit.Get(meshName)
	if not entry then
		return nil
	end
	local material = spec.material or Enum.Material.SmoothPlastic
	local brick = entry.kind == "brick"
	local ok, h = pcall(Pool.Acquire, meshName, {
		castId = poolId, quality = "Full", lifetime = math.huge, cframe = PARK, transparency = 1, color = spec.color,
		material = if brick then Enum.Material.SmoothPlastic else Enum.Material.Neon,
		outline = if brick and outline then true else false, outlineColor = outline,
	})
	if not ok or not h then
		return nil
	end
	if not brick and material ~= Enum.Material.Neon then
		h.Part.Material = material
	end
	base._h = h
	return setmetatable(base, KitPart)
end

local function kitPrewarm()
	if Pool and Pool.Prewarm then
		task.spawn(function()
			pcall(Pool.Prewarm, { "SphereShell", "GlassPane", "BeamCylinder" }, 0)
		end)
	end
end
kitPrewarm()

-- Retrofit (G06): textured brick. The F4 textures are opaque and ignore Part.Transparency, so they follow the part.
local TEXTURES = {
	ChartMap = { id = "rbxassetid://90057400160634", tile = 12 }, -- F4b ChartMap (12 studs per tile)
	StudTile = { id = "rbxassetid://87617840836162", tile = 4 }, -- F4b StudTile (4 studs per tile = 1-stud pitch)
}
local function texture(p, name, color)
	local t = TEXTURES[name]
	local texs = {}
	for _, face in { Enum.NormalId.Top, Enum.NormalId.Bottom, Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right } do
		local tx = Instance.new("Texture")
		tx.Texture = t.id
		tx.Face = face
		tx.StudsPerTileU, tx.StudsPerTileV = t.tile, t.tile
		tx.Color3 = color
		tx.Transparency = p.Transparency
		tx.Parent = p
		table.insert(texs, tx)
	end
	p:GetPropertyChangedSignal("Transparency"):Connect(function()
		for _, tx in texs do
			tx.Transparency = p.Transparency
		end
	end)
end

-- A set of parts placed together each frame with BulkMoveTo. Each entry keeps its own base opacity and floor
-- level for the law 11 column test (B7: test the part's column at no lower than the floor).
local Group = {}
Group.__index = Group

local function newGroup(st, name)
	local g = setmetatable({ name = name, parts = {}, frames = {}, base = {}, sizes = {} }, Group)
	if st then
		st.groups = st.groups or {}
		table.insert(st.groups, g)
	end
	return g
end

-- `look` (retrofit): { kit = MeshKit name, thin = pane axis } for a pooled mesh stand-in, or { tex = TEXTURES name }
-- for a solid block carrying that texture. Without it the part stays plain (floor art).
function Group:add(name, size, color, material, opacity, studs, look)
	local p
	if look and look.kit then
		if not self.poolId then
			kitSerial += 1
			self.poolId = "S42kit#" .. kitSerial
		end
		p = kitPart({ name = name, size = size, color = color, material = material, kit = look.kit, thin = look.thin }, self.poolId)
		if p then
			self.kit = true
		end
	end
	if not p then
		p = newPart(self.name .. name, size, color, material, if look and look.tex then nil else studs)
		if look and look.tex then
			texture(p, look.tex, look.texColor or color)
		end
	end
	table.insert(self.parts, p)
	table.insert(self.frames, PARK)
	table.insert(self.base, opacity or 1)
	table.insert(self.sizes, size)
	return #self.parts
end

function Group:set(i, frame, size)
	self.frames[i] = frame
	if size and (size - self.sizes[i]).Magnitude > 0.02 then
		self.sizes[i] = size
		local p = self.parts[i]
		if typeof(p) == "Instance" then
			p.Size = size
		else
			rawset(p, "_size", size)
		end
	end
end

function Group:commit()
	if #self.parts == 0 then
		return
	end
	if not self.kit then
		Workspace:BulkMoveTo(self.parts, self.frames, Enum.BulkMoveMode.FireCFrameChanged)
		return
	end
	local plain, plainFrames = {}, {}
	for i, p in self.parts do
		if typeof(p) == "Instance" then
			table.insert(plain, p)
			table.insert(plainFrames, self.frames[i])
		else
			p:Put(self.frames[i], nil)
		end
	end
	if #plain > 0 then
		Workspace:BulkMoveTo(plain, plainFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

local function warningOpacity(position, anyHeight)
	if Ground and Ground.WarningFactor then
		local ok, k = pcall(Ground.WarningFactor, position, anyHeight)
		if ok and type(k) == "number" then
			return k
		end
	end
	return 1
end

local function fadeTo(transparency, opacity)
	return 1 - (1 - transparency) * opacity
end

-- Batch 2 G10: GroundReaction may miss live tagged warnings, so the tags are also read directly here, with the same
-- attribute geometry the gate's burial probe uses (any height up to 40 studs over the warning floor).
local CollectionService = game:GetService("CollectionService")
local function taggedWarning(position)
	for _, w in CollectionService:GetTagged("EchowingCombatWarning") do
		local o = w:GetAttribute("WarningOrigin")
		if typeof(o) == "Vector3" and position.Y - o.Y >= -3 and position.Y - o.Y <= 40 then
			local f = Vector3.new(position.X - o.X, 0, position.Z - o.Z)
			if w:GetAttribute("WarningShape") == "Lane" then
				local d = w:GetAttribute("WarningDirection")
				d = if typeof(d) == "Vector3" and Vector3.new(d.X, 0, d.Z).Magnitude > 1e-3 then Vector3.new(d.X, 0, d.Z).Unit else Vector3.zAxis
				local along = f:Dot(d)
				if along >= -1 and along <= (w:GetAttribute("WarningLength") or 0) + 1
					and math.abs(f:Dot(Vector3.new(-d.Z, 0, d.X))) <= (w:GetAttribute("WarningWidth") or 0) / 2 + 1 then
					return true
				end
			else
				local r = w:GetAttribute("WarningRadius") or 0
				if f.Magnitude <= r + 1 and f.Magnitude >= (w:GetAttribute("WarningInner") or 0) - 1 then
					return true
				end
			end
		end
	end
	return false
end

-- Law 11 per part: the part's column is tested at no lower than the floor (B7), at any height.
local function law11Part(position, floorY)
	local p = Vector3.new(position.X, math.max(position.Y, floorY or position.Y), position.Z)
	local k = warningOpacity(p, true)
	if k >= 1 and taggedWarning(p) then
		k = 0.35
	end
	return k
end

-- The law 11 factor at a pooled mesh's real centre (its pivot can sit well off the box centre: WaveFront, CutLine).
local function partLaw(h)
	local part = h and h.Part
	return if part then law11Part(part.Position) else 1
end

-- Camera-cone clearing (law 8, batch 2 G5): geometry laid along the caster's own path (E's strip, R's walls) would
-- otherwise stand around or in front of the follow camera. A part fades out within 24 studs of the camera (gone inside
-- 15) and when it is not at least 4 studs in front of the camera plane.
local camPos, camLook = Vector3.zero, -Vector3.zAxis
local function refreshCamera()
	local camera = Workspace.CurrentCamera
	if camera then
		camPos, camLook = camera.CFrame.Position, camera.CFrame.LookVector
	end
end

local function cameraCull(position)
	local offset = position - camPos
	local ahead = offset:Dot(camLook)
	local d = flat(offset).Magnitude
	return clamp01((d - 15) / 9) * clamp01((ahead - 4) / 6)
end

-- k: overall opacity 0..1 (a function(i) or a number); every part fades through its own law 11 column, and a group
-- with `cull` set also through the camera cone.
function Group:alpha(k, floorY)
	for i, p in self.parts do
		local o = self.base[i] * (if type(k) == "function" then k(i) else k)
		if self.cull and o > 0.003 then
			o *= cameraCull(self.frames[i].Position)
		end
		local tr = 1
		if o > 0.003 then
			tr = 1 - o * law11Part(self.frames[i].Position, floorY)
		end
		if math.abs(p.Transparency - tr) > 0.004 then
			p.Transparency = tr
		end
	end
end

function Group:hideAll()
	for i, p in self.parts do
		p.Transparency = 1
		self.frames[i] = PARK
	end
	self:commit()
end

function Group:destroy()
	for _, p in self.parts do
		if typeof(p) == "Instance" then
			p:Destroy()
		end
	end
	if self.kit and Pool and self.poolId then
		pcall(Pool.ReleaseCast, self.poolId)
		self.kit = false
	end
	table.clear(self.parts)
	table.clear(self.frames)
end

-- ── Caster sockets ───────────────────────────────────────────────────────────────────────────────
local function companionModel(userId)
	local folder = Workspace:FindFirstChild("EchowingCompanions")
	if not folder then
		return nil
	end
	for _, model in folder:GetChildren() do
		if model:IsA("Model") and model:GetAttribute("OwnerUserId") == userId and model:GetAttribute("SpeciesId") == KIT_ID then
			return model
		end
	end
	return nil
end

local function findAttachment(model, name)
	local found = model and model:FindFirstChild(name, true)
	return if found and found:IsA("Attachment") then found else nil
end

local function avatarParts(userId)
	local owner = Players:GetPlayerByUserId(userId)
	local character = owner and owner.Character
	if not character then
		return nil
	end
	return character, character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm"), character:FindFirstChild("HumanoidRootPart")
end

-- The casting point: the pet's CastOrigin (the swallow's breast) or the avatar's hand (same point as
-- PetController.GetSocket(userId, "Hand")).
local function castPoint(st)
	if st.kind == "pet" then
		local model = st.model
		if not model or not model.Parent then
			model = companionModel(st.userId)
			st.model = model
		end
		local socket = findAttachment(model, "CastOrigin")
		if socket then
			-- A skinned rig's CastOrigin is a Bone: read its animated frame.
			return if socket:IsA("Bone") then socket.TransformedWorldCFrame.Position else socket.WorldPosition
		end
		return model and model.PrimaryPart and model.PrimaryPart.Position or nil
	end
	local _, hand = avatarParts(st.userId)
	if hand then
		return (hand.CFrame * CFrame.new(0, -hand.Size.Y * 0.40, 0)).Position
	end
	return nil
end

-- ── Cast performance: the AtlasPetRig swallow ────────────────────────────────────────────────────
-- Performance data is keyed by anatomical channel; CHANNELS maps each channel to an atlas articulation group, so a
-- rebuilt rig (a rebuild started this species, 1 Dec) is a map edit. Model axes: -Z forward, +X right. Positive
-- pitch raises the front of a group (head up, leg forward); a wing raises with roll -a on wingL and +a on wingR; a
-- forward sweep is yaw -a on wingL, +a on wingR. The fork tail is the Tail group.
local CHANNELS = {
	spine = "Body",
	head = "Head",
	beak = "FaceJaw",
	wingL = "WingL",
	wingR = "WingR",
	legL = "LegL",
	legR = "LegR",
	tail = "Tail",
}

local rigs = setmetatable({}, { __mode = "k" })

local function rigOf(model)
	local rig = rigs[model]
	if rig then
		return rig
	end
	local articulation = model:FindFirstChild("Articulation")
	local art = model:FindFirstChild("BlockArt")
	if not articulation or not art or not model.PrimaryPart then
		return nil
	end
	local groups, byPivot = {}, {}
	for _, pivot in articulation:GetChildren() do
		local motor = pivot:IsA("BasePart") and pivot:FindFirstChildWhichIsA("Motor6D")
		local pieces = art:FindFirstChild(pivot.Name)
		if motor and pieces then
			local g = { name = pivot.Name, pivot = pivot, parentPart = motor.Part0, pieces = {} }
			for _, part in pieces:GetChildren() do
				if part:IsA("BasePart") then
					table.insert(g.pieces, part)
				end
			end
			byPivot[pivot] = g
			table.insert(groups, g)
		end
	end
	for _, g in groups do
		g.parent = byPivot[g.parentPart]
	end
	local function depth(g)
		local d = 0
		local p = g.parent
		while p do
			d += 1
			p = p.parent
		end
		return d
	end
	table.sort(groups, function(a, b)
		return depth(a) < depth(b)
	end)
	local parts, count = {}, 0
	for _, g in groups do
		count += 1 + #g.pieces
	end
	rig = { model = model, groups = groups, byName = {}, parts = parts, frames = table.create(count), count = count }
	for _, g in groups do
		rig.byName[g.name] = g
		table.insert(parts, g.pivot)
		for _, piece in g.pieces do
			table.insert(parts, piece)
		end
	end
	rigs[model] = rig
	return rig
end

-- ── Skinned body-plan rig (MeridartRig, rebuild b05; BodyPlanProfiles S42): the S13 seam ─────────────────────
-- Channel -> bones with weights. Deltas are model-space rotations about each bone's rest frame (same model-pivot basis
-- as PetController's setBone), multiplied onto bones BodyPlanPose drives (profile.drives) and written absolutely on the
-- rest, which are reset when no cast poses them. `root` (lift, lunge, rolls) goes to the Root bone, scaled by the
-- profile's Scale like S13's translations.
local BONE_MAP = {
	root = { { "Root", 1 } },
	spine = { { "Body", 1 } },
	head = { { "NeckMid", 0.35 }, { "Head", 0.65 } },
	beak = { { "Head", 0.3 } },
	wingL = { { "WingL", 0.75 }, { "WristL", 0.25 } },
	wingR = { { "WingR", 0.75 }, { "WristR", 0.25 } },
	legL = { { "LegL", 1 } },
	legR = { { "LegR", 1 } },
	tail = { { "TailFan", 1 } },
}
local BodyPlanPose = optional(SharedFolder:FindFirstChild("Pets"), "BodyPlanPose")

local function restWorld(bone)
	local parent = bone.Parent
	if parent and parent:IsA("Bone") then
		return restWorld(parent) * bone.CFrame
	end
	return (if parent and parent:IsA("BasePart") then parent.CFrame else CFrame.identity) * bone.CFrame
end

local boneRigs = setmetatable({}, { __mode = "k" })

local function boneRigOf(model)
	local cached = boneRigs[model]
	if cached ~= nil then
		return cached or nil
	end
	local bones = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Bone") then
			bones[d.Name] = d
		end
	end
	if not bones.Body then
		boneRigs[model] = false
		return nil
	end
	local pivotInv = model:GetPivot():Inverse()
	local species = model:GetAttribute("SpeciesId") or KIT_ID
	local profile = nil
	if BodyPlanPose and BodyPlanPose.Has and BodyPlanPose.Has(species) then
		profile = BodyPlanPose.Get(species)
	end
	local driven = {}
	for _, name in (profile and profile.drives) or {} do
		driven[name] = true
	end
	local rig = { kind = "bones", map = {}, scale = (profile and profile.Scale) or 1, touched = {} }
	for channel, targets in BONE_MAP do
		for _, target in targets do
			local bone = bones[target[1]]
			if bone then
				local basis = (pivotInv * restWorld(bone)).Rotation
				rig.map[channel] = rig.map[channel] or {}
				table.insert(rig.map[channel], { bone = bone, weight = target[2], basis = basis, inv = basis:Inverse(), driven = driven[target[1]] == true })
			end
		end
	end
	boneRigs[model] = rig
	return rig
end

local function reposeBones(rig, motion)
	local seen = {}
	for channel, d in motion do
		if typeof(d) == "CFrame" then
			for _, entry in rig.map[channel] or {} do
				local delta = if entry.weight == 1 then d else CFrame.identity:Lerp(d, entry.weight)
				if delta.Position.Magnitude > 0 then
					delta = CFrame.new(delta.Position * rig.scale) * delta.Rotation -- S13 convention
				end
				local local_ = entry.inv * delta * entry.basis
				if entry.driven then
					entry.bone.Transform = entry.bone.Transform * local_
				else
					entry.bone.Transform = if seen[entry.bone] then entry.bone.Transform * local_ else local_
					rig.touched[entry.bone] = true
					seen[entry.bone] = true
				end
			end
		end
	end
	for bone in rig.touched do
		if not seen[bone] then
			bone.Transform = CFrame.identity
			rig.touched[bone] = nil
		end
	end
end

-- Bones written absolutely go back to rest once no S42 cast poses this body (called every frame for live rigs).
local function restBones(model)
	local rig = boneRigs[model]
	if rig then
		for bone in rig.touched do
			bone.Transform = CFrame.identity
			rig.touched[bone] = nil
		end
	end
end

-- motion = { root = CFrame (model space, about rootPivot), rootPivot = Vector3, [channel] = CFrame }
local function applyPose(model, motion)
	if not model:FindFirstChild("Articulation") then
		local boneRig = boneRigOf(model)
		if boneRig then
			reposeBones(boneRig, motion)
		end
		return
	end
	local rig = rigOf(model)
	if not rig then
		return
	end
	local byGroup = {}
	for channel, cf in motion do
		local group = CHANNELS[channel]
		if group then
			byGroup[group] = if byGroup[group] then byGroup[group] * cf else cf
		end
	end
	local modelFrame = model.PrimaryPart.CFrame
	local rootDelta = CFrame.identity
	if motion.root then
		local p = CFrame.new(motion.rootPivot or Vector3.zero)
		rootDelta = modelFrame * p * motion.root * p:Inverse() * modelFrame:Inverse()
	end
	local deltas = {}
	local frames = rig.frames
	local n = 0
	for _, g in rig.groups do
		local parentDelta = if g.parent then deltas[g.parent] else rootDelta
		local m = byGroup[g.name]
		local d = parentDelta
		if m then
			local pv = g.pivot.CFrame
			local basis = CFrame.new(pv.Position) * modelFrame.Rotation
			d = parentDelta * basis * m * basis:Inverse()
		end
		deltas[g] = d
		n += 1
		frames[n] = d * g.pivot.CFrame
		for _, piece in g.pieces do
			n += 1
			frames[n] = d * piece.CFrame
		end
	end
	Workspace:BulkMoveTo(rig.parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

local function poseAdd(motion, channel, cf, w)
	if w <= 0.001 then
		return
	end
	local part = CFrame.identity:Lerp(cf, math.min(w, 1.5))
	motion[channel] = if motion[channel] then motion[channel] * part else part
end

local function rootMove(motion, offset, angles)
	motion.rootPivot = motion.rootPivot or Vector3.zero
	motion.root = (motion.root or CFrame.identity) * CFrame.new(offset or Vector3.zero) * (angles or CFrame.identity)
end

-- Wings: raise (roll), sweep (yaw, + = forward) and fold (pitch) both together.
local function wings(motion, raise, sweep, w, fold)
	poseAdd(motion, "wingL", rot(fold or 0, -(sweep or 0), -(raise or 0)), w)
	poseAdd(motion, "wingR", rot(fold or 0, sweep or 0, raise or 0), w)
end

-- Phase weights for a stroke: load over the wind-up, strike through release, recover after.
local function strokeWeights(t, w0, r, ext, rec)
	local lead = math.min(0.12, (r - w0) * 0.4)
	local load = smooth(window(t, w0, r - lead))
	local strike = smooth(window(t, r - lead, r + ext))
	local recover = smooth(window(t, r + ext, r + ext + rec))
	return load * (1 - strike), strike * (1 - recover), recover
end

-- ── Ghost birds (R's second swallow, the M1 finisher's afterimages): frozen gold copies of the caster's body ─────
local function ghostKey(st)
	return tostring(st.userId) .. ":" .. st.kind .. ":" .. tostring(st.species or KIT_ID)
end

local function makeGhost(source)
	local copy = source:Clone()
	copy:SetAttribute("SpeciesId", nil)
	copy:SetAttribute("OwnerUserId", nil)
	for _, d in copy:GetDescendants() do
		if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("ModuleScript") or d:IsA("BillboardGui") or d:IsA("SurfaceGui")
			or d:IsA("ParticleEmitter") or d:IsA("Motor6D") or d:IsA("Weld") or d:IsA("WeldConstraint") or d:IsA("Decal")
			or d:IsA("SurfaceAppearance") or d:IsA("AnimationController") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d:SetAttribute("S42Visible", d.Transparency < 0.99)
			d.Anchored, d.CanCollide, d.CanQuery, d.CanTouch, d.CastShadow = true, false, false, false, false
			d.Material = Enum.Material.Neon
			d.Color = GOLD
			d.Transparency = 1
		end
	end
	copy.Name = "S42GhostBird"
	copy:PivotTo(PARK)
	copy.Parent = mapParent()
	-- Only the body's visible parts take the gold (atlas pieces or the skinned mesh); pivots and anchors stay hidden.
	local articulation = copy:FindFirstChild("Articulation")
	local parts = {}
	for _, d in copy:GetDescendants() do
		if d:IsA("BasePart") and d:GetAttribute("S42Visible") and not (articulation and d:IsDescendantOf(articulation)) then
			table.insert(parts, d)
		end
	end
	return { model = copy, parts = parts, extent = copy:GetExtentsSize() }
end

-- Two ghost birds per caster, rebuilt only when the caster's body changes. nil when the body isn't spawned (a
-- manual cast with the pet down): callers draw a gold dart instead.
local function ghostsFor(st)
	local model = companionModel(st.userId)
	if not model or not model.PrimaryPart then
		return nil
	end
	local key = ghostKey(st)
	local g = ghosts[key]
	if g and g.source == model and g.birds[1].model.Parent then
		return g
	end
	if g then
		for _, b in g.birds do
			b.model:Destroy()
		end
	end
	g = { source = model, birds = { makeGhost(model), makeGhost(model) } }
	ghosts[key] = g
	return g
end

local function placeGhost(bird, frame, opacity, law)
	if not bird then
		return
	end
	bird.model:PivotTo(frame)
	local tr = 1 - clamp01(opacity) * (law or 1)
	for _, p in bird.parts do
		if math.abs(p.Transparency - tr) > 0.01 then
			p.Transparency = tr
		end
	end
end

local function parkGhosts(st)
	local g = ghosts[ghostKey(st)]
	if g then
		for _, b in g.birds do
			placeGhost(b, PARK, 0)
		end
	end
end

-- ── Cast state ───────────────────────────────────────────────────────────────────────────────────
local function newState(payload)
	local kit = payload.abilityKit
	local caster = kit.caster or {}
	local st = {
		castId = payload.castId,
		kit = kit,
		slot = kit.slot,
		beat = kit.beat,
		finisher = kit.finisher == true,
		kind = caster.kind or (if payload.actor == "Player" then "avatar" else "pet"),
		userId = caster.userId or payload.ownerId,
		species = caster.species or kit.speciesId,
		windupAt = kit.windupAt or payload.acceptedAt,
		releaseAt = kit.releaseAt or payload.releaseAt,
		contactAt = kit.contactAt or kit.releaseAt,
		tailUntil = kit.tailUntil or (kit.releaseAt + 1),
		footprint = kit.footprint,
		parts = kit.parts or {},
		hook = kit.hook,
		movement = kit.movement,
		origin = payload.origin,
		direction = unitFlat(payload.direction or (payload.aim and payload.origin and (payload.aim - payload.origin)) or -Vector3.zAxis),
		aim = payload.aim,
		meshes = {},
		flips = {},
		layers = {},
		quality = "Full",
		pulses = {},
		resolved = false,
		started = clockOf(payload.castId),
	}
	st.t = st.started
	if typeof(kit.footprint) == "table" and typeof(kit.footprint.direction) == "Vector3" then
		st.direction = unitFlat(kit.footprint.direction, st.direction)
	end
	return st
end

local function addLayer(st, fn)
	table.insert(st.layers, fn)
end

local function finishState(st)
	if st.done then
		return
	end
	st.done = true
	for h in st.meshes do
		pcall(function()
			h:Release()
		end)
	end
	table.clear(st.meshes)
	for _, h in st.flips do
		stopFlip(h)
	end
	for _, g in st.groups or {} do
		g:destroy()
	end
	if st.usesGhosts then
		parkGhosts(st)
	end
	casts[st.castId] = nil
end

-- The footprint's origin, direction and size (the server's placed shape; law 10).
local function shapeOf(st, fp)
	fp = fp or st.footprint or {}
	local origin = typeof(fp.origin) == "Vector3" and fp.origin or st.origin or Vector3.zero
	local dir = typeof(fp.direction) == "Vector3" and unitFlat(fp.direction, st.direction) or st.direction
	return origin, dir, fp
end

local function partFootprint(st, index)
	local fp = st.footprint or {}
	if fp.parts and fp.parts[index] then
		return fp.parts[index]
	end
	return fp
end

-- ── Shared visual pieces ─────────────────────────────────────────────────────────────────────────
-- A flat ring on the floor that expands from r0 to r1 between t0 and t1 and fades.
local function groundRing(st, center, r0, r1, t0, t1, color, thick)
	local h = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = color or GOLD, outline = true, outlineColor = INK,
		size = Vector3.new(1, 0.104, 1) * 2 * r0 })
	return function(t)
		if not h then
			return false
		end
		if t < t0 then
			h:SetTransparency(1)
			return true
		end
		local k = window(t, t0, t1)
		local r = r0 + (r1 - r0) * easeOut(k, 2.2)
		stamp(st, "groundRing", r * (1 - k))
		h:SetSize(Vector3.new(2 * r, (thick or 0.9) * (1 - 0.5 * k), 2 * r))
		h:PivotTo(CFrame.new(center + UP * 0.35))
		h:SetTransparency(fadeTo(math.clamp(k ^ 1.6, 0, 1), math.min(law11Part(center, center.Y), partLaw(h))))
		if k >= 1 then
			free(st, h)
			return false
		end
		return true
	end
end

-- A straight gold line of light from a to b (a pooled CutLine), with an optional white core.
local function lightLine(st, width, core)
	local outer = mesh(st, "CutLine", { material = Enum.Material.Neon, color = GOLD, outline = false, size = Vector3.new(4, width, width) })
	local inner = if core then mesh(st, "CutLine", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(4, width * 0.45, width * 0.45) }) else nil
	local obj = {}
	function obj.place(a, b, alpha, floorY)
		local span = b - a
		local len = span.Magnitude
		if len < 0.05 or alpha <= 0.002 then
			hide(outer)
			hide(inner)
			return
		end
		local mid = a:Lerp(b, 0.5)
		local frame = CFrame.lookAlong(mid, span.Unit) * CFrame.Angles(0, math.pi / 2, 0)
		local law = math.min(law11Part(a, floorY), law11Part(b, floorY), law11Part(mid, floorY))
		if outer then
			outer:SetSize(Vector3.new(len, width, width))
			outer:PivotTo(frame)
			outer:SetTransparency(fadeTo(1 - alpha, math.min(law, partLaw(outer))))
		end
		if inner then
			inner:SetSize(Vector3.new(len * 0.98, width * 0.45, width * 0.45))
			inner:PivotTo(frame)
			inner:SetTransparency(fadeTo(1 - alpha, math.min(law, partLaw(inner))))
		end
	end
	function obj.hide()
		hide(outer)
		hide(inner)
	end
	return obj
end

-- Hand glint: a small gold spark on the avatar's casting hand through the wind-up (the hand-side layer; the clip
-- owns the arm). Pets glint at CastOrigin.
local function handGlint(st)
	local done = false
	addLayer(st, function(t)
		if not done and t >= st.releaseAt - 0.02 then
			done = true
			local p = castPoint(st)
			if p then
				burst(st, "Energy", "MuzzleFlare", { at = cameraFacing(p), size = if st.slot == "Q" then 9 else 6, lifetime = 0.35 })
				stamp(st, "handGlint", 1)
			end
		end
		return not done
	end)
end

-- ── Meridian lines (the hook): one registry per client, keyed by the server's planted ids ─────────
local LINE_SEG = 8 -- studs per segment, so each segment fades through its own law 11 column

local function drawLine(info)
	if type(info) ~= "table" or typeof(info.a) ~= "Vector3" or typeof(info.b) ~= "Vector3" or lines[info.id] then
		return
	end
	local a, b = info.a, info.b
	local span = flat(b - a)
	local length = span.Magnitude
	if length < 1 then
		return
	end
	local dir = span.Unit
	local count = math.max(1, math.ceil(length / LINE_SEG))
	local g = newGroup(nil, "Meridian")
	local line = { id = info.id, a = a, b = b, dir = dir, length = length, liveAt = info.liveAt or serverNow(), expiresAt = info.expiresAt or (serverNow() + 8), group = g, count = count, segs = {}, ticks = {} }
	for i = 1, count do
		line.segs[i] = { gold = g:add("Line" .. i, Vector3.new(0.7, 0.22, LINE_SEG), GOLD, Enum.Material.Neon, 0.95), core = g:add("Core" .. i, Vector3.new(0.24, 0.26, LINE_SEG), CORE, Enum.Material.Neon, 1) }
		line.ticks[i] = g:add("Tick" .. i, Vector3.new(3.2, 0.2, 0.35), GOLD_HOT, Enum.Material.Neon, 0.9)
	end
	lines[info.id] = line
end

local function stepLines(now)
	for id, line in lines do
		local g = line.group
		if now > line.expiresAt + 0.05 or line.removedAt and now > line.removedAt + 0.3 then
			g:destroy()
			lines[id] = nil
		else
			local drawn = easeOut(window(now, line.liveAt - 0.05, line.liveAt + 0.3), 2)
			local fade = math.min(clamp01((line.expiresAt - now) / 0.6), if line.removedAt then clamp01(1 - (now - line.removedAt) / 0.3) else 1)
			local pulse = 0.82 + 0.18 * math.sin(now * 5 + line.length)
			local floorY = math.min(line.a.Y, line.b.Y)
			local reach = line.length * drawn
			for i = 1, line.count do
				local z0 = (i - 1) * LINE_SEG
				local z1 = math.min(line.length, i * LINE_SEG, reach)
				local seg = line.segs[i]
				if z1 <= z0 + 0.05 then
					g:set(seg.gold, PARK)
					g:set(seg.core, PARK)
					g:set(line.ticks[i], PARK)
				else
					local len = z1 - z0
					local mid = line.a:Lerp(line.b, (z0 + len * 0.5) / line.length)
					local frame = CFrame.lookAlong(mid + UP * 0.18, line.dir)
					g:set(seg.gold, frame, Vector3.new(0.7, 0.22, len))
					g:set(seg.core, frame + UP * 0.03, Vector3.new(0.24, 0.26, len))
					local tick = line.a:Lerp(line.b, z0 / line.length)
					g:set(line.ticks[i], CFrame.lookAlong(tick + UP * 0.16, line.dir))
				end
			end
			g:commit()
			g:alpha(fade * pulse, floorY)
		end
	end
end

local function retireLine(id, now)
	local line = lines[id]
	if line and not line.removedAt then
		line.removedAt = now
	end
end

-- The fold crossing: a white-gold pulse along the meridian from the caster's start to the fold point at the move
-- start, with a fold pop at both ends (the server moves the caster; this draws the folded distance).
local function crossLayer(st, cross)
	if type(cross) ~= "table" or typeof(cross.from) ~= "Vector3" or typeof(cross.to) ~= "Vector3" then
		return
	end
	local start = (type(st.movement) == "table" and st.movement.start) or st.releaseAt
	local line = lightLine(st, 1.6, true)
	local popped, landed = false, false
	addLayer(st, function(t)
		if t < start - 0.04 then
			line.hide()
			return true
		end
		local k = window(t, start - 0.04, start + 0.1)
		local fade = 1 - window(t, start + 0.1, start + 0.45)
		local floorY = math.min(cross.from.Y, cross.to.Y)
		local head = cross.from:Lerp(cross.to, easeOut(k, 2))
		local tailK = window(t, start + 0.04, start + 0.3)
		line.place(cross.from:Lerp(cross.to, tailK) + UP * 1.2, head + UP * 1.2, fade, floorY)
		stamp(st, "foldCross", (head - cross.from).Magnitude * fade)
		if not popped then
			popped = true
			burst(st, LIB, "FoldPop", { at = cameraFacing(cross.from + UP * 2.5), size = 14, lifetime = 0.6 })
			burst(st, "Impact", "SpeedCone", { at = CFrame.lookAlong(cross.from + UP * 3, unitFlat(cross.to - cross.from)), size = 18, lifetime = 0.35, direction = unitFlat(cross.to - cross.from) })
			cue("FoldCross", st, cross.from)
		end
		if not landed and k >= 1 then
			landed = true
			burst(st, LIB, "FoldPop", { at = cameraFacing(cross.to + UP * 2.5), size = 16, lifetime = 0.6 })
			burst(st, "Energy", "Starburst", { at = cameraFacing(cross.to + UP * 3), size = 10, lifetime = 0.3 })
		end
		if fade <= 0 then
			line.hide()
			return false
		end
		return true
	end)
end

-- ── Move scripts ─────────────────────────────────────────────────────────────────────────────────
local Moves = {}

-- A standing forked cut: two WaveFront blades splayed into a swallow-tail V, outer gold, inner white core, a
-- deep chart-blue haze behind. Returns a placer: place(frame (floor point, facing the cut), height, chord, alpha).
local function forkCut(st, opts)
	opts = opts or {}
	local handles = {}
	for i, side in { -1, 1 } do
		handles[i] = {
			side = side,
			outer = mesh(st, "WaveFront", { material = Enum.Material.Neon, color = GOLD, outline = true, outlineColor = INK, size = Vector3.new(8, 4, 3) }),
			inner = mesh(st, "WaveFront", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(6, 3, 2) }),
		}
	end
	local haze = if opts.haze ~= false then mesh(st, "WaveFront", { material = Enum.Material.Neon, color = INK_SOFT, outline = false, transparency = 0.45, size = Vector3.new(8, 4, 3) }) else nil
	local obj = {}
	function obj.place(frame, height, chord, alpha, spread)
		local law = law11Part(frame.Position, frame.Position.Y)
		local depth = math.max(2.5, chord * 0.22)
		spread = spread or 26
		for _, h in handles do
			local blade = frame * rot(0, h.side * spread, h.side * -10) * CFrame.new(h.side * chord * 0.18, 0, depth * 0.9)
			if h.outer then
				h.outer:SetSize(Vector3.new(chord * 0.58, height, depth))
				h.outer:PivotTo(blade)
				h.outer:SetTransparency(fadeTo(1 - alpha, math.min(law, partLaw(h.outer))))
			end
			if h.inner then
				h.inner:SetSize(Vector3.new(chord * 0.56, height * 0.86, depth * 0.7))
				h.inner:PivotTo(blade * CFrame.new(0, 0, -depth * 0.12))
				h.inner:SetTransparency(fadeTo(math.clamp(1 - alpha + 0.05, 0, 1), math.min(law, partLaw(h.inner))))
			end
		end
		if haze then
			haze:SetSize(Vector3.new(chord * 1.05, height * 1.08, depth * 1.6))
			haze:PivotTo(frame * CFrame.new(0, 0, depth * 1.4))
			haze:SetTransparency(fadeTo(math.clamp(1 - alpha * 0.55, 0, 1), math.min(law, partLaw(haze))))
		end
	end
	function obj.hide()
		for _, h in handles do
			hide(h.outer)
			hide(h.inner)
		end
		hide(haze)
	end
	return obj
end

-- M1 · Fork sweep. Four passes; each is a forked-tail cut 10 tall that arrives before the bird does (the pet's
-- lunge follows the cut). Beat 1 WAVE F-S: a splayed V front fanned low across the front. Beat 2 RUSH L-S: the
-- swallow slips the lane low and the standing fork lands at the far end first, a gold slip line behind it. Beat 3
-- SPIN D-S: a banked wheel; two fork crescents sweep the full circle round the caster. Beat 4 (finisher) CLONES
-- F-M: two gold afterimage swallows cut in from both flanks and their forks cross into a 14-tall gold X.
function Moves.M1(st)
	local beat = st.beat or 1
	local origin, dir, fp = shapeOf(st)
	local right = rightOf(dir)
	local floorY = origin.Y
	local part = st.parts[1] or { at = st.contactAt }
	local travelEnd = if part.sweep then part.at + part.sweep.duration else st.contactAt + 0.14
	local fadeEnd = math.min(st.tailUntil, travelEnd + 0.3)
	handGlint(st)

	if beat == 1 then
		local reach = fp.radius or 24
		local width = 2 * reach * math.sin(rad((fp.angle or 120) * 0.5))
		local cut = forkCut(st)
		local burstDone = false
		addLayer(st, function(t)
			if t < st.releaseAt then
				cut.hide()
				return true
			end
			local k = easeOut(window(t, st.releaseAt, travelEnd), 2)
			local fade = window(t, travelEnd, fadeEnd)
			local dist = 3 + (reach - 4) * k
			local chord = math.max(7, width * (0.35 + 0.65 * k) * (dist / reach) ^ 0.4)
			local height = 10 * (0.6 + 0.4 * smooth(k * 2)) * (1 - 0.3 * fade)
			cut.place(CFrame.lookAlong(origin + dir * dist + UP * 0.1, dir), height, chord, 1 - fade, 24)
			stamp(st, "forkFront", chord * height * (1 - fade))
			if not burstDone and k > 0.85 then
				burstDone = true
				burst(st, "Impact", "ImpactFlash", { at = cameraFacing(origin + dir * reach * 0.8 + UP * 4), size = 10, lifetime = 0.3 })
			end
			if fade >= 1 then
				cut.hide()
				return false
			end
			return true
		end)
	elseif beat == 2 then
		local length = fp.length or 42.5
		local cut = forkCut(st)
		local slip = lightLine(st, 0.9, true)
		local landed = false
		addLayer(st, function(t)
			if t < st.releaseAt then
				cut.hide()
				slip.hide()
				return true
			end
			-- The fork lands at the far end first (it arrives before the bird), then the slip line runs out to it.
			local arrive = smooth(window(t, st.releaseAt, st.releaseAt + 0.08))
			local fade = window(t, travelEnd + 0.05, fadeEnd)
			local runK = easeOut(window(t, st.releaseAt + 0.04, travelEnd), 2)
			local endPoint = origin + dir * (length - 2)
			cut.place(CFrame.lookAlong(endPoint + UP * 0.1, -dir), 10 * (0.5 + 0.5 * arrive), 13, arrive * (1 - fade), 30)
			slip.place(origin + UP * 1.1 + dir * 1.5, origin + UP * 1.1 + dir * (1.5 + (length - 4) * runK), 1 - fade, floorY)
			stamp(st, "slipFork", 10 * arrive * (1 - fade))
			if not landed and arrive > 0.6 then
				landed = true
				burst(st, "Impact", "SpeedCone", { at = CFrame.lookAlong(origin + UP * 3, dir), size = 20, lifetime = 0.35, direction = dir })
				burst(st, "Impact", "ImpactFlash", { at = cameraFacing(endPoint + UP * 4), size = 11, lifetime = 0.3 })
			end
			if fade >= 1 then
				cut.hide()
				slip.hide()
				return false
			end
			return true
		end)
	elseif beat == 3 then
		local radius = fp.radius or 13.6
		local blades = {}
		for i = 1, 2 do
			blades[i] = {
				outer = mesh(st, "CrescentThick", { material = Enum.Material.Neon, color = GOLD, outline = true, outlineColor = INK, size = Vector3.new(14, 1, 6) }),
				inner = mesh(st, "CrescentThin", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(12, 0.3, 5) }),
			}
		end
		table.insert(st.layers, groundRing(st, origin, 3, radius, st.releaseAt, st.releaseAt + 0.4, BLUE, 0.7))
		addLayer(st, function(t)
			if t < st.releaseAt then
				for _, b in blades do
					hide(b.outer)
					hide(b.inner)
				end
				return true
			end
			local k = window(t, st.releaseAt, travelEnd + 0.12)
			local fade = window(t, travelEnd + 0.1, fadeEnd)
			local spin = easeOut(k, 1.6) * math.pi * 2.2
			local law = law11Part(origin, floorY)
			for i, b in blades do
				local a = spin + (i - 1) * math.pi
				local around = CFrame.new(origin) * CFrame.Angles(0, a, 0)
				-- A vertical crescent 10 tall, bulging along the sweep, at 0.75 of the disc radius.
				local frame = around * CFrame.new(radius * 0.72, 5.2, 0) * CFrame.Angles(0, 0, math.pi / 2)
				if b.outer then
					b.outer:SetSize(Vector3.new(10, 0.9, 5.2))
					b.outer:PivotTo(frame)
					b.outer:SetTransparency(fadeTo(fade, math.min(law, partLaw(b.outer))))
				end
				if b.inner then
					b.inner:SetSize(Vector3.new(8.6, 0.35, 4.4))
					b.inner:PivotTo(frame * CFrame.new(0, 0, -0.4))
					b.inner:SetTransparency(fadeTo(math.min(1, fade + 0.05), math.min(law, partLaw(b.inner))))
				end
			end
			stamp(st, "wheel", 10 * (1 - fade))
			return fade < 1
		end)
	else
		-- Finisher: two afterimage swallows cut in from both flanks; their forks cross into a gold X 14 tall.
		local reach = fp.radius or 32
		local centre = origin + dir * (reach * 0.5)
		local xOuter = mesh(st, "CutX", { material = Enum.Material.Neon, color = GOLD, outline = true, outlineColor = INK, size = Vector3.new(14, 14, 0.6) })
		local xCore = mesh(st, "CutX", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(12, 12, 0.4) })
		local xHaze = mesh(st, "CutX", { material = Enum.Material.Neon, color = INK_SOFT, outline = false, transparency = 0.45, size = Vector3.new(17, 17, 1.2) })
		local trails = { lightLine(st, 1.2, true), lightLine(st, 1.2, true) }
		-- Each afterimage drives its own fork cut across the fan ahead of it (12 tall), meeting in the X.
		local cuts = { forkCut(st), forkCut(st, { haze = false }) }
		local ghost = ghostsFor(st)
		st.usesGhosts = ghost ~= nil
		local crossed = false
		addLayer(st, function(t)
			local cutIn = window(t, st.releaseAt - 0.12, st.contactAt + 0.02)
			local fade = window(t, travelEnd + 0.12, fadeEnd)
			local law = law11Part(centre, floorY)
			for i, side in { -1, 1 } do
				local from = centre - right * side * (reach * 0.55) - dir * (reach * 0.25)
				local to = centre + right * side * (reach * 0.35) + dir * (reach * 0.25)
				local head = from:Lerp(to, easeOut(cutIn, 2))
				if t >= st.releaseAt - 0.12 and fade < 1 then
					trails[i].place(from + UP * 5, head + UP * 5, (1 - fade) * 0.9, floorY)
					local sweep = unitFlat(to - from)
					cuts[i].place(CFrame.lookAlong(flat(head) + UP * floorY + UP * 0.1, sweep), 13 * (0.6 + 0.4 * cutIn), 24, (1 - fade) * smooth(cutIn * 3), 22)
				else
					trails[i].hide()
					cuts[i].hide()
				end
				if ghost then
					local bird = ghost.birds[i]
					local opacity = envelope(t, st.releaseAt - 0.12, travelEnd + 0.1, 0.06, 0.12) * 0.7
					placeGhost(bird, CFrame.lookAlong(head + UP * 5, unitFlat(to - from)) * rot(0, 0, side * 35), opacity, law)
				end
			end
			if t < st.contactAt - 0.02 then
				hide(xOuter)
				hide(xCore)
				hide(xHaze)
				return true
			end
			if not crossed then
				crossed = true
				burst(st, LIB, "FoldPop", { at = cameraFacing(centre + UP * 7), size = 16, lifetime = 0.5 })
				burst(st, "Energy", "Starburst", { at = cameraFacing(centre + UP * 7), size = 12, lifetime = 0.3 })
				cue("ForkCross", st, centre)
			end
			local grow = easeOut(window(t, st.contactAt - 0.02, st.contactAt + 0.08), 2)
			local size = 18 * (0.5 + 0.5 * grow)
			local frame = CFrame.lookAlong(centre + UP * (size * 0.5 + 0.2), dir)
			if xOuter then
				xOuter:SetSize(Vector3.new(size, size, 0.6))
				xOuter:PivotTo(frame)
				xOuter:SetTransparency(fadeTo(fade, math.min(law, partLaw(xOuter))))
			end
			if xCore then
				xCore:SetSize(Vector3.new(size * 0.86, size * 0.86, 0.4))
				xCore:PivotTo(frame * CFrame.new(0, 0, -0.35))
				xCore:SetTransparency(fadeTo(math.min(1, fade * 1.2), math.min(law, partLaw(xCore))))
			end
			if xHaze then
				xHaze:SetSize(Vector3.new(size * 1.2, size * 1.2, 1.2))
				xHaze:PivotTo(frame * CFrame.new(0, 0, 1.2))
				xHaze:SetTransparency(fadeTo(math.clamp(0.45 + fade * 0.55, 0, 1), math.min(law, partLaw(xHaze))))
			end
			stamp(st, "forkX", size * size * (1 - fade))
			if fade >= 1 then
				for _, tr in trails do
					tr.hide()
				end
				parkGhosts(st)
				return false
			end
			return true
		end)
	end

	-- Performance: wings sweep back on the load, the fork tail snaps on the stroke, a lunge after the cut.
	st.perform = function(t, motion)
		local load, strike = strokeWeights(t, st.windupAt, st.releaseAt, 0.1, 0.2)
		if beat == 1 then
			wings(motion, 30, -40, load)
			wings(motion, 10, 55, strike)
			poseAdd(motion, "tail", rot(28, 0, 0), strike)
			poseAdd(motion, "head", rot(-14, 0, 0), strike)
			rootMove(motion, Vector3.new(0, 0, -1.6 * strike))
		elseif beat == 2 then
			wings(motion, -10, -60, load + strike, 30)
			poseAdd(motion, "spine", rot(-14, 0, 0), load + strike)
			poseAdd(motion, "tail", rot(-10, 0, 0), strike)
			rootMove(motion, Vector3.new(0, -0.6 * (load + strike), -3.2 * strike))
		elseif beat == 3 then
			local spinK = smooth(window(t, st.releaseAt - 0.05, st.contactAt + 0.25))
			wings(motion, 40, 0, strike + load * 0.5)
			poseAdd(motion, "tail", rot(10, 0, 0), strike)
			rootMove(motion, Vector3.new(0, 0.8 * strike, 0), CFrame.Angles(0, spinK * math.pi * 2, rad(-25) * strike))
		else
			wings(motion, 70, -20, load)
			wings(motion, -15, 50, strike, 20)
			poseAdd(motion, "head", rot(18, 0, 0), load)
			poseAdd(motion, "head", rot(-20, 0, 0), strike)
			poseAdd(motion, "tail", rot(35, 0, 0), strike)
			rootMove(motion, Vector3.new(0, 1.2 * load, -2 * strike))
		end
	end
end

-- E · Meridian gyre. A chart-blue map strip (gold grid, navy-ink studded underside) lies along the lane in the
-- wind-up; as the swallow dives the lane in a corkscrew it lifts and winds two full turns like rope (vertical
-- quarter-turns 26 tall, top 27), the corkscrew flight wound round it in a thin gold line. On contact it snaps
-- straight from the near end to the far end on the server's sweep clock and slams flat with a white-gold snap line.
local E_SEGMENTS = 12

function Moves.E(st)
	local origin, dir, fp = shapeOf(st)
	local right = rightOf(dir)
	local floorY = origin.Y
	local length = fp.length or 95
	local width = fp.width or 26
	local part = st.parts[1] or { at = st.contactAt, sweep = { duration = 0.55 } }
	local snapStart = part.at
	local snapEnd = part.at + ((part.sweep and part.sweep.duration) or 0.55)
	local diveStart = (type(st.movement) == "table" and st.movement.start) or st.releaseAt
	local diveEnd = (type(st.movement) == "table" and st.movement.finish) or (st.releaseAt + 0.6)
	local axisHeight = 14
	local turns = 2
	local segLen = length / E_SEGMENTS
	local reduced = st.quality == "Reduced"
	local laneFrame = CFrame.lookAlong(origin, dir)
	local g = newGroup(st, "Gyre")
	g.cull = true
	local segs = {}
	for i = 1, E_SEGMENTS do
		local colour = if i % 2 == 0 then CHART else BLUE
		segs[i] = {
			face = g:add("Face" .. i, Vector3.new(width, 0.3, segLen - 0.25), colour, Enum.Material.SmoothPlastic, 1, nil, { tex = "ChartMap" }),
			under = g:add("Under" .. i, Vector3.new(width - 0.4, 0.5, segLen - 0.45), INK, Enum.Material.SmoothPlastic, 1, "Bottom", { tex = "StudTile" }),
			edgeL = g:add("EdgeL" .. i, Vector3.new(0.45, 0.42, segLen), GOLD, Enum.Material.Neon, 1, nil, { kit = "BeamCylinder" }),
			edgeR = g:add("EdgeR" .. i, Vector3.new(0.45, 0.42, segLen), GOLD, Enum.Material.Neon, 1, nil, { kit = "BeamCylinder" }),
			grid = g:add("Grid" .. i, Vector3.new(width, 0.4, 0.35), GOLD_HOT, Enum.Material.Neon, 0.95, nil, { kit = "BeamCylinder" }),
			mid = g:add("Mid" .. i, Vector3.new(0.3, 0.4, segLen), CREAM, Enum.Material.Neon, 0.8, nil, { kit = "BeamCylinder" }),
		}
	end
	-- The corkscrew flight: thin gold strands wound round the strip (secondary, thinner and dimmer than the strip).
	local strands = {}
	local strandCount = if reduced then 10 else 20
	for i = 1, strandCount do
		strands[i] = mesh(st, "CutLine", { material = Enum.Material.Neon, color = GOLD_HOT, outline = false, size = Vector3.new(6, 0.4, 0.4) })
	end
	local snapLine = lightLine(st, 2.2, true)
	local nextSnap = snapStart
	local snapped = 0
	local slammed = false
	-- Twist progress at `along` studs: winds behind the diving bird, unwinds behind the snap front.
	local function state(t, along)
		local u = along / length
		local wound = smooth(window(t, diveStart + u * (diveEnd - diveStart) * 0.8 - 0.05, diveStart + u * (diveEnd - diveStart) * 0.8 + 0.25))
		local front = length * window(t, snapStart, snapEnd)
		local snap = if t >= snapStart then smooth(clamp01((front - along) / 6)) else 0
		return wound * (1 - snap), snap
	end
	addLayer(st, function(t)
		local appear = smooth(window(t, st.windupAt, st.releaseAt))
		local fade = window(t, snapEnd + 0.15, st.tailUntil)
		if appear <= 0 then
			g:alpha(0, floorY)
			return true
		end
		local tallest = 0
		for i, s in segs do
			local along = (i - 0.5) * segLen
			local w, snap = state(t, along)
			local theta = w * (turns * 2 * math.pi * along / length + (t - diveStart) * 1.2)
			local h = 0.3 + (axisHeight - 0.3) * w
			-- A slammed segment kicks down hard (a short dip below its rest height reads as the slap).
			local slap = if snap > 0 and snap < 1 then math.sin(snap * math.pi) * 0.25 else 0
			local frame = laneFrame * CFrame.new(0, h - slap, -along) * CFrame.Angles(0, 0, theta)
			g:set(s.face, frame)
			g:set(s.under, frame * CFrame.new(0, -0.4, 0))
			g:set(s.edgeL, frame * CFrame.new(-width * 0.5, 0.05, 0))
			g:set(s.edgeR, frame * CFrame.new(width * 0.5, 0.05, 0))
			g:set(s.grid, frame * CFrame.new(0, 0.06, segLen * 0.5))
			g:set(s.mid, frame * CFrame.new(0, 0.06, 0))
			tallest = math.max(tallest, h + math.abs(math.sin(theta)) * width * 0.5)
		end
		g:commit()
		-- Lines light first (the map draws itself from the caster outward), the tiles follow.
		local drawn = window(t, st.windupAt, st.releaseAt + 0.1)
		g:alpha(function(i)
			local seg = math.floor((i - 1) / 6) + 1
			local reach = clamp01(drawn * 1.3 - (seg - 1) / E_SEGMENTS * 0.6)
			local slot = (i - 1) % 6
			local tile = if slot <= 1 then 0.92 * smooth(reach) * appear else smooth(reach)
			return tile * (1 - fade)
		end, floorY)
		stamp(st, "gyreStrip", tallest * (1 - fade))
		-- Strands: the bird's corkscrew path, laid down behind the dive, gone on the snap.
		local strandFade = 1 - window(t, snapStart, snapStart + 0.2)
		for i = 1, strandCount do
			local h = strands[i]
			if h then
				local u0 = (i - 1) / strandCount
				local u1 = i / strandCount
				local laid = window(t, diveStart + u0 * (diveEnd - diveStart), diveStart + u1 * (diveEnd - diveStart))
				if laid <= 0 or strandFade <= 0 then
					h:SetTransparency(1)
				else
					local a0 = u0 * turns * 2 * math.pi * 1.5
					local a1 = u1 * turns * 2 * math.pi * 1.5
					local r = width * 0.5 + 2.5
					local p0 = (laneFrame * CFrame.new(math.cos(a0) * r, axisHeight + math.sin(a0) * r, -u0 * length)).Position
					local p1 = (laneFrame * CFrame.new(math.cos(a1) * r, axisHeight + math.sin(a1) * r, -u1 * length)).Position
					local span = p1 - p0
					h:SetSize(Vector3.new(span.Magnitude * laid, 0.45, 0.45))
					h:PivotTo(CFrame.lookAlong(p0:Lerp(p1, laid * 0.5), span.Unit) * CFrame.Angles(0, math.pi / 2, 0))
					h:SetTransparency(fadeTo(1 - 0.85 * strandFade * cameraCull(p0:Lerp(p1, 0.5)), math.min(law11Part(p0, floorY), partLaw(h))))
				end
			end
		end
		-- The snap: a white-gold line across the strip rides the front; species bursts every ~16 studs.
		if t >= snapStart and t <= snapEnd + 0.12 then
			local front = length * window(t, snapStart, snapEnd)
			local at = origin + dir * front
			snapLine.place(at - right * width * 0.55 + UP * 0.6, at + right * width * 0.55 + UP * 0.6, 1 - window(t, snapEnd, snapEnd + 0.12), floorY)
			stamp(st, "snapLine", width)
			while t >= nextSnap and snapped < 7 do
				snapped += 1
				nextSnap = snapStart + (snapEnd - snapStart) * snapped / 6
				local p = origin + dir * math.min(length - 4, front + 2)
				burst(st, LIB, "GridSnap", { at = cameraFacing(p + UP * 1), size = if reduced then 40 else 48, lifetime = 0.9, color = TINT })
				if not reduced and snapped % 2 == 1 then
					burst(st, "Impact", "DustSkirt", { at = CFrame.new(p), size = 20, lifetime = 0.8 })
				end
			end
		else
			snapLine.hide()
		end
		if not slammed and t >= snapEnd then
			slammed = true
			local far = origin + dir * (length - 6)
			burst(st, "Energy", "Starburst", { at = cameraFacing(far + UP * 4), size = 20, lifetime = 0.45 })
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(far), size = 34, lifetime = 0.8 })
			table.insert(st.layers, groundRing(st, far, 3, 16, snapEnd, snapEnd + 0.6, GOLD, 0.8))
			cue("GyreSnap", st, far)
		end
		if t >= st.tailUntil then
			g:hideAll()
			snapLine.hide()
			return false
		end
		return true
	end)
	-- Release accents: speed lines down the lane and a twist of gold motes.
	local launched = false
	addLayer(st, function(t)
		if t < diveStart then
			return true
		end
		if not launched then
			launched = true
			burst(st, "Impact", "SpeedCone", { at = CFrame.lookAlong(origin + UP * 8, dir), size = 34, lifetime = 0.55, direction = dir })
			if not reduced then
				burst(st, "Energy", "EnergyMotes", { at = CFrame.new(origin + dir * 30 + UP * axisHeight), size = 30, lifetime = 1.6 })
			end
			cue("GyreDive", st, origin)
		end
		return false
	end)
	handGlint(st)
	-- Performance: a barrel-rolling corkscrew dive (two rolls over the dive), wings tucked, then a flare on the snap.
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, st.releaseAt))
		local diving = window(t, diveStart, diveEnd)
		local flare = envelope(t, snapStart - 0.05, snapEnd + 0.3, 0.08, 0.25)
		local active = load * (1 - window(t, diveEnd, diveEnd + 0.2))
		wings(motion, 30, -30, load * (1 - diving))
		wings(motion, -20, -70, diving * active, 25)
		wings(motion, 60, 20, flare)
		poseAdd(motion, "tail", rot(20, 0, 0), load)
		poseAdd(motion, "tail", rot(-25, 0, 0), flare)
		poseAdd(motion, "head", rot(-20, 0, 0), diving * active)
		rootMove(motion, Vector3.new(0, 1.5 * load + 2.5 * diving * active, 0), CFrame.Angles(0, 0, diving * math.pi * 4 * (if diving < 1 then 1 else 0)))
	end
end

-- F · Short latitude. The target disc is a map: six panels (blue tiles, gold seams, studded undersides) light up
-- on the floor, then their rim edges fold up and in to the centre into a closed bud 15 tall, a white-hot gold seam
-- bursting at the tip on contact (the pull draws enemies in), and fall open flat again. Cast from on a meridian,
-- the server folds the caster along it first (hook.fold.cross).
function Moves.F(st)
	local centre, dir, fp = shapeOf(st)
	local floorY = centre.Y
	local radius = fp.radius or 16
	local hingeR = 1.2
	local reduced = st.quality == "Reduced"
	local g = newGroup(st, "Latitude")
	local panels = {}
	for i = 1, 6 do
		local a = rad(30 + (i - 1) * 60)
		local out = (dir * math.cos(a) + rightOf(dir) * math.sin(a))
		panels[i] = {
			out = out,
			inner = g:add("Inner" .. i, Vector3.new(6.6, 0.45, 7), if i % 2 == 0 then CHART else BLUE, Enum.Material.SmoothPlastic, 1, "Bottom", { tex = "ChartMap" }),
			outer = g:add("Outer" .. i, Vector3.new(14.6, 0.45, radius - hingeR - 7), if i % 2 == 0 then BLUE else CHART, Enum.Material.SmoothPlastic, 1, "Bottom", { tex = "ChartMap" }),
			rim = g:add("Rim" .. i, Vector3.new(15.2, 0.8, 0.8), CORE, Enum.Material.Neon, 1, nil, { kit = "BeamCylinder" }),
			spine = g:add("Spine" .. i, Vector3.new(0.6, 0.8, radius - hingeR), CORE, Enum.Material.Neon, 0.95, nil, { kit = "BeamCylinder" }),
			band = g:add("Band" .. i, Vector3.new(11, 0.7, 0.5), CORE, Enum.Material.Neon, 0.9, nil, { kit = "BeamCylinder" }),
		}
	end
	local foldStart = st.releaseAt - 0.08
	local closeAt = st.contactAt
	local openStart = st.contactAt + 0.22
	local openEnd = st.contactAt + 0.5
	local popped = false
	local opened = false
	-- The white-hot point where the folded edges meet (brightest at contact, law 2).
	local tipStar = mesh(st, "StarBurst", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(9, 9, 1) })
	addLayer(st, function(t)
		local appear = smooth(window(t, st.windupAt, st.releaseAt - 0.1))
		local fade = window(t, openEnd + 0.1, st.tailUntil)
		local fold = easeIn(window(t, foldStart, closeAt), 1.6) * (1 - easeOut(window(t, openStart, openEnd), 1.8))
		local angle = rad(100) * fold
		local tallest = 0
		for _, p in panels do
			local hingePoint = centre + p.out * hingeR
			-- Panel frame: origin on the hinge, +Z along the panel outward (lookAlong(-out) makes -Z point inward,
			-- so the panel runs along +Z), tilted up about its hinge (local X) by the fold angle.
			local base = CFrame.lookAlong(hingePoint + UP * 0.3, -p.out) * CFrame.Angles(-angle, 0, 0)
			local innerLen = 7
			local outerLen = radius - hingeR - 7
			g:set(p.inner, base * CFrame.new(0, 0, innerLen * 0.5))
			g:set(p.outer, base * CFrame.new(0, 0, innerLen + outerLen * 0.5))
			g:set(p.rim, base * CFrame.new(0, 0.05, radius - hingeR - 0.3))
			g:set(p.spine, base * CFrame.new(0, 0.05, (radius - hingeR) * 0.5))
			g:set(p.band, base * CFrame.new(0, 0.05, innerLen))
			tallest = math.max(tallest, math.sin(angle) * (radius - hingeR))
		end
		g:commit()
		g:alpha(function(i)
			local slot = (i - 1) % 5
			local lineFirst = if slot >= 2 then smooth(window(t, st.windupAt, st.windupAt + 0.15)) else appear
			return lineFirst * (1 - fade)
		end, floorY)
		stamp(st, "latitudeBud", tallest * (1 - fade))
		if tipStar then
			local glow = envelope(t, closeAt - 0.06, openStart + 0.05, 0.05, 0.15)
			if glow > 0 then
				local tipAt = centre + UP * (math.sin(angle) * (radius - hingeR) + 0.5)
				local s = 6 + 6 * glow
				tipStar:SetSize(Vector3.new(s, s, 0.8))
				tipStar:PivotTo(cameraFacing(tipAt))
				tipStar:SetTransparency(fadeTo(1 - glow, math.min(law11Part(tipAt, floorY), partLaw(tipStar))))
				stamp(st, "latitudeTip", s * glow)
			else
				hide(tipStar)
			end
		end
		if not popped and t >= closeAt - 0.01 then
			popped = true
			local tip = centre + UP * (math.sin(rad(100)) * (radius - hingeR) - 0.5)
			burst(st, LIB, "FoldPop", { at = cameraFacing(tip), size = 20, lifetime = 0.6 })
			burst(st, "Energy", "Starburst", { at = cameraFacing(tip + UP * 1), size = 14, lifetime = 0.35 })
			if not reduced then
				burst(st, "Energy", "SparkShower", { at = CFrame.new(tip), size = 14, lifetime = 0.6, color = TINT })
			end
			cue("LatitudeFold", st, tip)
		end
		if not opened and t >= openEnd - 0.05 then
			opened = true
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(centre), size = 28, lifetime = 0.8 })
			table.insert(st.layers, groundRing(st, centre, radius * 0.4, radius, openEnd - 0.05, openEnd + 0.45, GOLD, 0.7))
		end
		if t >= st.tailUntil then
			g:hideAll()
			return false
		end
		return true
	end)
	-- The fold crossing along a meridian, when the server folded this cast.
	if type(st.hook) == "table" and type(st.hook.fold) == "table" then
		crossLayer(st, st.hook.fold.cross)
	end
	handGlint(st)
	-- Performance: hover with wings raised high, then the wings clap down and fold in with the panels; head dips.
	st.perform = function(t, motion)
		local load, strike = strokeWeights(t, st.windupAt, st.releaseAt, 0.12, 0.35)
		wings(motion, 75, 10, load)
		wings(motion, -25, -30, strike, 40)
		poseAdd(motion, "head", rot(-22, 0, 0), strike)
		poseAdd(motion, "tail", rot(25, 0, 0), load)
		rootMove(motion, Vector3.new(0, 1.8 * load + 0.6 * strike, 0))
	end
end

-- R · Cross meridian. Two gold meridian walls (light planes 16 tall at the front, trailing lower behind, a white
-- core on the crest, a deep chart-blue haze behind) are drawn along both lanes by two swallows (gold ghost copies
-- of the body) flying both at once; they pass through each other at the crossing in a white X.
local R_SEGMENTS = 9

function Moves.R(st)
	local lanes = {}
	for i = 1, 2 do
		local pf = partFootprint(st, i)
		local o, d = shapeOf(st, pf)
		local part = st.parts[i] or { at = st.contactAt, sweep = { duration = 0.45 } }
		lanes[i] = { origin = o, dir = d, length = pf.length or 70, start = part.at, duration = (part.sweep and part.sweep.duration) or 0.45 }
	end
	local floorY = lanes[1].origin.Y
	local reduced = st.quality == "Reduced"
	-- The crossing: where the two spines meet (falls back to the lanes' midpoint).
	local crossPoint, crossAlong
	do
		local a0, d0, a1, d1 = lanes[1].origin, lanes[1].dir, lanes[2].origin, lanes[2].dir
		local denom = d0.X * d1.Z - d0.Z * d1.X
		if math.abs(denom) > 1e-3 then
			local w = a1 - a0
			local s = (w.X * d1.Z - w.Z * d1.X) / denom
			if s > 0 and s < lanes[1].length then
				crossPoint = a0 + d0 * s
				crossAlong = s
			end
		end
		crossAlong = crossAlong or lanes[1].length * 0.45
		crossPoint = crossPoint or a0:Lerp(a1, 0.5) + d0 * crossAlong
	end
	local g = newGroup(st, "Meridians")
	g.cull = true
	for i, lane in lanes do
		lane.segs = {}
		local segLen = lane.length / R_SEGMENTS
		lane.segLen = segLen
		for k = 1, R_SEGMENTS do
			lane.segs[k] = {
				wall = g:add("Wall" .. i .. "_" .. k, Vector3.new(0.5, 16, segLen), GOLD, Enum.Material.Neon, 0.5, nil, { kit = "GlassPane", thin = "X" }),
				crest = g:add("Crest" .. i .. "_" .. k, Vector3.new(0.7, 0.7, segLen), CORE, Enum.Material.Neon, 1, nil, { kit = "BeamCylinder" }),
				haze = g:add("Haze" .. i .. "_" .. k, Vector3.new(1.6, 17, segLen), INK_SOFT, Enum.Material.SmoothPlastic, 0.42, nil, { kit = "GlassPane", thin = "X" }),
				foot = g:add("Foot" .. i .. "_" .. k, Vector3.new(2.2, 0.3, segLen), GOLD_HOT, Enum.Material.Neon, 0.9),
			}
		end
	end
	local xOuter = mesh(st, "CutX", { material = Enum.Material.Neon, color = GOLD, outline = true, outlineColor = INK, size = Vector3.new(18, 18, 0.6) })
	local xCore = mesh(st, "CutX", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(15, 15, 0.4) })
	local ghost = ghostsFor(st)
	st.usesGhosts = ghost ~= nil
	local darts = {}
	if not ghost then
		for i = 1, 2 do
			darts[i] = mesh(st, "CrescentThick", { material = Enum.Material.Neon, color = GOLD, outline = true, outlineColor = INK, size = Vector3.new(8, 0.8, 3.5) })
		end
	end
	local crossAt = lanes[1].start + lanes[1].duration * (crossAlong / lanes[1].length)
	local crossed = false
	local ended = { false, false }
	addLayer(st, function(t)
		local tailFade = window(t, math.max(lanes[1].start + lanes[1].duration, lanes[2].start + lanes[2].duration) + 0.1, st.tailUntil)
		local tallest = 0
		local cam = Workspace.CurrentCamera
		for i, lane in lanes do
			-- The birds leave at release (the dash), the walls grow behind them; the damage front follows on the server sweep.
			local front = lane.length * window(t, st.releaseAt, lane.start + lane.duration)
			local frame0 = CFrame.lookAlong(lane.origin, lane.dir)
			for k, s in lane.segs do
				local z0 = (k - 1) * lane.segLen
				-- From release the whole line is drawn at once as a low gold fence (the two lines crossing the field);
				-- the wall rises to 16 behind each bird as it flies.
				local z1 = if t >= st.releaseAt then k * lane.segLen else math.min(k * lane.segLen, front)
				if z1 <= z0 + 0.05 then
					g:set(s.wall, PARK)
					g:set(s.crest, PARK)
					g:set(s.haze, PARK)
					g:set(s.foot, PARK)
				else
					local len = z1 - z0
					local behind = front - (z0 + len * 0.5)
					local h = if behind < 0 then 1.6 else 16 * (0.32 + 0.68 * clamp01(1 - behind / 34)) * (1 - 0.55 * tailFade)
					local mid = frame0 * CFrame.new(0, 0, -(z0 + len * 0.5))
					g:set(s.wall, mid * CFrame.new(0, h * 0.5, 0), Vector3.new(0.5, h, len))
					g:set(s.crest, mid * CFrame.new(0, h, 0), Vector3.new(0.7, 0.7, len))
					g:set(s.haze, mid * CFrame.new(0, h * 0.5, 0) * CFrame.new(0, 0, 0) + rightOf(lane.dir) * (if i == 1 then 1.2 else -1.2), Vector3.new(1.6, h * 1.05, len))
					g:set(s.foot, mid * CFrame.new(0, 0.15, 0), Vector3.new(2.2, 0.3, len))
					tallest = math.max(tallest, h)
				end
			end
			-- The swallow at the front of its line: a ghost copy (or a gold dart) at 6 up.
			local head = lane.origin + lane.dir * math.max(0, front) + UP * 6
			local flying = envelope(t, st.releaseAt - 0.02, lane.start + lane.duration + 0.05, 0.05, 0.08)
			if ghost then
				placeGhost(ghost.birds[i], CFrame.lookAlong(head, lane.dir) * rot(0, 0, (if i == 1 then -1 else 1) * 30), flying * 0.75, law11Part(head, floorY))
			elseif darts[i] then
				darts[i]:SetSize(Vector3.new(8, 0.8, 3.5))
				darts[i]:PivotTo(CFrame.lookAlong(head, lane.dir))
				darts[i]:SetTransparency(fadeTo(1 - flying, math.min(law11Part(head, floorY), partLaw(darts[i]))))
			end
			if not ended[i] and t >= lane.start + lane.duration then
				ended[i] = true
				local far = lane.origin + lane.dir * lane.length
				burst(st, "Impact", "ImpactFlash", { at = cameraFacing(far + UP * 5), size = 14, lifetime = 0.35 })
				if not reduced then
					burst(st, "Impact", "RubbleSpray", { at = CFrame.lookAlong(far, lane.dir), size = 18, lifetime = 0.7, direction = lane.dir })
				end
			end
		end
		g:commit()
		g:alpha(1 - tailFade, floorY)
		stamp(st, "meridianWalls", tallest)
		-- The crossing: the two birds pass through each other in a white X.
		if t >= crossAt - 0.02 then
			if not crossed then
				crossed = true
				burst(st, LIB, "FoldPop", { at = cameraFacing(crossPoint + UP * 8), size = 22, lifetime = 0.6 })
				burst(st, "Energy", "Starburst", { at = cameraFacing(crossPoint + UP * 8), size = 16, lifetime = 0.4 })
				cue("CrossPass", st, crossPoint)
			end
			local k = window(t, crossAt - 0.02, crossAt + 0.06)
			local f = window(t, crossAt + 0.25, crossAt + 0.6)
			local size = 18 * (0.4 + 0.6 * easeOut(k, 2))
			local facing = if cam then unitFlat(cam.CFrame.Position - crossPoint, -lanes[1].dir) else -lanes[1].dir
			local frame = CFrame.lookAlong(crossPoint + UP * (size * 0.5 + 0.5), -facing)
			local law = law11Part(crossPoint, floorY)
			if xOuter then
				xOuter:SetSize(Vector3.new(size, size, 0.6))
				xOuter:PivotTo(frame)
				xOuter:SetTransparency(fadeTo(f, math.min(law, partLaw(xOuter))))
			end
			if xCore then
				xCore:SetSize(Vector3.new(size * 0.85, size * 0.85, 0.4))
				xCore:PivotTo(frame * CFrame.new(0, 0, -0.35))
				xCore:SetTransparency(fadeTo(math.min(1, f * 1.2), math.min(law, partLaw(xCore))))
			end
			stamp(st, "crossX", size * (1 - f))
		else
			hide(xOuter)
			hide(xCore)
		end
		if t >= st.tailUntil then
			g:hideAll()
			parkGhosts(st)
			return false
		end
		return true
	end)
	local launched = false
	addLayer(st, function(t)
		if t < st.releaseAt then
			return true
		end
		if not launched then
			launched = true
			for _, lane in lanes do
				burst(st, "Impact", "SpeedCone", { at = CFrame.lookAlong(lane.origin + UP * 6, lane.dir), size = 26, lifetime = 0.45, direction = lane.dir })
			end
		end
		return false
	end)
	handGlint(st)
	-- Performance: wings spread wide, the body banks left then right (two lines at once), fork tail spread.
	st.perform = function(t, motion)
		local load, strike = strokeWeights(t, st.windupAt, st.releaseAt, 0.2, 0.3)
		local bank = math.sin(window(t, st.releaseAt, st.releaseAt + 0.45) * math.pi * 2) * strike
		wings(motion, 45, -15, load)
		wings(motion, 15, 45, strike)
		poseAdd(motion, "tail", rot(15, 0, 0), load + strike)
		poseAdd(motion, "head", rot(-12, 0, 0), strike)
		rootMove(motion, Vector3.new(0, 0.6 * load, -1.5 * strike), CFrame.Angles(0, 0, rad(40) * bank))
	end
end

-- Q · Pole shift. Gridlines light the field like a map (two half-disc covers either side of a 20-wide spine, chart
-- blue and deep chart tiles, gold seams and rims); the swallow flies the centre line and a gold crease is drawn down
-- it. On contact both halves lift on their hinges like book covers, stretching as they rise, to stand 53 tall at 65
-- deg (the held peak: an open book of two printed covers facing each other across the view), slam closed into an A over the crease,
-- and fall open flat again with a white-gold crease of light down the middle.
local Q_EDGES = { -38, -30, -20, -10, 0, 10, 20, 30, 38 } -- column edges along the crease, studs from the centre
local Q_HINGE = 10 -- lateral distance of each cover's hinge from the crease
local Q_STRETCH = 2.0 -- a cover's lateral length grows this much by upright (centre column 29.7 -> 59.4 tall)
local Q_OPEN = 65 -- degrees at the held peak: an open book standing 53 tall, printed inner faces spread across the view
local Q_CLOSED = 100 -- degrees when the covers meet over the crease

function Moves.Q(st)
	local lift = st.parts[1] or { at = st.contactAt }
	local close = st.parts[2] or { at = st.contactAt + 1.25 }
	local creasePart = st.parts[3] or { at = st.contactAt + 1.9 }
	local liftFp = partFootprint(st, 1)
	local centre, dir = shapeOf(st, liftFp)
	local radius = liftFp.radius or 40
	local right = rightOf(dir)
	local floorY = centre.Y
	local reduced = st.quality == "Reduced"
	local frame0 = CFrame.lookAlong(centre + UP * 0.2, dir)
	local cols = {}
	for j = 1, #Q_EDGES - 1 do
		local z0, z1 = Q_EDGES[j], Q_EDGES[j + 1]
		local mid = (z0 + z1) * 0.5
		table.insert(cols, { z = mid, w = (z1 - z0) - 0.35, len = math.sqrt(radius * radius - mid * mid) - Q_HINGE })
	end
	local g = newGroup(st, "PoleShift")
	local covers = {}
	for ci, side in { -1, 1 } do
		local c = { side = side, cols = {}, seams = {}, cross = {} }
		for j, col in cols do
			local tile = if (j + ci) % 2 == 0 then BLUE else CHART
			c.cols[j] = {
				face = g:add("Face" .. ci .. "_" .. j, Vector3.new(col.len, 0.35, col.w), tile, Enum.Material.SmoothPlastic, 1, nil, { tex = "ChartMap" }),
				under = g:add("Under" .. ci .. "_" .. j, Vector3.new(col.len, 0.6, col.w), INK, Enum.Material.SmoothPlastic, 1, "Bottom", { tex = "StudTile" }),
				rim = g:add("Rim" .. ci .. "_" .. j, Vector3.new(0.7, 0.75, col.w + 0.35), GOLD, Enum.Material.Neon, 1, nil, { kit = "BeamCylinder" }),
			}
		end
		for k in Q_EDGES do
			c.seams[k] = g:add("Seam" .. ci .. "_" .. k, Vector3.new(4, 0.6, 0.4), GOLD, Enum.Material.Neon, 0.95, nil, { kit = "BeamCylinder" })
		end
		for k = 1, 3 do
			c.cross[k] = g:add("Cross" .. ci .. "_" .. k, Vector3.new(0.35, 0.55, 40), CREAM, Enum.Material.Neon, 0.85, nil, { kit = "BeamCylinder" }) -- Tier 3 accent: chart-paper grid
		end
		covers[ci] = c
	end
	local spineLen = 2 * math.sqrt(radius * radius - Q_HINGE * Q_HINGE) - 2
	local spine = g:add("Spine", Vector3.new(Q_HINGE * 2 - 0.4, 0.3, spineLen), INK_SOFT, Enum.Material.SmoothPlastic, 1, nil, { tex = "ChartMap" })
	local crease = g:add("Crease", Vector3.new(1.4, 0.5, spineLen), GOLD, Enum.Material.Neon, 1, nil, { kit = "BeamCylinder" })
	local creaseCore = g:add("CreaseCore", Vector3.new(0.45, 0.6, spineLen), CORE, Enum.Material.Neon, 1, nil, { kit = "BeamCylinder" })
	local hingeL = g:add("HingeL", Vector3.new(0.6, 0.6, spineLen), GOLD, Enum.Material.Neon, 0.9, nil, { kit = "BeamCylinder" })
	local hingeR = g:add("HingeR", Vector3.new(0.6, 0.6, spineLen), GOLD, Enum.Material.Neon, 0.9, nil, { kit = "BeamCylinder" })
	-- Cross gridline radii (fraction of the stretched cover length) and the columns each spans.
	local CROSS_R = { 8, 16, 24 }

	local tLift, tUp = lift.at, lift.at + 0.85
	local tClose0, tClose1 = close.at - 0.15, close.at
	local tFall0, tFall1 = close.at + 0.28, close.at + 0.62
	local function angleAt(t)
		if t < tLift then
			return 0
		elseif t < tUp then
			return Q_OPEN * easeOut(window(t, tLift, tUp), 2.2)
		elseif t < tClose0 then
			return Q_OPEN
		elseif t < tClose1 then
			return Q_OPEN + (Q_CLOSED - Q_OPEN) * easeIn(window(t, tClose0, tClose1), 2)
		elseif t < tFall0 then
			return Q_CLOSED
		elseif t < tFall1 then
			-- Falls open under gravity, with a small bounce at the floor.
			local k = window(t, tFall0, tFall1)
			return Q_CLOSED * (1 - easeIn(k, 2))
		end
		local k = window(t, tFall1, tFall1 + 0.18)
		return 6 * math.sin(k * math.pi) * (1 - k)
	end
	local function stretchAt(t)
		if t < tLift then
			return 1
		elseif t < tUp then
			return 1 + (Q_STRETCH - 1) * smooth(window(t, tLift, tUp))
		elseif t < tFall0 then
			return Q_STRETCH
		end
		return Q_STRETCH - (Q_STRETCH - 1) * smooth(window(t, tFall0, tFall1))
	end

	local fired = {}
	local function once(name, fn)
		if not fired[name] then
			fired[name] = true
			fn()
		end
	end
	addLayer(st, function(t)
		local drawn = window(t, st.windupAt, st.releaseAt) -- gridlines light up across the field
		local appear = smooth(window(t, st.windupAt + 0.1, st.releaseAt))
		local fade = window(t, creasePart.at + 0.4, st.tailUntil)
		local angle = rad(angleAt(t))
		local s = stretchAt(t)
		local tallest = 0
		for _, c in covers do
			local side = c.side
			local hinge = frame0 * CFrame.new(side * Q_HINGE, 0, 0) * CFrame.Angles(0, 0, side * angle)
			for j, col in cols do
				local L = col.len * s
				local e = c.cols[j]
				local at = hinge * CFrame.new(side * L * 0.5, 0, -col.z)
				g:set(e.face, at * CFrame.new(0, 0.12, 0), Vector3.new(L, 0.35, col.w))
				g:set(e.under, at * CFrame.new(0, -0.38, 0), Vector3.new(L, 0.6, col.w))
				g:set(e.rim, hinge * CFrame.new(side * (L - 0.3), 0.2, -col.z))
				tallest = math.max(tallest, math.sin(angle) * L)
			end
			for k, z in Q_EDGES do
				local left = cols[math.max(1, k - 1)]
				local rightCol = cols[math.min(#cols, k)]
				local L = math.max(left.len, rightCol.len) * s
				g:set(c.seams[k], hinge * CFrame.new(side * L * 0.5, 0.35, -z), Vector3.new(L, 0.6, 0.4))
			end
			for k, r in CROSS_R do
				local zs = {}
				for _, col in cols do
					if col.len >= r then
						table.insert(zs, col.z)
					end
				end
				local zMin, zMax = math.huge, -math.huge
				for _, z in zs do
					zMin = math.min(zMin, z - 5)
					zMax = math.max(zMax, z + 5)
				end
				if zMax > zMin then
					g:set(c.cross[k], hinge * CFrame.new(side * r * s, 0.36, -(zMin + zMax) * 0.5), Vector3.new(0.35, 0.55, zMax - zMin))
				else
					g:set(c.cross[k], PARK)
				end
			end
		end
		g:set(spine, frame0)
		g:set(crease, frame0 * CFrame.new(0, 0.2, 0))
		g:set(creaseCore, frame0 * CFrame.new(0, 0.28, 0))
		g:set(hingeL, frame0 * CFrame.new(-Q_HINGE, 0.25, 0))
		g:set(hingeR, frame0 * CFrame.new(Q_HINGE, 0.25, 0))
		g:commit()
		-- Opacity: gridlines first, sweeping out from the crease; tiles follow; the crease is drawn by the flight.
		local creaseDrawn = window(t, st.windupAt + 0.35, st.releaseAt)
		local flare = envelope(t, creasePart.at - 0.02, creasePart.at + 0.5, 0.03, 0.45)
		local count = #cols
		g:alpha(function(i)
			if i == spine then
				return appear * 0.9 * (1 - fade)
			elseif i == crease or i == creaseCore then
				return math.max(creaseDrawn, flare) * (1 - fade * 0.6)
			elseif i == hingeL or i == hingeR then
				return drawn * (1 - fade)
			end
			-- Cover parts: index within a cover block decides tile or line.
			local perCover = count * 3 + #Q_EDGES + 3
			local local_ = (i - 1) % perCover
			if local_ < count * 3 then
				local slot = local_ % 3
				if slot == 2 then
					return smooth(drawn * 1.4) * (1 - fade)
				end
				return appear * (1 - fade)
			end
			return smooth(drawn * 1.2) * (1 - fade)
		end, floorY)
		stamp(st, "covers", tallest * (1 - fade))
		stamp(st, "map", drawn * (1 - fade))

		-- Niagara and world reaction on the phases.
		if t >= tLift then
			once("lift", function()
				for _, side in { -1, 1 } do
					local rim = centre + right * side * (radius * 0.7)
					burst(st, "Impact", "DustSkirt", { at = CFrame.new(centre + right * side * Q_HINGE), size = 40, lifetime = 1.0 })
					if not reduced then
						burst(st, "Impact", "BrickBurst", { at = CFrame.new(rim), size = 30, lifetime = 1.1, color = { emissive = BLUE, core = CORE, dark = INK } })
					end
				end
				burst(st, LIB, "MapDrift", { at = CFrame.new(centre + dir * 6), size = 90, loopFor = math.max(0.5, tFall1 - t), color = TINT })
				cue("PoleLift", st, centre)
			end)
		end
		if t >= tClose1 - 0.01 then
			once("close", function()
				local top = centre + UP * 56
				burst(st, LIB, "CreaseLight", { at = CFrame.lookAlong(top, dir), size = 80, lifetime = 1.0, direction = dir })
				burst(st, "Energy", "Starburst", { at = cameraFacing(top), size = 36, lifetime = 0.5 })
				burst(st, "Energy", "SparkShower", { at = CFrame.new(top), size = 40, lifetime = 0.9, color = TINT })
				cue("PoleClose", st, top)
			end)
		end
		if t >= tFall1 - 0.03 then
			once("fall", function()
				for _, side in { -1, 1 } do
					burst(st, "Impact", "ShockRingGround", { at = CFrame.new(centre + right * side * radius * 0.55), size = 44, lifetime = 0.9 })
				end
				if not reduced then
					burst(st, "Impact", "DustSkirt", { at = CFrame.new(centre), size = 44, lifetime = 1.0 })
				end
			end)
		end
		if t >= creasePart.at - 0.02 then
			once("crease", function()
				burst(st, LIB, "CreaseLight", { at = CFrame.lookAlong(centre + UP * 1.5, dir), size = 86, lifetime = 1.2, direction = dir })
				burst(st, "Impact", "ShockRingGround", { at = CFrame.new(centre), size = 60, lifetime = 1.0 })
				table.insert(st.layers, groundRing(st, centre, 4, radius * 0.9, creasePart.at, creasePart.at + 0.9, GOLD, 1.0))
				if not reduced then
					burst(st, "Energy", "EnergyMotes", { at = CFrame.new(centre + UP * 4), size = 60, lifetime = 1.8, color = TINT })
				end
				cue("PoleCrease", st, centre)
			end)
		end
		if t >= st.tailUntil then
			g:hideAll()
			return false
		end
		return true
	end)
	-- The swallow flies the centre line in the wind-up: a gold pen line draws the crease ahead of it.
	local pen = lightLine(st, 1.4, true)
	addLayer(st, function(t)
		local k = window(t, st.windupAt + 0.35, st.releaseAt)
		local fade = window(t, st.releaseAt, st.releaseAt + 0.35)
		if k <= 0 then
			pen.hide()
			return true
		end
		local a = centre - dir * (spineLen * 0.5)
		pen.place(a + UP * 2.5, a:Lerp(centre + dir * (spineLen * 0.5), easeOut(k, 1.6)) + UP * 2.5, 1 - fade, floorY)
		stamp(st, "pen", k * (1 - fade))
		if fade >= 1 then
			pen.hide()
			return false
		end
		return true
	end)
	handGlint(st)
	-- Performance: the swallow rises and flies forward along the centre line in the wind-up, wings high and spread;
	-- on the close its wings snap up together over the back; on the fall it spreads wide and glides.
	st.perform = function(t, motion)
		local rise = smooth(window(t, st.windupAt, st.releaseAt))
		local liftK = envelope(t, tLift, tClose0, 0.2, 0.1)
		local closeK = envelope(t, tClose0, tFall0, 0.08, 0.2)
		local glide = envelope(t, tFall0, st.tailUntil, 0.2, 0.5)
		wings(motion, 55, 10, rise * (1 - closeK))
		wings(motion, 95, 0, closeK)
		wings(motion, 20, 30, glide)
		poseAdd(motion, "head", rot(25, 0, 0), liftK + closeK)
		poseAdd(motion, "tail", rot(30, 0, 0), rise)
		poseAdd(motion, "tail", rot(-20, 0, 0), closeK)
		local settle = 1 - smooth(window(t, tFall1, st.tailUntil))
		rootMove(motion, Vector3.new(0, (5 * rise + 2 * closeK) * settle, -3 * rise * settle))
	end
end

-- ── Event handling ───────────────────────────────────────────────────────────────────────────────
local function onHook(st, now)
	local hook = st.hook
	local fold = type(hook) == "table" and hook.fold
	if type(fold) ~= "table" then
		return
	end
	for _, id in fold.removed or {} do
		retireLine(id, now)
	end
	for _, info in fold.lines or {} do
		drawLine(info)
	end
	for _, info in fold.live or {} do
		drawLine(info) -- a line planted before this client saw its cast (joined late or out of range)
	end
end

local function onAccepted(payload)
	local kit = payload.abilityKit
	if type(kit) ~= "table" or (kit.kitId or kit.speciesId) ~= KIT_ID or payload.replay then
		stats.ignored += 1
		return
	end
	if casts[payload.castId] then
		return
	end
	stats.accepted += 1
	local st = newState(payload)
	casts[st.castId] = st
	qualityOf(st)
	local ok, err = pcall(onHook, st, serverNow())
	if not ok then
		noteError(err)
	end
	local move = Moves[st.slot]
	if move then
		local okMove, errMove = pcall(move, st)
		if not okMove then
			noteError(errMove)
			warn("[S42] " .. tostring(errMove))
		end
	end
end

local function onEvent(kind, payload)
	if type(payload) ~= "table" then
		return
	end
	if kind == "CastAccepted" then
		onAccepted(payload)
		return
	end
	local st = casts[payload.castId]
	if not st then
		return
	end
	if kind == "CastPulse" then
		table.insert(st.pulses, payload)
	elseif kind == "CastResolved" then
		st.resolved = true
		if payload.outcome == "canceled" then
			finishState(st)
		end
	elseif kind == "CastRejected" then
		finishState(st)
	end
end

-- ── Frame step ───────────────────────────────────────────────────────────────────────────────────
local recent = {}
S42.Recent = recent
local posedModels = setmetatable({}, { __mode = "k" })

local function step()
	if not enabled() then
		if next(casts) then
			for _, st in casts do
				finishState(st)
			end
		end
		for id, line in lines do
			line.group:destroy()
			lines[id] = nil
		end
		return
	end
	stats.frames += 1
	refreshCamera()
	-- Performances first, so the sockets the layers read are this frame's pose.
	local petMotions = {}
	for _, st in casts do
		local t = clockOf(st.castId)
		st.t = t
		if st.perform and st.kind == "pet" then
			local model = st.model or companionModel(st.userId)
			st.model = model
			if model and model.PrimaryPart then
				local motion = petMotions[model] or {}
				petMotions[model] = motion
				-- Each cast's pose eases back to rest over its last 0.4 s (the rest -> cast -> rest seam, B11), so
				-- nothing snaps when the cast ends.
				local own = {}
				local ok, err = pcall(st.perform, t, own)
				if not ok then
					noteError(err)
				end
				local settle = smooth(clamp01((st.tailUntil + 0.1 - t) / 0.4))
				for channel, cf in own do
					if typeof(cf) == "CFrame" then
						local eased = if settle < 1 then CFrame.identity:Lerp(cf, settle) else cf
						motion[channel] = if motion[channel] then motion[channel] * eased else eased
					elseif channel == "rootPivot" then
						motion.rootPivot = cf
					end
				end
			end
		end
	end
	-- Skinned bodies posed last frame but not this one go back to rest (bones S42 wrote absolutely).
	for model in posedModels do
		if not petMotions[model] then
			restBones(model)
			posedModels[model] = nil
		end
	end
	for model in petMotions do
		posedModels[model] = true
	end
	if next(petMotions) then
		local t0 = os.clock()
		for model, motion in petMotions do
			local ok, err = pcall(applyPose, model, motion)
			if not ok then
				noteError(err)
			end
		end
		local us = (os.clock() - t0) * 1e6
		stats.poseFrames += 1
		stats.poseMicros += us
		stats.poseMaxMicros = math.max(stats.poseMaxMicros, us)
	end
	for id, st in casts do
		qualityOf(st)
		local alive = false
		for i = #st.layers, 1, -1 do
			local ok, keep = pcall(st.layers[i], st.t)
			if not ok then
				noteError(keep)
				keep = false
			end
			if keep then
				alive = true
			else
				table.remove(st.layers, i)
			end
		end
		-- Ends on the cast clock only (batch 1, G19): a Director hold pauses st.t, so a frozen gate hold keeps every layer.
		if (not alive and st.t > st.releaseAt) or st.t > st.tailUntil + 0.5 then
			recent[id] = st
			task.delay(8, function()
				recent[id] = nil
			end)
			finishState(st)
		end
	end
	if not S42.frozen then
		local ok, err = pcall(stepLines, serverNow())
		if not ok then
			noteError(err)
		end
	end
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function S42.Start()
	if started then
		return
	end
	started = true
	S42.connections = {}
	RunService:BindToRenderStep("S42SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
		local t0 = os.clock()
		local ok, err = pcall(step)
		if next(casts) or next(lines) then
			local ms = (os.clock() - t0) * 1000
			stats.busyFrames = (stats.busyFrames or 0) + 1
			stats.busyMs = (stats.busyMs or 0) + ms
			stats.peakMs = math.max(stats.peakMs or 0, ms)
		end
		if not ok then
			noteError(err)
		end
	end)
	task.spawn(function()
		local net = ReplicatedStorage:WaitForChild("EchowingNet", math.huge)
		local remote = net and net:WaitForChild("CastFX", math.huge)
		if not remote or S42.stopped then
			return
		end
		S42.connections[#S42.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
			local ok, err = pcall(onEvent, kind, payload)
			if not ok then
				noteError(err)
			end
		end)
	end)
	-- Warm the sheets this kit plays (Preload since v236 also warms sheets requested while the switch is off).
	if Flip and Flip.Preload then
		local list = { { "Energy", "Starburst" }, { "Energy", "SparkShower" }, { "Energy", "MuzzleFlare" }, { "Energy", "EnergyMotes" },
			{ "Impact", "DustSkirt" }, { "Impact", "ShockRingGround" }, { "Impact", "SpeedCone" }, { "Impact", "ImpactFlash" },
			{ "Impact", "BrickBurst" }, { "Impact", "RubbleSpray" } }
		for _, effect in { "GridSnap", "FoldPop", "CreaseLight", "MapDrift" } do
			if Species and Species[effect] then
				table.insert(list, { LIB, effect })
			end
		end
		task.spawn(function()
			pcall(Flip.Preload, list)
		end)
	end
end

function S42.Debug()
	local live = {}
	for id, st in casts do
		local budget = nil
		if Flip and Flip.Budget then
			local ok, b = pcall(Flip.Budget, id)
			budget = ok and b or nil
		end
		local parts = 0
		for _, g in st.groups or {} do
			parts += #g.parts
		end
		table.insert(live, { castId = id, slot = st.slot, beat = st.beat, kind = st.kind, layers = #st.layers, quality = st.quality, flipBudget = budget, flips = #st.flips, mapParts = parts })
	end
	local lineCount = 0
	for _ in lines do
		lineCount += 1
	end
	return { stats = stats, live = live, lines = lineCount, species = Species ~= nil }
end

function S42.Lines()
	local out = {}
	local now = serverNow()
	for id, line in lines do
		table.insert(out, { id = id, a = line.a, b = line.b, length = line.length, liveIn = line.liveAt - now, expiresIn = line.expiresAt - now, removed = line.removedAt ~= nil })
	end
	return out
end

-- Studio capture helper: wait for the next S42 cast of `slot` (optionally `kind`), then freeze the Cast Director clock
-- (which also holds these layers) at st[field] + offset. Returns the cast's clocks.
function S42.WaitFreeze(slot, field, offset, kind, timeout)
	if not IS_STUDIO then
		return nil
	end
	local deadline = os.clock() + (timeout or 10)
	local st
	while os.clock() < deadline do
		for _, candidate in casts do
			if candidate.slot == slot and (kind == nil or candidate.kind == kind) and not candidate.frozenSeen then
				st = candidate
				break
			end
		end
		if st then
			break
		end
		task.wait()
	end
	if not st then
		return { error = "no cast" }
	end
	st.frozenSeen = true
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	while clockOf(st.castId) < target and os.clock() < deadline + 10 do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		S42.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

function S42.FreezeAt(castId, field, offset)
	local st = casts[castId]
	if not IS_STUDIO or not st then
		return { error = "no cast" }
	end
	if Director and Director.Thaw then
		Director.Thaw()
	end
	S42.frozen = false
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	local deadline = os.clock() + 10
	while clockOf(castId) < target and os.clock() < deadline do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		S42.frozen = true
	end
	return { castId = castId, frozenAt = clockOf(castId) - st.windupAt }
end

function S42.Thaw()
	S42.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy (bindings, listeners, live casts, lines, ghosts) and require a fresh clone.
function S42.Stop()
	S42.stopped = true
	RunService:UnbindFromRenderStep("S42SpeciesLayers")
	for _, c in S42.connections or {} do
		c:Disconnect()
	end
	for _, st in casts do
		finishState(st)
	end
	for id, line in lines do
		line.group:destroy()
		lines[id] = nil
	end
	for key, g in ghosts do
		for _, b in g.birds do
			b.model:Destroy()
		end
		ghosts[key] = nil
	end
end

function S42.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	S42.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("S42StudioBridge")
	if bridge then
		bridge.OnInvoke = function(command, ...)
			local fn = fresh[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
	end
	return true
end

function S42.LayerLog(castId)
	if castId then
		return layerLogs[castId]
	end
	local out = {}
	for _, id in layerOrder do
		table.insert(out, layerLogs[id])
	end
	return out
end

-- Studio probe with explicit options (at = CFrame or Vector3).
function S42.ProbeBurst(library, effect, opts)
	if not IS_STUDIO or not Flip then
		return nil
	end
	opts = opts or {}
	if typeof(opts.at) == "Vector3" then
		opts.at = CFrame.new(opts.at)
	end
	opts.castId = opts.castId or "s42probe"
	opts.quality = opts.quality or "Full"
	opts.speciesId = KIT_ID
	opts.color = opts.color or TINT
	local ok, h = pcall(Flip.Burst, library, effect, opts)
	return { ok = ok, err = (not ok) and tostring(h) or nil, emitters = ok and h and #h.emitters or nil }
end

-- Studio bench: re-pose cost of n S42 atlas bodies with a full cast pose.
function S42.Bench(n, frames)
	if not IS_STUDIO then
		return nil
	end
	local template = ReplicatedStorage:FindFirstChild("MeridartRig")
	local Rig = if template then nil else require(ReplicatedStorage.Shared.Pets.AtlasPetRig)
	local models = {}
	for i = 1, n or 5 do
		local m = if template then template:Clone() else Rig.Build(KIT_ID)
		m:SetAttribute("SpeciesId", KIT_ID)
		m:PivotTo(CFrame.new(40 + i * 12, 0, 300))
		m.Parent = mapParent()
		models[i] = m
	end
	local total, peak = 0, 0
	for _ = 1, frames or 120 do
		local t0 = os.clock()
		for _, m in models do
			local motion = {}
			wings(motion, 60, 20, 1)
			poseAdd(motion, "head", rot(-20, 15, 5), 1)
			poseAdd(motion, "spine", rot(5, -10, 0), 1)
			poseAdd(motion, "tail", rot(20, 10, 0), 1)
			poseAdd(motion, "legL", rot(-30, 0, 0), 1)
			poseAdd(motion, "legR", rot(-30, 0, 0), 1)
			rootMove(motion, Vector3.new(0, 1, -1), CFrame.Angles(0, 0, rad(30)))
			applyPose(m, motion)
		end
		local ms = (os.clock() - t0) * 1000
		total += ms
		peak = math.max(peak, ms)
		RunService.RenderStepped:Wait()
	end
	for _, m in models do
		m:Destroy()
	end
	return { bodies = n or 5, frames = frames or 120, avgMs = total / (frames or 120), peakMs = peak }
end

S42.Moves = Moves
S42.Channels = CHANNELS

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("S42StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "S42StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = S42[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

S42.Start()

return S42
