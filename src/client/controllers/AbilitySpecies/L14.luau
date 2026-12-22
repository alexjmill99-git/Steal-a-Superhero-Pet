--!nonstrict
-- L14 Foilroll species layers for the pet ability overhaul (Phase 4 batch 5, claude-ability-l14-1203).
--
-- Kit: Shared.Pets.AbilityKits.L14 (roster-4 "L14 Foilroll": folding shapeshifter, Tier 2, Rapid, gold foil and coral).
-- This module draws what is specific to the species on top of the Cast Director's shared spectacle stack: the folded
-- forms (hook "Folding": ball, sheet, star, crane, sun) and each move's hero: the bouncing foil ball and its creased
-- shock rings, hoop and unrolling tail whip (M1); the unrolling foil carpet and the three-crease wall with its gold sun
-- crest (E); the flat sheet sliding under the floor and the origami spiked star (F); the origami crane and the accordion
-- pleats that snap flat (R); the Uncreased sun set piece (the 70-across sheet drifting down, the metallic slam, the
-- origami sun 50 across and its one reflected flash) (Q); and the hook's paper-burst (abilityKit.hook.sequence.fired).
-- Hero meshes come from VfxMeshPool, folded faces are pooled Foil parts from a small own pool (folder L14Fx), the Niagara
-- layers play through AbilityFlipbookPlayer (shared Energy/Impact bakes plus the species bakes in
-- Shared.Vfx.L14FoilrollNiagara, registered as AbilityLibrary.Foilroll), and the pet performance re-poses the
-- AtlasPetRig armadillo (recipe tortoise). The avatar's body belongs to the universal cast clip (AvatarCastAnimator);
-- L14 launches its forms from the avatar's hand there.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "L14". It listens to EchowingNet.CastFX itself; the Cast Director loads it
-- from controllers/AbilitySpecies. Plumbing from L08 (batch 4, S50 lineage) with the J3 Reduced fix and S30's probe-plan
-- law 11 (G16); the Q sky goes through the shared SkySetPiece arbiter.
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at, tailUntil) on
-- CastDirector.Clock(castId), so hit-stop pauses these layers with the rest of the cast; casts end on the cast clock.
-- Ownership in motion: forms leave the hand / CastOrigin and follow it until release; released rings, carpet, wall,
-- star, pleats, sheet and sun stay at their server positions.
--
-- Performance: keyed by anatomical channel through CHANNEL (channel -> atlas group), so a rebuilt rig is a map edit.
-- Studio entry: L14.Debug(), L14.WaitFreeze(...), L14.FreezeAt(...), L14.Thaw(), L14.LayerLog(), L14.Bench(n, frames),
-- L14.Stats (poseMicros / poseFrames / poseMaxMicros).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local L14 = {}

local KIT_ID = "L14"
local LIB = "Foilroll" -- species Niagara library (L14FoilrollNiagara, registered at module start)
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
local Species = nil -- the species bakes (L14FoilrollNiagara), registered as AbilityLibrary.Foilroll
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("L14FoilrollNiagara")
	if libModule and mine then
		local ok, lib = pcall(require, libModule)
		local ok2, entries = pcall(require, mine)
		if ok and ok2 and type(lib) == "table" and type(entries) == "table" and next(entries) ~= nil then
			lib[LIB] = lib[LIB] or entries
			Species = entries
		end
	end
end

-- ── Palette (kit + species art; L14 edit of the keep part: species data only) ─────────────────────────────────────
local CORE = Color3.fromRGB(255, 246, 222) -- kit core: white-gold crease core
local DEEP = Color3.fromRGB(108, 40, 34) -- kit saturated: deep coral (floor-safe, J8; r06 darkened)
local CREASE = Color3.fromRGB(70, 34, 30) -- kit dark: deep coral-brown crease shadow (alpha haze); not near-black
local GOLD = Color3.fromRGB(240, 190, 70) -- gold foil (kit complement 222,168,58 lit)
local CORAL = Color3.fromRGB(255, 116, 94) -- coral foil faces (the Q's dominant hue)
local CORAL_DEEP = Color3.fromRGB(198, 76, 62) -- shaded pleat faces
local GOLD_HOT = Color3.fromRGB(255, 228, 150) -- gold crease lines (Neon)
local VALLEY = Color3.fromRGB(88, 40, 34) -- crease valleys and the haze behind energy
local FOIL = Enum.Material.Foil
local TINT = { emissive = CORAL, core = CORE, dark = CREASE }
local TINT_GOLD = { emissive = GOLD, core = CORE, dark = CREASE }
-- Floor rings in palette darks (no bright floor discs): a dim coral emissive, no white core.
local TINT_FLOOR = { emissive = Color3.fromRGB(130, 50, 40), core = Color3.fromRGB(110, 60, 46), dark = CREASE }
local SPECIES_EFFECTS = { "FoilGlint", "CreaseSnap", "PaperBurst", "SunFlare", "FoilDust" } -- L14 Niagara systems (t02 Primer re-bake; FoilDust t03)

local casts = {} -- castId -> state
local stats = { accepted = 0, ignored = 0, frames = 0, errors = 0, lastError = nil, meshDenied = 0, ownDenied = 0, recent = {},
	law11Faded = 0, rebirths = 0 }
L14.Stats = { poseMicros = 0, poseFrames = 0, poseMaxMicros = 0 }
local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end
local started = false
-- ── Audio envelope hooks (no sounds yet; L14/deliver/audio-cues.md lists the cues) ──────────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function L14.SetAudioHook(fn)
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
	if player and player:GetAttribute("ReducedEffects") == true then
		st.quality = "Reduced"
		return "Reduced"
	end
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

local function cameraFacing(position)
	local camera = Workspace.CurrentCamera
	if not camera then
		return CFrame.new(position)
	end
	return CFrame.lookAt(position, camera.CFrame.Position)
end

-- Horizontal unit vector from a point toward the camera (used to cull the near arc in the camera cone).
local function towardCamera(from)
	local camera = Workspace.CurrentCamera
	if not camera then
		return Vector3.zAxis
	end
	return unitFlat(camera.CFrame.Position - from, Vector3.zAxis)
end

-- ── Per-layer stage log: first visible, peak and last visible, cast-clock seconds after windupAt ──────────────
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
local function mesh(st, name, opts)
	if not Pool then
		return nil
	end
	opts = opts or {}
	opts.castId = st.castId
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
local function burst(st, library, effect, opts)
	if not Flip then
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

-- A species bake from the species library (L14FoilrollNiagara). No shared stand-in: a layer without its sheet is left out.
local function sburst(st, effect, opts)
	if Species and Species[effect] then
		return burst(st, LIB, effect, opts)
	end
	return nil
end

local beamHolder
local function attachment(st, position)
	if not beamHolder or not beamHolder.Parent then
		beamHolder = Instance.new("Part")
		beamHolder.Name = "L14BeamAnchors"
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

-- ── Own cast geometry (ash piles, embers, the egg, the bird's body): pooled plain parts ─────────────────────
local fxFolder
local function getFolder()
	if fxFolder and fxFolder.Parent then
		return fxFolder
	end
	fxFolder = Workspace:FindFirstChild("L14Fx")
	if not fxFolder then
		fxFolder = Instance.new("Folder")
		fxFolder.Name = "L14Fx"
		fxFolder.Parent = Workspace
	end
	return fxFolder
end

local ownFree = { Block = {}, Cylinder = {}, Ball = {} }
local OWN_CAP = { Full = 100, Reduced = 45 }

local function newOwn(shape)
	local list = ownFree[shape]
	local p = list and table.remove(list)
	if p and p.Parent then
		return p
	end
	p = Instance.new("Part")
	p.Shape = Enum.PartType[shape]
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p:SetAttribute("L14Shape", shape)
	p.CFrame = PARK
	p.Parent = getFolder()
	return p
end

local function releaseOwn(p)
	if not p then
		return
	end
	if typeof(p) ~= "Instance" then
		p:Release()
		return
	end
	p.CFrame = PARK
	p.Transparency = 1
	local list = ownFree[p:GetAttribute("L14Shape") or "Block"]
	if list and #list < 400 then
		table.insert(list, p)
	else
		p:Destroy()
	end
end

-- Soft-hero retrofit (G07, 10 Dec): own parts may be pooled MeshKit stand-ins (G06 kitstand, `kit`): foil plates as
-- PleatSheet, glass hazes as GlassPane, crease lines as BeamCylinder, the foil ball SphereHex; floor art stays Parts.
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
	elseif name == "PleatSheet" then
		f, d = kitThin(cf, size, self._thin)
		d = Vector3.new(d.X, d.Y, math.max(d.Z, 0.166 * math.min(d.X, d.Y)))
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

-- A lit triangle (R cone facets): one untextured Beam from an apex (Width0 0.02) to the opposite side's midpoint, the
-- attachment's Y along that side (G05 S19), standing in for the two-wedge triangle. Answers CFrame, Position, Size,
-- Transparency and Color like a Part, so the cast's law-11 pass and park() work unchanged.
local TriBeam = {}
local TRI_FIELDS = { CFrame = "_cf", Size = "_size", Color = "_color", Transparency = "_t" }
function TriBeam.__index(self, k)
	if k == "Position" then
		return rawget(self, "_cf").Position
	end
	local f = TRI_FIELDS[k]
	if f then
		return rawget(self, f)
	end
	return TriBeam[k]
end
function TriBeam.__newindex(self, k, v)
	if k == "Transparency" then
		rawset(self, "_t", v)
		self._beam.Transparency = NumberSequence.new(math.clamp(v - 0.07, 0, 1))
	elseif k == "Color" then
		rawset(self, "_color", v)
		self._beam.Color = ColorSequence.new(v)
	elseif k == "CFrame" then
		rawset(self, "_cf", v)
		if v == PARK then
			self._a0.WorldPosition = PARK.Position
			self._a1.WorldPosition = PARK.Position + Vector3.new(0, -1, 0)
		end
	elseif k == "Size" then
		rawset(self, "_size", v)
	else
		rawset(self, k, v)
	end
end
function TriBeam:Release()
	if self._a0 then
		self._a0:Destroy()
		self._a1:Destroy()
	end
end
TriBeam.Destroy = TriBeam.Release
function TriBeam:Pose(a, b, c)
	local chord = c - b
	local n = (b - a):Cross(c - a)
	if n.Magnitude < 1e-4 or chord.Magnitude < 1e-3 then
		self.CFrame = PARK
		return
	end
	local mid = (b + c) * 0.5
	self._a0.WorldCFrame = CFrame.new(a)
	self._a1.WorldCFrame = CFrame.fromMatrix(mid, n.Unit, chord.Unit)
	self._beam.Width1 = chord.Magnitude
	rawset(self, "_cf", CFrame.new((a + b + c) / 3))
	local span = math.max((b - a).Magnitude, (c - a).Magnitude, chord.Magnitude)
	rawset(self, "_size", Vector3.new(span * 0.5, span * 0.5, 0.2))
end
local function newTriBeam(color)
	local terrain = Workspace.Terrain
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Name, a1.Name = "L14TriA", "L14TriB"
	a0.WorldPosition, a1.WorldPosition = PARK.Position, PARK.Position + Vector3.new(0, -1, 0)
	a0.Parent, a1.Parent = terrain, terrain
	local beam = Instance.new("Beam")
	beam.Attachment0, beam.Attachment1 = a0, a1
	beam.FaceCamera = false
	beam.Texture = ""
	beam.Width0, beam.Width1 = 0.02, 1
	beam.Segments = 1
	beam.LightEmission = 0.6
	beam.LightInfluence = 0
	beam.Brightness = 4
	beam.Color = ColorSequence.new(color)
	beam.Transparency = NumberSequence.new(1)
	beam.Parent = a0
	return setmetatable({ _beam = beam, _a0 = a0, _a1 = a1, _cf = PARK, _size = Vector3.one, _color = color, _t = 1 }, TriBeam)
end

local KIT_SHAPE = { Block = Enum.PartType.Block, Ball = Enum.PartType.Ball, Cylinder = Enum.PartType.Cylinder, Wedge = Enum.PartType.Wedge }

-- own(st, shape, color, material, size): a part for this cast, released at End.
local function own(st, shape, color, material, size, kit)
	local cap = OWN_CAP[st.quality] or OWN_CAP.Full
	if st.ownCount >= cap then
		stats.ownDenied += 1
		return nil
	end
	if kit == "tri" then
		local tbp = newTriBeam(color or CORAL)
		tbp._beam.LightEmission, tbp._beam.Brightness, tbp._beam.LightInfluence = 0, 1, 0.7
		st.ownCount += 1
		table.insert(st.own, tbp)
		return tbp
	end
	if kit then
		local kp = kitPart({ name = "L14Kit", shape = KIT_SHAPE[shape] or Enum.PartType.Block, size = size or Vector3.one,
			color = color or CORAL, material = material or Enum.Material.SmoothPlastic, kit = kit }, tostring(st.castId) .. "#kit")
		if kp then
			kp.Transparency = 1
			kp.CFrame = PARK
			st.ownCount += 1
			table.insert(st.own, kp)
			return kp
		end
	end
	local p = newOwn(shape)
	p.Color = color or CORAL
	p.Material = material or Enum.Material.SmoothPlastic
	p.Reflectance = 0
	p.Size = size or Vector3.one
	p.Transparency = 1
	p.CFrame = PARK
	st.ownCount += 1
	table.insert(st.own, p)
	return p
end

-- A coin: a gold cylinder 4 across (axis along local X), face pressed with a pale rim.
-- ── Law 11: inside a live enemy warning, species parts keep 35% opacity ─────────────────────────────────────────
-- S13's per-part pass (batch 1) with S30's probe-plan test (batch 2, G16): every frame, after the elements have posed
-- this cast, each pooled mesh and own part whose bottom is below floor + LAW11_LOW keeps at most the warning opacity,
-- tested at its column (cast floor + 0.5 and + 3) and its four plan corners, and by plan containment exactly as the
-- gate's burial probe tests it. The element sets the unfaded value each frame; a part it left alone gets it back first.
local LAW11_LOW = 4
local law11Own = setmetatable({}, { __mode = "k" })
local liveWarnings = {} -- refreshed once per frame, before the law 11 pass
local liveWarningFloor = nil

local function refreshWarnings()
	liveWarnings = CollectionService:GetTagged("EchowingCombatWarning")
	liveWarningFloor = nil
	local first = liveWarnings[1]
	if first then
		local o = first:GetAttribute("WarningOrigin")
		liveWarningFloor = if typeof(o) == "Vector3" then o.Y else first.Position.Y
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

-- Plan containment exactly as the gate's burial probe tests it (WarningShape, WarningOrigin, WarningDirection,
-- WarningLength, WarningWidth, WarningRadius, WarningInner).
local function insideWarningPlan(w, pos)
	local o = w:GetAttribute("WarningOrigin")
	if typeof(o) ~= "Vector3" then
		return false
	end
	local f = Vector3.new(pos.X - o.X, 0, pos.Z - o.Z)
	if w:GetAttribute("WarningShape") == "Lane" then
		local d = w:GetAttribute("WarningDirection") or Vector3.zAxis
		d = Vector3.new(d.X, 0, d.Z)
		if d.Magnitude < 1e-3 then
			return false
		end
		d = d.Unit
		local along = f:Dot(d)
		local across = math.abs(f:Dot(Vector3.new(-d.Z, 0, d.X)))
		return along >= 0 and along <= (w:GetAttribute("WarningLength") or 0) and across <= (w:GetAttribute("WarningWidth") or 0) / 2
	end
	local r = w:GetAttribute("WarningRadius") or 0
	local inner = w:GetAttribute("WarningInner") or 0
	return f.Magnitude <= r and f.Magnitude >= inner
end

local function probeFactor(part)
	if not liveWarningFloor then
		return 1
	end
	if part.Position.Y - part.Size.Y * 0.5 >= liveWarningFloor + LAW11_LOW then
		return 1
	end
	local pos = part.Position
	for _, w in liveWarnings do
		if w.Parent and insideWarningPlan(w, pos) then
			return 0.35
		end
	end
	return 1
end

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
	-- L14 Studio: test against the live warning floor when it is higher than the cast's own (crowd arena casts; full1
	-- and r09 left SpikeSingle and plate parts opaque inside boss warnings)
	if liveWarningFloor and liveWarningFloor > floorY then
		floorY = liveWarningFloor
	end
	if bottomOf(part) >= floorY + LAW11_LOW then
		return 1
	end
	local cf, sz = part.CFrame, part.Size * 0.5
	local f = law11Factor(part.Position, floorY)
	if f >= 1 then
		-- L14 Studio: the long-axis ends too (a tilted SpikeSingle reaches a warning with its tip; full1 crowd law 11)
		for _, c in { Vector3.new(sz.X, 0, sz.Z), Vector3.new(-sz.X, 0, sz.Z), Vector3.new(sz.X, 0, -sz.Z), Vector3.new(-sz.X, 0, -sz.Z),
			Vector3.new(0, sz.Y, 0), Vector3.new(0, -sz.Y, 0), Vector3.new(0, sz.Y * 0.5, 0), Vector3.new(0, -sz.Y * 0.5, 0) } do
			f = math.min(f, law11Factor(cf * c, floorY))
			if f < 1 then
				break
			end
		end
	end
	return math.min(f, probeFactor(part))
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

