--!nonstrict
-- L07 Reapjack species layers for the pet ability overhaul (Phase 4 batch 5, claude-ability-l07-1203).
--
-- Kit: Shared.Pets.AbilityKits.L07 (roster-1 "L07 Reapjack": scythe reaper, brown hare, Tier 3, Rapid). This module draws
-- what is specific to the species on top of the Cast Director's shared spectacle stack: the gold sickle arcs of the four
-- harvest kicks, the threshing drum of the cartwheel, the twisted sheaf and lodged-crop whorl, the thrown sickle of light
-- and its stalk darts, and the Golden field set piece (straw field, harvest-gold sky, the harvest-red scythe's one turn,
-- the grain explosion). The hook (Sow and reap) is drawn from its server events: ground Mark CastVerbs plant and clear the
-- grain sprouts (they grow for 5 s on the server clock, outliving their cast), and CastPulse beat "reap" throws a blade
-- of light from every reaped grain. Hero meshes come from VfxMeshPool (CrescentThick, BladeSickle, ...), plain parts from
-- a small own pool, the Niagara layers play through AbilityFlipbookPlayer (shared Energy/Impact bakes plus the species
-- bakes in Shared.Vfx.L07ReapjackNiagara, registered as AbilityLibrary.Reapjack), and the pet performance re-poses the
-- AtlasPetRig hare. The avatar's body belongs to the universal cast clip; L07 draws only hand-side blades there.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "L07". It listens to EchowingNet.CastFX itself; the Cast Director loads it from
-- controllers/AbilitySpecies. Plumbing from L08 (batch 4, S50 lineage) with S30's probe-plan law 11 (G16) and the J3
-- Reduced fix.
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at, tailUntil) on
-- CastDirector.Clock(castId), so hit-stop pauses these layers with the rest of the cast; casts end on the cast clock.
-- Grain sprouts run on the server clock (they are hook objects, not casts).
-- Ownership in motion: the M1 sickles, the drum and the Q scythe follow the caster (avatar hand or the hare's hind leg)
-- every frame; the thrown sickle, its darts, the sheaf, the field and the grain stay at their server positions.
--
-- Performance: keyed by anatomical channel through CHANNEL (channel -> atlas group), so a rebuilt rig is a map edit.
-- Studio entry: L07.Debug(), L07.WaitFreeze(...), L07.FreezeAt(...), L07.Thaw(), L07.LayerLog(), L07.Bench(n, frames),
-- L07.Stats (poseMicros / poseFrames / poseMaxMicros), L07.Grains() (live grain sprouts).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local L07 = {}

local KIT_ID = "L07"
local LIB = "Reapjack" -- species Niagara library (L07ReapjackNiagara, registered at module start)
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
local Species = nil -- the species bakes (L07ReapjackNiagara), registered as AbilityLibrary.Reapjack
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("L07ReapjackNiagara")
	if libModule and mine then
		local ok, lib = pcall(require, libModule)
		local ok2, entries = pcall(require, mine)
		if ok and ok2 and type(lib) == "table" and type(entries) == "table" and next(entries) ~= nil then
			lib[LIB] = lib[LIB] or entries
			Species = entries
		end
	end
end

-- ── Palette (kit) ────────────────────────────────────────────────────────────────────────────────
local CORE = Color3.fromRGB(255, 247, 226) -- kit core: white-gold flame core
local FLAME = Color3.fromRGB(255, 112, 28) -- kit saturated: flame orange
local ASH = Color3.fromRGB(58, 40, 38) -- kit dark: charcoal ash (alpha haze); not near-black
local GOLD = Color3.fromRGB(255, 196, 54) -- kit complement: phoenix gold
local SCARLET = Color3.fromRGB(226, 34, 30) -- Q identity hue: flame scarlet feathers
local EMBER = Color3.fromRGB(255, 150, 60) -- ember glow (ash piles, the ember egg)
local ASH_LIGHT = Color3.fromRGB(112, 100, 96) -- ash pile grey
local BURN_DARK = Color3.fromRGB(96, 38, 26) -- Rework r1: scorch and burn lines on the floor (ember dark, never a bright disc)
local TINT = { emissive = FLAME, core = CORE, dark = ASH }
local TINT_GOLD = { emissive = GOLD, core = CORE, dark = ASH }
local TINT_SCARLET = { emissive = SCARLET, core = CORE, dark = ASH }
-- Studio phase (gate g1): floor rings in palette darks (no bright floor discs): a dim ember emissive, no white core.
local TINT_FLOOR = { emissive = Color3.fromRGB(140, 48, 22), core = Color3.fromRGB(96, 52, 34), dark = ASH }
local SPECIES_EFFECTS = { "FlameLick", "AshSmoke", "FireBurst", "EggCrack" } -- L07 Niagara systems (take t01)

local casts = {} -- castId -> state
local stats = { accepted = 0, ignored = 0, frames = 0, errors = 0, lastError = nil, meshDenied = 0, ownDenied = 0, recent = {},
	law11Faded = 0, rebirths = 0 }
L07.Stats = { poseMicros = 0, poseFrames = 0, poseMaxMicros = 0 }
local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end
local started = false
-- ── Audio envelope hooks (no sounds yet; L07/deliver/audio-cues.md lists the cues) ──────────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function L07.SetAudioHook(fn)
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

-- A species bake from the species library (L07ReapjackNiagara). No shared stand-in: a layer without its sheet is left out.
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
		beamHolder.Name = "L07BeamAnchors"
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
	fxFolder = Workspace:FindFirstChild("L07Fx")
	if not fxFolder then
		fxFolder = Instance.new("Folder")
		fxFolder.Name = "L07Fx"
		fxFolder.Parent = Workspace
	end
	return fxFolder
end

local ownFree = { Block = {}, Cylinder = {}, Ball = {} }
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
	elseif name == "WheatStalk" then
		f, d = CFrame.fromMatrix(cf.Position, cf.XVector, -cf.ZVector), Vector3.new(size.X, size.Z, size.Y)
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
	p:SetAttribute("L07Shape", shape)
	p.CFrame = PARK
	p.Parent = getFolder()
	return p
end

local function releaseOwn(p)
	if not p then
		return
	end
	if typeof(p) ~= "Instance" then
		p:Release() -- a pooled kit stand-in (G06 retrofit)
		return
	end
	p.CFrame = PARK
	p.Transparency = 1
	local list = ownFree[p:GetAttribute("L07Shape") or "Block"]
	if list and #list < 400 then
		table.insert(list, p)
	else
		p:Destroy()
	end
end

-- own(st, shape, color, material, size, kit?): a part for this cast, released at End. With `kit` (G06 retrofit) it is
-- a pooled kit mesh stand-in under one pool id per cast; a plain part if the pool refuses.
local function own(st, shape, color, material, size, kitName)
	local cap = OWN_CAP[st.quality] or OWN_CAP.Full
	if st.ownCount >= cap then
		stats.ownDenied += 1
		return nil
	end
	if kitName then
		st.kitPool = st.kitPool or (tostring(st.castId) .. "#kit")
		local kp = kitPart({ name = "L07Kit", shape = Enum.PartType[shape], size = size or Vector3.one, color = color or FLAME,
			material = material or Enum.Material.SmoothPlastic, kit = kitName }, st.kitPool, nil)
		if kp then
			kp.Transparency = 1
			st.ownCount += 1
			table.insert(st.own, kp)
			return kp
		end
	end
	local p = newOwn(shape)
	p.Color = color or FLAME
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
	-- batch 5 law 11 template fix (L14, 2 Dec): test against the live warning floor when it is higher than the cast's own
	if liveWarningFloor and liveWarningFloor > floorY then
		floorY = liveWarningFloor
	end
	if bottomOf(part) >= floorY + LAW11_LOW then
		return 1
	end
	local cf, sz = part.CFrame, part.Size * 0.5
	local f = law11Factor(part.Position, floorY)
	if f >= 1 then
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
	spine = "Body", head = "Head", jaw = "FaceJaw", crest = "Crest", tail = "Tail",
	wingL = "WingL", wingR = "WingR", legL = "LegL", legR = "LegR",
	emitter = "Emitter", emitterL = "EmitterL", emitterR = "EmitterR",
})
L07.CHANNEL = CHANNEL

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

