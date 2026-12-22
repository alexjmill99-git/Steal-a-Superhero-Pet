--!nonstrict
-- S21 Cragfist species layers for the pet ability overhaul (Phase 4 batch 2, claude-ability-s21-1130).
--
-- Kit: Shared.Pets.AbilityKits.S21 (roster-1 "S21 Cragfist": rock-skinned strength, Tier 2, Heavy). Template: S50 and
-- S35 (atlas body). This module draws what is specific to the species on top of the Cast Director's shared spectacle
-- stack: the summoned basalt (hex column rows, the column fist, the lifted slab, the shear walls and the stratified
-- mountain: pooled kit meshes from VfxMeshPool plus parts built here per cast), the Niagara layers (AbilityFlipbookPlayer:
-- the shared Impact and Energy bakes plus the species bakes in Shared.Vfx.S21CragfistNiagara, library "Cragfist"), the
-- hook's stress cracks on the wombat's body (and on the avatar's basalt gauntlet), the magma version and its Burn fields,
-- and the cast performance of the AtlasPetRig wombat. The avatar's body belongs to the universal cast clip
-- (AvatarCastAnimator); S21 only wears a basalt gauntlet on that clip's casting hand.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "S21". It listens to EchowingNet.CastFX itself (as EnemyReaction does); the
-- Cast Director loads it from controllers/AbilitySpecies.
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at with their sweeps,
-- tailUntil, Burn field expiresAt) on CastDirector.Clock(castId), so hit-stop pauses these layers with the rest of the
-- cast. Casts end on the cast clock (no real-time safety net; a gate Freeze holds them).
-- Hook: abilityKit.hook.charge ({ counter, before, need }) on every cast and abilityKit.hook.empowered on the magma cast
-- (batch 2 op spend + verb); between casts the cracks read the owner's AbilityHook<caster> attribute (counters.stress).
-- Ownership in motion: the gauntlet follows the avatar's right hand every frame; the paw-side cracks and dust follow the
-- pet's CastOrigin (right forepaw); every hero piece is planted on the server's footprint parts.
-- Performance: keyed by anatomical channel (spine, head, jaw, foreL, ...) through CHANNELS, so a rebuilt rig (rebuild
-- batch b04) is a map edit. Re-pose cost: S21.Stats (S13 convention) and S21.Bench.
-- Law 11: after the layers pose a cast, every pooled mesh and own part low enough to bury a warning keeps at most
-- GroundReaction's warning opacity (S13's law11Pass, column tested at no lower than the floor, B7).
--
-- Studio test entry: S21.Debug(), S21.LayerLog(), S21.WaitFreeze(), S21.Bench() through the S21StudioBridge.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local S21 = {}

local KIT_ID = "S21"
local player = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local UP = Vector3.yAxis
local rad = math.rad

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
local Species = nil -- the species bakes (S21CragfistNiagara), registered as AbilityLibrary.Cragfist
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("S21CragfistNiagara")
	if libModule and mine then
		local ok, lib = pcall(require, libModule)
		local ok2, entries = pcall(require, mine)
		if ok and ok2 and type(lib) == "table" and type(entries) == "table" and next(entries) ~= nil then
			lib.Cragfist = lib.Cragfist or entries
			Species = entries
		end
	end
end

-- ── Palette (kit) ────────────────────────────────────────────────────────────────────────────────
local CORE = Color3.fromRGB(255, 238, 206) -- kit core: white-hot magma
local LAVA = Color3.fromRGB(255, 108, 24) -- kit saturated: magma orange
local LAVA_DEEP = Color3.fromRGB(196, 52, 12)
local DARK = Color3.fromRGB(46, 44, 52) -- kit dark: basalt charcoal (outline shells, dust, the mountain's dark faces)
local STONE = Color3.fromRGB(96, 96, 106) -- kit stone: basalt grey
local STONE_D = Color3.fromRGB(70, 68, 78)
local STONE_L = Color3.fromRGB(132, 130, 140)
local CRUST = Color3.fromRGB(62, 54, 54) -- cooled magma crust
local BASALT = Color3.fromRGB(70, 70, 82) -- summoned columns (STONE read near-white in the yard's sun)
local TINT = { emissive = LAVA, core = CORE, dark = DARK }
local STONETINT = { emissive = LAVA, core = CORE, dark = STONE_D }

local casts = {} -- castId -> state
local fields = {} -- Burn field id -> magma pool
local stats = { accepted = 0, ignored = 0, frames = 0, errors = 0, lastError = nil, meshDenied = 0, recent = {}, fields = 0 }
local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end
local started = false

-- ── Audio envelope hooks (no sounds yet; S21/deliver/audio-cues.md lists the cues) ─────────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind, magma = st and st.magma })
	end
end

function S21.SetAudioHook(fn)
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
	return clamp01(x) ^ (p or 2)
end

-- Overshooting rise (0 -> ~1.1 -> 1): basalt punching up and settling.
local function backOut(x, s)
	x = clamp01(x)
	local c1 = s or 1.9
	local c3 = c1 + 1
	return 1 + c3 * (x - 1) ^ 3 + c1 * (x - 1) ^ 2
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

local function hash(n)
	return (math.sin(n * 12.9898 + 78.233) * 43758.5453) % 1
end

local function yawOf(direction)
	return math.atan2(-direction.X, -direction.Z)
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

-- ── Per-layer stage log (acceptance step 3): first visible, peak and last visible, cast-clock seconds after
-- windupAt, per named layer. stamp(st, name, amount) with amount > 0 while the layer shows; the peak is the
-- largest amount (size x opacity, or 1 for a flash).
local layerLogs = {}
local layerOrder = {}
local function stamp(st, name, amount)
	if not st or not st.t or not amount or amount <= 0 then
		return
	end
	local log = st.layerLog
	if not log then
		log = { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, quality = st.quality, magma = st.magma,
			clocks = { release = st.releaseAt - st.windupAt, contact = st.contactAt - st.windupAt, tail = st.tailUntil - st.windupAt }, layers = {} }
		st.layerLog = log
		layerLogs[st.castId] = log
		table.insert(layerOrder, st.castId)
		if #layerOrder > 24 then
			layerLogs[table.remove(layerOrder, 1)] = nil
		end
	end
	local rel = math.floor((st.t - st.windupAt) * 1000 + 0.5) / 1000
	local row = log.layers[name]
	if not row then
		row = { first = rel, peak = rel, last = rel, peakAmount = amount }
		log.layers[name] = row
	else
		row.last = rel
		if amount > row.peakAmount then
			row.peakAmount, row.peak = amount, rel
		end
	end
end

-- ── Pooled hero meshes ───────────────────────────────────────────────────────────────────────────
local PARKED = CFrame.new(0, -4096, 0)
local function mesh(st, name, opts, poolId)
	if not Pool then
		return nil
	end
	opts = opts or {}
	opts.castId = poolId or st.castId
	opts.quality = st.quality
	opts.cframe = opts.cframe or PARKED
	-- The pool's real-time expiry is only a leak guard (120 s, past any gate hold sequence); casts end on the cast clock.
	opts.lifetime = opts.lifetime or 120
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
	if h and st.flips then
		table.insert(st.flips, h)
	end
	return h
end

local LIB = "Cragfist" -- species Niagara library (S21CragfistNiagara, registered at module start)
-- Call sites give the size of the content as authored; take t02 widened the cells (unclipped edges), so the cell is
-- larger than the content by these factors (view widths 520/360, 360/240, 780/640).
local CELL_K = { BasaltBreak = 520 / 360, MagmaVent = 360 / 240, Landslide = 780 / 640 }
local function speciesBurst(st, effect, opts, poolId)
	if not Species or not Species[effect] then
		return nil
	end
	if opts.size then
		opts.size *= CELL_K[effect] or 1
	end
	return burst(st, LIB, effect, opts, poolId)
end

local function stopFlip(h)
	if h and Flip then
		pcall(Flip.Stop, h)
	end
end

local propFolder
local function propParent()
	if not propFolder or not propFolder.Parent then
		propFolder = Instance.new("Folder")
		propFolder.Name = "S21Props"
		propFolder.Parent = Workspace
	end
	return propFolder
end

local beamHolder
local function attachment(st, position)
	if not beamHolder or not beamHolder.Parent then
		beamHolder = Instance.new("Part")
		beamHolder.Name = "S21BeamAnchors"
		beamHolder.Anchored, beamHolder.CanCollide, beamHolder.CanQuery, beamHolder.CanTouch = true, false, false, false
		beamHolder.Transparency, beamHolder.CastShadow = 1, false
		beamHolder.Size = Vector3.one * 0.2
		beamHolder.CFrame = CFrame.identity
		beamHolder.Parent = Workspace
	end
	local a = Instance.new("Attachment")
	a.WorldPosition = position or Vector3.zero
	a.Parent = beamHolder
	st.attachments = st.attachments or {}
	table.insert(st.attachments, a)
	return a
end

local function beam(st, library, effect, a0, a1, opts)
	if not Flip then
		return nil
	end
	opts.castId = st.castId
	opts.quality = st.quality
	opts.speciesId = KIT_ID
	opts.color = opts.color or TINT
	local ok, h = pcall(Flip.Beam, library, effect, a0, a1, opts)
	if not ok then
		stats.errors += 1
		stats.lastError = tostring(h)
		return nil
	end
	if h then
		table.insert(st.flips, h)
	end
	return h
end

-- ── Own parts (built per cast, parented to S21Props, destroyed at End) ───────────────────────────────
local BLOCK, BALL, CYL, WEDGE = Enum.PartType.Block, Enum.PartType.Ball, Enum.PartType.Cylinder, Enum.PartType.Wedge
local NEON, PLASTIC, SLATE = Enum.Material.Neon, Enum.Material.SmoothPlastic, Enum.Material.Slate
local Z90 = CFrame.Angles(0, 0, math.pi / 2) -- a Cylinder part's axis is X; Z90 stands it up
local FLAT = CFrame.Angles(math.pi / 2, 0, 0) -- lays a -Z-facing plane mesh (CrackPlane) flat, facing up

local PARK = PARKED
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
local KitPart = {}
local KIT_FIELDS = { CFrame = "_cf", Size = "_size", Color = "_color", Transparency = "_t", Name = "_name", Material = "_material" }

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
	elseif name == "BeamCylinder" then
		f, d = kitLong(cf, size)
		d = Vector3.new(d.X * 1.33, d.Y, d.Z * 1.33)
	elseif name ~= "GlassPane" and self._shape == Enum.PartType.Cylinder then
		f, d = CFrame.fromMatrix(cf.Position, cf.YVector, cf.XVector), Vector3.new(size.Y, size.X, size.Z)
	elseif name == "GlassPane" or self._thin then
		f, d = kitThin(cf, size, self._thin)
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

function KitPart:Release()
	local h = rawget(self, "_h")
	if h then
		rawset(self, "_h", nil)
		pcall(function()
			h:Release()
		end)
	end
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
	elseif k == "Material" then
		rawset(self, "_material", v)
		if self._h then
			self._h.Part.Material = v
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
		_name = spec.name, _kit = name, _thin = spec.thin, _material = spec.material or Enum.Material.SmoothPlastic }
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
	if (not brick and material ~= Enum.Material.Neon) or (brick and material ~= Enum.Material.SmoothPlastic and material ~= Enum.Material.Plastic) then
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

KitPart.Destroy = KitPart.Release -- finishState destroys st.own