local function law11Part(part, floorY)
	local rec = law11Own[part]
	if rec and part.Transparency == rec.applied then
		part.Transparency = rec.base -- its element did not set it this frame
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

local function law11Pass(st)
	local floorY = st.floorY or 0
	for h in st.meshes do
		law11Handle(h, floorY)
	end
	for _, part in st.own do
		law11Part(part, floorY)
	end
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

-- The emitting point: the pet's CastOrigin (on its back, between the wing roots) or the avatar's casting hand (the same
-- point as PetController.GetSocket(userId, "Hand")).
local function sourcePoint(st)
	if st.kind == "pet" then
		local model = st.model
		if not model or not model.Parent then
			model = companionModel(st.userId)
			st.model = model
		end
		local socket = findAttachment(model, "CastOrigin")
		if socket then
			return socket.WorldPosition
		end
		return model and model.PrimaryPart and model.PrimaryPart.Position or nil
	end
	local _, hand = avatarParts(st.userId)
	if hand then
		return (hand.CFrame * CFrame.new(0, -hand.Size.Y * 0.40, 0)).Position
	end
	return nil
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

-- ── Cast performance: the AtlasPetRig junglefowl ─────────────────────────────────────────────────
-- PetController poses the anchored BlockArt with BulkMoveTo at RenderPriority.Character + 1. This step runs after it
-- (Character + 2) and adds the species performance on top: every articulation group turns about its own pivot, children
-- follow, and a root motion can lift or rear the whole body. Model axes: -Z forward, +X right. Positive pitch raises the
-- front of a group (a leg swings forward); positive yaw turns it left; positive roll lifts a right wing's tip (negative
-- lifts the left's). motion.hidden = true hides the body for that frame (burned to ash, inside the Q firebird).
-- Channel map (batch rule): performances are keyed by anatomical channel; a rebuilt rig only edits this table.
local CHANNEL = table.freeze({
	spine = "Body", head = "Head", jaw = "FaceJaw", tail = "Tail",
	foreL = "ForeL", foreR = "ForeR", hindL = "HindL", hindR = "HindR",
	emitter = "Emitter", emitterL = "EmitterL", emitterR = "EmitterR",
})
L14.CHANNEL = CHANNEL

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

-- motion = { root = CFrame (model space, about rootPivot), rootPivot = Vector3 (model space), [group] = CFrame }
local function applyPose(model, motion)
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
		local m = motion[g.name]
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

local function poseAdd(motion, name, cf, w)
	if w <= 0.001 then
		return
	end
	local part = CFrame.identity:Lerp(cf, math.min(w, 1.5))
	motion[name] = if motion[name] then motion[name] * part else part
end

-- Channel-keyed pose: pose(motion, "foreR", rot(...), w).
local function pose(motion, channel, cf, w)
	local group = CHANNEL[channel]
	if group then
		poseAdd(motion, group, cf, w)
	end
end

local function lift(motion, dy, w)
	if w > 0.001 then
		motion.root = (motion.root or CFrame.identity) * CFrame.new(0, dy * math.min(w, 1.5), 0)
	end
end

-- Legs splay: all four legs swing out sideways (`out` degrees) and fore/back (`swing` degrees), w = 0..1 (the armadillo
-- bracing flat; also the Bench pose).
local function spread(motion, swing, out, w)
	pose(motion, "foreR", rot(swing, 0, -out), w)
	pose(motion, "foreL", rot(swing, 0, out), w)
	pose(motion, "hindR", rot(-swing, 0, -out), w)
	pose(motion, "hindL", rot(-swing, 0, out), w)
end

-- Curl into a ball: the spine bows, the head tucks under, every leg folds in and the tail wraps under, w = 0..1.
local function curl(motion, w)
	pose(motion, "spine", rot(-28, 0, 0), w)
	pose(motion, "head", rot(-55, 0, 0), w)
	pose(motion, "foreR", rot(-70, 0, 0), w)
	pose(motion, "foreL", rot(-70, 0, 0), w)
	pose(motion, "hindR", rot(70, 0, 0), w)
	pose(motion, "hindL", rot(70, 0, 0), w)
	pose(motion, "tail", rot(-60, 0, 0), w)
	lift(motion, 0.6, w)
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
		origin = payload.origin,
		direction = unitFlat(payload.direction or (payload.aim and payload.origin and (payload.aim - payload.origin)) or -Vector3.zAxis),
		aim = payload.aim,
		meshes = {},
		own = {},
		ownCount = 0,
		flips = {},
		layers = {},
		quality = "Full",
		pulses = {},
		hitCounts = {},
		resolved = false,
		started = clockOf(payload.castId),
	}
	if typeof(kit.footprint) == "table" and typeof(kit.footprint.direction) == "Vector3" then
		st.direction = unitFlat(kit.footprint.direction, st.direction)
	end
	local fp = kit.footprint or {}
	local origin = typeof(fp.origin) == "Vector3" and fp.origin or (typeof(payload.origin) == "Vector3" and payload.origin) or Vector3.zero
	st.floorY = origin.Y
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
	for _, p in st.own do
		law11Own[p] = nil
		releaseOwn(p)
	end
	table.clear(st.own)
	for _, inst in st.extra or {} do
		inst:Destroy()
	end
	st.extra = nil
	casts[st.castId] = nil
end

-- Part times: absolute server times of each MULTI part (kit.parts), falling back to contactAt + footprint part offsets.
local function partAt(st, i)
	local p = st.parts[i]
	if type(p) == "table" and type(p.at) == "number" then
		return p.at
	end
	local fp = st.footprint
	local fpPart = fp and fp.parts and fp.parts[i]
	return st.contactAt + ((fpPart and fpPart.at) or 0)
end

local function sweepOf(st)
	local fp = st.footprint or {}
	local p1 = st.parts[1]
	local sweep = (type(p1) == "table" and p1.sweep) or fp.sweep
	return if type(sweep) == "table" and type(sweep.duration) == "number" then sweep.duration else 0
end

local function frameOf(st)
	local fp = st.footprint or {}
	local origin = typeof(fp.origin) == "Vector3" and fp.origin or (st.origin or Vector3.zero)
	local dir = st.direction
	return origin, dir, rightOf(dir)
end

-- ── Shared visual pieces ─────────────────────────────────────────────────────────────────────────
-- Hook "Folding" (server op `sequence`): abilityKit.hook.sequence = { run, forms, need, armed, fired, strike = { index,
-- at, endsAt, footprint }?, footprints }. Read once at acceptance; a cast that carries the paper-burst draws it.
local function foldsOf(st)
	local hook = type(st.kit.hook) == "table" and st.kit.hook or nil
	local seq = hook and type(hook.sequence) == "table" and hook.sequence or nil
	if not seq then
		return nil
	end
	st.seq = { forms = seq.forms, need = seq.need, armed = seq.armed, fired = seq.fired }
	if seq.fired and type(seq.strike) == "table" then
		return seq.strike
	end
	return nil
end

-- A plate (thin Block) placed by its centre frame; w across (X), h up (Y), d thick (Z).
local function plate(st, color, material, kit)
	return own(st, "Block", color, material or FOIL, Vector3.one,
		if kit == false then nil else kit or (if material == Enum.Material.Glass then "GlassPane" else "PleatSheet"))
end

local function setPlate(p, cf, w, h, d, transparency)
	if not p then
		return
	end
	if transparency >= 0.999 or w < 0.05 or h < 0.05 then
		p.Transparency = 1
		p.CFrame = PARK
		return
	end
	p.Size = Vector3.new(math.max(0.05, w), math.max(0.05, h), math.max(0.05, d or 0.3))
	p.CFrame = cf
	p.Transparency = transparency
end

-- A Neon crease line (thin bar) from a to b.
local function creaseLine(st, color, kit)
	return own(st, "Block", color or GOLD_HOT, Enum.Material.Neon, Vector3.one, if kit == false then nil else "BeamCylinder")
end

local function setLine(p, a, b, thick, transparency)
	if not p then
		return
	end
	local d = b - a
	if d.Magnitude < 0.05 or transparency >= 0.999 then
		p.Transparency = 1
		p.CFrame = PARK
		return
	end
	p.Size = Vector3.new(thick, thick, d.Magnitude)
	p.CFrame = CFrame.lookAt((a + b) * 0.5, b)
	p.Transparency = transparency
end

local function spike(st, color, material)
	return mesh(st, "SpikeSingle", { material = material or FOIL, color = color, outline = false, size = Vector3.one, cframe = PARK })
end

-- Places a SpikeSingle with its base at `base` pointing along `dir`, `len` long and `w` wide.
local function setSpike(h, base, dir, len, w, transparency)
	if not h then
		return
	end
	if len < 0.05 or transparency >= 0.999 then
		h:SetTransparency(1)
		h:PivotTo(PARK)
		return
	end
	local y = if dir.Magnitude > 1e-4 then dir.Unit else UP
	local ref = if math.abs(y:Dot(Vector3.zAxis)) > 0.95 then Vector3.xAxis else Vector3.zAxis
	local x = y:Cross(ref).Unit
	local z = x:Cross(y)
	h:SetSize(Vector3.new(w, len, w))
	h:PivotTo(CFrame.fromMatrix(base, x, y, z))
	h:SetTransparency(transparency)
end

local function glint(st, pos, size, life, tint)
	return sburst(st, "FoilGlint", { at = cameraFacing(pos), size = size, lifetime = life or 0.8, color = tint or TINT_GOLD })
end

local function snap(st, pos, size, life, tint)
	return sburst(st, "CreaseSnap", { at = cameraFacing(pos), size = size, lifetime = life or 0.6, color = tint or TINT_GOLD })
end

local function dust(st, pos, size, life)
	-- Rework: the species FoilDust (t03, emissive Sparkle form after two empty star passes; Primer first) is back.
	return sburst(st, "FoilDust", { at = cameraFacing(pos), size = size, lifetime = life or 1.1, color = TINT })
end

-- A point light parented to a pooled own part, destroyed with the cast.
local function castLight(st, color, range)
	local p = own(st, "Ball", color, Enum.Material.SmoothPlastic, Vector3.one * 0.2)
	if not p then
		return nil
	end
	p.Transparency = 1
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range or 30
	light.Brightness = 0
	light.Shadows = false
	light.Parent = p
	st.extra = st.extra or {}
	table.insert(st.extra, light)
	return { part = p, light = light }
end

local function moveLight(l, pos, brightness)
	if l then
		l.part.CFrame = CFrame.new(pos)
		l.light.Brightness = brightness
	end
end

-- A flat crease-shadow ring on the floor (palette dark, alpha-blended): no bright floor disc.
local function shadowRing(st, center, r0, r1, t0, t1, tr0)
	tr0 = tr0 or 0.35
	local h = mesh(st, "RingTorus", { material = Enum.Material.Glass, color = VALLEY, outline = false, transparency = 0.35,
		size = Vector3.new(1, 0.104, 1) * 2 * r0, cframe = PARK })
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
		stamp(st, "shadowRing", r * (1 - k))
		h:SetSize(Vector3.new(2 * r, 0.8 * (1 - 0.5 * k), 2 * r))
		h:PivotTo(CFrame.new(center + UP * 0.3))
		h:SetTransparency(tr0 + (1 - tr0) * k ^ 1.4)
		if k >= 1 then
			free(st, h)
			return false
		end
		return true
	end
