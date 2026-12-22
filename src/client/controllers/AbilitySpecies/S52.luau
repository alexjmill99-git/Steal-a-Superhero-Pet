--!nonstrict
-- S52 Orbithorn species layers for the pet ability overhaul (Phase 4 batch 3, claude-ability-s52-1201).
--
-- Kit: Shared.Pets.AbilityKits.S52 (roster-2 "S52 Orbithorn": sorcery of the spheres, Tier 3, Heavy). This module
-- draws what is specific to the species on top of the Cast Director's shared spectacle stack: the brass rings (cast
-- geometry built here from studded brass segments, so a ring's near arc can be culled out of the follow camera's
-- cone), the ice moons and planets, the hero meshes (VfxMeshPool), the Niagara layers (AbilityFlipbookPlayer: shared
-- Energy/Impact bakes plus the species bakes in Shared.Vfx.S52OrbithornNiagara) and the cast performance of the
-- AtlasPetRig narwhal. The avatar's body belongs to the universal cast clip (AvatarCastAnimator); S52 only carries
-- its rings at that clip's casting hand.
--
-- Hook, Orbits (server op "orbit"): every live moon of every S52 caster is drawn here from abilityKit.hook.orbit
-- (the caster's full moon list after each cast) on the server clock, riding a brass arm of its ring round the caster's
-- current position; a CastPulse { beat = "orbit" } is a strike (flash on the moon, burst at the point), orbitEnd or a
-- moon missing from the next list sends it away.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "S52" (orbit pulses: kit == "S52"). It listens to EchowingNet.CastFX
-- itself; the Cast Director loads it from controllers/AbilitySpecies.
--
-- Clocks: every cast layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at, tailUntil)
-- on CastDirector.Clock(castId), so hit-stop pauses them; casts end on the cast clock only (batch 1 G19). Moons run on
-- the server clock (they outlive their casts) and hold while a Studio freeze is on.
-- Performance: the narwhal's groups are keyed through one channel map (CHANNEL), re-posed at Character + 2 after
-- PetController's BulkMoveTo while an S52 pet cast is active.
-- Law 11: every species part (pooled handles, ring segments, moons, planets) fades through GroundReaction's
-- WarningFactor at no lower than the floor when its bottom is under floor + 4.
--
-- Studio entry: S52.Debug(), S52.WaitFreeze(slot, field, offset, kind), S52.FreezeAt, S52.Thaw, S52.LayerLog,
-- S52.Bench(n), S52.Moons(), through Players.LocalPlayer.S52StudioBridge.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")

local S52 = {}