-- BulkMoveTo for plain parts; stand-ins refit their mesh on the CFrame write.
local function kitBulk(parts, frames)
	local plain, plainFrames = {}, {}
	for i, p in parts do
		if typeof(p) == "Instance" then
			table.insert(plain, p)
			table.insert(plainFrames, frames[i])
		else
			p:Put(frames[i], nil)
		end
	end
	if #plain > 0 then
		Workspace:BulkMoveTo(plain, plainFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

local function ownPart(st, name, shape, size, color, material)
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape or BLOCK
	p.Size = size
	p.Color = color
	p.Material = material or PLASTIC
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Transparency = 1
	p.CFrame = PARKED
	p.Parent = propParent()
	st.own = st.own or {}
	table.insert(st.own, p)
	return p
end

-- A cast part drawn as a pooled kit mesh (G06 retrofit), one pool id per cast; a plain part if the pool refuses.
local function ownKit(st, name, shape, size, color, material, kitName, thin)
	st.kitPool = st.kitPool or (tostring(st.castId) .. "#kit")
	local kp = kitPart({ name = name, shape = shape, size = size, color = color, material = material, kit = kitName, thin = thin },
		st.kitPool, if material ~= NEON then DARK else nil)
	if not kp then
		return ownPart(st, name, shape, size, color, material)
	end
	kp.Transparency = 1
	st.own = st.own or {}
	table.insert(st.own, kp)
	return kp
end

kitPrewarm()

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

local function casterRoot(st)
	if st.kind == "pet" then
		local model = st.model or companionModel(st.userId)
		st.model = model
		return model and model.PrimaryPart and model.PrimaryPart.CFrame
	end
	local _, _, root = avatarParts(st.userId)
	return root and root.CFrame
end

-- The paw (pet CastOrigin, right forepaw) or the casting hand.
local function castPoint(st)
	if st.kind == "pet" then
		local model = st.model or companionModel(st.userId)
		st.model = model
		local a = findAttachment(model, "CastOrigin")
		if a then
			return a.WorldPosition
		end
	else
		local _, hand = avatarParts(st.userId)
		if hand then
			return hand.Position
		end
	end
	local root = casterRoot(st)
	return if root then root.Position else (st.origin or Vector3.zero)
end

local function floorBelow(position)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = { propParent() }
	for _, name in { "EchowingCompanions", "VfxMeshPool", "AbilityFlipbookFx", "AbilityReactionLocal", "S21BeamAnchors", "CragfistStress" } do
		local f = Workspace:FindFirstChild(name)
		if f then
			table.insert(exclude, f)
		end
	end
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(exclude, p.Character)
		end
	end
	params.FilterDescendantsInstances = exclude
	local hit = Workspace:Raycast(position + UP * 6, -UP * 40, params)
	return if hit then hit.Position else position
end

-- ── Cast performance: CragfistRig (skinned, cloud since rebuild b04) or the AtlasPetRig wombat ───────────────────
-- The performance is keyed by anatomical channel (model space: -Z forward, +X right; positive pitch raises the front of a
-- part, nose up, leg forward; positive yaw turns it left; positive roll dips the right side) plus a root motion about the
-- hind feet. Each body maps the channels:
-- * CragfistRig (skinned, BodyPlanPose profile S21, quadruped_jointed): CHANNELS -> bones. The S13 seam: deltas in model
--   space are turned into each bone's local frame with the model-pivot basis PetController's setBone uses, multiplied onto
--   the bones BodyPlanPose drives (profile.drives) and written absolutely (then reset) on any other. The root motion goes
--   onto Body as a turn about the hind-foot pivot. jaw, ears and tail have no bones on this rig and are dropped.
-- * The atlas wombat (fallback, a private build without the rig): ATLAS_GROUPS -> rigid groups, re-posed with BulkMoveTo.
-- Both run at RenderPriority.Character + 2, after PetController and BodyPlanPose have posed the body this frame.
local CHANNELS = {
	spine = "Body",
	head = "Head",
	foreL = "FrontL",
	foreR = "FrontR",
	foreLowerL = "FrontLowerL",
	foreLowerR = "FrontLowerR",
	pawL = "FrontPawL",
	pawR = "FrontPawR",
	hindL = "HindL",
	hindR = "HindR",
	hindPawL = "HindPawL",
	hindPawR = "HindPawR",
}
local ATLAS_GROUPS = {
	spine = "Body",
	head = "Head",
	jaw = "FaceJaw",
	earL = "EarL",
	earR = "EarR",
	foreL = "ForeL",
	foreR = "ForeR",
	hindL = "HindL",
	hindR = "HindR",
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
	local channelOf = {}
	for ch, group in ATLAS_GROUPS do
		channelOf[group] = ch
	end
	for _, g in groups do
		g.channel = channelOf[g.name]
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

-- motion = { root = CFrame (model space, about rootPivot), rootPivot = Vector3 (model space), [channel] = CFrame }
local function applyAtlas(model, motion)
	local rig = rigOf(model)
	if not rig then
		return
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
		local m = g.channel and motion[g.channel]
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

-- The skinned seam (S13 / S04): bones with the model-pivot basis PetController's setBone uses.
local function restWorld(bone)
	local parent = bone.Parent
	if parent and parent:IsA("Bone") then
		return restWorld(parent) * bone.CFrame
	end
	return (if parent and parent:IsA("BasePart") then parent.CFrame else CFrame.identity) * bone.CFrame
end

local BodyPlanPose = optional(SharedFolder:FindFirstChild("Pets"), "BodyPlanPose")
local skinned = setmetatable({}, { __mode = "k" })
local function skinnedRig(model)
	local cached = skinned[model]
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
		skinned[model] = false
		return nil
	end
	local driven = {}
	local species = model:GetAttribute("SpeciesId") or KIT_ID
	if BodyPlanPose and BodyPlanPose.Has and BodyPlanPose.Has(species) then
		local ok, profile = pcall(BodyPlanPose.Get, species)
		for _, name in (ok and profile and profile.drives) or {} do
			driven[name] = true
		end
	end
	local pivotInv = model:GetPivot():Inverse()
	local rig = { model = model, map = {}, scale = model:GetScale(), written = {} }
	for channel, name in CHANNELS do
		local bone = bones[name]
		if bone then
			local rest = pivotInv * restWorld(bone)
			rig.map[channel] = { bone = bone, basis = rest.Rotation, inv = rest.Rotation:Inverse(), origin = rest.Position, driven = driven[name] == true }
		end
	end
	skinned[model] = rig
	return rig
end

local function applySkinned(rig, motion)
	local scale = rig.scale
	local touched = {}
	for channel, entry in rig.map do
		local d = motion[channel]
		if channel == "spine" and motion.root then
			-- root motion about the hind-foot pivot, expressed about the Body bone's origin (model space)
			local p = (motion.rootPivot or Vector3.zero) * scale - entry.origin
			local root = CFrame.new(motion.root.Position * scale) * motion.root.Rotation
			local about = CFrame.new(p) * root * CFrame.new(-p)
			d = if d then about * d else about
		end
		if d then
			local l = entry.inv * d * entry.basis
			if entry.driven then
				entry.bone.Transform = entry.bone.Transform * l
			else
				entry.bone.Transform = l
				touched[entry.bone] = true
			end
		end
	end
	-- Bones BodyPlanPose does not drive go back to rest when no cast poses them.
	for bone in rig.written do
		if not touched[bone] then
			bone.Transform = CFrame.identity
		end
	end
	rig.written = touched
end

local function applyPose(model, motion)
	local rig = skinnedRig(model)
	if rig then
		applySkinned(rig, motion)
	else
		applyAtlas(model, motion)
	end
end

-- Pose accumulator: pose(motion, channel, cframe, weight) composes weighted rotations per channel.
local function pose(motion, channel, cf, w)
	if w <= 0.001 then
		return
	end
	local part = CFrame.identity:Lerp(cf, math.min(w, 1.5))
	motion[channel] = if motion[channel] then motion[channel] * part else part
end

-- Root motion: lift (studs), pitch (deg, + rears the front), roll (deg) about the hind feet (rootPivot +Z).
local function rootMotion(motion, lift, pitch, roll, forward, pivotZ)
	motion.rootPivot = Vector3.new(0, 0, pivotZ or 2.4)
	motion.root = CFrame.new(0, lift or 0, -(forward or 0)) * rot(pitch or 0, 0, roll or 0)
end

-- Phase weights for a swing: load over the wind-up, strike through release, recover after.
local function swingWeights(t, w0, r, ext, rec)
	local lead = math.min(0.12, (r - w0) * 0.4)
	local load = smooth(window(t, w0, r - lead))
	local strike = smooth(window(t, r - lead, r + ext))
	local recover = smooth(window(t, r + ext, r + ext + rec))
	return load * (1 - strike), strike * (1 - recover), recover
end

-- ── Cast state ───────────────────────────────────────────────────────────────────────────────────
local function partTimes(kit)
	local list = {}
	for i, part in kit.parts or {} do
		list[i] = part
	end
	return list
end

local function newState(payload)
	local kit = payload.abilityKit
	local caster = kit.caster or {}
	local hook = kit.hook or {}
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
		parts = partTimes(kit),
		origin = payload.origin,
		direction = unitFlat(payload.direction or (payload.aim and payload.origin and (payload.aim - payload.origin)) or -Vector3.zAxis),
		aim = payload.aim,
		meshes = {},
		flips = {},
		layers = {},
		own = {},
		quality = "Full",
		pulses = {},
		resolved = false,
		charge = hook.charge, -- { counter, before, need } (spend + verb, every cast)
		empowered = hook.empowered, -- { verb, counter, stacks, need } on the magma cast only
		started = clockOf(payload.castId),
	}
	st.magma = st.empowered ~= nil
	if typeof(kit.footprint) == "table" and typeof(kit.footprint.direction) == "Vector3" then
		st.direction = unitFlat(kit.footprint.direction, st.direction)
	end
	st.floorY = floorBelow(st.origin or Vector3.zero).Y
	return st
end

local function addLayer(st, fn)
	table.insert(st.layers, fn)
end

local recent = {}
S21.Recent = recent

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
	for _, a in st.attachments or {} do
		a:Destroy()
	end
	for _, p in st.own or {} do
		p:Destroy()
	end
	table.clear(st.own)
	if st.kitPool and Pool then
		pcall(Pool.ReleaseCast, st.kitPool)
	end
	casts[st.castId] = nil
end

-- ── Law 11: enemy warnings win ─────────────────────────────────────────────────────────────────────
local function warningOpacity(position)
	if Ground and Ground.WarningFactor then
		local ok, k = pcall(Ground.WarningFactor, position, true) -- any height: species art stands taller than 4 studs
		if ok and type(k) == "number" then
			return k
		end
	end
	return 1
end

local function fadeTo(transparency, opacity)
	return 1 - (1 - transparency) * opacity
end

-- S13's per-part pass (batch 1): every frame, after the layers have posed this cast, each pooled mesh and own part whose
-- centre lies inside a live enemy warning and whose bottom is below floor + LAW11_LOW keeps at most GroundReaction's
-- warning opacity. A layer sets the unfaded value each frame; a part its layer left alone gets its unfaded value back
-- first. The column is tested at no lower than the floor (B7: WarningFactor ignores points 3 studs under it).
local LAW11_LOW = 4
local law11Own = setmetatable({}, { __mode = "k" }) -- own part -> { base, applied }

local function bottomOf(part)
	local cf, s = part.CFrame, part.Size
	local hy = math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z
	return math.min(part.Position.Y - hy * 0.5, part.Position.Y - s.Y * 0.5)
end

local function law11Factor(p, floorY)
	if floorY and p.Y < floorY then
		p = Vector3.new(p.X, floorY, p.Z)
	end
	return warningOpacity(p)
end

local function law11Handle(h, floorY)
	if not h or h.released or not h.Part then
		return
	end
	local part = h.Part
	local f = if bottomOf(part) < floorY + LAW11_LOW then law11Factor(part.Position, floorY) else 1
	if h.law11Applied ~= nil and h.transparency == h.law11Applied then
		h.transparency = h.law11Base or h.transparency
	end
	if f < 1 and h.transparency < 1 then
		local base = h.transparency
		local faded = 1 - (1 - base) * f
		h:SetTransparency(faded)
		h.law11Base, h.law11Applied = base, faded
		stats.law11Faded = (stats.law11Faded or 0) + 1
	elseif h.law11Applied ~= nil then
		h:SetTransparency(h.law11Base or h.transparency)
		h.law11Base, h.law11Applied = nil, nil
	end
end

local function law11Part(part, floorY)
	local rec = law11Own[part]
	if rec and part.Transparency == rec.applied then
		part.Transparency = rec.base -- its layer did not set it this frame
	end
	local f = if part.Transparency < 1 and bottomOf(part) < floorY + LAW11_LOW then law11Factor(part.Position, floorY) else 1
	if f < 1 then
		local base = part.Transparency
		local faded = 1 - (1 - base) * f
		part.Transparency = faded
		law11Own[part] = { base = base, applied = faded }
		stats.law11Faded = (stats.law11Faded or 0) + 1
	elseif rec then
		law11Own[part] = nil
	end
end

local function law11Pass(st, floorY)
	floorY = floorY or st.floorY or 0
	for h in st.meshes do
		law11Handle(h, floorY)
	end
	for _, part in st.own or {} do
		law11Part(part, floorY)
	end
end

-- ── Camera cone (law 8): no opaque basalt between the follow camera and the caster ─────────────────────
-- The local camera's subject (this client's avatar): a pet cast must keep its line clear too (rig smoke: a pet Q's
-- rubble ring filled the owner's view).
local function localRoot()
	local character = player and player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return root and root.Position
end

local function coneAround(c, position, margin)
	local camera = Workspace.CurrentCamera
	local rel = flat(position - c)
	if rel.Magnitude < (margin or 6) then
		return true
	end
	if camera then
		local back = flat(camera.CFrame.Position - c)
		if back.Magnitude > 1e-3 and rel:Dot(back.Unit) > 0 then
			-- behind the caster, on the camera's side: inside the cone if close to the camera line
			local along = rel:Dot(back.Unit)
			local across = (rel - back.Unit * along).Magnitude
			return across < 4 + along * 0.35
		end
	end
	return false
end

local function inCasterCone(st, position, margin)
	local root = casterRoot(st)
	if root and coneAround(root.Position, position, margin) then
		return true
	end
	local me = localRoot()
	return me ~= nil and coneAround(me, position, margin)
end

-- ── Basalt primitives ────────────────────────────────────────────────────────────────────────────
-- A hex column cluster (MeshKit HexColumns: seven basalt hex columns, one stud on each top, pivot at the floor centre).
local HEX = Vector3.new(0.79796, 1, 0.83481)
local function hexSize(width, height)
	return Vector3.new(width, math.max(0.2, height), width * HEX.Z / HEX.X)
end

-- Column object: rises (overshoot) at t0 over `rise`, holds, sinks from sinkAt over sinkDur. The struck glow lerps the
-- stone toward magma at the rise (law 2: the brightest pixels on the leading edge).
local function newColumn(st, base, width, height, opts)
	opts = opts or {}
	local h = mesh(st, "HexColumns", { material = PLASTIC, color = opts.color or BASALT, outline = opts.outline ~= false,
		outlineColor = DARK, size = hexSize(width, 0.2) })
	-- Lead review (1 Dec): the brightest pixels belong on the rock, not the lime floor. Each column carries a magma cap
	-- on its tallest (middle) column and a glowing seam round its foot, white-hot at its impact, cooling to magma.
	local cap, seam = nil, nil
	if opts.caps ~= false then
		cap = ownPart(st, "ColumnCap", BLOCK, Vector3.new(width * 0.3, 0.45, width * 0.3), CORE, NEON)
		seam = ownPart(st, "ColumnSeam", CYL, Vector3.new(0.22, width * 1.12, width * 1.12), LAVA, NEON)
	end
	return {
		cap = cap,
		seam = seam,
		h = h,
		base = base,
		w = width,
		H = height,
		yaw = opts.yaw or hash(base.X * 0.37 + base.Z * 0.11) * math.pi * 2,
		t0 = opts.t0 or st.contactAt,
		rise = opts.rise or 0.12,
		sinkAt = opts.sinkAt or (st.tailUntil - 0.32),
		sinkDur = opts.sinkDur or 0.3,
		color = opts.color or BASALT,
		glow = opts.glow or 1,
		over = opts.over or 1.9,
	}
end

local function stepColumn(st, c, t, offset)
	local h = c.h
	if not h then
		return false
	end
	if t < c.t0 then
		h:SetTransparency(1)
		if c.cap then
			c.cap.Transparency, c.seam.Transparency = 1, 1
		end
		return true
	end
	local k = window(t, c.t0, c.t0 + c.rise)
	local sink = window(t, c.sinkAt, c.sinkAt + c.sinkDur)
	local hk = backOut(k, c.over) * (1 - easeIn(sink, 1.6))
	local hh = math.max(0.25, c.H * hk)
	h:SetSize(hexSize(c.w, hh))
	local pos = c.base + (offset or Vector3.zero)
	h:PivotTo(CFrame.new(pos) * CFrame.Angles(0, c.yaw, 0))
	-- Smoke review: a long hot lerp turned the summoned basalt brown; the struck glow is short and partial now.
	local hot = (1 - window(t, c.t0 + 0.02, c.t0 + 0.26)) * c.glow
	local base = if st.magma then c.color:Lerp(CRUST, 0.4) else c.color
	h:SetColor(base:Lerp(LAVA, math.clamp(hot * 0.18, 0, 0.18)))
	h:SetTransparency(if sink >= 1 or c.hidden then 1 else 0)
	c.top = pos.Y + hh
	if c.cap then
		-- white-hot through the impact (0.3 s), then magma, out by 0.9 s (magma casts keep a dim glow to the sink)
		local heat = 1 - window(t, c.t0 + 0.3, c.t0 + 0.9)
		local keep = if st.magma then 0.35 else 0
		local glow = math.max(heat, keep) * c.glow
		local frame = CFrame.new(pos) * CFrame.Angles(0, c.yaw, 0)
		c.cap.CFrame = frame * CFrame.new(0, hh * 0.9375 + 0.1, 0)
		c.cap.Color = LAVA:Lerp(CORE, clamp01(1 - window(t, c.t0 + 0.25, c.t0 + 0.6)))
		c.cap.Transparency = if sink >= 1 or c.hidden or glow <= 0.02 then 1 else 1 - glow
		c.seam.CFrame = CFrame.new(pos + UP * 0.12) * Z90
		c.seam.Color = LAVA:Lerp(CORE, clamp01(0.7 - window(t, c.t0 + 0.1, c.t0 + 0.5)))
		c.seam.Transparency = if sink >= 1 or c.hidden or glow <= 0.02 then 1 else 1 - 0.85 * glow
	end
	return sink < 1
end

-- A glowing floor fissure (MeshKit CrackPlane, neon, laid flat): grows from `from` along `dir` to `len` between t0 and t1,
-- white-hot while it grows, cools to magma, fades from fadeAt over fadeDur.
local function newCrack(st, from, dir, len, width, t0, t1, fadeAt, fadeDur, opts)
	opts = opts or {}
	local h = mesh(st, "CrackPlane", { material = NEON, color = LAVA, outline = false, size = Vector3.new(1, 1, 0.05) })
	return { h = h, from = from, dir = unitFlat(dir), len = len, width = width, t0 = t0, t1 = t1, fadeAt = fadeAt, fadeDur = fadeDur or 0.35,
		lift = opts.lift or 0.12, color = opts.color or LAVA, alpha = opts.alpha or 0 }
end

local function stepCrack(st, c, t)
	local h = c.h
	if not h then
		return false
	end
	if t < c.t0 then
		h:SetTransparency(1)
		return true
	end
	local g = easeOut(window(t, c.t0, c.t1), 2)
	local L = math.max(0.3, c.len * g)
	local centre = c.from + c.dir * (L * 0.5)
	local frame = CFrame.fromMatrix(centre + UP * c.lift, c.dir, UP) -- X along the crack, Y up
	-- CrackPlane lies in its XY plane facing -Z: turn it so the plane is flat (normal up).
	h:SetSize(Vector3.new(L, c.width * 0.969, 0.05))
	h:PivotTo(frame * FLAT)
	local hot = 1 - window(t, c.t1 + 0.2, c.t1 + 0.55)
	h:SetColor(c.color:Lerp(CORE, hot * 0.95))
	local fade = window(t, c.fadeAt, c.fadeAt + c.fadeDur)
	h:SetTransparency(math.max(c.alpha, fade))
	stamp(st, "fissure", L * (1 - fade))
	return fade < 1
end

-- A flat glowing ring on the floor (MeshKit RingTorus).
local function newRing(st, centre, r0, r1, t0, t1, color, thick)
	local h = mesh(st, "RingTorus", { material = NEON, color = color or LAVA, outline = false, size = Vector3.new(2 * r0, 0.3, 2 * r0) })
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
		h:SetSize(Vector3.new(2 * r, (thick or 0.8) * (1 - 0.5 * k), 2 * r))
		h:PivotTo(CFrame.new(centre + UP * 0.3))
		h:SetColor((color or LAVA):Lerp(CORE, (1 - k) * 0.6))
		h:SetTransparency(clamp01(k ^ 1.6))
		stamp(st, "groundRing", r * (1 - k))
		if k >= 1 then
			free(st, h)
			return false
		end
		return true
	end
end

local function cameraFacing(position)
	local camera = Workspace.CurrentCamera
	if not camera then
		return CFrame.new(position)
	end
	local look = flat(camera.CFrame.Position - position)
	if look.Magnitude < 1e-3 then
		return CFrame.new(position)
	end
	return CFrame.lookAt(position, position + look)
end

-- Footprint part placed by the server for a kit part (parts carry their original index as `source` when repeated).
local function partFootprint(st, part)
	local fp = st.footprint
	if type(fp) ~= "table" then
		return nil
	end
	if fp.parts then
		return fp.parts[(part and (part.source or part.index)) or 1]
	end
	return fp
end

local function fpOrigin(fp, st)
	return if fp and typeof(fp.origin) == "Vector3" then fp.origin else (st.aim or st.origin or Vector3.zero)
end

local function fpDirection(fp, st)
	return if fp and typeof(fp.direction) == "Vector3" then unitFlat(fp.direction, st.direction) else st.direction
end

local function fanPoint(origin, dir, degrees, r)
	local a = rad(degrees)
	return origin + (dir * math.cos(a) + rightOf(dir) * math.sin(a)) * r
end

-- ── The hook: stored stress (cracks on the body and the gauntlet) ──────────────────────────────────────
-- The counter lives in the owner's AbilityHook<caster> attribute (Hooks.Snapshot counters.stress): "S21" for the wombat,
-- "avatar" for the avatar carrying the kit. A cast's own charge (abilityKit.hook.charge.before) overrides while it runs,
-- so a Studio StressFixture shows; a magma cast spends it (0) and its cracks flare white through the release.
local STRESS_NEED = 6
local castStress = {} -- "userId:key" -> { value, untilAt, white? }

local function snapStress(raw)
	if type(raw) ~= "string" or raw == "" then
		return 0
	end
	local ok, snap = pcall(HttpService.JSONDecode, HttpService, raw)
	local v = ok and type(snap) == "table" and type(snap.counters) == "table" and snap.counters.stress
	if type(v) == "number" then
		return v
	elseif type(v) == "table" and type(v.value) == "number" then
		return v.value
	end
	return 0
end

-- The server keys hook state by caster: "avatar" for the avatar, and the pet's combat root id for a pet, which is its
-- species id (AbilityMechanics init: casterKey = root.id and bodySpecies = root.id; PetLevel<root.id>). So the wombat
-- reads only AbilityHookS21 of its own owner and the avatar only AbilityHookavatar: no other pet's counter drives them.
local function stressOf(owner, key)
	local value = 0
	if owner then
		value = snapStress(owner:GetAttribute("AbilityHook" .. key))
	end
	local o = owner and castStress[owner.UserId .. ":" .. key]
	local white = false
	if o and serverNow() < o.untilAt then
		value = o.value
		white = o.white == true
	end
	return math.clamp(value / STRESS_NEED, 0, 1), white
end

-- Crack strips on the largest BlockArt pieces of the body, head and forelegs, posed on their pieces each frame.
local crackSets = setmetatable({}, { __mode = "k" }) -- model -> set
local crackFolder
local function crackParent()
	-- Hook state on the body, not cast art: kept out of the S21-prefixed cast folders.
	if not crackFolder or not crackFolder.Parent then
		crackFolder = Instance.new("Folder")
		crackFolder.Name = "CragfistStress"
		crackFolder.Parent = Workspace
	end
	return crackFolder
end

local CRACK_GROUPS = { "Body", "Head", "ForeL", "ForeR", "HindL", "HindR", "Tail" }

local function newStrip(size)
	local strip = Instance.new("Part")
	strip.Name = "StressCrack"
	strip.Material = NEON
	strip.Color = LAVA_DEEP
	strip.Anchored, strip.CanCollide, strip.CanQuery, strip.CanTouch, strip.CastShadow = true, false, false, false, false
	strip.Size = size
	strip.Transparency = 1
	strip.Parent = crackParent()
	return strip
end

-- CragfistRig: strips on the back and flanks (an ellipsoid inside the skin's bind box, upper half, where the follow
-- camera sees the body) ride the Body bone; two more run down the fronts of the stone forelegs.
local function buildCracksSkinned(model)
	local skin, best = nil, 0
	for _, d in model:GetDescendants() do
		if d:IsA("MeshPart") then
			local v = d.Size.X * d.Size.Y * d.Size.Z
			if v > best then
				skin, best = d, v
			end
		end
	end
	local bones = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Bone") then
			bones[d.Name] = d
		end
	end
	if not skin or not bones.Body then
		return nil
	end
	local set = { model = model, strips = {}, parts = {}, frames = {}, level = -1 }
	local box, size = skin.CFrame, skin.Size
	local body = bones.Body
	for i = 1, 14 do
		local th = (i / 14) * math.pi * 2 + hash(i * 1.3) * 0.4
		local ph = rad(28 + 50 * hash(i * 2.9))
		local n = Vector3.new(math.cos(ph) * math.cos(th), math.sin(ph), math.cos(ph) * math.sin(th))
		local local_ = Vector3.new(n.X * size.X * 0.45, n.Y * size.Y * 0.44 + size.Y * 0.02, n.Z * size.Z * 0.45)
		local point = box * local_
		local normal = box:VectorToWorldSpace(Vector3.new(n.X / size.X, n.Y / size.Y, n.Z / size.Z)).Unit
		local tangent = normal:Cross(Vector3.new(math.cos(th * 3 + i), 0.3, math.sin(th * 3 + i))).Unit
		local strip = newStrip(Vector3.new(0.18, 0.1, 0.7 + 0.9 * hash(i * 5.1)))
		local cf = CFrame.fromMatrix(point, normal:Cross(tangent), normal)
		table.insert(set.strips, { part = strip, bone = body, rel = body.WorldCFrame:Inverse() * cf })
		table.insert(set.parts, strip)
	end
	for _, name in { "FrontLowerL", "FrontLowerR", "FrontL", "FrontR" } do
		local bone = bones[name]
		if bone then
			local fwd = box.LookVector
			local cf = CFrame.lookAt(bone.WorldPosition + fwd * size.Z * 0.07, bone.WorldPosition + fwd * size.Z)
			local strip = newStrip(Vector3.new(0.14, 0.9, 0.1))
			table.insert(set.strips, { part = strip, bone = bone, rel = bone.WorldCFrame:Inverse() * cf })
			table.insert(set.parts, strip)
		end
	end
	return set
end

local function buildCracks(model)
	-- CragfistRig also carries a BlockArt folder (anchors), so test for the skinned rig's bones first.
	if skinnedRig(model) then
		return buildCracksSkinned(model)
	end
	local art = model:FindFirstChild("BlockArt")
	if not art then
		return nil
	end
	local pieces = {}
	for _, gname in CRACK_GROUPS do
		local g = art:FindFirstChild(gname)
		if g then
			for _, p in g:GetChildren() do
				if p:IsA("BasePart") and p.Transparency < 0.5 then
					table.insert(pieces, p)
				end
			end
		end
	end
	table.sort(pieces, function(a, b)
		return a.Size.X * a.Size.Y * a.Size.Z > b.Size.X * b.Size.Y * b.Size.Z
	end)
	local set = { model = model, strips = {}, parts = {}, frames = {}, level = -1 }
	local count = math.min(#pieces, 14)
	for i = 1, count do
		local piece = pieces[i]
		local s = piece.Size
		for j = 1, (if i <= 6 then 2 else 1) do
			local strip = Instance.new("Part")
			strip.Name = "StressCrack"
			strip.Material = NEON
			strip.Color = LAVA_DEEP
			strip.Anchored, strip.CanCollide, strip.CanQuery, strip.CanTouch, strip.CastShadow = true, false, false, false, false
			local face = if j == 1 then "top" else (if hash(i * 7.1) > 0.5 then "left" else "right")
			local len = math.max(0.4, math.min(s.X, s.Z) * (0.7 + 0.25 * hash(i * 3.3 + j)))
			local local_
			if face == "top" then
				strip.Size = Vector3.new(0.16, 0.08, len)
				local_ = CFrame.new((hash(i * 1.7) - 0.5) * s.X * 0.3, s.Y * 0.5 + 0.02, (hash(i * 2.9) - 0.5) * s.Z * 0.3) * CFrame.Angles(0, (hash(i * 5.3 + j) - 0.5) * 2.2, 0)
			else
				local sx = if face == "left" then -1 else 1
				strip.Size = Vector3.new(0.08, math.max(0.3, s.Y * 0.75), 0.16)
				local_ = CFrame.new(sx * (s.X * 0.5 + 0.02), (hash(i * 4.1) - 0.5) * s.Y * 0.2, (hash(i * 6.7) - 0.5) * s.Z * 0.5) * CFrame.Angles(0, 0, sx * (hash(i * 8.3) - 0.5) * 0.9)
			end
			strip.Transparency = 1
			strip.Parent = crackParent()
			table.insert(set.strips, { part = strip, piece = piece, cf = local_, order = (#set.strips + 1) })
			table.insert(set.parts, strip)
		end
	end
	return set
end

local function crackModels()
	local out = {}
	local folder = Workspace:FindFirstChild("EchowingCompanions")
	if folder then
		for _, model in folder:GetChildren() do
			if model:IsA("Model") and model:GetAttribute("SpeciesId") == KIT_ID then
				table.insert(out, model)
			end
		end
	end
	return out
end

local function stepCracks(now)
	local seen = {}
	for _, model in crackModels() do
		seen[model] = true
		local owner = Players:GetPlayerByUserId(model:GetAttribute("OwnerUserId") or 0)
		local level, white = stressOf(owner, KIT_ID)
		local set = crackSets[model]
		if level <= 0.001 and not white then
			if set and set.level ~= 0 then
				for _, s in set.strips do
					s.part.Transparency = 1
				end
				set.level = 0
			end
			continue
		end
		if not set then
			set = buildCracks(model)
			if not set then
				continue
			end
			crackSets[model] = set
		end
		set.level = level
		local n = #set.strips
		local shown = if white then n else math.ceil(level * n)
		local pulse = 0.5 + 0.5 * math.sin(now * (if level >= 1 then 9 else 4))
		local color = if white then CORE elseif level >= 1 then LAVA:Lerp(CORE, 0.35 + 0.4 * pulse) else LAVA_DEEP:Lerp(LAVA, level)
		for i, s in set.strips do
			if s.bone then
				set.frames[i] = if s.bone.Parent then s.bone.TransformedWorldCFrame * s.rel else PARKED
			else
				set.frames[i] = if s.piece.Parent then s.piece.CFrame * s.cf else PARKED
			end
			s.part.Transparency = if i <= shown then 0 else 1
			s.part.Color = color
		end
		Workspace:BulkMoveTo(set.parts, set.frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
	for model, set in crackSets do
		if not seen[model] or not model.Parent then
			for _, s in set.strips do
				s.part:Destroy()
			end
			crackSets[model] = nil
		end
	end
end

-- ── The avatar's basalt gauntlet (cast geometry on the casting hand) ────────────────────────────────────
local GAUNTLET = {
	{ name = "Cuff", shape = CYL, size = Vector3.new(0.9, 1.25, 1.25), cf = CFrame.new(0, 0.55, 0) * Z90, color = STONE_D },
	{ name = "Knuckle", shape = BLOCK, size = Vector3.new(1.15, 0.7, 1.05), cf = CFrame.new(0, -0.3, 0), color = STONE },
	{ name = "PlateA", shape = WEDGE, size = Vector3.new(1.2, 0.5, 0.8), cf = CFrame.new(0, 0.05, -0.55) * rot(0, 180, 0), color = STONE_D },
	{ name = "PlateB", shape = WEDGE, size = Vector3.new(0.5, 0.5, 0.9), cf = CFrame.new(0.62, 0.25, 0) * rot(0, -90, 0), color = STONE_D },
	{ name = "SeamA", shape = BLOCK, size = Vector3.new(1.2, 0.08, 0.1), cf = CFrame.new(0, 0.12, -0.53), color = LAVA, glow = true },
	{ name = "SeamB", shape = BLOCK, size = Vector3.new(0.1, 0.9, 0.08), cf = CFrame.new(0.3, 0.45, -0.64) * rot(0, 0, 18), color = LAVA, glow = true },
	{ name = "SeamC", shape = BLOCK, size = Vector3.new(0.08, 0.6, 0.1), cf = CFrame.new(-0.6, 0.2, 0.1) * rot(0, 0, -12), color = LAVA, glow = true },
}

local function gauntletLayer(st)
	if st.kind ~= "avatar" then
		return
	end
	local parts = {}
	for _, spec in GAUNTLET do
		local p = ownPart(st, "Gauntlet" .. spec.name, spec.shape, spec.size, spec.color, if spec.glow then NEON else SLATE)
		table.insert(parts, { part = p, spec = spec })
	end
	local list, frames = {}, {}
	for i, g in parts do
		list[i] = g.part
	end
	local endAt = st.tailUntil + 0.25
	addLayer(st, function(t)
		local _, hand = avatarParts(st.userId)
		if not hand then
			return t < endAt
		end
		local appear = smooth(window(t, st.windupAt, st.windupAt + 0.12))
		local vanish = window(t, st.tailUntil - 0.05, endAt)
		local frame = hand.CFrame
		local level = if st.magma then 1 else (st.charge and (st.charge.before or 0) / math.max(1, st.charge.need or STRESS_NEED) or 0)
		local charge = window(t, st.windupAt, st.releaseAt)
		local hot = envelope(t, st.releaseAt - 0.05, st.contactAt + 0.25, 0.05, 0.25)
		for i, g in parts do
			frames[i] = frame * g.spec.cf
			local alpha = if appear <= 0.01 or vanish >= 1 then 1 else clamp01(1 - appear + vanish)
			if g.spec.glow then
				g.part.Color = LAVA_DEEP:Lerp(LAVA, math.max(level, charge)):Lerp(CORE, hot * 0.85)
				g.part.Transparency = alpha
			else
				g.part.Transparency = alpha
			end
		end
		Workspace:BulkMoveTo(list, frames, Enum.BulkMoveMode.FireCFrameChanged)
		stamp(st, "gauntlet", appear * (1 - vanish))
		return t < endAt
	end)
end

-- ── The magma version (hook at full) ────────────────────────────────────────────────────────────────
-- Every damaging part of a magma cast also leaves a real Burn field where it lands (drawn from the CastVerb Burn with its
-- field description, below). On contact each part tears a magma vent open (species MagmaVent bake) and the summoned rock
-- runs with magma (columns crusted, seams white-hot).
-- Magma film review: a lane or fan field sits at the caster's feet, where a camera-facing smoke column buried the avatar.
-- Within 9 studs of the caster or this client's avatar the vent plays its magma and core passes only, smaller, with no
-- smoke; elsewhere it keeps its charcoal smoke.
local function nearAvatar(st, at)
	local root = casterRoot(st)
	if root and flat(root.Position - at).Magnitude < 9 then
		return true
	end
	local me = localRoot()
	return me ~= nil and flat(me - at).Magnitude < 9
end

local function magmaVent(st, at, size, t0)
	local fired = false
	addLayer(st, function(t)
		if not fired and t >= t0 then
			fired = true
			cue("MagmaVent", st, at)
			local close = nearAvatar(st, at)
			local opts = { at = cameraFacing(at), size = if close then size * 0.6 else size, lifetime = 1.0 }
			if close then
				opts.passes = { "emissive", "core" }
			end
			if not speciesBurst(st, "MagmaVent", opts) then
				burst(st, "Energy", "SparkShower", { at = CFrame.new(at + UP), size = size * 0.8, lifetime = 0.6, color = TINT })
			end
			if not close then
				burst(st, "Impact", "SmokeLinger", { at = CFrame.new(at), size = size, lifetime = 1.2, color = TINT, passes = { "dark" } })
			end
		end
		stamp(st, "magmaVent", if fired then 1 - window(t, t0, t0 + 1) else 0)
		return t < t0 + 0.05
	end)
end

local function magmaParts(st)
	if not st.magma then
		return
	end
	for i, part in st.parts do
		-- Lead ruling (30 Nov): the magma residue sits exactly where the server plants each Burn field, which is the part's
		-- footprint origin (casterSide: Footprints.Place(verb.footprint, { caster = part.footprint.origin })): a lane's near
		-- end, a fan's vertex, a disc's centre. The vent opens there; the pool is drawn from the CastVerb Burn field itself.
		local fp = partFootprint(st, part)
		magmaVent(st, floorBelow(fpOrigin(fp, st)), if i == 1 then 22 else 18, (part.at or st.contactAt) + 0.02)
	end
end

-- Burn field: a magma pool on the field's footprint, lit for exactly its lifetime (law: residue = field lifetime).
local function drawField(payload)
	local field = payload.field or (payload.extra and payload.extra.field)
	if type(field) ~= "table" or not field.id or fields[field.id] then
		return
	end
	local fp = field.footprint or {}
	local centre = typeof(fp.origin) == "Vector3" and fp.origin or payload.position or payload.origin
	if typeof(centre) ~= "Vector3" then
		return
	end
	centre = floorBelow(centre)
	local r = (fp.radius or 13.6) * 0.92
	local poolId = "S21Burn" .. tostring(field.id)
	local st = { castId = poolId, quality = "Full", meshes = {}, flips = {}, own = {}, layers = {}, floorY = centre.Y }
	local startAt = serverNow()
	local untilAt = field.expiresAt or (startAt + (field.duration or 4))
	local web = mesh(st, "CrackPlane", { material = NEON, color = LAVA, outline = false, size = Vector3.new(2 * r, 2 * r, 0.05) })
	local ripple = mesh(st, "DiscRipple", { material = NEON, color = CRUST:Lerp(LAVA_DEEP, 0.45), outline = false, size = Vector3.new(2 * r, 0.2, 2 * r) })
	local crust = ownPart(st, "MagmaCrust", CYL, Vector3.new(0.18, 2 * r * 0.96, 2 * r * 0.96), CRUST, SLATE)
	local me = localRoot()
	local close = me ~= nil and flat(me - centre).Magnitude < r * 0.8
	local vent = speciesBurst(st, "MagmaVent", { at = cameraFacing(centre), size = if close then r * 0.8 else r * 1.4,
		loopFor = math.max(0.5, untilAt - startAt), passes = if close then { "emissive", "core" } else nil }, poolId)
	fields[field.id] = { phase = #tostring(field.id) + centre.X * 0.1, st = st, centre = centre, r = r, startAt = startAt, untilAt = untilAt, web = web, ripple = ripple, crust = crust, vent = vent, tick = field.tick or 1, nextTick = startAt + (field.tick or 1) }
	stats.fields += 1
end

local function stepFields(now)
	for id, f in fields do
		local st = f.st
		local k = window(now, f.startAt, f.startAt + 0.2)
		local fade = window(now, f.untilAt - 0.35, f.untilAt)
		local flicker = 0.85 + 0.15 * math.sin(now * 11 + f.phase)
		local law = warningOpacity(f.centre)
		if f.web then
			f.web:SetSize(Vector3.new(2 * f.r * (0.5 + 0.5 * k), 2 * f.r * (0.5 + 0.5 * k), 0.05))
			f.web:PivotTo(CFrame.new(f.centre + UP * 0.2) * CFrame.Angles(0, now * 0.05, 0) * FLAT)
			f.web:SetColor(LAVA:Lerp(CORE, 0.25 * flicker))
			f.web:SetTransparency(fadeTo(clamp01(fade), law))
		end
		if f.ripple then
			f.ripple:SetSize(Vector3.new(2 * f.r * k, 0.2, 2 * f.r * k))
			f.ripple:PivotTo(CFrame.new(f.centre + UP * 0.12) * CFrame.Angles(0, -now * 0.4, 0))
			f.ripple:SetTransparency(fadeTo(clamp01(0.5 + fade), law)) -- magma film review: a full-strength ripple read as a red target
		end
		if f.crust then
			f.crust.CFrame = CFrame.new(f.centre + UP * 0.06) * Z90
			f.crust.Transparency = fadeTo(clamp01(0.15 + fade), law)
		end
		if now >= f.nextTick and now < f.untilAt - 0.2 then
			f.nextTick += f.tick
			burst(st, "Energy", "SparkShower", { at = CFrame.new(f.centre + UP * 0.5), size = f.r * 0.9, lifetime = 0.5, color = TINT }, st.castId)
		end
		if now >= f.untilAt then
			for h in st.meshes do
				pcall(function()
					h:Release()
				end)
			end
			stopFlip(f.vent)
			for _, h in st.flips do
				stopFlip(h)
			end
			for _, p in st.own do
				p:Destroy()
			end
			fields[id] = nil
		end
	end
end

-- ── Move scripts ─────────────────────────────────────────────────────────────────────────────────
local Moves = {}

-- Row of columns across a fan (the "struck organ"): angles a0 -> a1 (degrees off the aim, + toward the right) at radius r,
-- heights h0 -> h1 (or a centre-peaked profile), rising one by one from t0 over `spread` seconds.
local function organRow(st, origin, dir, r, a0, a1, n, heights, t0, spread, opts)
	opts = opts or {}
	local cols = {}
	local full = st.quality == "Full"
	if not full then
		n = math.max(4, math.ceil(n * 0.6))
	end
	local arc = math.abs(rad(a1 - a0)) * r
	local width = math.clamp(arc / n * 0.98, 2.6, 5.2)
	for i = 1, n do
		local u = if n == 1 then 0.5 else (i - 1) / (n - 1)
		local a = a0 + (a1 - a0) * u
		local p = floorBelow(fanPoint(origin, dir, a, r + (hash(i * 3.1 + r) - 0.5) * 1.2))
		local h = heights(u, i)
		local order = if opts.order then opts.order(u, i) else u
		local c = newColumn(st, p, width * (0.9 + 0.2 * hash(i * 1.3)), h, { t0 = t0 + order * spread, rise = opts.rise or 0.1,
			sinkAt = st.tailUntil - 0.3 - (1 - order) * 0.06, outline = full, over = opts.over })
		table.insert(cols, c)
	end
	addLayer(st, function(t)
		local alive, top = false, 0
		for _, c in cols do
			c.hidden = inCasterCone(st, c.base, 5)
			alive = stepColumn(st, c, t) or alive
			top = math.max(top, (c.top or 0) - c.base.Y)
		end
		stamp(st, opts.name or "organRow", top)
		return alive
	end)
	return cols
end

-- Dust and rubble at a row's columns (shared Impact bakes).
local function rowDust(st, cols, t0, size)
	local fired = false
	addLayer(st, function(t)
		if not fired and t >= t0 then
			fired = true
			local step = if st.quality == "Full" then 2 else 3
			for i = 1, #cols, step do
				local c = cols[i]
				burst(st, "Impact", "DustSkirt", { at = CFrame.new(c.base), size = size or 9, lifetime = 0.7, color = STONETINT })
			end
			local mid = cols[math.ceil(#cols / 2)]
			if mid then
				burst(st, "Impact", "RubbleSpray", { at = CFrame.new(mid.base), size = (size or 9) * 1.4, lifetime = 0.8, color = STONETINT, direction = st.direction })
			end
		end
		return not fired
	end)
end

-- M1 · Basalt jab. Three shoulder shoves into the ground; each raises a row of basalt columns 11 tall like a struck organ
-- (beat 1 left to right at 0.6 r, beat 2 right to left at 0.78 r); the finisher raises the organ wall, 14 in the middle.
function Moves.M1(st)
	gauntletLayer(st)
	local beat = st.beat or 1
	local fp = partFootprint(st, st.parts[1]) or st.footprint or {}
	local origin = fpOrigin(fp, st)
	local dir = fpDirection(fp, st)
	local R = fp.radius or 28
	local half = (fp.angle or 140) * 0.5
	local t0 = st.contactAt
	local sweep = (st.parts[1] and st.parts[1].sweep and st.parts[1].sweep.duration) or 0.16
	local cols
	if st.finisher then
		local r = R * 0.7
		cols = organRow(st, origin, dir, r, -half * 0.86, half * 0.86, 11, function(u)
			return 9 + 5 * math.cos((u - 0.5) * math.pi) ^ 2
		end, t0, 0.12, { order = function(u)
			return math.abs(u - 0.5) * 2
		end, name = "organWall", over = 2.2 })
		-- The white-hot heart of the wall and a ring at the vertex.
		local heart = floorBelow(fanPoint(origin, dir, 0, r))
		local flashed = false
		addLayer(st, function(t)
			if not flashed and t >= t0 then
				flashed = true
				cue("OrganWall", st, heart)
				burst(st, "Energy", "EnergyImpact", { at = CFrame.new(heart + UP * 3), size = 16, lifetime = 0.45, color = TINT })
				burst(st, "Impact", "ShockRingGround", { at = CFrame.new(heart), size = 22, lifetime = 0.6, color = TINT })
				speciesBurst(st, "BasaltBreak", { at = cameraFacing(heart), size = 26, lifetime = 0.9, color = STONETINT })
			end
			return not flashed
		end)
		addLayer(st, newRing(st, floorBelow(origin), 2, R * 0.55, t0, t0 + 0.3, LAVA, 0.7))
	else
		local r = R * (if beat == 2 then 0.78 else 0.6)
		local a0, a1 = -half * 0.84, half * 0.84
		if beat == 2 then
			a0, a1 = a1, a0
		end
		cols = organRow(st, origin, dir, r, a0, a1, if beat == 2 then 9 else 8, function(u)
			return 7 + 4 * u
		end, t0, 0.08, { name = "organRow", over = if beat == 2 then 2.4 else 1.9 })
	end
	rowDust(st, cols, t0 + sweep * 0.6, if st.finisher then 12 else 9)
	-- Floor fissures from the shoulder out to the row (they grow with the server's sweep front).
	local shoulder = floorBelow(origin + dir * 1.5)
	local n = if st.finisher then 5 else 3
	local reach = R * (if st.finisher then 0.72 else (if beat == 2 then 0.8 else 0.62))
	for i = 1, n do
		local u = if n == 1 then 0.5 else (i - 1) / (n - 1)
		local a = (u - 0.5) * 2 * half * 0.7
		local c = newCrack(st, shoulder, fanPoint(Vector3.zero, dir, a, 1), reach, if st.finisher then 3.4 else 2.6, t0 - 0.02, t0 + sweep, st.tailUntil - 0.28, 0.26)
		addLayer(st, function(t)
			return stepCrack(st, c, t)
		end)
	end
	local fired = false
	addLayer(st, function(t)
		if not fired and t >= t0 then
			fired = true
			cue(if st.finisher then "OrganFinisher" else "OrganNote", st, shoulder)
			burst(st, "Impact", "FissureLine", { at = CFrame.new(shoulder), size = reach * 1.1, lifetime = 0.5, color = STONETINT, direction = dir })
		end
		return not fired
	end)
	magmaParts(st)
	-- Wombat: a shoulder shove into the ground (left, right), then both shoulders with a small rear (finisher).
	st.perform = function(t, motion)
		local load, strike, recover = swingWeights(t, st.windupAt, st.releaseAt, 0.1, 0.2)
		if st.finisher then
			rootMotion(motion, 0.7 * load - 0.25 * strike, 16 * load - 7 * strike, 0, 0.5 * strike)
			for _, ch in { "foreL", "foreR" } do
				pose(motion, ch, rot(48, 0, 0), load)
				pose(motion, ch, rot(-22, 0, 0), strike)
			end
			pose(motion, "foreLowerL", rot(-30, 0, 0), load)
			pose(motion, "foreLowerR", rot(-30, 0, 0), load)
			pose(motion, "head", rot(18, 0, 0), load)
			pose(motion, "head", rot(-26, 0, 0), strike)
			pose(motion, "jaw", rot(-18, 0, 0), strike)
		else
			local side = if beat == 2 then 1 else -1 -- -1 left shoulder, +1 right shoulder
			local fore = if side < 0 then "foreL" else "foreR"
			rootMotion(motion, -0.25 * strike, -4 * strike, side * (10 * load + 14 * strike), 0.45 * strike)
			pose(motion, "spine", rot(0, -side * 14, 0), load)
			pose(motion, "spine", rot(-6, side * 10, side * 6), strike)
			pose(motion, fore, rot(34, 0, side * 8), load)
			pose(motion, fore, rot(-24, 0, -side * 6), strike)
			pose(motion, "head", rot(8, side * 22, 0), load)
			pose(motion, "head", rot(-14, -side * 12, side * 10), strike)
		end
		pose(motion, "tail", rot(18, 0, 0), strike)
		pose(motion, "hindL", rot(-10, 0, 0), strike)
		pose(motion, "hindR", rot(-10, 0, 0), strike)
	end
end

-- E · Crag press. A stone fist 24 tall, built of hexagonal columns (a column forearm 11 tall and a studded basalt fist 13
-- long), punches up at the near end on release and topples forward, slamming flat along the lane at contact; the slam
-- drives a wave of columns down the rest of the lane on the server's sweep clock, ending in an 18-tall burst at the far
-- end (Tier 2: the second set piece).
function Moves.E(st)
	gauntletLayer(st)
	local fp = partFootprint(st, st.parts[1]) or st.footprint or {}
	local O = fpOrigin(fp, st)
	local d = fpDirection(fp, st)
	local right = rightOf(d)
	local L = fp.length or 95
	local W = fp.width or 26
	local full = st.quality == "Full"
	-- Review lessons: no monolith between the camera and the lane (S37), and the hero must be unmistakable at the held peak
	-- (lead, 1 Dec). The fist punches up beside the lane, at its right third 11 studs ahead, off the camera line: a bundle
	-- of three basalt column clusters for the forearm (12 tall), the studded fist (15 long) turned so the follow camera sees
	-- its side profile, a row of four column knuckles and a column thumb. It holds at the top of the punch (release to
	-- contact - 0.13) with magma glowing white-hot in the forearm seams and across the knuckles (the brightest pixels), then
	-- topples diagonally and slams flat along the lane at contact.
	-- Run 3 review: 11 studs ahead the raised fist left the top of the default frame. At 30 studs ahead (about 53 from the
	-- camera) the whole 25-stud fist, knuckles and thumb included, stands inside the frame at the held peak.
	local B = floorBelow(O + d * 30 + right * (W * 0.34))
	local ARM_H, FIST_L, FIST_W = 10, 14, 15
	local fallDir = unitFlat((O + d * (30 + 24)) - B, d) -- toward the lane centre, 24 studs on
	local yawRot = CFrame.lookAt(Vector3.zero, fallDir).Rotation
	local releaseAt, contactAt = st.releaseAt, st.contactAt
	local sweep = (st.parts[1] and st.parts[1].sweep and st.parts[1].sweep.duration) or 0.35
	local holdEnd = math.max(releaseAt + 0.12, contactAt - 0.13)
	-- Wind-up: the punch point cracks and glows.
	for i = 1, 4 do
		local a = (i - 0.5) / 4 * math.pi * 2 + 0.4
		local c = newCrack(st, B, Vector3.new(math.cos(a), 0, math.sin(a)), 8, 2, st.windupAt + 0.1, releaseAt, contactAt + 0.6, 0.4)
		addLayer(st, function(t)
			return stepCrack(st, c, t)
		end)
	end
	-- The pieces, in the arm frame (origin at the punch point, +Y up the forearm, -Z the fall direction).
	local pieces = {}
	local function piece(name, size, local_)
		local h = mesh(st, name, { material = PLASTIC, color = BASALT, outline = true, outlineColor = DARK, size = size })
		table.insert(pieces, { h = h, local_ = local_ })
	end
	for i, o in { Vector3.new(-2.3, 0, 1.2), Vector3.new(2.3, 0, 1.2), Vector3.new(0, 0, -1.8) } do
		piece("HexColumns", hexSize(5.6, ARM_H + (if i == 3 then 1 else 0)), CFrame.new(o) * CFrame.Angles(0, i * 1.1, 0))
	end
	-- FistGiantBrick: knuckles toward -Z, pivot at the wrist. On the forearm, knuckles up, its width across the camera's
	-- line of sight, so the camera sees the curled fingers and the thumb in profile.
	local fistLocal = CFrame.new(0, ARM_H, 0) * CFrame.Angles(0, math.pi / 2, 0) * CFrame.Angles(math.pi / 2, 0, 0)
	piece("FistGiantBrick", Vector3.new(FIST_W, FIST_W * 0.64, FIST_L), fistLocal)
	for k = 1, 4 do
		-- column knuckles: short clusters standing out of the knuckle face (their +Y along the fist's -Z)
		local x = (k - 2.5) * FIST_W * 0.22
		piece("HexColumns", hexSize(3.6, 4.2), fistLocal * CFrame.new(x, FIST_W * 0.12, -FIST_L * 0.86) * CFrame.Angles(-math.pi / 2, 0, 0))
	end
	-- the thumb: a column cluster folded across the side of the fist
	piece("HexColumns", hexSize(3.8, 8), fistLocal * CFrame.new(-FIST_W * 0.5, -FIST_W * 0.05, -FIST_L * 0.45) * CFrame.Angles(-math.pi / 2, 0, 0.35))
	-- Magma: three white-hot seams down the forearm between its columns, a glowing band across the knuckles.
	local seams = {}
	for _, o in { Vector3.new(0, 0, 1.6), Vector3.new(-1.3, 0, -0.6), Vector3.new(1.3, 0, -0.6) } do
		table.insert(seams, { part = ownKit(st, "FistSeam", BLOCK, Vector3.new(0.7, ARM_H * 0.9, 0.7), CORE, NEON, "BeamCylinder"), local_ = CFrame.new(o + UP * (ARM_H * 0.47)) })
	end
	local knuckleGlow = ownKit(st, "KnuckleGlow", BLOCK, Vector3.new(FIST_W * 0.82, 1.1, 1.2), CORE, NEON, "BeamCylinder")
	local knuckleLocal = fistLocal * CFrame.new(0, FIST_W * 0.12, -FIST_L * 0.9)
	local breakAt = st.tailUntil - 0.45
	local slammed, punched = false, false
	addLayer(st, function(t)
		if t < releaseAt - 0.04 then
			for _, pc in pieces do
				hide(pc.h)
			end
			for _, sm in seams do
				sm.part.Transparency = 1
			end
			knuckleGlow.Transparency = 1
			return true
		end
		if not punched then
			punched = true
			cue("FistPunch", st, B)
			-- the release burst lands with the punch (release peak within 0.1 s)
			burst(st, "Energy", "EnergyImpact", { at = CFrame.new(B + UP * 5), size = 20, lifetime = 0.4, color = TINT })
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(B), size = 20, lifetime = 0.5, color = TINT })
			burst(st, "Impact", "DustColumn", { at = CFrame.new(B), size = 24, lifetime = 0.8, color = STONETINT })
			burst(st, "Impact", "BrickBurst", { at = CFrame.new(B), size = 14, lifetime = 0.7, color = STONETINT })
			speciesBurst(st, "BasaltBreak", { at = cameraFacing(B), size = 44, lifetime = 1.0, color = STONETINT })
		end
		local rise = backOut(window(t, releaseAt - 0.04, releaseAt + 0.06), 1.5)
		local fall = easeIn(window(t, holdEnd, contactAt), 2.4)
		local theta = fall * math.pi * 0.5
		local sink = easeIn(window(t, breakAt, breakAt + 0.4), 1.5)
		local lift = 2.8 * math.sin(theta)
		local tremble = (1 - fall) * rise * 0.12 * math.sin(t * 60)
		local armBase = CFrame.new(B + UP * (lift - (1 - rise) * (ARM_H + FIST_L) - sink * 6) + right * tremble) * yawRot * CFrame.Angles(-theta, 0, 0)
		local tint = if st.magma then BASALT:Lerp(CRUST, 0.4) else BASALT
		local alpha = if sink >= 0.98 then 1 else 0
		for _, pc in pieces do
			if pc.h then
				pc.h:PivotTo(armBase * pc.local_)
				pc.h:SetColor(tint)
				pc.h:SetTransparency(alpha)
			end
		end
		-- magma heat: white-hot through the held punch and the slam, cooling to magma, out before the break
		local heat = math.max(envelope(t, releaseAt - 0.02, contactAt + 0.45, 0.06, 0.4), if st.magma then 0.4 else 0)
		local white = clamp01(1 - window(t, contactAt + 0.1, contactAt + 0.45))
		for _, sm in seams do
			sm.part.CFrame = armBase * sm.local_
			sm.part.Color = LAVA:Lerp(CORE, white)
			sm.part.Transparency = if alpha >= 1 or heat <= 0.02 then 1 else 1 - heat
		end
		knuckleGlow.CFrame = armBase * knuckleLocal
		knuckleGlow.Color = LAVA:Lerp(CORE, white)
		knuckleGlow.Transparency = if alpha >= 1 or heat <= 0.02 then 1 else 1 - heat
		local top = (armBase * CFrame.new(0, ARM_H, 0)).Position.Y + (FIST_L + 3) * math.cos(theta) - B.Y
		stamp(st, "fist", math.max(0, top))
		stamp(st, "fistMagma", heat)
		if not slammed and t >= contactAt then
			slammed = true
			local knuckle = floorBelow(B + fallDir * (ARM_H + FIST_L))
			cue("FistSlam", st, knuckle)
			burst(st, "Energy", "EnergyImpact", { at = CFrame.new(knuckle + UP * 3), size = 20, lifetime = 0.45, color = TINT })
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(knuckle), size = 30, lifetime = 0.7, color = TINT })
			burst(st, "Impact", "CraterRim", { at = CFrame.new(knuckle), size = 14, lifetime = 1.2, color = STONETINT })
			if not speciesBurst(st, "BasaltBreak", { at = cameraFacing(knuckle), size = 38, lifetime = 1.3, color = STONETINT }) then
				burst(st, "Impact", "RubbleSpray", { at = CFrame.new(knuckle), size = 18, lifetime = 0.9, color = STONETINT, direction = d })
			end
			burst(st, "Impact", "FissureLine", { at = CFrame.new(knuckle), size = L * 0.7, lifetime = 0.8, color = STONETINT, direction = d })
		end
		return sink < 1
	end)
	-- The column wave: pairs of clusters every 8 studs from the knuckles to the far end, rising when the server's sweep
	-- front reaches them (position s/L of the lane at contact + sweep * s/L).
	local cols = {}
	local startS = 30 + ARM_H + FIST_L - 4
	local step = if full then 9 else 14
	local s = 14
	local k = 0
	while s < L - 6 do
		k += 1
		-- Smoke review (E cover 0.22): the press heaves the whole lane width, three clusters across, graded 10 -> 18 tall
		-- with distance so the lane reads in perspective. Beside the fallen fist only the left lane heaves (the centre
		-- stays clear in front of the avatar, the right third is the fist).
		for _, side in { -1, 0, 1 } do
			if s < startS and side ~= -1 then
				continue
			end
			local off = side * (W * 0.31 + (hash(k * 2.3 + side) - 0.5) * 1.5)
			local p = floorBelow(O + d * (s + (hash(k + side) - 0.5) * 2) + right * off)
			local frac = s / L
			table.insert(cols, newColumn(st, p, 8 + hash(k * 4.1 + side) * 1.8, 10 + 8 * frac + hash(k * 3.7 + side) * 1.5,
				-- the punch heaves the whole left lane at release (the burst lands with the punch, run 3 burst 0.49 s); the
				-- centre and right lanes heave on the server's sweep after the slam
				{ t0 = if side == -1 then releaseAt + 0.015 * k else contactAt + sweep * frac - 0.02, rise = 0.1, sinkAt = st.tailUntil - 0.34 - 0.15 * (1 - frac), outline = full }))
		end
		s += step
	end
	-- Each row of the wave tears a white-hot crack across the lane as it heaves (the front's leading edge).
	do
		local rs = startS
		while rs < L - 6 do
			local frac = rs / L
			local t0 = contactAt + sweep * frac - 0.03
			local c = newCrack(st, floorBelow(O + d * rs - right * (W * 0.45)), right, W * 0.9, 3.2, t0, t0 + 0.08, st.tailUntil - 0.45, 0.35)
			addLayer(st, function(t)
				return stepCrack(st, c, t)
			end)
			rs += step * 2
		end
	end
	-- Tier 2 second set piece: the far-end heave, three tall clusters (18) and a burst.
	local far = O + d * (L - 6)
	local farAt = contactAt + sweep
	for i, o in { Vector3.new(0, 0, 0), right * 4.2 + d * -1.5, right * -4.2 + d * 1 } do
		table.insert(cols, newColumn(st, floorBelow(far + o), if i == 1 then 8 else 6, if i == 1 then 18 else 13, { t0 = farAt + (i - 1) * 0.04, rise = 0.12, over = 2.2 }))
	end
	addLayer(st, function(t)
		local alive, top = false, 0
		for _, c in cols do
			alive = stepColumn(st, c, t) or alive
			top = math.max(top, (c.top or 0) - c.base.Y)
		end
		stamp(st, "columnWave", top)
		return alive
	end)
	local farFired, waveDust = false, 0
	addLayer(st, function(t)
		-- Dust skirts follow the front down the lane.
		local front = window(t, contactAt, contactAt + sweep)
		local want = math.floor(front * (if full then 5 else 3))
		while waveDust < want do
			waveDust += 1
			local p = floorBelow(O + d * (startS + (L - startS) * waveDust / (if full then 5 else 3)))
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(p), size = 20, lifetime = 0.8, color = STONETINT })
		end
		if not farFired and t >= farAt then
			farFired = true
			cue("FarHeave", st, far)
			burst(st, "Impact", "DustColumn", { at = CFrame.new(floorBelow(far)), size = 18, lifetime = 0.9, color = STONETINT })
			speciesBurst(st, "BasaltBreak", { at = cameraFacing(floorBelow(far)), size = 38, lifetime = 1.1, color = STONETINT })
		end
		return not farFired or waveDust < want
	end)
	-- A magma seam along the centreline behind the front.
	local seamLine = newCrack(st, floorBelow(O + d * startS), d, L - startS - 4, 2.4, contactAt, contactAt + sweep, st.tailUntil - 0.4, 0.38)
	addLayer(st, function(t)
		return stepCrack(st, seamLine, t)
	end)
	magmaParts(st)
	-- Wombat: rears on its hind legs, right forepaw high, and slams it down as the fist punches up; held through the press.
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, releaseAt - 0.04))
		local strike = smooth(window(t, releaseAt - 0.06, releaseAt + 0.08))
		local hold = 1 - smooth(window(t, contactAt + 0.25, contactAt + 0.7))
		local rear = load * (1 - strike)
		rootMotion(motion, 1.3 * rear - 0.3 * strike * hold, 30 * rear - 10 * strike * hold, 0, 0.6 * strike * hold)
		pose(motion, "foreR", rot(70, 0, -10), rear)
		pose(motion, "foreR", rot(-26, 0, 0), strike * hold)
		pose(motion, "foreLowerR", rot(-40, 0, 0), rear)
		pose(motion, "foreLowerR", rot(14, 0, 0), strike * hold)
		pose(motion, "pawR", rot(-20, 0, 0), strike * hold)
		pose(motion, "foreL", rot(30, 0, 8), rear)
		pose(motion, "foreL", rot(-10, 0, 0), strike * hold)
		pose(motion, "head", rot(-16, 10, 0), rear)
		pose(motion, "head", rot(-22, 0, 0), strike * hold)
		pose(motion, "jaw", rot(-24, 0, 0), strike * hold)
		pose(motion, "hindL", rot(-18, 0, 0), rear)
		pose(motion, "hindR", rot(-18, 0, 0), rear)
		pose(motion, "tail", rot(-20, 0, 0), rear)
		pose(motion, "spine", rot(-8, 0, 0), strike * hold)
	end
end

-- F · Load point. It presses one paw down; cracks crawl out for the wind-up (0.6 s, three tiers, each a ring of crack and
-- a magma pulse) until the disc's rim breaks; the disc pops up as one slab on a heave of columns (top 13), hangs and drops,
-- shattering. Launch.
function Moves.F(st)
	gauntletLayer(st)
	local fp = partFootprint(st, st.parts[1]) or st.footprint or {}
	local C = floorBelow(fpOrigin(fp, st))
	local r = fp.radius or 16
	local dir = st.direction
	local full = st.quality == "Full"
	local w0, rel, con = st.windupAt, st.releaseAt, st.contactAt
	local charge = rel - w0
	local paw = floorBelow(castPoint(st))
	-- Cracks crawl from the paw to the disc and out over it in three tiers.
	local toC = flat(C - paw)
	local reachC = toC.Magnitude
	local towards = unitFlat(toC, dir)
	local crawl = newCrack(st, paw, towards, math.max(2, reachC + r * 0.6), 2.2, w0 + charge * 0.05, w0 + charge * 0.5, con + 0.55, 0.3)
	addLayer(st, function(t)
		return stepCrack(st, crawl, t)
	end)
	local tiers = 3
	for k = 1, tiers do
		local tk0 = w0 + charge * (0.15 + 0.28 * (k - 1))
		local spokes = if full then 6 else 4
		for i = 1, spokes do
			local a = (i / spokes + k * 0.17) * math.pi * 2
			local from = C + Vector3.new(math.cos(a), 0, math.sin(a)) * (r * (k - 1) / tiers * 0.9)
			local c = newCrack(st, floorBelow(from), Vector3.new(math.cos(a + 0.3), 0, math.sin(a + 0.3)), r / tiers * 1.05, 1.6, tk0, tk0 + charge * 0.25, con + 0.5, 0.3)
			addLayer(st, function(t)
				return stepCrack(st, c, t)
			end)
		end
		local pulsed = false
		addLayer(st, function(t)
			if not pulsed and t >= tk0 + charge * 0.2 then
				pulsed = true
				cue("LoadTier" .. k, st, C)
				burst(st, "Energy", "RingPulse", { at = CFrame.new(C + UP * 0.4), size = 2 * r * k / tiers, lifetime = 0.35, color = TINT, flat = true })
			end
			return not pulsed
		end)
	end
	addLayer(st, newRing(st, C, r * 0.96, r * 0.98, rel - 0.08, con + 0.4, LAVA, 0.6))
	-- The slab (one disc of basalt, studded crack web on top) and the column heave under it.
	local slab = ownKit(st, "LoadSlab", CYL, Vector3.new(2.6, 2 * r * 0.97, 2 * r * 0.97), BASALT, SLATE, "RimDisc")
	local under = ownKit(st, "LoadSlabUnder", CYL, Vector3.new(0.3, 2 * r * 0.9, 2 * r * 0.9), LAVA, NEON, "lens")
	local web = mesh(st, "CrackPlane", { material = NEON, color = LAVA, outline = false, size = Vector3.new(2 * r * 0.85, 2 * r * 0.85, 0.05) })
	local heave = {}
	local spots = { Vector3.zero }
	for i = 1, (if full then 6 else 3) do
		local a = i / (if full then 6 else 3) * math.pi * 2
		table.insert(spots, Vector3.new(math.cos(a), 0, math.sin(a)) * r * 0.55)
	end
	for i, o in spots do
		table.insert(heave, newColumn(st, floorBelow(C + o), if i == 1 then 7 else 6, 10, { t0 = con - 0.02, rise = 0.1, outline = false, glow = 0.6, caps = false }))
	end
	local TOP = 13
	local popped, dropped = false, false
	local dropAt = con + 0.42
	addLayer(st, function(t)
		if t < con - 0.02 then
			slab.Transparency, under.Transparency = 1, 1
			hide(web)
			for _, c in heave do
				hide(c.h)
			end
			return true
		end
		if not popped then
			popped = true
			cue("SlabPop", st, C)
			burst(st, "Energy", "EnergyImpact", { at = CFrame.new(C + UP * 2), size = 18, lifetime = 0.4, color = TINT })
			burst(st, "Impact", "BrickBurst", { at = CFrame.new(C), size = 2 * r, lifetime = 0.8, color = STONETINT })
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(C), size = 2 * r + 6, lifetime = 0.8, color = STONETINT })
		end
		local up = backOut(window(t, con - 0.02, con + 0.12), 1.6)
		local down = easeIn(window(t, dropAt - 0.16, dropAt), 2)
		local sink = easeIn(window(t, st.tailUntil - 0.3, st.tailUntil - 0.02), 1.4)
		local topY = TOP * up * (1 - down) + 1.3 * down * (1 - sink) - 2 * sink
		local wobble = rot(4 * math.sin(t * 17) * (1 - down), 0, 3 * math.cos(t * 13) * (1 - down))
		local yaw = CFrame.Angles(0, yawOf(dir), 0)
		slab.CFrame = CFrame.new(C + UP * (topY - 1.3)) * yaw * wobble * Z90
		local magmaTint = if st.magma then CRUST else BASALT
		slab.Color = magmaTint:Lerp(LAVA, 0.15 * (1 - window(t, con, con + 0.2)))
		slab.Transparency = if sink >= 1 then 1 else 0
		under.CFrame = CFrame.new(C + UP * (topY - 2.75)) * yaw * wobble * Z90
		under.Color = LAVA:Lerp(CORE, 0.3 * (1 - window(t, con, con + 0.35)))
		under.Transparency = if sink >= 1 or topY < 3 then 1 else 0.05
		if web then
			web:PivotTo(CFrame.new(C + UP * (topY + 0.06)) * yaw * wobble * FLAT)
			web:SetColor(LAVA:Lerp(CORE, 0.7 * (1 - window(t, con, con + 0.35))))
			web:SetTransparency(if sink >= 1 then 1 else 0.1 + 0.5 * window(t, dropAt, st.tailUntil))
		end
		for _, c in heave do
			c.H = math.max(0.3, topY - 2.6)
			c.sinkAt = st.tailUntil + 1 -- the heave follows the slab, not its own sink
			stepColumn(st, c, t)
			if c.h then
				c.h:SetTransparency(if sink >= 1 or c.H < 0.6 then 1 else 0)
			end
		end
		stamp(st, "slab", math.max(0, topY))
		if not dropped and t >= dropAt then
			dropped = true
			cue("SlabDrop", st, C)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(C), size = 2 * r + 8, lifetime = 0.6, color = TINT })
			if not speciesBurst(st, "BasaltBreak", { at = cameraFacing(C), size = 30, lifetime = 1.0, color = STONETINT }) then
				burst(st, "Impact", "RubbleSpray", { at = CFrame.new(C), size = 18, lifetime = 0.8, color = STONETINT })
			end
		end
		return sink < 1
	end)
	magmaParts(st)
	-- Wombat: lifts the right forepaw, presses it down slowly through the charge, head low; jolts as the slab pops.
	st.perform = function(t, motion)
		local lift = smooth(window(t, w0, w0 + 0.12)) * (1 - smooth(window(t, w0 + 0.12, rel)))
		local press = smooth(window(t, w0 + 0.1, rel))
		local pop = envelope(t, con - 0.02, con + 0.35, 0.05, 0.3)
		local rec = 1 - smooth(window(t, con + 0.3, st.tailUntil))
		rootMotion(motion, -0.35 * press * rec + 0.45 * pop, -6 * press * rec + 8 * pop, 6 * press * rec, 0)
		pose(motion, "foreR", rot(56, 0, -6), lift)
		pose(motion, "foreR", rot(-28, 0, 0), press * rec)
		pose(motion, "foreLowerR", rot(-36, 0, 0), lift)
		pose(motion, "foreLowerR", rot(10, 0, 0), press * rec)
		pose(motion, "pawR", rot(-16, 0, 0), press * rec)
		pose(motion, "head", rot(-18, 6, 0), press * rec)
		pose(motion, "head", rot(14, 0, 0), pop)
		pose(motion, "spine", rot(-5, 0, 4), press * rec)
		pose(motion, "foreL", rot(10, 0, 0), press * rec)
		pose(motion, "tail", rot(-14, 0, 0), press * rec)
		pose(motion, "tail", rot(25, 0, 0), pop)
		-- a shudder through the charge
		pose(motion, "spine", rot(0, 0, 2.5 * math.sin(t * 46)), press * (1 - pop))
	end
