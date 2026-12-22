--!nonstrict
-- L12 Melonmind species layers for the pet ability overhaul (Phase 4 batch 3, claude-ability-l12-1201).
--
-- Kit: Shared.Pets.AbilityKits.L12 (roster-2 "L12 Melonmind": mega-mind psionics, beluga, Tier 3, Standard). This
-- module draws what is specific to the species on top of the Cast Director's shared spectacle stack: the psi rings,
-- the lifted bricks, the warped-air band, the thought bubble with its drawing and the brick-built idea (cast geometry,
-- VfxMeshPool meshes and own parts), the Niagara layers (AbilityFlipbookPlayer: shared Energy/Impact bakes plus the
-- species bakes in Shared.Vfx.L12MelonmindNiagara) and the cast performance of the AtlasPetRig whale (recipe `whale`;
-- the melon is the Head group). The avatar's body belongs to the universal cast clip (AvatarCastAnimator); L12 only
-- draws its thought glow on that clip's casting hand.
--
-- Template: S50 Sevenbell (atlas re-pose at Character+2, hand and CastOrigin sockets). Plumbing (gating, CastFX
-- subscription, cast clock, pools, warning fade, layer log, Studio entry points, cleanup at End) follows S50 and the
-- batch 2 atlas worker S30; the per-part law 11 pass follows S13 (B7: a part's column is tested at no lower than the
-- floor).
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "L12". Every other cast is ignored.
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at and sweeps,
-- tailUntil) on CastDirector.Clock(castId), so hit-stop pauses these layers with the rest of the cast. Casts end on
-- the cast clock only (G19).
-- Ownership in motion: the thought glow and the beam source follow the caster's brow every frame (the pet's CastOrigin
-- on the melon; the avatar's right hand); released rings, bricks and the idea land at their server positions.
--
-- Performance channels (batch 2 rule): every pose is keyed by anatomical channel through CHANNELS, so a rebuilt rig
-- for L12 is a map edit. Hook (Mega-mind, server op `foresight`): when a cast predicts enemy attacks
-- (abilityKit.hook.foresight), a cyan thought line runs from the brow to each predicted enemy and a cyan read-ring
-- turns over its head until the predicted window ends.
--
-- Studio test entry: L12.Debug(), L12.WaitFreeze(...), L12.Bench(n, frames), L12.LayerLog() (gate tool conventions).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local L12 = {}

local KIT_ID = "L12"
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
-- The species bakes (Shared.Vfx.L12MelonmindNiagara, generated from the bake manifest) are registered as
-- AbilityLibrary.Melonmind at module start (the S12/S30 pattern); absent until the bake lands, so species bursts skip.
local SPECIES_LIB = "Melonmind"
local Species = nil
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("L12MelonmindNiagara")
	if libModule and mine then
		local ok, lib = pcall(require, libModule)
		local ok2, entries = pcall(require, mine)
		if ok and ok2 and type(lib) == "table" and type(entries) == "table" and next(entries) ~= nil then
			lib[SPECIES_LIB] = lib[SPECIES_LIB] or entries
			Species = entries
		end
	end
end

-- ── Palette (kit) ────────────────────────────────────────────────────────────────────────────────
local CREAM = Color3.fromRGB(255, 244, 232) -- cream-white thought core and drawing lines
local ROSE = Color3.fromRGB(238, 92, 148) -- rose brain-pink
local ROSE_LIGHT = Color3.fromRGB(255, 160, 196)
local ROSE_DEEP = Color3.fromRGB(176, 48, 104)
local PLUM = Color3.fromRGB(56, 18, 52) -- deep plum (palette dark: haze, backing, outlines)
local PLUM_MID = Color3.fromRGB(104, 40, 92)
local CYAN = Color3.fromRGB(64, 226, 240) -- psi cyan, a thin accent only
local IDEA = Color3.fromRGB(255, 214, 120) -- Tier 3 third accent: the pen tip and the idea spark
local TINT = { emissive = ROSE, core = CREAM, dark = PLUM }
local TINT_CYAN = { emissive = CYAN, core = CREAM, dark = PLUM }
local TINT_PLUM = { emissive = PLUM_MID, core = CREAM, dark = PLUM }

-- ── Performance channels → atlas whale groups (a rebuilt rig is a map edit) ──────────────────────
local CHANNELS = {
	spine = "Body",
	head = "Head", -- the melon
	jaw = "FaceJaw",
	finL = "FinL",
	finR = "FinR",
	tail = "Tail",
}
L12.CHANNELS = CHANNELS
local GROUP_CHANNEL = {}
for channel, group in CHANNELS do
	GROUP_CHANNEL[group] = channel
end

local casts = {} -- castId -> state
local reads = {} -- foresight read rings still turning after their cast ended
local stats = { accepted = 0, ignored = 0, frames = 0, errors = 0, lastError = nil, meshDenied = 0, recent = {},
	law11Faded = 0, poseMicros = 0, poseFrames = 0, poseMaxMicros = 0, foresight = 0 }
local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end
local started = false

-- ── Audio envelope hooks (no sounds yet; L12/deliver/audio-cues.md lists the cues) ──────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function L12.SetAudioHook(fn)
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

local function window(t, a, b)
	return clamp01((t - a) / math.max(1e-3, b - a))
end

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

local function qualityOf(st)
	if Director and Director.Quality then
		local ok, q = pcall(Director.Quality, st.castId)
		if ok and (q == "Full" or q == "Reduced") then
			st.quality = q
			return q
		end
	end
	if player and player:GetAttribute("ReducedEffects") == true then
		st.quality = "Reduced"
		return "Reduced"
	end
	return st.quality or "Full"
end

local function cameraFacing(position)
	local camera = Workspace.CurrentCamera
	if not camera then
		return CFrame.new(position)
	end
	return CFrame.lookAt(position, camera.CFrame.Position)
end

-- Opacity for a part near the follow camera: shown beyond `far` studs (flat distance), gone inside `near`, so nothing
-- opaque walls off the camera-to-caster line (law 8).
local function cameraClear(position, near, far)
	local camera = Workspace.CurrentCamera
	if not camera then
		return 1
	end
	local d = flat(camera.CFrame.Position - position).Magnitude
	return clamp01((d - (near or 10)) / math.max(1, (far or 24) - (near or 10)))
end

-- A point is in the near arc of a ring around `center` when it lies between the centre and the camera, within
-- `degrees` of the camera bearing (no camera inside a band: the near arc is culled, S17 lesson).
local function inNearArc(center, point, degrees)
	local camera = Workspace.CurrentCamera
	if not camera then
		return false
	end
	local toCam = flat(camera.CFrame.Position - center)
	local toPt = flat(point - center)
	if toCam.Magnitude < 1e-3 or toPt.Magnitude < 1e-3 then
		return false
	end
	return toCam.Unit:Dot(toPt.Unit) > math.cos(rad(degrees or 40))
end

-- ── Per-layer stage log (acceptance step 3) ─────────────────────────────────────────────────────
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
	local rel = math.floor((st.t - st.windupAt) * 1000 + 0.5) / 1000
	local row = log.layers[name]
	if not row then
		log.layers[name] = { first = rel, peak = rel, last = rel, peakAmount = amount }
	else
		row.last = rel
		if amount > row.peakAmount then
			row.peakAmount, row.peak = amount, rel
		end
	end
end

-- ── Law 11 (warnings win) ───────────────────────────────────────────────────────────────────────
local function warningOpacity(position, anyHeight)
	if Ground and Ground.WarningFactor then
		local ok, k = pcall(Ground.WarningFactor, position, anyHeight)
		if ok and type(k) == "number" then
			return k
		end
	end
	return 1
end

-- Per-part pass (S13, S30): each pooled mesh or own part whose bottom lies below floor + 4 and whose plan footprint
-- touches a live warning keeps at most the warning opacity. The element sets its unfaded value each frame; a part its
-- element left alone gets that value back first. The column is tested over the cast floor (B7).
local LAW11_LOW = 4

local function bottomOf(part)
	local cf, s = part.CFrame, part.Size
	local hy = math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z
	return math.min(part.Position.Y - hy * 0.5, part.Position.Y - s.Y * 0.5)
end

local function law11Factor(p, floorY)
	local y = floorY or p.Y
	return math.min(warningOpacity(Vector3.new(p.X, y + 0.5, p.Z), true), warningOpacity(Vector3.new(p.X, y + 3, p.Z), true))
end

local function partFactor(part, floorY)
	if bottomOf(part) >= floorY + LAW11_LOW then
		return 1
	end
	local cf, sz = part.CFrame, part.Size * 0.5
	local f = law11Factor(part.Position, floorY)
	if f >= 1 then
		for _, c in { Vector3.new(sz.X, 0, sz.Z), Vector3.new(-sz.X, 0, sz.Z), Vector3.new(sz.X, 0, -sz.Z), Vector3.new(-sz.X, 0, -sz.Z) } do
			f = math.min(f, law11Factor(cf * c, floorY))
			if f < 1 then
				break
			end
		end
	end
	return f
end

local function law11Handle(h, floorY)
	if not h or h.released or not h.Part then
		return
	end
	local f = partFactor(h.Part, floorY)
	if h.law11Applied ~= nil and h.transparency == h.law11Applied then
		h.transparency = h.law11Base or h.transparency
	end
	if f < 1 and h.transparency < 1 then
		local base = h.transparency
		local faded = 1 - (1 - base) * f
		h:SetTransparency(faded)
		h.law11Base, h.law11Applied = base, faded
		stats.law11Faded += 1
	elseif h.law11Applied ~= nil then
		h:SetTransparency(h.law11Base or h.transparency)
		h.law11Base, h.law11Applied = nil, nil
	end
end

local law11Own = setmetatable({}, { __mode = "k" }) -- own part -> { base, applied }
local function law11Part(part, floorY)
	local rec = law11Own[part]
	if rec and part.Transparency == rec.applied then
		part.Transparency = rec.base
	end
	local f = if part.Transparency < 1 then partFactor(part, floorY) else 1
	if f < 1 then
		local base = part.Transparency
		local faded = 1 - (1 - base) * f
		part.Transparency = faded
		law11Own[part] = { base = base, applied = faded }
		stats.law11Faded += 1
	elseif rec then
		law11Own[part] = nil
	end
end

-- ── Pooled hero meshes ───────────────────────────────────────────────────────────────────────────
local function mesh(st, name, opts)
	if not Pool then
		return nil
	end
	opts = opts or {}
	opts.castId = st.castId
	opts.quality = st.quality
	opts.lifetime = opts.lifetime or 120 -- leak guard only; casts end on the cast clock
	opts.cframe = opts.cframe or CFrame.new(0, -4096, 0)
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

local function show(h, cframe, size, transparency)
	if not h then
		return
	end
	if size then
		h:SetSize(size)
	end
	h:PivotTo(cframe)
	h:SetTransparency(transparency or 0)
end

-- ── Niagara flipbooks ────────────────────────────────────────────────────────────────────────────
local function burst(st, library, effect, opts)
	if not Flip then
		return nil
	end
	if library == SPECIES_LIB and not Species then
		return nil
	end
	opts.castId = st.castId
	opts.quality = st.quality
	opts.speciesId = KIT_ID
	opts.color = opts.color or TINT
	if opts.loopFor and not opts.lifetime then
		opts.lifetime = opts.loopFor
	end
	local ok, h = pcall(Flip.Burst, library, effect, opts)
	if not ok then
		stats.errors += 1
		stats.lastError = tostring(h)
		return nil
	end
	if h and opts.loopFor then
		table.insert(st.flips, h)
	end
	return h
end

-- A species burst when the bake is in, else the shared stand-in (so a missing sheet never leaves a layer empty).
local function psiBurst(st, at, size, color, lifetime)
	if Species and Species.PsiBurst then
		return burst(st, SPECIES_LIB, "PsiBurst", { at = at, size = size, lifetime = lifetime or 0.5, color = color })
	end
	return burst(st, "Energy", "RingPulse", { at = at, size = size, lifetime = lifetime or 0.5, color = color })
end

local beamHolder
local function attachment(st, position)
	if not beamHolder or not beamHolder.Parent then
		beamHolder = Instance.new("Part")
		beamHolder.Name = "L12BeamAnchors"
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

local function stopFlip(h)
	if h and Flip then
		pcall(Flip.Stop, h)
	end
end

-- ── Own parts: the thought-bubble backing, the drawing lines and the brick-built idea ───────────
local propFolder
local function propParent()
	if not propFolder or not propFolder.Parent then
		propFolder = Instance.new("Folder")
		propFolder.Name = "L12Props"
		propFolder.Parent = Workspace
	end
	return propFolder
end