end

-- ── The foil ball (M1 form): a gold Foil ball with two coral crease bands, a deep crease-shadow haze behind ──────────
local function newBall(st)
	return {
		core = own(st, "Ball", CORAL_DEEP, FOIL, Vector3.one, "SphereHex"), -- return 1: a gold core read as the brightest white thing at the caster
		bandA = own(st, "Cylinder", GOLD, Enum.Material.SmoothPlastic, Vector3.one, "RimDisc"),
		bandB = own(st, "Cylinder", CREASE, Enum.Material.SmoothPlastic, Vector3.one, "RimDisc"),
		seam = creaseLine(st, GOLD_HOT),
		haze = if st.quality == "Full" then own(st, "Ball", VALLEY, Enum.Material.Glass, Vector3.one, "SphereShell") else nil,
	}
end

local function poseBall(ball, pos, d, spin, transparency)
	local tr = transparency
	if ball.core then
		ball.core.Size = Vector3.one * d
		ball.core.CFrame = CFrame.new(pos) * CFrame.Angles(spin, 0, 0)
		ball.core.Transparency = tr
	end
	local frame = CFrame.new(pos) * CFrame.Angles(spin, 0, 0)
	if ball.bandA then
		ball.bandA.Size = Vector3.new(d * 0.18, d * 1.04, d * 1.04)
		ball.bandA.CFrame = frame * CFrame.Angles(0, 0, rad(90)) * CFrame.Angles(rad(35), 0, 0)
		ball.bandA.Transparency = tr
	end
	if ball.bandB then
		ball.bandB.Size = Vector3.new(d * 0.18, d * 1.04, d * 1.04)
		ball.bandB.CFrame = frame * CFrame.Angles(0, rad(90), 0)
		ball.bandB.Transparency = tr
	end
	if ball.seam then
		ball.seam.Size = Vector3.new(d * 0.12, d * 0.12, d * 1.06)
		ball.seam.CFrame = frame * CFrame.new(0, d * 0.47, 0)
		ball.seam.Transparency = math.min(1, tr + 0.05)
	end
	if ball.haze then
		local camera = Workspace.CurrentCamera
		local away = if camera then unitFlat(pos - camera.CFrame.Position, Vector3.zAxis) else Vector3.zAxis
		ball.haze.Size = Vector3.one * d * 1.35
		ball.haze.CFrame = CFrame.new(pos + away * d * 0.25)
		ball.haze.Transparency = math.min(1, 0.55 + tr * 0.45)
	end
end

-- ── A creased shock ring: a low zigzag crown of foil pleats lying round the landing ─────────────────────────────────
-- Return 1 (lead, 2 Dec 18:45): the upright pale slabs read as a standing panel fan. Now crown.n triangular pleats
-- (flattened SpikeSingles) stand base to base round the arc [a0, a1] (radians about UP, 0 = dir), leaning outward 25 deg:
-- odd pleats are lit coral Foil faces with a GOLD_HOT crease line up the ridge, even ones are CREASE valley faces, each
-- folded +-24 deg so neighbours meet at an angle (one continuous sawtooth, 8-9 tall at the tips). Pleats within 14 studs
-- of the camera are left out.
local CROWN_LEAN = rad(25) -- w01/w02: many narrow pleats read as a blade fan (0.52); fewer, wider, shorter pleats

local function newCrown(st, n, withTops)
	local crown = { n = n, faces = {}, tops = {} }
	for i = 1, n do
		local lit = i % 2 == 1
		local color, material = if lit then CORAL_DEEP else CREASE, if lit then FOIL else Enum.Material.SmoothPlastic
		-- each pleat is a true triangle: two mirrored Wedge halves (w04: a flattened SpikeSingle read as a pentagon slab)
		local sheet = own(st, "Block", if lit then color:Lerp(GOLD, 0.15) else color, material, Vector3.one, "tri")
		crown.faces[i] = if sheet then { sheet, sheet = true } else { own(st, "Wedge", color, material, Vector3.one), own(st, "Wedge", color, material, Vector3.one) }
		if withTops and lit then
			crown.tops[i] = creaseLine(st, GOLD_HOT)
		end
	end
	return crown
end

-- A triangle pleat from two Wedge halves: base centre cf.Position, base along cf.RightVector (w wide), apex len along
-- cf.UpVector. A Wedge's right angle sits at its bottom-back edge, so each half's +Z points from its base corner to the
-- base centre.
local function setTri(pair, cf, w, len, transparency)
	if pair.sheet then
		local p = pair[1]
		if len < 0.05 or w < 0.05 or transparency >= 0.999 then
			p.Transparency = 1
			p.CFrame = PARK
		else
			local base = cf.Position
			p:Pose(base + cf.UpVector * len, base - cf.RightVector * (w * 0.5), base + cf.RightVector * (w * 0.5))
			p.Transparency = transparency
		end
		return
	end
	for s, p in ipairs(pair) do
		if p then
			if len < 0.05 or w < 0.05 or transparency >= 0.999 then
				p.Transparency = 1
				p.CFrame = PARK
			else
				local side = cf.RightVector * (if s == 1 then -1 else 1)
				local z = -side
				local y = cf.UpVector
				local x = y:Cross(z)
				p.Size = Vector3.new(0.3, len, w * 0.5)
				p.CFrame = CFrame.fromMatrix(cf.Position + y * (len * 0.5) + side * (w * 0.25), x, y, z)
				p.Transparency = transparency
			end
		end
	end
end

local function poseCrown(crown, center, dir, right, r, h, a0, a1, transparency, topTr)
	local n = crown.n
	local span = a1 - a0
	local w = math.max(0.4, math.abs(span) * r / n * 1.0) -- one continuous sawtooth
	local len = h / math.cos(CROWN_LEAN)
	local camera = Workspace.CurrentCamera
	local camPos = camera and camera.CFrame.Position
	for i = 1, n do
		local a = a0 + span * (i - 0.5) / n
		local radial = (dir * math.cos(a) + right * math.sin(a)).Unit
		local tangent = UP:Cross(radial).Unit
		local base = center + radial * r + UP * 0.15
		local near = camPos ~= nil and flat(base - camPos).Magnitude < 14
		local up = (UP * math.cos(CROWN_LEAN) + radial * math.sin(CROWN_LEAN)).Unit
		local cf = CFrame.fromMatrix(base, tangent, up) * CFrame.Angles(0, rad(if i % 2 == 0 then 24 else -24), 0)
		setTri(crown.faces[i], cf, w, len, if near then 1 else transparency)
		local top = crown.tops[i]
		if top then
			setLine(top, base + cf.UpVector * 0.4, base + cf.UpVector * (len * 0.96) - cf.LookVector * 0.2, 0.3, if near then 1 else (topTr or transparency))
		end
	end
end

-- ── Move scripts ─────────────────────────────────────────────────────────────────────────────────
local Moves = {}

-- Phase weights for a swing: load over the wind-up, strike through release, recover after.
local function swingWeights(t, w0, r, ext, rec)
	local lead = math.min(0.12, (r - w0) * 0.4)
	local load = smooth(window(t, w0, r - lead))
	local strike = smooth(window(t, r - lead, r + ext))
	local recover = smooth(window(t, r + ext, r + ext + rec))
	return load * (1 - strike), strike * (1 - recover), recover
end

-- Pet-body visibility: the rig's parts get LocalTransparencyModifier = 1 while a performance asks for `hidden` (the pet
-- is its folded form); PetController rewrites the root's modifier each frame, so it is re-applied every frame.
local hiddenModels = {} -- model -> true while a performance hides it
local function setHidden(model, hidden)
	local rig = rigOf(model)
	if not rig then
		hiddenModels[model] = nil
		return
	end
	if hidden then
		for _, part in rig.parts do
			part.LocalTransparencyModifier = 1
		end
		rig.hidden = true
		hiddenModels[model] = true
	elseif rig.hidden then
		rig.hidden = false
		hiddenModels[model] = nil
		for _, part in rig.parts do
			if part.Parent then
				part.LocalTransparencyModifier = 0
			end
		end
	else
		hiddenModels[model] = nil
	end
end

-- After the frame's performances: hide what asked to be hidden, show what no longer does.
local function applyHidden(petMotions)
	for model, motion in petMotions do
		if motion.hidden then
			setHidden(model, true)
		end
	end
	for model in hiddenModels do
		local m = petMotions[model]
		if not (m and m.hidden) or not model.Parent then
			setHidden(model, false)
		end
	end
end

-- ── Skinned plan rig (rebuilt L14: Bones on one MeshPart, no Articulation) ─────────────────────────
-- Same path as AbilitySpecies/L07 (S13 / L06 bone path): the motion table the performances write (keyed by CHANNEL's
-- group names) drives the rig's Bones in the model-pivot basis. A do-block keeps the module's top-level locals low.
do
local ROOT_BONES = { "Root", "Body" }
local BONE_MAP = {
	spine = { { "Body", 1 } },
	head = { { "Head", 1 } },
	tail = { { "TailBase", 0.6 }, { "TailArc", 0.5 } },
	foreL = { { "FrontL", 1 }, { "FrontLowerL", -0.35 } },
	foreR = { { "FrontR", 1 }, { "FrontLowerR", -0.35 } },
	hindL = { { "HindL", 1 }, { "HindLowerL", -0.35 } },
	hindR = { { "HindR", 1 }, { "HindLowerR", -0.35 } },
}
local BONE_GAIN = 0.8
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
	local species = model:GetAttribute("SpeciesId") or "L14"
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
	for channel, group in CHANNEL do
		if not rig.map[group] and BONE_MAP[channel] then
			local entries = {}
			for _, target in BONE_MAP[channel] do
				local bone = bones[named(target[1])]
				if bone then
					local basis = (pivotInv * restWorld(bone)).Rotation
					table.insert(entries, { bone = bone, weight = target[2], basis = basis, inv = basis:Inverse(), driven = driven[bone.Name] == true })
				end
			end
			rig.map[group] = entries
		end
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
	L14.BoneRig = rig -- Studio check: L14.BoneRig.map / .swap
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
	for group, cf in motion do
		local entries = rig.map[group]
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


-- The form's launch point: the pet's body centre (the pet itself folds) or the avatar's hand.
local function formSource(st)
	if st.kind == "pet" then
		local root = casterRoot(st)
		if root then
			return root.Position
		end
	end
	return sourcePoint(st) or ((st.origin or Vector3.zero) + UP * 3)
end

-- ── The paper-burst (hook, the fourth shape): a folded-paper star pops on the strike's D-S ────────────────────────
local function paperBurst(st, strike)
	local fp = strike.footprint
	if type(fp) ~= "table" or typeof(fp.origin) ~= "Vector3" or type(strike.at) ~= "number" then
		return
	end
	local center = fp.origin
	local radius = fp.radius or 16
	local at = strike.at
	local reduced = st.quality == "Reduced"
	local n = if reduced then 4 else 8
	local spikes = {}
	for i = 1, n do
		spikes[i] = spike(st, if i % 2 == 0 then GOLD else CORAL)
	end
	local heart = spike(st, CORE, Enum.Material.Neon)
	local rim = mesh(st, "RingWall", { material = Enum.Material.SmoothPlastic, color = VALLEY, outline = false, size = Vector3.one, cframe = PARK })
	local fired = false
	addLayer(st, function(t)
		if t < at - 0.05 then
			return true
		end
		local k = easeOut(window(t, at - 0.05, at + 0.08), 2)
		local fade = window(t, at + 0.35, math.max(at + 0.7, st.tailUntil))
		for i, h in spikes do
			local a = (i - 1) / n * 2 * math.pi + 0.4
			local out = Vector3.new(math.cos(a), 0, math.sin(a))
			setSpike(h, center + UP * 0.3, (out + UP * (if i % 2 == 0 then 1.4 else 0.7)).Unit, 11 * k * (1 - 0.5 * fade), 2.2, fade ^ 1.3)
		end
		setSpike(heart, center, UP, 12 * k * (1 - 0.6 * fade), 1.6, math.min(1, fade * 1.4))
		if rim then
			local r = 2 + (radius - 2) * k
			rim:SetSize(Vector3.new(2 * r, 0.5, 2 * r))
			rim:PivotTo(CFrame.new(center + UP * 0.1))
			rim:SetTransparency(0.2 + 0.8 * fade)
		end
		stamp(st, "paperBurst", 12 * k * (1 - fade))
		if not fired and t >= at then
			fired = true
			stats.bursts = (stats.bursts or 0) + 1
			cue("PaperBurst", st, center)
			sburst(st, "PaperBurst", { at = cameraFacing(center + UP * 5), size = 26, lifetime = 0.9, color = TINT })
			burst(st, "Energy", "Starburst", { at = cameraFacing(center + UP * 6), size = 9, lifetime = 0.25, color = TINT_GOLD })
		end
		return t < st.tailUntil
	end)
end

-- ── M1 · Foil bump ───────────────────────────────────────────────────────────────────────────────────────────────
-- The ball curls at the source and bounces out; each landing throws a creased shock ring 9 tall. Beat 1: a front arc
-- across the F-S fan. Beat 2: a high bounce and a full crown on the D-S. Beat 3: the ring thrown as an upright pleated
-- hoop rolling down the short lane (turned 35 degrees off the lane so it reads as an ellipse). Finisher: the ball unrolls
-- into a foil strip whipped across the F-M fan as an arc 14 tall.
local RING_H = 9

local function bounceBall(ball, from, land, apex, t0, t1, d)
	return function(t)
		local k = window(t, t0, t1)
		local pos = from:Lerp(land, k) + UP * (4 * apex * k * (1 - k))
		poseBall(ball, pos, d, (t - t0) * 14, 0)
		return pos
	end
end