end

-- R · Shear bed. The lane splits lengthwise (a white-hot seam races out on part 1's sweep). The left half slides forward
-- 20 studs and the right half back (on part 2's clock), grinding: each half's inner edge is a sheared fault wall of
-- columns 16-18 tall; they pile into pressure ridges at the ends and the exposed bed glows in the trenches they leave.
function Moves.R(st)
	gauntletLayer(st)
	local p1, p2 = st.parts[1], st.parts[2]
	local fp = partFootprint(st, p1) or st.footprint or {}
	local O = fpOrigin(fp, st)
	local d = fpDirection(fp, st)
	local right = rightOf(d)
	local L = fp.length or 70
	local W = fp.width or 20
	local full = st.quality == "Full"
	local con = st.contactAt
	local s1 = (p1 and p1.sweep and p1.sweep.duration) or 0.35
	local at2 = (p2 and p2.at) or (con + 0.4)
	local s2 = (p2 and p2.sweep and p2.sweep.duration) or 0.4
	local SLIDE = 20
	local fy = floorBelow(O + d * (L * 0.5)).Y
	-- Half slabs (thin crust plates) and their trenches.
	local halves = {}
	for _, side in { -1, 1 } do
		local slab = ownKit(st, "ShearHalf", BLOCK, Vector3.new(W * 0.48, 1.2, L), STONE_D, SLATE, "SlabTorn", "Y")
		local trench = ownPart(st, "ShearTrench", BLOCK, Vector3.new(W * 0.46, 0.25, 1), LAVA, NEON)
		table.insert(halves, { side = side, slab = slab, trench = trench })
	end
	local seam = ownPart(st, "ShearSeam", BLOCK, Vector3.new(0.9, 0.3, 1), CORE, NEON)
	-- Fault walls: columns along each half's inner edge.
	local walls = {}
	local n = if full then 9 else 6
	for _, side in { -1, 1 } do
		local list = {}
		for i = 1, n do
			local u = (i - 1) / (n - 1)
			-- Review lesson: no end-on wall in front of the avatar. The walls start 14 studs out and grade from 9 tall near the
			-- caster to 18 far away, so the follow camera reads the split along the lane in perspective.
			local s0 = if side < 0 then 14 + u * (L - 26) else 20 + u * (L - 26)
			local hgt = 9 + 9 * (s0 / L) + 1.5 * hash(i * 2.7 + side)
			local c = newColumn(st, Vector3.zero, 4.4 + hash(i * 1.9) * 1.2, hgt, { t0 = con - 0.03 + 0.12 * (s0 / L), rise = 0.1, outline = full, glow = 0.7, yaw = hash(i * 4.3 + side) * math.pi * 2 })
			c.s0 = s0
			c.i = i
			c.side = side
			table.insert(list, c)
		end
		walls[side] = list
	end
	local sparksAt = 0
	addLayer(st, function(t)
		if t < con - 0.03 then
			seam.Transparency = 1
			for _, h in halves do
				h.slab.Transparency, h.trench.Transparency = 1, 1
			end
			for _, list in walls do
				for _, c in list do
					hide(c.h)
				end
			end
			return true
		end
		local race = easeOut(window(t, con - 0.03, con + s1), 1.6)
		local fwd = smooth(window(t, con + 0.05, con + 0.05 + 0.55)) -- left half forward
		local back = smooth(window(t, at2, at2 + 0.5)) -- right half back
		local cool = window(t, st.tailUntil - 0.5, st.tailUntil - 0.05)
		local sink = easeIn(window(t, st.tailUntil - 0.32, st.tailUntil - 0.02), 1.4)
		local grinding = envelope(t, con + 0.05, at2 + 0.55, 0.05, 0.12)
		local lift = 0.6 * window(t, con - 0.03, con + 0.05) * (1 - sink)
		-- seam
		local len = math.max(0.5, L * race)
		seam.Size = Vector3.new(1.1 + 0.6 * grinding, 0.3, len)
		seam.CFrame = CFrame.lookAt(O + d * (len * 0.5) + UP * 0.15, O + d * (len + 1) + UP * 0.15)
		seam.Color = CORE:Lerp(LAVA, window(t, con + s1, con + s1 + 0.3)):Lerp(CRUST, cool)
		seam.Transparency = if sink >= 1 then 1 else 0
		-- halves: left keeps its front at the far end and loses its back (forward slide); right keeps its back
		for _, h in halves do
			-- Lead ruling: both halves cover the whole lane on the first damaging frame and slide opposite ways.
			local shift = if h.side < 0 then SLIDE * fwd else -SLIDE * back
			local a, b = 0, L -- extent along the lane
			if h.side < 0 then
				a = math.min(b, shift)
			else
				b = math.max(a, b + shift)
			end
			local lenH = math.max(0.5, b - a)
			local ctr = O + d * ((a + b) * 0.5) + right * (h.side * W * 0.26) + UP * (lift - 0.55)
			h.slab.Size = Vector3.new(W * 0.48, 1.2, lenH)
			h.slab.CFrame = CFrame.lookAt(ctr, ctr + d) * CFrame.new((hash(t * 31 + h.side) - 0.5) * 0.12 * grinding, 0, 0)
			h.slab.Color = if st.magma then CRUST else Color3.fromRGB(54, 54, 64)
			h.slab.Transparency = if sink >= 1 then 1 else 0
			-- trench: the bed exposed behind the moving half (left: near end, right: far end)
			local tl = if h.side < 0 then a else (L - b)
			if tl > 0.3 then
				local tc = if h.side < 0 then O + d * (tl * 0.5) else O + d * (b + tl * 0.5)
				h.trench.Size = Vector3.new(W * 0.46, 0.25, tl)
				h.trench.CFrame = CFrame.lookAt(tc + right * (h.side * W * 0.26) + UP * 0.1, tc + right * (h.side * W * 0.26) + UP * 0.1 + d)
				h.trench.Color = LAVA:Lerp(CORE, 0.3 * grinding):Lerp(CRUST, cool)
				h.trench.Transparency = if sink >= 1 then 1 else 0
			else
				h.trench.Transparency = 1
			end
		end
		-- fault walls slide with their halves and pile up at the ends
		local top = 0
		for side, list in walls do
			for _, c in list do
				local s
				if side < 0 then
					s = math.min(c.s0 + SLIDE * fwd, L - 3 - (n - c.i) * 1.3)
				else
					s = math.max(c.s0 - SLIDE * back, 14 + (c.i - 1) * 1.3)
				end
				local jitter = right * ((hash(t * 23 + c.i * 7 + side) - 0.5) * 0.35 * grinding)
				local p = O + d * s + right * (side * 3.2)
				c.base = Vector3.new(p.X, fy, p.Z) + jitter + UP * lift
				c.H = 9 + 9 * (s / L) + 1.5 * hash(c.i * 2.7 + side)
				c.hidden = inCasterCone(st, c.base, 6)
				c.sinkAt = st.tailUntil - 0.32
				stepColumn(st, c, t)
				top = math.max(top, (c.top or 0) - c.base.Y)
			end
		end
		stamp(st, "faultWalls", top)
		-- grinding sparks along the fault
		if grinding > 0.2 and t >= sparksAt then
			sparksAt = t + (if full then 0.09 else 0.16)
			local u = hash(t * 13.7)
			local p = O + d * (L * (0.1 + 0.85 * u)) + UP * (2 + 10 * hash(t * 7.1))
			burst(st, "Energy", "SparkShower", { at = CFrame.new(p), size = 9, lifetime = 0.45, color = TINT })
		end
		return sink < 1
	end)
	local fired1, fired2 = false, false
	addLayer(st, function(t)
		if not fired1 and t >= con then
			fired1 = true
			cue("ShearSplit", st, O)
			burst(st, "Impact", "FissureLine", { at = CFrame.new(floorBelow(O + d * 4)), size = L, lifetime = 0.7, color = STONETINT, direction = d })
			burst(st, "Energy", "EnergyImpact", { at = CFrame.new(floorBelow(O + d * 10) + UP * 2), size = 12, lifetime = 0.35, color = TINT })
			burst(st, "Impact", "SkidDust", { at = CFrame.new(floorBelow(O + d * (L * 0.6) - right * W * 0.25)), size = 20, lifetime = 0.9, color = STONETINT, direction = d })
		end
		if not fired2 and t >= at2 then
			fired2 = true
			cue("ShearGrind", st, O + d * L * 0.5)
			burst(st, "Impact", "SkidDust", { at = CFrame.new(floorBelow(O + d * (L * 0.5) + right * W * 0.25)), size = 20, lifetime = 0.9, color = STONETINT, direction = -d })
			burst(st, "Impact", "RubbleSpray", { at = CFrame.new(floorBelow(O + d * (L - 6))), size = 16, lifetime = 0.8, color = STONETINT, direction = d })
			if full then
				burst(st, "Impact", "SmokeLinger", { at = CFrame.new(floorBelow(O + d * L * 0.5)), size = 30, lifetime = 1.2, color = STONETINT })
			end
		end
		return not (fired1 and fired2)
	end)
	magmaParts(st)
	-- Wombat: braces wide and shears its shoulders apart: left paw drags forward, right paw hauls back, body twisting.
	st.perform = function(t, motion)
		local brace = smooth(window(t, st.windupAt, st.releaseAt))
		local fwd = smooth(window(t, con, con + 0.6))
		local back = smooth(window(t, at2, at2 + 0.5))
		local rec = 1 - smooth(window(t, at2 + 0.6, st.tailUntil))
		local rock = math.sin(t * 22) * envelope(t, con, at2 + 0.55, 0.05, 0.15)
		rootMotion(motion, -0.4 * brace * rec, -5 * brace * rec, 4 * rock, 0)
		pose(motion, "hindL", rot(-14, 0, 16), brace * rec)
		pose(motion, "hindR", rot(-14, 0, -16), brace * rec)
		pose(motion, "foreL", rot(-30, 0, 10), fwd * rec)
		pose(motion, "foreR", rot(30, 0, -10), back * rec)
		pose(motion, "spine", rot(0, 14 * fwd - 22 * back, 0), rec)
		pose(motion, "head", rot(-10, -16 * fwd + 20 * back, 6 * rock), rec)
		pose(motion, "jaw", rot(-14, 0, 0), (fwd + back) * 0.5 * rec)
		pose(motion, "tail", rot(10, 20 * rock, 0), rec)
	end
end

-- Q · Mountain release. It digs in and the cracks on its body go white; the field bulges. A stratified basalt mountain 65
-- tall erupts under the enemies (part 1, Launch): a concave charcoal spire with two shoulder peaks (28 and 34) that read
-- inside the default frame. It stands against the sky for a beat; magma lines race up it (strata seams ignite bottom to
-- top, six racing beams) and it comes apart in a landslide to every side (part 2): it slumps into the ground while rubble
-- tumbles outward and a rubble ring rises around it.
local Q_H = 65
local function stratumColor(j)
	local list = { Color3.fromRGB(40, 42, 54), Color3.fromRGB(58, 60, 74), Color3.fromRGB(40, 42, 54), Color3.fromRGB(78, 80, 94), Color3.fromRGB(50, 50, 62), Color3.fromRGB(66, 64, 78) }
	return list[(j % #list) + 1]
end

local function buildPeak(st, list, centre, H, R0, tiers, power, lean, seed)
	-- Each stratum: an opaque cylinder; a lighter seam ring above it (ignites with the magma race).
	local dz = H / tiers
	for j = 0, tiers - 1 do
		local y0 = j * dz
		local r = R0 * (1 - (y0 + dz * 0.5) / H) ^ power
		r = math.max(r, 1.4)
		local off = lean * (y0 / H) + Vector3.new((hash(seed + j * 1.7) - 0.5) * r * 0.07, 0, (hash(seed + j * 2.3) - 0.5) * r * 0.07)
		local p = ownKit(st, "Stratum", CYL, Vector3.new(dz + 0.05, 2 * r, 2 * r), stratumColor(j + seed), SLATE, "HexColumns")
		table.insert(list, { part = p, base = centre, local_ = CFrame.new(off + UP * (y0 + dz * 0.5)) * Z90, y = y0 + dz * 0.5, r = r, kind = "stratum" })
		if j < tiers - 1 and (tiers < 10 or j % 3 == 2) then -- a seam every third stratum on the tall peaks
			local s = ownKit(st, "StrataSeam", CYL, Vector3.new(0.45, 2 * r * 1.03, 2 * r * 1.03), STONE_L, PLASTIC, "RimDisc")
			table.insert(list, { part = s, base = centre, local_ = CFrame.new(off + UP * (y0 + dz)) * Z90, y = y0 + dz, r = r, kind = "seam" })
		end
	end
	-- The summit: two leaning wedges make a sharp, broken tip.
	local tip = ownKit(st, "Summit", WEDGE, Vector3.new(R0 * 0.16, H * 0.12, R0 * 0.14), DARK, SLATE, "SlabTorn")
	table.insert(list, { part = tip, base = centre, local_ = CFrame.new(lean + UP * (H * 0.97)) * rot(0, seed * 37, 0), y = H, r = 1, kind = "tip" })
	local tip2 = ownKit(st, "Summit", WEDGE, Vector3.new(R0 * 0.12, H * 0.09, R0 * 0.12), STONE_D, SLATE, "SlabTorn")
	table.insert(list, { part = tip2, base = centre, local_ = CFrame.new(lean * 0.95 + UP * (H * 0.95)) * rot(0, seed * 37 + 180, 0), y = H * 0.95, r = 1, kind = "tip" })
end

function Moves.Q(st)
	gauntletLayer(st)
	local p1, p2 = st.parts[1], st.parts[2]
	local fp = partFootprint(st, p1) or st.footprint or {}
	local C = floorBelow(fpOrigin(fp, st))
	local R = fp.radius or 30
	local d = st.direction
	local right = rightOf(d)
	local full = st.quality == "Full"
	local w0, rel, con = st.windupAt, st.releaseAt, st.contactAt
	local slideAt = (p2 and p2.at) or (con + 1.6)
	local slideSweep = (p2 and p2.sweep and p2.sweep.duration) or 0.5
	local raceAt = con + 0.35 -- the strata ignite while the peak stands (the held peak shows the magma lines)
	local endAt = st.tailUntil
	-- Review lessons (no camera inside a dome, no wall in front of the avatar): the target-anchored disc can reach the
	-- caster, so the mountain body is sized and placed from the caster's distance. Its base radius is at most 24 and its
	-- near foot stays at least 10 studs ahead of the caster: M slides away along the aim (up to 0.6 R) when the pack is
	-- close. The rest of the footprint is drawn at floor level (bulge cracks, then the rubble ring of the landslide).
	local casterAt = (casterRoot(st) or CFrame.new(st.origin or C)).Position
	-- keep clear of the caster and of this client's avatar (the camera subject; a pet's Q may land beside its owner)
	local keepClear = { casterAt }
	local me = localRoot()
	if me then
		table.insert(keepClear, me)
	end
	local function nearestTo(centre)
		local best = math.huge
		for _, q in keepClear do
			best = math.min(best, flat(centre - q).Magnitude)
		end
		return best
	end
	local R0 = math.min(R * 0.94, 24)
	local shift = 0
	for _ = 1, 40 do
		-- the rubble ring (R0 x 1.2) stays 6 studs off both; slide the peak away first, then shrink it (not below 12)
		if nearestTo(C + d * shift) >= R0 * 1.2 + 6 then
			break
		elseif shift < R * 0.6 then
			shift = math.min(R * 0.6, shift + 2)
		elseif R0 > 12 then
			R0 = math.max(12, R0 * 0.92)
		else
			break
		end
	end
	local M = floorBelow(C + d * shift)
	local nearM = nearestTo(M) -- nearest kept-clear point to the mountain centre
	-- Cracks on the caster go white through the wind-up (the hook overlay; read by stepCracks for the pet).
	if st.userId then
		castStress[st.userId .. ":" .. (if st.kind == "pet" then KIT_ID else "avatar")] = { value = STRESS_NEED, untilAt = con + 0.6, white = true }
	end
	-- The bulge: the field rises as a cracked dome, magma light in radial cracks, dust at the rim.
	local bulgeR = math.clamp(nearM - 7, 8, R0 * 1.15)
	local bulge = ownKit(st, "Bulge", BALL, Vector3.new(2 * bulgeR, 8, 2 * bulgeR), STONE_D, SLATE, "SphereShell")
	for i = 1, (if full then 8 else 5) do
		local a = i / (if full then 8 else 5) * math.pi * 2 + 0.2
		local c = newCrack(st, C, Vector3.new(math.cos(a), 0, math.sin(a)), R * 0.92, 2.4, w0 + (rel - w0) * 0.35, rel, con + 0.3, 0.25, { lift = 0.25 })
		addLayer(st, function(t)
			c.lift = 0.25 + 3.6 * smooth(window(t, w0 + (rel - w0) * 0.35, rel)) * (1 - window(t, con, con + 0.2))
			return stepCrack(st, c, t)
		end)
	end
	local rumbled = false
	addLayer(st, function(t)
		local k = smooth(window(t, w0 + (rel - w0) * 0.3, rel))
		local gone = window(t, con, con + 0.25)
		local shake = math.sin(t * 40) * 0.15 * k
		bulge.CFrame = CFrame.new(M + UP * (-4 + 7.8 * k + shake - 4 * gone))
		bulge.Transparency = if k <= 0.01 or gone >= 1 then 1 else 0
		stamp(st, "bulge", k * (1 - gone) * 4)
		if not rumbled and k > 0.3 then
			rumbled = true
			cue("FieldBulge", st, C)
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(C), size = 2 * R, lifetime = 1.0, color = STONETINT })
		end
		return gone < 1
	end)
	-- The mountain: main concave spire (65) leaning slightly away, plus two shoulder peaks toward the camera's sides.
	local list = {}
	local away = d * 3
	buildPeak(st, list, M, Q_H, R0, 22, 1.55, away, 1)
	local shoulders = {
		{ c = M - d * (R0 * 0.15) + right * (R0 * 0.8), h = 34, r = R0 * 0.5 },
		{ c = M - d * (R0 * 0.05) - right * (R0 * 0.85), h = 28, r = R0 * 0.45 },
	}
	for i, s in shoulders do
		local base = floorBelow(s.c)
		buildPeak(st, list, base, s.h, s.r, if full then 7 else 5, 1.3, -d * 1.5 + right * (if i == 1 then 2 else -2), 3 + i * 4)
	end
	-- Flank slabs break the stepped outline (Full only).
	if full then
		for i = 1, 8 do
			local a = i / 8 * math.pi * 2 + 0.3
			local y = 8 + 26 * hash(i * 3.9)
			local r = R0 * (1 - y / Q_H) ^ 1.55
			local dirA = Vector3.new(math.cos(a), 0, math.sin(a))
			local p = ownKit(st, "FlankSlab", WEDGE, Vector3.new(r * 0.5, 10 + 6 * hash(i * 1.1), r * 0.4), if i % 2 == 0 then DARK else STONE_D, SLATE, "SlabTorn")
			table.insert(list, { part = p, base = M, local_ = CFrame.lookAt(dirA * (r * 0.8) + UP * y, dirA * (r * 3) + UP * (y - 4)) * rot(-18, 0, 0), y = y, r = r, kind = "flank" })
		end
	end
	-- Racing magma lines: six beams up the flanks (three segments each), on the spire.
	local lines = {}
	if Flip then
		for i = 1, (if full then 6 else 3) do
			local a = (i / (if full then 6 else 3)) * math.pi * 2 + 0.5
			local dirA = Vector3.new(math.cos(a), 0, math.sin(a))
			local pts = {}
			for k, y in { 0.5, 18, 38, 58 } do
				local r = R0 * (1 - y / Q_H) ^ 1.55
				pts[k] = M + away * (y / Q_H) + dirA * (r + 0.6) + UP * y
			end
			table.insert(lines, { pts = pts, seg = 1, beams = {} })
		end
	end
	local rubble = mesh(st, "CraterRim", { material = PLASTIC, color = STONE_D, outline = full, outlineColor = DARK, size = Vector3.new(2 * R0 * 1.2, 6, 2 * R0 * 1.2) })
	local chunks = {}
	if Pool then
		for i = 1, (if full then 22 else 10) do
			local a = i / (if full then 22 else 10) * math.pi * 2 + hash(i) * 0.4
			local dirA = Vector3.new(math.cos(a), 0, math.sin(a))
			local y0 = 10 + 40 * hash(i * 2.2)
			local r0 = R0 * (1 - y0 / Q_H) ^ 1.55
			local h = mesh(st, "BrickChunk", { material = PLASTIC, color = if i % 3 == 0 then DARK else STONE_D, outline = false, size = Vector3.new(4, 2.5, 2.6) * (1 + hash(i * 5.5)) })
			table.insert(chunks, { h = h, dir = dirA, y0 = y0, r0 = r0, r1 = R0 * (0.85 + 0.35 * hash(i * 3.3)), delay = hash(i * 7.7) * 0.35, spin = (hash(i * 9.1) - 0.5) * 12 })
		end
	end
	local erupted, peaked, raced, slid = false, false, false, false
	local seamsLit = 0
	addLayer(st, function(t)
		local rise = backOut(window(t, rel - 0.02, rel + 0.26), 1.3) -- the eruption lands at release
		local slump = easeIn(window(t, slideAt, slideAt + 0.95), 1.6)
		local spread = smooth(window(t, slideAt, slideAt + 0.8))
		local raceK = smooth(window(t, raceAt, raceAt + 0.5))
		local cool = window(t, slideAt + 0.4, endAt)
		local yOff = -Q_H * (1 - rise) - Q_H * 1.05 * slump
		local top = 0
		local parts, frames = {}, {}
		for _, e in list do
			local hidden = t < rel - 0.02 or slump >= 0.995
			local y = e.y + yOff
			if e.kind == "stratum" or e.kind == "seam" then
				local scale = 1 + 0.18 * spread
				local cf = CFrame.new(e.base + UP * yOff) * e.local_
				local p = e.part
				local pos = cf.Position
				local out = flat(pos - e.base) * (scale - 1)
				table.insert(parts, p)
				table.insert(frames, CFrame.new(out) * cf)
				if e.kind == "seam" then
					local lit = raceK * Q_H > e.y
					if lit and p.Material ~= NEON then
						p.Material = NEON
						seamsLit += 1
					end
					p.Color = if lit then LAVA:Lerp(CORE, 0.9 - 0.5 * window(t, raceAt + 0.6, slideAt)):Lerp(CRUST, cool) else STONE_L
				end
				p.Transparency = if hidden or y < -1 then 1 else 0
			else
				local cf = CFrame.new(e.base + UP * yOff) * e.local_
				table.insert(parts, e.part)
				table.insert(frames, CFrame.new(flat(cf.Position - e.base) * 0.25 * spread) * cf)
				e.part.Transparency = if hidden or y < -1 then 1 else 0
			end
			if not hidden and e.part.Transparency < 1 then
				top = math.max(top, y + (if e.kind == "tip" then 2 else 0))
			end
		end
		kitBulk(parts, frames)
		stamp(st, "mountain", math.max(0, top))
		if not erupted and t >= rel - 0.02 then
			erupted = true
			cue("MountainErupt", st, C)
			burst(st, "Energy", "EnergyImpact", { at = CFrame.new(M + UP * 4), size = 30, lifetime = 0.5, color = TINT })
			burst(st, "Impact", "DustColumn", { at = CFrame.new(M), size = 40, lifetime = 1.2, color = STONETINT })
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(C), size = 2 * R * 1.04, lifetime = 0.8, color = TINT })
			burst(st, "Impact", "BrickBurst", { at = CFrame.new(C), size = 2 * R, lifetime = 1.0, color = STONETINT })
		end
		if not peaked and t >= con + 0.35 then
			peaked = true
			cue("MountainStand", st, C)
			if full then
				for i = 1, 3 do
					local a = i / 3 * math.pi * 2
					burst(st, "Impact", "DustColumn", { at = CFrame.new(floorBelow(M + Vector3.new(math.cos(a), 0, math.sin(a)) * R0 * 0.8)), size = 16, lifetime = 1.0, color = STONETINT })
				end
			end
		end
		if not raced and t >= raceAt then
			raced = true
			cue("MagmaRace", st, C)
			for _, line in lines do
				if not speciesBurst(st, "MagmaVent", { at = cameraFacing(line.pts[1]), size = 16, lifetime = 1.0 }) then
					burst(st, "Energy", "SparkShower", { at = CFrame.new(line.pts[1] + UP), size = 12, lifetime = 0.6, color = TINT })
				end
			end
		end
		-- the racing beams: each line grows segment by segment, then cools and drops with the slump
		for li, line in lines do
			local k = window(t, raceAt + li * 0.03, raceAt + 0.5 + li * 0.03)
			local segs = #line.pts - 1
			local want = math.min(segs, math.floor(k * segs) + 1)
			if k > 0 and t < slideAt + 0.3 then
				while line.seg <= want do
					local i = line.seg
					local a0 = attachment(st, line.pts[i])
					local a1 = attachment(st, line.pts[i])
					line.beams[i] = { a0 = a0, a1 = a1, h = beam(st, "Energy", "BeamStrip", a0, a1, { width = 2.2, textureSpeed = 3, color = TINT, duration = math.max(0.3, slideAt + 0.3 - t) }) }
					line.seg += 1
				end
				for i, b in line.beams do
					local u = clamp01(k * segs - (i - 1))
					b.a0.WorldPosition = line.pts[i] + UP * yOff
					b.a1.WorldPosition = line.pts[i]:Lerp(line.pts[i + 1], u) + UP * yOff
				end
			elseif t >= slideAt + 0.3 then
				for _, b in line.beams do
					stopFlip(b.h)
				end
				table.clear(line.beams)
			end
		end
		if not slid and t >= slideAt then
			slid = true
			cue("Landslide", st, C)
			local dirs = 2
			for i = 1, dirs do
				-- left and right of the peak as the camera sees it (no screen-filling sheet in front of it)
				local side = if i == 1 then right else -right
				local p = floorBelow(M + side * R0 * 0.75)
				if not speciesBurst(st, "Landslide", { at = cameraFacing(p), size = 50, lifetime = 1.8, color = STONETINT }) then
					burst(st, "Impact", "RubbleSpray", { at = CFrame.new(p), size = 30, lifetime = 1.0, color = STONETINT, direction = side })
				end
			end
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(C), size = 2 * R, lifetime = 1.2, color = STONETINT })
			if full then
				burst(st, "Impact", "SmokeLinger", { at = CFrame.new(C), size = 2 * R, lifetime = 1.6, color = STONETINT })
			end
		end
		-- tumbling chunks down the flanks to the rubble ring
		for _, ch in chunks do
			if ch.h then
				local k = window(t, slideAt + ch.delay, slideAt + ch.delay + 0.7)
				if k <= 0 or (k >= 1 and t > endAt - 0.25) then
					ch.h:SetTransparency(1)
				else
					local r = ch.r0 + (ch.r1 - ch.r0) * easeOut(k, 1.6)
					local y = ch.y0 * (1 - easeIn(k, 1.8)) + 1
					local pos = M + ch.dir * r + UP * y
					ch.h:PivotTo(CFrame.new(pos) * CFrame.Angles(t * ch.spin, t * ch.spin * 0.6, 0))
					ch.h:SetTransparency(if inCasterCone(st, pos, 6) then 1 else 0)
				end
			end
		end
		-- the rubble ring (landslide deposit) rises around the foot
		if rubble then
			local rk = backOut(window(t, slideAt + 0.1, slideAt + 0.1 + slideSweep), 1.2)
			local rf = window(t, endAt - 0.4, endAt - 0.02)
			rubble:SetSize(Vector3.new(2 * R0 * 1.2, math.max(0.3, 7 * rk * (1 - rf)), 2 * R0 * 1.2))
			rubble:PivotTo(CFrame.new(M))
			rubble:SetColor(STONE_D:Lerp(LAVA, 0.3 * (1 - window(t, slideAt + 0.2, slideAt + 0.9))))
			rubble:SetTransparency(if rk <= 0.01 or rf >= 1 then 1 else 0)
		end
		return t < endAt
	end)
	magmaParts(st)
	-- Wombat: digs in (low, claws raked back, shuddering) while its cracks go white; rears and roars as the peak erupts,
	-- holds through the stand, settles as it comes apart.
	st.perform = function(t, motion)
		local dig = smooth(window(t, w0, w0 + 0.5)) * (1 - smooth(window(t, rel - 0.08, rel + 0.05)))
		local rear = smooth(window(t, rel - 0.08, con + 0.15)) * (1 - smooth(window(t, slideAt, slideAt + 0.6)))
		local shudder = math.sin(t * 52) * dig * smooth(window(t, w0 + 0.3, rel))
		rootMotion(motion, -0.5 * dig + 1.5 * rear, -6 * dig + 28 * rear, 3 * shudder, 0)
		pose(motion, "foreL", rot(-30, 0, 6), dig)
		pose(motion, "foreR", rot(-30, 0, -6), dig)
		pose(motion, "foreLowerL", rot(24, 0, 0), dig)
		pose(motion, "foreLowerR", rot(24, 0, 0), dig)
		pose(motion, "pawL", rot(-24, 0, 0), dig)
		pose(motion, "pawR", rot(-24, 0, 0), dig)
		pose(motion, "foreLowerL", rot(-30, 0, 0), rear)
		pose(motion, "foreLowerR", rot(-30, 0, 0), rear)
		pose(motion, "hindL", rot(18, 0, 8), dig)
		pose(motion, "hindR", rot(18, 0, -8), dig)
		pose(motion, "head", rot(-24, 0, 4 * shudder), dig)
		pose(motion, "foreL", rot(52, 0, 10), rear)
		pose(motion, "foreR", rot(58, 0, -10), rear)
		pose(motion, "head", rot(30, 0, 0), rear)
		pose(motion, "jaw", rot(-34, 0, 0), rear)
		pose(motion, "hindL", rot(-20, 0, 0), rear)
		pose(motion, "hindR", rot(-20, 0, 0), rear)
		pose(motion, "tail", rot(-24, 0, 0), rear)
		pose(motion, "spine", rot(0, 0, 2 * shudder), dig)
	end