-- Soft-hero retrofit (G07, 10 Dec): the Q drawing, bubble backing and pen as pooled MeshKit meshes (G06 kit
-- stand-ins); the idea stays studded brick, its stud surfaces now the F4 StudTile texture, its glow panes GlassPanes.
local KIT_PARK = CFrame.new(0, -4096, 0)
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
	elseif name == "RimDisc" then
		f, d = CFrame.fromMatrix(cf.Position, cf.YVector, cf.XVector), Vector3.new(size.Y, size.X, size.Z)
	elseif name == "Shard" then
		f, d = kitLong(cf, size)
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
	local base = { _shape = spec.shape or Enum.PartType.Block, _cf = KIT_PARK, _size = spec.size, _color = spec.color, _t = 1,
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
		castId = poolId, quality = "Full", lifetime = math.huge, cframe = KIT_PARK, transparency = 1, color = spec.color,
		material = if brick then Enum.Material.SmoothPlastic else Enum.Material.Neon,
		outline = if (brick or spec.hull) and outline then true else false, outlineColor = outline,
	})
	if not ok or not h then
		return nil
	end
	if material ~= h.Part.Material then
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

KitPart.Destroy = KitPart.Release

-- Moves a mixed list of Parts and stand-ins: Parts in one BulkMoveTo, stand-ins through their CFrame setter.
local function bulkMove(parts, frames)
	local real, realFrames = {}, {}
	for i, p in parts do
		if typeof(p) == "Instance" then
			table.insert(real, p)
			table.insert(realFrames, frames[i])
		else
			p.CFrame = frames[i]
		end
	end
	if #real > 0 then
		Workspace:BulkMoveTo(real, realFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- An F4 tiling texture on every face of a plain part (StudTile 1-stud pitch, RivetedSteel plating), tinted with the
-- part's colour and following its fade.
local G07_TEX = { StudTile = { "rbxassetid://87617840836162", 4 }, RivetedSteel = { "rbxassetid://126628384904380", 8 } }
local function g07Texture(p, name, faces)
	local spec = G07_TEX[name]
	if not spec then
		return
	end
	for _, face in faces or Enum.NormalId:GetEnumItems() do
		local tx = Instance.new("Texture")
		tx.Name = "G07Tex"
		tx.Texture = spec[1]
		tx.Face = face
		tx.StudsPerTileU, tx.StudsPerTileV = spec[2], spec[2]
		tx.Color3 = p.Color
		tx.Parent = p
	end
	local function sync()
		local want = 1 - (1 - p.Transparency) ^ 2
		for _, tx in p:GetChildren() do
			if tx:IsA("Texture") then
				tx.Transparency = want
				tx.Color3 = p.Color
			end
		end
	end
	p:GetPropertyChangedSignal("Transparency"):Connect(sync)
	p:GetPropertyChangedSignal("Color"):Connect(sync)
	sync()
end


local function ownPart(st, name, opts)
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = opts.shape or Enum.PartType.Block
	p.Color = opts.color or CREAM
	p.Material = opts.material or Enum.Material.SmoothPlastic
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Size = opts.size or Vector3.one
	p.Transparency = 1
	p.CFrame = CFrame.new(0, -4096, 0)
	p.Parent = propParent()
	st.own = st.own or {}
	table.insert(st.own, p)
	return p
end

-- An own part drawn as a kit mesh on the cast's pool; a Part when the pool refuses.
local function ownKit(st, name, opts, kit)
	local kp = kitPart({ name = name, shape = opts.shape or Enum.PartType.Block, size = opts.size or Vector3.one, color = opts.color or CREAM,
		material = opts.material or Enum.Material.SmoothPlastic, kit = kit }, tostring(st.castId) .. "#kit")
	if not kp then
		return ownPart(st, name, opts)
	end
	st.own = st.own or {}
	table.insert(st.own, kp)
	return kp
end

local Prop = {}
Prop.__index = Prop

-- specs: { { name, cf (local, studs), size, color, material?, glow? } }. Local frame: the impact end at the origin,
-- the object along +Y (50 studs at k = 1).
function Prop.new(st, specs, name)
	local self = setmetatable({ parts = {}, specs = specs, scale = 1, frame = CFrame.new(0, -4096, 0), alpha = 1, law11 = 0 }, Prop)
	local model = Instance.new("Model")
	model.Name = name
	kitSerial += 1
	self.poolId = "L12kit:" .. kitSerial
	for _, spec in specs do
		local kp = if spec.glow then kitPart({ name = spec.name, size = spec.size, color = spec.color, material = Enum.Material.Neon, kit = "GlassPane" }, self.poolId) else nil
		if kp then
			table.insert(self.parts, kp)
			continue
		end
		local p = Instance.new("Part")
		p.Name = spec.name
		p.Shape = Enum.PartType.Block
		p.Color = spec.color
		p.Material = spec.material or (if spec.glow then Enum.Material.Neon else Enum.Material.SmoothPlastic)
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.TopSurface = Enum.SurfaceType.Smooth -- studs: the StudTile texture (G07)
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Size = spec.size
		p.Transparency = 1
		p.Parent = model
		if not spec.glow then
			g07Texture(p, "StudTile", { Enum.NormalId.Top })
		end
		table.insert(self.parts, p)
	end
	model.Parent = propParent()
	self.model = model
	st.props = st.props or {}
	table.insert(st.props, self)
	return self
end

function Prop:Pose(frame, k)
	self.frame, self.scale = frame, k
	local frames = table.create(#self.parts)
	for i, spec in self.specs do
		local p = self.parts[i]
		local size = spec.size * k
		if (p.Size - size).Magnitude > 0.01 then
			p.Size = size
		end
		frames[i] = frame * CFrame.new(spec.cf.Position * k) * spec.cf.Rotation
	end
	bulkMove(self.parts, frames)
end

function Prop:SetAlpha(a)
	self.alpha = clamp01(a)
	local value = math.max(self.alpha, self.law11 or 0)
	for _, p in self.parts do
		p.Transparency = value
	end
end

-- No camera inside the idea: a part the camera is in or right beside is hidden (gate run 1 found the frame filled).
function Prop:CameraCull()
	local camera = Workspace.CurrentCamera
	if not camera or self.alpha >= 1 then
		return
	end
	local cam = camera.CFrame.Position
	for _, p in self.parts do
		local local0 = p.CFrame:PointToObjectSpace(cam)
		local half = p.Size * 0.5 + Vector3.one * 3
		if math.abs(local0.X) < half.X and math.abs(local0.Y) < half.Y and math.abs(local0.Z) < half.Z then
			p.Transparency = 1
		end
	end
end

function Prop:SetLaw11(alpha)
	alpha = clamp01(alpha)
	if math.abs(alpha - (self.law11 or 0)) < 0.02 then
		return
	end
	self.law11 = alpha
	self:SetAlpha(self.alpha)
end

function Prop:Opacity(floorY)
	local o = 1
	for _, p in self.parts do
		local pos = p.Position
		if floorY then
			pos = Vector3.new(pos.X, math.clamp(pos.Y, floorY, floorY + 36), pos.Z)
		end
		o = math.min(o, warningOpacity(pos, true))
		if o < 1 then
			break
		end
	end
	return o
end

function Prop:Destroy()
	for _, p in self.parts do
		if typeof(p) ~= "Instance" then
			p:Release()
		end
	end
	if self.model then
		self.model:Destroy()
		self.model = nil
	end
end

-- The three ideas, studded palette brick, 50 studs from the impact end (y = 0) to the far end.
local function block(name, x, y, z, sx, sy, sz, color, glow)
	return { name = name, cf = CFrame.new(x, y, z), size = Vector3.new(sx, sy, sz), color = color, glow = glow }
end

local PALE = Color3.fromRGB(252, 226, 234)
local IDEAS = {
	{
		name = "Rocket",
		parts = {
			block("NoseTip", 0, 1.5, 0, 2.4, 3, 2.4, CREAM),
			block("Nose", 0, 5, 0, 5.4, 4, 5.4, ROSE),
			block("NoseBase", 0, 9.5, 0, 8.4, 5, 8.4, ROSE_DEEP),
			block("Body", 0, 27, 0, 11, 30, 11, ROSE),
			block("BandLow", 0, 16, 0, 11.8, 2, 11.8, PLUM_MID),
			block("BandHigh", 0, 36, 0, 11.8, 2, 11.8, PLUM_MID),
			block("WindowA", 0, 23, -5.6, 5, 5, 0.6, CYAN, true),
			block("WindowB", 0, 23, 5.6, 5, 5, 0.6, CYAN, true),
			block("Skirt", 0, 44, 0, 13, 4, 13, PLUM_MID),
			block("FinL", -8, 44, 0, 4, 12, 2, ROSE_DEEP),
			block("FinR", 8, 44, 0, 4, 12, 2, ROSE_DEEP),
			block("FinF", 0, 44, -8, 2, 12, 4, ROSE_DEEP),
			block("FinB", 0, 44, 8, 2, 12, 4, ROSE_DEEP),
			block("Nozzle", 0, 48, 0, 8, 4, 8, PLUM),
		},
	},
	{
		name = "Hammer",
		parts = {
			block("Head", 0, 7, 0, 28, 14, 14, ROSE),
			block("FaceL", -14.4, 7, 0, 1, 14.6, 14.6, CREAM),
			block("FaceR", 14.4, 7, 0, 1, 14.6, 14.6, CREAM),
			block("HeadBand", 0, 7, 0, 6, 15, 15, PLUM_MID),
			block("Handle", 0, 31, 0, 5, 34, 5, PLUM_MID),
			block("GripA", 0, 40, 0, 5.8, 2, 5.8, ROSE_DEEP),
			block("GripB", 0, 44, 0, 5.8, 2, 5.8, ROSE_DEEP),
			block("Pommel", 0, 49, 0, 7, 2, 7, CREAM),
		},
	},
	{
		name = "Whale",
		parts = {
			block("Snout", 0, 2, 0, 10, 4, 10, ROSE_LIGHT),
			block("Melon", 0, 9, 0, 16, 10, 14, ROSE_LIGHT),
			block("EyeL", -8.3, 11, -3, 0.8, 2.4, 2.4, CREAM, true),
			block("EyeR", 8.3, 11, -3, 0.8, 2.4, 2.4, CREAM, true),
			block("Body", 0, 26, 0, 18, 24, 15, ROSE),
			block("Belly", 0, 26, -7.8, 12, 20, 0.8, PALE),
			block("FinL", -11, 20, 0, 6, 8, 3, ROSE_DEEP),
			block("FinR", 11, 20, 0, 6, 8, 3, ROSE_DEEP),
			block("Stock", 0, 42, 0, 9, 8, 8, ROSE_DEEP),
			block("Flukes", 0, 48, 0, 26, 4, 7, PLUM_MID),
		},
	},
}
L12.IDEAS = IDEAS

-- The drawing: every block's outline in the X-Y plane, as line segments (bottom edges first, so it draws upward).
local function drawingOf(idea)
	local segments = {}
	for _, spec in idea.parts do
		local c, s = spec.cf.Position, spec.size
		if s.X >= 2 and s.Y >= 2 and math.abs(c.Z) < 1 then
			local x0, x1, y0, y1 = c.X - s.X / 2, c.X + s.X / 2, c.Y - s.Y / 2, c.Y + s.Y / 2
			table.insert(segments, { Vector2.new(x0, y0), Vector2.new(x1, y0) })
			table.insert(segments, { Vector2.new(x1, y0), Vector2.new(x1, y1) })
			table.insert(segments, { Vector2.new(x0, y1), Vector2.new(x1, y1) })
			table.insert(segments, { Vector2.new(x0, y0), Vector2.new(x0, y1) })
		end
	end
	table.sort(segments, function(a, b)
		return math.min(a[1].Y, a[2].Y) < math.min(b[1].Y, b[2].Y)
	end)
	return segments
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

local function petModel(st)
	local model = st.model
	if not model or not model.Parent then
		model = companionModel(st.userId)
		st.model = model
	end
	return model
end

local function casterRoot(st)
	if st.kind == "pet" then
		local model = petModel(st)
		return model and model.Parent and model:GetPivot()
	end
	local _, _, root = avatarParts(st.userId)
	return root and root.CFrame
end

-- The brow: the pet's CastOrigin on the melon, or the avatar's casting hand (PetController's Hand socket point).
local function browPoint(st)
	if st.kind == "pet" then
		local socket = findAttachment(petModel(st), "CastOrigin")
		if socket then
			return socket.WorldPosition
		end
	else
		local _, hand = avatarParts(st.userId)
		if hand then
			return (hand.CFrame * CFrame.new(0, -hand.Size.Y * 0.40, 0)).Position
		end
	end
	local root = casterRoot(st)
	return if root then root.Position + UP * 1.5 else (st.origin or Vector3.zero) + UP * 2
end

local function floorBelow(position)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = { propParent() }
	for _, name in { "EchowingCompanions", "VfxMeshPool", "AbilityFlipbookFx", "AbilityReactionLocal", "L12BeamAnchors", "CastDirectorFx", "EnemyActors" } do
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

-- ── Cast performance: the AtlasPetRig whale (S50's re-pose at Character + 2) ─────────────────────
-- PetController poses the anchored BlockArt with BulkMoveTo at RenderPriority.Character + 1. This step runs after it
-- and adds the species performance: every articulation group turns about its own pivot, children follow, and a root
-- motion lifts or rears the whole body. Model axes: -Z forward, +X right. Positive pitch raises the front of a group
-- (nose up); positive yaw turns it left; a fin rises with negative roll (L) / positive roll (R).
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

-- motion = { root = CFrame (model space, about rootPivot), rootPivot = Vector3, lift = number, [channel] = CFrame }
local function applyPose(model, motion)
	local rig = rigOf(model)
	if not rig then
		return
	end
	local modelFrame = model.PrimaryPart.CFrame
	local rootDelta = CFrame.identity
	local root = motion.root or CFrame.identity
	if motion.lift and motion.lift ~= 0 then
		root = CFrame.new(0, motion.lift, 0) * root
	end
	if root ~= CFrame.identity then
		local p = CFrame.new(motion.rootPivot or Vector3.zero)
		rootDelta = modelFrame * p * root * p:Inverse() * modelFrame:Inverse()
	end
	local deltas = {}
	local frames = rig.frames
	local n = 0
	for _, g in rig.groups do
		local parentDelta = if g.parent then deltas[g.parent] else rootDelta
		local channel = GROUP_CHANNEL[g.name]
		local m = channel and motion[channel]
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

-- ── Skinned plan rig (rebuilt L12: Bones on one MeshPart, no Articulation) ─────────────────────────
-- Same path as AbilitySpecies/L07 (S13 / L06 bone path): the motion table the performances write (keyed by anatomical
-- channel) drives the rig's Bones in the model-pivot basis. A do-block keeps the module's top-level locals low.
do
local ROOT_BONES = { "Root", "Body" }
local BONE_MAP = {
	spine = { { "Body", 1 } },
	head = { { "Head", 1 } },
	finL = { { "PectoralL", 1 } },
	finR = { { "PectoralR", 1 } },
	tail = { { "TailBase", 0.4 }, { "TailStock", 0.6 }, { "Fluke", 0.9 } },
}
local BONE_GAIN = 1.0
local BodyPlanPose = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Pets"):WaitForChild("BodyPlanPose"))
local boneRigs = setmetatable({}, { __mode = "k" })

local function restWorld(bone)
	local parent = bone.Parent
	if parent and parent:IsA("Bone") then
		return restWorld(parent) * bone.CFrame
	end
	return (if parent and parent:IsA("BasePart") then parent.CFrame else CFrame.identity) * bone.CFrame
end

local function boneRigOf(model)
	local cached = boneRigs[model]
	if cached ~= nil then
		return cached or nil
	end
	if model:FindFirstChild("Articulation") or not model:FindFirstChildWhichIsA("Bone", true) then
		boneRigs[model] = false
		return nil
	end
	local bones = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Bone") then
			bones[d.Name] = d
		end
	end
	local pivotInv = model:GetPivot():Inverse()
	local species = model:GetAttribute("SpeciesId") or "L12"
	local profile = if BodyPlanPose.Has(species) then BodyPlanPose.Get(species) else nil
	local driven = {}
	for _, name in (profile and profile.drives) or {} do
		driven[name] = true
	end
	local probe = bones.FrontL or bones.HindL
	local swap = probe ~= nil and (pivotInv * restWorld(probe)).Position.X > 0
	local function named(name)
		local last = name:sub(-1)
		if swap and (last == "L" or last == "R") then
			return name:sub(1, -2) .. (if last == "L" then "R" else "L")
		end
		return name
	end
	local rig = { map = {}, touched = {}, written = {}, base = {}, swap = swap, bones = bones }
	for channel, targets in BONE_MAP do
		local entries = {}
		for _, target in targets do
			local bone = bones[named(target[1])]
			if bone then
				local basis = (pivotInv * restWorld(bone)).Rotation
				table.insert(entries, { bone = bone, weight = target[2], basis = basis, inv = basis:Inverse(), driven = driven[bone.Name] == true })
			end
		end
		rig.map[channel] = entries
	end
	for _, name in ROOT_BONES do
		local bone = bones[name]
		if bone then
			rig.root = { bone = bone, rest = pivotInv * restWorld(bone), driven = driven[name] == true }
			break
		end
	end
	-- The atlas body turned its root about PrimaryPart (the body centre); the rig's pivot is at the feet, so a root
	-- motion without rootPivot turns about the same body centre here (the E cartwheel, the M1 spin, the F screw).
	rig.rootPivot = if model.PrimaryPart then (pivotInv * model.PrimaryPart.CFrame).Position else Vector3.zero
	boneRigs[model] = rig
	L12.BoneRig = rig -- Studio check: L12.BoneRig.map / .swap
	return rig
end

-- PetController (Character + 1) rewrites driven bones every frame; if it skipped one (culled, frozen), its Transform
-- still equals what this wrote last frame, so the delta composes onto last frame's base instead of accumulating.
-- b56 lead (10 Dec, from L04 p2): Bone.Transform reads back in single precision, so "still holds what this wrote last
-- frame" is a tolerance test, never == (an exact test let a skipped driven bone compound its delta every frame).
local function sameFrame(a, b)
	if (a.Position - b.Position).Magnitude > 1e-3 then
		return false
	end
	local _, angle = a:ToObjectSpace(b):ToAxisAngle()
	return math.abs(angle) < 1e-3
end
local atlasApplyPose = applyPose
local function applyBonePose(model, motion)
	local rig = boneRigOf(model)
	if not rig then
		return atlasApplyPose(model, motion)
	end
	local acc, isDriven = {}, {}
	local function add(bone, driven, l)
		acc[bone] = if acc[bone] then acc[bone] * l else l
		isDriven[bone] = driven
	end
	if motion.root and rig.root then
		local p = CFrame.new(rig.rootPivot + (motion.rootPivot or Vector3.zero))
		local rest = rig.root.rest
		add(rig.root.bone, rig.root.driven, rest:Inverse() * (p * motion.root * p:Inverse()) * rest)
	end
	for channel, cf in motion do
		local entries = rig.map[channel]
		if entries and typeof(cf) == "CFrame" then
			local axis, angle = cf:ToAxisAngle()
			for _, e in entries do
				local delta = if angle == 0 then CFrame.identity else CFrame.fromAxisAngle(axis, angle * e.weight * BONE_GAIN)
				add(e.bone, e.driven, e.inv * delta * e.basis)
			end
		end
	end
	for bone, l in acc do
		if isDriven[bone] then
			local cur = bone.Transform
			if rig.written[bone] and sameFrame(cur, rig.written[bone]) then
				cur = rig.base[bone]
			end
			rig.base[bone] = cur
			local out = cur * l
			bone.Transform = out
			rig.written[bone] = out
		else
			bone.Transform = l
		end
		rig.touched[bone] = isDriven[bone]
	end
	for bone, driven in rig.touched do
		if not acc[bone] then
			if driven then
				if rig.written[bone] and sameFrame(bone.Transform, rig.written[bone]) then
					bone.Transform = rig.base[bone]
				end
			else
				bone.Transform = CFrame.identity
			end
			rig.touched[bone], rig.written[bone], rig.base[bone] = nil, nil, nil
		end
	end
end
-- b56 lead (10 Dec, phase 3): root travel carries what PetController hangs on the pet. PetController (Character + 1)
-- places the name plate and pen sign (BillboardGuis on the model, adorned to PrimaryPart) and the HoverShadow (a part in
-- the companions folder under the model pivot) every frame; the bones move only the skin, so a long motion.root (S58's
-- Q flight, L07's E cartwheel) left them behind. This runs after the pose (Character + 2): the labels get the root's
-- world translation added to their mount offset, the shadow its ground-plane part. Offsets reset when the root returns
-- to rest, including on the release call when a cast ends.
local carried = setmetatable({}, { __mode = "k" })
local function carryAttached(model, motion)
	local root = motion.root
	local off = if root then root.Position else Vector3.zero
	local st = carried[model]
	if not st then
		if off.Magnitude < 1e-3 then
			return
		end
		st = { labels = {} }
		for _, g in model:GetChildren() do
			if g:IsA("BillboardGui") then
				st.labels[g] = g.StudsOffsetWorldSpace
			end
		end
		carried[model] = st
	end
	if off.Magnitude < 1e-3 then
		-- Back at rest: restore the exact mount offsets (not base + a sub-millistud remainder) and stop carrying.
		for g, base in st.labels do
			if g.Parent == model then
				g.StudsOffsetWorldSpace = base
			end
		end
		carried[model] = nil
		return
	end
	local pivot = model:GetPivot()
	local world = pivot:VectorToWorldSpace(off)
	for g, base in st.labels do
		if g.Parent == model then
			-- StudsOffsetWorldSpace is drawn in the Adornee's rotation, not world axes (checks-p3 offset probe).
			local a = g.Adornee
			g.StudsOffsetWorldSpace = base + (if a and a:IsA("BasePart") then a.CFrame:VectorToObjectSpace(world) else world)
		end
	end
	local sh = st.shadow
	if not (sh and sh.Parent and sh.Parent == model.Parent) then
		sh = nil
		local folder = model.Parent
		if folder then
			local p = pivot.Position
			for _, c in folder:GetChildren() do
				if c.Name == "HoverShadow" and c:IsA("BasePart") then
					local d = c.Position - p
					if math.abs(d.X) < 0.1 and math.abs(d.Z) < 0.1 then
						sh = c
						break
					end
				end
			end
		end
		st.shadow = sh
	end
	if sh then
		sh.CFrame = sh.CFrame + Vector3.new(world.X, 0, world.Z)
	end
end
local poseBonesOnly = applyBonePose
applyBonePose = function(model, motion)
	poseBonesOnly(model, motion)
	if boneRigOf(model) then
		carryAttached(model, motion)
	end
end
applyPose = function(model, motion)
	-- the atlas path lifts the body by motion.lift; fold it into the root so the bones rise too
	if boneRigOf(model) and motion.lift and motion.lift ~= 0 then
		motion.root = CFrame.new(0, motion.lift, 0) * (motion.root or CFrame.identity)
		motion.lift = nil
	end
	applyBonePose(model, motion)
end

-- Posed sockets: a Bone's WorldPosition is its rest pose, TransformedWorldCFrame is the animated one.
local keepFindAttachment = findAttachment
findAttachment = function(model, name)
	local found = model and model:FindFirstChild(name, true)
	if found and found:IsA("Bone") then
		local cf = found.TransformedWorldCFrame
		return { WorldPosition = cf.Position, WorldCFrame = cf }
	end
	return keepFindAttachment(model, name)
end

-- The steel and hidden forms on the one skinned MeshPart: a pseudo atlas rig of that part.
local skins = setmetatable({}, { __mode = "k" })
local atlasRigOf = rigOf
rigOf = function(model)
	if not boneRigOf(model) then
		return atlasRigOf(model)
	end
	local skin = skins[model]
	if not skin then
		local parts = {}
		for _, d in model:GetDescendants() do
			if d:IsA("MeshPart") and d:FindFirstChildWhichIsA("Bone") then
				table.insert(parts, d)
			end
		end
		skin = { model = model, groups = { { name = "__skin", pieces = parts } }, byName = {}, parts = parts, count = #parts }
		skins[model] = skin
	end
	return skin
end

end


-- Channel pose accumulator: pose(motion, "head", cframe, weight).
local function pose(motion, channel, cf, w)
	if w <= 0.001 then
		return
	end
	local part = CFrame.identity:Lerp(cf, math.min(w, 1.5))
	motion[channel] = if motion[channel] then motion[channel] * part else part
end

local function addLift(motion, value)
	motion.lift = math.max(motion.lift or 0, value)
end

local function rear(motion, degrees, w)
	-- The whole body rears about its tail root (the melon rises): a root pitch about a pivot behind the body centre.
	if w <= 0.001 then
		return
	end
	motion.rootPivot = Vector3.new(0, 0, 2.6)
	local part = CFrame.identity:Lerp(rot(degrees, 0, 0), math.min(w, 1.5))
	motion.root = if motion.root then motion.root * part else part
end

-- Phase weights: load over the wind-up, strike through release, recover after.
local function swingWeights(t, w0, r, ext, rec)
	local lead = math.min(0.12, (r - w0) * 0.4)
	local load = smooth(window(t, w0, r - lead))
	local strike = smooth(window(t, r - lead, r + ext))
	local recover = smooth(window(t, r + ext, r + ext + rec))
	return load * (1 - strike), strike * (1 - recover), recover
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
		origin = payload.origin,
		direction = unitFlat(payload.direction or (payload.aim and payload.origin and (payload.aim - payload.origin)) or -Vector3.zAxis),
		aim = payload.aim,
		meshes = {},
		flips = {},
		layers = {},
		quality = "Full",
		pulses = {},
		resolved = false,
	}
	if typeof(kit.footprint) == "table" and typeof(kit.footprint.direction) == "Vector3" then
		st.direction = unitFlat(kit.footprint.direction, st.direction)
	end
	if typeof(st.aim) == "Vector3" and typeof(st.origin) == "Vector3" and flat(st.aim - st.origin).Magnitude > 1 then
		st.direction = unitFlat(st.aim - st.origin, st.direction)
	end
	st.floorY = floorBelow(st.origin or Vector3.zero).Y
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
	for _, a in st.attachments or {} do
		a:Destroy()
	end
	for _, prop in st.props or {} do
		prop:Destroy()
	end
	for _, p in st.own or {} do
		p:Destroy()
	end
	casts[st.castId] = nil
end

local function onFloor(st, p)
	return Vector3.new(p.X, st.floorY or p.Y, p.Z)
end

local function footOrigin(st)
	local fp = st.footprint or {}
	if typeof(fp.origin) == "Vector3" then
		return fp.origin
	end
	if fp.parts and fp.parts[1] and typeof(fp.parts[1].origin) == "Vector3" then
		return fp.parts[1].origin
	end
	return st.origin or Vector3.zero
end

local function partAt(st, i, fallback)
	local p = st.parts[i]
	return if p and type(p.at) == "number" then p.at else fallback
end

-- ── Shared visual pieces ─────────────────────────────────────────────────────────────────────────
-- A flat ring on the floor that expands from r0 to r1 between t0 and t1 and fades.
local function groundRing(st, center, r0, r1, t0, t1, color, thick)
	local h = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = color or ROSE, outline = true, outlineColor = PLUM,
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
		h:PivotTo(CFrame.new(center + UP * 0.3))
		h:SetTransparency(math.clamp(k ^ 1.6, 0, 1))
		if k >= 1 then
			free(st, h)
			return false
		end
		return true
	end
end

-- A psi ring frame: the torus axis along `axis` (unit), tilted back `tilt` degrees about the horizontal across the
-- motion and yawed `yaw`, so a ring travelling away from the follow camera reads as an ellipse, never a bullseye.
local function ringFrame(position, axis, tilt, yaw)
	local f = flat(axis)
	local base = if f.Magnitude > 1e-3 then CFrame.lookAlong(position, axis) else CFrame.lookAlong(position, -Vector3.zAxis)
	return base * rot(tilt or 0, yaw or 0, 0) * CFrame.Angles(math.pi / 2, 0, 0)
end

-- One psi ring: a rose body ring with a cream core ring, plum outline. Returns a setter (frame, diameter, alpha).
local function psiRing(st, coreAlpha)
	local body = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = ROSE, outline = true, outlineColor = PLUM, size = Vector3.new(1, 0.1, 1) })
	local core = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = CREAM, outline = false, size = Vector3.new(1, 0.1, 1) })
	local ring = {}
	function ring.set(frame, d, alpha, thick)
		if alpha >= 0.99 or d < 0.05 then
			hide(body)
			hide(core)
			return
		end
		show(body, frame, Vector3.new(d, (thick or 1) * math.max(0.5, d * 0.09), d), alpha)
		show(core, frame * CFrame.new(0, 0.08, 0), Vector3.new(d * 0.93, (thick or 1) * math.max(0.25, d * 0.035), d * 0.93), math.clamp(alpha + (coreAlpha or 0), 0, 1))
	end
	function ring.free()
		free(st, body)
		free(st, core)
	end
	return ring
end

-- The thought glow on the brow (the hook made visible on every cast): a hex-faceted rose shell (secondary, part
-- translucent) round the melon or the hand, a cream thought crown turning above it, and the BrainGlow bake.
local function thoughtGlow(st, t0, t1, peak, opts)
	opts = opts or {}
	local shell = mesh(st, "SphereHex", { material = Enum.Material.Neon, color = ROSE_LIGHT, outline = false, transparency = 0.6, size = Vector3.one * 2 })
	local crown = mesh(st, "SigilRing", { material = Enum.Material.Neon, color = CREAM, outline = true, outlineColor = PLUM, size = Vector3.new(1, 0.015, 1) * 3 })
	local glowFlip = nil
	addLayer(st, function(t)
		local e = envelope(t, t0, t1, math.max(0.05, (t1 - t0) * 0.5), opts.fadeOut or 0.18)
		local brow = browPoint(st)
		st.browNow = brow
		if e <= 0 then
			hide(shell)
			hide(crown)
			return t < t1 + 0.05
		end
		local r = (if st.kind == "pet" then 2.6 else 1.4) * (0.6 + 0.4 * e) * (peak or 1)
		local pulse = 1 + 0.06 * math.sin(t * 22)
		show(shell, CFrame.new(brow) * rot(0, t * 90, 0), Vector3.one * 2 * r * pulse, math.clamp(1 - 0.42 * e, 0, 1))
		show(crown, CFrame.new(brow + UP * (r + 1.2)) * rot(0, t * 140, 0), Vector3.new(1, 0.015, 1) * r * 1.8, math.clamp(1 - e, 0, 1))
		stamp(st, "thoughtGlow", r * e)
		if not glowFlip and t < t1 - 0.1 then
			glowFlip = burst(st, if Species and Species.BrainGlow then SPECIES_LIB else "Energy", if Species and Species.BrainGlow then "BrainGlow" else "ChargeOrb",
				{ at = function()
					return cameraFacing(st.browNow or brow)
				end, size = r * 5, loopFor = math.max(0.2, t1 - t) })
		end
		return true
	end)
end

-- Foresight (the hook): a cyan thought line from the brow to each predicted enemy and a cyan read-ring turning over
-- its head until the predicted window ends (abilityKit.hook.foresight = { untilAt, enemies = { { id, at, endAt } } }).
local function enemyModel(id)
	for _, m in CollectionService:GetTagged("BatEnemy") do
		if m:GetAttribute("EnemyId") == id and m.Parent then
			return m
		end
	end
	return nil
end

local function foresightRead(st)
	local info = st.hook and st.hook.foresight
	if type(info) ~= "table" or type(info.enemies) ~= "table" or #info.enemies == 0 then
		return
	end
	stats.foresight += 1
	local untilAt = info.untilAt or (st.windupAt + 2)
	local shown = 0
	for _, e in info.enemies do
		shown += 1
		if shown > (if st.quality == "Reduced" then 4 else 10) then
			break -- visual budget only: the Guard covers the whole team regardless
		end
		local model = enemyModel(e.id)
		if model then
			local a0, a1 = attachment(st, browPoint(st)), attachment(st, model:GetPivot().Position)
			local line = beam(st, "Energy", "BeamStrip", a0, a1, { width = 0.7, color = TINT_CYAN, duration = 0.6 })
			local ring = Pool and Pool.Acquire("SigilRing", { material = Enum.Material.Neon, color = CYAN, outline = true, outlineColor = PLUM,
				size = Vector3.new(1, 0.015, 1) * 3.2, castId = "L12read:" .. st.castId, quality = st.quality, lifetime = 8, cframe = CFrame.new(0, -4096, 0) })
			table.insert(reads, { st = st, model = model, ring = ring, a0 = a0, a1 = a1, line = line, t0 = serverNow(), untilAt = untilAt, endAt = e.endAt })
		end
	end
	cue("ForesightRead", st, browPoint(st))
end

local function stepReads(now)
	for i = #reads, 1, -1 do
		local r = reads[i]
		local alive = r.model and r.model.Parent and now < r.untilAt + 0.3
		if alive then
			local top = r.model:GetPivot().Position + UP * 5.5
			local ok, size = pcall(function()
				return r.model:GetExtentsSize()
			end)
			if ok and size then
				top = r.model:GetPivot().Position + UP * (size.Y * 0.5 + 1.6)
			end
			if r.a1 and r.a1.Parent then
				r.a1.WorldPosition = top
				local st = r.st
				if st and not st.done then
					r.a0.WorldPosition = browPoint(st)
				end
			end
			if r.ring then
				local fade = clamp01((r.untilAt - now) / 0.3)
				local pop = easeOut(window(now, r.t0, r.t0 + 0.15), 2)
				r.ring:PivotTo(CFrame.new(top) * rot(0, now * 160, 0))
				r.ring:SetSize(Vector3.new(1, 0.015, 1) * 3.2 * (0.4 + 0.6 * pop))
				r.ring:SetTransparency(math.clamp(1 - fade * 0.9, 0, 1))
			end
		else
			if r.ring then
				pcall(function()
					r.ring:Release()
				end)
			end
			table.remove(reads, i)
		end
	end
end

-- ── Move scripts ─────────────────────────────────────────────────────────────────────────────────
local Moves = {}

-- One ring-dart from the brow to `target`: a rippling rose ring with a cream core spine, flying between t0 and t1.
local function ringDart(st, t0, t1, target, arc)
	local ring = psiRing(st, 0)
	local spine = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = CREAM, outline = false, size = Vector3.new(0.6, 3, 0.6) })
	local start = nil
	addLayer(st, function(t)
		if t < t0 then
			ring.set(CFrame.identity, 0, 1)
			hide(spine)
			return true
		end
		if t > t1 then
			ring.free()
			free(st, spine)
			return false
		end
		start = start or browPoint(st)
		local k = easeIn(window(t, t0, t1), 1.3)
		local p = start:Lerp(target, k) + UP * ((arc or 0) * 4 * k * (1 - k))
		local ahead = start:Lerp(target, math.min(1, k + 0.05)) + UP * ((arc or 0) * 4 * (k + 0.05) * (0.95 - k))
		local dir = (ahead - p).Magnitude > 1e-3 and (ahead - p).Unit or (target - start).Unit
		local ripple = 1 + 0.25 * math.sin(t * 60)
		ring.set(CFrame.lookAlong(p, dir) * CFrame.Angles(math.pi / 2, 0, 0), 3.2 * ripple, 0)
		if spine then
			show(spine, CFrame.lookAlong(p - dir * 3, dir) * CFrame.Angles(-math.pi / 2, 0, 0), Vector3.new(0.6, 3.4, 0.6), 0)
		end
		stamp(st, "dart", 3)
		return true
	end)