-- ── L07 palette (kit) and channel map ─────────────────────────────────────────────────────────────────────────
-- The keep part above carries the template's palette locals and junglefowl CHANNEL; L07 shadows both here. Every own,
-- burst and stamp call below passes its colour explicitly (the keep defaults name the template's TINT/FLAME).
local CORE = Color3.fromRGB(255, 244, 210) -- kit core: white-hot straw light
local RED = Color3.fromRGB(168, 34, 30) -- kit saturated: harvest red (blades, the Q scythe)
local UMBER = Color3.fromRGB(78, 46, 26) -- kit dark: burnt umber earth (alpha haze, chaff smoke); not near-black
local GOLD = Color3.fromRGB(226, 176, 62) -- kit complement: wheat gold (sickle arcs, grain heads)
local STRAW = Color3.fromRGB(236, 214, 150) -- Tier 3 third accent: pale straw (the Q field, stalks)
local RED_HOT = Color3.fromRGB(232, 70, 46) -- lit blade edges
local GOLD_HOT = Color3.fromRGB(255, 214, 120) -- lit gold (sickle bodies near the core)
local STALK = Color3.fromRGB(196, 160, 82) -- stalk straw in shade
local SKY_GOLD = Color3.fromRGB(236, 178, 76) -- the Q sky grade
local TINT = { emissive = GOLD, core = CORE, dark = UMBER }
local TINT_RED = { emissive = RED_HOT, core = CORE, dark = UMBER }
local TINT_STRAW = { emissive = STRAW, core = CORE, dark = UMBER }
local TINT_FLOOR = { emissive = Color3.fromRGB(120, 76, 36), core = Color3.fromRGB(150, 110, 60), dark = UMBER } -- floor rings in darks
local SPECIES_EFFECTS = { "ChaffBurst", "GrainSpray", "SickleTrail" } -- L07 Niagara systems (take t01)

-- Channel map (batch rule): performances are keyed by anatomical channel; a rebuilt rig only edits this table.
-- AtlasPetRig hare groups (cloud v299). Model axes: -Z forward, +X right. Positive pitch swings a limb forward (raises the
-- front of a group); a hind kick back is negative pitch. Positive yaw turns left; positive roll lifts the right side.
local CHANNEL = table.freeze({
	spine = "Body", head = "Head", jaw = "FaceJaw", earL = "EarL", earR = "EarR", tail = "Tail",
	foreL = "ForeL", foreR = "ForeR", hindL = "HindL", hindR = "HindR",
	emitter = "Emitter", emitterL = "EmitterL", emitterR = "EmitterR",
	legL = "HindL", legR = "HindR", -- aliases the keep part's Studio Bench pose uses
})
L07.CHANNEL = CHANNEL

-- Channel-keyed pose: pose(motion, "hindR", rot(...), w).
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

-- Ears: both ears fold back (alarm/effort) or prick forward (attention), w = 0..1.
local function ears(motion, back, w)
	pose(motion, "earL", rot(-back, 0, 8), w)
	pose(motion, "earR", rot(-back, 0, -8), w)
end

-- A hind-leg kick: the leg drawn up and forward under the body (load), then driven straight back (strike).
local function hindKick(motion, side, load, strike)
	local leg = if side > 0 then "hindR" else "hindL"
	pose(motion, leg, rot(40, 0, 0), load)
	pose(motion, leg, rot(-85, side * -10, 0), strike)
end

-- Ears and forelegs thrown wide (the keep part's Studio Bench calls spread() for its full cast pose).
local function spread(motion, yaw, raise, w)
	pose(motion, "earR", rot(-raise * 0.5, yaw, -20), w)
	pose(motion, "earL", rot(-raise * 0.5, -yaw, 20), w)
	pose(motion, "foreR", rot(raise * 0.6, 0, -yaw * 0.5), w)
	pose(motion, "foreL", rot(raise * 0.6, 0, yaw * 0.5), w)
end

-- ── Skinned plan rig (ReapjackRig: 23 Bones on ReapjackSkin, no Articulation; phase 2 rework, 10 Dec) ──────────
-- The keep part's rigOf needs Articulation + BlockArt and returns nil on ReapjackRig. This path (S13 / L06 bone path)
-- drives the rig's Bones from the same motion table the performances write (keyed by CHANNEL's group names), in the
-- model-pivot basis PetController's setBone uses: model-space deltas (-Z forward, +X right, + pitch raises the front)
-- become bone-local as basis^-1 * delta * basis. Bones BodyPlanPose drives (profile.drives) get the delta composed onto
-- this frame's PetController pose; the others are written absolutely and reset when no cast poses them.
-- ReapjackRig bones: Body > Head (> PortraitAim), Front{L,R} > FrontLower > FrontPaw > FrontFoot, Hind{L,R} > HindLower
-- > HindPaw (> CastOrigin on HindPawR), TailBase > TailArc > TailTip, Label, GroundFX. L bones at -X. No ear, jaw or root
-- bones: the tall ears are skinned to Head, so the ear beats ride on the head as a small tuck (weight 0.1 each).
-- BONE_MAP: channel -> { { bone, weight } } (a negative weight turns that bone the other way: the hock straightens
-- as the thigh drives back, so the kick reads as one long leg).
local BONE_MAP = {
	spine = { { "Body", 1 } },
	head = { { "Head", 1 } },
	jaw = { { "Jaw", 1 } }, -- no Jaw bone on ReapjackRig: no-op
	earL = { { "EarL", 1 }, { "Head", 0.1 } },
	earR = { { "EarR", 1 }, { "Head", 0.1 } },
	tail = { { "TailBase", 0.6 }, { "TailArc", 0.4 }, { "TailTip", 0.25 } },
	foreL = { { "FrontL", 1 } },
	foreR = { { "FrontR", 1 } },
	hindL = { { "HindL", 1 }, { "HindLowerL", -0.35 } },
	hindR = { { "HindR", 1 }, { "HindLowerR", -0.35 } },
}
local ROOT_BONES = { "Root", "Body" } -- lift/spin/cartwheel/carry: the first that exists
local BONE_GAIN = 1.2 -- angle gain on the skinned body (L06 used 1.5 on smaller atlas angles; L07's kicks are 80-85)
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
	local species = model:GetAttribute("SpeciesId") or "L07"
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
	L07.BoneRig = rig -- Studio check: L07.BoneRig.map / .swap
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
		local p = CFrame.new(motion.rootPivot or rig.rootPivot)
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
local applyPose = applyBonePose

-- ── Law 11 for the G06 kit stand-ins (p2, 10 Dec) ───────────────────────────────────────────────────────────────
-- A stand-in (KitPart) answers CFrame/Size with its logical part box, but the pooled mesh drawn for it has another
-- frame: kitLong turns a BeamCylinder so its long axis is the mesh's local Y. The gate's burial probe tests the drawn
-- MeshPart's centre and its unrotated Size.Y (bottom = Position.Y - Size.Y / 2 < floor + 4), so a horizontal 21-long
-- drum bar or sheaf rod 10+ studs up counts as "low, inside the warning", while the keep pass, testing the logical box
-- (Size.Y 1.5), sees it high and never fades it. Test the drawn part instead; plain parts keep the keep pass.
local keepLaw11Part = law11Part
local function law11Part(part, floorY)
	if typeof(part) == "Instance" then
		return keepLaw11Part(part, floorY)
	end
	local h = rawget(part, "_h")
	local body = h and h.Part
	if not body then
		return keepLaw11Part(part, floorY)
	end
	local rec = law11Own[part]
	if rec and part.Transparency == rec.applied then
		part.Transparency = rec.base -- its element did not set it this frame
	end
	local f = if part.Transparency < 1 then partFactor(body, floorY) else 1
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
-- An orthonormal frame at `pos` whose +Z is `z` and whose +X is `x` made perpendicular to it.
local function basis(pos, x, z)
	local zz = if z.Magnitude > 1e-4 then z.Unit else -Vector3.zAxis
	local xx = x - zz * x:Dot(zz)
	if xx.Magnitude < 1e-3 then
		xx = zz:Cross(UP)
		if xx.Magnitude < 1e-3 then
			xx = Vector3.xAxis
		end
	end
	xx = xx.Unit
	return CFrame.fromMatrix(pos, xx, zz:Cross(xx), zz)
end

-- CrescentThick (MeshKit): a moon crescent in its XZ plane, chord along X, bulging toward -Z; the pivot is the curvature
-- centre, the tips' midpoint 0.264 x chord ahead of it and the front edge 0.70 ahead (so the arc stands 0.436 x chord
-- proud of its tips). setCrescent places the tips' midpoint at `mid`, the chord along `chordAxis`, the bulge along `bulge`.
local CRESCENT_TIP = 0.264
local CRESCENT_RISE = 0.436

local function crescent(st, color, material, transparency)
	return mesh(st, "CrescentThick", { material = material or Enum.Material.Neon, color = color, outline = false,
		transparency = transparency or 0, size = Vector3.one, cframe = PARK })
end

local function setCrescent(h, mid, chordAxis, bulge, chord, thick, transparency)
	if not h then
		return
	end
	if chord < 0.1 or transparency >= 0.999 then
		h:SetTransparency(1)
		h:PivotTo(PARK)
		return
	end
	local b = if bulge.Magnitude > 1e-4 then bulge.Unit else UP
	h:SetSize(Vector3.new(chord, thick, 0.4358 * chord))
	h:PivotTo(basis(mid - b * CRESCENT_TIP * chord, chordAxis, -b))
	h:SetTransparency(transparency)
end

-- BladeSickle (MeshKit): a sickle blade in its XZ plane, pivot at the box centre; heel at (-0.427, 0, 0.216) and tip at
-- (0.355, 0, 0.389) of its size. setSickle puts the heel at `heel`, the heel->tip line along `d` and the blade's face
-- normal along `n`; `reach` is the heel-to-tip distance in studs.
local SICKLE_HEEL = Vector3.new(-0.42682, 0, 0.21607)
local SICKLE_TIP = Vector3.new(0.35516, 0, 0.38943)
local SICKLE_REACH = (SICKLE_TIP - SICKLE_HEEL).Magnitude
local SICKLE_U = Vector3.new(SICKLE_TIP.X - SICKLE_HEEL.X, 0, SICKLE_TIP.Z - SICKLE_HEEL.Z).Unit
local SICKLE_LOCAL = CFrame.fromMatrix(Vector3.zero, SICKLE_U, UP, SICKLE_U:Cross(UP))

local function sickle(st, color, material, transparency)
	return mesh(st, "BladeSickle", { material = material or Enum.Material.Neon, color = color, outline = false,
		transparency = transparency or 0, size = Vector3.one, cframe = PARK })
end

local function setSickle(h, heel, d, n, reach, thick, transparency)
	if not h then
		return
	end
	if reach < 0.1 or transparency >= 0.999 or d.Magnitude < 1e-4 then
		h:SetTransparency(1)
		h:PivotTo(PARK)
		return
	end
	local L = reach / SICKLE_REACH
	local dd = d.Unit
	local nn = n - dd * n:Dot(dd)
	if nn.Magnitude < 1e-3 then
		nn = dd:Cross(Vector3.xAxis)
		if nn.Magnitude < 1e-3 then
			nn = dd:Cross(Vector3.zAxis)
		end
	end
	nn = nn.Unit
	local R = CFrame.fromMatrix(Vector3.zero, dd, nn, dd:Cross(nn)) * SICKLE_LOCAL:Inverse()
	local centre = heel - R:VectorToWorldSpace(SICKLE_HEEL * L)
	h:SetSize(Vector3.new(L, thick, 0.77886 * L))
	h:PivotTo(R + centre)
	h:SetTransparency(transparency)
end

-- A plain part as a stick from a to b, `w` thick.
local function stick(p, a, b, w, transparency, depth)
	if not p then
		return
	end
	local d = b - a
	local len = d.Magnitude
	if len < 0.05 or transparency >= 0.999 then
		p.Transparency = 1
		p.CFrame = PARK
		return
	end
	local upHint = if math.abs(d.Unit.Y) > 0.98 then Vector3.xAxis else UP
	p.Size = Vector3.new(w, depth or w, len)
	p.CFrame = CFrame.lookAt((a + b) * 0.5, b, upHint)
	p.Transparency = transparency
end

local function chaff(st, pos, size, life)
	return sburst(st, "ChaffBurst", { at = cameraFacing(pos), size = size, lifetime = life or 0.9, passes = { "dark", "emissive" }, color = TINT_STRAW })
end

local function grainSpray(st, pos, size, life, tint)
	return sburst(st, "GrainSpray", { at = cameraFacing(pos), size = size, lifetime = life or 0.7, color = tint or TINT })
end

local function trail(st, pos, size, life)
	return sburst(st, "SickleTrail", { at = cameraFacing(pos), size = size, lifetime = life or 0.45, color = TINT_RED })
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

-- A flat umber ring on the floor (palette dark, alpha-blended): no bright floor disc.
local function dustRing(st, center, r0, r1, t0, t1)
	local h = mesh(st, "RingTorus", { material = Enum.Material.SmoothPlastic, color = UMBER, outline = false, transparency = 0.35,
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
		stamp(st, "dustRing", r * (1 - k))
		h:SetSize(Vector3.new(2 * r, 0.8 * (1 - 0.5 * k), 2 * r))
		h:PivotTo(CFrame.new(center + UP * 0.3))
		h:SetTransparency(0.35 + 0.65 * k ^ 1.4)
		if k >= 1 then
			free(st, h)
			return false
		end
		return true
	end
end

-- The hare's hind foot (the Q scythe's root): the pet's rear right, or the avatar's hand on a manual cast.
local function hindPoint(st)
	if st.kind == "pet" then
		local model = st.model or companionModel(st.userId)
		st.model = model
		if model and model.PrimaryPart then
			return (model.PrimaryPart.CFrame * CFrame.new(1.0, -1.2, 2.4)).Position
		end
	end
	return sourcePoint(st)
end

-- ── Grain (hook): sprouts on the floor from ground Mark CastVerbs, growing on the server clock ─────────────────────
-- AbilityMechanics plants one Grain per hit (plant at="hits", 7 s; grown at 5 s). Each sprout is three straw stalks
-- and a wheat head that grow from 0.8 to 3.4 studs; ripe (1 s) heads turn gold, grown (5 s) heads glow. A detonate
-- target (op "reap") clears it and throws a blade of light from it on the reaping cast. Sprouts are low floor art:
-- every part goes through law11Part each frame. Drawing stops past MAX_DRAWN (visual only: the server reaps them all).
local GRAIN_GROWN = 5
local MAX_DRAWN = 60
local grains = {} -- echo id -> sprout
local grainCount = 0

local function dropGrain(id)
	local g = grains[id]
	if not g then
		return
	end
	grains[id] = nil
	grainCount -= 1
	for _, p in g.parts do
		law11Own[p] = nil
		releaseOwn(p)
	end
end

local function plantGrain(id, pos, plantedAt, lifetime, reduced)
	if grains[id] then
		return
	end
	if grainCount >= MAX_DRAWN then
		return
	end
	local g = { id = id, pos = pos, plantedAt = plantedAt, expires = plantedAt + (lifetime or 7), parts = {}, stalks = {},
		phase = hash(#id + pos.X * 0.37 + pos.Z * 0.71) * 6.28 }
	for i = 1, (if reduced then 2 else 3) do
		local p = newOwn("Block")
		p.Color, p.Material, p.Transparency = STALK, Enum.Material.SmoothPlastic, 1
		table.insert(g.parts, p)
		table.insert(g.stalks, p)
	end
	local head = newOwn("Ball")
	head.Color, head.Material, head.Transparency = STALK, Enum.Material.SmoothPlastic, 1
	table.insert(g.parts, head)
	g.head = head
	grains[id] = g
	grainCount += 1
end

local function stepGrains(now)
	for id, g in grains do
		if now >= g.expires then
			dropGrain(id)
			continue
		end
		local age = now - g.plantedAt
		local grow = clamp01(age / GRAIN_GROWN)
		local show = smooth(clamp01(age / 0.2)) * (1 - smooth(window(now, g.expires - 0.6, g.expires)))
		local height = 0.8 + 2.6 * grow
		local sway = math.sin(now * 2.4 + g.phase) * 0.18
		local top = g.pos + UP * height
		for i, p in g.stalks do
			local a = g.phase + i * 2.1
			local out = Vector3.new(math.cos(a), 0, math.sin(a))
			local base = g.pos + out * 0.35
			local tip = top + out * (0.5 + 0.3 * grow) + Vector3.new(sway, 0, sway * 0.6)
			stick(p, base, tip, 0.22, 1 - show)
			law11Part(p, g.pos.Y)
		end
		if g.head then
			local ripe = age >= 1
			g.head.Size = Vector3.new(0.55, 1.1, 0.55) * (0.6 + 0.6 * grow)
			g.head.CFrame = CFrame.new(top + Vector3.new(sway, 0.3, sway * 0.6))
			g.head.Color = if grow >= 1 then GOLD_HOT elseif ripe then GOLD else STALK
			g.head.Material = if grow >= 1 then Enum.Material.Neon else Enum.Material.SmoothPlastic
			g.head.Transparency = 1 - show
			law11Part(g.head, g.pos.Y)
		end
	end
end

-- A reaped grain's blade: a harvest-red sickle of light springs from the sprout and whirls once round it (0.35 s),
-- `growth` scaling its reach (older grain, longer blade), with a burst of kernels.
local function reapBlade(st, pos, growth, delay)
	local g = math.clamp(growth or 0.6, 0.3, 1)
	local blade = sickle(st, RED_HOT)
	local core = if st.quality == "Full" then sickle(st, CORE) else nil
	local at0 = (st.t or serverNow()) + (delay or 0)
	local reach = 3 + 3.5 * g -- full1 law 10: the blade stays inside its own D-S disc (r7) round the grain
	local fired = false
	addLayer(st, function(t)
		if t < at0 then
			return true
		end
		local k = window(t, at0, at0 + 0.35)
		local fade = window(t, at0 + 0.3, at0 + 0.5)
		local a = hash(pos.X + pos.Z) * 6.28 + k * 2 * math.pi
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		local tangent = Vector3.new(-out.Z, 0, out.X)
		local heel = pos + UP * (1.2 + 2 * easeOut(k, 2))
		local d = (out + UP * 0.35).Unit
		setSickle(blade, heel, d, tangent:Cross(d), reach * (0.4 + 0.6 * easeOut(window(t, at0, at0 + 0.1), 2)), 0.5, fade)
		setSickle(core, heel + UP * 0.1, d, tangent:Cross(d), reach * 0.7, 0.3, math.min(1, fade * 1.5))
		stamp(st, "reapBlade", reach * (1 - fade))
		if not fired then
			fired = true
			cue("ReapBlade", st, pos)
			grainSpray(st, pos + UP * 2, 5 + 5 * g, 0.6)
		end
		if fade >= 1 then
			free(st, blade)
			free(st, core)
			return false
		end
		return true
	end)
end

-- Ground Mark CastVerbs of L07 casts: apply = a sprout (fixture grains carry their own plantedAt), detonate = reaped.
local function onGrainVerb(payload)
	if type(payload) ~= "table" or payload.verb ~= "Mark" then
		return
	end
	local st = casts[payload.castId]
	if not st then
		return
	end
	local at = payload.at or serverNow()
	local drawn, limit = 0, if st.quality == "Full" then 12 else 4
	for _, target in payload.targets or {} do
		local pos = target.from or target.to
		if target.enemyId == nil and target.ground and typeof(pos) == "Vector3" and target.echo ~= nil then
			local id = tostring(target.echo)
			if target.phase == "detonate" then
				dropGrain(id)
				if not target.skipped and drawn < limit then
					drawn += 1
					reapBlade(st, pos, target.growth, drawn * 0.025)
				end
			else
				plantGrain(id, pos, target.plantedAt or at, target.duration, st.quality ~= "Full")
			end
		end
	end
end

function L07.Grains()
	local out = {}
	for id, g in grains do
		table.insert(out, { id = id, age = serverNow() - g.plantedAt, position = g.pos })
	end
	return out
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

-- Pet-body visibility: the rig's parts get LocalTransparencyModifier = 1 while a performance asks for `hidden`
-- (PetController rewrites the root's modifier each frame, so it is re-applied every frame; restored on show).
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

-- One gold sickle arc: the hero (Neon gold), a white-hot inner core and an umber haze behind it (law 5: a deep haze
-- behind energy, never a black stroke). place(mid, chordAxis, bulge, chord, fade) poses all three.
local function newArc(st, hue)
	local arc = { hot = crescent(st, hue or GOLD), core = crescent(st, CORE),
		haze = crescent(st, UMBER, Enum.Material.Glass, 0.45) }
	function arc.place(mid, chordAxis, bulge, chord, fade)
		local cam = Workspace.CurrentCamera
		local away = if cam then unitFlat(mid - cam.CFrame.Position, bulge) else bulge
		setCrescent(arc.hot, mid, chordAxis, bulge, chord, 0.9, fade ^ 1.4)
		setCrescent(arc.core, mid - away * 0.15 + bulge.Unit * 0.12 * chord, chordAxis, bulge, chord * 0.72, 0.6, math.min(1, fade * 1.6))
		setCrescent(arc.haze, mid + away * 0.6, chordAxis, bulge, chord * 1.12, 1.2, 0.45 + 0.55 * fade)
	end
	return arc
end

-- The low damage front on the floor: an umber crescent out to the fan edge at release (law 10), never a bright disc.
local function floorFront(st, origin, dir, radius, half, s0, r0)
	local front = crescent(st, UMBER, Enum.Material.SmoothPlastic)
	return function(t)
		if not front then
			return false
		end
		if t < s0 then
			front:SetTransparency(1)
			return true
		end
		local fk = window(t, s0, r0 + 0.02)
		local r = math.max(2, radius * easeOut(fk, 2))
		-- Studio full1 (law 10, M1 drawn p95 0.18): the crescent's curvature centre sits on the caster and its front edge
		-- (0.70 x chord from that centre) inside the fan; the gate tests the mesh's box corners (0.86 x chord from the
		-- centre), so those sit on 0.97 of the radius (e1: chord r/0.70 still read p95 0.18 on the corners)
		local chord = r * 0.97 / 0.86
		setCrescent(front, origin + UP * 0.35 + dir * (CRESCENT_TIP * chord), rightOf(dir), dir, chord, 0.05,
			0.25 + 0.75 * window(t, r0 + 0.12, r0 + 0.3))
		stamp(st, "front", r * (1 - fk))
		return t < r0 + 0.3
	end
end

-- M1 · Harvest kick. Beat 1: the right hind kick sweeps a gold sickle 10 tall right to left across the fan (standing, its
-- bulge leading the sweep). Beat 2: the left hind axe kick raises an arch-sickle 11 tall overhead and cleaves it down the
-- fan. Beat 3: a spin kick whips four sickles round the hare in a ring 10 tall. Finisher: a double mule kick throws two
-- crossed red-cored sickles 14 tall down the lane. Grain sprouts where each lands (ground Mark verbs, onGrainVerb).
local function beatSweep(st, side, height)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local radius = fp.radius or 24
	local half = rad((fp.angle or 120) / 2)
	local r0 = st.releaseAt
	local s0 = r0 - 0.1
	local sweepEnd = r0 + 0.08
	local arc = newArc(st, GOLD)
	local emitted = false
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, r0, 0.12, 0.25)
		hindKick(motion, side, load, strike)
		pose(motion, "spine", rot(-10, side * -16, side * 8), strike)
		pose(motion, "foreL", rot(-15, 0, 0), strike)
		pose(motion, "foreR", rot(-15, 0, 0), strike)
		ears(motion, 35, load + strike)
		pose(motion, "tail", rot(25, 0, 0), strike)
	end
	addLayer(st, function(t)
		if t < s0 then
			stamp(st, "kickLoad", window(t, st.windupAt, s0))
			return true
		end
		local k = smooth(window(t, s0, sweepEnd))
		local fade = window(t, sweepEnd + 0.05, st.tailUntil)
		local ang = side * half * (1 - 2 * k) -- right -> left for side +1
		local reach = 4 + (radius * 0.62 - 4) * easeOut(window(t, s0, r0 + 0.1), 2)
		local radial = (dir * math.cos(ang) + right * math.sin(ang)).Unit
		local tangent = (dir * -math.sin(ang) + right * math.cos(ang)) * -side -- the way the sweep travels
		local chord = height * (0.45 + 0.55 * easeOut(window(t, s0, s0 + 0.06), 2)) * (1 - 0.3 * fade)
		local mid = origin + radial * reach + UP * (chord * 0.5)
		arc.place(mid, UP, tangent, chord, fade)
		stamp(st, "sickle", chord * (1 - fade))
		if not emitted and t >= r0 then
			emitted = true
			cue("HarvestKick", st, mid)
			burst(st, "Impact", "ImpactFlash", { at = cameraFacing(mid), size = 6, lifetime = 0.2, color = TINT })
			chaff(st, origin + radial * radius * 0.55 + UP * 1.5, 9, 0.6)
		end
		return t < st.tailUntil
	end)
	addLayer(st, floorFront(st, origin, dir, radius, half, s0, r0))
end

local function beatCleave(st, height)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local radius = fp.radius or 25.6
	local half = rad((fp.angle or 140) / 2)
	local r0 = st.releaseAt
	local s0 = r0 - 0.12
	local arc = newArc(st, GOLD)
	local chordW = height / CRESCENT_RISE -- an arch `height` tall
	local emitted = false
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, r0, 0.12, 0.25)
		-- the axe kick: the left hind leg swings up over the back, then drives down ahead
		pose(motion, "hindL", rot(-60, 0, 0), load)
		pose(motion, "hindL", rot(70, 0, 0), strike)
		pose(motion, "spine", rot(-22, 0, 0), load)
		pose(motion, "spine", rot(14, 0, 0), strike)
		pose(motion, "head", rot(-12, 0, 0), strike)
		ears(motion, 40, load + strike)
		lift(motion, 1.2, load)
	end
	addLayer(st, function(t)
		if t < s0 then
			stamp(st, "cleaveLoad", window(t, st.windupAt, s0))
			return true
		end
		-- the arch stands over the hare, then tips forward about its chord and lies along the fan floor
		local tip = smooth(window(t, s0, r0 + 0.06))
		local fade = window(t, r0 + 0.12, st.tailUntil)
		local along = 4 + radius * 0.45 * tip
		local mid = origin + dir * along + UP * 0.4
		local bulge = (UP * math.cos(tip * rad(80)) + dir * math.sin(tip * rad(80))).Unit
		local chord = chordW * (0.5 + 0.5 * easeOut(window(t, s0, s0 + 0.06), 2)) * (1 - 0.25 * fade)
		arc.place(mid, right, bulge, chord, fade)
		stamp(st, "cleave", chord * CRESCENT_RISE * (1 - fade))
		if not emitted and t >= r0 then
			emitted = true
			cue("AxeKick", st, mid)
			burst(st, "Impact", "ImpactFlash", { at = cameraFacing(mid + UP * 2), size = 7, lifetime = 0.2, color = TINT })
			chaff(st, mid + dir * 4 + UP * 1.5, 12, 0.7)
		end
		return t < st.tailUntil
	end)
	addLayer(st, floorFront(st, origin, dir, radius, half, s0, r0))
end

local function beatWhirl(st, height)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local radius = fp.radius or 14.4
	local center = typeof(fp.origin) == "Vector3" and fp.origin or origin
	local r0 = st.releaseAt
	local s0 = r0 - 0.12
	local n = if st.quality == "Full" then 4 else 3
	local arcs = {}
	for i = 1, n do
		arcs[i] = newArc(st, if i % 2 == 0 then GOLD_HOT else GOLD)
	end
	local ring = mesh(st, "RingTorus", { material = Enum.Material.SmoothPlastic, color = UMBER, outline = false, size = Vector3.one, cframe = PARK })
	local emitted = false
	st.perform = function(t, motion)
		local load, strike, recover = swingWeights(t, st.windupAt, r0, 0.2, 0.2)
		local spin = smooth(window(t, s0, r0 + 0.2))
		motion.root = (motion.root or CFrame.identity) * CFrame.Angles(0, -spin * 2 * math.pi, 0)
		hindKick(motion, 1, load, strike)
		hindKick(motion, -1, 0, strike * 0.6)
		pose(motion, "spine", rot(0, 0, 12), strike)
		ears(motion, 50, load + strike)
		lift(motion, 1.6, strike)
	end
	addLayer(st, function(t)
		if t < s0 then
			stamp(st, "whirlLoad", window(t, st.windupAt, s0))
			return true
		end
		local k = smooth(window(t, s0, r0 + 0.2))
		local fade = window(t, r0 + 0.2, st.tailUntil)
		local r = 3 + (radius * 0.6 - 3) * easeOut(window(t, s0, r0 + 0.02), 2)
		local chord = height * (0.5 + 0.5 * easeOut(window(t, s0, s0 + 0.08), 2)) * (1 - 0.3 * fade)
		for i, arc in arcs do
			local a = (i - 1) / n * 2 * math.pi - k * 2 * math.pi
			local radial = dir * math.cos(a) + right * math.sin(a)
			local tangent = (dir * -math.sin(a) + right * math.cos(a)) * -1
			arc.place(center + radial * r + UP * (chord * 0.5), UP, tangent, chord, fade)
		end
		stamp(st, "whirl", chord * (1 - fade))
		if ring then
			local rr = math.max(2, radius * easeOut(window(t, s0, r0 + 0.02), 2))
			ring:SetSize(Vector3.new(2 * rr, 0.5, 2 * rr))
			ring:PivotTo(CFrame.new(center + UP * 0.25))
			ring:SetTransparency(0.3 + 0.7 * window(t, r0 + 0.1, r0 + 0.35))
			stamp(st, "front", rr)
		end
		if not emitted and t >= r0 then
			emitted = true
			cue("SpinKick", st, center)
			burst(st, "Energy", "SparkShower", { at = CFrame.new(center + UP * 3), size = 9, lifetime = 0.35, color = TINT })
			chaff(st, center + UP * 2, 16, 0.7)
		end
		return t < st.tailUntil
	end)
end

local function finisherCross(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local length = fp.length or 50
	local width = fp.width or 16
	local p1 = st.parts[1]
	local at = (type(p1) == "table" and p1.at) or st.contactAt
	local dur = math.max(0.1, sweepOf(st))
	local chordMax = 19 -- leaned 34 degrees: 15.7 tall (Studio r01: 17 left the finisher cover at 0.157)
	local pair = { newArc(st, RED), newArc(st, RED) }
	local wake = crescent(st, UMBER, Enum.Material.SmoothPlastic)
	local landed = false
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.15, 0.3)
		pose(motion, "spine", rot(25, 0, 0), load) -- weight onto the forelegs
		pose(motion, "foreL", rot(-30, 0, 0), load + strike)
		pose(motion, "foreR", rot(-30, 0, 0), load + strike)
		hindKick(motion, 1, load, strike)
		hindKick(motion, -1, load, strike)
		pose(motion, "spine", rot(-30, 0, 0), strike)
		ears(motion, 55, load + strike)
		lift(motion, 1.4, strike)
	end
	addLayer(st, function(t)
		if t < st.releaseAt then
			stamp(st, "muleLoad", window(t, st.windupAt, st.releaseAt))
			return true
		end
		-- Studio r03: crossed over the wind-up, so the held peak shows the X, not two upright crescents ringing the caster
		local cross = smooth(window(t, st.windupAt, st.releaseAt))
		local k = window(t, at, at + dur)
		local fade = window(t, at + dur, st.tailUntil)
		local along = 3 + (length - 3) * k
		local centre = origin + dir * along
		local chord = chordMax * (0.55 + 0.45 * cross) * (1 - 0.3 * fade)
		for i, arc in pair do
			local s = if i == 1 then 1 else -1
			local lean = rad(s * 34 * cross)
			local axis = (UP * math.cos(lean) + right * math.sin(lean)).Unit
			-- Studio r04: bulging apart the pair read as a red ring round the caster; bulging toward each other they cross as an X
			local bulge = (right * -s * 0.8 + dir * 0.4).Unit
			local mid = centre + UP * (chord * 0.5 * math.cos(lean)) + right * s * (width * 0.08)
			arc.place(mid, axis, bulge, chord, fade)
			if arc.core then
				arc.core:SetColor(CORE)
			end
		end
		stamp(st, "crossSickles", chord * math.cos(rad(34)) * (1 - fade))
		if wake then
			setCrescent(wake, centre + UP * 0.3 - dir * 2, right, dir, width * 1.05, 0.05, if t < at then 1 else 0.2 + 0.8 * fade)
			stamp(st, "frontX", (1 - fade) * width)
		end
		if t >= at and not st.launched then
			st.launched = true
			cue("MuleKick", st, centre)
			trail(st, centre + UP * 6, 14, 0.45)
			burst(st, "Impact", "SpeedCone", { at = CFrame.lookAlong(origin + UP * 5, dir), size = 20, lifetime = 0.4, direction = dir })
		end
		if k >= 1 and not landed then
			landed = true
			chaff(st, centre + UP * 3, 18, 0.9)
			grainSpray(st, centre + UP * 4, 14, 0.7, TINT_RED)
		end
		return t < st.tailUntil
	end)
end

function Moves.M1(st)
	if st.finisher or st.beat == 4 then
		finisherCross(st)
	elseif st.beat == 3 then
		beatWhirl(st, 10)
	elseif st.beat == 2 then
		beatCleave(st, 11)
	else
		beatSweep(st, 1, 12.5) -- e1/e2: 10 and 11.5 left the beat cover at 0.094 once the floor front was pulled inside the fan
	end
end

-- E · Threshing turn (SPIN, L-L x0.85, Dash 70). The hare cartwheels down the lane inside a threshing drum 22 across:
-- six umber rasp bars with gold edges and two gold rims turn about an axis across the lane (side-on to the follow camera,
-- never end-on), sixteen gold flail spikes stand off the rims to 26 tall, and harvest-red sickle blades ride the bars.
-- Over the wind-up the bars fly in and the drum spins up in place; at release it rolls with the caster, chaff spraying off
-- its back, and leaves a straw-strewn umber track. At the lane end it bursts apart.
function Moves.E(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local length = fp.length or 81
	local p1 = st.parts[1]
	local at = (type(p1) == "table" and p1.at) or st.contactAt
	local dur = math.max(0.1, sweepOf(st))
	local reduced = st.quality == "Reduced"
	local endAt = at + dur
	local R = 11
	local W = 21
	-- Rework r1 (lead, 2 Dec): the drum is an object seen from outside, rolling down the lane away from the camera with the
	-- hare cartwheeling inside it. Its near face stays E_NEAR studs ahead of the camera (the follow camera dashes with the
	-- avatar on a manual cast), its camera-side bars, blades and spikes are culled in the camera cone, and it bursts apart
	-- at the lane end once the camera closes to E_BURST of its centre. Never smaller than 22 across.
	local E_NEAR = 40 -- r1 round b: 32 still 0.62; r1 round a: 26 still filled the frame with the rims (cover 0.63)
	local E_BURST = R + 17
	local nBars = if reduced then 4 else 6
	local bars, blades, spikes = {}, {}, {}
	for i = 1, nBars do
		bars[i] = own(st, "Block", UMBER, Enum.Material.SmoothPlastic, Vector3.one, "BeamCylinder")
		blades[i] = sickle(st, if i % 2 == 0 then RED_HOT else RED)
	end
	local edges = {}
	for i = 1, (if reduced then 2 else nBars) do
		edges[i] = own(st, "Block", GOLD_HOT, Enum.Material.Neon, Vector3.one, "BeamCylinder")
	end
	for i = 1, (if reduced then 8 else 16) do
		spikes[i] = mesh(st, "Shard", { material = Enum.Material.Neon, color = if i % 4 == 0 then CORE else GOLD, outline = false, size = Vector3.one, cframe = PARK })
	end
	local rims = { mesh(st, "RingTorus", { material = Enum.Material.Neon, color = GOLD, outline = false, size = Vector3.one, cframe = PARK }),
		mesh(st, "RingTorus", { material = Enum.Material.Neon, color = GOLD, outline = false, size = Vector3.one, cframe = PARK }) }
	local hub = own(st, "Cylinder", CORE, Enum.Material.Neon, Vector3.one, "BeamCylinder")
	local track = {}
	for i = 1, (if reduced then 4 else 8) do
		track[i] = own(st, "Block", UMBER, Enum.Material.SmoothPlastic, Vector3.one)
	end
	local light = castLight(st, GOLD_HOT, 22)
	local lastChaff = 0
	local burstAt = nil
	local burstCenter = nil
	local angle = 0
	local lastT = nil
	st.performManual = true -- the step part poses the hare on a manual E too: it rides inside the drum
	st.perform = function(t, motion)
		local curl = smooth(window(t, st.windupAt, st.releaseAt))
		local roll = smooth(window(t, st.releaseAt - 0.1, endAt)) * (1 - smooth(window(t, endAt, endAt + 0.3)))
		local outAt = burstAt or (st.tailUntil + 10)
		local inside = smooth(window(t, st.releaseAt - 0.15, st.releaseAt + 0.05)) * (1 - smooth(window(t, outAt, outAt + 0.2)))
		local model = st.model
		if st.drumCenter and inside > 0.001 and model and model.PrimaryPart then
			-- carried to the drum's hub (a pet cast's own dash keeps this small; a manual cast's drum leads the camera)
			local offset = model.PrimaryPart.CFrame:PointToObjectSpace(st.drumCenter - UP * 2.5)
			motion.root = (motion.root or CFrame.identity) * CFrame.new(offset * inside)
		end
		-- cartwheel: the whole body rolls forward about its right axis, legs splayed out as flails
		lift(motion, 3.5 * (1 - inside), math.max(curl, roll))
		motion.root = (motion.root or CFrame.identity) * CFrame.Angles(-(angle % (2 * math.pi)) * math.max(roll, inside), 0, 0)
		pose(motion, "spine", rot(-35, 0, 0), curl * (1 - roll))
		pose(motion, "foreL", rot(80, 0, 30), math.max(roll, inside))
		pose(motion, "foreR", rot(80, 0, -30), math.max(roll, inside))
		pose(motion, "hindL", rot(-80, 0, 30), math.max(curl * 0.5, roll, inside))
		pose(motion, "hindR", rot(-80, 0, -30), math.max(curl * 0.5, roll, inside))
		ears(motion, 70, math.max(curl, roll))
	end
	addLayer(st, function(t)
		local root = casterRoot(st)
		local casterPos = (root and root.Position) or origin
		local floorY = st.floorY or origin.Y
		local spin = if t < st.releaseAt then 8 * window(t, st.windupAt, st.releaseAt) else 13
		if lastT then
			angle += spin * math.max(0, t - lastT)
		end
		lastT = t
		local cam = Workspace.CurrentCamera
		local camPos = cam and cam.CFrame.Position
		local assemble = easeOut(window(t, st.windupAt, st.releaseAt - 0.1), 2.2)
		-- the drum's place on the lane: with the dashing caster (the hare's hub on a pet cast), never nearer the camera
		-- than E_NEAR to its near face, never past the lane's end (law 10: front face 1 stud inside it)
		local center = burstCenter
		if not center then
			local sCaster = flat(casterPos - origin):Dot(dir) + (if st.kind == "pet" then 0 else R + 5)
			local sCam = if camPos then flat(camPos - origin):Dot(dir) + E_NEAR + R else -math.huge
			local s = math.clamp(math.max(sCaster, sCam), R + 1, length - R - 1)
			center = Vector3.new(origin.X, floorY, origin.Z) + dir * s + UP * R
			if t >= st.releaseAt and (t >= endAt or (camPos and flat(center - camPos).Magnitude < E_BURST)) then
				burstAt = t
				burstCenter = center
			end
		end
		st.drumCenter = center
		local bAt = burstAt or math.huge
		local burstK = if burstAt then window(t, bAt, bAt + 0.35) else 0
		local fade = if burstAt then window(t, bAt + 0.1, bAt + 0.6) else 0
		local fly = 1 - assemble -- bars fly in from 18 studs out
		local scatter = burstK * 14
		local toCam = if camPos and (camPos - center).Magnitude > 0.1 then (camPos - center).Unit else -dir
		-- the near face in the camera cone: camera-side bars, blades and spikes fade, so the drum reads from outside with
		-- the hare inside it, and nothing stands between the camera and the hub
		local function nearFace(radial)
			return 0.95 * smooth(clamp01((radial:Dot(toCam) - 0.1) / 0.35))
		end
		for i = 1, nBars do
			local a = angle + (i - 1) / nBars * 2 * math.pi
			local radial = UP * math.cos(a) + dir * math.sin(a)
			local rr = R * (1 + 0.8 * fly) + scatter
			local p = center + radial * rr
			local nf = nearFace(radial)
			local hidden = assemble <= 0.02
			stick(bars[i], p - right * W * 0.5, p + right * W * 0.5, 1.5, if hidden then 1 else math.max(fade, nf))
			if edges[i] then
				local e = p + radial * 0.9
				stick(edges[i], e - right * W * 0.48, e + right * W * 0.48, 0.45, if hidden then 1 else math.max(math.min(1, fade * 1.4), nf))
			end
			-- a red sickle on the bar, its heel at one end, sweeping along the bar and out of the drum face
			local heel = p - right * W * 0.42 + radial * 0.8
			setSickle(blades[i], heel, (right + radial * 0.55).Unit, radial:Cross(right), W * 0.62, 0.5, if hidden then 1 else math.max(fade, nf))
		end
		local nS = #spikes
		for i, h in spikes do
			local endSide = if i <= nS / 2 then -1 else 1
			local j = if i <= nS / 2 then i else i - nS / 2
			local a = angle * 1.0 + (j - 0.5) / (nS / 2) * 2 * math.pi
			local radial = UP * math.cos(a) + dir * math.sin(a)
			local base = center + right * endSide * W * 0.5 + radial * (R + scatter)
			if h then
				h:SetSize(Vector3.new(0.13849, 1, 0.16238) * 4.5 * assemble * (1 - 0.6 * fade))
				h:PivotTo(CFrame.lookAt(base, base + radial, right) * CFrame.Angles(-math.pi / 2, 0, 0))
				h:SetTransparency(if assemble <= 0.02 then 1 else math.max(fade, nearFace(radial)))
			end
		end
		for s, h in rims do
			if h then
				local side = if s == 1 then -1 else 1
				h:SetSize(Vector3.new(2 * (R + scatter), 0.5, 2 * (R + scatter)) * math.max(0.05, assemble))
				h:PivotTo(CFrame.fromMatrix(center + right * side * W * 0.5, dir, right, dir:Cross(right))) -- ring axis across the lane
				h:SetTransparency(if assemble <= 0.02 then 1 else fade)
			end
		end
		if hub then
			hub.Size = Vector3.new(W * 1.02, 1.1, 1.1) * math.max(0.05, assemble) * (1 - 0.8 * burstK)
			hub.CFrame = CFrame.fromMatrix(center + UP * 1.5, right, UP, right:Cross(UP))
			hub.Transparency = if assemble <= 0.02 then 1 else math.max(0.25, fade)
		end
		stamp(st, "drum", (2 * R + 4) * assemble * (1 - burstK))
		moveLight(light, center + UP * 4, 1.4 * assemble * (1 - fade))
		-- the track: umber strips laid behind the rolling drum, fading over the tail
		local travelled = flat(center - origin):Dot(dir) - R
		for i, seg in track do
			local s0 = (i - 1) / #track * length
			local segLen = math.clamp(travelled - s0, 0, length / #track)
			if t >= at and segLen > 0.2 then
				local mid = origin + dir * (s0 + segLen * 0.5)
				seg.Size = Vector3.new(W * 0.7, 0.15, segLen)
				seg.CFrame = CFrame.lookAlong(Vector3.new(mid.X, floorY + 0.1, mid.Z), dir)
				seg.Transparency = 0.35 + 0.65 * window(t, st.tailUntil - 0.6, st.tailUntil)
			else
				seg.Transparency = 1
			end
		end
		-- chaff streams off the drum's foot behind it as it rolls (low, so it never hides the hub)
		if t >= st.releaseAt and not burstAt and t - lastChaff > (if reduced then 0.16 else 0.08) then
			lastChaff = t
			chaff(st, center - dir * (R - 1) - UP * (R - 2.5), 13, 0.9)
		end
		if t >= at and not st.launched then
			st.launched = true
			cue("ThreshRoll", st, center)
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(Vector3.new(center.X, floorY + 0.3, center.Z)), size = 24, lifetime = 0.7, color = TINT_FLOOR })
		end
		if burstAt and not st.burst then
			st.burst = true
			cue("ThreshBurst", st, center)
			chaff(st, center + dir * 3, 20, 1.0)
			grainSpray(st, center + UP * 4 + dir * 3, 18, 0.8)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(Vector3.new(center.X, floorY + 0.3, center.Z)), size = 26, lifetime = 0.6, color = TINT_FLOOR })
			addLayer(st, dustRing(st, Vector3.new(center.X, floorY, center.Z), 4, 14, t, t + 0.9))
		end
		return t < st.tailUntil
	end)