local KIT_ID = "S52"
local player = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local UP = Vector3.yAxis
local TAU = math.pi * 2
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
local MeshKit = optional(Vfx, "MeshKit") -- soft-hero retrofit G08: ArcSegment rings, SphereShell balls
local SPECIES_LIB = "Orbithorn" -- species Niagara library (S52OrbithornNiagara, registered at module start, S35's pattern)
local Species = nil
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("S52OrbithornNiagara")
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
local CORE = Color3.fromRGB(255, 238, 200) -- warm white-gold
-- Review 1 Dec: brass read yellow-gold (S12/S57/S30's family). Antique brass-bronze: an olive-brown metal body, darker,
-- with a warm (not yellow) highlight on the lit marks.
local BRASS = Color3.fromRGB(76, 60, 34) -- antique brass-bronze body (lit Metal reads lighter than its swatch)
local BRASS_LIGHT = Color3.fromRGB(150, 118, 70)
local BRASS_DARK = Color3.fromRGB(46, 36, 20)
local BRASS_GLOW = Color3.fromRGB(206, 142, 92) -- warm highlight: lit marks and sparks (copper-warm, never lemon gold)
local COLUMN_GLOW = Color3.fromRGB(255, 214, 150) -- the Q column's warm white-gold body
local NIGHT = Color3.fromRGB(14, 20, 50) -- night blue (the palette dark)
local NIGHT_RIM = Color3.fromRGB(70, 96, 170)
local ICE = Color3.fromRGB(176, 214, 246) -- the moons (third accent)
local IVORY = Color3.fromRGB(238, 228, 204) -- tusk shards
local TINT = { emissive = BRASS_GLOW, core = CORE, dark = NIGHT }
local TINT_ICE = { emissive = ICE, core = CORE, dark = NIGHT }

-- Anatomical channel -> AtlasPetRig group (narwhal: the tusk is FaceJaw under Head; CastOrigin rides Emitter).
-- A rebuilt rig is a map edit here.
local CHANNEL = {
	spine = "Body",
	head = "Head",
	jaw = "FaceJaw",
	tusk = "FaceJaw",
	finL = "FinL",
	finR = "FinR",
	tail = "Tail",
	emitter = "Emitter",
}

local casts = {} -- castId -> state
local stats = { accepted = 0, ignored = 0, frames = 0, errors = 0, lastError = nil, meshDenied = 0, recent = {}, strikes = 0, moonsDrawn = 0 }
local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end
local started = false
local routed = false

-- ── Audio envelope hooks (no sounds yet; S52/deliver/audio-cues.md lists the cues) ─────────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function S52.SetAudioHook(fn)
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

local function fadeTo(transparency, opacity)
	return 1 - (1 - transparency) * opacity
end

-- A frame whose UpVector is `normal` (a ring's plane normal); `hint` picks the in-plane X axis.
local function planeFrame(centre, normal, hint)
	local n = normal.Unit
	local x = hint or Vector3.xAxis
	x = x - n * x:Dot(n)
	if x.Magnitude < 1e-3 then
		x = Vector3.zAxis - n * n.Z
	end
	return CFrame.fromMatrix(centre, x.Unit, n)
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
-- windupAt, per named layer.
local layerLogs = {}
local layerOrder = {}
local function stamp(st, name, amount)
	if not st or not st.t or not amount or amount <= 0 or not st.windupAt then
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

-- ── Law 11 ───────────────────────────────────────────────────────────────────────────────────────
local LAW11_LOW = 4

local function law11Factor(p, floorY)
	if not (Ground and Ground.WarningFactor) then
		return 1
	end
	-- GroundReaction ignores points more than 3 studs under a warning's floor: test the column at no lower than the floor (B7).
	if floorY and p.Y < floorY then
		p = Vector3.new(p.X, floorY, p.Z)
	end
	local ok, f = pcall(Ground.WarningFactor, p, true)
	return if ok and type(f) == "number" then f else 1
end

local function bottomOf(part)
	local cf, s = part.CFrame, part.Size
	local hy = math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z
	return math.min(part.Position.Y - hy * 0.5, part.Position.Y - s.Y * 0.5)
end

-- Sets an own part's transparency with the law 11 fade applied.
local function setAlpha(part, transparency, floorY)
	if transparency < 1 and floorY and bottomOf(part) < floorY + LAW11_LOW then
		local f = law11Factor(part.Position, floorY)
		if f < 1 then
			transparency = fadeTo(transparency, f)
			stats.law11Faded = (stats.law11Faded or 0) + 1
		end
	end
	if part.Transparency ~= transparency then
		part.Transparency = transparency
	end
end

-- Pooled handles: the element sets the unfaded value each frame; this pass fades it (S13's law11Handle).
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

-- ── Pooled hero meshes ───────────────────────────────────────────────────────────────────────────
local function mesh(st, name, opts, poolId)
	if not Pool then
		return nil
	end
	opts = opts or {}
	opts.castId = poolId or st.castId
	opts.quality = st.quality
	opts.lifetime = opts.lifetime or 120 -- leak guard only; casts end on the cast clock
	opts.cframe = opts.cframe or CFrame.new(0, -4096, 0)
	local metal = opts.metal
	opts.metal = nil
	local ok, h = pcall(Pool.Acquire, name, opts)
	if not ok or not h then
		stats.meshDenied += 1
		return nil
	end
	if metal then
		-- Brass: the pool only hands out energy materials; a brass construct is lit Metal (reset on the next Acquire).
		h.Part.Material = Enum.Material.Metal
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
	if library == SPECIES_LIB and not (Species and Species[effect]) then
		return nil -- not baked or uploaded yet: the shared layers still carry the stage
	end
	opts.castId = poolId or st.castId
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
	if h and st.flips then
		table.insert(st.flips, h)
	end
	return h
end

local beamHolder
local function attachment(st, position)
	if not beamHolder or not beamHolder.Parent then
		beamHolder = Instance.new("Part")
		beamHolder.Name = "S52BeamAnchors"
		beamHolder.Anchored, beamHolder.CanCollide, beamHolder.CanQuery, beamHolder.CanTouch = true, false, false, false
		beamHolder.Transparency, beamHolder.CastShadow = 1, false
		beamHolder.Size = Vector3.one * 0.2
		beamHolder.CFrame = CFrame.identity
		beamHolder.Parent = Workspace
	end
	local a = Instance.new("Attachment")
	a.WorldPosition = position or Vector3.zero
	a.Parent = beamHolder
	if st then
		st.attachments = st.attachments or {}
		table.insert(st.attachments, a)
	end
	return a
end

local function beam(st, library, effect, a0, a1, opts, poolId)
	if not Flip then
		return nil
	end
	opts.castId = poolId or st.castId
	opts.quality = st.quality
	opts.speciesId = KIT_ID
	opts.color = opts.color or TINT
	local ok, h = pcall(Flip.Beam, library, effect, a0, a1, opts)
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

-- ── Own parts (brass ring segments, moons, planets): a small recycler under Workspace.S52Orrery ───────────
local PARK = CFrame.new(0, -4096, 0)
-- ── Kit stand-ins (soft-hero retrofit G08, 10 Dec; from the G05 L03 stand-in) ───────────────────────────────────
-- own(..., kit) returns a stand-in with the Part fields the moves write (Size, CFrame, Transparency, Color, Material,
-- Reflectance) and read (Position), forwarded to a pooled kit mesh fitted to the same box. No call site's motion
-- changes. Without the pool or MeshKit the old plain Part is used.
--   beam    BeamCylinder along the box's long axis, a third wider (Neon glow bars; Metal rods keep their material)
--   disc    RimDisc for a Cylinder part's disc (thickness on the part's X)    plate  RimDisc for a flat Block (Y thick)
--   pane    GlassPane, the box's thinnest axis its thickness                  sphere SphereShell at the box's smallest axis
--   spike   SpikeSingle along the long axis                                   shard  Shard along the long axis
--   slab    SlabTorn   menhir Menhir   boulder BoulderAngular   round BoulderRound   cairn CairnSlab
-- own(..., "tex:<Name>") keeps the Block and lays an F4 tiling texture on its six faces (tinted with the part colour,
-- fading with the part); such parts are destroyed at release, never pooled.
local KIT_MESH = { beam = "BeamCylinder", disc = "RimDisc", plate = "RimDisc", pane = "GlassPane", sphere = "SphereShell",
	spike = "SpikeSingle", shard = "Shard", slab = "SlabTorn", menhir = "Menhir", boulder = "BoulderAngular",
	round = "BoulderRound", cairn = "CairnSlab" }
local KIT_FIELDS = { Size = true, CFrame = true, Transparency = true, Color = true, Material = true, Reflectance = true }
local KIT_TEX = { StudTile = { "rbxassetid://87617840836162", 4 }, RivetedSteel = { "rbxassetid://126628384904380", 8 },
	GoldLeaf = { "rbxassetid://113186699228128", 4 }, Paper = { "rbxassetid://121418545718476", 6 } }
local TEX_FACES = { Enum.NormalId.Top, Enum.NormalId.Bottom, Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right }

local Stand = {}

local function isStand(p)
	return type(p) == "table" and getmetatable(p) == Stand
end

local function longY(cf, size)
	if size.Y >= size.X and size.Y >= size.Z then
		return cf, size
	elseif size.X >= size.Z then
		return cf * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(size.Y, size.X, size.Z)
	end
	return cf * CFrame.Angles(math.pi / 2, 0, 0), Vector3.new(size.X, size.Z, size.Y)
end

local function thinZ(cf, size)
	if size.Z <= size.X and size.Z <= size.Y then
		return cf, size
	elseif size.Y <= size.X then
		return cf * CFrame.Angles(math.pi / 2, 0, 0), Vector3.new(size.X, size.Z, size.Y)
	end
	return cf * CFrame.Angles(0, math.pi / 2, 0), Vector3.new(size.Z, size.Y, size.X)
end

local function standApply(self)
	local d = rawget(self, "_d")
	local cf, size, t = d.CFrame, d.Size, d.Transparency
	local h = d.h
	if h.released then
		return
	end
	if t >= 0.995 or cf == PARK then
		h:SetTransparency(1)
		return
	end
	local kit = d.kit
	local name = KIT_MESH[kit]
	local mcf, msize = cf, size
	if kit == "beam" then
		mcf, msize = longY(cf, size)
		local w = math.max(msize.X, msize.Z) * 1.33
		msize = Vector3.new(w, msize.Y, w)
	elseif kit == "spike" or kit == "shard" then
		mcf, msize = longY(cf, size)
	elseif kit == "disc" then
		mcf = cf * CFrame.Angles(0, 0, -math.pi / 2)
		msize = Vector3.new(size.Y, size.X, size.Z)
	elseif kit == "pane" then
		mcf, msize = thinZ(cf, size)
		msize = Vector3.new(msize.X, msize.Y, math.max(0.3, msize.Z))
	elseif kit == "sphere" then
		local m = math.min(size.X, size.Y, size.Z)
		msize = Vector3.new(m, m, m)
	elseif kit == "menhir" then
		msize = Vector3.new(size.X * 1.35, size.Y, size.Z)
	elseif kit == "slab" then
		msize = Vector3.new(size.X * 1.12, size.Y * 1.06, size.Z)
	end
	h:SetSize(msize)
	h:PivotTo(mcf * CFrame.new(MeshKit.PivotLocal(name, msize)))
	h:SetTransparency(t)
end

Stand.__index = function(self, k)
	local d = rawget(self, "_d")
	if k == "Position" then
		return d.CFrame.Position
	elseif KIT_FIELDS[k] then
		return d[k]
	end
	return Stand[k]
end

Stand.__newindex = function(self, k, v)
	local d = rawget(self, "_d")
	if not KIT_FIELDS[k] or d[k] == v then
		return
	end
	d[k] = v
	local h = d.h
	if k == "Color" then
		if not h.released then
			h.Part.Color = v
		end
		return
	elseif k == "Material" then
		if not h.released then
			h.Part.Material = v
		end
		return
	elseif k == "Reflectance" then
		if not h.released then
			h.Part.Reflectance = v
		end
		return
	end
	standApply(self)
end

function Stand.Destroy(self)
	local d = rawget(self, "_d")
	for _, kid in d.kids or {} do
		kid:Destroy()
	end
	d.kids = nil
	if d.h and not d.h.released then
		pcall(function()
			d.h:Release()
		end)
	end
end

function Stand.GetAttribute()
	return nil
end

-- The pooled mesh part, for attachments and trails; they are destroyed with the stand-in.
function Stand.Adopt(self, inst)
	local d = rawget(self, "_d")
	d.kids = d.kids or {}
	table.insert(d.kids, inst)
	inst.Parent = d.h.Part
end

-- A stand-in for pool owner `castId`, nil when it cannot be made.
local function kitOwn(castId, quality, kit, color, material, lifetime)
	local name = KIT_MESH[kit]
	local entry = name and MeshKit and MeshKit.Get(name)
	if not (entry and Pool) then
		return nil
	end
	local energy = entry.kind == "energy"
	local ok, h = pcall(Pool.Acquire, name, {
		castId = castId,
		quality = quality,
		lifetime = lifetime or 120, -- a leak guard only: casts release on their own clocks
		cframe = PARK,
		color = color,
		material = if energy then Enum.Material.Neon else Enum.Material.SmoothPlastic,
		outline = false,
		transparency = 1,
	})
	if not ok or not h then
		stats.meshDenied += 1
		return nil
	end
	local d = { kit = kit, h = h, Size = Vector3.one, CFrame = PARK, Transparency = 1, Color = color, Material = material, Reflectance = 0 }
	if material then
		h.Part.Material = material
	end
	if color then
		h.Part.Color = color
	end
	h:SetTransparency(1)
	return setmetatable({ _d = d }, Stand)
end

-- Lay an F4 tiling texture on a Block's faces; the textures follow the part's Transparency (faster, since the front
-- and back faces stack: S38) and its Color.
local function texture(p, name)
	local spec = KIT_TEX[name]
	if not spec then
		return
	end
	local list = {}
	for _, face in TEX_FACES do
		local tx = Instance.new("Texture")
		tx.Name = "G08Tex"
		tx.Texture = spec[1]
		tx.Face = face
		tx.StudsPerTileU, tx.StudsPerTileV = spec[2], spec[2]
		tx.Color3 = p.Color
		tx.Transparency = p.Transparency
		tx.Parent = p
		table.insert(list, tx)
	end
	local function sync()
		local t = p.Transparency
		local want = 1 - (1 - t) ^ 2
		for _, tx in list do
			tx.Transparency = want
		end
	end
	p:GetPropertyChangedSignal("Transparency"):Connect(sync)
	p:GetPropertyChangedSignal("Color"):Connect(function()
		for _, tx in list do
			tx.Color3 = p.Color
		end
	end)
	sync()
end

local kitSerial = 0
-- The pool owner id for an owner table (a cast, the moon orbit, the night sky).
local function poolOf(owner)
	if owner.castId then
		return owner.castId
	elseif owner.poolId then
		return owner.poolId
	end
	if not owner.kitPool then
		kitSerial += 1
		owner.kitPool = "S52kit" .. kitSerial
	end
	return owner.kitPool
end

local ownFolder
local function ownParent()
	if not ownFolder or not ownFolder.Parent then
		ownFolder = Instance.new("Folder")
		ownFolder.Name = "S52Orrery"
		ownFolder.Parent = Workspace
	end
	return ownFolder
end

local spare = {}
local function takePart(owner, shape, color, material, size, kit)
	if kit then
		local k = kitOwn(poolOf(owner), owner.quality or "Full", kit, color or BRASS, material or Enum.Material.Metal,
			if owner.poolId then math.huge else nil)
		if k then
			k.Size = size or Vector3.one
			table.insert(owner.own, k)
			return k
		end
	end
	local p = table.remove(spare)
	if not p or not p.Parent then
		p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Parent = ownParent()
	end
	p.Name = "S52Piece"
	p.Shape = shape or Enum.PartType.Block
	p.Material = material or Enum.Material.Metal
	p.Color = color or BRASS
	p.Reflectance = 0
	p.Size = size or Vector3.one
	p.Transparency = 1
	p.CFrame = PARK
	table.insert(owner.own, p)
	return p
end

local function dropParts(owner)
	for _, p in owner.own do
		if type(p) == "table" then
			p:Destroy() -- a kit stand-in, an arc or a mark ribbon (soft-hero retrofit G08)
			continue
		end
		for _, child in p:GetChildren() do
			child:Destroy()
		end
		p.Transparency = 1
		p.CFrame = PARK
		if #spare < 500 then
			table.insert(spare, p)
		else
			p:Destroy()
		end
	end
	table.clear(owner.own)
end

-- ── Brass rings: studded segments in a plane; lit marks every few segments; the near arc culled ───────────
-- ring:Set(frame, radius, o) places the segments round frame's UpVector (the ring normal):
--   o.width (radial), o.thick (along the normal), o.alpha (transparency), o.spin (radians), o.reveal (0..1 of the
--   circle drawn), o.start / o.span (a partial arc), o.glow (0..1 the lit marks), o.cull (hide segments in the follow
--   camera's cone), o.floorY (law 11 and segments under the floor hidden).
local Ring = {}
Ring.__index = Ring

-- Soft-hero retrofit (G08): a ring is drawn as F4 ArcSegment meshes (brass band, pivot at the ring centre), at most 16
-- per ring (12 at Reduced: the pool's per-cast cap), and its lit marks as light ribbons (Beams). The n logical segments
-- still decide which arcs show (reveal, floor, camera cone, near arc), so the culling is unchanged.
local ARC_R = 2.41443 -- ArcSegment's ring radius at its native size (centre to band, XZ)
local ARC_SPAN = math.rad(22.5)
local Piece = {} -- an arc or a mark: answers CFrame, Size, Position and Transparency like the Part it replaces
Piece.__index = function(self, k)
	if k == "Position" then
		return rawget(self, "_cf").Position
	elseif k == "CFrame" then
		return rawget(self, "_cf")
	elseif k == "Size" then
		return rawget(self, "_size")
	elseif k == "Transparency" then
		return rawget(self, "_t")
	end
	return Piece[k]
end
Piece.__newindex = function(self, k, v)
	if k == "Transparency" then
		if rawget(self, "_t") == v then
			return
		end
		rawset(self, "_t", v)
		local h, beam = rawget(self, "_h"), rawget(self, "_beam")
		if h and not h.released then
			h:SetTransparency(if v >= 0.995 then 1 else v)
		elseif beam then
			beam.Enabled = v < 0.995
			beam.Transparency = NumberSequence.new(v)
		end
	end
end
function Piece.Destroy(self)
	local h = rawget(self, "_h")
	if h and not h.released then
		pcall(function()
			h:Release()
		end)
	end
	local beam = rawget(self, "_beam")
	if beam then
		rawget(self, "_a0"):Destroy()
		rawget(self, "_a1"):Destroy()
		beam:Destroy()
	end
end

local function newArc(owner, color)
	if not (Pool and MeshKit and MeshKit.Get("ArcSegment")) then
		return nil
	end
	local ok, h = pcall(Pool.Acquire, "ArcSegment", { castId = poolOf(owner), quality = owner.quality or "Full",
		lifetime = if owner.poolId then math.huge else 120, cframe = PARK, color = color, material = Enum.Material.SmoothPlastic,
		outline = false, transparency = 1 })
	if not ok or not h then
		stats.meshDenied = (stats.meshDenied or 0) + 1
		return nil
	end
	h.Part.Material = Enum.Material.Metal
	h.Part.Color = color
	local piece = setmetatable({ _h = h, _cf = PARK, _size = Vector3.one, _t = 1 }, Piece)
	table.insert(owner.own, piece)
	return piece
end

local function newMark(owner, color)
	local terrain = Workspace:FindFirstChildOfClass("Terrain")
	if not terrain then
		return nil
	end
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Name, a1.Name = "S52Mark", "S52Mark"
	a0.Parent, a1.Parent = terrain, terrain
	local beam = Instance.new("Beam")
	beam.Name = "S52Mark"
	beam.Texture = ""
	beam.Color = ColorSequence.new(color)
	beam.FaceCamera, beam.Segments, beam.CurveSize0, beam.CurveSize1 = true, 1, 0, 0
	beam.LightInfluence, beam.LightEmission, beam.Brightness = 0, 0.6, 4 -- matched Neon blocks (G05 S19)
	beam.Attachment0, beam.Attachment1 = a0, a1
	beam.Enabled = false
	beam.Parent = a0
	local piece = setmetatable({ _beam = beam, _a0 = a0, _a1 = a1, _cf = PARK, _size = Vector3.one, _t = 1 }, Piece)
	table.insert(owner.own, piece)
	return piece
end

function Ring.new(owner, n, opts)
	opts = opts or {}
	local self = setmetatable({ owner = owner, n = n, parts = {}, marks = {}, frames = table.create(n) }, Ring)
	local every = opts.markEvery
	local m = math.min(n, if owner.quality == "Reduced" then 12 else 16)
	local arcs = {}
	for j = 1, m do
		local tone = if j % 2 == 0 then BRASS else BRASS:Lerp(BRASS_DARK, 0.35)
		arcs[j] = newArc(owner, tone)
		if not arcs[j] then
			for _, a in arcs do
				a:Destroy()
			end
			arcs = nil
			break
		end
	end
	if arcs then
		self.arcs = arcs
		for i = 1, n do
			if every and i % every == 0 then
				self.marks[i] = newMark(owner, opts.markColor or BRASS_GLOW)
			end
		end
		return self
	end
	for i = 1, n do
		local tone = if i % 2 == 0 then BRASS else BRASS:Lerp(BRASS_DARK, 0.35)
		self.parts[i] = takePart(owner, Enum.PartType.Block, tone, Enum.Material.Metal)
		if every and i % every == 0 then
			self.marks[i] = takePart(owner, Enum.PartType.Block, opts.markColor or BRASS_GLOW, Enum.Material.Neon)
		end
	end
	return self
end

local function cameraCone()
	local camera = Workspace.CurrentCamera
	if not camera then
		return nil
	end
	local c = camera.CFrame.Position
	local focus = camera.Focus.Position
	local axis = focus - c
	local len = axis.Magnitude
	if len < 1e-3 then
		return nil
	end
	return { c = c, u = axis / len, len = len }
end

local function inCone(cone, p)
	if not cone then
		return false
	end
	local d = p - cone.c
	if d.Magnitude < 7 then
		return true
	end
	local along = d:Dot(cone.u)
	if along <= 0 or along > cone.len + 2 then
		return false
	end
	return (d - cone.u * along).Magnitude < 4.5 + along * 0.12
end

function Ring:SetArcs(frame, radius, o)
	local n, arcs = self.n, self.arcs
	local m = #arcs
	local span = o.span or TAU
	local start = o.start or (o.spin or 0)
	local width, thick = o.width or 1.2, o.thick or 0.5
	local reveal = o.reveal or 1
	local alpha = o.alpha or 0
	local cone = if o.cull then cameraCone() else nil
	local towardCam = nil
	if o.nearCull then
		local camera = Workspace.CurrentCamera
		if camera then
			local d = flat(camera.CFrame.Position - frame.Position)
			towardCam = if d.Magnitude > 1e-3 then d.Unit else nil
		end
	end
	-- the logical segments decide what shows, exactly as the block ring did
	local visible = {}
	local arc = span * radius / n
	for i = 1, n do
		local a = start + (i - 0.5) / n * span
		local p = (frame * CFrame.new(math.cos(a) * radius, 0, math.sin(a) * radius)).Position
		local show = (i - 0.5) / n <= reveal and alpha < 1
		if show and o.floorY and p.Y < o.floorY - 0.3 then
			show = false
		end
		if show and o.minY and p.Y < o.minY then
			show = false
		end
		if show and cone and inCone(cone, p) then
			show = false
		end
		if show and towardCam and flat(p - frame.Position):Dot(towardCam) > o.nearCull * radius then
			show = false
		end
		visible[i] = show
		local mark = self.marks[i]
		if mark then
			local c, s = math.cos(a), math.sin(a)
			local cf = frame * CFrame.fromMatrix(Vector3.new(c, 0, s) * radius * 1.05, Vector3.new(-s, 0, c), Vector3.yAxis)
			rawset(mark, "_cf", cf)
			rawset(mark, "_size", Vector3.new(arc * 0.42, thick * 1.25, width * 1.12))
			mark._a0.WorldPosition = (cf * CFrame.new(-arc * 0.21, 0, 0)).Position
			mark._a1.WorldPosition = (cf * CFrame.new(arc * 0.21, 0, 0)).Position
			mark._beam.Width0, mark._beam.Width1 = thick * 1.25, thick * 1.25
		end
	end
	local glow = o.glow or 0.6
	local L = radius / ARC_R
	local seg = span / m
	local size = Vector3.new(L * (seg / ARC_SPAN) * 1.06, thick, 0.29733 * L)
	for j = 1, m do
		local a = start + (j - 0.5) * seg
		local c, s = math.cos(a), math.sin(a)
		local i = math.clamp(math.floor((j - 0.5) / m * n) + 1, 1, n)
		local piece = arcs[j]
		local h = rawget(piece, "_h")
		local rot = CFrame.fromMatrix(Vector3.zero, Vector3.new(-s, 0, c), Vector3.yAxis)
		rawset(piece, "_cf", frame * CFrame.new(c * radius, 0, s * radius) * rot)
		rawset(piece, "_size", Vector3.new(seg * radius * 1.06, thick, width))
		if not h.released then
			h:SetSize(size)
			h:PivotTo(frame * CFrame.new(0, -thick * 0.5, 0) * rot)
		end
		setAlpha(piece, if visible[i] then alpha else 1, o.floorY)
	end
	for i, mark in self.marks do
		setAlpha(mark, if visible[i] and glow > 0.02 then fadeTo(alpha, glow) else 1, o.floorY)
	end
end

function Ring:Set(frame, radius, o)
	if self.arcs then
		self:SetArcs(frame, radius, o)
		return
	end
	local n = self.n
	local span = o.span or TAU
	local start = o.start or (o.spin or 0)
	local arc = span * radius / n
	local width, thick = o.width or 1.2, o.thick or 0.5
	local reveal = o.reveal or 1
	local alpha = o.alpha or 0
	local cone = if o.cull then cameraCone() else nil
	-- o.nearCull (0..1): hide the near arc, every segment whose offset from the ring centre points toward the camera by
	-- more than nearCull x radius (horizontal), so the ring reads as an object beyond the caster (review r5; S17's cull).
	local towardCam = nil
	if o.nearCull then
		local camera = Workspace.CurrentCamera
		if camera then
			local d = flat(camera.CFrame.Position - frame.Position)
			towardCam = if d.Magnitude > 1e-3 then d.Unit else nil
		end
	end
	local list, frames = {}, {}
	local visible = {}
	for i = 1, n do
		local a = start + (i - 0.5) / n * span
		local c, s = math.cos(a), math.sin(a)
		local cf = frame * CFrame.fromMatrix(Vector3.new(c * radius, 0, s * radius), Vector3.new(-s, 0, c), Vector3.yAxis)
		local part = self.parts[i]
		part.Size = Vector3.new(arc * 1.1, thick, width)
		table.insert(list, part)
		table.insert(frames, cf)
		local show = (i - 0.5) / n <= reveal and alpha < 1
		local p = cf.Position
		if show and o.floorY and p.Y < o.floorY - 0.3 then
			show = false -- under the floor
		end
		if show and o.minY and p.Y < o.minY then
			show = false -- a sky piece keeps off the floor band (law 10 drawn edge)
		end
		if show and cone and inCone(cone, p) then
			show = false
		end
		if show and towardCam and flat(p - frame.Position):Dot(towardCam) > o.nearCull * radius then
			show = false
		end
		visible[i] = show
		local mark = self.marks[i]
		if mark then
			mark.Size = Vector3.new(arc * 0.42, thick * 1.25, width * 1.12)
			table.insert(list, mark)
			table.insert(frames, cf)
		end
	end
	Workspace:BulkMoveTo(list, frames, Enum.BulkMoveMode.FireCFrameChanged)
	local glow = o.glow or 0.6
	for i = 1, n do
		local part = self.parts[i]
		setAlpha(part, if visible[i] then alpha else 1, o.floorY)
		local mark = self.marks[i]
		if mark then
			setAlpha(mark, if visible[i] and glow > 0.02 then fadeTo(alpha, glow) else 1, o.floorY)
		end
	end
end

-- World point at angle a on a ring placed with Set(frame, radius).
local function ringPoint(frame, radius, a)
	return (frame * CFrame.new(math.cos(a) * radius, 0, math.sin(a) * radius)).Position
end

function Ring:Hide()
	for _, p in self.arcs or {} do
		p.Transparency = 1
	end
	for _, p in self.parts do
		p.Transparency = 1
	end
	for _, p in self.marks do
		p.Transparency = 1
	end
end

-- A glowing moon or planet ball with a trail.
local function newBall(owner, size, color, material, trailColor)
	local ball = takePart(owner, Enum.PartType.Ball, color, material or Enum.Material.Neon, Vector3.one * size, "sphere")
	ball.Name = "S52Moon"
	if trailColor then
		local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
		a0.Position = Vector3.new(0, size * 0.38, 0)
		a1.Position = Vector3.new(0, -size * 0.38, 0)
		if isStand(ball) then
			ball:Adopt(a0)
			ball:Adopt(a1)
		else
			a0.Parent, a1.Parent = ball, ball
		end
		local trail = Instance.new("Trail")
		trail.Attachment0, trail.Attachment1 = a0, a1
		trail.Lifetime = 0.45
		trail.LightEmission = 0.8
		trail.LightInfluence = 0
		trail.FaceCamera = true
		trail.Color = ColorSequence.new(trailColor, BRASS_GLOW)
		trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
		if isStand(ball) then
			ball:Adopt(trail)
		else
			trail.Parent = ball
		end
	end
	return ball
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

-- The casting point: the tusk tip (pet CastOrigin) or the avatar's casting hand (PetController.GetSocket "Hand").
local function gripFrame(st)
	if st.kind == "pet" then
		local socket = findAttachment(petModel(st), "CastOrigin")
		return socket and socket.WorldCFrame or nil
	end
	local _, hand = avatarParts(st.userId)
	if hand then
		return hand.CFrame * CFrame.new(0, -hand.Size.Y * 0.40, 0)
	end
	return nil
end

local function gripPoint(st)
	local g = gripFrame(st)
	return if g then g.Position else (st.origin or Vector3.zero) + UP * 3
end

local floorParams
local function floorBelow(position)
	if not floorParams then
		floorParams = RaycastParams.new()
		floorParams.FilterType = Enum.RaycastFilterType.Exclude
	end
	local exclude = { ownParent() }
	for _, name in { "EchowingCompanions", "VfxMeshPool", "AbilityFlipbookFx", "AbilityReactionLocal", "S52BeamAnchors", "CastDirectorFx", "EnemyActors" } do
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
	floorParams.FilterDescendantsInstances = exclude
	local hit = Workspace:Raycast(position + UP * 6, -UP * 40, floorParams)
	return if hit then hit.Position else position - UP * 3
end

-- ── Cast performance: the AtlasPetRig body (as S50) ───────────────────────────────────────────────
-- PetController poses the anchored BlockArt with BulkMoveTo at Character + 1. This step runs after it (Character + 2)
-- and adds the species performance: every articulation group turns about its own pivot, children follow, and a root
-- motion can lift, roll or rear the whole body. Model axes: -Z forward, +X right. Positive pitch raises the front.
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

-- pose(motion, channel, cframe, weight): composes a weighted rotation onto the channel's group.
local function pose(motion, channel, cf, w)
	if w <= 0.001 then
		return
	end
	local name = CHANNEL[channel] or channel
	local part = CFrame.identity:Lerp(cf, math.min(w, 1.5))
	motion[name] = if motion[name] then motion[name] * part else part
end

local function rootMove(motion, cf)
	motion.root = (motion.root or CFrame.identity) * cf
	motion.rootPivot = motion.rootPivot or Vector3.new(0, 2.2, 0)
end

-- Load over the wind-up, strike through release, recover after.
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
		origin = payload.origin,
		direction = unitFlat(payload.direction or -Vector3.zAxis),
		aim = payload.aim,
		meshes = {},
		flips = {},
		own = {},
		layers = {},
		quality = "Full",
		pulses = {},
		lights = {},
		resolved = false,
	}
	if typeof(kit.footprint) == "table" and typeof(kit.footprint.direction) == "Vector3" then
		st.direction = unitFlat(kit.footprint.direction, st.direction)
	end
	local base = (typeof(kit.footprint) == "table" and typeof(kit.footprint.origin) == "Vector3" and kit.footprint.origin) or st.origin or Vector3.zero
	st.floorY = floorBelow(base).Y
	return st
end

local function addLayer(st, fn)
	table.insert(st.layers, fn)
end

local function light(st, position, color, brightness, range)
	if st.kind ~= "avatar" or not player or st.userId ~= player.UserId then
		return nil
	end
	local holder = takePart(st, Enum.PartType.Block, CORE, Enum.Material.SmoothPlastic, Vector3.one * 0.2)
	holder.CFrame = CFrame.new(position)
	local l = Instance.new("PointLight")
	l.Color = color or CORE
	l.Brightness = brightness or 4
	l.Range = range or 30
	l.Shadows = false
	l.Parent = holder
	return l, holder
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
	dropParts(st)
	casts[st.castId] = nil
end

-- The world point a footprint part lands on (MULTI parts carry their own origin).
local function partOrigin(st, index)
	local fp = st.footprint
	if typeof(fp) ~= "table" then
		return st.origin
	end
	if fp.parts and fp.parts[index] and typeof(fp.parts[index].origin) == "Vector3" then
		return fp.parts[index].origin
	end
	return if typeof(fp.origin) == "Vector3" then fp.origin else st.origin
end

local function partAt(st, index)
	local p = st.parts[index]
	return if p and p.at then p.at else st.contactAt
end

-- ── Shared visual pieces ─────────────────────────────────────────────────────────────────────────
-- A flat ring on the floor expanding r0 -> r1 between t0 and t1.
local function groundRing(st, center, r0, r1, t0, t1, color, thick, poolId)
	local h = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = color or BRASS_GLOW, outline = true, outlineColor = NIGHT,
		size = Vector3.new(1, 0.104, 1) * 2 * r0 }, poolId)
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
		h:SetTransparency(math.clamp(k ^ 1.6, 0, 1))
		if k >= 1 then
			free(st, h)
			return false
		end
		return true
	end
end

-- A chime: the struck-bell flash on a moon or planet (species bake, with the shared ring pulse under it).
local function chime(st, at, size, poolId)
	stamp(st, "chime", size)
	cue("Chime", st, at)
	burst(st, SPECIES_LIB, "PlanetChime", { at = cameraFacing(at), size = size * 1.6, brightness = 2 }, poolId)
	burst(st, "Energy", "RingPulse", { at = cameraFacing(at), size = size, lifetime = 0.6, brightness = 1.8 }, poolId)
end

-- Tusk shards (M1 finisher): ivory Shard meshes thrown up and out of a point, falling back.
local function shardBurst(st, at, count, height, t0, t1)
	local pieces = {}
	for i = 1, count do
		local h = mesh(st, "Shard", { material = Enum.Material.Neon, color = if i % 3 == 0 then BRASS_GLOW else IVORY, outline = true, outlineColor = NIGHT,
			size = Vector3.new(0.9, 3.2 + hash(i) * 2.2, 0.9) })
		local a = (i / count) * TAU + hash(i * 3.1) * 0.6
		pieces[i] = { h = h, dir = Vector3.new(math.cos(a), 0, math.sin(a)), up = height * (0.7 + 0.3 * hash(i * 7.7)), out = 6 + 6 * hash(i * 5.3), spin = (hash(i) - 0.5) * 12 }
	end
	return function(t)
		if t < t0 then
			for _, p in pieces do
				hide(p.h)
			end
			return true
		end
		local k = window(t, t0, t1)
		for _, p in pieces do
			if p.h then
				local y = p.up * 4 * k * (1 - k) + 1
				local pos = at + p.dir * p.out * easeOut(k, 1.6) + UP * y
				p.h:PivotTo(CFrame.lookAlong(pos, p.dir + UP * (1 - 2 * k)) * rot(90 + p.spin * k * 30, 0, 0))
				p.h:SetTransparency(smooth(window(k, 0.7, 1)))
			end
		end
		stamp(st, "shards", count * (1 - k))
		return k < 1
	end
end

-- ── Hook: the moons ──────────────────────────────────────────────────────────────────────────────
-- orbits[casterKey] = { key, userId, kind, species, moons = { [id] = moon }, owner = { own = {} } }
local orbits = {}
local moonClock = nil -- server clock while a Studio freeze holds the moons

local function moonNow()
	return moonClock or serverNow()
end

local function orbitKey(userId, kind, species)
	return tostring(userId) .. ":" .. kind .. ":" .. (if kind == "pet" then tostring(species or KIT_ID) else "avatar")
end

-- Visual tilt of each hook ring (degrees): the ring's projection stays inside the server band (r cos tilt >= r - 2.5).
local function ringTilt(radius)
	return if radius <= 10 then 22 elseif radius <= 14 then 16 else 12
end

-- The plane frame of a moon's ring round `centre` (the caster's floor point) at time `now`.
local function moonFrame(moon, centre, now)
	local tilt = rad(ringTilt(moon.radius))
	local psi = moon.ring * 2.1 + now * 0.25 * moon.dir
	local axis = Vector3.new(math.cos(psi), 0, math.sin(psi))
	local h0 = 3.5 + moon.radius * math.sin(tilt)
	return CFrame.new(centre + UP * h0) * CFrame.fromAxisAngle(axis, tilt)
end

-- Moon angle on the server's clock (op "orbit": phase + dir * 2pi (t - from) / period, bearing from +X toward +Z).
local function moonAngle(moon, now)
	return moon.phase + moon.dir * TAU * (now - moon.from) / moon.period
end

local function casterCentre(orbit)
	local position
	if orbit.kind == "pet" then
		local model = orbit.model
		if not model or not model.Parent then
			model = companionModel(orbit.userId)
			orbit.model = model
		end
		position = model and model.PrimaryPart and model.PrimaryPart.Position
	else
		local _, _, root = avatarParts(orbit.userId)
		position = root and root.Position
	end
	if not position then
		return nil
	end
	local now = os.clock()
	if not orbit.floorAt or now - orbit.floorAt > 0.15 or (flat(position - (orbit.lastPos or position))).Magnitude > 2 then
		orbit.floor = floorBelow(position)
		orbit.floorAt = now
		orbit.lastPos = position
	end
	return Vector3.new(position.X, orbit.floor.Y, position.Z)
end

local function moonWorld(moon, centre, now)
	return ringPoint(moonFrame(moon, centre, now), moon.radius, moonAngle(moon, now))
end

-- Reconcile one caster's moons with the server's list (abilityKit.hook.orbit on each S52 cast).
local function syncMoons(st, info)
	if type(info) ~= "table" or type(info.moons) ~= "table" then
		return
	end
	local key = orbitKey(st.userId, st.kind, st.species)
	local orbit = orbits[key]
	if not orbit then
		orbit = { key = key, userId = st.userId, kind = st.kind, species = st.species, moons = {}, own = {}, meshes = {}, flips = {},
			poolId = key .. "#orbit" }
		orbits[key] = orbit
	end
	local seen = {}
	local mine = st.userId == (player and player.UserId)
	for _, m in info.moons do
		if type(m) == "table" and m.id then
			seen[m.id] = true
			if not orbit.moons[m.id] then
				local ringIndex = if m.radius <= 10 then 1 elseif m.radius <= 14 then 2 else 3
				local moon = {
					id = m.id, radius = m.radius, width = m.width or 5, period = m.period or 2.4, dir = m.dir or 1, phase = m.phase or 0,
					from = m.from, to = m.to, castId = m.castId, ring = ringIndex, flash = 0,
				}
				local size = if ringIndex == 1 then 1.9 elseif ringIndex == 2 then 2.2 else 2.5
				moon.ball = newBall(orbit, size, ICE, Enum.Material.Neon, ICE)
				moon.size = size
				-- The moon's brass arm: a short arc of its ring that carries it (Full only for the local player's moons).
				if mine then
					moon.arm = Ring.new(orbit, 5, {})
				end
				orbit.moons[m.id] = moon
			end
		end
	end
	for id, moon in orbit.moons do
		if not seen[id] and not moon.leaving then
			moon.leaving = moonNow()
		end
	end
end

local function moonStrike(payload)
	for _, orbit in orbits do
		local moon = orbit.moons[payload.fieldId]
		if moon then
			if payload.orbitEnd then
				moon.leaving = moon.leaving or moonNow()
				return
			end
			moon.flash = 1
			stats.strikes += 1
			local point = moon.lastPos or payload.point
			if typeof(point) == "Vector3" then
				local ghost = { castId = orbit.poolId, quality = if orbit.userId == (player and player.UserId) then "Full" else "Reduced", meshes = orbit.meshes, flips = orbit.flips, own = orbit.own }
				burst(ghost, SPECIES_LIB, "PlanetChime", { at = cameraFacing(point), size = 9, color = TINT_ICE, brightness = 2 }, orbit.poolId)
				for i, target in payload.targets or {} do
					if i > 6 then
						break
					end
					if typeof(target.hitPoint) == "Vector3" then
						burst(ghost, "Energy", "EnergyImpact", { at = cameraFacing(target.hitPoint + UP * 1.5), size = 7, lifetime = 0.35, color = TINT_ICE }, orbit.poolId)
					end
				end
			end
			return
		end
	end
end

local function stepOrbits(now)
	for key, orbit in orbits do
		local centre = casterCentre(orbit)
		local alive = 0
		for id, moon in orbit.moons do
			local gone = moon.leaving or now > (moon.to or 0)
			local leaveK = if gone then window(now, moon.leaving or moon.to, (moon.leaving or moon.to) + 0.35) else 0
			if gone and leaveK >= 1 or not centre then
				if gone and leaveK >= 1 then
					moon.ball.Transparency = 1
					if moon.arm then
						moon.arm:Hide()
					end
					orbit.moons[id] = nil
				else
					moon.ball.Transparency = 1
					if moon.arm then
						moon.arm:Hide()
					end
					alive += 1
				end
				continue
			end
			alive += 1
			-- Held while its cast's own set piece carries it (E sphere, Q planets): the cast hands it over.
			local holder = casts[moon.castId]
			if holder and holder.holdMoonsUntil and clockOf(holder.castId) < holder.holdMoonsUntil then
				moon.ball.Transparency = 1
				if moon.arm then
					moon.arm:Hide()
				end
				moon.lastPos = moonWorld(moon, centre, now)
				continue
			end
			if now < moon.from then
				moon.ball.Transparency = 1
				if moon.arm then
					moon.arm:Hide()
				end
				continue
			end
			local frame = moonFrame(moon, centre, now)
			local a = moonAngle(moon, now)
			local pos = ringPoint(frame, moon.radius, a)
			local rise = smooth(window(now, moon.from, moon.from + 0.25))
			local handoff = moon.handoff
			if handoff and now < handoff.untilAt then
				pos = handoff.from:Lerp(pos, smooth(window(now, handoff.at, handoff.untilAt)))
			end
			pos += UP * leaveK * 4
			moon.lastPos = pos
			moon.flash = math.max(0, moon.flash - 1 / 12)
			local scale = (0.4 + 0.6 * rise) * (1 + 0.6 * moon.flash) * (1 - 0.6 * leaveK)
			moon.ball.Size = Vector3.one * moon.size * scale
			moon.ball.Color = ICE:Lerp(CORE, moon.flash)
			moon.ball.CFrame = CFrame.new(pos)
			setAlpha(moon.ball, leaveK, centre.Y)
			if moon.arm then
				local span = rad(70)
				moon.arm:Set(frame, moon.radius, { start = a - span / 2, span = span, width = 0.7, thick = 0.35, alpha = math.clamp(0.15 + leaveK + (1 - rise), 0, 1), floorY = centre.Y })
			end
			stats.moonsDrawn += 1
		end
		if alive == 0 then
			dropParts(orbit)
			for _, h in orbit.flips do
				stopFlip(h)
			end
			table.clear(orbit.flips)
			if Pool then
				pcall(Pool.ReleaseCast, orbit.poolId)
			end
			orbits[key] = nil
		end
	end
end

-- Hook moon of a cast (for the E and Q handover): the first moon of castId on this caster, its current world point.
local function castMoons(st)
	local list = {}
	local orbit = orbits[orbitKey(st.userId, st.kind, st.species)]
	if orbit then
		for _, moon in orbit.moons do
			if moon.castId == st.castId then
				table.insert(list, moon)
			end
		end
	end
	table.sort(list, function(a, b)
		return a.id < b.id
	end)
	return list, orbit
end

-- ── Move scripts ─────────────────────────────────────────────────────────────────────────────────
local Moves = {}

-- M1 · Tusk shard. Three tusk thrusts, each sending a brass ring spinning forward on edge.
--   1: the ring (12 across) forms round the tusk, then rolls out on edge across the fan, leaning, a brass slipstream
--      crescent fanning out under it to the fan's chord.
--   2: the ring is thrown face-on down the short lane, spinning like a saw blade, a brass streak sheaf behind it.
--   3 (finisher): a ring 16 across rises off the tusk, arcs over and slams down on edge on the target, then bursts:
--      its segments fly apart, ivory tusk shards spray 14 tall and a brass shock ring runs out. It sets a moon.
function Moves.M1(st)
	local beat = st.beat or 1
	local fp = st.footprint or {}
	local origin = typeof(fp.origin) == "Vector3" and fp.origin or st.origin or Vector3.zero
	local dir = st.direction
	local right = rightOf(dir)
	local floorY = st.floorY
	local reduced = st.quality == "Reduced"
	local ring = Ring.new(st, if reduced then 12 else 20, { markEvery = 4 })
	local formR = 1.6

	if beat == 3 then
		local target = origin
		local R = 10
		local travelEnd = st.contactAt
		local burstAt = st.contactAt + 0.05
		local fadeEnd = st.tailUntil
		local yaw = math.atan2(dir.Z, dir.X)
		local normal = Vector3.new(math.cos(yaw + rad(60)), 0, math.sin(yaw + rad(60))) -- the ring stands 30 deg off face-on
		local apex
		local shards = shardBurst(st, target, if reduced then 6 else 10, 14, burstAt, burstAt + 0.75)
		local ringOut = groundRing(st, target, 2, 16, burstAt, burstAt + 0.55, BRASS_GLOW, 1.0)
		local fired = false
		addLayer(st, function(t)
			local grip = gripPoint(st)
			local spin = (t - st.windupAt) * 9
			if t < st.releaseAt then
				local k = smooth(window(t, st.windupAt, st.releaseAt))
				ring:Set(planeFrame(grip, normal), formR + (4 - formR) * k, { width = 0.8, thick = 0.4, alpha = 0.6 * (1 - k), spin = spin, reveal = k, floorY = floorY, glow = k })
				stamp(st, "ringForm", k)
				return true
			end
			apex = apex or (grip:Lerp(target, 0.5) + UP * 16)
			if t <= travelEnd then
				local k = window(t, st.releaseAt, travelEnd)
				local a = grip:Lerp(apex, k)
				local b = apex:Lerp(target + UP * (R + 0.3), k)
				local pos = a:Lerp(b, k)
				local r = 4 + (R - 4) * easeOut(k, 2)
				ring:Set(planeFrame(pos, normal), r, { width = 1.4, thick = 0.6, alpha = 0, spin = spin, floorY = floorY, glow = 1 })
				stamp(st, "ringArc", r * 2)
				return true
			end
			if not fired then
				fired = true
				local hit = target + UP * 2
				chime(st, hit + UP * 4, 12)
				burst(st, SPECIES_LIB, "BrassSparks", { at = CFrame.new(target), size = 22, direction = dir, brightness = 2 })
				burst(st, "Impact", "ImpactFlash", { at = cameraFacing(hit), size = 14, lifetime = 0.3 })
				burst(st, "Impact", "ShockRingGround", { at = CFrame.new(target), size = 32, color = TINT })
				cue("RingSlam", st, target)
			end
			-- The ring stands on edge on the target, then its segments fly apart.
			local k = window(t, travelEnd, travelEnd + 0.12)
			local shatter = window(t, burstAt, burstAt + 0.5)
			local r = R * (1 + 0.9 * easeOut(shatter, 1.8))
			local centre = target + UP * (R + 0.3 - 4 * shatter * shatter)
			ring:Set(planeFrame(centre, normal), r, { width = 1.6 * (1 - 0.5 * shatter), thick = 0.6, alpha = smooth(window(shatter, 0.35, 1)), spin = spin * 0.2,
				floorY = floorY, glow = 1 - shatter })
			stamp(st, "ringStand", R * 2 * (1 - shatter) + k)
			shards(t)
			ringOut(t)
			return t < fadeEnd
		end)
		st.perform = function(t, motion)
			local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.14, 0.25)
			pose(motion, "head", rot(34, 0, 0), load)
			pose(motion, "head", rot(-38, 0, 0), strike)
			pose(motion, "spine", rot(10, 0, 0), load)
			pose(motion, "spine", rot(-8, 0, 0), strike)
			pose(motion, "tail", rot(-24, 0, 0), load)
			pose(motion, "tail", rot(26, 0, 0), strike)
			pose(motion, "finL", rot(0, 0, 30), load + strike * 0.5)
			pose(motion, "finR", rot(0, 0, -30), load + strike * 0.5)
			rootMove(motion, CFrame.new(0, 0.8 * load - 0.4 * strike, 0))
		end
		return
	end

	local lane = beat == 2
	local reach = if lane then (fp.length or 42.5) else (fp.radius or 26.4)
	local half = rad((fp.angle or 120) * 0.5)
	local R = 7
	local sweep = st.parts[1] and st.parts[1].sweep
	local travelStart = st.releaseAt
	local travelEnd = if sweep then partAt(st, 1) + sweep.duration else st.contactAt + 0.2
	local fadeEnd = math.min(st.tailUntil, travelEnd + 0.3)
	local side = if lane then 0 else 1
	-- Beat 1: the rolling ring's plane is yawed 35 deg off the travel and leans 12 deg; beat 2: face-on to the camera.
	local d1 = (dir * math.cos(rad(35)) + right * math.sin(rad(35))).Unit
	local wake = if lane then mesh(st, "StreakSheaf", { material = Enum.Material.Neon, color = BRASS_GLOW, outline = true, outlineColor = NIGHT })
		else mesh(st, "CrescentThin", { material = Enum.Material.Neon, color = BRASS_GLOW:Lerp(CORE, 0.5), outline = true, outlineColor = NIGHT })
	local sparked = false
	addLayer(st, function(t)
		local grip = gripPoint(st)
		local spin = (t - st.windupAt) * 14
		if t < st.releaseAt then
			local k = smooth(window(t, st.windupAt, st.releaseAt))
			local normal = if lane then dir else rightOf(d1)
			ring:Set(planeFrame(grip, normal), formR + (3 - formR) * k, { width = 0.7, thick = 0.4, alpha = 0.5 * (1 - k), spin = spin, reveal = k, floorY = floorY, glow = k })
			hide(wake)
			stamp(st, "ringForm", k)
			return true
		end
		if not sparked then
			sparked = true
			burst(st, SPECIES_LIB, "BrassSparks", { at = CFrame.new(grip), size = 14, direction = dir })
			burst(st, "Energy", "MuzzleFlare", { at = cameraFacing(grip), size = 6, lifetime = 0.25 })
			-- The dark value: night-blue dust thrown under the ring's path.
			burst(st, "Impact", "SkidDust", { at = CFrame.new(origin + dir * reach * 0.45), size = 18, direction = dir, color = { dark = NIGHT, emissive = BRASS_GLOW, core = CORE } })
			cue("RingThrow", st, grip)
		end
		local k = easeOut(window(t, travelStart, travelEnd), if lane then 1.4 else 1.8)
		local fade = clamp01((t - travelEnd) / math.max(0.05, fadeEnd - travelEnd))
		local dist = 2 + (reach - R * 0.5 - 2) * k
		local floorPos = origin + dir * dist
		local lift = smooth(window(t, travelStart, travelStart + 0.1))
		local centre = grip:Lerp(floorPos + UP * (R + 0.3), lift)
		local r = 3 + (R - 3) * smooth(window(t, travelStart, travelStart + 0.12))
		local frame
		if lane then
			frame = planeFrame(centre, dir, right)
		else
			frame = planeFrame(centre, rightOf(d1), d1) * CFrame.Angles(rad(12) * side, 0, 0)
		end
		ring:Set(frame, r, { width = 1.3, thick = 0.55, alpha = fade, spin = if lane then spin * 1.6 else -dist / R, floorY = floorY, glow = 1 - fade })
		stamp(st, "ring", r * 2 * (1 - fade))
		if wake then
			if lane then
				local len = math.max(2, dist * 0.6)
				wake:SetSize(Vector3.new(R * 2.1, R * 1.4, len))
				-- StreakSheaf: its front anchor at -Z; the sheaf trails behind the ring toward the caster.
				wake:PivotTo(CFrame.lookAlong(floorPos + UP * R, dir) * CFrame.new(0, 0, len * 0.5))
				wake:SetTransparency(math.clamp(0.25 + fade * 0.9, 0, 1))
			else
				local chord = math.max(4, 2 * dist * math.sin(half) * 0.76)
				wake:SetSize(Vector3.new(chord, 0.6, math.max(2, chord * 0.26)))
				wake:PivotTo(CFrame.lookAlong(origin + dir * math.max(1, dist - 3) + UP * 0.6, dir) * rot(18, 0, 0))
				wake:SetTransparency(math.clamp(0.15 + fade * 1.1, 0, 1))
			end
			stamp(st, "wake", (1 - fade) * dist)
		end
		if t >= travelEnd and not st.endBurst then
			st.endBurst = true
			burst(st, "Energy", "RingPulse", { at = cameraFacing(centre), size = 11, lifetime = 0.45 })
		end
		return t < fadeEnd + 0.05
	end)
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.12, 0.22)
		local s = if lane then -1 else 1
		pose(motion, "head", rot(8, s * 26, 0), load)
		pose(motion, "head", rot(-14, -s * 30, 0), strike)
		pose(motion, "spine", rot(0, s * 10, s * 8), load)
		pose(motion, "spine", rot(0, -s * 12, -s * 10), strike)
		pose(motion, "tail", rot(0, -s * 30, 0), strike)
		pose(motion, if lane then "finL" else "finR", rot(0, 0, s * 28), strike)
		rootMove(motion, CFrame.new(0, 0, -0.8 * strike))
	end