local function m1Perform(st, curlIn, curlOut)
	st.perform = function(t, motion)
		local w = smooth(window(t, st.windupAt, st.windupAt + curlIn)) * (1 - smooth(window(t, st.tailUntil - curlOut, st.tailUntil)))
		curl(motion, w)
		motion.hidden = motion.hidden or (t > st.windupAt + curlIn * 0.8 and t < st.tailUntil - curlOut * 0.5)
	end
end

local function m1Ring(st, full)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local radius = fp.radius or 21.6
	local half = if full then math.pi else rad((fp.angle or 120) / 2)
	local center = if full then (typeof(fp.origin) == "Vector3" and fp.origin or origin) else origin
	local r0 = st.releaseAt
	local land = center + (if full then Vector3.zero else dir * 4)
	local reduced = st.quality == "Reduced"
	local ball = newBall(st)
	local crown = newCrown(st, if full then (if reduced then 12 else 16) else (if reduced then 6 else 8), true)
	local front = mesh(st, "CrescentThin", { material = Enum.Material.SmoothPlastic, color = VALLEY, outline = false, size = Vector3.one, cframe = PARK })
	local from = nil
	local fired = false
	m1Perform(st, 0.08, 0.12)
	addLayer(st, function(t)
		from = from or formSource(st)
		local landed = t >= r0
		if not landed then
			local f = bounceBall(ball, from, land + UP * 1.6, if full then 6 else 3, st.windupAt, r0, 3.2)
			local pos = f(t)
			stamp(st, "ball", 3.2)
			if t > st.windupAt + 0.04 and not st.glinted then
				st.glinted = true
				glint(st, pos, 5, 0.35) -- return 1: the ball is not the brightest thing
			end
			return true
		end
		-- Landed: the ball squashes on the floor and fades as the crown rises.
		local fade = window(t, r0 + 0.12, st.tailUntil)
		poseBall(ball, land + UP * 1.3, 3.2 * (1 - 0.3 * fade), 0, fade ^ 0.8)
		local k = easeOut(window(t, r0 - 0.02, r0 + 0.07), 2)
		local r = 3 + (radius - 3) * k
		local h = RING_H * (0.35 + 0.65 * k) * (1 - 0.55 * fade)
		poseCrown(crown, center, dir, right, r, h, -half, half, fade ^ 1.4, math.min(1, fade * 1.5))
		stamp(st, "ring", h)
		if front and not full then
			local chord = 2 * r * math.sin(half)
			front:SetSize(Vector3.new(1, 0.03, 0.43) * math.max(chord, r * 1.1))
			front:PivotTo(CFrame.lookAlong(origin + UP * 0.25 - dir * r * 0.35, dir))
			front:SetTransparency(0.25 + 0.75 * window(t, r0 + 0.1, r0 + 0.28))
		elseif front then
			hide(front)
		end
		if not fired then
			fired = true
			cue("FoilBump", st, land)
			snap(st, land + UP * 2.5, 9, 0.45, TINT) -- return 1: the white ImpactFlash at the caster is gone (not the brightest thing)
			if not reduced then
				dust(st, land + UP * 2, 12, 0.8)
			end
		end
		return t < st.tailUntil
	end)
end