end

-- F · Lodged crop (VORTEX, D-S at the target). Straw stalks stand up across the disc over the wind-up; at release they
-- bend flat in a spiral whorl toward the centre (a crop circle in umber and straw), and the gathered crop twists into a
-- sheaf 14 tall at the centre: eight gold stalks spiralling round a white-hot core, bound by a harvest-red band, with an
-- umber haze behind it. The stalks drag the enemies down with them (Pull, Slow).
function Moves.F(st)
	local fp = st.footprint or {}
	local center = typeof(fp.origin) == "Vector3" and fp.origin or (st.origin or Vector3.zero)
	local radius = fp.radius or 16
	local reduced = st.quality == "Reduced"
	local r0 = st.releaseAt
	-- Rework r1 (lead, 2 Dec): the identity is the flattened crop. Straw bundles (StreakSheaf: nine stalks side by side,
	-- heads at one end) stand round the disc over the wind-up and at release lie flat, radially, heads toward the centre,
	-- each bending at its middle into the whorl (an outer straight half and an inner half turned 50 degrees), under the
	-- red vortex lines. Full 26 bundles of two halves, Reduced 12 of one.
	local n = if reduced then 12 else 26
	local stalks = {}
	for i = 1, n do
		local function bundle(color, material)
			return mesh(st, "StreakSheaf", { material = material, color = color, outline = false, size = Vector3.one, cframe = PARK })
		end
		stalks[i] = {
			outer = bundle(if i % 3 == 0 then GOLD else STRAW, Enum.Material.SmoothPlastic),
			inner = if reduced then nil else bundle(if i % 3 == 0 then GOLD_HOT else GOLD, if i % 3 == 0 then Enum.Material.Neon else Enum.Material.SmoothPlastic),
			r = radius * (0.62 + 0.28 * hash(i * 3.7)), a = (i - 1) / n * 2 * math.pi + (hash(i * 1.3) - 0.5) * 0.18,
		}
	end
	local sheaf = {}
	for i = 1, (if reduced then 5 else 8) do
		sheaf[i] = own(st, "Block", if i % 2 == 0 then GOLD_HOT else GOLD, Enum.Material.Neon, Vector3.one, "BeamCylinder")
	end
	local core = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.one, cframe = PARK })
	local band = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = RED, outline = false, size = Vector3.one, cframe = PARK })
	local haze = own(st, "Cylinder", UMBER, Enum.Material.Glass, Vector3.one, "BeamCylinder")
	local whorl = mesh(st, "SpiralDisc", { material = Enum.Material.SmoothPlastic, color = UMBER, outline = false, transparency = 0.4, size = Vector3.one, cframe = PARK })
	local light = castLight(st, GOLD_HOT, 16)
	local fired = false
	local H = 14
	st.perform = function(t, motion)
		local drum = smooth(window(t, st.windupAt, r0))
		local screw = smooth(window(t, r0 - 0.05, r0 + 0.25)) * (1 - smooth(window(t, r0 + 0.4, st.tailUntil)))
		local beat = math.abs(math.sin((t - st.windupAt) * 26)) * drum * (1 - screw)
		pose(motion, "foreL", rot(30 * beat, 0, 0), 1)
		pose(motion, "foreR", rot(30 * (1 - beat), 0, 0), drum * (1 - screw))
		pose(motion, "head", rot(-20, 0, 0), drum)
		ears(motion, 80, drum + screw)
		motion.root = (motion.root or CFrame.identity) * CFrame.Angles(0, screw * math.pi, 0)
		pose(motion, "spine", rot(-15, 0, 10), screw)
	end
	addLayer(st, function(t)
		local rise = easeOut(window(t, st.windupAt, r0 - 0.05), 2)
		local lodge = smooth(window(t, r0 - 0.05, r0 + 0.2))
		local twist = easeOut(window(t, r0 - 0.05, r0 + 0.22), 2)
		local fade = window(t, r0 + 0.35, st.tailUntil)
		local cam = Workspace.CurrentCamera
		local camPos = cam and cam.CFrame.Position
		for _, s in stalks do
			local out = Vector3.new(math.cos(s.a), 0, math.sin(s.a))
			local tangent = Vector3.new(-out.Z, 0, out.X)
			local base = center + out * s.r + UP * 0.6 -- above the Director's red vortex disc
			local near = camPos and flat(base - camPos).Magnitude < 12
			local L1 = s.r * 0.5 * rise * (1 - 0.15 * fade)
			local L2 = s.r * 0.32 * rise * (1 - 0.15 * fade)
			-- the outer half: upright -> flat along the radius, heads toward the centre
			local d1 = UP * (1 - lodge) + -out * lodge
			d1 = if d1.Magnitude > 1e-3 then d1.Unit else -out
			local up1 = UP * lodge + out * (1 - lodge)
			local tr = if near or rise <= 0.02 then 1 else fade
			if s.outer then
				s.outer:SetSize(Vector3.new(4.6, 0.9, math.max(0.1, L1)))
				s.outer:PivotTo(CFrame.lookAlong(base + d1 * L1 * 0.5, d1, up1))
				s.outer:SetTransparency(tr)
			end
			-- the inner half: from the bend, turned into the whorl (tangent), the grain heads at its tip
			if s.inner then
				local bendAt = base + d1 * L1
				local d2 = UP * (1 - lodge) + (-out * math.cos(rad(50)) + tangent * math.sin(rad(50))) * lodge
				d2 = if d2.Magnitude > 1e-3 then d2.Unit else -out
				s.inner:SetSize(Vector3.new(3.8, 0.9, math.max(0.1, L2)))
				s.inner:PivotTo(CFrame.lookAlong(bendAt + d2 * L2 * 0.5, d2, up1))
				s.inner:SetTransparency(tr)
			end
		end
		stamp(st, "lodge", 9 * rise * (1 - fade))
		-- the sheaf: stalks twisting round the centre, gathered at the band, splayed at the top and the foot
		local h = H * twist * (1 - 0.3 * fade)
		for i, p in sheaf do
			local a0 = (i - 1) / #sheaf * 2 * math.pi
			local turn = rad(110) * twist
			local foot = center + Vector3.new(math.cos(a0), 0, math.sin(a0)) * 2.4
			local waist = center + UP * (h * 0.5) + Vector3.new(math.cos(a0 + turn * 0.5), 0, math.sin(a0 + turn * 0.5)) * 0.7
			local top = center + UP * h + Vector3.new(math.cos(a0 + turn), 0, math.sin(a0 + turn)) * 3.6 -- r01: splay wider so the sheaf reads gold
			if p then
				if h < 0.2 then
					p.Transparency = 1
				else
					-- one straight stalk through foot -> top, bent at the waist by leaning half toward it
					stick(p, foot, (top + waist) * 0.5 + (waist - (foot + top) * 0.5) * 0.6, 0.85, fade)
				end
			end
		end
		stamp(st, "sheaf", h)
		if core then
			core:SetSize(Vector3.new(1.3, math.max(0.1, h * 0.92), 1.3))
			core:PivotTo(CFrame.new(center))
			core:SetTransparency(if h < 0.2 then 1 else math.min(1, 0.05 + fade * 1.3))
		end
		if band then
			band:SetSize(Vector3.new(2.4, 1.2, 2.4) * twist)
			band:PivotTo(CFrame.new(center + UP * h * 0.5))
			band:SetTransparency(if twist <= 0.02 then 1 else fade)
		end
		if haze and cam then
			local away = unitFlat(center - cam.CFrame.Position, Vector3.zAxis)
			haze.Size = Vector3.new(math.max(0.1, h * 0.95), 3.4, 3.4) -- r01: a 5.5 haze read as a brown box
			haze.CFrame = CFrame.new(center + UP * h * 0.52 + away * 1.6) * CFrame.Angles(0, 0, math.pi / 2)
			haze.Transparency = if h < 0.2 then 1 else 0.6 + 0.4 * fade
		end
		if whorl then
			local wr = radius * easeOut(window(t, r0 - 0.1, r0 + 0.12), 2)
			whorl:SetSize(Vector3.new(2 * wr, 0.3, 2 * wr))
			whorl:PivotTo(CFrame.new(center + UP * 0.12) * CFrame.Angles(0, -lodge * 2, 0))
			whorl:SetTransparency(if wr < 0.5 then 1 else 0.4 + 0.6 * fade)
			stamp(st, "front", wr)
		end
		moveLight(light, center + UP * (h + 2), 1.1 * twist * (1 - fade))
		if t >= r0 and not fired then
			fired = true
			cue("LodgeTwist", st, center)
			chaff(st, center + UP * 5, 18, 1.0)
			grainSpray(st, center + UP * H, 12, 0.6)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(center + UP * 0.3), size = radius * 2, lifetime = 0.55, color = TINT_FLOOR })
		end
		return t < st.tailUntil
	end)