end

-- The burst of a ring-dart: an upright rose ring 10 tall standing across the motion (yawed off the camera axis), a
-- cream core ring, a plum ripple disc behind, the PsiBurst bake and a flat rose ring on the floor.
local function dartBurst(st, center, dir, t0, life, height, rings)
	height = height or 10
	local list = {}
	for i = 1, rings or 2 do
		list[i] = psiRing(st, 0.05)
	end
	local haze = mesh(st, "DiscRipple", { material = Enum.Material.SmoothPlastic, color = PLUM, outline = false, transparency = 0.4, size = Vector3.new(1, 0.03, 1) * height })
	local floorRing = groundRing(st, onFloor(st, center), height * 0.2, height * 0.75, t0, t0 + life, ROSE, 0.7)
	local fired = false
	addLayer(st, function(t)
		if t < t0 then
			for _, r in list do
				r.set(CFrame.identity, 0, 1)
			end
			hide(haze)
			floorRing(t)
			return true
		end
		local k = window(t, t0, t0 + life)
		if not fired then
			fired = true
			psiBurst(st, cameraFacing(center + UP * (height * 0.5)), height * 2.2, nil, life + 0.1)
			cue("PsiBurst", st, center)
		end
		local mid = onFloor(st, center) + UP * (height * 0.5)
		for i, r in list do
			local ki = window(t, t0 + (i - 1) * 0.05, t0 + life)
			local d = height * (0.35 + 0.65 * easeOut(ki, 2.4)) * (1 - 0.18 * (i - 1))
			r.set(ringFrame(mid, dir, 10, 38 * (if i % 2 == 0 then -1 else 1)), d, smooth(window(ki, 0.55, 1)))
		end
		if haze then
			local d = height * (0.5 + 0.6 * easeOut(k, 2))
			show(haze, ringFrame(mid + dir * 0.6, dir, 10, 38), Vector3.new(d, d * 0.03, d), math.clamp(0.4 + 0.6 * smooth(window(k, 0.4, 1)), 0, 1))
		end
		stamp(st, "burst", height * (1 - k))
		local alive = floorRing(t)
		if k >= 1 then
			for _, r in list do
				r.free()
			end
			free(st, haze)
			return alive
		end
		return true
	end)