end

-- E · Armillary winter. Three brass rings fly off the tusk and draw themselves round the caster, growing into an
-- armillary sphere 44 across (centre 9 up, segments under the floor or in the camera's cone hidden). Each ring carries
-- an ice moon. They turn on three different axes for 1.5 s: a white-gold core flares at the centre, a frost pulse
-- (species ArmillaryFrost bake) lands with each server part, frost rings run out on the floor. Then the sphere opens and
-- slows, and the three moons glide down onto their hook orbits.
function Moves.E(st)
	local reduced = st.quality == "Reduced"
	local origin = partOrigin(st, 1) or st.origin
	local floorY = st.floorY
	-- The sphere stands round the caster with its centre 10 studs ahead (kit E parts forward = 10), so the follow camera
	-- sees it as an object (review 1 Dec), 9 up: the lower caps sink into the floor (hidden), the top reaches 31.
	local centre = Vector3.new(origin.X, floorY + 9, origin.Z)
	local R = 22
	local n = if reduced then 18 else 30
	local rings = {}
	local axes = {
		{ tilt = 24, az = 0.3, turn = 0.45, spin = 1.2, delay = 0.05 }, -- near-equator
		{ tilt = 82, az = 1.9, turn = -0.7, spin = -1.5, delay = 0.22 }, -- a meridian standing across the view
		{ tilt = 52, az = -0.9, turn = 1.0, spin = 1.8, delay = 0.39 }, -- an ecliptic between them
	}
	for i = 1, 3 do
		rings[i] = Ring.new(st, n, { markEvery = if reduced then 4 else 2 })
	end
	local moons = {}
	for i = 1, 3 do
		moons[i] = newBall(st, 3.2, ICE, Enum.Material.Neon, ICE)
	end
	local core = takePart(st, Enum.PartType.Ball, CORE, Enum.Material.Neon, Vector3.one * 3, "sphere")
	local coreLight = nil
	local sustainEnd = st.contactAt + 1.5
	st.holdMoonsUntil = sustainEnd + 0.35
	local pulses = {}
	for i = 1, #st.parts do
		pulses[i] = { at = partAt(st, i), done = false }
	end
	local frostRings = {}
	for i, p in pulses do
		frostRings[i] = groundRing(st, Vector3.new(centre.X, floorY, centre.Z), 3, R, p.at, p.at + 0.6, ICE, 1.0)
	end
	local released = false
	addLayer(st, function(t)
		local open = smooth(window(t, sustainEnd, sustainEnd + 0.5))
		local fadeOut = smooth(window(t, sustainEnd + 0.2, st.tailUntil))
		local hookMoons = castMoons(st)
		for i, ring in rings do
			local ax = axes[i]
			local born = st.windupAt + ax.delay
			local draw = window(t, born, born + 0.32)
			local grow = easeOut(window(t, born, st.releaseAt + 0.05), 2.2)
			local r = (4 + (R - 4) * grow) * (1 + 0.12 * open)
			local tilt = rad(ax.tilt) * (1 - 0.35 * open)
			local az = ax.az + (t - st.windupAt) * ax.turn * (1 - 0.7 * open)
			local axis = Vector3.new(math.cos(az), 0, math.sin(az))
			local frame = CFrame.new(centre) * CFrame.fromAxisAngle(axis, tilt)
			local spin = (t - st.windupAt) * ax.spin * (1 - 0.8 * open)
			if t < born then
				ring:Hide()
				moons[i].Transparency = 1
			else
				ring:Set(frame, r, { width = 3.2, thick = 1.2, alpha = fadeOut, spin = spin, reveal = draw, cull = true, nearCull = 0.25, floorY = floorY,
					glow = 0.55 + 0.45 * envelope(t, st.releaseAt - 0.05, st.contactAt + 0.4, 0.05, 0.35) })
				-- The ice moon rides its ring; after the turn it glides to its hook orbit.
				local a = spin * 1.6 + i * 2.1 + (t - st.windupAt) * 2.6 * (1 - 0.5 * open)
				local p = ringPoint(frame, r, a)
				local hm = hookMoons[i]
				local glide = smooth(window(t, sustainEnd, sustainEnd + 0.35))
				if hm and hm.lastPos and glide > 0 then
					p = p:Lerp(hm.lastPos, glide)
				end
				moons[i].CFrame = CFrame.new(p)
				local moonShow = if draw >= 1 then 0 else 1
				moons[i].Size = Vector3.one * (3.2 - 1.0 * glide)
				setAlpha(moons[i], if t > st.holdMoonsUntil then 1 else moonShow, floorY)
				stamp(st, "ring" .. i, r * (1 - fadeOut) * draw)
			end
		end
		-- The armillary core: a white-gold ball at the centre, flaring at release and at each pulse.
		local flare = envelope(t, st.releaseAt - 0.08, st.releaseAt + 0.35, 0.08, 0.3)
		for _, p in pulses do
			flare = math.max(flare, 0.7 * envelope(t, p.at - 0.03, p.at + 0.25, 0.03, 0.22))
		end
		local coreOn = smooth(window(t, st.windupAt + 0.2, st.releaseAt)) * (1 - fadeOut)
		-- No core blob (review 1 Dec): only a small white-hot spark at the centre while it flares.
		core.Size = Vector3.one * (0.6 + 1.6 * flare)
		core.CFrame = CFrame.new(centre)
		setAlpha(core, 1 - math.min(coreOn, flare), floorY)
		stamp(st, "core", core.Size.X * flare)
		if not coreLight and t >= st.windupAt + 0.2 then
			coreLight = light(st, centre, CORE, 3, 36)
		end
		if coreLight then
			coreLight.Brightness = 2 + 4 * flare * (1 - fadeOut)
		end
		if not released and t >= st.releaseAt then
			released = true
			cue("ArmillaryLock", st, centre)
			burst(st, "Energy", "Starburst", { at = cameraFacing(centre), size = 8, lifetime = 0.3 })
		end
		for i, p in pulses do
			if not p.done and t >= p.at then
				p.done = true
				cue("ArmillaryPulse", st, centre)
				burst(st, SPECIES_LIB, "ArmillaryFrost", { at = CFrame.new(Vector3.new(centre.X, floorY, centre.Z)), size = 60, color = TINT_ICE, brightness = 1.8 })
				if not reduced or i == 1 then
					burst(st, "Impact", "ShockRingGround", { at = CFrame.new(Vector3.new(centre.X, floorY, centre.Z)), size = 2 * R, color = TINT_ICE })
				end
			end
		end
		for _, fr in frostRings do
			fr(t)
		end
		if t < st.releaseAt and not st.motes then
			st.motes = true
			burst(st, "Energy", "EnergyMotes", { at = cameraFacing(centre), size = 30, lifetime = st.releaseAt - t + 0.2, color = TINT_ICE })
		end
		return t < st.tailUntil
	end)
	st.perform = function(t, motion)
		local rise = smooth(window(t, st.windupAt, st.releaseAt))
		local fall = smooth(window(t, sustainEnd, st.tailUntil))
		local hold = rise * (1 - fall)
		pose(motion, "head", rot(30, 0, 0), hold)
		pose(motion, "tusk", rot(10, 0, 0), hold)
		pose(motion, "finL", rot(0, 0, 38), hold)
		pose(motion, "finR", rot(0, 0, -38), hold)
		pose(motion, "tail", rot(-20 + 12 * math.sin(t * 9), 0, 0), hold)
		-- A slow barrel roll while the rings turn.
		local roll = TAU * smooth(window(t, st.releaseAt, sustainEnd))
		rootMove(motion, CFrame.new(0, 1.6 * hold, 0) * CFrame.Angles(0, 0, roll))
	end
end

-- F · Inclination. One ring (21 across) draws itself upright before the caster, tilts down to 35 degrees and slides
-- the lane as an astrolabe plate: a turning brass spiral plate inside the ring, its raised leading rim 12-13 tall
-- spraying a wall of brass sparks the lane's width, a skid of dust under it. At the lane's end it stands back up and
-- rings out.
function Moves.F(st)
	local reduced = st.quality == "Reduced"
	local fp = st.footprint or {}
	local origin = typeof(fp.origin) == "Vector3" and fp.origin or st.origin
	local dir = st.direction
	local right = rightOf(dir)
	local floorY = st.floorY
	local length = fp.length or 80.75
	local R = 10.5
	local ring = Ring.new(st, if reduced then 16 else 26, { markEvery = 3 })
	local plate = mesh(st, "SpiralDisc", { material = Enum.Material.Neon, color = NIGHT_RIM:Lerp(ICE, 0.4), outline = false, transparency = 0.4 })
	local sweep = st.parts[1] and st.parts[1].sweep
	local slideStart = partAt(st, 1)
	local slideEnd = slideStart + (if sweep then sweep.duration else 0.55)
	local nextSpark = slideStart
	local sparkStep = if reduced then 0.28 else 0.14
	local rang = false
	local inclined = UP * math.cos(rad(35)) - dir * math.sin(rad(35))
	addLayer(st, function(t)
		local grip = gripPoint(st)
		local spin = (t - st.windupAt) * 5
		local standAt = origin + dir * 6
		local normal, centre, r
		local alpha = 0
		local tiltAt = st.releaseAt - 0.15
		if t < tiltAt then
			local k = smooth(window(t, st.windupAt, tiltAt))
			r = 2 + (R - 2) * k
			centre = grip:Lerp(standAt + UP * (R + 0.4), k)
			normal = dir
			stamp(st, "ringRise", r * k)
		elseif t < slideStart then
			local k = smooth(window(t, tiltAt, slideStart))
			r = R
			normal = dir:Lerp(inclined, k).Unit
			centre = (standAt + UP * (R + 0.4)):Lerp(standAt + UP * (R * math.sin(rad(35)) + 0.6), k)
		else
			local k = easeOut(window(t, slideStart, slideEnd), 1.3)
			local up = smooth(window(t, slideEnd, slideEnd + 0.25))
			r = R
			normal = inclined:Lerp(-dir, up).Unit
			local dist = 6 + (length - R - 6) * k
			centre = origin + dir * dist + UP * (R * math.sin(rad(35)) + 0.6 + (R * 0.4) * up)
			alpha = smooth(window(t, slideEnd + 0.15, st.tailUntil))
			if t >= nextSpark and t <= slideEnd then
				nextSpark += sparkStep
				local rim = centre + dir * R * math.cos(rad(35)) + UP * R * math.sin(rad(35))
				burst(st, SPECIES_LIB, "BrassSparks", { at = CFrame.new(Vector3.new(rim.X, floorY, rim.Z)), size = 24, direction = dir, brightness = 1.8 })
				if not reduced then
					burst(st, "Impact", "SkidDust", { at = CFrame.new(Vector3.new(centre.X, floorY, centre.Z)), size = 16, direction = dir })
				end
			end
			if t >= slideEnd and not rang then
				rang = true
				chime(st, centre, 14)
			end
			stamp(st, "plate", (1 - alpha) * R * 2)
		end
		local frame = planeFrame(centre, normal, right)
		ring:Set(frame, r, { width = 1.6, thick = 0.65, alpha = alpha, spin = spin, reveal = smooth(window(t, st.windupAt, st.windupAt + 0.3)), cull = true, floorY = floorY,
			glow = if t >= st.releaseAt then 1 else 0.5 })
		if plate then
			if t < tiltAt then
				plate:SetTransparency(1)
			else
				plate:SetSize(Vector3.new(r * 1.9, 0.35, r * 1.9))
				plate:PivotTo(frame * CFrame.Angles(0, -spin * 1.5, 0))
				plate:SetTransparency(math.clamp(0.35 + alpha * 0.7, 0, 1))
			end
		end
		return t < st.tailUntil
	end)
	st.perform = function(t, motion)
		local load, strike, recover = swingWeights(t, st.windupAt, st.releaseAt, 0.18, 0.3)
		pose(motion, "head", rot(26, 0, 0), load)
		pose(motion, "head", rot(-36, 0, 0), strike)
		pose(motion, "spine", rot(-10, 0, 0), strike)
		pose(motion, "finL", rot(0, 0, 34), load + strike)
		pose(motion, "finR", rot(0, 0, -34), load + strike)
		pose(motion, "tail", rot(30, 0, 0), strike)
		rootMove(motion, CFrame.new(0, 0.6 * load - 0.7 * strike, -0.6 * strike * (1 - recover)))
	end
end

-- R · Precession. One great ring 44 across rises off the floor and leans over 55 degrees (36 tall), carrying two ice
-- moons. Its axis swings round twice (one turn per server part): the low arc scrapes round the disc scoring a glowing
-- circle into the floor and throwing brass sparks, the outer floor ring brightening under it. Then it settles flat,
-- rings once and fades.
function Moves.R(st)
	local reduced = st.quality == "Reduced"
	local origin = partOrigin(st, 1) or st.origin
	local floorY = st.floorY
	local base = Vector3.new(origin.X, floorY, origin.Z)
	local dir = st.direction
	local R = 22
	local lean = rad(55)
	local ring = Ring.new(st, if reduced then 18 else 30, { markEvery = 3 })
	local moons = { newBall(st, 2.6, ICE, Enum.Material.Neon, ICE), newBall(st, 2.6, ICE, Enum.Material.Neon, ICE) }
	local turnStart = partAt(st, 1)
	local turnEnd = partAt(st, #st.parts) + (partAt(st, #st.parts) - turnStart)
	local turns = #st.parts
	local scoreN = if reduced then 14 else 26
	local scoreR = R * math.cos(lean)
	local score = {}
	for i = 1, scoreN do
		score[i] = { part = takePart(st, Enum.PartType.Block, BRASS_GLOW, Enum.Material.Neon, Vector3.new(1, 0.15, 0.5)), litAt = nil }
	end
	local psi0 = math.atan2(-dir.Z, -dir.X) -- the low arc starts on the camera side, so the ring first leans up and away
	local nextSpark = turnStart
	local sparkStep = if reduced then 0.35 else 0.2
	addLayer(st, function(t)
		local rise = smooth(window(t, st.windupAt, st.releaseAt))
		local settle = smooth(window(t, turnEnd, turnEnd + 0.4))
		local fade = smooth(window(t, turnEnd + 0.25, st.tailUntil))
		local alpha = math.max(fade, 1 - smooth(window(t, st.windupAt, st.windupAt + 0.2)))
		local turnK = window(t, turnStart, turnEnd)
		local psi = psi0 + TAU * turns * turnK * (0.75 + 0.25 * turnK) / 1.0
		local a = lean * rise * (1 - settle)
		local lowDir = Vector3.new(math.cos(psi), 0, math.sin(psi))
		-- Plane normal tilted by `a` toward the low side (the ring falls away to lowDir); the centre rises so the low arc
		-- touches the floor at R cos(a) from the caster.
		local normal = (UP * math.cos(a) + lowDir * math.sin(a)).Unit
		local centre = base + UP * (R * math.sin(a) + 0.4)
		local frame = planeFrame(centre, normal, lowDir)
		local spin = (t - st.windupAt) * 1.3
		ring:Set(frame, R * (0.6 + 0.4 * rise), { width = 3.0, thick = 1.1, alpha = alpha, spin = spin, cull = true, nearCull = 0.25, floorY = floorY, glow = 0.6 + 0.4 * turnK * (1 - fade) })
		stamp(st, "greatRing", R * 2 * math.sin(a) * (1 - alpha))
		for i, m in moons do
			local p = ringPoint(frame, R * (0.6 + 0.4 * rise), spin * 2.2 + i * math.pi)
			m.CFrame = CFrame.new(p)
			setAlpha(m, alpha, floorY)
		end
		-- The low arc's floor contact scores the circle as it passes and throws sparks.
		local contact = base + lowDir * scoreR
		if t >= turnStart and t <= turnEnd then
			for i, s in score do
				local ang = (i - 0.5) / scoreN * TAU
				local rel = (psi - ang) % TAU
				if not s.litAt and turnK > 0 and rel < 0.35 then
					s.litAt = t
				end
			end
			if t >= nextSpark then
				nextSpark += sparkStep
				local tangent = Vector3.new(-math.sin(psi), 0, math.cos(psi))
				burst(st, SPECIES_LIB, "BrassSparks", { at = CFrame.new(contact), size = 18, direction = tangent, brightness = 1.8 })
				burst(st, "Energy", "SparkShower", { at = CFrame.new(contact + UP * 1), size = 10, lifetime = 0.5 })
			end
		end
		local list, frames = {}, {}
		for i, s in score do
			local ang = (i - 0.5) / scoreN * TAU
			local p = base + Vector3.new(math.cos(ang), 0, math.sin(ang)) * scoreR + UP * 0.12
			s.part.Size = Vector3.new(TAU * scoreR / scoreN * 1.05, 0.15, 0.6)
			table.insert(list, s.part)
			table.insert(frames, CFrame.fromMatrix(p, Vector3.new(-math.sin(ang), 0, math.cos(ang)), UP))
		end
		Workspace:BulkMoveTo(list, frames, Enum.BulkMoveMode.FireCFrameChanged)
		for _, s in score do
			local tr = if s.litAt then math.clamp(0.1 + window(t, s.litAt + 0.3, st.tailUntil) * 0.9, 0, 1) else 1
			setAlpha(s.part, tr, floorY)
		end
		if t >= turnStart and not st.rang then
			st.rang = true
			cue("PrecessionHum", st, centre)
			chime(st, contact + UP * 2, 10)
		end
		return t < st.tailUntil
	end)
	st.perform = function(t, motion)
		local rise = smooth(window(t, st.windupAt, st.releaseAt))
		local turnK = window(t, turnStart, turnEnd)
		local settle = smooth(window(t, turnEnd, turnEnd + 0.5))
		local hold = rise * (1 - settle)
		-- The tusk circles with the ring's axis while the body rolls round.
		local psi = TAU * turns * turnK
		pose(motion, "head", rot(18 + 10 * math.sin(psi), 24 * math.cos(psi), 0), hold)
		pose(motion, "spine", rot(0, 0, 18 * math.sin(psi)), hold)
		pose(motion, "finL", rot(0, 0, 30), hold)
		pose(motion, "finR", rot(0, 0, -30), hold)
		pose(motion, "tail", rot(0, 30 * math.sin(psi * 2), 0), hold)
		rootMove(motion, CFrame.new(0, 1.0 * hold, 0) * CFrame.Angles(0, 0, TAU * turnK))
	end
end

-- Q · Grand conjunction. Night falls (one grade per client; stars low over the horizon), and an orrery opens over the
-- field: three brass rings 100, 88 and 76 across, tilted across the view (never end-on), turning and carrying five
-- planets. They slow; one by one the planets leave their rings and line up along a slanted line from the sky down to
-- the target, a chime each, a warm line joining them. The narwhal raises its tusk along the line (a thread of light
-- joins its tusk to the row). On the fifth a column of warm white-gold light 25 across comes down the row into the
-- floor, the planets flare, and three bell rings and a bell wave spread from the column across the field. The night
-- lifts as the rings fade; three planets stay as the hook's moons.
local night = nil

local function attachNightLighting(nt)
	if nt.grade then
		return
	end
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "S52NightGrade"
	grade.Parent = Lighting
	nt.grade = grade
	-- Review 1 Dec: a grade alone gave a grey-olive world. Night is this client's own Lighting (one per client), restored
	-- exactly at the end: the clock runs on through dusk to night and ambient sinks to night blue; Neon stays lit.
	nt.saved = { clock = Lighting.ClockTime, brightness = Lighting.Brightness, ambient = Lighting.Ambient, outdoor = Lighting.OutdoorAmbient }
end

local function acquireNight(st, centre)
	local ownerManual = st.kind == "avatar" and player ~= nil and st.userId == player.UserId
	if night and not night.done then
		if st.tailUntil > night.untilAt then
			night.untilAt = st.tailUntil
		end
		if ownerManual then
			attachNightLighting(night)
		end
		night.reused = (night.reused or 0) + 1
		return night
	end
	local nt = { startAt = st.windupAt, untilAt = st.tailUntil, centre = centre, own = {}, stars = {}, quality = st.quality }
	if ownerManual then
		attachNightLighting(nt)
	end
	local count = if st.quality == "Reduced" then 12 else 28
	local dir = st.direction
	for i = 1, count do
		local az = math.atan2(dir.Z, dir.X) + (hash(i * 3.3) - 0.5) * rad(130)
		local el = rad(4 + 12 * hash(i * 7.1))
		local d = 180 + 60 * hash(i * 1.7)
		local p = centre + Vector3.new(math.cos(az) * math.cos(el), math.sin(el), math.sin(az) * math.cos(el)) * d
		local s = takePart(nt, Enum.PartType.Ball, if i % 4 == 0 then BRASS_GLOW else ICE:Lerp(CORE, 0.5), Enum.Material.Neon, Vector3.one * (0.8 + 1.4 * hash(i * 9.1)), "sphere")
		s.Name = "S52Star"
		s.CFrame = CFrame.new(p)
		nt.stars[i] = { part = s, twinkle = hash(i * 4.4) * TAU }
	end
	night = nt
	return nt
end

local function stepNight(now)
	local nt = night
	if not nt then
		return
	end
	if now > nt.untilAt + 0.05 then
		nt.done = true
		if nt.grade then
			nt.grade:Destroy()
		end
		local sv = nt.saved
		if sv then
			Lighting.ClockTime, Lighting.Brightness, Lighting.Ambient, Lighting.OutdoorAmbient = sv.clock, sv.brightness, sv.ambient, sv.outdoor
		end
		dropParts(nt)
		night = nil
		return
	end
	local fall = smooth(window(now, nt.startAt, nt.startAt + 0.6))
	local lift = smooth(window(now, nt.untilAt - 0.8, nt.untilAt))
	local k = fall * (1 - lift)
	local camera = Workspace.CurrentCamera
	local d = if camera then (camera.CFrame.Position - nt.centre).Magnitude else 0
	local near = 1 - clamp01((d - 90) / 60)
	k *= near
	nt.k = k
	-- Night by tint and contrast more than brightness, so the column and planets stay the brightest pixels (gate r2).
	-- (gate r3: a strong blue tint turned the warm column pale blue; the grade stays light, the night is in the Lighting.)
	if nt.grade then
		nt.grade.Brightness = -0.16 * k
		nt.grade.Contrast = 0.2 * k
		nt.grade.Saturation = -0.1 * k
		nt.grade.TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(214, 218, 240), k)
	end
	local sv = nt.saved
	if sv then
		local nightK = fall * (1 - lift) -- the Lighting is global to this client: no distance fade
		Lighting.ClockTime = (sv.clock + ((24.4 - sv.clock) % 24) * nightK) % 24
		Lighting.Brightness = sv.brightness * (1 - 0.75 * nightK)
		Lighting.Ambient = sv.ambient:Lerp(Color3.fromRGB(26, 32, 62), nightK)
		Lighting.OutdoorAmbient = sv.outdoor:Lerp(Color3.fromRGB(34, 42, 84), nightK)
	end
	for _, s in nt.stars do
		s.part.Transparency = 1 - k * (0.55 + 0.45 * math.sin(now * 3 + s.twinkle) ^ 2)
	end
end

function Moves.Q(st)
	local reduced = st.quality == "Reduced"
	local dir = st.direction
	local right = rightOf(dir)
	local floorY = st.floorY
	local target = partOrigin(st, 1) or (st.origin + dir * 40)
	target = Vector3.new(target.X, floorY, target.Z)
	local casterFloor = Vector3.new(st.origin.X, floorY, st.origin.Z)
	acquireNight(st, target)
	-- The orrery: centred between the caster and the target, 24 up, so its far arcs cross the follow camera's view.
	-- Review 1 Dec: the orrery is the held peak's identity. Three rings 92, 80 and 68 across cross like an armillary
	-- 48 studs ahead, 14 up; each tilts about a horizontal axis near the camera's right, so its far arc rises across the
	-- view and its near arc sinks out of the floor band (never end-on, never concentric to the camera).
	local O = casterFloor + dir * 48 + UP * 14
	local rightAz = math.atan2(right.Z, right.X)
	local rings = {
		{ r = 46, tilt = 28, az = rightAz, spin = 0.32, n = if reduced then 22 else 34 },
		{ r = 40, tilt = 44, az = rightAz + rad(50), spin = -0.26, n = if reduced then 20 else 30 },
		{ r = 34, tilt = 58, az = rightAz - rad(55), spin = 0.4, n = if reduced then 18 else 26 },
	}
	for _, rg in rings do
		rg.ring = Ring.new(st, rg.n, { markEvery = if reduced then 3 else 2 })
	end
	-- The planet line: from S (high, to the right and past the target) down to the target.
	local S = target + UP * 30 + right * 22 + dir * 10
	local lineDir = (target - S).Unit
	local slots = {}
	for k = 1, 5 do
		slots[k] = S:Lerp(target, 0.08 + 0.17 * (k - 1))
	end
	local planetSpec = {
		{ size = 11, color = BRASS_LIGHT, material = Enum.Material.Metal, ring = 1, a = 0.4 },
		{ size = 9, color = ICE, material = Enum.Material.Neon, ring = 2, a = 2.1 },
		{ size = 10, color = BRASS_GLOW, material = Enum.Material.Metal, ring = 3, a = 4.0 },
		{ size = 8, color = CORE, material = Enum.Material.Neon, ring = 1, a = 3.3 },
		{ size = 9, color = ICE, material = Enum.Material.Neon, ring = 2, a = 5.2 },
	}
	local planets = {}
	for k, spec in planetSpec do
		local ball = newBall(st, spec.size, spec.color, spec.material, if spec.material == Enum.Material.Neon then spec.color else nil)
		ball.Name = "S52Planet"
		-- Planet 1 wears a lit band (a ring round the planet).
		local band = if k == 1 then takePart(st, Enum.PartType.Cylinder, BRASS_GLOW, Enum.Material.Neon, Vector3.new(0.35, spec.size * 1.9, spec.size * 1.9), "disc") else nil
		planets[k] = { spec = spec, ball = ball, band = band, chimeAt = st.windupAt + 0.75 + 0.3 * (k - 1), chimed = false, flash = 0 }
	end
	local columnAt = st.releaseAt
	local contact = st.contactAt
	-- Ring turn: full speed until 0.7 s, then 15% speed (continuous, never running backward).
	local function turned(rg, t)
		local e = math.max(0, t - st.windupAt)
		return rg.spin * (math.min(e, 0.7) + 0.15 * math.max(0, e - 0.7))
	end
	local bellAt = partAt(st, 2)
	local columnCore = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = Color3.fromRGB(255, 252, 242), outline = false })
	local columnGlow = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = COLUMN_GLOW, outline = false, transparency = 0.5 })
	local bells = {}
	for i = 1, (if reduced then 2 else 3) do
		bells[i] = groundRing(st, target, 3, 40, bellAt + (i - 1) * 0.12, bellAt + 0.7 + (i - 1) * 0.12, if i == 1 then CORE else BRASS_GLOW, 1.4 - 0.3 * i)
	end
	local wave = mesh(st, "RingWall", { material = Enum.Material.Neon, color = BRASS_GLOW, outline = true, outlineColor = NIGHT })
	local lineA0, lineA1, lineBeam = nil, nil, nil
	local tuskA0, tuskA1, tuskBeam = nil, nil, nil
	local struck = false
	local qLight = nil
	st.holdMoonsUntil = st.tailUntil - 0.6
	local handed = false
	addLayer(st, function(t)
		if not handed and t >= st.holdMoonsUntil - 0.02 then
			handed = true
			local now = moonNow()
			for k, moon in castMoons(st) do
				local p = planets[k]
				if p then
					moon.handoff = { from = p.ball.Position, at = now, untilAt = now + 0.5 }
				end
			end
		end
		local open = smooth(window(t, st.windupAt, st.windupAt + 0.6))
		local fade = smooth(window(t, st.tailUntil - 1.0, st.tailUntil))
		-- Rings: draw on, turn (slowing toward the conjunction), shake when the column strikes.
		for i, rg in rings do
			local az = rg.az + (t - st.windupAt) * 0.12 * (if i % 2 == 0 then -1 else 1)
			local axis = Vector3.new(math.cos(az), 0, math.sin(az))
			local frame = CFrame.new(O) * CFrame.fromAxisAngle(axis, rad(rg.tilt))
			rg.frame = frame
			local ringK = envelope(t, contact, contact + 0.5, 0.02, 0.45)
			rg.ring:Set(frame, rg.r * (1 + 0.04 * ringK), { width = 4.6, thick = 1.6, alpha = fade, minY = floorY + 5, spin = turned(rg, t),
				reveal = smooth(window(t, st.windupAt + 0.08 * i, st.windupAt + 0.5 + 0.08 * i)), cull = true, floorY = floorY, glow = 0.5 + 0.5 * ringK })
			stamp(st, "orreryRing" .. i, rg.r * 2 * open * (1 - fade))
		end
		-- Planets: ride their rings until their chime, then glide onto the line.
		for k, p in planets do
			local rg = rings[p.spec.ring]
			local onRing = ringPoint(rg.frame, rg.r, p.spec.a + turned(rg, t))
			local glide = smooth(window(t, p.chimeAt - 0.22, p.chimeAt))
			local pos = onRing:Lerp(slots[k], glide)
			if t >= p.chimeAt and not p.chimed then
				p.chimed = true
				p.flash = 1
				chime(st, slots[k], 12 + p.spec.size)
			end
			local strike = envelope(t, contact - 0.02, contact + 0.5, 0.02, 0.45)
			p.flash = math.max(p.flash - 1 / 15, strike)
			p.ball.CFrame = CFrame.new(pos)
			p.ball.Size = Vector3.one * p.spec.size * (1 + 0.35 * p.flash)
			if p.spec.material == Enum.Material.Neon then
				p.ball.Color = p.spec.color:Lerp(Color3.new(1, 1, 1), p.flash)
			end
			setAlpha(p.ball, math.max(1 - open, fade), floorY)
			if p.band then
				p.band.CFrame = CFrame.new(pos) * CFrame.Angles(0.5, 0.3, math.pi / 2 + 0.4)
				setAlpha(p.band, math.max(1 - open, fade), floorY)
			end
		end
		-- The warm line joining the aligned planets.
		local aligned = 0
		for _, p in planets do
			if p.chimed then
				aligned += 1
			end
		end
		if aligned >= 2 then
			if not lineBeam then
				lineA0, lineA1 = attachment(st, slots[1]), attachment(st, slots[2])
				lineBeam = beam(st, "Energy", "BeamStrip", lineA0, lineA1, { width = 1.4, textureSpeed = 2, color = TINT })
			end
			lineA1.WorldPosition = slots[aligned]
		end
		-- The narwhal raises its tusk along the line: a thread of light joins the tusk tip to the lowest planet.
		if aligned >= 5 and st.kind == "pet" and not tuskBeam and t < contact + 0.6 then
			local grip = gripPoint(st)
			tuskA0, tuskA1 = attachment(st, grip), attachment(st, slots[5])
			tuskBeam = beam(st, "Energy", "BeamStrip", tuskA0, tuskA1, { width = 0.8, textureSpeed = 3, color = TINT })
		end
		if tuskA0 then
			tuskA0.WorldPosition = gripPoint(st)
		end
		-- The column comes down the row of planets into the floor.
		local top = S - lineDir * 70
		local descend = easeOut(window(t, columnAt, contact), 1.6)
		local thin = smooth(window(t, contact + 0.5, st.tailUntil - 0.3))
		if t >= columnAt then
			local bottom = top:Lerp(target, descend)
			local length = (bottom - top).Magnitude
			-- BeamCylinder's pivot is its start (base): put it at the bottom with +Y up the line.
			-- Orthonormal basis (the line leans toward `right`, so `right` itself is not perpendicular to it).
			local frame = planeFrame(bottom, -lineDir, right)
			if columnCore then
				columnCore:SetSize(Vector3.new(8 * (1 - 0.6 * thin), length, 8 * (1 - 0.6 * thin)))
				columnCore:PivotTo(frame)
				columnCore:SetTransparency(math.clamp(thin * 1.05, 0, 1))
			end
			if columnGlow then
				columnGlow:SetSize(Vector3.new(24 * (1 - 0.3 * thin), length, 24 * (1 - 0.3 * thin)))
				columnGlow:PivotTo(frame)
				columnGlow:SetTransparency(math.clamp(0.6 + thin * 0.4, 0, 1))
			end
			stamp(st, "column", 25 * length * (1 - thin))
		else
			hide(columnCore)
			hide(columnGlow)
		end
		if t >= contact and not struck then
			struck = true
			cue("ConjunctionStrike", st, target)
			burst(st, SPECIES_LIB, "ConjunctionStrike", { at = CFrame.new(target), size = 80, brightness = 2 })
			burst(st, "Impact", "ImpactFlash", { at = cameraFacing(target + UP * 4), size = 30, lifetime = 0.35 })
			burst(st, "Impact", "CraterRim", { at = CFrame.new(target), size = 28 })
			burst(st, "Impact", "SmokeLinger", { at = CFrame.new(target), size = 28, color = { dark = NIGHT, emissive = NIGHT_RIM, core = CORE }, passes = { "dark" } })
			qLight = light(st, target + UP * 6, CORE, 6, 60)
		end
		if qLight then
			qLight.Brightness = 6 * (1 - window(t, contact, contact + 1.2))
		end
		for _, b in bells do
			b(t)
		end
		if wave then
			if t < bellAt then
				wave:SetTransparency(1)
			else
				local k = window(t, bellAt, bellAt + 0.75)
				local r = 4 + 36 * easeOut(k, 2)
				wave:SetSize(Vector3.new(2 * r, 6 * (1 - 0.6 * k), 2 * r))
				wave:PivotTo(CFrame.new(target))
				wave:SetTransparency(math.clamp(k ^ 1.5, 0, 1))
				stamp(st, "bellWave", r * (1 - k))
			end
		end
		return t < st.tailUntil
	end)
	st.perform = function(t, motion)
		local rise = smooth(window(t, st.windupAt, st.windupAt + 1.0))
		local raise = smooth(window(t, st.windupAt + 0.7, columnAt))
		local recoil = envelope(t, contact - 0.02, contact + 0.6, 0.05, 0.5)
		local fall = smooth(window(t, st.tailUntil - 0.8, st.tailUntil))
		local hold = 1 - fall
		pose(motion, "head", rot(20 + 34 * raise, 0, 0), rise * hold)
		pose(motion, "spine", rot(14 * raise - 10 * recoil, 0, 0), hold)
		pose(motion, "finL", rot(0, 0, 40), rise * hold)
		pose(motion, "finR", rot(0, 0, -40), rise * hold)
		for _, p in planets do
			pose(motion, "tail", rot(-12 * envelope(t, p.chimeAt - 0.02, p.chimeAt + 0.2, 0.02, 0.18), 0, 0), 1)
		end
		rootMove(motion, CFrame.new(0, 2.4 * rise * hold, 0.8 * recoil))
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
	local hook = kit.hook
	if type(hook) == "table" and hook.orbit then
		local ok, err = pcall(syncMoons, st, hook.orbit)
		if not ok then
			noteError(err)
		end
	end
	local script = Moves[st.slot]
	if script then
		local ok, err = pcall(script, st)
		if not ok then
			noteError(err)
			warn("[S52] " .. tostring(err))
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
	if kind == "CastPulse" and payload.beat == "orbit" then
		moonStrike(payload) -- acts only on a moon this module holds (fieldId)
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
			-- Moons of a cast canceled before its first damaging frame never rise (server cancel()).
			local list = castMoons(st)
			for _, moon in list do
				if moonNow() < moon.from then
					moon.leaving = moonNow() - 1
				end
			end
			finishState(st)
		end
	elseif kind == "CastRejected" then
		finishState(st)
	end