end

-- R · Second harvest (RETURN, F-M, two passes). The hare's hind leg throws a sickle of light 16 tall: a harvest-red blade
-- with a white-hot edge spinning upright (facing the follow camera), backed by an umber haze. It loops out along the fan's
-- left edge, across the far arc and back along the right edge into the caster (lateral to the camera, never end-on),
-- trailing Niagara sickle light; reaped stalks fly after it as darts (gold, white-tipped) along the same path.
local R_REACH = 16
function Moves.R(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local radius = fp.radius or 32
	local half = rad(math.min(65, (fp.angle or 140) / 2 - 5))
	local reduced = st.quality == "Reduced"
	local r0 = st.releaseAt
	local p1 = st.parts[1]
	local at = (type(p1) == "table" and p1.at) or st.contactAt
	local total = math.max(0.4, sweepOf(st) * 2)
	local back = at + total
	local blade = sickle(st, RED)
	local edge = sickle(st, CORE)
	local haze = sickle(st, UMBER, Enum.Material.Glass, 0.45)
	local darts = {}
	for i = 1, (if reduced then 5 else 10) do
		darts[i] = { p = own(st, "Block", GOLD, Enum.Material.Neon, Vector3.one), tip = if not reduced then own(st, "Ball", CORE, Enum.Material.Neon, Vector3.one) else nil }
	end
	local light = castLight(st, RED_HOT, 20)
	local lastTrail = 0
	local caught = false
	-- the loop: u 0 -> 1 over the two passes; out on the left, across the far arc, back on the right
	local function path(u)
		local uu = clamp01(u)
		local r = radius * 0.86 * math.sin(math.pi * uu) ^ 0.55
		local a = -half + 2 * half * uu
		return origin + (dir * math.cos(a) + right * math.sin(a)) * r + UP * (R_REACH * 0.55)
	end
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, r0, 0.15, 0.3)
		hindKick(motion, 1, load, strike)
		pose(motion, "spine", rot(-8, -25, 0), load)
		pose(motion, "spine", rot(0, 30, 0), strike)
		ears(motion, 30, load + strike)
		local catch = smooth(window(t, back - 0.15, back + 0.05)) * (1 - smooth(window(t, back + 0.1, back + 0.4)))
		pose(motion, "head", rot(25, 0, 0), catch)
		lift(motion, 1.5, catch)
	end
	addLayer(st, function(t)
		local form = easeOut(window(t, st.windupAt + 0.1, r0), 2)
		local fade = window(t, back, back + 0.3)
		local u = window(t, r0, back)
		local pos
		if t < r0 then
			local src = hindPoint(st) or (origin + UP * 2)
			pos = src + UP * (R_REACH * 0.5 * form) - dir * 1.5
		else
			pos = path(u)
		end
		local cam = Workspace.CurrentCamera
		local toCam = if cam then unitFlat(cam.CFrame.Position - pos, -dir) else -dir
		local spinA = (t - st.windupAt) * (if t < r0 then 6 else 20)
		-- spinning upright in the plane facing the camera: heel -> tip rotates about the face normal
		local n = (toCam + UP * 0.15).Unit
		local inPlaneX = UP:Cross(n).Unit
		local d = (UP * math.cos(spinA) + inPlaneX * math.sin(spinA)).Unit
		local reach = R_REACH * (0.35 + 0.65 * form) * (1 - 0.4 * fade)
		local heel = pos - d * reach * 0.5
		setSickle(blade, heel, d, n, reach, 0.7, fade ^ 1.3)
		setSickle(edge, heel + n * 0.2, d, n, reach * 0.82, 0.4, math.min(1, fade * 1.5))
		setSickle(haze, heel - n * 0.8, d, n, reach * 1.15, 0.9, 0.45 + 0.55 * fade)
		stamp(st, "thrownSickle", reach * (1 - fade))
		moveLight(light, pos + toCam * 3, 1.3 * form * (1 - fade))
		if t >= r0 and t < back and t - lastTrail > (if reduced then 0.12 else 0.06) then
			lastTrail = t
			trail(st, pos, 12, 0.45)
		end
		-- darts: reaped stalks rise from the fan floor and chase the sickle along its path, a beat behind
		for i, dart in darts do
			local lag = 0.05 + i * 0.035
			local du = u - lag
			local launch = window(t, r0 + i * 0.02, r0 + i * 0.02 + 0.12)
			if t < r0 + i * 0.02 or du < -0.05 then
				stick(dart.p, PARK.Position, PARK.Position, 0.3, 1)
				if dart.tip then
					dart.tip.Transparency = 1
				end
			else
				local p = path(du) + UP * ((hash(i * 2.3) - 0.5) * 4 - 2) + right * ((hash(i * 5.1) - 0.5) * 3)
				local ahead = path(du + 0.03) + UP * ((hash(i * 2.3) - 0.5) * 4 - 2) + right * ((hash(i * 5.1) - 0.5) * 3)
				local go = ahead - p
				local dv = if go.Magnitude > 1e-3 then go.Unit else dir
				local tail = p - dv * 3.2 * launch
				stick(dart.p, tail, p, 0.32, fade)
				if dart.tip then
					dart.tip.Size = Vector3.one * 0.55
					dart.tip.CFrame = CFrame.new(p)
					dart.tip.Transparency = fade
				end
			end
		end
		if t >= r0 and not st.launched then
			st.launched = true
			cue("SickleThrow", st, pos)
			burst(st, "Energy", "Starburst", { at = cameraFacing(pos), size = 8, lifetime = 0.22, color = TINT_RED })
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(origin + dir * radius * 0.5 + UP * 0.3), size = radius * 1.4, lifetime = 0.8, color = TINT_FLOOR })
		end
		if t >= back and not caught then
			caught = true
			cue("SickleCatch", st, pos)
			grainSpray(st, pos, 10, 0.5, TINT_RED)
		end
		return t < st.tailUntil
	end)
	addLayer(st, dustRing(st, origin, 5, radius * 0.95, r0, r0 + 1.0))