end

-- M1 · Psi bolt. Beat 1: a fan of three ring-darts, each bursting in an upright ring 10 tall at the fan rim. Beat 2:
-- one long ring-dart down the short lane, rings threaded along it, bursting 10 tall at the far end. Beat 3
-- (finisher): the third dart lobs high and slams on the target as a stacked ring column 14 tall with a white-hot core.
function Moves.M1(st)
	local beat = st.beat or 1
	local fp = st.footprint or {}
	local origin = onFloor(st, footOrigin(st))
	local dir = st.direction
	local right = rightOf(dir)
	local t0, t1 = st.releaseAt - 0.02, st.contactAt
	thoughtGlow(st, st.windupAt, st.releaseAt + 0.12, 0.8, { fadeOut = 0.12 })
	if beat == 1 then
		local reach = (fp.radius or 20.4) * 0.86
		local half = rad((fp.angle or 120) * 0.5) * 0.7
		for i = -1, 1 do
			local a = half * i
			local d = (dir * math.cos(a) + right * math.sin(a)).Unit
			local target = origin + d * reach + UP * 5
			ringDart(st, t0, t1, target, 0)
			dartBurst(st, origin + d * reach, d, t1, 0.34, 10, 2)
		end
	elseif beat == 2 then
		local length = (fp.length or 40) * 0.92
		local target = origin + dir * length + UP * 5
		ringDart(st, t0, t1, target, 0)
		-- Rings threaded along the lane pop in sequence behind the dart (the lane's whole length reads at contact).
		for i = 1, 3 do
			local p = origin + dir * (length * i / 4)
			local ring = psiRing(st, 0)
			local tt = t1 + (i - 1) * 0.02
			addLayer(st, function(t)
				if t < tt then
					ring.set(CFrame.identity, 0, 1)
					return true
				end
				local k = window(t, tt, tt + 0.3)
				ring.set(ringFrame(p + UP * 3.4, dir, 12, 30 * (if i % 2 == 0 then -1 else 1)), 6.4 * (0.6 + 0.4 * easeOut(k, 2)), smooth(window(k, 0.5, 1)))
				if k >= 1 then
					ring.free()
					return false
				end
				return true
			end)
		end
		dartBurst(st, origin + dir * length, dir, t1, 0.34, 10, 2)
	else
		-- Finisher: the lob and the ring column.
		local center = onFloor(st, footOrigin(st))
		local radius = fp.radius or 12.8
		ringDart(st, t0, t1, center + UP * 2, 3)
		local rings = {}
		for i = 1, 4 do
			rings[i] = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = if i == 4 then CREAM else ROSE, outline = true, outlineColor = PLUM, size = Vector3.new(1, 0.1, 1) })
		end
		local core = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = CREAM, outline = false, size = Vector3.new(2, 14, 2) })
		local haze = mesh(st, "BeamCylinder", { material = Enum.Material.SmoothPlastic, color = PLUM, outline = false, transparency = 0.45, size = Vector3.new(6, 14, 6) })
		local disc = mesh(st, "ShockDisc", { material = Enum.Material.Neon, color = ROSE, outline = true, outlineColor = PLUM, size = Vector3.new(1, 0.065, 1) * 4 })
		local life = math.max(0.4, st.tailUntil - t1)
		local fired = false
		addLayer(st, function(t)
			if t < t1 then
				for _, h in rings do
					hide(h)
				end
				hide(core)
				hide(haze)
				hide(disc)
				return true
			end
			if not fired then
				fired = true
				psiBurst(st, cameraFacing(center + UP * 7), 26, nil, 0.5)
				burst(st, "Impact", "ShockRingGround", { at = CFrame.new(center), size = radius * 2, lifetime = 0.5, color = TINT })
				burst(st, "Energy", "Starburst", { at = cameraFacing(center + UP * 12), size = 16, lifetime = 0.4 })
				cue("PsiSlam", st, center)
			end
			local k = window(t, t1, t1 + life)
			local rise = easeOut(window(t, t1, t1 + 0.12), 2.4)
			local fade = smooth(window(k, 0.5, 1))
			for i, h in rings do
				local y = (1 + (i - 1) * 4.2) * rise
				local d = (2 * radius * 0.95) * (1 - (i - 1) * 0.15) * (0.7 + 0.3 * rise)
				show(h, CFrame.new(center + UP * y) * rot(0, t * 120 * (if i % 2 == 0 then -1 else 1), 0), Vector3.new(d, math.max(0.8, d * 0.06), d), fade)
			end
			local hcol = 14 * rise
			show(core, CFrame.new(center), Vector3.new(5 * (1 - 0.5 * k), hcol, 5 * (1 - 0.5 * k)), fade)
			show(haze, CFrame.new(center), Vector3.new(12, hcol * 0.95, 12), math.clamp(0.35 + 0.65 * fade, 0, 1))
			local dr = radius * (0.4 + 0.6 * easeOut(window(t, t1, t1 + 0.18), 2))
			show(disc, CFrame.new(center + UP * 0.2), Vector3.new(2 * dr, 0.6, 2 * dr), math.clamp(0.1 + fade, 0, 1))
			stamp(st, "column", hcol * (1 - fade))
			if k >= 1 then
				for _, h in rings do
					free(st, h)
				end
				free(st, core)
				free(st, haze)
				free(st, disc)
				return false
			end
			return true
		end)
	end
	-- Performance: a head nod per bolt (left, right), the finisher rears and snaps the melon down; the fins flick.
	local side = if beat == 2 then -1 else 1
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.1, 0.22)
		if beat == 3 then
			rear(motion, 14, load)
			rear(motion, -6, strike)
			pose(motion, "head", rot(18, 0, 0), load)
			pose(motion, "head", rot(-24, 0, 0), strike)
			pose(motion, "tail", rot(22, 0, 0), strike)
		else
			pose(motion, "head", rot(12, side * 14, 0), load)
			pose(motion, "head", rot(-16, -side * 10, 0), strike)
			pose(motion, "spine", rot(0, -side * 6, 0), strike)
			pose(motion, "tail", rot(0, side * 18, 0), strike)
		end
		pose(motion, if side > 0 then "finR" else "finL", rot(0, 0, side * 28), strike)
	end