end

-- ── Frame step ───────────────────────────────────────────────────────────────────────────────────
local recent = {}
S52.Recent = recent
-- Re-pose cost (the gate reads it, S13's convention): micro-seconds spent in applyPose per posed frame.
S52.Stats = { poseMicros = 0, poseFrames = 0, poseMaxMicros = 0 }

local function step()
	if not enabled() then
		if next(casts) then
			for _, st in casts do
				finishState(st)
			end
		end
		if night then
			night.untilAt = -1 -- restore this client's Lighting at once
			pcall(stepNight, serverNow())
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
			local model = petModel(st)
			if model and model.PrimaryPart then
				local motion = petMotions[model] or {}
				petMotions[model] = motion
				local ok, err = pcall(st.perform, t, motion)
				if not ok then
					noteError(err)
				end
			end
		end
	end
	local poseStart = os.clock()
	local posed = false
	for model, motion in petMotions do
		posed = true
		local ok, err = pcall(applyPose, model, motion)
		if not ok then
			noteError(err)
		end
	end
	if posed then
		local us = (os.clock() - poseStart) * 1e6
		S52.Stats.poseMicros += us
		S52.Stats.poseFrames += 1
		S52.Stats.poseMaxMicros = math.max(S52.Stats.poseMaxMicros, us)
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
		for h in st.meshes do
			law11Handle(h, st.floorY)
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
	if not S52.frozen then
		moonClock = nil
		local ok, err = pcall(stepNight, now)
		if not ok then
			noteError(err)
		end
	elseif not moonClock then
		moonClock = now
	end
	local ok, err = pcall(stepOrbits, moonNow())
	if not ok then
		noteError(err)
	end
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function S52.Start()
	if started then
		return
	end
	started = true
	S52.connections = {}
	RunService:BindToRenderStep("S52SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
		local t0 = os.clock()
		local ok, err = pcall(step)
		if next(casts) or next(orbits) then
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
		if not remote or S52.stopped then
			return
		end
		S52.connections[#S52.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
			if (routed and kind ~= "CastVerb") then
				return
			end
			local ok, err = pcall(onEvent, kind, payload)
			if not ok then
				noteError(err)
			end
		end)
	end)
	-- Warm the sheets this kit plays (package 4: since v236 sheets requested while the switch is off warm when it turns on).
	if Flip and Flip.Preload then
		local list = { { "Energy", "RingPulse" }, { "Energy", "SparkShower" }, { "Energy", "Starburst" }, { "Energy", "EnergyImpact" },
			{ "Energy", "MuzzleFlare" }, { "Energy", "EnergyMotes" }, { "Energy", "BeamStrip" }, { "Impact", "ShockRingGround" },
			{ "Impact", "ImpactFlash" }, { "Impact", "CraterRim" }, { "Impact", "SkidDust" } }
		for _, effect in { "ArmillaryFrost", "ConjunctionStrike", "PlanetChime", "BrassSparks" } do
			if Species and Species[effect] then
				table.insert(list, { SPECIES_LIB, effect })
			end
		end
		task.spawn(function()
			pcall(Flip.Preload, list)
		end)
	end
end

function S52.Debug()
	local live = {}
	for id, st in casts do
		table.insert(live, { castId = id, slot = st.slot, beat = st.beat, kind = st.kind, layers = #st.layers, quality = st.quality, flips = #st.flips, own = #st.own })
	end
	local moonCount = 0
	for _, orbit in orbits do
		for _ in orbit.moons do
			moonCount += 1
		end
	end
	return { stats = stats, live = live, moons = moonCount, night = night ~= nil, species = Species ~= nil }
end

-- Studio: every live moon with its server orbit and drawn position (law 10 check of the ring tilt against the band).
function S52.Moons()
	local out = {}
	local now = moonNow()
	for key, orbit in orbits do
		local centre = casterCentre(orbit)
		for id, moon in orbit.moons do
			local p = moon.lastPos
			local r = if p and centre then flat(p - centre).Magnitude else nil
			table.insert(out, { caster = key, id = id, radius = moon.radius, width = moon.width, drawnRadius = r,
				insideBand = r ~= nil and math.abs(r - moon.radius) <= moon.width / 2, from = moon.from, to = moon.to, now = now })
		end
	end
	return out
end

function S52.WaitFreeze(slot, field, offset, kind, timeout)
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
		S52.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

function S52.FreezeAt(castId, field, offset)
	local st = casts[castId]
	if not IS_STUDIO or not st then
		return { error = "no cast" }
	end
	if Director and Director.Thaw then
		Director.Thaw()
	end
	S52.frozen = false
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	local deadline = os.clock() + 10
	while clockOf(castId) < target and os.clock() < deadline do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		S52.frozen = true
	end
	return { castId = castId, frozenAt = clockOf(castId) - st.windupAt }
end

function S52.Thaw()
	S52.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

function S52.Stop()
	S52.stopped = true
	RunService:UnbindFromRenderStep("S52SpeciesLayers")
	for _, c in S52.connections or {} do
		c:Disconnect()
	end
	for _, st in casts do
		finishState(st)
	end
	for key, orbit in orbits do
		dropParts(orbit)
		orbits[key] = nil
	end
	if night then
		night.untilAt = -1
		stepNight(serverNow())
	end
end

function S52.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	S52.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("S52StudioBridge")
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

function S52.LayerLog(castId)
	if castId then
		return layerLogs[castId]
	end
	local out = {}
	for _, id in layerOrder do
		table.insert(out, layerLogs[id])
	end
	return out
end

-- Studio bench: re-pose cost of n S52 atlas bodies with a full cast pose (the re-pose is per S52 body only).
function S52.Bench(n, frames)
	if not IS_STUDIO then
		return nil
	end
	local Rig = require(ReplicatedStorage.Shared.Pets.AtlasPetRig)
	local models = {}
	for i = 1, n or 5 do
		local m = Rig.Build(KIT_ID)
		m:PivotTo(CFrame.new(40 + i * 12, 0, 300))
		m.Parent = ownParent()
		models[i] = m
	end
	local total, peak = 0, 0
	for _ = 1, frames or 120 do
		local t0 = os.clock()
		for _, m in models do
			local motion = {}
			pose(motion, "head", rot(30, 10, 0), 1)
			pose(motion, "spine", rot(0, 0, 18), 1)
			pose(motion, "finL", rot(0, 0, 38), 1)
			pose(motion, "finR", rot(0, 0, -38), 1)
			pose(motion, "tail", rot(-20, 0, 0), 1)
			rootMove(motion, CFrame.new(0, 1.6, 0) * CFrame.Angles(0, 0, 0.7))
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

S52.Moves = Moves
S52.Ring = Ring
S52.CHANNEL = CHANNEL

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("S52StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "S52StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = S52[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

S52.Start()

return S52