end

-- ── Q set piece: the sky turns harvest gold, one per client ─────────────────────────────────────────────────────
-- Goes through the shared SkySetPiece arbiter (batch 4 b4sky): it captures the base once for every overlapping sky cast
-- and restores it when the last one ends; L07 never saves or restores Lighting itself.
local SkySetPiece = optional(controllers, "SkySetPiece")
local ashSky = nil -- the live harvest sky (name kept for the Studio Debug/Stop entry points)

local function acquireSky(st, center)
	if ashSky and not ashSky.done then
		if st.tailUntil > ashSky.untilAt then
			ashSky.untilAt = st.tailUntil
		end
		return ashSky
	end
	local sk = { center = center, startAt = st.windupAt + 0.3, fullAt = st.windupAt + 1.2, untilAt = st.tailUntil,
		reduced = st.quality == "Reduced" }
	local piece = SkySetPiece and SkySetPiece.Push("L07")
	sk.piece = piece
	if piece and piece:Base("Atmosphere", "Color") ~= nil then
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
	if not sk.piece then
		return
	end
	local on = smooth(window(now, sk.startAt, sk.fullAt))
	local off = smooth(window(now, sk.untilAt - 0.8, sk.untilAt))
	local camera = Workspace.CurrentCamera
	local d = if camera then (camera.CFrame.Position - sk.center).Magnitude else 0
	local near = 1 - clamp01((d - 110) / 60)
	local amount = math.min(on, 1 - off) * near
	sk.amount = amount
	-- Harvest gold: a warm late-afternoon grade and a gold haze; the straw field stays pale, the red scythe stays red.
	local a = sk.atmo
	sk.piece:Set({
		ColorCorrection = { Saturation = 0.08 * amount, Brightness = -0.04 * amount, Contrast = 0.1 * amount,
			TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(255, 230, 186), amount) },
		Atmosphere = a and {
			Color = a.Color:Lerp(SKY_GOLD, amount),
			Decay = a.Decay:Lerp(Color3.fromRGB(196, 112, 44), amount),
			Haze = a.Haze + ((if sk.reduced then 1.2 else 1.8) - a.Haze) * amount,
			Glare = a.Glare + (0.6 - a.Glare) * amount,
			Density = a.Density + (math.max(a.Density, 0.34) - a.Density) * amount,
		} or nil,
	})