end

-- E · Brain blast. The melon swells with light (the thought glow at full); a short rose stalk carries the thought up
-- to a cream lens 15 up, and from there a beam of seven concentric psi rings 24 across (22-wide lane) fires the
-- whole lane, descending to 11 up at the far end: a white-hot core cylinder in a rose body over a deep plum haze, the
-- rings tilted back 35 deg and yawed alternately so the follow camera sees ellipses climbing the frame, not a
-- bullseye. The rings stream outward through the hold, then drift and open in the tail. Flashes at both ends.
-- Stunned enemies wear turning spirals over their heads (CastVerb Stun).
function Moves.E(st)
	local fp = st.footprint or {}
	local origin = onFloor(st, footOrigin(st))
	local dir = st.direction
	local length = fp.length or 80.75
	local width = fp.width or 22.1
	local d = math.min(24, width * 1.08)
	-- Gate run 1: a beam on the camera axis stacked its rings into one bullseye. It now crosses the frame: the lens
	-- hangs 6 to the right and 15 up, the beam lands 4 left of centre and 9 up at the lane end, and the rings open from
	-- 12 to 24 across along it (inside the 22-wide lane edge at both ends), tilted back 45 deg.
	local right = rightOf(dir)
	local P0 = origin + dir * 3 + right * 6 + UP * 16.5
	local P1 = origin + dir * length - right * 4 + UP * 9
	local axis = (P1 - P0).Unit
	local span = (P1 - P0).Magnitude
	local hold = st.contactAt + 0.85
	local n = if st.quality == "Reduced" then 4 else 7
	thoughtGlow(st, st.windupAt, st.contactAt + 0.2, 1.6)
	local rings = {}
	for i = 1, n do
		rings[i] = psiRing(st, 0)
	end
	local core = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = CREAM, outline = false, size = Vector3.new(2.4, 10, 2.4) })
	local body = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = ROSE, outline = false, transparency = 0.15, size = Vector3.new(5.5, 10, 5.5) })
	local haze = mesh(st, "BeamCylinder", { material = Enum.Material.SmoothPlastic, color = PLUM, outline = false, transparency = 0.5, size = Vector3.new(15, 10, 15) })
	local stalk = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = ROSE_LIGHT, outline = false, size = Vector3.new(1.6, 4, 1.6) })
	local lens = mesh(st, "SigilRing", { material = Enum.Material.Neon, color = CREAM, outline = true, outlineColor = PLUM, size = Vector3.new(1, 0.015, 1) * 12 })
	if body then
		body:Spin(4)
	end
	local fired, ended, tunnel = false, false, nil
	addLayer(st, function(t)
		local brow = st.browNow or browPoint(st)
		-- Lens and stalk gather during the last third of the wind-up.
		local gather = smooth(window(t, st.windupAt + (st.releaseAt - st.windupAt) * 0.55, st.releaseAt))
		local fadeAll = smooth(window(t, hold, st.tailUntil))
		if gather > 0 and t < st.tailUntil then
			local lf = ringFrame(P0, axis, 25, 0)
			show(lens, lf * rot(0, t * 200, 0), Vector3.new(1, 0.015, 1) * (5 + 9 * gather), math.clamp(1 - gather + fadeAll, 0, 1))
			local toLens = P0 - brow
			if toLens.Magnitude > 0.5 then
				show(stalk, CFrame.lookAlong(brow, toLens.Unit) * CFrame.Angles(-math.pi / 2, 0, 0), Vector3.new(1.6 * gather, toLens.Magnitude, 1.6 * gather),
					math.clamp(1 - gather + smooth(window(t, st.contactAt + 0.2, hold)), 0, 1))
			end
		else
			hide(lens)
			hide(stalk)
		end
		if t < st.releaseAt then
			for _, r in rings do
				r.set(CFrame.identity, 0, 1)
			end
			hide(core)
			hide(body)
			hide(haze)
			return true
		end
		if not fired then
			fired = true
			cue("BrainBlast", st, P0)
			burst(st, "Energy", "MuzzleFlare", { at = cameraFacing(P0), size = 16, lifetime = 0.4 })
			psiBurst(st, cameraFacing(P0), 22, nil, 0.5)
			if st.quality == "Full" then
				local a0, a1 = attachment(st, P0), attachment(st, P1)
				tunnel = beam(st, "Energy", "RingTunnelStrip", a0, a1, { width = 18, duration = hold - t + 0.2, color = TINT })
			end
		end
		-- The front snaps from the lens to the lane end by the first damaging frame (law 10).
		local front = easeOut(window(t, st.releaseAt, st.contactAt), 1.5)
		local thin = 1 - 0.75 * fadeAll
		local len = span * front
		local beamFrame = CFrame.lookAlong(P0, axis) * CFrame.Angles(-math.pi / 2, 0, 0)
		show(core, beamFrame, Vector3.new(2.4 * thin, len, 2.4 * thin), fadeAll)
		show(body, beamFrame, Vector3.new(5.5 * thin, len, 5.5 * thin), math.clamp(0.15 + fadeAll, 0, 1))
		show(haze, beamFrame, Vector3.new(18 * thin, len, 18 * thin), math.clamp(0.45 + 0.55 * fadeAll, 0, 1))
		-- Rings stream outward along the beam through the hold, drift on in the tail.
		local flow = math.max(0, t - st.contactAt) * 0.32
		for i, r in rings do
			local u = ((i - 0.5) / n + flow) % 1
			if u > front then
				r.set(CFrame.identity, 0, 1)
			else
				local tailK = smooth(window(t, hold, st.tailUntil))
				local pos = P0 + axis * (span * u)
				local grow = 1 + 0.25 * tailK
				local pop = easeOut(clamp01((front - u) * 8), 2)
				r.set(ringFrame(pos, axis, 25, if i % 2 == 0 then -25 else 25), d * (0.58 + 0.42 * u) * (0.55 + 0.45 * pop) * grow, math.clamp(tailK * 1.05, 0, 1), 1.5)
			end
		end
		stamp(st, "beam", len * (1 - fadeAll))
		if t >= st.contactAt and not ended then
			ended = true
			burst(st, "Energy", "Starburst", { at = cameraFacing(P1), size = 20, lifetime = 0.45 })
			psiBurst(st, cameraFacing(P1), 28, nil, 0.5)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(onFloor(st, P1)), size = 22, lifetime = 0.5 })
		end
		if t >= st.tailUntil then
			for _, r in rings do
				r.free()
			end
			free(st, core)
			free(st, body)
			free(st, haze)
			free(st, stalk)
			free(st, lens)
			return false
		end
		return true
	end)
	-- Performance: the body rears and the melon lifts (wind-up), the head thrusts down the lane at release and holds
	-- the beam, fins swept back and braced, the tail pressing down.
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, st.releaseAt - 0.04))
		local hold2 = envelope(t, st.releaseAt - 0.04, hold, 0.06, 0.3)
		rear(motion, 16 * load * (1 - hold2) + 8 * hold2, 1)
		pose(motion, "head", rot(20, 0, 0), load * (1 - hold2))
		pose(motion, "head", rot(-14 + 3 * math.sin(t * 30), 0, 0), hold2)
		pose(motion, "jaw", rot(-18, 0, 0), hold2)
		pose(motion, "finL", rot(0, 30, -20), math.max(load, hold2))
		pose(motion, "finR", rot(0, -30, 20), math.max(load, hold2))
		pose(motion, "tail", rot(-20, 0, 0), math.max(load, hold2))
		addLift(motion, 1.2 * math.max(load, hold2))
	end
end