local function m1Hoop(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local length = fp.length or 40
	local r0 = st.releaseAt
	local p1 = st.parts[1]
	local at = (type(p1) == "table" and p1.at) or st.contactAt
	local dur = math.max(0.1, sweepOf(st))
	local reduced = st.quality == "Reduced"
	local ball = newBall(st)
	local n = if reduced then 8 else 14
	local slats = {}
	for i = 1, n do
		slats[i] = { face = plate(st, if i % 2 == 0 then CORAL_DEEP else CORAL), top = if i % 2 == 1 then creaseLine(st, if i == 1 then CORE else GOLD_HOT) else nil }
	end
	local trail = mesh(st, "CrescentThin", { material = Enum.Material.SmoothPlastic, color = VALLEY, outline = false, size = Vector3.one, cframe = PARK })
	local R = RING_H * 0.5
	local axis = (CFrame.Angles(0, rad(35), 0):VectorToWorldSpace(dir)).Unit -- the hoop's axis, 35 degrees off the lane
	local from = nil
	local fired = false
	m1Perform(st, 0.08, 0.12)
	addLayer(st, function(t)
		from = from or formSource(st)
		if t < r0 then
			local f = bounceBall(ball, from, origin + dir * 3 + UP * 1.6, 4, st.windupAt, r0, 3.2)
			f(t)
			stamp(st, "ball", 3.2)
			return true
		end
		poseBall(ball, origin, 0, 0, 1)
		local open = easeOut(window(t, r0, r0 + 0.06), 2)
		local k = window(t, at, at + dur)
		local fade = window(t, at + dur + 0.05, st.tailUntil)
		local along = 3 + (length - 3) * k
		local center = origin + dir * along + UP * (R * open + 0.1)
		local roll = (along / math.max(1, R)) -- rolls as it travels
		local frame = CFrame.lookAlong(center, axis)
		local w = 2 * math.pi * R / n * 1.2
		for i, s in slats do
			local a = (i - 0.5) / n * 2 * math.pi + roll
			local radial = frame.RightVector * math.cos(a) + frame.UpVector * math.sin(a)
			local tangent = axis:Cross(radial).Unit
			local pos = center + radial * (R * open)
			local cf = CFrame.fromMatrix(pos, tangent, axis) * CFrame.Angles(0, rad(if i % 2 == 0 then 22 else -22), 0)
			setPlate(s.face, cf, w * open, 2.6, 0.3, fade ^ 1.3)
			if s.top then
				local half = cf.RightVector * (w * open * 0.5)
				local tp = pos + radial * 0.2
				setLine(s.top, tp - half, tp + half, 0.3, math.min(1, fade * 1.5))
			end
		end
		stamp(st, "hoop", 2 * R * open * (1 - fade))
		if trail then
			trail:SetSize(Vector3.new(1, 0.03, 0.43) * (fp.width or 12.8))
			trail:PivotTo(CFrame.lookAlong(origin + dir * along + UP * 0.25, dir))
			trail:SetTransparency(0.25 + 0.75 * window(t, at + dur, at + dur + 0.15))
		end
		if not fired then
			fired = true
			cue("FoilHoop", st, center)
			snap(st, origin + dir * 3 + UP * 3, 12, 0.4)
			glint(st, center, 10, 0.5)
		end
		return t < st.tailUntil
	end)
end

local function m1Whip(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local radius = fp.radius or 27.2
	local half = rad((fp.angle or 140) / 2)
	local r0 = st.releaseAt
	local p1 = st.parts[1]
	local at = (type(p1) == "table" and p1.at) or st.contactAt
	local dur = math.max(0.1, sweepOf(st))
	local reduced = st.quality == "Reduced"
	local ball = newBall(st)
	local n = if reduced then 7 else 12
	local strip = {}
	for i = 1, n do
		strip[i] = { face = plate(st, if i % 2 == 0 then CORAL else GOLD), haze = if not reduced and i % 2 == 0 then plate(st, VALLEY, Enum.Material.Glass) else nil }
	end
	local edge = creaseLine(st, GOLD_HOT)
	local tipCore = creaseLine(st, CORE)
	local front = mesh(st, "CrescentThick", { material = Enum.Material.SmoothPlastic, color = VALLEY, outline = false, size = Vector3.one, cframe = PARK })
	local light = castLight(st, GOLD, 18)
	local from = nil
	local fired = false
	st.perform = function(t, motion)
		local load, strike, recover = swingWeights(t, st.windupAt, r0, 0.16, 0.25)
		curl(motion, load)
		pose(motion, "spine", rot(12, -30, 0), strike)
		pose(motion, "tail", rot(25, 50 - 100 * smooth(window(t, r0 - 0.05, at + dur)), 0), strike + load * 0.5)
		pose(motion, "head", rot(10, 20, 0), strike)
		spread(motion, 10, 25, strike)
		motion.hidden = motion.hidden or (t > st.windupAt + 0.08 and t < r0)
	end
	addLayer(st, function(t)
		from = from or formSource(st)
		if t < r0 - 0.04 then
			local f = bounceBall(ball, from, origin + UP * 2, 2, st.windupAt, r0 - 0.04, 3.4)
			f(t)
			stamp(st, "ball", 3.4)
			return true
		end
		poseBall(ball, origin, 0, 0, 1)
		local unroll = easeOut(window(t, r0 - 0.04, r0 + 0.04), 2)
		local k = smooth(window(t, at - 0.04, at + dur))
		local fade = window(t, at + dur + 0.05, st.tailUntil)
		local ang = half * (1 - 2 * k) -- left -> right across the fan
		local radial = (dir * math.cos(ang) + right * math.sin(ang)).Unit
		local reach = radius * 0.96 * unroll
		local tall = 14 * unroll * (1 - 0.5 * fade)
		local camera = Workspace.CurrentCamera
		local look = if camera then unitFlat(camera.CFrame.Position - origin, -dir) else -dir
		local prev = origin + UP * 1.5
		local segLen = math.max(0.4, reach / n * 1.15)
		for i, s in strip do
			local u = i / n
			local pos = origin + radial * (reach * u) + UP * (1.5 + tall * math.sin(math.pi * u ^ 0.85) * (0.6 + 0.4 * u))
			local along = (pos - prev)
			local y = if along.Magnitude > 1e-3 then along.Unit else radial
			local z = (look - y * look:Dot(y))
			z = if z.Magnitude > 1e-3 then z.Unit else -dir
			local x = y:Cross(z)
			local cf = CFrame.fromMatrix((pos + prev) * 0.5, x, y, z)
			setPlate(s.face, cf, 2.6, segLen, 0.25, fade ^ 1.3)
			if s.haze then
				setPlate(s.haze, cf * CFrame.new(0, 0, 0.6), 3.4, segLen * 1.1, 0.2, 0.5 + 0.5 * fade)
			end
			if i == n then
				setLine(edge, prev, pos, 0.5, math.min(1, fade * 1.3))
				setLine(tipCore, pos, pos + y * 2.4, 0.9, math.min(1, fade * 1.6))
				moveLight(light, pos, 1.5 * unroll * (1 - fade))
			end
			prev = pos
		end
		stamp(st, "whip", tall * (1 - fade))
		-- The damage front: the server's fan sweeps radially outward, so a dark crescent rides that radius (law 10).
		if front then
			local fk = easeOut(window(t, at - 0.04, at + dur), 1.5)
			local r = math.max(2, radius * fk)
			local chord = 2 * r * math.sin(half)
			front:SetSize(Vector3.new(1, 0.04, 0.45) * math.max(chord, r * 1.1))
			front:PivotTo(CFrame.lookAlong(origin + UP * 0.25 - dir * r * 0.35, dir))
			front:SetTransparency(if t < at - 0.04 then 1 else 0.2 + 0.8 * window(t, at + dur, at + dur + 0.2))
		end
		if not fired and t >= at then
			fired = true
			cue("FoilWhip", st, origin)
			snap(st, origin + radial * radius * 0.7 + UP * 7, 18, 0.55)
			burst(st, "Impact", "SpeedCone", { at = CFrame.lookAlong(origin + UP * 4, dir), size = 18, lifetime = 0.35, direction = dir })
			if not reduced then
				glint(st, origin + dir * radius * 0.5 + UP * 5, 18, 0.6)
			end
		end
		return t < st.tailUntil
	end)
end

function Moves.M1(st)
	if st.finisher or st.beat == 4 then
		m1Whip(st)
	elseif st.beat == 3 then
		m1Hoop(st)
	elseif st.beat == 2 then
		m1Ring(st, true)
	else
		m1Ring(st, false)
	end
end

-- ── E · Sunfold press (WALL, L-L, sweep 0.45 x 2 passes, Pull) ───────────────────────────────────────────────────
-- The pet folds into a foil roll at the lane start. Pass 1: the roll unrolls a coral carpet down the lane, its rolling
-- front on the server front. Pass 2: the far end folds up into a standing three-crease wall 20 tall that rides the
-- server front back toward the caster, crowned (Tier 2 second set piece) by a gold half-sun crest of seven pleats to 27.
-- Inside 30 studs of the camera the wall folds down flat into a lying stack (never an opaque wall at the camera).
local E_WALL = 20
local E_CREST = 13 -- w03: the half-sun crest is the Tier 2 set piece; a wider fan lifts the wall frame's cover

function Moves.E(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local length = fp.length or 95
	local width = fp.width or 26
	local p1 = st.parts[1]
	local at = (type(p1) == "table" and p1.at) or st.contactAt
	local dur = math.max(0.1, sweepOf(st))
	local backAt = at + dur
	local endAt = at + 2 * dur
	local reduced = st.quality == "Reduced"
	local roll = own(st, "Cylinder", GOLD, FOIL, Vector3.one, "BeamCylinder")
	local rollIn = own(st, "Cylinder", CORAL, FOIL, Vector3.one, "BeamCylinder")
	local rollEdge = creaseLine(st, CORE)
	local segs = if reduced then 6 else 10
	local carpet = {}
	for i = 1, segs do
		-- return 2: the carpet is coral again (26 wide, crease line on every panel) and carries the move's cover; the wall
		-- holds the peak mid-lane, so the carpet no longer out-covers it at the caster (r07).
		carpet[i] = { face = plate(st, if i % 2 == 0 then CORAL else CORAL_DEEP), seam = creaseLine(st, GOLD_HOT) }
	end
	local wall = {}
	for j = 1, 4 do
		wall[j] = { face = plate(st, if j % 2 == 0 then VALLEY else CORAL, if j % 2 == 0 then Enum.Material.SmoothPlastic else FOIL), top = creaseLine(st, GOLD_HOT), -- return 2: lit coral faces, dark valley faces
			haze = if not reduced then plate(st, VALLEY, Enum.Material.Glass) else nil }
	end
	local folds = {}
	for k = 1, 3 do
		folds[k] = { line = creaseLine(st, if k == 2 then CORE else GOLD_HOT), snapped = false }
	end
	local crest = {}
	for i = 1, (if reduced then 5 else 7) do
		crest[i] = { blade = spike(st, if i % 2 == 0 then CORAL else GOLD), tip = if not reduced then creaseLine(st, GOLD_HOT) else nil }
	end
	local light = castLight(st, GOLD, 26)
	local glitter = nil
	local fired, crested, landed = false, false, false
	local rollPos = origin
	st.perform = function(t, motion)
		local reach = smooth(window(t, st.windupAt, st.releaseAt))
		local press = smooth(window(t, backAt, endAt))
		local rec = smooth(window(t, endAt, st.tailUntil))
		pose(motion, "spine", rot(10, 0, 0), reach * (1 - rec))
		lift(motion, 0.6, reach * (1 - rec))
		pose(motion, "foreR", rot(60 - 90 * press, 0, -10), reach * (1 - rec))
		pose(motion, "foreL", rot(60 - 90 * press, 0, 10), reach * (1 - rec))
		pose(motion, "head", rot(-15, 0, 0), reach * (1 - rec))
		pose(motion, "tail", rot(20, 0, 0), reach * (1 - rec))
		motion.hidden = motion.hidden or (t > st.windupAt + 0.25 and t < endAt + 0.1)
	end
	addLayer(st, function(t)
		local camera = Workspace.CurrentCamera
		local camPos = camera and camera.CFrame.Position
		-- Wind-up: the roll forms at the source and rolls to the lane start.
		local form = smooth(window(t, st.windupAt, st.windupAt + 0.3))
		local src = formSource(st)
		local pass1 = window(t, at, backAt)
		local front1 = length * pass1
		local rollD = (4.2 - 2.8 * pass1) * form * (1 - window(t, backAt, backAt + 0.05))
		if t < at then
			local k = smooth(window(t, st.windupAt + 0.15, st.releaseAt))
			rollPos = src:Lerp(origin + dir * 2 + UP * 2.1, k)
		else
			rollPos = origin + dir * (2 + front1) + UP * (rollD * 0.5)
		end
		local rollLen = width * (0.35 + 0.65 * form)
		local rcf = CFrame.fromMatrix(rollPos, right, UP) * CFrame.Angles((t - st.windupAt) * 10, 0, 0)
		setPlate(roll, rcf, rollLen, rollD, rollD, if rollD < 0.1 then 1 else 0)
		setPlate(rollIn, rcf, rollLen + 0.3, rollD * 0.6, rollD * 0.6, if rollD < 0.1 then 1 else 0)
		setLine(rollEdge, rollPos + dir * rollD * 0.5 - right * rollLen * 0.5 + UP * (rollD * 0.1), rollPos + dir * rollD * 0.5 + right * rollLen * 0.5 + UP * (rollD * 0.1), 0.45, if rollD < 0.1 then 1 else 0)
		stamp(st, "roll", rollD)
		if not glitter and t >= at then
			glitter = sburst(st, "FoilGlint", { at = function()
				return cameraFacing(rollPos + UP * 2)
			end, size = 22, loopFor = math.max(0.3, backAt - t), color = TINT_GOLD })
		end
		if not fired and t >= at then
			fired = true
			cue("SunfoldUnroll", st, origin)
			-- full4: the white SparkShower at contact was held as the E peak (unreadable streaks); removed
		end
		-- Pass 2: the wall position runs back from the far end.
		local pass2 = window(t, backAt, endAt)
		local wallAlong = length * (1 - pass2)
		local tail = window(t, endAt, st.tailUntil)
		-- The carpet: laid behind the pass 1 front; folded into the wall beyond the pass 2 front.
		local segLen = length / segs
		for i, c in carpet do
			local s0 = (i - 1) * segLen
			local laid = math.clamp(front1 - s0, 0, segLen)
			local beyond = t >= backAt and s0 + segLen * 0.5 > wallAlong
			-- J7: during pass 1 the sheet is thin translucent foil; it goes taut and solid as the far end folds up, so the
			-- held frame is the folding wall, not the unrolling carpet
			local taut = 0.75 * (1 - window(t, backAt - 0.05, backAt + 0.1))
			local tr = if laid < 0.2 or beyond then 1 else math.min(1, 0.05 + taut + 0.95 * tail)
			-- return 2: the carpet lies creased like shingles (each panel's far edge lifted along its crease), so the 26-wide
			-- sheet shows more face to the follow camera and reads as folded foil.
			local lift = 1.8 * (laid / segLen)
			local mid = origin + dir * (s0 + laid * 0.5)
			setPlate(c.face, CFrame.lookAlong(mid + UP * (0.18 + lift * 0.5), dir) * CFrame.Angles(math.atan2(lift, math.max(laid, 0.1)), 0, 0), width, 0.25, math.sqrt(laid * laid + lift * lift), tr)
			if c.seam then
				local a = origin + dir * (s0 + laid) + UP * (0.35 + lift)
				setLine(c.seam, a - right * width * 0.5, a + right * width * 0.5, 0.5, if tr >= 1 then 1 else math.max(0.1, tr))
			end
		end
		stamp(st, "carpet", front1 * (1 - tail))
		-- The wall: a folding screen across the lane (four panels in a plan-view zigzag, three vertical giant creases
		-- between them, white-hot centre crease), rising one panel after another at the pass 2 front and leaning toward
		-- the caster as it presses. Studio r02: three panels stacked along the lane read as one flat slab from behind.
		local near = if camPos then flat(origin + dir * wallAlong - camPos).Magnitude else 99
		-- return 2: the wall stands full in the far half and folds down flat between 44 and 26 studs from the caster, so the
		-- held frame is the zigzag mid-lane and never a screen over the caster (stands to 30, flat by 18).
		local foldDown = clamp01((near - 8) / 9) * clamp01((wallAlong - 18) / 12)
		local peak = 0
		local zz = 4.2 -- a deeper plan zigzag so the three creases read
		local lean = rad(10)
		local wup = (UP * math.cos(lean) - dir * math.sin(lean)).Unit
		local baseC = origin + dir * wallAlong
		local verts = {}
		for k = 0, 4 do
			verts[k] = baseC + right * (-width * 0.5 + k * width / 4) + dir * (if k % 2 == 0 then zz else -zz)
		end
		local hs = {}
		for j, wseg in wall do
			local rise = easeOut(window(t, backAt + (j - 1) * 0.02, backAt + (j - 1) * 0.02 + 0.09), 2) -- up by about 63 studs out
			local h = E_WALL * rise * (1 - window(t, endAt - 0.05, endAt + 0.2)) * (if t >= backAt then foldDown else 0)
			hs[j] = h
			local a, b = verts[j - 1], verts[j]
			local x = (b - a).Unit
			local cf = CFrame.fromMatrix((a + b) * 0.5 + wup * (h * 0.5), x, wup)
			local tr = if h < 0.2 then 1 else 0.02 + 0.98 * tail
			setPlate(wseg.face, cf, (b - a).Magnitude, h, 0.5, tr)
			setLine(wseg.top, a + wup * h, b + wup * h, 0.5, tr)
			if wseg.haze then
				-- the haze sits behind the face as seen from the camera (r01: in front, the wall read dark brown)
				local zoff = if camPos and (camPos - cf.Position):Dot(cf.LookVector) > 0 then 1.2 else -1.2
				setPlate(wseg.haze, cf * CFrame.new(0, 0.6, zoff), (b - a).Magnitude * 1.06, h * 1.08, 0.3, if h < 0.2 then 1 else 0.45 + 0.55 * tail)
			end
			peak = math.max(peak, h)
		end
		for k, fd in folds do
			local h = math.min(hs[k] or 0, hs[k + 1] or 0)
			local tr = if h < 0.2 then 1 else 0.02 + 0.98 * tail
			setLine(fd.line, verts[k] + UP * 0.1, verts[k] + wup * h, if k == 2 then 1.3 else 0.8, tr) -- r08: brighter creases so the brightest 5% sit on the wall
			if h > E_WALL * 0.5 and not fd.snapped then
				fd.snapped = true
				snap(st, verts[k] + wup * (h * 0.6), 24, 0.55, TINT)
			end
		end
		stamp(st, "wall", peak)
		-- The crest: a gold half-sun of pleats opening over the wall's top after the third crease.
		local open = easeOut(window(t, backAt + 0.1, backAt + 0.2), 2) * (1 - window(t, endAt - 0.05, endAt + 0.15))
		local topC = verts[2] + wup * peak
		for i, c in crest do
			local u = if #crest > 1 then (i - 1) / (#crest - 1) - 0.5 else 0
			local a = rad(u * 120) -- inside the lane in plan
			local d = (UP * math.cos(a) + right * math.sin(a)).Unit
			local len = E_CREST * open * foldDown * (0.75 + 0.25 * (1 - math.abs(u) * 2))
			local tr = if len < 0.2 then 1 else tail
			setSpike(c.blade, topC, d, len, 3.8, tr)
			if c.tip then
				setLine(c.tip, topC + d * len * 0.55, topC + d * len, 0.4, tr)
			end
		end
		stamp(st, "crest", (peak + E_CREST * open) * (1 - tail))
		if not crested and open > 0.5 then
			crested = true
			cue("SunfoldCrest", st, topC)
			burst(st, "Energy", "Starburst", { at = cameraFacing(topC + UP * 4), size = 12, lifetime = 0.25, color = TINT_GOLD })
		end
		moveLight(light, if t >= backAt then topC + UP * 3 else rollPos + UP * 3, (if t >= backAt then 1.4 else 0.8) * form * (1 - tail))
		if not landed and t >= endAt then
			landed = true
			local stack = origin + dir * 4
			cue("SunfoldPress", st, stack)
			dust(st, stack + UP * 3, 22, 1.2)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(stack + UP * 0.3), size = 22, lifetime = 0.6, color = TINT_FLOOR, passes = { "dark" } }) -- dark only: r04 the emissive pass drew a bright red floor disc
		end
		return t < st.tailUntil
	end)
	addLayer(st, shadowRing(st, origin + dir * (length * 0.5), 6, width * 0.7, endAt, endAt + 0.8))
end

-- ── F · Reverse crease (BLINK, D-S at the blink's end) ─────────────────────────────────────────────────────────────
-- The form folds flat into a coral sheet on the floor and slides as a crease hump to the destination; at release an
-- origami spiked star 14 tall pops out of the floor under the enemies, a ring of short pleat spikes at the disc edge.
function Moves.F(st)
	local fp = st.footprint or {}
	local dest = typeof(fp.origin) == "Vector3" and fp.origin or (st.origin or Vector3.zero)
	local start = typeof(st.origin) == "Vector3" and st.origin or dest
	local radius = fp.radius or 16
	local reduced = st.quality == "Reduced"
	local r0 = st.releaseAt
	local sheet = plate(st, CORAL)
	local creaseA = creaseLine(st, GOLD_HOT)
	local creaseB = creaseLine(st, GOLD_HOT)
	local hump = plate(st, VALLEY, Enum.Material.SmoothPlastic)
	local humpTop = creaseLine(st, GOLD_HOT)
	local rays = {}
	-- return 4: coral Foil spike faces; GOLD_HOT only on the crease lines up each spike and at the tips.
	local rayLines = {}
	for i = 1, (if reduced then 4 else 6) do
		rays[i] = spike(st, CORAL_DEEP)
		rayLines[i] = if not reduced or i % 2 == 1 then creaseLine(st, GOLD_HOT) else nil
	end
	local uprights = { spike(st, CORAL), spike(st, CORAL_DEEP), spike(st, CORAL_DEEP) }
	local upLines = { creaseLine(st, GOLD_HOT), creaseLine(st, GOLD_HOT), creaseLine(st, GOLD_HOT) }
	local rim = {}
	for i = 1, (if reduced then 5 else 6) do
		rim[i] = spike(st, if i % 2 == 0 then VALLEY else CORAL_DEEP)
	end
	local ring = mesh(st, "RingWall", { material = Enum.Material.SmoothPlastic, color = VALLEY, outline = false, size = Vector3.one, cframe = PARK })
	local light = castLight(st, CORAL, 10) -- r03: range 16 washed the floor (cover 0.53)
	local glitter = nil
	local fired = false
	local toward = unitFlat(dest - start, st.direction)
	local side = Vector3.new(-toward.Z, 0, toward.X)
	st.perform = function(t, motion)
		local flatten = smooth(window(t, st.windupAt, st.windupAt + 0.15))
		local pop = smooth(window(t, r0 + 0.2, r0 + 0.35)) * (1 - smooth(window(t, r0 + 0.45, st.tailUntil)))
		lift(motion, -1.4, flatten * (1 - smooth(window(t, r0, r0 + 0.05))))
		pose(motion, "spine", rot(-10, 0, 0), flatten)
		spread(motion, 5, 60, flatten)
		motion.hidden = motion.hidden or (t > st.windupAt + 0.12 and t < r0 + 0.22)
		pose(motion, "spine", rot(25, 0, 0), pop)
		pose(motion, "head", rot(30, 0, 0), pop)
		spread(motion, 0, 35, pop)
	end
	addLayer(st, function(t)
		-- Wind-up: the flat sheet at the start, then the crease hump sliding under the floor to the destination.
		local fold = smooth(window(t, st.windupAt, st.windupAt + 0.12))
		local slide = smooth(window(t, st.windupAt + 0.12, r0))
		local gone = window(t, st.windupAt + 0.14, st.windupAt + 0.2)
		local sheetPos = start + UP * 0.25
		setPlate(sheet, CFrame.lookAlong(sheetPos, toward), 5.5 * fold, 0.3, 5.5 * fold, math.max(1 - fold * 3, gone))
		setLine(creaseA, sheetPos + (toward + side) * 2.6 * fold + UP * 0.2, sheetPos - (toward + side) * 2.6 * fold + UP * 0.2, 0.3, math.max(1 - fold * 3, gone))
		setLine(creaseB, sheetPos + (toward - side) * 2.6 * fold + UP * 0.2, sheetPos - (toward - side) * 2.6 * fold + UP * 0.2, 0.3, math.max(1 - fold * 3, gone))
		local humpPos = start:Lerp(dest, slide)
		local under = t > st.windupAt + 0.12 and t < r0 + 0.02
		setPlate(hump, CFrame.lookAlong(humpPos + UP * 0.35, toward) * CFrame.Angles(rad(8), 0, 0), 5, 0.7, 3.2, if under then 0.05 else 1)
		setLine(humpTop, humpPos + UP * 0.75 - side * 2.5, humpPos + UP * 0.75 + side * 2.5, 0.35, if under then 0.1 else 1)
		stamp(st, "slide", if under then 5 else 0)
		if under and not glitter then
			glitter = sburst(st, "FoilGlint", { at = function()
				return cameraFacing(humpPos + UP * 1.5)
			end, size = 9, loopFor = math.max(0.2, r0 - t), color = TINT_GOLD })
		end
		if t < r0 - 0.02 then
			return true
		end
		local k = easeOut(window(t, r0 - 0.02, r0 + 0.08), 2.2)
		local fade = window(t, r0 + 0.3, st.tailUntil)
		local grow = k * (1 - 0.35 * fade)
		local tr = fade ^ 1.3
		for i, h in rays do
			local a = (i - 1) / #rays * 2 * math.pi + 0.5
			local out = Vector3.new(math.cos(a), 0, math.sin(a))
			local d = (out + UP * 0.45).Unit
			setSpike(h, dest + UP * 0.5, d, 8.5 * grow, 1.9, tr)
			if rayLines[i] then
				setLine(rayLines[i], dest + UP * 0.5 + d * 1.5 + UP * 0.6, dest + UP * 0.5 + d * (8.1 * grow) + UP * 0.1, 0.28, if grow < 0.1 then 1 else tr)
			end
		end
		local upDirs = { UP, (UP + side * 0.38).Unit, (UP - side * 0.38).Unit }
		local upLens = { 14, 11, 11 }
		local upW = { 2.8, 2.2, 2.2 }
		for j, h in uprights do
			local len = upLens[j] * grow
			setSpike(h, dest, upDirs[j], len, upW[j], tr)
			-- the crease line runs up the face toward the camera, ending in a gold tip
			local cam = Workspace.CurrentCamera
			local toCam = if cam then unitFlat(cam.CFrame.Position - dest, -toward) else -toward
			setLine(upLines[j], dest + upDirs[j] * 1 + toCam * (upW[j] * 0.3), dest + upDirs[j] * (len * 0.97), 0.32, if grow < 0.1 then 1 else tr)
		end
		stamp(st, "star", 14 * grow * (1 - fade))
		local rk = easeOut(window(t, r0 - 0.02, r0 + 0.06), 2)
		local cam = Workspace.CurrentCamera
		local camPos = cam and cam.CFrame.Position
		for i, h in rim do
			local a = (i - 1) / #rim * 2 * math.pi
			local out = Vector3.new(math.cos(a), 0, math.sin(a))
			local base = dest + out * (radius - 1.2)
			-- rim spikes inside 16 studs of the camera are left out (r01: near spikes filled the frame, cover 0.45)
			local near = camPos ~= nil and flat(base - camPos).Magnitude < 22
			setSpike(h, base, (UP - out * 0.25).Unit, 5 * rk * (1 - 0.5 * fade), 1.8, if near then 1 else tr)
		end
		if ring then
			local r = 3 + (radius - 3) * rk
			ring:SetSize(Vector3.new(2 * r, 0.6 * (1 - 0.6 * fade), 2 * r))
			ring:PivotTo(CFrame.new(dest + UP * 0.1))
			ring:SetTransparency(0.4 + 0.6 * window(t, r0 + 0.15, r0 + 0.45)) -- r05: lighter edge ring (cover 0.33-0.41 after the light)
			stamp(st, "starRing", r * (1 - fade))
		end
		moveLight(light, dest + UP * 8, 0.3 * k * (1 - fade))
		if not fired then
			fired = true
			cue("ReverseCreasePop", st, dest)
			snap(st, dest + UP * 7, 14, 0.5) -- w02: a 22 glow drew a pale disc round the star
			dust(st, dest + UP * 3, 16, 1.0)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(dest + UP * 0.3), size = radius * 2, lifetime = 0.5, color = TINT_FLOOR, passes = { "dark" } }) -- dark only: r04 the emissive pass drew a bright red floor disc
			-- full4: the white Starburst at the tip read as a white ball over the star; removed
		end
		return t < st.tailUntil
	end)
end

-- ── R · Concertina (FISSURE, L-M: pleat sweep, then snap flat with Launch) ────────────────────────────────────────
-- The form folds into an origami crane 18 tall over the lane start (8 ahead of the caster, wings in a raised V); its
-- wingbeat at release sends seven accordion pleats (foil tents across the 20-wide lane, 8 rising to 14 tall down the
-- lane so the near ones never wall the camera) up in sequence on the server front; at part 2 they snap flat.
-- Studio r01-r03: a hovering crane is not floor-supported, so the gate measured only the 14-stud pleats. The crane now
-- stands on the lane's right edge (body on the floor, neck to about 18, wings in a raised V to about 24).
local R_CRANE = 2.6 -- studs: the crane body's centre over the floor
local R_TALL = { 7.5, 10.5, 13, 14.5, 16, 17.5, 19 } -- full4: an 11-tall ridge 8 out read as a box -- w03: the row from the follow camera, each top over the last
local R_SCALE = 0.75 -- return 3: a small folded crane beside the caster (the hook's form), wings up, never a V of blades

local function newCrane(st)
	local reduced = st.quality == "Reduced"
	return {
		body = plate(st, GOLD),
		wings = { plate(st, CORAL), plate(st, CORAL) },
		wingTips = { plate(st, CORAL_DEEP), plate(st, CORAL_DEEP) },
		edges = { creaseLine(st, GOLD_HOT), creaseLine(st, GOLD_HOT) },
		hazes = if reduced then {} else { plate(st, VALLEY, Enum.Material.Glass), plate(st, VALLEY, Enum.Material.Glass) },
		neck = spike(st, GOLD),
		head = spike(st, CORAL),
		tail = spike(st, GOLD),
	}
end

-- raise: wing angle above horizontal (degrees); F: crane frame (-Z forward, +Y up).
local function poseCrane(crane, F, raise, scale, transparency)
	local tr = transparency
	setPlate(crane.body, F * CFrame.Angles(0, 0, rad(45)), 3.2 * scale, 3.2 * scale, 6 * scale, tr)
	for s = 1, 2 do
		local sign = if s == 1 then 1 else -1
		local a = rad(raise)
		local out = (F.RightVector * sign * math.cos(a) + F.UpVector * math.sin(a)).Unit
		local root = F.Position + F.RightVector * sign * 1.2 * scale
		local inner = 6 * scale
		local outer = 5.5 * scale
		local mid = root + out * (inner * 0.5)
		local x = out * sign
		local z = F.LookVector * -1
		local y = z:Cross(x).Unit
		local cf = CFrame.fromMatrix(mid, x, y, z)
		setPlate(crane.wings[s], cf, inner, 0.25, 6.5 * scale, tr)
		-- the wing tip bends up 25 degrees more (a folded crease)
		local a2 = rad(raise + 25)
		local out2 = (F.RightVector * sign * math.cos(a2) + F.UpVector * math.sin(a2)).Unit
		local tipRoot = root + out * inner
		local x2 = out2 * sign
		local y2 = z:Cross(x2).Unit
		setPlate(crane.wingTips[s], CFrame.fromMatrix(tipRoot + out2 * (outer * 0.5), x2, y2, z), outer, 0.25, 4.2 * scale, tr)
		setLine(crane.edges[s], root - F.LookVector * 3 * scale, tipRoot + out2 * outer - F.LookVector * 1.4 * scale, 0.45 * scale, tr)
		if crane.hazes[s] then
			setPlate(crane.hazes[s], cf * CFrame.new(0, 0.5, 0.9), inner * 1.02, 0.2, 6 * scale, math.min(1, 0.5 + tr * 0.5))
		end
	end
	setSpike(crane.neck, F.Position - F.LookVector * 2.5 * scale, (F.UpVector * 0.85 - F.LookVector * 0.5).Unit, 7 * scale, 1.1 * scale, tr)
	local headBase = F.Position - F.LookVector * 2.5 * scale + (F.UpVector * 0.85 - F.LookVector * 0.5).Unit * 7 * scale
	setSpike(crane.head, headBase, (-F.LookVector * 0.8 - F.UpVector * 0.6).Unit, 2.4 * scale, 0.9 * scale, tr)
	setSpike(crane.tail, F.Position + F.LookVector * 2.5 * scale, (F.UpVector * 0.75 + F.LookVector * 0.65).Unit, 6 * scale, 1.2 * scale, tr)
end

function Moves.R(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local partsFp = fp.parts or {}
	local laneFp = partsFp[1] or fp
	local length = laneFp.length or 70
	local width = laneFp.width or 20
	if typeof(laneFp.origin) == "Vector3" then
		origin = laneFp.origin
	end
	if typeof(laneFp.direction) == "Vector3" then
		dir = unitFlat(laneFp.direction, dir)
		right = rightOf(dir)
	end
	local reduced = st.quality == "Reduced"
	local r0 = st.releaseAt
	local at1 = partAt(st, 1)
	local p1 = st.parts[1]
	local dur = (type(p1) == "table" and type(p1.sweep) == "table" and p1.sweep.duration) or 0.35
	local snapAt = partAt(st, 2)
	-- w08: even folded small, the crane's wings read as the V blades return 3 named; the R form is now the pleated lane
	-- itself (the pet folds into the concertina), so no crane is drawn
	local crane = nil
	-- return 3: six zigzag pleat ridges standing ACROSS the lane, 9 near to 17 far (14 mid-row; the far ones hold the R slot
	-- height 16 and each top shows over the one before), rising near to far on the server front, coral faces with dark valleys; then the snap flat with the Launch.
	local n = 7
	local ridges = {}
	for i = 1, n do
		-- w02: straight ridges read as a staircase; each ridge now zigzags in plan across the lane (four faces, lit coral and
		-- dark valley alternating, a gold crease along each top), like E's wall but low and in a row.
		local faces, tops = {}, {}
		for k = 1, 4 do
			local lit = (k + i) % 2 == 0
			faces[k] = plate(st, if lit then CORAL else VALLEY, if lit then FOIL else Enum.Material.SmoothPlastic)
			tops[k] = if not reduced or lit then creaseLine(st, GOLD_HOT) else nil
		end
		ridges[i] = { faces = faces, tops = tops, b = plate(st, CORAL_DEEP),
			valley = if not reduced then plate(st, VALLEY, Enum.Material.SmoothPlastic) else nil,
			along = 11 + (i - 1) * ((length - 15) / (n - 1)), tall = R_TALL[i] or 17, lit = false } -- w01: a 14-tall near ridge hid the row; low near ridges, each top above the last
	end
	local light = castLight(st, GOLD, 22)
	local snapped, beat = false, false
	st.perform = function(t, motion)
		local rear = smooth(window(t, st.windupAt, r0 - 0.05))
		local slam = smooth(window(t, r0 - 0.05, r0 + 0.08))
		local rec = smooth(window(t, r0 + 0.3, st.tailUntil))
		pose(motion, "spine", rot(25, 0, 0), rear * (1 - slam))
		pose(motion, "foreR", rot(70, 0, -15), rear * (1 - slam))
		pose(motion, "foreL", rot(70, 0, 15), rear * (1 - slam))
		pose(motion, "head", rot(20, 0, 0), rear * (1 - slam))
		pose(motion, "spine", rot(-12, 0, 0), slam * (1 - rec))
		pose(motion, "foreR", rot(-30, 0, -20), slam * (1 - rec))
		pose(motion, "foreL", rot(-30, 0, 20), slam * (1 - rec))
		pose(motion, "tail", rot(30, 0, 0), rear)
		motion.hidden = motion.hidden or (t > st.windupAt + 0.15 and t < snapAt + 0.25)
	end
	addLayer(st, function(t)
		-- The crane: folds up from the source and hovers over the lane start; wings raised, then the beat at release.
		local form = smooth(window(t, st.windupAt, st.windupAt + 0.3))
		local beatK = smooth(window(t, r0 - 0.06, r0 + 0.06))
		local gone = window(t, snapAt + 0.05, snapAt + 0.4)
		local src = formSource(st)
		local hover = origin + dir * 5 + right * 4 + UP * R_CRANE -- w07: at dir*1 the crane's tail drew behind the lane start (law 10 p95 0.21) -- beside the caster, inside the lane, never between camera and lane
		local pos = src:Lerp(hover, form)
		local F = CFrame.lookAlong(pos, dir) * CFrame.Angles(rad(8), 0, 0)
		local raise = 80 - 12 * beatK + 12 * smooth(window(t, r0 + 0.06, r0 + 0.2)) -- folded wings held up (w01: 42 deg still read as a V); one small beat
		if crane then
			poseCrane(crane, F, raise, (0.4 + 0.6 * form) * R_SCALE, if form < 0.05 then 1 else gone ^ 1.2)
		end
		-- the crane's true top: the neck tip (about 7.4 x scale over the body) or the raised wing tips, whichever is higher
		local sc = (0.4 + 0.6 * form) * R_SCALE
		local wingTop = sc * (6 * math.sin(rad(raise)) + 5.5 * math.sin(rad(raise + 25)))
		stamp(st, "crane", if crane then (R_CRANE + math.max(sc * 6.5, wingTop)) * form * (1 - gone) else 0)
		moveLight(light, origin + dir * math.max(10, length * window(t, at1, at1 + dur)) + UP * 9, 1.1 * form * (1 - gone))
		if not beat and t >= r0 then
			beat = true
			cue("CraneBeat", st, pos)
			glint(st, origin + dir * 14 + UP * 4, 7, 0.45) -- w04: a 20-wide glint and a speed cone at the crane out-covered the pleat row
		end
		-- The pleats: each rises as the server front reaches it, then snaps flat at part 2.
		local front = length * window(t, at1, at1 + dur)
		local flatK = easeOut(window(t, snapAt - 0.02, snapAt + 0.08), 2)
		local tail = window(t, snapAt + 0.1, st.tailUntil)
		local peak = 0
		for i, rd in ridges do
			local rise = if t >= at1 and front >= rd.along - 4 then easeOut(clamp01((t - (at1 + dur * math.max(0, rd.along - 4) / length)) / 0.1), 2) else 0
			local h = rd.tall * rise * (1 - 0.96 * flatK)
			local b = 2.2 -- w09: steeper near faces show more of the pleat to the follow camera; tents with a dark valley between (r02: touching tents read as one slab)
			local base = origin + dir * rd.along
			local tr = if h < 0.15 then 1 else 0.02 + 0.98 * tail
			local topPos = base + UP * h
			local rw = width - 1 -- full4: crease-line ends drew 0.21 outside the lane (law 10)
			do -- the back face (one plate)
				local foot = base + dir * b
				local up = (topPos - foot)
				local y = if up.Magnitude > 1e-3 then up.Unit else UP
				setPlate(rd.b, CFrame.fromMatrix((foot + topPos) * 0.5, right, y), rw, up.Magnitude, 0.35, tr)
			end
			local zz = 3
			local rise3 = UP * h + dir * b -- foot to ridge top
			local y = if rise3.Magnitude > 1e-3 then rise3.Unit else UP
			for k, p in rd.faces do
				local va = base + right * (-rw * 0.5 + (k - 1) * rw / 4) + dir * (if k % 2 == 1 then zz else -zz)
				local vb = base + right * (-rw * 0.5 + k * rw / 4) + dir * (if k % 2 == 1 then -zz else zz)
				local seg = vb - va
				local x = seg - y * seg:Dot(y)
				x = if x.Magnitude > 1e-3 then x.Unit else right
				local mid = (va + vb) * 0.5 - dir * b + rise3 * 0.5
				setPlate(p, CFrame.fromMatrix(mid, x, y), seg.Magnitude, rise3.Magnitude, 0.35, tr)
				if rd.tops[k] then
					setLine(rd.tops[k], va - dir * b + rise3, vb - dir * b + rise3, 0.5, tr)
				end
			end
			if rd.valley then
				setPlate(rd.valley, CFrame.lookAlong(base - dir * (b + 1.6) + UP * 0.12, dir), rw, 0.2, 3.2, if h < 0.15 then 1 else 0.1 + 0.9 * tail)
			end
			if rise > 0 and not rd.lit then
				rd.lit = true
				if not reduced or i % 2 == 1 then
					glint(st, topPos + UP * 2, 12, 0.5)
				end
			end
			peak = math.max(peak, h)
		end
		stamp(st, "pleats", peak)
		if not snapped and t >= snapAt then
			snapped = true
			cue("ConcertinaSnap", st, origin + dir * length * 0.5)
			for i = 2, n, (if reduced then 3 else 2) do
				snap(st, origin + dir * ridges[i].along + UP * 3, 24, 0.5)
			end
			dust(st, origin + dir * length * 0.55 + UP * 3, 30, 1.2)
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(origin + dir * length * 0.5 + UP * 0.3), size = length * 0.9, lifetime = 0.7, color = TINT_FLOOR, passes = { "dark" } }) -- dark only: r04 the emissive pass drew a bright red floor disc
		end
		return t < st.tailUntil
	end)
	addLayer(st, shadowRing(st, origin + dir * (length * 0.5), 5, width * 0.8, snapAt, snapAt + 0.8))
end

-- ── Q set piece: the sheet blots out the sky (warm coral dusk), one per client ───────────────────────────────────
-- Lighting goes through the shared SkySetPiece arbiter (batch 4 merged-copy check 5): the base is captured once for every
-- overlapping sky cast and restored when the last one ends.
local SkySetPiece = optional(controllers, "SkySetPiece")
local ashSky = nil

local function acquireSky(st, center)
	if ashSky and not ashSky.done then
		if st.tailUntil > ashSky.untilAt then
			ashSky.untilAt = st.tailUntil
		end
		return ashSky
	end
	local sk = { center = center, startAt = st.windupAt + 0.55, fullAt = st.windupAt + 1.5, untilAt = st.tailUntil,
		reduced = st.quality == "Reduced" }
	if not SkySetPiece then
		return nil
	end
	local piece = SkySetPiece.Push("L14")
	sk.piece = piece
	if piece:Base("Atmosphere", "Color") ~= nil then
		local function base(key)
			return piece:Base("Atmosphere", key)
		end
		sk.atmo = { Color = base("Color"), Decay = base("Decay"), Haze = base("Haze"), Glare = base("Glare"),
			Density = base("Density") }
	end
	ashSky = sk
	return sk
end

local function endSky(sk)
	if sk.done then
		return
	end
	sk.done = true
	if sk.piece then
		sk.piece:Pop() -- the grade and the Atmosphere return to base once no other sky cast holds them
	end
	if ashSky == sk then
		ashSky = nil
	end
end

local function stepSky(now)
	local sk = ashSky
	if not sk then
		return
	end
	if now > sk.untilAt + 0.05 then
		endSky(sk)
		return
	end
	local on = smooth(window(now, sk.startAt, sk.fullAt))
	local off = smooth(window(now, sk.untilAt - 0.8, sk.untilAt))
	local camera = Workspace.CurrentCamera
	local d = if camera then (camera.CFrame.Position - sk.center).Magnitude else 0
	local near = 1 - clamp01((d - 110) / 60)
	local amount = math.min(on, 1 - off) * near
	sk.amount = amount
	-- The sheet blots out the sky: a warm coral dusk under the blanket; the Foil sun keeps its coral and gold.
	local a = sk.atmo
	sk.piece:Set({
		ColorCorrection = { Saturation = 0.06 * amount,
			Brightness = (if sk.reduced then -0.05 else -0.12) * amount,
			Contrast = 0.1 * amount, TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(255, 226, 214), amount) },
		Atmosphere = a and {
			Color = a.Color:Lerp(Color3.fromRGB(206, 146, 128), amount),
			Decay = a.Decay:Lerp(Color3.fromRGB(112, 60, 50), amount),
			Haze = a.Haze + (1.8 - a.Haze) * amount,
			Glare = a.Glare + (0 - a.Glare) * amount,
			Density = a.Density + (math.max(a.Density, 0.3) - a.Density) * amount,
		} or nil,
	})