end

-- Q · Golden field (SPIN, MULTI D-XL x2 at the landing). Timeline (Decisions): the hare thumps; straw wheat rises across
-- the whole field to 14 in a second, swaying; the sky turns harvest gold; it leaps 30 and a harvest-red scythe forms on
-- its hind leg (a snath of light rising 16 above it, a blade reaching out and down to the field rim); one full turn round
-- the contact cuts every stalk at the base as the blade passes (part 1), and the grain explodes upward in gold columns up
-- to 50 tall (part 2, +0.7 s). The held peak is the scythe mid-turn above the swaying field, the hare 30 up.
local Q_STALK = 14 -- studs: the field's height (roster)
local Q_TURN = 0.5 -- seconds for the one full turn, centred so the blade is on the far side at contact
local Q_TIP_R = 38 -- studs: the blade tip's radius at the field (D-XL 40, the tip curve reaches the rim)
local Q_SNATH = 16 -- studs the snath rises above the hind foot (the scythe's top ~46-48)
function Moves.Q(st)
	local fp = st.footprint or {}
	local partsFp = fp.parts or {}
	local cutFp = partsFp[1] or {}
	local center = typeof(cutFp.origin) == "Vector3" and cutFp.origin or (st.origin or Vector3.zero)
	local fieldR = cutFp.radius or 40
	local floorY = center.Y
	local reduced = st.quality == "Reduced"
	local w0 = st.windupAt
	local r0 = st.releaseAt
	local cutAt = partAt(st, 1)
	local blowAt = partAt(st, 2)
	-- Studio r01: the turn now runs from just after release to the contact, so the held peak (release) shows the formed
	-- blade on the far side of the field and the turn ends there again as the cut lands.
	-- Rework r1 (lead, 2 Dec): hold mid-turn. The turn is centred on the release (the held frame), so the blade is half way
	-- round with the field cut on the swept side and still standing on the uncut side; it ends just after the server cut.
	-- r1 round d: half the turn falls exactly on the hold (r0 + 0.04) and the turn ends on the server cut (part 1).
	local turnMid = r0 + 0.04
	local turnEnd = math.max(cutAt, turnMid + Q_TURN * 0.5)
	local turnStart = turnMid - (turnEnd - turnMid)
	local riseStart = w0 + 0.3
	local casterStart = typeof(st.origin) == "Vector3" and st.origin or center
	acquireSky(st, center)
	-- The blade's azimuth: one full turn, placed so the blade points away from the camera (the far side) at contact.
	local away = -towardCamera(center)
	local azAway = math.atan2(away.Z, away.X)
	-- r1 round a: pointing away at the hold the blade foreshortened to a red line. It now starts across the view, sweeps
	-- the camera side first (culled anyway) and is side-on at the hold, the far half of the field still standing.
	local az0 = azAway + math.pi / 2
	-- r1 round c: the camera that films the hold is not the cast-start camera (a manual Q leaps the avatar and its camera,
	-- and the gate frames its hold), so the blade's azimuth is taken from the live camera's view direction every frame:
	-- it starts across the view, sweeps the camera side first and is side-on at mid-turn, the far half still standing.
	local function liveAz0()
		local cam = Workspace.CurrentCamera
		if not cam then
			return az0
		end
		local look = unitFlat(cam.CFrame.LookVector, away)
		return math.atan2(look.Z, look.X) + math.pi / 2
	end
	local function swept(t)
		return 2 * math.pi * smooth(window(t, turnStart, turnEnd))
	end
	-- The field: straw stalks on a golden-angle spiral across the disc, rising outward from the thump.
	-- Studio r01: 48 thin stalks read as a sparse stand; 80 wider sheaves (no ball heads, within the own-part cap).
	local n = if reduced then 34 else 80
	local field = {}
	for i = 1, n do
		local u = (i - 0.5) / n
		local r = fieldR * 0.97 * math.sqrt(u)
		local a = i * 2.39996
		field[i] = {
			p = own(st, "Block", if i % 4 == 0 then STALK else STRAW, Enum.Material.SmoothPlastic, Vector3.one, "WheatStalk"),
			head = nil,
			pos = center + Vector3.new(math.cos(a), 0, math.sin(a)) * r,
			az = a, r = r, h = Q_STALK * (0.85 + 0.3 * hash(i * 1.7)), phase = hash(i * 3.1) * 6.28,
			fly = 0.5 + 0.5 * hash(i * 7.9), cutAt = nil,
		}
	end
	-- Rework r1 (lead: "sparse thin sticks"): dense wheat clumps (SpikeCluster, seven stalks from one root) between the sheaves.
	local nC = if reduced then 26 else 88
	for i = 1, nC do
		local u = (i - 0.5) / nC
		local r = fieldR * 0.95 * math.sqrt(u)
		local a = i * 2.39996 + 1.2
		table.insert(field, {
			m = mesh(st, "SpikeCluster", { material = Enum.Material.SmoothPlastic, color = if i % 5 == 0 then STALK else STRAW, outline = false, size = Vector3.one, cframe = PARK }),
			pos = center + Vector3.new(math.cos(a), 0, math.sin(a)) * r,
			az = a, r = r, h = Q_STALK * (0.8 + 0.3 * hash(i * 2.9)), phase = hash(i * 6.1) * 6.28,
			fly = 0.5 + 0.5 * hash(i * 8.3), cutAt = nil, w = 5 + 2 * hash(i * 5.3),
		})
	end
	-- Studio r01: DiscRipple's gaps showed the lit floor as a bright bullseye; a solid burnt-umber earth disc is the dark layer.
	local earth = own(st, "Cylinder", UMBER, Enum.Material.SmoothPlastic, Vector3.one)
	-- The scythe: a harvest-red blade, a white-hot edge, an umber haze behind it and a snath of light.
	local blade = sickle(st, RED)
	local edge = sickle(st, CORE)
	local haze = sickle(st, UMBER, Enum.Material.Glass, 0.45)
	local snath = own(st, "Block", RED_HOT, Enum.Material.Neon, Vector3.one, "BeamCylinder")
	local columns = {}
	for i = 1, (if reduced then 6 else 12) do
		local u = (i - 0.5) / (if reduced then 6 else 12)
		local a = i * 2.39996 + 0.7
		columns[i] = { h = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = if i % 3 == 0 then CORE elseif i % 2 == 0 then GOLD_HOT else GOLD, outline = false, size = Vector3.one, cframe = PARK }),
			pos = center + Vector3.new(math.cos(a), 0, math.sin(a)) * fieldR * 0.85 * math.sqrt(u), top = 20 + 30 * hash(i * 4.3) }
	end
	local light = castLight(st, GOLD_HOT, 50)
	local lastTrail = 0
	st.perform = function(t, motion)
		local thump = math.sin(math.pi * window(t, w0, w0 + 0.3))
		pose(motion, "hindL", rot(-35, 0, 0), thump)
		pose(motion, "hindR", rot(-35, 0, 0), thump)
		lift(motion, -0.6, thump)
		local crouch = smooth(window(t, w0 + 0.3, r0 - 0.75)) * (1 - smooth(window(t, r0 - 0.75, r0 - 0.6)))
		pose(motion, "spine", rot(-18, 0, 0), crouch)
		ears(motion, 60, crouch)
		local air = smooth(window(t, r0 - 0.75, r0 - 0.5)) * (1 - smooth(window(t, r0 + 0.6, r0 + 0.85)))
		pose(motion, "spine", rot(20, 0, 0), air)
		pose(motion, "foreL", rot(60, 0, 0), air)
		pose(motion, "foreR", rot(60, 0, 0), air)
		pose(motion, "hindL", rot(-50, 0, 0), air)
		pose(motion, "hindR", rot(-70, 0, -40), air) -- the scythe leg out to the side
		ears(motion, 80, air)
		-- one full turn: the hare spins with its scythe
		motion.root = (motion.root or CFrame.identity) * CFrame.Angles(0, -swept(t), 0)
	end
	-- The thump.
	addLayer(st, function(t)
		if t >= w0 + 0.05 and not st.thumped then
			st.thumped = true
			cue("Thump", st, casterStart)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(casterStart + UP * 0.3), size = 22, lifetime = 0.6, color = TINT_FLOOR })
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(casterStart + UP * 0.3), size = 18, lifetime = 0.8, color = TINT_FLOOR })
		end
		stamp(st, "thump", 1 - window(t, w0, w0 + 0.4))
		return t < w0 + 0.45
	end)
	-- The field: rise, sway, cut as the blade passes, burst upward with the grain.
	addLayer(st, function(t)
		local cam = Workspace.CurrentCamera
		local camPos = cam and cam.CFrame.Position
		local root = casterRoot(st)
		local casterPos = (root and root.Position) or casterStart
		local blow = window(t, blowAt, blowAt + 0.9)
		local gone = window(t, blowAt + 0.35, blowAt + 1.3)
		local fieldFade = window(t, st.tailUntil - 0.6, st.tailUntil)
		local sw = swept(t)
		local shown = 0
		for i, s in field do
			local delay = 0.4 * s.r / fieldR
			local rise = easeOut(window(t, riseStart + delay, riseStart + delay + 0.6), 2)
			-- camera rules: nothing within 14 of the camera, within 6 of the caster's start, or in the camera -> caster cone
			local culled = false
			if camPos then
				local fromCam = flat(s.pos - camPos)
				local toCaster = flat(casterStart - camPos)
				local inCone = toCaster.Magnitude > 1 and fromCam.Magnitude > 0.1 and fromCam.Magnitude < toCaster.Magnitude + 4
					and fromCam.Unit:Dot(toCaster.Unit) > math.cos(rad(22))
				culled = fromCam.Magnitude < 14 or flat(s.pos - casterStart).Magnitude < 6 or inCone
			end
			if not s.cutAt and t >= turnStart then
				local rel = (s.az - liveAz0()) % (2 * math.pi)
				if sw >= rel or t >= turnEnd then
					s.cutAt = t
					if not reduced and i % 12 == 0 then
						grainSpray(st, s.pos + UP * 2, 7, 0.5)
					end
				end
			end
			local sway = math.sin(t * 2.2 + s.phase) * rad(7)
			local swayDir = Vector3.new(math.cos(s.phase), 0, math.sin(s.phase))
			local base, tip
			if not s.cutAt then
				base = s.pos
				local up = (UP * math.cos(sway) + swayDir * math.sin(sway)).Unit
				tip = base + up * s.h * rise
			else
				-- cut at the base: the stalk falls along the blade's travel, then flies up with the grain
				local f = smooth(window(t, s.cutAt, s.cutAt + 0.3))
				local radial = Vector3.new(math.cos(s.az), 0, math.sin(s.az))
				local tangent = Vector3.new(-radial.Z, 0, radial.X)
				local lay = (UP * (1 - 0.8 * f) + tangent * 0.8 * f + radial * 0.2 * f).Unit
				base = s.pos + UP * (1.2 + 40 * s.fly * easeOut(blow, 2))
				local spin = blow * 6 * s.fly
				local dirv = (lay * math.cos(spin) + radial * math.sin(spin)).Unit
				tip = base + dirv * (s.h - 1.2)
			end
			local tr = if culled or rise <= 0.02 then 1 else math.max(gone, fieldFade)
			if s.p then
				stick(s.p, base, tip, 1.9, tr, 0.5)
			elseif s.m then
				local span = tip - base
				local len = span.Magnitude
				if len < 0.1 or tr >= 0.999 then
					s.m:SetTransparency(1)
				else
					local yv = span.Unit
					local xv = Vector3.new(math.cos(s.phase), 0, math.sin(s.phase))
					xv = xv - yv * xv:Dot(yv)
					xv = if xv.Magnitude > 1e-3 then xv.Unit else yv:Cross(Vector3.zAxis).Unit
					s.m:SetSize(Vector3.new(0.82439 * s.w, len, 0.61883 * s.w))
					s.m:PivotTo(CFrame.fromMatrix(base, xv, yv))
					s.m:SetTransparency(tr)
				end
			end
			if s.head then
				s.head.Size = Vector3.new(1.0, 2.2, 1.0) * rise
				s.head.CFrame = CFrame.lookAt(tip, tip + (tip - base), Vector3.xAxis) * CFrame.Angles(-math.pi / 2, 0, 0)
				s.head.Transparency = tr
			end
			if tr < 1 then
				shown += 1
			end
		end
		local riseAll = easeOut(window(t, riseStart, riseStart + 1.0), 2)
		stamp(st, "field", Q_STALK * riseAll * (if shown > 0 then 1 else 0) * (1 - gone))
		if earth then
			local er = fieldR * riseAll
			earth.Size = Vector3.new(0.3, 2 * er, 2 * er)
			earth.CFrame = CFrame.new(center + UP * 0.12) * CFrame.Angles(0, 0, math.pi / 2)
			earth.Transparency = if er < 1 then 1 else 0.12 + 0.88 * fieldFade
			stamp(st, "front", er)
		end
		if t >= riseStart and not st.risen then
			st.risen = true
			cue("FieldRise", st, center)
		end
		return t < st.tailUntil
	end)
	-- The scythe: forms on the hind leg at the top of the leap, one full turn, fades as the hare lands.
	addLayer(st, function(t)
		local form = easeOut(window(t, turnStart - 0.45, turnStart - 0.05), 2) -- r1: formed before the turn starts
		local fade = window(t, turnEnd + 0.05, turnEnd + 0.45)
		local H = hindPoint(st) or (center + UP * 30)
		if form <= 0.01 then
			setSickle(blade, H, UP, Vector3.xAxis, 0, 0.5, 1)
			setSickle(edge, H, UP, Vector3.xAxis, 0, 0.5, 1)
			setSickle(haze, H, UP, Vector3.xAxis, 0, 0.5, 1)
			stick(snath, H, H, 0.9, 1)
			return t < r0
		end
		local az = liveAz0() + swept(t)
		local out = Vector3.new(math.cos(az), 0, math.sin(az))
		local tangent = Vector3.new(-out.Z, 0, out.X)
		local tipPos = Vector3.new(H.X, floorY + 1.5, H.Z) + out * Q_TIP_R
		local d = tipPos - H
		local reach = d.Magnitude * form * (1 - 0.3 * fade)
		local nrm = d:Cross(tangent)
		local cam = Workspace.CurrentCamera
		local awayCam = if cam then (H - cam.CFrame.Position).Unit else -UP
		-- Studio r01: cull the near arc. While the blade points back at the camera it fades to a ghost, so it never
		-- sweeps a red plane across the view (manual casts leap the avatar and its camera 30 up beside the blade).
		local camCull = 0
		if cam then
			local toCam = flat(cam.CFrame.Position - H)
			if toCam.Magnitude > 0.1 then
				camCull = 0.9 * smooth(clamp01((out:Dot(toCam.Unit) - 0.1) / 0.45))
			end
		end
		setSickle(blade, H, d, nrm, reach, 1.2, math.max(fade ^ 1.3, camCull))
		setSickle(edge, H - awayCam * 0.3, d, nrm, reach * 0.9, 0.6, math.max(math.min(1, fade * 1.5), camCull))
		setSickle(haze, H + awayCam * 1.5, d, nrm, reach * 1.1, 1.6, math.max(0.45 + 0.55 * fade, camCull))
		local snathTop = H + (UP * Q_SNATH - out * 3) * form
		stick(snath, H - out * 0.5, snathTop, 0.9, fade)
		stamp(st, "scythe", ((snathTop.Y - floorY)) * (1 - fade))
		moveLight(light, H + UP * 4, 1.6 * form * (1 - fade))
		if t >= turnStart and t <= turnEnd and t - lastTrail > (if reduced then 0.08 else 0.04) then
			lastTrail = t
			trail(st, H + d * 0.7, 18, 0.45)
		end
		if t >= r0 - 0.15 and not st.formed then
			st.formed = true
			cue("ScytheForm", st, H)
			burst(st, "Energy", "Starburst", { at = cameraFacing(H), size = 10, lifetime = 0.25, color = TINT_RED })
		end
		if t >= cutAt and not st.cut then
			st.cut = true
			cue("ScytheTurn", st, center)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(center + UP * 0.3), size = fieldR * 2, lifetime = 0.7, color = TINT_FLOOR })
		end
		return t < turnEnd + 0.5
	end)
	-- Phase 2: the grain explodes upward in gold columns across the field.
	addLayer(st, function(t)
		if t < blowAt then
			return true
		end
		local k = easeOut(window(t, blowAt, blowAt + 0.25), 2)
		local fade = window(t, blowAt + 0.45, blowAt + 1.2)
		local tallest = 0
		for i, c in columns do
			if c.h then
				local h = c.top * k * (1 - 0.4 * fade)
				c.h:SetSize(Vector3.new(1.6 * (1 - 0.6 * fade), math.max(0.1, h), 1.6 * (1 - 0.6 * fade)))
				c.h:PivotTo(CFrame.new(c.pos))
				c.h:SetTransparency(0.05 + 0.95 * fade)
				tallest = math.max(tallest, h)
			end
		end
		stamp(st, "grainBurst", tallest * (1 - fade))
		if not st.blown then
			st.blown = true
			cue("GrainBurst", st, center)
			for i, c in columns do
				if not reduced or i % 2 == 0 then
					grainSpray(st, c.pos + UP * c.top * 0.5, 16, 0.9)
				end
				if i % 3 == 0 then
					chaff(st, c.pos + UP * 6, 22, 1.2)
				end
			end
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(center + UP * 0.3), size = fieldR * 1.8, lifetime = 1.0, color = TINT_FLOOR })
		end
		return fade < 1
	end)
	addLayer(st, dustRing(st, center, 6, fieldR * 0.95, cutAt, cutAt + 1.3))