end

-- ── Event handling ───────────────────────────────────────────────────────────────────────────────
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
	-- The caster's cracks show this cast's stress (the fixture-pinned charge) while it runs; a magma cast flares white.
	if st.userId and st.charge then
		local key = st.userId .. ":" .. (if st.kind == "pet" then KIT_ID else "avatar")
		castStress[key] = { value = if st.magma then STRESS_NEED else (st.charge.before or 0), untilAt = st.tailUntil, white = st.magma }
	end
	local script = Moves[st.slot]
	if script then
		local ok, err = pcall(script, st)
		if not ok then
			noteError(err)
			warn("[S21] " .. tostring(err))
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
	if kind == "CastVerb" then
		if payload.verb == "Burn" and (st or recent[payload.castId]) then
			local ok, err = pcall(drawField, payload)
			if not ok then
				noteError(err)
			end
		end
		return
	end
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
-- Re-pose cost per pet body per frame (S13's convention, read by tools/ability_gate).
S21.Stats = { poseMicros = 0, poseFrames = 0, poseMaxMicros = 0 }

local function step()
	if not enabled() then
		if next(casts) then
			for _, st in casts do
				finishState(st)
			end
		end
		return
	end
	stats.frames += 1
	local now = serverNow()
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
				local ok, err = pcall(st.perform, t, motion)
				if not ok then
					stats.errors += 1
					stats.lastError = tostring(err)
				end
			end
		end
	end
	for model, motion in petMotions do
		local p0 = os.clock()
		local ok, err = pcall(applyPose, model, motion)
		local us = (os.clock() - p0) * 1e6
		S21.Stats.poseMicros += us
		S21.Stats.poseFrames += 1
		S21.Stats.poseMaxMicros = math.max(S21.Stats.poseMaxMicros, us)
		if not ok then
			stats.errors += 1
			stats.lastError = tostring(err)
		end
	end
	-- Casts end on the cast clock: a Director.Freeze hold (gate tool) keeps them alive.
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
		local ok, err = pcall(law11Pass, st)
		if not ok then
			noteError(err)
		end
		if (not alive and st.t > st.releaseAt) or st.t > st.tailUntil + 0.5 then
			recent[id] = st
			task.delay(8, function()
				recent[id] = nil
			end)
			finishState(st)
		end
	end
	local ok, err = pcall(stepCracks, now)
	if not ok then
		noteError(err)
	end
	if next(fields) and not S21.frozen then
		ok, err = pcall(stepFields, now)
		if not ok then
			noteError(err)
		end
	end
	for key, o in castStress do
		if now > o.untilAt + 1 then
			castStress[key] = nil
		end
	end
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function S21.Start()
	if started then
		return
	end
	started = true
	S21.connections = {}
	RunService:BindToRenderStep("S21SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
		local t0 = os.clock()
		local ok, err = pcall(step)
		if next(casts) then
			local ms = (os.clock() - t0) * 1000
			stats.busyFrames = (stats.busyFrames or 0) + 1
			stats.busyMs = (stats.busyMs or 0) + ms
			stats.peakMs = math.max(stats.peakMs or 0, ms)
		end
		if not ok then
			stats.errors += 1
			stats.lastError = tostring(err)
		end
	end)
	task.spawn(function()
		local net = ReplicatedStorage:WaitForChild("EchowingNet", math.huge)
		local remote = net and net:WaitForChild("CastFX", math.huge)
		if not remote or S21.stopped then
			return
		end
		S21.connections[#S21.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
			local ok, err = pcall(onEvent, kind, payload)
			if not ok then
				stats.errors += 1
				stats.lastError = tostring(err)
			end
		end)
	end)
	-- Preload the sheets this kit plays once at start (since v236 the player warms sheets requested while the switch is
	-- off when it turns on; no species re-warm).
	if Flip and Flip.Preload then
		local list = { { "Energy", "SparkShower" }, { "Energy", "EnergyImpact" }, { "Energy", "RingPulse" }, { "Energy", "BeamStrip" },
			{ "Impact", "DustSkirt" }, { "Impact", "DustColumn" }, { "Impact", "ShockRingGround" }, { "Impact", "CraterRim" },
			{ "Impact", "BrickBurst" }, { "Impact", "RubbleSpray" }, { "Impact", "FissureLine" }, { "Impact", "SkidDust" }, { "Impact", "SmokeLinger" } }
		if Species then
			for _, effect in { "BasaltBreak", "MagmaVent", "Landslide" } do
				if Species[effect] then
					table.insert(list, { LIB, effect })
				end
			end
		end
		task.spawn(function()
			pcall(Flip.Preload, list)
		end)
	end
end

function S21.Debug()
	local live = {}
	for id, st in casts do
		local budget = nil
		if Flip and Flip.Budget then
			local ok, b = pcall(Flip.Budget, id)
			budget = ok and b or nil
		end
		local handles = 0
		for _ in st.meshes do
			handles += 1
		end
		table.insert(live, { castId = id, slot = st.slot, beat = st.beat, kind = st.kind, layers = #st.layers, quality = st.quality, flipBudget = budget,
			flips = #st.flips, meshes = handles, own = #(st.own or {}), magma = st.magma, charge = st.charge })
	end
	local fieldCount = 0
	for _ in fields do
		fieldCount += 1
	end
	local crackCount = 0
	for _ in crackSets do
		crackCount += 1
	end
	local bodies = {}
	for _, model in crackModels() do
		local rig = skinnedRig(model)
		local mapped = {}
		if rig then
			for ch, e in rig.map do
				mapped[ch] = e.bone.Name .. (if e.driven then "*" else "")
			end
		end
		table.insert(bodies, { name = model.Name, skinned = rig ~= nil, mapped = mapped })
	end
	return { stats = stats, live = live, fields = fieldCount, crackSets = crackCount, species = Species ~= nil, channels = CHANNELS, bodies = bodies }
end

-- Studio capture helper: wait for the next S21 cast of `slot` (optionally `kind` "avatar"/"pet"), then freeze the
-- Cast Director clock (which also holds these layers) at st[field] + offset. Returns the cast's clocks.
function S21.WaitFreeze(slot, field, offset, kind, timeout)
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
		S21.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality, magma = st.magma }
end

-- Studio: thaw, run the same cast on to st[field] + offset, freeze again (several stills from one cast).
function S21.FreezeAt(castId, field, offset)
	local st = casts[castId]
	if not IS_STUDIO or not st then
		return { error = "no cast" }
	end
	if Director and Director.Thaw then
		Director.Thaw()
	end
	S21.frozen = false
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	local deadline = os.clock() + 10
	while clockOf(castId) < target and os.clock() < deadline do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		S21.frozen = true
	end
	return { castId = castId, frozenAt = clockOf(castId) - st.windupAt }
end

function S21.Thaw()
	S21.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy (bindings, listeners, live casts, fields, cracks) and require a fresh clone whose
-- Source the command bar has set. The Studio bridge is re-pointed at the new copy.
function S21.Stop()
	S21.stopped = true
	RunService:UnbindFromRenderStep("S21SpeciesLayers")
	for _, c in S21.connections or {} do
		c:Disconnect()
	end
	for _, st in casts do
		finishState(st)
	end
	for id, f in fields do
		for h in f.st.meshes do
			pcall(function()
				h:Release()
			end)
		end
		for _, p in f.st.own do
			p:Destroy()
		end
		stopFlip(f.vent)
		fields[id] = nil
	end
	for model, set in crackSets do
		for _, s in set.strips do
			s.part:Destroy()
		end
		crackSets[model] = nil
	end
end

function S21.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	S21.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("S21StudioBridge")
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

-- Per-layer stage logs of the last 24 casts (seconds after windupAt), or one cast's log.
function S21.LayerLog(castId)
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
function S21.ProbeBurst(library, effect, opts)
	if not IS_STUDIO or not Flip then
		return nil
	end
	opts = opts or {}
	local at = opts.at
	if typeof(at) == "Vector3" then
		at = CFrame.new(at)
	end
	opts.at = at
	opts.castId = opts.castId or "s21probe"
	opts.quality = opts.quality or "Full"
	opts.speciesId = KIT_ID
	local ok, h = pcall(Flip.Burst, library, effect, opts)
	return { ok = ok, err = (not ok) and tostring(h) or nil, emitters = ok and h and h.emitters and #h.emitters or nil }
end

-- Studio bench: re-pose cost of one full cast pose. On the skinned rig (the live companion) it times applySkinned n
-- times; otherwise n atlas bodies are built and re-posed for `frames` frames.
local function benchMotion()
	local motion = {}
	rootMotion(motion, 1.2, 26, 4, 0.3)
	pose(motion, "head", rot(28, 10, 0), 1)
	pose(motion, "spine", rot(0, 10, 3), 1)
	for _, ch in { "foreL", "foreR", "foreLowerL", "foreLowerR" } do
		pose(motion, ch, rot(50, 0, 0), 1)
	end
	for _, ch in { "hindL", "hindR" } do
		pose(motion, ch, rot(-18, 0, 0), 1)
	end
	return motion
end

function S21.Bench(n, frames)
	if not IS_STUDIO then
		return nil
	end
	local live = player and companionModel(player.UserId)
	local rig = live and skinnedRig(live)
	if rig then
		local motion = benchMotion()
		n = n or 200
		local t0 = os.clock()
		for _ = 1, n do
			applySkinned(rig, motion)
		end
		local each = (os.clock() - t0) / n * 1e6
		return { skinned = true, microsPerPet = each, fivePets = each * 5 }
	end
	local Rig = require(ReplicatedStorage.Shared.Pets.AtlasPetRig)
	local models = {}
	for i = 1, n or 5 do
		local m = Rig.Build(KIT_ID)
		m:PivotTo(CFrame.new(40 + i * 12, 0, 300))
		m.Parent = propParent()
		models[i] = m
	end
	local total, peak = 0, 0
	for _ = 1, frames or 120 do
		local t0 = os.clock()
		for _, m in models do
			local motion = {}
			rootMotion(motion, 1.2, 26, 4, 0.3)
			pose(motion, "head", rot(28, 10, 0), 1)
			pose(motion, "jaw", rot(-30, 0, 0), 1)
			pose(motion, "spine", rot(0, 10, 3), 1)
			for _, ch in { "foreL", "foreR" } do
				pose(motion, ch, rot(50, 0, 0), 1)
			end
			for _, ch in { "hindL", "hindR" } do
				pose(motion, ch, rot(-18, 0, 0), 1)
			end
			pose(motion, "tail", rot(-20, 10, 0), 1)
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

S21.Moves = Moves
S21.Channels = CHANNELS

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("S21StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "S21StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = S21[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

S21.Start()

return S21