end

-- Q · Uncreased sun (STAMP, MULTI: D-L x1.15 slam + D-XL flash at the target). Timeline in the PROGRESS Decisions.
local Q_RISE = 40 -- studs: the sheet unfolds this high over the target (roster: it leaps 40 studs)
local Q_SHEET = 70 -- studs across (roster)
local Q_SUN_R = 34 -- studs: the origami sun's radius (68 across; r06: 60 lost the peak to the slam frame)
local Q_SUN_Y = 17 -- studs: the sun's centre over the floor; a rising sun, its lowest pleats under the field
local Q_SUN_FWD = 55 -- studs past the target along the cast direction (Studio r01-r03: nearer, the follow camera cut the centre off)
local Q_SUN_TILT = 40 -- degrees the sun leans back from the camera (top = 17 + 43 cos 40 = 50 with the rim rays: 45+)
local Q_SHADOW = Color3.fromRGB(104, 38, 38) -- folded sun valley faces: deep coral-brown crease shadow
local Q_FLASH = 1.6 -- seconds after the slam: part 2 (the flash); the sun is held before it
-- The foil form streaks up from the source to Q_RISE over the target and unfolds into a round sheet 70 across (sector
-- plates, coral and deep coral, gold crease lines on the seams) that drifts down like a blanket over the field while
-- the sky dims; it hits flat on the server's first part (metallic slam). Then the same plates crease themselves up into an
-- upright origami sun 50 across facing the camera (fan-folded sectors, gold crease lines, gold rim rays, a white-hot
-- centre, a deep coral-brown haze disc behind), held until part 2, when it reflects one blinding flash outward (gold
-- floor rays to the D-XL edge, SunFlare) and crumples over the tail.
function Moves.Q(st)
	local fp = st.footprint or {}
	local partsFp = fp.parts or {}
	local slamFp = partsFp[1] or {}
	local flashFp = partsFp[2] or {}
	local center = typeof(slamFp.origin) == "Vector3" and slamFp.origin or (st.origin or Vector3.zero)
	local slamR = slamFp.radius or 34.5
	local flashR = flashFp.radius or 40
	local reduced = st.quality == "Reduced"
	local w0 = st.windupAt
	local slamAt = partAt(st, 1)
	local flashAt = partAt(st, 2)
	if flashAt <= slamAt then
		flashAt = slamAt + Q_FLASH
	end
	local riseEnd = w0 + 0.55
	local openEnd = w0 + 0.9
	local foldAt, foldEnd = slamAt + 0.03, slamAt + 0.6 -- r05: the sheet lying flat after the slam out-covered the sun; it lifts at once
	local sheetR = Q_SHEET * 0.5
	local _, dir, right = frameOf(st)
	acquireSky(st, center)
	-- The sun's frame: centre past the target, its face toward the camera (never end-on).
	local sunC = center + dir * Q_SUN_FWD + UP * Q_SUN_Y
	local function sunFrame()
		if not st.sunF then
			local n = towardCamera(sunC)
			local x = UP:Cross(n).Unit
			st.sunF = CFrame.fromMatrix(sunC, x, UP) * CFrame.Angles(rad(-Q_SUN_TILT), 0, 0)
		end
		return st.sunF
	end
	-- Sector plates: an inner ring and an outer ring.
	local plates = {}
	local inner = if reduced then 8 else 12
	local outer = if reduced then 12 else 24
	for i = 1, inner do
		table.insert(plates, { a = (i - 0.5) / inner * 2 * math.pi, r0 = 0, r1 = sheetR * 0.5, w = 2 * math.pi * sheetR * 0.5 / inner * 0.95,
			p = plate(st, if i % 2 == 0 then CORAL_DEEP else CORAL), alt = i % 2 })
	end
	for i = 1, outer do
		table.insert(plates, { a = (i - 0.5) / outer * 2 * math.pi, r0 = sheetR * 0.47, r1 = sheetR, w = 2 * math.pi * sheetR / outer * 0.82,
			p = plate(st, if i % 2 == 0 then CORAL_DEEP else CORAL), alt = i % 2 })
	end
	local seams = {}
	for i = 1, (if reduced then 6 else 12) do
		seams[i] = { a = (i - 1) / (if reduced then 6 else 12) * 2 * math.pi, l = creaseLine(st, GOLD_HOT) }
	end
	local heart = own(st, "Ball", CORE, Enum.Material.Neon, Vector3.one, "SphereShell")
	local haze = own(st, "Cylinder", VALLEY, Enum.Material.SmoothPlastic, Vector3.one, "lens")
	local shade = own(st, "Cylinder", VALLEY, Enum.Material.SmoothPlastic, Vector3.one, "lens")
	local ball = newBall(st)
	local rays = {}
	for i = 1, (if reduced then 6 else 12) do
		rays[i] = spike(st, if i % 2 == 0 then CORAL else GOLD)
	end
	local floorRays = {}
	for i = 1, (if reduced then 6 else 12) do
		floorRays[i] = creaseLine(st, GOLD_HOT)
	end
	local light = castLight(st, GOLD, 44)
	local trail, slammed, flashed, crumpled = nil, false, false, false
	local src0 = nil
	st.perform = function(t, motion)
		local crouch = smooth(window(t, w0, w0 + 0.2))
		local spring = smooth(window(t, w0 + 0.2, w0 + 0.35))
		pose(motion, "spine", rot(-20, 0, 0), crouch * (1 - spring))
		lift(motion, -0.8, crouch * (1 - spring))
		pose(motion, "spine", rot(30, 0, 0), spring)
		spread(motion, -40, 10, spring)
		motion.hidden = motion.hidden or (t > w0 + 0.3 and t < st.tailUntil - 0.3)
	end
	addLayer(st, function(t)
		src0 = src0 or formSource(st)
		local top = center + UP * Q_RISE
		-- a) The form rises (a gold foil ball with a glitter trail).
		if t < riseEnd + 0.05 then
			local k = easeOut(window(t, w0 + 0.1, riseEnd), 1.6)
			local pos = src0:Lerp(top, k)
			poseBall(ball, pos, 3.6 + 2 * k, (t - w0) * 12, if t < w0 + 0.1 then 1 else 0)
			st.qBall = pos
			if not trail and t >= w0 + 0.1 then
				trail = sburst(st, "FoilGlint", { at = function()
					return cameraFacing(st.qBall or top)
				end, size = 14, loopFor = 0.6, color = TINT_GOLD })
				cue("SunfoldRise", st, src0)
			end
			stamp(st, "formRise", Q_RISE * k)
		else
			poseBall(ball, top, 0, 0, 1)
		end
		-- b-c) Unfold at the top, then drift down like a blanket.
		local open = easeOut(window(t, riseEnd - 0.05, openEnd), 2)
		local drift = window(t, openEnd, slamAt)
		local height = if t < slamAt then 0.4 + (Q_RISE - 0.4) * (1 - drift ^ 1.7) else 0.4
		local flutter = (1 - drift) * 2.2 * (1 - window(t, slamAt - 0.1, slamAt))
		local fold = smooth(window(t, foldAt, foldEnd))
		local crumple = window(t, flashAt + 0.15, st.tailUntil)
		local SF = sunFrame()
		local scaleS = Q_SUN_R / sheetR
		local visible = t >= riseEnd - 0.05
		-- The near arc of the low sheet is culled in the camera's neighbourhood (no screen-filling sheet at the camera).
		local cam = Workspace.CurrentCamera
		local camPos = cam and cam.CFrame.Position
		local low = clamp01((Q_RISE * 0.6 - height) / (Q_RISE * 0.4)) * (1 - fold)
		for _, pl in plates do
			local rm = (pl.r0 + pl.r1) * 0.5 * (0.15 + 0.85 * open)
			local len = (pl.r1 - pl.r0) * (0.15 + 0.85 * open)
			local w = pl.w * (0.2 + 0.8 * open)
			local radial = dir * math.cos(pl.a) + right * math.sin(pl.a)
			local tangent = UP:Cross(radial).Unit
			local wave = math.sin(pl.a * 3 + (t - w0) * 5) * flutter + (rm / sheetR) * flutter * 0.6
			local flatPos = center + radial * rm + UP * (height + wave)
			local flatCF = CFrame.fromMatrix(flatPos, tangent, radial) * CFrame.Angles(0, rad((pl.alt - 0.5) * 6 * flutter), 0)
			local cf = flatCF
			if fold > 0 then
				local sr = SF.RightVector * math.cos(pl.a) + SF.UpVector * math.sin(pl.a)
				local st2 = SF.LookVector:Cross(sr).Unit
				local breathe = 1 + 0.03 * math.sin((t - foldEnd) * 4)
				local sunCF = CFrame.fromMatrix(SF.Position + sr * (rm * scaleS * breathe), st2, sr) * CFrame.Angles(0, rad(if pl.alt == 1 then 18 else -18), 0)
				cf = flatCF:Lerp(sunCF, fold)
			end
			if crumple > 0 then
				cf = cf + (UP * -12 * crumple ^ 1.5) + (cf.Position - SF.Position).Unit * 6 * crumple
				cf = cf * CFrame.Angles(crumple * 2.2, crumple * 1.4, 0)
			end
			local lenNow = len * (if fold > 0 then (1 - fold + fold * scaleS) else 1) * (1 - 0.6 * crumple)
			local cull = if camPos and low > 0 then (1 - clamp01((flat(flatPos - camPos).Magnitude - 20) / 16)) * low else 0
			if pl.alt == 0 and pl.p then
				-- the fan-fold's valley faces turn crease-shadow dark as it folds (the Q's dark value layer; neighbour board)
				pl.p.Color = CORAL_DEEP:Lerp(Q_SHADOW, fold)
			end
			setPlate(pl.p, cf, w * (1 - fold + fold * scaleS * 1.05) * (1 - 0.5 * crumple), lenNow, 0.35, if visible then math.max(crumple ^ 1.2, cull) else 1)
		end
		stamp(st, "sheet", if t < slamAt then Q_SHEET * open else 0)
		-- The crease seams: gold lines along every other sector, on the sheet, then on the sun.
		for _, s in seams do
			local radial = dir * math.cos(s.a) + right * math.sin(s.a)
			local a = center + UP * (height + 0.3)
			local b = a + radial * sheetR * open
			if fold > 0 then
				local sr = SF.RightVector * math.cos(s.a) + SF.UpVector * math.sin(s.a)
				a = a:Lerp(SF.Position + SF.LookVector * 0.6, fold)
				b = b:Lerp(SF.Position + SF.LookVector * 0.6 + sr * Q_SUN_R, fold)
			end
			setLine(s.l, a, b, if fold > 0.5 then 0.55 else 0.4, if visible then math.max(0.05, crumple * 1.3) else 1)
		end
		-- The floor shadow under the descending sheet (palette dark, alpha): grows as the sheet comes down.
		if shade then
			local k = window(t, openEnd, slamAt)
			local r = sheetR * (0.35 + 0.65 * k)
			shade.Size = Vector3.new(0.25, 2 * r, 2 * r)
			shade.CFrame = CFrame.new(center + UP * 0.15) * CFrame.Angles(0, 0, rad(90))
			shade.Transparency = if t >= openEnd and t < slamAt + 0.05 then 0.75 - 0.35 * k else 1
		end
		-- The sun: white-hot centre, haze disc behind, gold rim rays.
		local sunK = smooth(window(t, foldEnd - 0.25, foldEnd)) * (1 - crumple)
		if heart then
			heart.Size = Vector3.one * 7 * sunK
			heart.CFrame = CFrame.new(SF.Position + SF.LookVector * 0.8)
			heart.Transparency = if sunK < 0.02 then 1 else 0
		end
		if haze then
			haze.Size = Vector3.new(0.5, 2 * (Q_SUN_R + 3) * sunK, 2 * (Q_SUN_R + 3) * sunK)
			haze.CFrame = SF * CFrame.new(0, 0, -1.4) * CFrame.Angles(0, rad(90), 0)
			haze.Transparency = if sunK < 0.02 then 1 else 0.38
		end
		for i, h in rays do
			local a = (i - 0.5) / #rays * 2 * math.pi + 0.08 * math.sin((t - foldEnd) * 2)
			local sr = SF.RightVector * math.cos(a) + SF.UpVector * math.sin(a)
			setSpike(h, SF.Position + sr * (Q_SUN_R - 1), sr, 10 * sunK, 3.2, if sunK < 0.02 then 1 else 0)
		end
		stamp(st, "sun", (Q_SUN_Y + (Q_SUN_R + 9) * math.cos(rad(Q_SUN_TILT)) * sunK) * sunK)
		moveLight(light, if t < slamAt then center + UP * (height + 4) else SF.Position + SF.LookVector * 4,
			(if t < slamAt then 0.8 * open else 1.6 * sunK) + 4 * (1 - window(t, flashAt, flashAt + 0.3)) * (if t >= flashAt then 1 else 0))
		-- d) The slam.
		if not slammed and t >= slamAt then
			slammed = true
			cue("SunfoldSlam", st, center)
			local n = if reduced then 3 else 6
			for i = 1, n do
				local a = (i - 1) / n * 2 * math.pi
				snap(st, center + (dir * math.cos(a) + right * math.sin(a)) * slamR * 0.8 + UP * 3, 26, 0.55)
			end
			dust(st, center + UP * 4, 44, 1.4)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(center + UP * 0.3), size = slamR * 2, lifetime = 0.7, color = TINT_FLOOR, passes = { "dark" } }) -- dark only: r04 the emissive pass drew a bright red floor disc
			burst(st, "Energy", "SparkShower", { at = CFrame.new(center + UP * 2), size = 24, lifetime = 0.4, color = TINT_GOLD })
		end
		-- g) The one blinding flash, after the held sun: floor rays out to the D-XL edge, the SunFlare at the sun.
		local rk = easeOut(window(t, flashAt - 0.02, flashAt + 0.12), 2)
		local rf = window(t, flashAt + 0.2, flashAt + 0.7)
		for i, l in floorRays do
			local a = (i - 0.5) / #floorRays * 2 * math.pi
			local radial = dir * math.cos(a) + right * math.sin(a)
			setLine(l, center + radial * 3 + UP * 0.35, center + radial * (3 + (flashR - 3) * rk) + UP * 0.35, 0.8, if t < flashAt - 0.02 then 1 else 0.1 + 0.9 * rf)
		end
		if not flashed and t >= flashAt then
			flashed = true
			cue("SunFlash", st, SF.Position)
			sburst(st, "SunFlare", { at = cameraFacing(SF.Position + SF.LookVector * 2), size = 64, lifetime = 1.0, color = TINT_GOLD })
			burst(st, "Energy", "Starburst", { at = cameraFacing(SF.Position + SF.LookVector * 3), size = 20, lifetime = 0.3, color = TINT_GOLD })
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(center + UP * 0.3), size = flashR * 2, lifetime = 0.6, color = TINT_FLOOR, passes = { "dark" } }) -- dark only: r04 the emissive pass drew a bright red floor disc
		end
		if not crumpled and crumple > 0.05 then
			crumpled = true
			snap(st, SF.Position, 40, 0.7, TINT)
			dust(st, center + dir * Q_SUN_FWD + UP * 6, 40, 1.4)
		end
		return t < st.tailUntil
	end)
	addLayer(st, shadowRing(st, center, 8, slamR, slamAt, slamAt + 0.6, 0.65))