-- F · Mind over matter. Every loose brick on the disc tears up from the floor (palette brick: rose, deep rose, plum
-- and cream, plum outlines) and gathers into a floating mass 13-20 up over the target with a cream sigil turning
-- under it and cyan thought lines from the brow. At release the mass slams down onto the disc as one heap 14 tall
-- (the hero); the loose ring of smaller bricks scatters to the rim. The heap slumps and sinks in the tail.
function Moves.F(st)
	local fp = st.footprint or {}
	local center = onFloor(st, footOrigin(st))
	local radius = fp.radius or 22
	local reduced = st.quality == "Reduced"
	local nHeap = if reduced then 7 else 12
	local nLoose = if reduced then 4 else 7
	local names = { "BrickChunk", "Brick2x4", "BrickStudSlab" }
	local colors = { ROSE, ROSE_DEEP, PLUM_MID, CREAM, ROSE }
	local bricks = {}
	local seed = hash(#st.castId + center.X * 0.37 + center.Z * 0.11) * 1000
	local liftAt = st.windupAt + 0.04
	local massAt = st.releaseAt - 0.06
	local slamAt = st.contactAt
	local massCenter = center + UP * 14
	for i = 1, nHeap + nLoose do
		local heap = i <= nHeap
		local u = (i - 0.5) / (nHeap + nLoose)
		local ang = i * 2.39996 + seed
		local rr = math.sqrt(u) * radius * 0.92
		local from = center + Vector3.new(math.cos(ang) * rr, 0, math.sin(ang) * rr)
		local size = if heap then 4.1 + 1.4 * hash(seed + i) else 2.4 + 1.0 * hash(seed + i) -- review: cover 0.40 -> band
		-- Mass slot: heap bricks pack an ellipsoid (radius 5.5 x 4.5); loose bricks orbit outside it.
		local ha, hb = hash(seed + i * 3.1) * math.pi * 2, (hash(seed + i * 5.3) - 0.5) * math.pi
		local slot = if heap
			then Vector3.new(math.cos(ha) * math.cos(hb) * 5.5, math.sin(hb) * 4.5, math.sin(ha) * math.cos(hb) * 5.5) * math.sqrt(hash(seed + i * 7.7))
			else Vector3.new(math.cos(ang) * 9, (hash(seed + i) - 0.5) * 4, math.sin(ang) * 9)
		-- Landing: the heap keeps its slot squashed onto the floor; the loose bricks scatter toward the rim.
		local land = if heap
			then center + Vector3.new(slot.X * 1.1, 2 + (slot.Y + 4.5) * 1.15, slot.Z * 1.1)
			else center + Vector3.new(math.cos(ang), 0, math.sin(ang)) * (radius * (0.55 + 0.35 * hash(seed + i * 2.2))) + UP * size * 0.25
		local h = mesh(st, names[(i % #names) + 1], { material = Enum.Material.SmoothPlastic, color = colors[(i % #colors) + 1], outline = true,
			outlineColor = PLUM, size = Vector3.one * size })
		bricks[i] = { h = h, from = from, slot = slot, land = land, size = size, heap = heap, spin = rot(hash(seed + i) * 360, hash(seed + i * 2) * 360, 0),
			rate = (hash(seed + i * 9) - 0.5) * 220, scar = nil }
		if not reduced and i <= nHeap + nLoose then
			bricks[i].scar = groundRing(st, from, size * 0.3, size * 0.9, liftAt + u * 0.12, liftAt + u * 0.12 + 0.5, ROSE, 0.5)
		end
	end
	local sigil = mesh(st, "SigilRing", { material = Enum.Material.Neon, color = CREAM, outline = true, outlineColor = PLUM, size = Vector3.new(1, 0.015, 1) * 14 })
	thoughtGlow(st, st.windupAt, st.contactAt + 0.1, 1.2)
	local tethers = nil
	local slammed = false
	addLayer(st, function(t)
		local alive = false
		for i, b in bricks do
			local h = b.h
			if b.scar and b.scar(t) then
				alive = true
			end
			if h then
				local u = (i - 0.5) / #bricks
				local rise = easeOut(window(t, liftAt + u * 0.12, massAt), 2.2)
				local fall = easeIn(window(t, massAt + 0.04, slamAt), 2.4)
				local settle = smooth(window(t, slamAt, st.tailUntil))
				local pos, spinK
				if t < slamAt then
					local hover = massCenter + b.slot + UP * 0.4 * math.sin(t * 9 + i)
					local up = b.from:Lerp(hover, rise) + UP * (b.size * 0.2 * (1 - rise))
					pos = up:Lerp(b.land, fall)
					spinK = t
				else
					local bounce = math.abs(math.sin(math.min(1, (t - slamAt) / 0.3) * math.pi)) * (1 - window(t, slamAt, slamAt + 0.3)) * 1.2
					pos = b.land + UP * (bounce - settle * b.size * 0.8)
					spinK = slamAt
				end
				local frame = CFrame.new(pos) * b.spin * rot(0, spinK * b.rate, spinK * b.rate * 0.5)
				show(h, frame, Vector3.one * b.size, math.clamp(smooth(window(settle, 0.55, 1)), 0, 1))
				alive = true
			end
		end
		-- Sigil under the mass and the thought lines through the hold.
		local e = envelope(t, liftAt, slamAt, 0.15, 0.08)
		if e > 0 then
			show(sigil, CFrame.new(massCenter - UP * 6.5) * rot(0, t * 150, 0), Vector3.new(1, 0.015, 1) * 14 * (0.6 + 0.4 * e), 1 - e)
			if not tethers and st.quality == "Full" then
				local a0, a1 = attachment(st, browPoint(st)), attachment(st, massCenter)
				tethers = { a0 = a0 }
				beam(st, "Energy", "BeamStrip", a0, a1, { width = 1.2, color = TINT_CYAN, duration = slamAt - t + 0.05 })
				burst(st, "Energy", "EnergyMotes", { at = CFrame.new(massCenter), size = 18, loopFor = math.max(0.2, slamAt - t) })
			end
			if tethers then
				tethers.a0.WorldPosition = st.browNow or browPoint(st)
			end
		else
			hide(sigil)
		end
		if t >= slamAt and not slammed then
			slammed = true
			cue("BrickSlam", st, center)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(center), size = radius * 2, lifetime = 0.55, color = TINT })
			burst(st, "Impact", "BrickBurst", { at = CFrame.new(center + UP * 2), size = radius * 1.2, lifetime = 0.8, color = TINT })
			burst(st, "Energy", "Starburst", { at = cameraFacing(center + UP * 6), size = 16, lifetime = 0.4 })
			if st.quality == "Full" then
				burst(st, "Impact", "DustSkirt", { at = CFrame.new(center), size = radius * 1.8, lifetime = 0.8, color = TINT_PLUM })
			end
		end
		stamp(st, "bricks", if t < slamAt then 14 * smooth(window(t, liftAt, massAt)) else 14 * (1 - smooth(window(t, slamAt, st.tailUntil))))
		if t >= st.tailUntil then
			for _, b in bricks do
				free(st, b.h)
			end
			free(st, sigil)
			return false
		end
		return alive or t < st.tailUntil
	end)
	-- Performance: the whale rises and lifts both fins (lifting with a thought), the melon tips up to the mass, then
	-- nods hard at the slam.
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, st.releaseAt))
		local strike = envelope(t, st.releaseAt - 0.02, st.tailUntil, 0.08, 0.4)
		addLift(motion, 1.6 * load * (1 - 0.6 * strike))
		pose(motion, "finL", rot(0, 0, -50), load * (1 - strike))
		pose(motion, "finR", rot(0, 0, 50), load * (1 - strike))
		pose(motion, "head", rot(22, 0, 0), load * (1 - strike))
		pose(motion, "head", rot(-26, 0, 0), strike)
		rear(motion, -6, strike)
		pose(motion, "tail", rot(16, 0, 0), strike)
	end
end

-- R · Psychic scream. Silent: no sound rings. A band of warped air 17 tall (eighteen faceted rose panes with cream
-- lit edges, a ForceField shimmer pane on each, a deep plum haze floor inside) expands from the caster to r16 on the
-- server sweep. For an instant inside it the colours invert in world space: the panes flip to psi cyan with plum
-- edges and the plum floor flips to cream with cyan lines, then back. The near arc is culled so the camera never sits
-- inside the band.
function Moves.R(st)
	local center = onFloor(st, footOrigin(st))
	local fp = st.footprint or {}
	local radius = fp.radius or 16
	local sweep = (st.parts[1] and st.parts[1].sweep and st.parts[1].sweep.duration) or 0.45
	local t0 = st.contactAt
	local t1 = t0 + sweep
	local invAt = t0 + sweep * 0.7
	local reduced = st.quality == "Reduced"
	local n = if reduced then 10 else 18
	local panes, warps, crests = {}, {}, {}
	for i = 1, n do
		panes[i] = mesh(st, "GlassPane", { material = Enum.Material.Neon, color = ROSE_DEEP, outline = true, outlineColor = CREAM, size = Vector3.new(0.8, 1, 0.052) * 4 })
		crests[i] = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = CREAM, outline = false, size = Vector3.new(1, 4, 1) })
		if not reduced then
			warps[i] = mesh(st, "GlassPane", { material = Enum.Material.ForceField, color = ROSE_LIGHT, outline = false, transparency = 0.2, size = Vector3.new(0.8, 1, 0.052) * 4 })
		end
	end
	-- A plain plum floor inside the band (gate run 1: ripple bands read as a target in greyscale).
	local floorDisc = ownPart(st, "L12ScreamDisc", { shape = Enum.PartType.Cylinder, color = PLUM, material = Enum.Material.SmoothPlastic, size = Vector3.new(0.2, 4, 4) })
	local lines = mesh(st, "SigilRing", { material = Enum.Material.Neon, color = CYAN, outline = false, size = Vector3.new(1, 0.015, 1) * 4 })
	thoughtGlow(st, st.windupAt, st.contactAt + 0.15, 1.3)
	local fired, inverted = false, false
	addLayer(st, function(t)
		if t < t0 then
			for i = 1, n do
				hide(panes[i])
				hide(warps[i])
			end
			floorDisc.Transparency = 1
			hide(lines)
			return true
		end
		if not fired then
			fired = true
			cue("PsychicScream", st, center)
			if Species and Species.WarpRing then
				burst(st, SPECIES_LIB, "WarpRing", { at = CFrame.new(center + UP * 0.25), size = radius * 2.4, lifetime = 0.6, flat = true })
			else
				burst(st, "Impact", "ShockRingGround", { at = CFrame.new(center), size = radius * 2.2, lifetime = 0.6 })
			end
			psiBurst(st, cameraFacing(center + UP * 8), 20, nil, 0.5)
		end
		local k = easeOut(window(t, t0, t1), 1.8)
		local r = math.max(1.5, radius * k + 1.4 * smooth(window(t, t1, st.tailUntil)))
		local fade = smooth(window(t, t1 + 0.15, st.tailUntil))
		local inv = envelope(t, invAt, invAt + 0.16, 0.02, 0.04) > 0.5
		if inv and not inverted then
			inverted = true
			cue("Invert", st, center)
		end
		local height = 17 * (0.55 + 0.45 * easeOut(window(t, t0, t0 + sweep * 0.5), 2)) * (1 - 0.35 * fade)
		local width = 2 * math.pi * r / n * 0.62 -- review r5: panes with gaps (warped air, not a wall)
		for i = 1, n do
			local a = (i - 0.5) / n * math.pi * 2 + t * 0.6
			local radial = Vector3.new(math.cos(a), 0, math.sin(a))
			local base = center + radial * r
			-- Review (lead, r2): the side panes filled the frame (cover 0.77). Only the far arc stands, across the view.
			local culled = inNearArc(center, base, 120) or cameraClear(base, 6, 12) < 0.5
			local frame = CFrame.lookAlong(base, radial) * rot(-14, 0, 0)
			if culled then
				hide(panes[i])
				hide(warps[i])
				hide(crests[i])
			else
				local p = panes[i]
				if p then
					p:SetColor(if inv then CYAN else ROSE)
					p:SetOutlineColor(if inv then PLUM else CREAM)
					show(p, frame, Vector3.new(0.8 * width / 0.8, height, 0.052 * 6), math.clamp(0.08 + fade, 0, 1))
				end
				-- The lit leading edge: a white-hot cream crest along each pane's top (the brightest pixels sit on the band).
				local c = crests[i]
				if c then
					local top = frame * CFrame.new(-width * 0.5, height, 0)
					show(c, top * CFrame.Angles(0, 0, -math.pi / 2), Vector3.new(0.9, width, 0.9), math.clamp(0.0 + fade, 0, 1))
					c:SetColor(if inv then PLUM else CREAM)
				end
				local w = warps[i]
				if w then
					show(w, frame * CFrame.new(0, 0, -0.5), Vector3.new(width * 1.06, height * 1.08, 0.3), math.clamp(0.25 + fade, 0, 1))
				end
			end
		end
		floorDisc.Color = if inv then CREAM else PLUM
		floorDisc.Size = Vector3.new(0.2, 2 * r * 0.97, 2 * r * 0.97)
		floorDisc.CFrame = CFrame.new(center + UP * 0.12) * CFrame.Angles(0, 0, math.pi / 2)
		floorDisc.Transparency = math.clamp((if inv then 0.05 else 0.7) + fade, 0, 1)
		if lines then
			show(lines, CFrame.new(center + UP * 0.3) * rot(0, -t * 40, 0), Vector3.new(2 * r * 0.9, 0.05, 2 * r * 0.9), if inv then 0 else 1)
		end
		stamp(st, "band", height * r * (1 - fade))
		if t >= st.tailUntil then
			for i = 1, n do
				free(st, panes[i])
				free(st, warps[i])
				free(st, crests[i])
			end
			free(st, lines)
			return false
		end
		return true
	end)
	-- Performance: the tail curls up and the melon draws back (wind-up), then the whole body thrusts, the jaw opens
	-- wide and the fins splay through the scream.
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.1, 0.5)
		local hold = envelope(t, st.releaseAt, st.contactAt + sweep + 0.2, 0.05, 0.3)
		pose(motion, "tail", rot(34, 0, 0), load)
		pose(motion, "head", rot(24, 0, 0), load)
		rear(motion, 10, load)
		rear(motion, -8, math.max(strike, hold))
		pose(motion, "head", rot(-10, 0, 0), math.max(strike, hold))
		pose(motion, "jaw", rot(-32, 0, 0), math.max(strike, hold))
		pose(motion, "finL", rot(0, -20, -40), math.max(strike, hold))
		pose(motion, "finR", rot(0, 20, 40), math.max(strike, hold))
		pose(motion, "tail", rot(-14, 0, 0), hold)
	end