end

-- ── Event handling ───────────────────────────────────────────────────────────────────────────────
local recent = {}
L07.Recent = recent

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
	st.reap = type(kit.hook) == "table" and kit.hook.reap or nil -- the grains this cast will reap (op "reap", H4)
	local move = Moves[st.slot]
	if move then
		local ok, err = pcall(move, st)
		if not ok then
			noteError(err)
			warn("[L07] " .. tostring(err))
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
		if next(grains) then
			for id in grains do
				dropGrain(id)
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
		if st.perform and (st.kind == "pet" or st.performManual) then -- r1: E carries the hare inside its drum on a manual cast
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
		L07.Stats.poseMicros += us
		L07.Stats.poseFrames += 1
		L07.Stats.poseMaxMicros = math.max(L07.Stats.poseMaxMicros, us)
	end
	-- Skinned rig (p2): a cast that ended mid-pose releases its bones (applyBonePose resets what it no longer poses).
	for model, rig in boneRigs do
		if rig and next(rig.touched) and not petMotions[model] then
			pcall(applyPose, model, {})
		end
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
	if not L07.frozen then
		local ok, err = pcall(stepSky, now)
		if not ok then
			noteError(err)
		end
		ok, err = pcall(stepGrains, now)
		if not ok then
			noteError(err)
		end
	end
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function L07.Start()
	if started then
		return
	end
	started = true
	L07.connections = {}
	RunService:BindToRenderStep("L07SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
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
		if not remote or L07.stopped then
			return
		end
		L07.connections[#L07.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
			if kind == "CastVerb" then
				local okVerb, errVerb = pcall(onGrainVerb, payload) -- the hook's grain (plant / reap); onEvent ignores verbs
				if not okVerb then
					noteError(errVerb)
				end
			end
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

function L07.Debug()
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
	return { stats = stats, pose = L07.Stats, live = live, sky = ashSky ~= nil,
		species = Species ~= nil, speciesEffects = Species and (function()
			local out = {}
			for k in Species do
				table.insert(out, k)
			end
			return out
		end)() or nil }
end

-- Studio capture helper: wait for the next L07 cast of `slot` (optionally `kind` "avatar"/"pet"), then freeze the
-- Cast Director clock (which also holds these layers) at st[field] + offset. Returns the cast's clocks.
function L07.WaitFreeze(slot, field, offset, kind, timeout)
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
		L07.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

function L07.FreezeAt(castId, field, offset)
	local st = casts[castId]
	if not IS_STUDIO or not st then
		return { error = "no cast" }
	end
	if Director and Director.Thaw then
		Director.Thaw()
	end
	L07.frozen = false
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	local deadline = os.clock() + 10
	while clockOf(castId) < target and os.clock() < deadline do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		L07.frozen = true
	end
	return { castId = castId, frozenAt = clockOf(castId) - st.windupAt }
end

function L07.Thaw()
	L07.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy (bindings, listeners, live casts, the ash sky, hidden bodies) and require a fresh clone.
function L07.Stop()
	L07.stopped = true
	RunService:UnbindFromRenderStep("L07SpeciesLayers")
	for _, c in L07.connections or {} do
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

function L07.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	L07.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("L07StudioBridge")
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

function L07.LayerLog(castId)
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
function L07.Probe(effect, at, size)
	if not IS_STUDIO or not Flip then
		return nil
	end
	local ok, h = pcall(Flip.Burst, LIB, effect or "FireBurst", { at = CFrame.new(at or Vector3.new(10, 10, 340)), size = size or 40, castId = "l18probe",
		quality = "Full", speciesId = KIT_ID, color = TINT, loopFor = 3 })
	return { ok = ok, handle = ok and h ~= nil, err = (not ok) and tostring(h) or nil, budget = Flip.Budget and Flip.Budget("l18probe") }
end

-- Studio bench: re-pose cost of n L07 atlas bodies with a full cast pose (the re-pose is per L07 body only).
function L07.Bench(n, frames)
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

L07.Moves = Moves

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("L07StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "L07StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = L07[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

L07.Start()

return L07