end

local recent = {}
L14.Recent = recent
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
	local strike = foldsOf(st)
	local move = Moves[st.slot]
	if move then
		local ok, err = pcall(move, st)
		if not ok then
			noteError(err)
			warn("[L14] " .. tostring(err))
		end
	end
	if strike then
		local ok, err = pcall(paperBurst, st, strike)
		if not ok then
			noteError(err)
			warn("[L14] paper-burst: " .. tostring(err))
		end
	end
end

-- Hit results (kept for the gate's per-key counts). CastPulse carries a damaging
-- moment's results and CastResolved all of them, so a result is counted once per (enemy, damage) key.
local function onHits(st, targets, fromResolved)
	for _, r in targets or {} do
		if type(r) ~= "table" or r.enemyId == nil then
			continue
		end
		local key = tostring(r.enemyId) .. ":" .. string.format("%.4f", tonumber(r.damage) or 0)
		if fromResolved then
			local seen = st.hitCounts[key] or 0
			if seen > 0 then
				st.hitCounts[key] = seen - 1
				continue
			end
		else
			st.hitCounts[key] = (st.hitCounts[key] or 0) + 1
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
	local st = casts[payload.castId] or recent[payload.castId]
	if kind == "CastVerb" then
		return
	end
	if not st then
		return
	end
	if kind == "CastPulse" then
		table.insert(st.pulses, payload)
		onHits(st, payload.targets, false)
	elseif kind == "CastResolved" then
		st.resolved = true
		onHits(st, payload.targets, true)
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
	refreshWarnings()
	local now = serverNow()
	-- Performances first, so the sockets the layers read are this frame's pose.
	local petMotions = {}
	for _, st in casts do
		local t = if st.serverClock then serverNow() else clockOf(st.castId)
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
	applyHidden(petMotions)
	if next(petMotions) then
		local t0 = os.clock()
		for model, motion in petMotions do
			local ok, err = pcall(applyPose, model, motion)
			if not ok then
				stats.errors += 1
				stats.lastError = tostring(err)
			end
		end
		local us = (os.clock() - t0) * 1e6
		L14.Stats.poseMicros += us
		L14.Stats.poseFrames += 1
		L14.Stats.poseMaxMicros = math.max(L14.Stats.poseMaxMicros, us)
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
		local ok, err = pcall(law11Pass, st)
		if not ok then
			noteError(err)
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
	if not L14.frozen then
		local ok, err = pcall(stepSky, now)
		if not ok then
			noteError(err)
		end
	end
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function L14.Start()
	if started then
		return
	end
	started = true
	L14.connections = {}
	RunService:BindToRenderStep("L14SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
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
		if not remote or L14.stopped then
			return
		end
		L14.connections[#L14.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
			local ok, err = pcall(onEvent, kind, payload)
			if not ok then
				stats.errors += 1
				stats.lastError = tostring(err)
			end
		end)
	end)
	-- Warm the sheets this kit plays (sheets requested while the switch is off are warmed when it turns on, v236).
	if Flip and Flip.Preload then
		local list = { { "Energy", "SparkShower" }, { "Energy", "Starburst" },
			{ "Impact", "ImpactFlash" }, { "Impact", "SpeedCone" }, { "Impact", "ShockRingGround" }, { "Impact", "DustSkirt" } }
		if Species then
			for _, effect in SPECIES_EFFECTS do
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

function L14.Debug()
	local live = {}
	for id, st in casts do
		local budget = nil
		if Flip and Flip.Budget then
			local ok, b = pcall(Flip.Budget, id)
			budget = ok and b or nil
		end
		local meshCount = 0
		for _ in st.meshes do
			meshCount += 1
		end
		table.insert(live, { castId = id, slot = st.slot, beat = st.beat, kind = st.kind, layers = #st.layers, quality = st.quality,
			flipBudget = budget, meshes = meshCount, own = st.ownCount })
	end
	return { stats = stats, pose = L14.Stats, live = live, sky = ashSky ~= nil,
		species = Species ~= nil, speciesEffects = Species and (function()
			local out = {}
			for k in Species do
				table.insert(out, k)
			end
			return out
		end)() or nil }
end

-- Studio capture helper: wait for the next L14 cast of `slot` (optionally `kind` "avatar"/"pet"), then freeze the
-- Cast Director clock (which also holds these layers) at st[field] + offset. Returns the cast's clocks.
function L14.WaitFreeze(slot, field, offset, kind, timeout)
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
		L14.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

function L14.FreezeAt(castId, field, offset)
	local st = casts[castId]
	if not IS_STUDIO or not st then
		return { error = "no cast" }
	end
	if Director and Director.Thaw then
		Director.Thaw()
	end
	L14.frozen = false
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	local deadline = os.clock() + 10
	while clockOf(castId) < target and os.clock() < deadline do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		L14.frozen = true
	end
	return { castId = castId, frozenAt = clockOf(castId) - st.windupAt }
end

function L14.Thaw()
	L14.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy (bindings, listeners, live casts, the ash sky, hidden bodies) and require a fresh clone.
function L14.Stop()
	L14.stopped = true
	RunService:UnbindFromRenderStep("L14SpeciesLayers")
	for _, c in L14.connections or {} do
		c:Disconnect()
	end
	for _, st in casts do
		finishState(st)
	end
	if ashSky then
		endSky(ashSky)
	end
	for model in hiddenModels do
		setHidden(model, false)
	end
end

function L14.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	L14.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("L14StudioBridge")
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

function L14.LayerLog(castId)
	if castId then
		return layerLogs[castId]
	end
	local out = {}
	for _, id in layerOrder do
		table.insert(out, layerLogs[id])
	end
	return out
end

-- Studio probe: play one species bake at a point and report the handle.
function L14.Probe(effect, at, size)
	if not IS_STUDIO or not Flip then
		return nil
	end
	local ok, h = pcall(Flip.Burst, LIB, effect or "FireBurst", { at = CFrame.new(at or Vector3.new(10, 10, 340)), size = size or 40, castId = "l18probe",
		quality = "Full", speciesId = KIT_ID, color = TINT, loopFor = 3 })
	return { ok = ok, handle = ok and h ~= nil, err = (not ok) and tostring(h) or nil, budget = Flip.Budget and Flip.Budget("l18probe") }
end

-- Studio bench: re-pose cost of n L14 atlas bodies with a full cast pose (the re-pose is per L14 body only).
function L14.Bench(n, frames)
	if not IS_STUDIO then
		return nil
	end
	local Rig = require(ReplicatedStorage.Shared.Pets.AtlasPetRig)
	local models = {}
	for i = 1, n or 5 do
		local m = Rig.Build(KIT_ID)
		m:PivotTo(CFrame.new(40 + i * 14, 0, 300))
		m.Parent = getFolder()
		models[i] = m
	end
	local total, peak = 0, 0
	for f = 1, frames or 120 do
		local t0 = os.clock()
		for _, m in models do
			local motion = {}
			spread(motion, 20, 70, 1)
			pose(motion, "spine", rot(18, 12, 0), 1)
			pose(motion, "head", rot(-14, 0, 0), 1)
			pose(motion, "legR", rot(70, 10, 0), 1)
			pose(motion, "legL", rot(-30, 0, 0), 1)
			pose(motion, "tail", rot(20, -10, 0), 1)
			lift(motion, 1.4, 1)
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

L14.Moves = Moves

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("L14StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "L14StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = L14[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

L14.Start()

return L14