end

-- Q · Big idea. The melon glows until it lights the field (the thought glow at full, the BrainGlow bake, three small
-- bubbles rising toward the field). A thought bubble 40 across forms over the field as an outlined FRAME: a rose rim
-- with a cream inner line and a scalloped cloud edge, backed by a solid deep plum disc (the dark value layer), tilted
-- back 45 deg toward the camera. Inside it a cream drawing traces itself, pen tip in idea gold: the thing it imagined
-- (a rocket, a giant hammer or a whale, chosen per cast from the cast id, Studio fixture Workspace.BigIdeaFixture
-- = 1|2|3). The bubble pops (IdeaPop bake) and the idea is real: a studded brick object 50 tall grows out of the
-- drawing and tumbles forward onto the field, crashing nose-first at the target (70 ahead) with its 50-stud body
-- lying back toward the camera at 65 deg from vertical (lead ruling 1 Dec, the S13 forward-crash precedent: a top clip
-- during the fall is fine, the landing reads in frame). Phase 2 (Tier 3): 0.55 s later it shatters into palette
-- bricks across the inner disc.
function Moves.Q(st)
	local fp = st.footprint or {}
	local partsFp = fp.parts or {}
	local target = onFloor(st, (partsFp[1] and typeof(partsFp[1].origin) == "Vector3" and partsFp[1].origin) or footOrigin(st))
	local origin = onFloor(st, st.origin or target)
	local dir = st.direction
	local reduced = st.quality == "Reduced"
	local fixture = IS_STUDIO and Workspace:GetAttribute("BigIdeaFixture")
	local pick = if type(fixture) == "number" and IDEAS[fixture] then fixture else (math.floor(hash(#tostring(st.castId) + string.byte(tostring(st.castId), -1) * 0.731 + st.windupAt % 97) * #IDEAS) % #IDEAS) + 1
	local idea = IDEAS[pick]
	st.idea = idea.name
	local w0, rAt = st.windupAt, st.releaseAt
	local formA, formB = w0 + 0.3, w0 + 0.75
	local drawA, drawB = w0 + 0.65, rAt - 0.2
	local popAt = rAt - 0.1
	local contact = st.contactAt
	local shatterAt = partAt(st, 2, contact + 0.55)

	-- The bubble frame: centre 20 up over the field beyond the target, its face tilted back 45 deg toward the camera.
	-- Gate run 1: with a near target the bubble and the falling idea sat on the camera. The bubble now hangs 85 ahead
	-- over the field; the idea lands up to 36 beyond the target (inside the D-XL disc, radius 40) and at least 56 ahead,
	-- and leans back toward the camera only as far as keeps its top end 18 ahead of the caster.
	local targetDist = flat(target - origin).Magnitude
	local impactDist = math.max(targetDist, math.min(targetDist + 28, 66)) -- r9 law 10: the broadside body (+-24 across) stays inside the r40 disc
	local impact = onFloor(st, origin + dir * impactDist)
	-- Review (lead, r4): the held frame must be the topple with the bubble frame around it and a plum dark layer. The
	-- bubble now stands 12 behind the impact point and its frame (rose rim, scalloped edge, solid plum backing) stays
	-- after the pop until the idea has toppled, so the broadside idea lies across the plum disc.
	local C = impact + dir * 12 + UP * 17
	local normal = (-dir * math.cos(rad(25)) + UP * math.sin(rad(25))).Unit
	local Bf = CFrame.lookAlong(C, normal)
	local BUBBLE = 40
	-- Gate run 2: leaning 50 deg toward the camera the idea read as a clipped column. It now spears in nose-first nearly
	-- upright (LEAN_IN, the tall crash frame) and then its body slams down toward the camera to LEAN (65 deg at most),
	-- where the whole 50-stud object lies inside the frame (its top end ~19 ahead of the caster, ~21 up).
	-- Gate run 3: with the target at the caster the disc only reaches 40 ahead, and a topple toward the camera would put
	-- the body between the camera and the caster. The body therefore topples across the frame and a little toward the
	-- camera (TOPPLE_DIR), lying 70 deg from vertical: the whole 50-stud idea reads broadside inside the frame.
	local LEAN_IN = 18
	local LEAN = 70
	local side = if hash(#tostring(st.castId) + st.windupAt % 13) < 0.5 then 1 else -1
	local TOPPLE_DIR = (rightOf(dir) * side * math.cos(rad(25)) - dir * math.sin(rad(25))).Unit
	local slamAt = contact -- review r5: the idea lands broadside at the first damaging frame (the held peak)
	local rim = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = ROSE, outline = true, outlineColor = PLUM, size = Vector3.new(1, 0.1, 1) })
	local inner = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = CREAM, outline = false, size = Vector3.new(1, 0.1, 1) })
	local backing = ownKit(st, "L12BubbleDisc", { shape = Enum.PartType.Cylinder, color = PLUM, material = Enum.Material.SmoothPlastic, size = Vector3.new(0.6, 1, 1) }, "RimDisc")
	local puffs = {}
	for i = 1, 10 do
		puffs[i] = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = ROSE_LIGHT, outline = true, outlineColor = PLUM, size = Vector3.new(1, 0.1, 1) })
	end
	local trail = {}
	for i = 1, 3 do
		trail[i] = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = ROSE_LIGHT, outline = true, outlineColor = PLUM, size = Vector3.new(1, 0.1, 1) })
	end
	-- The drawing (own neon line parts) and the pen tip.
	local segments = drawingOf(idea)
	local DRAW = 30 / 50 -- the drawing shows the idea at 30 tall inside the 37-wide inner line
	local lines = {}
	for i = 1, #segments do
		lines[i] = ownKit(st, "L12DrawLine", { color = CREAM, material = Enum.Material.Neon, size = Vector3.new(0.5, 0.5, 1) }, "BeamCylinder")
	end
	local pen = ownKit(st, "L12PenTip", { shape = Enum.PartType.Ball, color = IDEA, material = Enum.Material.Neon, size = Vector3.one * 1.4 }, "SphereShell")
	local function planePoint(v2, lift)
		return (Bf * CFrame.new(v2.X * DRAW, (v2.Y - 25) * DRAW, -(lift or 0.45))).Position
	end
	local object = Prop.new(st, idea.parts, "L12Idea" .. idea.name)
	thoughtGlow(st, w0, popAt + 0.1, 1.8, { fadeOut = 0.25 })
	local guide = function(_t)
		return false -- gate run 3: the Director's Ultimate rings already mark the disc; a rose guide ring repeated R's look
	end

	local popped, crashed, shattered = false, false, false
	local debris = {}
	addLayer(st, function(t)
		local brow = st.browNow or browPoint(st)
		-- Bubble formation and pop.
		local form = easeOut(window(t, formA, formB), 2.6)
		local pop = window(t, popAt, popAt + 0.14)
		local bubbleOn = t >= formA and t < contact + 1.0
		if bubbleOn then
			local s = form * (1 + 0.12 * pop + 0.45 * smooth(window(t, contact - 0.06, contact + 0.1))) -- review r6: the frame opens round the landing idea (held peak)
			local a = smooth(window(t, contact + 0.7, contact + 1.0))
			local ringFrame0 = Bf * CFrame.Angles(math.pi / 2, 0, 0)
			show(rim, ringFrame0, Vector3.new(BUBBLE * s, 2.6 * s, BUBBLE * s), a)
			show(inner, ringFrame0 * CFrame.new(0, 0.5, 0), Vector3.new(BUBBLE * 0.93 * s, 1.1 * s, BUBBLE * 0.93 * s), a)
			backing.Size = Vector3.new(0.6, BUBBLE * 0.95 * s, BUBBLE * 0.95 * s)
			backing.CFrame = Bf * CFrame.new(0, 0, 0.4) * CFrame.Angles(0, math.pi / 2, 0)
			backing.Transparency = math.clamp(0.1 + a, 0, 1)
			for i, h in puffs do
				local ang = (i - 0.5) / #puffs * math.pi * 2
				local p = (Bf * CFrame.new(math.cos(ang) * BUBBLE * 0.5 * s, math.sin(ang) * BUBBLE * 0.5 * s, 0)).Position
				local dp = 9 * s * (0.85 + 0.3 * hash(i))
				show(h, CFrame.lookAlong(p, normal) * CFrame.Angles(math.pi / 2, 0, 0), Vector3.new(dp, 1.4 * s, dp), a)
			end
			stamp(st, "bubble", BUBBLE * s * (1 - a))
			if rim and pop > 0 and pop < 1 then
				-- The pop: the rim flashes cream as the idea breaks out of it.
				rim:SetColor(ROSE:Lerp(CREAM, 1 - pop))
			end
		else
			hide(rim)
			hide(inner)
			backing.Transparency = 1
			for _, h in puffs do
				hide(h)
			end
		end
		-- Three small bubbles rise from the brow toward the big one.
		local rise = window(t, w0 + 0.15, formB)
		for i, h in trail do
			local u = i / 4
			local p = brow:Lerp((Bf * CFrame.new(0, -BUBBLE * 0.5, 0)).Position, u * rise)
			local dp = (1.6 + i * 1.6) * smooth(window(rise, u * 0.6, u * 0.6 + 0.3))
			if dp > 0.1 and t < popAt then
				show(h, CFrame.lookAlong(p, normal) * CFrame.Angles(math.pi / 2, 0, 0), Vector3.new(dp, 0.5, dp), 0)
			else
				hide(h)
			end
		end
		-- The drawing traces itself, then flashes and vanishes at the pop.
		local drawK = window(t, drawA, drawB)
		local shown = drawK * #segments
		for i, seg in segments do
			local part = lines[i]
			local k = clamp01(shown - (i - 1))
			if k > 0 and t < popAt + 0.06 then
				local a0 = planePoint(seg[1])
				local a1 = planePoint(seg[1]:Lerp(seg[2], k))
				local len = (a1 - a0).Magnitude
				if len > 0.05 then
					part.Size = Vector3.new(0.55, 0.55, len + 0.5)
					part.CFrame = CFrame.lookAt((a0 + a1) * 0.5, a1)
					part.Transparency = 0
					part.Color = if pop > 0 then CREAM:Lerp(IDEA, 0.6) else CREAM
				end
				if k < 1 and k > 0 then
					pen.CFrame = CFrame.new(a1)
					pen.Transparency = 0
				end
			else
				part.Transparency = 1
			end
		end
		if drawK >= 1 or t < drawA or t > popAt then
			pen.Transparency = 1
		end
		if drawK > 0 and t < popAt then
			stamp(st, "drawing", drawK * 30)
		end
		-- The pop: the idea becomes real.
		if t >= popAt and not popped then
			popped = true
			cue("IdeaPop", st, C)
			if Species and Species.IdeaPop then
				burst(st, SPECIES_LIB, "IdeaPop", { at = cameraFacing(C), size = 34, lifetime = 0.8 })
			else
				burst(st, "Energy", "Starburst", { at = cameraFacing(C), size = 40, lifetime = 0.5 })
			end
			burst(st, "Energy", "SparkShower", { at = CFrame.new(C), size = 30, lifetime = 0.6, color = { emissive = IDEA, core = CREAM, dark = PLUM } })
		end
		-- The object: grows out of the drawing at the pop, falls through the travel, crashes nose-first at the target.
		if t >= popAt and not shattered then
			local base0 = (Bf * CFrame.new(0, -25 * DRAW, -0.5)).Position
			local up0 = Bf.UpVector
			-- Review r5: the held frame is the landing, so the idea turns broadside while it falls and slams down flat across
			-- the frame at contact, centred in front of the plum bubble.
			local topple = easeIn(window(t, rAt, contact), 1.6)
			local leanDeg = LEAN_IN + (LEAN - LEAN_IN) * topple
			local leanDir = (-dir):Lerp(TOPPLE_DIR, topple).Unit -- spears in leaning toward the camera, falls across the frame
			local lean = (UP * math.cos(rad(leanDeg)) + leanDir * math.sin(rad(leanDeg))).Unit
			local base1 = impact - TOPPLE_DIR * 24 - UP * 1.5
			local grow = easeOut(window(t, popAt, rAt + 0.05), 2)
			local fall = easeIn(window(t, rAt, contact), 2.2)
			local k = DRAW + (1 - DRAW) * grow
			local base = base0:Lerp(base1, fall) + UP * (6 * math.sin(math.pi * math.min(1, fall * 1.1)) * (1 - fall * 0.5)) -- it hops out of the bubble and comes down (kept in frame)
			local axis = up0:Lerp(lean, fall).Unit
			local wobble = if t > slamAt then rot(2.5 * math.sin((t - slamAt) * 30) * (1 - window(t, slamAt, slamAt + 0.25)), 0, 0) else CFrame.identity
			local fwd = (dir - axis * dir:Dot(axis))
			fwd = if fwd.Magnitude > 1e-3 then fwd.Unit else dir
			local frame = CFrame.fromMatrix(base, fwd:Cross(axis).Unit, axis) * wobble
			object:Pose(frame, k)
			object:SetAlpha(1 - smooth(window(t, popAt, popAt + 0.06)))
			stamp(st, "idea", 50 * k)
			if t >= contact and not crashed then
				crashed = true
				cue("IdeaCrash", st, impact)
				burst(st, "Energy", "Starburst", { at = cameraFacing(impact + UP * 8), size = 34, lifetime = 0.5 })
				burst(st, "Impact", "ShockRingGround", { at = CFrame.new(impact), size = 56, lifetime = 0.7, color = TINT_PLUM })
				burst(st, "Impact", "CraterRim", { at = CFrame.new(impact), size = 34, lifetime = 2.0, color = TINT_PLUM })
				burst(st, "Impact", "DustSkirt", { at = CFrame.new(impact), size = 72, lifetime = 1.0, color = TINT_PLUM }) -- review r7: the landing is the held peak
				psiBurst(st, cameraFacing(impact + UP * 10), 40, nil, 0.6)
				burst(st, "Impact", "SmokeLinger", { at = CFrame.new(impact + UP * 4), size = 64, lifetime = 1.8, color = TINT_PLUM })
			end
			if t >= slamAt and not st.ideaSlam then
				st.ideaSlam = true
				-- The body slams down toward the camera: a second, lower dust line along its length.
				local mid = impact
				cue("IdeaSlam", st, mid)
				burst(st, "Impact", "DustSkirt", { at = CFrame.new(onFloor(st, mid)), size = 40, lifetime = 0.9, color = TINT_PLUM })
				burst(st, "Impact", "BrickBurst", { at = CFrame.new(onFloor(st, mid) + UP * 2), size = 30, lifetime = 0.7, color = TINT })
			end
		end
		guide(t)
		-- Phase 2: the shatter.
		if t >= shatterAt and not shattered then
			shattered = true
			cue("IdeaShatter", st, target)
			object:SetAlpha(1)
			burst(st, "Impact", "BrickBurst", { at = CFrame.new(impact + UP * 4), size = 46, lifetime = 0.9, color = TINT })
			burst(st, "Impact", "SmokeLinger", { at = CFrame.new(target), size = 40, lifetime = 1.6, color = TINT_PLUM })
			local n = if reduced then 10 else 24
			local names = { "BrickChunk", "Brick2x4", "BrickStudSlab", "BrickPlate" }
			for i = 1, n do
				local spec = idea.parts[(i % #idea.parts) + 1]
				local ang = i * 2.39996 + hash(i + pick) * 0.6
				local dist = 26 * (0.35 + 0.6 * hash(i * 1.7 + pick))
				local from = object.frame * (Vector3.new(0, 50 * (i - 0.5) / n, 0))
				local h = mesh(st, names[(i % #names) + 1], { material = Enum.Material.SmoothPlastic, color = spec.color, outline = true, outlineColor = PLUM,
					size = Vector3.one * (3 + 2.5 * hash(i * 3.3)) })
				table.insert(debris, { h = h, from = from, to = impact + Vector3.new(math.cos(ang) * dist, 0.8, math.sin(ang) * dist), up = 6 + 10 * hash(i * 5.1),
					spin = rot(hash(i) * 360, hash(i * 2) * 360, 0), rate = (hash(i * 4) - 0.5) * 400, size = 3 + 2.5 * hash(i * 3.3) })
			end
		end
		for _, d in debris do
			if d.h then
				local k = window(t, shatterAt, shatterAt + 0.55)
				local p = d.from:Lerp(d.to, easeOut(k, 1.4)) + UP * (d.up * 4 * k * (1 - k))
				local sink = smooth(window(t, shatterAt + 0.6, st.tailUntil))
				local spin = math.min(t, shatterAt + 0.55) - shatterAt
				show(d.h, CFrame.new(p - UP * sink * d.size * 0.8) * d.spin * rot(spin * d.rate, spin * d.rate * 0.6, 0), Vector3.one * d.size, math.clamp(smooth(window(sink, 0.5, 1)), 0, 1))
			end
		end
		if t >= st.tailUntil then
			for _, d in debris do
				free(st, d.h)
			end
			return false
		end
		return true
	end)
	-- Performance: the whale rises, the melon tips up to the bubble, fins spread wide while it thinks (a slow sway); at
	-- the pop the melon snaps down toward the field and the tail kicks.
	st.perform = function(t, motion)
		local think = smooth(window(t, w0, w0 + 0.6)) * (1 - smooth(window(t, popAt, popAt + 0.15)))
		local snap = envelope(t, popAt, st.tailUntil, 0.08, 0.6)
		addLift(motion, 2.4 * think + 1.2 * snap)
		pose(motion, "head", rot(26 + 4 * math.sin(t * 5), 6 * math.sin(t * 3), 0), think)
		rear(motion, 10, think)
		pose(motion, "finL", rot(0, 0, -45 + 8 * math.sin(t * 4)), think)
		pose(motion, "finR", rot(0, 0, 45 - 8 * math.sin(t * 4)), think)
		pose(motion, "head", rot(-30, 0, 0), snap)
		rear(motion, -8, snap)
		pose(motion, "tail", rot(28, 0, 0), snap)
	end
end

-- ── Event handling ───────────────────────────────────────────────────────────────────────────────
local function stunSpirals(st, payload)
	for _, target in payload.targets or {} do
		if target.enemyId and not target.boss then
			local model = enemyModel(target.enemyId)
			local duration = math.min(2, tonumber(target.duration) or 1.6)
			local spiral = mesh(st, "SpiralDisc", { material = Enum.Material.Neon, color = ROSE_LIGHT, outline = true, outlineColor = PLUM, size = Vector3.new(0.98, 0.044, 1) * 4 })
			local star = mesh(st, "StarBurst", { material = Enum.Material.Neon, color = CYAN, outline = false, size = Vector3.new(1, 0.935, 0.125) * 1.4 })
			local t0 = st.t or clockOf(st.castId)
			addLayer(st, function(t)
				local k = window(t, t0, t0 + duration)
				local alive = model and model.Parent and k < 1
				if not alive then
					free(st, spiral)
					free(st, star)
					return false
				end
				local ok, size = pcall(function()
					return model:GetExtentsSize()
				end)
				local top = model:GetPivot().Position + UP * ((ok and size and size.Y * 0.5 or 3) + 1.2)
				local a = smooth(window(k, 0.75, 1))
				show(spiral, CFrame.new(top) * rot(0, -t * 300, 0), Vector3.new(0.98, 0.044, 1) * 3.6, a)
				local sa = t * 4
				show(star, cameraFacing(top + Vector3.new(math.cos(sa) * 1.8, 0.4, math.sin(sa) * 1.8)), Vector3.new(1, 0.935, 0.125) * 1.3, a)
				return true
			end)
		end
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
	st.t = clockOf(st.castId)
	local script = Moves[st.slot]
	if script then
		local ok, err = pcall(script, st)
		if not ok then
			noteError(err)
			warn("[L12] " .. tostring(err))
		end
	end
	local ok, err = pcall(foresightRead, st)
	if not ok then
		noteError(err)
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
	if kind == "CastVerb" then
		if payload.verb == "Stun" then
			stunSpirals(st, payload)
		end
	elseif kind == "CastPulse" then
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
	local poseStart = os.clock()
	local petMotions = {}
	for _, st in casts do
		local t = clockOf(st.castId)
		st.t = t
		if st.perform and st.kind == "pet" then
			local model = petModel(st)
			if model and model.Parent and model.PrimaryPart then
				local motion = petMotions[model] or {}
				petMotions[model] = motion
				local ok, err = pcall(st.perform, t, motion)
				if not ok then
					noteError(err)
				end
			end
		end
	end
	local posed = false
	for model, motion in petMotions do
		local ok, err = pcall(applyPose, model, motion)
		if not ok then
			noteError(err)
		end
		posed = true
	end
	if posed then
		local micros = (os.clock() - poseStart) * 1e6
		stats.poseMicros += micros
		stats.poseFrames += 1
		stats.poseMaxMicros = math.max(stats.poseMaxMicros, micros)
	end
	for _, st in casts do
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
		-- Law 11 after the layers posed this frame: every pooled mesh, own part and prop of the cast.
		local floorY = st.floorY or 0
		for h in st.meshes do
			law11Handle(h, floorY)
		end
		for _, p in st.own or {} do
			law11Part(p, floorY)
		end
		for _, prop in st.props or {} do
			if prop.model then
				prop:SetLaw11(1 - prop:Opacity(st.floorY))
				prop:CameraCull()
			end
		end
		-- Ends on the cast clock only (G19): a Director hold pauses st.t, so a frozen gate hold keeps every layer.
		if (not alive and st.t > st.releaseAt) or st.t > st.tailUntil + 0.5 then
			finishState(st)
		end
	end
	if not L12.frozen then
		stepReads(now)
	end
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function L12.Start()
	if started then
		return
	end
	started = true
	L12.connections = {}
	RunService:BindToRenderStep("L12SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
		local t0 = os.clock()
		local ok, err = pcall(step)
		if next(casts) then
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
		if not remote or L12.stopped then
			return
		end
		L12.connections[#L12.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
			local ok, err = pcall(onEvent, kind, payload)
			if not ok then
				noteError(err)
			end
		end)
	end)
	-- Preload at module start (v236: sheets requested while the switch is off warm when it turns on).
	if Flip and Flip.Preload then
		local list = { { "Energy", "RingPulse" }, { "Energy", "Starburst" }, { "Energy", "MuzzleFlare" }, { "Energy", "ChargeOrb" },
			{ "Energy", "EnergyMotes" }, { "Energy", "SparkShower" }, { "Energy", "BeamStrip" }, { "Energy", "RingTunnelStrip" },
			{ "Impact", "ShockRingGround" }, { "Impact", "BrickBurst" }, { "Impact", "DustSkirt" }, { "Impact", "CraterRim" },
			{ "Impact", "SmokeLinger" } }
		if Species then
			for _, effect in { "PsiBurst", "BrainGlow", "IdeaPop", "WarpRing" } do
				if Species[effect] then
					table.insert(list, { SPECIES_LIB, effect })
				end
			end
		end
		task.spawn(function()
			pcall(Flip.Preload, list)
		end)
	end
end

function L12.Debug()
	local live = {}
	for id, st in casts do
		local n = 0
		for _ in st.meshes do
			n += 1
		end
		table.insert(live, { castId = id, slot = st.slot, beat = st.beat, kind = st.kind, layers = #st.layers, quality = st.quality, meshes = n,
			flips = #st.flips, own = st.own and #st.own or 0, idea = st.idea, t = st.t and (st.t - st.windupAt) })
	end
	return { stats = stats, live = live, reads = #reads, species = Species ~= nil }
end

-- Studio capture helper: wait for the next L12 cast of `slot` (optionally `kind`), then freeze the Cast Director clock
-- at st[field] + offset. Returns the cast's clocks.
function L12.WaitFreeze(slot, field, offset, kind, timeout)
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
		L12.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality, idea = st.idea }
end

function L12.Thaw()
	L12.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy (bindings, listeners, live casts) and require a fresh clone.
function L12.Stop()
	L12.stopped = true
	RunService:UnbindFromRenderStep("L12SpeciesLayers")
	for _, c in L12.connections or {} do
		c:Disconnect()
	end
	for _, st in casts do
		finishState(st)
	end
	for _, r in reads do
		if r.ring then
			pcall(function()
				r.ring:Release()
			end)
		end
	end
	table.clear(reads)
end

function L12.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	L12.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("L12StudioBridge")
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

function L12.LayerLog(castId)
	if castId then
		return layerLogs[castId]
	end
	local out = {}
	for _, id in layerOrder do
		table.insert(out, layerLogs[id])
	end
	return out
end

function L12.ResetStats()
	stats.poseMicros, stats.poseFrames, stats.poseMaxMicros = 0, 0, 0
	return true
end

-- Studio bench: re-pose cost of n L12 atlas bodies with a full cast pose.
function L12.Bench(n, frames)
	if not IS_STUDIO then
		return nil
	end
	local Rig = require(ReplicatedStorage.Shared.Pets.AtlasPetRig)
	local models = {}
	for i = 1, n or 5 do
		local m = Rig.Build(KIT_ID)
		m:SetAttribute("SpeciesId", KIT_ID)
		m:PivotTo(CFrame.new(40 + i * 12, 0, 300))
		m.Parent = propParent()
		models[i] = m
	end
	local total, peak = 0, 0
	for _ = 1, frames or 120 do
		local t0 = os.clock()
		for _, m in models do
			local motion = { lift = 1.5 }
			rear(motion, 12, 1)
			pose(motion, "head", rot(20, 10, 0), 1)
			pose(motion, "jaw", rot(-20, 0, 0), 1)
			pose(motion, "finL", rot(0, 0, -40), 1)
			pose(motion, "finR", rot(0, 0, 40), 1)
			pose(motion, "tail", rot(20, 10, 0), 1)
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

L12.Moves = Moves
L12.Prop = Prop
L12.Stats = stats -- re-pose cost for the gate (S13 convention: poseMicros, poseFrames, poseMaxMicros)

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("L12StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "L12StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = L12[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

L12.Start()

return L12
