--!nonstrict
-- L06 Belltusk species layers for the pet ability overhaul (Phase 4 batch 5, claude-ability-l06-1203).
--
-- Kit: Shared.Pets.AbilityKits.L06 (roster-1 "L06 Belltusk": unstoppable momentum, wild boar, Tier 3, Heavy). This
-- module draws what is specific to the species on top of the Cast Director's shared spectacle stack: the brass tusk
-- crescents and the barge bell of the M1, the gilt ram's-head construct and its furrow (E), the upright brass gong of
-- the shoulder check (F), the three-paw charge and the cone of brass shards (R), and the Last buttress set piece
-- (runway of light, the brick-built brass colossus head 45 tall on the sweep front, the smoke-grey cathedral buttress
-- it breaks and the blocks that fall back along the lane), plus the Momentum hook made visible: the brass shoulder
-- plate glows with abilityKit.hook.travel (in casts) and the AbilityHookL06 counter (between casts).
-- Hero meshes come from VfxMeshPool (CrescentThick, ConeShock, DiscRipple, Shard, Brick2x4 and friends), plain parts
-- from a small own pool (folder L06Fx), the Niagara layers play through AbilityFlipbookPlayer (shared Energy/Impact
-- bakes plus the species bakes in Shared.Vfx.L06BelltuskNiagara, registered as AbilityLibrary.Belltusk), and the pet
-- performance re-poses the AtlasPetRig boar. The avatar's body belongs to the universal cast clip (AvatarCastAnimator);
-- L06 draws only a hand-side brass plate there.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "L06". It listens to EchowingNet.CastFX itself; the Cast Director loads it
-- from controllers/AbilitySpecies. Plumbing: L08 (batch 4, S50 lineage) with S30's probe-plan law 11 (G16).
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at, tailUntil) on
-- CastDirector.Clock(castId), so hit-stop pauses these layers with the rest of the cast; casts end on the cast clock.
-- Ownership in motion: the tusk crescents start on the caster's tusk socket (CastOriginL/R) or the avatar hand, the
-- R pressure bands and the plate follow the caster every frame; released crescents, the ram, the gong, the shards,
-- the colossus head (on the server sweep front), the buttress and the falling blocks stay at their server positions.
--
-- Performance: keyed by anatomical channel through CHANNEL (channel -> atlas group), so a rebuilt rig is a map edit.
-- Studio entry: L06.Debug(), L06.WaitFreeze(...), L06.FreezeAt(...), L06.Thaw(), L06.LayerLog(), L06.Bench(n, frames),
-- L06.Stats (poseMicros / poseFrames / poseMaxMicros), L06.PlateState() (idle plate watcher).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local L06 = {}

local KIT_ID = "L06"
local LIB = "Belltusk" -- species Niagara library (L06BelltuskNiagara, registered at module start)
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
local MeshKit = optional(Vfx, "MeshKit") -- soft-hero retrofit G08: kit stand-ins
local Species = nil -- the species bakes (L06BelltuskNiagara), registered as AbilityLibrary.Belltusk
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("L06BelltuskNiagara")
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
local CORE = Color3.fromRGB(255, 244, 214) -- kit core: white-hot brass
local FLAME = Color3.fromRGB(214, 158, 52) -- kit complement: polished brass (BRASS in the move code)
local ASH = Color3.fromRGB(46, 14, 20) -- kit dark: oxblood-black (DARK in the move code)
local GOLD = Color3.fromRGB(255, 206, 110) -- bright brass highlight (SHINE in the move code)
local OXBLOOD = Color3.fromRGB(128, 22, 34) -- kit saturated: oxblood enamel
local EMBER = Color3.fromRGB(255, 150, 60) -- ember glow (ash piles, the ember egg)
local ASH_LIGHT = Color3.fromRGB(112, 100, 96) -- ash pile grey
local BURN_DARK = Color3.fromRGB(96, 38, 26) -- Rework r1: scorch and burn lines on the floor (ember dark, never a bright disc)
local TINT = { emissive = FLAME, core = CORE, dark = ASH }
local TINT_GOLD = { emissive = GOLD, core = CORE, dark = ASH }
local TINT_OXBLOOD = { emissive = OXBLOOD, core = CORE, dark = ASH }
-- Studio phase (gate g1): floor rings in palette darks (no bright floor discs): a dim ember emissive, no white core.
local TINT_FLOOR = { emissive = Color3.fromRGB(112, 64, 30), core = Color3.fromRGB(90, 58, 36), dark = ASH }
local SPECIES_EFFECTS = { "BrassSparks", "OxSmoke", "GongBurst", "BrickBreak" } -- L06 Niagara systems (take t01)

local casts = {} -- castId -> state
local stats = { accepted = 0, ignored = 0, frames = 0, errors = 0, lastError = nil, meshDenied = 0, ownDenied = 0, recent = {},
	law11Faded = 0, rebirths = 0 }
L06.Stats = { poseMicros = 0, poseFrames = 0, poseMaxMicros = 0 }
local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end
local started = false
-- ── Audio envelope hooks (no sounds yet; L06/deliver/audio-cues.md lists the cues) ──────────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function L06.SetAudioHook(fn)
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

-- A species bake from the species library (L06BelltuskNiagara). No shared stand-in: a layer without its sheet is left out.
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
		beamHolder.Name = "L06BeamAnchors"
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
	fxFolder = Workspace:FindFirstChild("L06Fx")
	if not fxFolder then
		fxFolder = Instance.new("Folder")
		fxFolder.Name = "L06Fx"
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
	p:SetAttribute("L06Shape", shape)
	p.CFrame = PARK
	p.Parent = getFolder()
	return p
end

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
	if d.h and not d.h.released then
		pcall(function()
			d.h:Release()
		end)
	end
end

function Stand.GetAttribute()
	return nil
end

-- A stand-in for pool owner `castId`, nil when it cannot be made.
local function kitOwn(castId, quality, kit, color, material)
	local name = KIT_MESH[kit]
	local entry = name and MeshKit and MeshKit.Get(name)
	if not (entry and Pool) then
		return nil
	end
	local energy = entry.kind == "energy"
	local ok, h = pcall(Pool.Acquire, name, {
		castId = castId,
		quality = quality,
		lifetime = 120, -- a leak guard only: casts release on their own clocks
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

local function releaseOwn(p)
	if not p then
		return
	end
	if isStand(p) then
		p:Destroy()
		return
	end
	if p:GetAttribute("L06Tex") then
		p:Destroy() -- a textured block never goes back to the shared pool
		return
	end
	p.CFrame = PARK
	p.Transparency = 1
	local list = ownFree[p:GetAttribute("L06Shape") or "Block"]
	if list and #list < 400 then
		table.insert(list, p)
	else
		p:Destroy()
	end
end

-- own(st, shape, color, material, size, kit): a part for this cast, released at End (a kit stand-in when `kit`, or a
-- textured block for "tex:<Name>").
local function own(st, shape, color, material, size, kit)
	local cap = OWN_CAP[st.quality] or OWN_CAP.Full
	if st.ownCount >= cap then
		stats.ownDenied += 1
		return nil
	end
	if kit and string.sub(kit, 1, 4) ~= "tex:" then
		local k = kitOwn(st.castId, st.quality, kit, color or FLAME, material or Enum.Material.SmoothPlastic)
		if k then
			k.Size = size or Vector3.one
			st.ownCount += 1
			table.insert(st.own, k)
			return k
		end
	end
	local p = newOwn(shape)
	p.Color = color or FLAME
	p.Material = material or Enum.Material.SmoothPlastic
	p.Reflectance = 0
	p.Size = size or Vector3.one
	p.Transparency = 1
	p.CFrame = PARK
	if kit and string.sub(kit, 1, 4) == "tex:" then
		p:SetAttribute("L06Tex", true)
		texture(p, string.sub(kit, 5))
	end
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
	-- Law 11 template fix (brief, L14 2 Dec): test against the live warning floor when it is higher than the cast's own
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

-- Law 11 for the G08 kit stand-ins (legacy29 p3, 11 Dec; L07/L17 fix): a stand-in answers CFrame/Size with its logical
-- box, but the pooled mesh drawn for it is re-axed (longY turns a BeamCylinder's long axis to the mesh's local Y). The
-- gate's burial probe reads the drawn MeshPart's centre and unrotated Size.Y, so a horizontal Metal beam or horn rod
-- 8 studs up counts as low inside a warning while the logical box reads high and was never faded (b56 p4: Reduced
-- streak 5-6 on beamBody / horn segments). Test the drawn part; plain parts keep the old test.
local function drawnOf(part)
	if typeof(part) == "Instance" then
		return part
	end
	local d = rawget(part, "_d")
	local h = d and d.h
	if h and not h.released and h.Part then
		return h.Part
	end
	return nil
end

local function law11Part(part, floorY)
	local rec = law11Own[part]
	if rec and part.Transparency == rec.applied then
		part.Transparency = rec.base -- its element did not set it this frame
	end
	local body = drawnOf(part)
	local f = if body and part.Transparency < 1 then partFactor(body, floorY) else 1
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
	spine = "Body", head = "Head", jaw = "FaceJaw", earL = "EarL", tail = "Tail",
	foreL = "ForeL", foreR = "ForeR", hindL = "HindL", hindR = "HindR", tuskL = "HornL", tuskR = "HornR", earR = "EarR", legL = "ForeL", legR = "ForeR",
	emitter = "Emitter", emitterL = "EmitterL", emitterR = "EmitterR",
})
L06.CHANNEL = CHANNEL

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

-- ── Skinned plan rig (BelltuskRig: 22 Bones on BelltuskSkin, no Articulation; phase 2 rework, 10 Dec) ──────────
-- The keep part's rigOf needs Articulation + BlockArt and returns nil on BelltuskRig. This path (S13 Haildrum's bone
-- path) drives the rig's Bones from the same motion table the performances write (keyed by CHANNEL's group names),
-- in the model-pivot basis PetController's setBone uses: model-space deltas (-Z forward, +X right, + pitch raises the
-- front) become bone-local as basis^-1 * delta * basis. Bones BodyPlanPose drives (profile.drives) get the delta
-- composed onto this frame's PetController pose; the others are written absolutely and reset when no cast poses them.
-- BONE_MAP: channel -> { { bone, weight } }. Paired names are the boar's own side; if the rig's "L" bones sit at +X
-- the names are swapped at build (rig.swap), so the boar's left leg always takes foreL.
local BONE_MAP = {
	spine = { { "Body", 1 } },
	head = { { "Head", 1 } },
	jaw = { { "Jaw", 1 } }, -- BelltuskRig: no Jaw/Ear bones (these no-op; the head carries the toss)
	earL = { { "EarL", 1 } },
	earR = { { "EarR", 1 } },
	tail = { { "TailBase", 0.6 }, { "TailArc", 0.4 }, { "TailTip", 0.25 } }, -- BelltuskRig has no TailTip
	foreL = { { "FrontL", 1 } },
	foreR = { { "FrontR", 1 } },
	hindL = { { "HindL", 1 } },
	hindR = { { "HindR", 1 } },
	tuskL = { { "Head", 0.4 } },
	tuskR = { { "Head", 0.4 } },
}
local ROOT_BONES = { "Root", "Body" } -- lift/shove/lunge: the first that exists
local BONE_GAIN = 1.5 -- angle gain on the skinned body: the atlas angles were tuned on blocks and read weakly on the
-- 5.5-stud skinned boar at follower distance (p2 pose round 1)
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
	local species = model:GetAttribute("SpeciesId") or "L06"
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
	boneRigs[model] = rig
	L06.BoneRig = rig -- Studio check: L06.BoneRig.map / .swap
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
		local p = CFrame.new(motion.rootPivot or Vector3.zero)
		local rest = rig.root.rest
		add(rig.root.bone, rig.root.driven, rest:Inverse() * (p * motion.root * p:Inverse()) * rest)
	end
	for group, cf in motion do
		local entries = rig.map[group]
		if entries and typeof(cf) == "CFrame" then
			for _, e in entries do
				local axis, angle = cf:ToAxisAngle()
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

-- Channel-keyed pose: pose(motion, "foreR", rot(...), w). CHANNEL (keep part, rewritten by assemble_l06.py --sub) maps
-- the boar's channels to its AtlasPetRig groups: spine Body, head Head, jaw FaceJaw, earL/earR, foreL/foreR, hindL/hindR,
-- tail Tail, tuskL/tuskR (HornL/HornR, the tusks); legL/legR alias the forelegs for the Bench pose.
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

-- Whole-body shove along the model's own axes (studs; -Z is forward): the barge, the back-up, the lunge.
local function shove(motion, dz, dx, w)
	if w > 0.001 then
		motion.root = (motion.root or CFrame.identity) * CFrame.new((dx or 0) * math.min(w, 1.5), 0, dz * math.min(w, 1.5))
	end
end

-- Ears: `back` degrees pinned back (positive) or pricked forward (negative), `out` degrees flared outward. The Bench
-- pose (keep part) calls spread(motion, yaw, raise, w); on the boar it flares the ears.
local function spread(motion, back, out, w)
	pose(motion, "earR", rot(-back, 0, -out * 0.5), w)
	pose(motion, "earL", rot(-back, 0, out * 0.5), w)
end

-- A tusk toss: the head hooks up and to `side` (+1 right, -1 left), the jaw opens and that tusk leads.
local function toss(motion, side, w)
	pose(motion, "head", rot(28, -side * 22, side * 12), w)
	pose(motion, "jaw", rot(-14, 0, 0), w)
	pose(motion, if side > 0 then "tuskR" else "tuskL", rot(20, 0, side * 10), w)
end

-- ── Palette roles (kit) by name: the keep part's palette lines carry the kit values (assemble_l06.py --sub) ─────────
local BRASS = Color3.fromRGB(178, 124, 46) -- Studio s2: burnished brass for metal constructs (FLAME stays the Niagara tint)
local DARK = ASH -- kit dark: oxblood-black
local SHINE = GOLD -- bright brass highlight
local BURNISHED = Color3.fromRGB(128, 86, 34) -- burnished brass (the colossus's second brick tone)
local WHITE = Color3.new(1, 1, 1)
-- Studio s1: constructs are burnished metal (Neon turned the brass lemon-yellow); energy brass is a deeper Neon amber.
local METAL = Enum.Material.Metal
local NEON_BRASS = Color3.fromRGB(140, 102, 40)
-- Studio s6: pooled energy meshes accept only Neon/Glass/ForceField (VfxMeshPool), so a pooled brass construct is Neon
-- in a deep brass that renders as polished brass, never lemon.
local DEEP_BRASS = Color3.fromRGB(110, 84, 40)
-- Rework r1 (lead return 2 Dec): the burnished BRASS read wood-brown on the Q head and the bell; polished brass for
-- the hero constructs (gong barge, ram, Q head): warm, light, with lit edges.
local POLISHED = Color3.fromRGB(232, 182, 84)
local POLISHED_SHADE = Color3.fromRGB(196, 140, 62)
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
-- Momentum (the hook, S24's `travel` op reused): abilityKit.hook.travel.before is the Momentum this cast spends (E, F,
-- R, Q); an M1 beat spends none and shows the live counter (hook.travel.value). Between casts the owner attribute
-- AbilityHook<key> carries the live counter. 0..1 of the kit's max (6).
local HttpService = game:GetService("HttpService")
local MOMENTUM_MAX = 6
local OXBLOOD_ENAMEL = Color3.fromRGB(128, 22, 34) -- kit saturated: the enamel bands and the nose disc
local STONE = Color3.fromRGB(146, 148, 158) -- the Q buttress: smoke-grey stone (r1: cooler, it read brown under the dusk grade)
local STONE_DARK = Color3.fromRGB(96, 96, 108) -- darker courses of the buttress
local FURROW = Color3.fromRGB(70, 34, 30) -- floor marks: oxblood-brown furrow (never a bright disc)
local EARTH = Color3.fromRGB(104, 82, 62) -- ploughed clods (debris only)

local function liveMomentum(userId, key)
	local owner = Players:GetPlayerByUserId(userId)
	if not owner then
		return 0
	end
	local raw = owner:GetAttribute("AbilityHook" .. tostring(key))
	if type(raw) ~= "string" then
		return 0
	end
	local ok, data = pcall(HttpService.JSONDecode, HttpService, raw)
	if not ok or type(data) ~= "table" then
		return 0
	end
	local counters = data.counters or data
	local m = counters and counters.Momentum
	if type(m) == "table" then
		m = m.value or m.v
	end
	return if type(m) == "number" then clamp01(m / MOMENTUM_MAX) else 0
end

local function momentumOf(st)
	local hook = st.kit and st.kit.hook
	local travel = type(hook) == "table" and hook.travel
	if type(travel) == "table" and type(travel.before) == "number" then
		local stacks = travel.before
		if stacks <= 0 and type(travel.value) == "number" then
			stacks = travel.value -- M1 builds only: the plate shows what it has banked
		end
		return clamp01(stacks / math.max(1, travel.max or MOMENTUM_MAX))
	end
	local key = if st.kind == "pet" then (st.species or KIT_ID) else "avatar"
	return liveMomentum(st.userId, key)
end

-- ── The brass shoulder plate (the hook made visible) ───────────────────────────────────────────────
-- A Neon overlay on the boar's shoulder plate (the recipe's shoulderSaddle on Body; found by name, else an offset over
-- the shoulders from the body's bounding box), or a small brass disc on the avatar's casting hand.
local saddles = setmetatable({}, { __mode = "k" }) -- model -> BasePart | false
local plateOffsets = setmetatable({}, { __mode = "k" }) -- model -> CFrame (PrimaryPart space) when no saddle part

local function saddleOf(model)
	local cached = saddles[model]
	if cached ~= nil then
		return cached or nil
	end
	local found = false
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			local n = string.lower(d.Name)
			if string.find(n, "saddle", 1, true) or string.find(n, "shoulder", 1, true) then
				found = d
				break
			end
		end
	end
	saddles[model] = found
	return found or nil
end

-- World CFrame and size of the plate overlay for a pet model (Block) or nil.
local function petPlate(model)
	if not model or not model.PrimaryPart then
		return nil
	end
	local saddle = saddleOf(model)
	if saddle and saddle.Parent then
		return saddle.CFrame * CFrame.new(0, saddle.Size.Y * 0.5 + 0.05, 0), Vector3.new(saddle.Size.X * 1.06, 0.16, saddle.Size.Z * 1.06)
	end
	local off = plateOffsets[model]
	if not off then
		local ok, cf, size = pcall(model.GetBoundingBox, model)
		if not ok then
			return nil
		end
		off = model.PrimaryPart.CFrame:ToObjectSpace(cf * CFrame.new(0, size.Y * 0.5 - 0.9, -size.Z * 0.12))
		plateOffsets[model] = off
	end
	return model.PrimaryPart.CFrame * off, Vector3.new(2.8, 0.16, 2.4)
end

local function newPlate(st)
	if st.kind == "pet" then
		return own(st, "Block", BRASS, Enum.Material.Neon, Vector3.one)
	end
	return own(st, "Cylinder", BRASS, Enum.Material.Neon, Vector3.new(0.25, 1.6, 1.6))
end

-- glow 0..1: brass -> white-hot; nothing drawn at 0 (the body's own brass plate shows).
local function setPlate(st, p, glow)
	if not p then
		return
	end
	if glow <= 0.02 then
		p.Transparency = 1
		return
	end
	if st.kind == "pet" then
		local cf, size = petPlate(st.model or companionModel(st.userId))
		if not cf then
			p.Transparency = 1
			return
		end
		p.Size = size
		p.CFrame = cf
	else
		local _, hand = avatarParts(st.userId)
		if not hand then
			p.Transparency = 1
			return
		end
		p.Size = Vector3.new(0.25, 1.4 + 0.5 * glow, 1.4 + 0.5 * glow)
		p.CFrame = hand.CFrame * CFrame.new(0, -hand.Size.Y * 0.42, 0) * CFrame.Angles(0, 0, rad(90))
	end
	p.Color = BRASS:Lerp(CORE, glow):Lerp(WHITE, math.max(0, glow - 0.7) / 0.3 * 0.6)
	p.Transparency = 0.62 - 0.6 * glow
end

-- The plate layer of a cast: glowFn(t) -> 0..1 (default: the Momentum this cast spends, pulsing).
local function plateLayer(st, glowFn)
	local p = newPlate(st)
	addLayer(st, function(t)
		local g = if glowFn then glowFn(t) else (st.momentum or 0) * (0.85 + 0.15 * math.sin((t - st.windupAt) * 14))
		setPlate(st, p, g)
		stamp(st, "plate", g)
		return t < st.tailUntil
	end)
	return p
end

-- ── Geometry helpers ──────────────────────────────────────────────────────────────────────────────
-- A frame at `pos` whose +Y runs along `up` and whose -Z faces `look`.
local function alongFrame(pos, up, look)
	local y = if up.Magnitude > 1e-4 then up.Unit else UP
	local z = -look
	z = z - y * z:Dot(y)
	if z.Magnitude < 1e-3 then
		z = y:Cross(Vector3.xAxis)
		if z.Magnitude < 1e-3 then
			z = y:Cross(Vector3.zAxis)
		end
	end
	z = z.Unit
	local x = y:Cross(z)
	return CFrame.fromMatrix(pos, x, y, z)
end

-- A frame whose +Y is `normal` (a disc or ring lying across `normal`), with +X near `hint`.
local function discFrame(pos, normal, hint)
	local y = normal.Unit
	local x = (hint or UP) - y * (hint or UP):Dot(y)
	if x.Magnitude < 1e-3 then
		x = y:Cross(Vector3.zAxis)
	end
	x = x.Unit
	return CFrame.fromMatrix(pos, x, y, x:Cross(y))
end

-- Crescents (MeshKit CrescentThick/Thin): the chord runs along X, the arc bulges to -Z, Y is the thin axis, and the
-- pivot is the curvature centre on the +Z side. crescentAt places the arc's bounding-box centre at `centre` with its
-- chord along `chordDir` and its bulge toward `bulgeDir` (the face then looks along the remaining axis).
local CRES = {
	CrescentThick = { y = 0.07017, z = 0.4358, pivot = 0.48237 },
	CrescentThin = { y = 0.01915, z = 0.43152, pivot = 0.34973 },
}
local function crescentAt(h, kind, centre, chordDir, bulgeDir, chord, thick, transparency)
	if not h then
		return
	end
	if chord < 0.05 or transparency >= 0.999 then
		h:SetTransparency(1)
		h:PivotTo(PARK)
		return
	end
	local spec = CRES[kind]
	local x = chordDir.Unit
	local z = -bulgeDir
	z = z - x * z:Dot(x)
	if z.Magnitude < 1e-3 then
		z = x:Cross(UP)
		if z.Magnitude < 1e-3 then
			z = x:Cross(Vector3.xAxis)
		end
	end
	z = z.Unit
	local y = z:Cross(x)
	h:SetSize(Vector3.new(chord, spec.y * chord * (thick or 1), spec.z * chord))
	h:PivotTo(CFrame.fromMatrix(centre + z * (spec.pivot * chord), x, y, z))
	h:SetTransparency(transparency)
end

-- Studio s10 (law 10): the widest fan-front crescent chord whose apex sits 0.8 inside the fan's arc and whose two ends
-- stay inside both side edges and the arc (CrescentThin depth = 0.43 x chord).
local function fanFrontChord(r, half)
	local c = 1.9 * r
	for _ = 1, 60 do
		local fwd = r - 0.8 - 0.43 * c
		if fwd > 0 and math.atan2(c * 0.5, fwd) <= half - 0.06 and math.sqrt((c * 0.5) ^ 2 + fwd ^ 2) <= r - 0.8 then
			return c
		end
		c *= 0.95
	end
	return c
end

local function crescent(st, kind, color, material, transparency)
	return mesh(st, kind, { material = material or Enum.Material.Neon, color = color, outline = false,
		transparency = transparency or 0, size = Vector3.one, cframe = PARK })
end

-- Pooled hero mesh placed by a CFrame and size each frame (hidden at transparency >= 0.999).
local function place(h, cf, size, transparency)
	if not h then
		return
	end
	if transparency >= 0.999 then
		h:SetTransparency(1)
		h:PivotTo(PARK)
		return
	end
	h:SetSize(size)
	h:PivotTo(cf)
	h:SetTransparency(transparency)
end

local function sparks(st, pos, size, life, tint)
	return sburst(st, "BrassSparks", { at = cameraFacing(pos), size = size, lifetime = life or 0.7, color = tint or TINT })
end

local function dust(st, pos, size, life)
	return sburst(st, "OxSmoke", { at = cameraFacing(pos), size = size, lifetime = life or 1.2, passes = { "dark" }, color = TINT }) -- OxSmoke is dark-only (t04)
end

local function gong(st, pos, size, life, tint)
	return sburst(st, "GongBurst", { at = cameraFacing(pos), size = size, lifetime = life or 0.7, color = tint or TINT })
end

local function rubble(st, pos, size, life)
	return sburst(st, "BrickBreak", { at = cameraFacing(pos), size = size, lifetime = life or 0.9,
		color = { emissive = SHINE, core = CORE, dark = STONE } })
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

-- A flat dark ring running out across the floor (palette dark, alpha-blended): no bright floor disc.
local function darkRing(st, center, r0, r1, t0, t1, color)
	local h = mesh(st, "RingTorus", { material = Enum.Material.Glass, color = color or DARK, outline = false, transparency = 0.35,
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
		stamp(st, "darkRing", r * (1 - k))
		h:SetSize(Vector3.new(2 * r, 0.4 * (1 - 0.5 * k), 2 * r))
		h:PivotTo(CFrame.new(center + UP * 0.3))
		h:SetTransparency(0.5 + 0.5 * k ^ 1.2) -- Studio s5: lighter so it is a ring, not a platter
		if k >= 1 then
			free(st, h)
			return false
		end
		return true
	end
end

-- The tusk socket (CastOriginR/L on the boar) or the avatar's casting hand.
local function tuskPoint(st, side)
	if st.kind == "pet" then
		local model = st.model or companionModel(st.userId)
		st.model = model
		local a = model and (findAttachment(model, if side > 0 then "CastOriginR" else "CastOriginL") or findAttachment(model, "CastOrigin"))
		if a then
			return a.WorldPosition
		end
	end
	return sourcePoint(st)
end

local function partSweep(st, i, default)
	local p = st.parts[i]
	if type(p) == "table" and type(p.sweep) == "table" and type(p.sweep.duration) == "number" then
		return p.sweep.duration
	end
	local fp = st.footprint
	local fpp = fp and fp.parts and fp.parts[i]
	return (fpp and type(fpp.sweep) == "table" and fpp.sweep.duration) or default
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

-- Pet-body visibility (kept from the template; no L06 move hides the body, the Stop entry point restores it).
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

-- M1 · Tusk knock, beats 1 and 2: a tusk toss flings one brass crescent 11 tall (chord vertical, face toward the
-- camera) up off the tusk; it sweeps across the fan (right -> left for the right tusk) while rising, a white-hot inner
-- edge on its leading side and an oxblood haze behind it; a dark scorch crescent runs to the fan edge (law 10).
local function tossBeat(st, side, height)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local radius = fp.radius or 28
	local half = rad((fp.angle or 140) / 2)
	local r0 = st.releaseAt
	local s0 = r0 - 0.1
	local sweepEnd = r0 + 0.1
	height *= 1 + 0.1 * (st.momentum or 0)
	local hot = crescent(st, "CrescentThick", NEON_BRASS)
	local core = crescent(st, "CrescentThin", CORE)
	local haze = crescent(st, "CrescentThick", DARK, Enum.Material.Glass, 0.4)
	local front = crescent(st, "CrescentThin", FURROW, Enum.Material.SmoothPlastic)
	local emitted = false
	plateLayer(st)
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, r0, 0.12, 0.25)
		pose(motion, "head", rot(-20, side * 12, 0), load)
		pose(motion, if side > 0 then "foreR" else "foreL", rot(-18, 0, 0), load)
		toss(motion, side, strike)
		pose(motion, "spine", rot(6, side * 12, -side * 6), strike)
		spread(motion, 25, 15, strike)
		pose(motion, "tail", rot(20, -side * 12, 0), strike)
	end
	addLayer(st, function(t)
		if t < s0 then
			stamp(st, "tuskCharge", window(t, st.windupAt, s0))
			return true
		end
		local k = smooth(window(t, s0, sweepEnd))
		local fade = window(t, sweepEnd + 0.06, st.tailUntil)
		local a = side * half * 0.6 * (1 - 2 * k) -- s10 (law 10): 0.85 put the crescent's low tip past the fan side
		local radial = (dir * math.cos(a) + right * math.sin(a)).Unit
		local tangent = (dir * math.sin(a) - right * math.cos(a)) * side -- the way the crescent travels
		local rise = easeOut(window(t, s0, r0 + 0.25), 2)
		local reach = 4 + (radius * 0.6 - 4) * easeOut(window(t, s0, r0 + 0.12), 2)
		local chord = height * (0.45 + 0.55 * easeOut(window(t, s0, s0 + 0.08), 2)) * (1 - 0.3 * fade)
		local centre = origin + radial * reach + UP * (chord * 0.5 + 0.6 + 4 * rise)
		local chordDir = (UP + radial * 0.22 + tangent * 0.18).Unit
		local bulge = (tangent + radial * 0.35).Unit
		crescentAt(hot, "CrescentThick", centre, chordDir, bulge, chord * 1.08, 2.8, fade ^ 1.5)
		crescentAt(core, "CrescentThin", centre + bulge * 0.35 * chord * 0.2, chordDir, bulge, chord * 0.9, 3.4, math.min(1, fade * 1.7))
		if core then
			core:SetColor(SHINE:Lerp(CORE, 0.7 + 0.3 * (st.momentum or 0)))
		end
		crescentAt(haze, "CrescentThick", centre - bulge * 0.6 + radial * 0.8, chordDir, bulge, chord * 1.14, 3, 0.4 + 0.6 * fade)
		stamp(st, "tuskCrescent", chord * (1 - fade))
		if front then
			local fk = window(t, s0, r0 + 0.02)
			local r = math.max(2, radius * easeOut(fk, 2))
			local span = 2 * r * math.sin(half)
			local fc = fanFrontChord(r * 0.8, half * 0.75) -- s11: the M1 front still read 6.3 past the edge at r, half
			crescentAt(front, "CrescentThin", origin + dir * (r * 0.8 - 0.216 * fc - 0.8) + UP * 0.35, right, dir, fc, 1,
				0.2 + 0.8 * window(t, r0 + 0.1, r0 + 0.3))
			stamp(st, "front", r * (1 - fk))
		end
		if not emitted and t >= r0 then
			emitted = true
			local tip = tuskPoint(st, side) or (origin + UP * 2)
			cue("TuskToss", st, tip)
			sparks(st, tip + UP * 1.5, 10, 0.5)
			burst(st, "Impact", "ImpactFlash", { at = cameraFacing(centre), size = 7, lifetime = 0.2, color = TINT })
		end
		return t < st.tailUntil
	end)
end

-- M1 beat 3: both tusks; two crescents 12 tall, curving outward like tusks (a V), fly down the short lane together.
local function doubleToss(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local length = fp.length or 45
	local width = fp.width or 14
	local p1 = st.parts[1]
	local at = (type(p1) == "table" and p1.at) or st.contactAt
	local dur = math.max(0.1, sweepOf(st))
	local height = 12 * (1 + 0.1 * (st.momentum or 0))
	local pair = {}
	for i = 1, 2 do
		pair[i] = { hot = crescent(st, "CrescentThick", NEON_BRASS), core = crescent(st, "CrescentThin", SHINE),
			haze = crescent(st, "CrescentThick", DARK, Enum.Material.Glass, 0.4) }
	end
	local front = crescent(st, "CrescentThin", FURROW, Enum.Material.SmoothPlastic)
	local fired = false
	plateLayer(st)
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.14, 0.25)
		pose(motion, "head", rot(-26, 0, 0), load)
		pose(motion, "spine", rot(-8, 0, 0), load)
		pose(motion, "head", rot(34, 0, 0), strike)
		pose(motion, "jaw", rot(-16, 0, 0), strike)
		pose(motion, "tuskL", rot(18, 0, -8), strike)
		pose(motion, "tuskR", rot(18, 0, 8), strike)
		spread(motion, 30, 20, strike)
		lift(motion, 0.6, strike)
	end
	addLayer(st, function(t)
		if t < st.releaseAt - 0.06 then
			stamp(st, "doubleCharge", window(t, st.windupAt, st.releaseAt))
			return true
		end
		local open = smooth(window(t, st.releaseAt - 0.06, at))
		local k = window(t, at, at + dur)
		local fade = window(t, at + dur, st.tailUntil)
		local along = 3 + (length * 0.8 - 3) * easeOut(k, 1.6)
		for i, c in pair do
			local s = if i == 1 then 1 else -1
			local lean = rad(s * 24 * open)
			local chordDir = (UP * math.cos(lean) + right * math.sin(lean)).Unit
			local bulge = (right * s + dir * 0.2).Unit
			local chord = height * (0.5 + 0.5 * open) * (1 - 0.3 * fade)
			local centre = origin + dir * along + right * s * (2 + width * 0.22 * open) + UP * (chord * 0.5 + 1 + 2.5 * k)
			crescentAt(c.hot, "CrescentThick", centre, chordDir, bulge, chord, 2.2, fade ^ 1.5)
			crescentAt(c.core, "CrescentThin", centre + bulge * 0.4, chordDir, bulge, chord * 0.9, 3, math.min(1, fade * 1.7))
			crescentAt(c.haze, "CrescentThick", centre - bulge * 0.7 + dir * 0.8, chordDir, bulge, chord * 1.12, 3, 0.4 + 0.6 * fade)
		end
		stamp(st, "tuskV", height * open * (1 - fade))
		if front then
			crescentAt(front, "CrescentThin", origin + dir * (along + 2) + UP * 0.35, right, dir, width * 1.05, 1,
				if t < at then 1 else 0.2 + 0.8 * fade)
		end
		if not fired and t >= at then
			fired = true
			cue("TuskDouble", st, origin + dir * along)
			sparks(st, origin + dir * 4 + UP * 4, 14, 0.6)
			burst(st, "Impact", "SpeedCone", { at = CFrame.lookAlong(origin + UP * 4, dir), size = 16, lifetime = 0.35, direction = dir })
		end
		return t < st.tailUntil
	end)
end

-- M1 finisher: the shoulder barge rings like a gong (lead return 1, 2 Dec: the standing bell read as a chess pawn).
-- A brass gong disc 13 across (bossed centre, oxblood rim, lit brass edge) swings up edge-on off the boar's shoulder
-- and stands tilted across the strike as the shoulder lands; it rings (a decaying wobble) and throws brass ring waves
-- 13 -> 18 tall that travel along the strike direction. Distinct from F: F plants a big 18-28 gong at the impact and
-- holds it; this one is swung, tilted, smaller, and its waves travel.
local function gongBarge(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local dest = typeof(fp.origin) == "Vector3" and fp.origin or origin
	local radius = fp.radius or 12.8
	local reduced = st.quality == "Reduced"
	local r0 = st.releaseAt
	local at = st.contactAt
	local D = 10.5 * (1 + 0.08 * (st.momentum or 0)) -- r1: 13 -> 10.5 (cover 0.43 at the follow camera); top 13+ with the lift
	local strike = (right * math.cos(rad(16)) + dir * math.sin(rad(16))).Unit -- the barge's push: forward-right
	local disc = own(st, "Cylinder", POLISHED, METAL, Vector3.one, "disc")
	local rimBack = own(st, "Cylinder", OXBLOOD_ENAMEL, Enum.Material.SmoothPlastic, Vector3.one, "disc")
	local bossRing = own(st, "Cylinder", POLISHED_SHADE, METAL, Vector3.one, "disc")
	local boss = own(st, "Ball", CORE, Enum.Material.Neon, Vector3.one, "sphere")
	local edge = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = SHINE, outline = false, size = Vector3.one, cframe = PARK })
	local waves = {}
	for i = 1, (if reduced then 2 else 3) do
		waves[i] = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = NEON_BRASS, outline = false, size = Vector3.one, cframe = PARK })
	end
	local side = 1
	local rung = false
	plateLayer(st, function(t)
		return math.max(st.momentum or 0, envelope(t, r0 - 0.1, r0 + 0.35, 0.08, 0.25))
	end)
	st.perform = function(t, motion)
		local load, hit = swingWeights(t, st.windupAt, r0, 0.16, 0.3)
		pose(motion, "spine", rot(-6, side * 18, side * 10), load)
		shove(motion, 0.8, 0, load)
		pose(motion, "spine", rot(4, -side * 10, -side * 22), hit)
		shove(motion, -2.2, side * 0.8, hit)
		pose(motion, "head", rot(-10, -side * 14, 0), hit)
		spread(motion, 45, 10, hit)
		pose(motion, "tail", rot(35, 0, 0), hit)
		pose(motion, "foreR", rot(-25, 0, 0), hit)
	end
	addLayer(st, function(t)
		if t < r0 - 0.2 then
			stamp(st, "bargeCharge", window(t, st.windupAt, r0))
			return true
		end
		-- The swing: the disc leaves the shoulder lying edge-on (normal up) and swings up to stand across the strike.
		local sw = easeOut(window(t, r0 - 0.2, at), 2.4)
		local fade = window(t, at + 0.35, st.tailUntil)
		local ring = if t >= at then math.sin((t - at) * 2 * math.pi * 7) * math.exp(-(t - at) * 4) else 0
		local normal = UP:Lerp(strike, sw)
		normal = (normal + dir * 0.18 * ring).Unit
		local size = D * (0.55 + 0.45 * sw) * (1 - 0.2 * fade)
		local shoulder = dest + right * 2.5 + UP * 1.5
		local centre = shoulder + UP * ((size * 0.5 + 1.2) * sw) + strike * (1.5 * sw) - UP * 3 * fade
		-- tilted: the disc's top leans back over the boar (+18 degrees about the strike's horizontal tangent)
		local F = discFrame(centre, normal, (UP + dir * 0.32 * sw).Unit)
		local tr = if sw <= 0.01 then 1 else fade ^ 1.3
		local camera = Workspace.CurrentCamera
		local toCam = if camera then (camera.CFrame.Position - centre) else -dir
		toCam = if toCam.Magnitude > 1e-3 then toCam.Unit else -dir
		local face = if normal:Dot(toCam) >= 0 then 1 else -1
		if disc then
			disc.Size = Vector3.new(0.8, size, size)
			disc.CFrame = F * CFrame.Angles(0, 0, math.pi / 2)
			disc.Reflectance = 0.2
			disc.Transparency = tr
		end
		if rimBack then
			rimBack.Size = Vector3.new(0.5, size * 1.14, size * 1.14)
			rimBack.CFrame = (F - normal * face * 0.35) * CFrame.Angles(0, 0, math.pi / 2)
			rimBack.Transparency = tr
		end
		if bossRing then
			bossRing.Size = Vector3.new(0.4, size * 0.46, size * 0.46)
			bossRing.CFrame = (F + normal * face * 0.5) * CFrame.Angles(0, 0, math.pi / 2)
			bossRing.Reflectance = 0.2
			bossRing.Transparency = tr
		end
		if boss then
			boss.Size = Vector3.one * size * 0.2
			boss.CFrame = CFrame.new(centre + normal * face * 0.75)
			boss.Color = CORE:Lerp(WHITE, 0.4 * envelope(t, at - 0.02, at + 0.3, 0.04, 0.2))
			boss.Transparency = tr
		end
		place(edge, F, Vector3.new(size * 1.02, 0.7, size * 1.02), tr)
		for i, h in waves do
			local t0 = at + (i - 1) * 0.1
			local rk = window(t, t0, t0 + 0.5)
			if t >= t0 and rk < 1 then
				local rs = D * (1.0 + 0.4 * easeOut(rk, 1.6))
				place(h, discFrame(centre + strike * (1 + 7 * easeOut(rk, 1.4)), strike, UP),
					Vector3.new(rs, 0.9 * (1 - 0.6 * rk), rs), 0.15 + 0.85 * rk)
			else
				place(h, PARK, Vector3.one, 1)
			end
		end
		stamp(st, "gongBarge", (size + 1.2) * sw * (1 - fade))
		if not rung and t >= at then
			rung = true
			cue("BellBarge", st, dest)
			gong(st, centre + toCam * 1.5, 20, 0.7)
			dust(st, dest + UP * 2, 14, 1.0)
		end
		return t < st.tailUntil
	end)
	addLayer(st, darkRing(st, dest, 3, radius, at, at + 0.45))
	addLayer(st, darkRing(st, dest, 2, radius * 0.95, at + 0.12, at + 0.6, FURROW))
end

function Moves.M1(st)
	if st.finisher or st.beat == 4 then
		gongBarge(st)
	elseif st.beat == 3 then
		doubleToss(st)
	elseif st.beat == 2 then
		tossBeat(st, -1, 11)
	else
		tossBeat(st, 1, 11)
	end
end

-- E · Gilt ram (RUSH, L-L). A Neon gilt ram's-head construct (head 14 tall, curled horns cresting at 26) on a brass
-- battering-ram beam forms 12 ahead of the boar through the wind-up, panel by panel, yawed 35 degrees toward the
-- camera (three-quarter: snout, eye and horn curl read, never end-on); at release it charges on the server sweep front
-- to the lane end, its jaw ploughing a furrow (clods peel off both sides, a dark trench line behind, brass sparks at
-- the jaw), the caster dashing 30 behind it. At the lane end it crashes: gong burst, oxblood dust, a dark shock ring,
-- and the construct breaks apart.
local E_YAW = 78 -- Studio s2/s4: 35 and 58 showed the back of the head from the follow camera; 78 is a profile

-- Ram construct parts in the head frame (-Z snout, +Y up), studs at full size.
local RAM = {
	{ shape = "Block", size = Vector3.new(10, 11, 12), at = Vector3.new(0, 9.5, 0), color = "brass", order = 0.0 },
	{ shape = "Block", size = Vector3.new(7, 7, 12), at = Vector3.new(0, 6.5, -11), tilt = -14, color = "brass", order = 0.15 }, -- r1: longer muzzle
	{ shape = "Block", size = Vector3.new(8, 3, 7), at = Vector3.new(0, 1.6, -10), color = "shine", order = 0.25 }, -- the plough jaw
	{ shape = "Block", size = Vector3.new(10.6, 2.2, 12.6), at = Vector3.new(0, 12.5, 0), color = "enamel", order = 0.35 }, -- oxblood band
	{ shape = "Block", size = Vector3.new(10.4, 1.0, 1.3), at = Vector3.new(0, 14.9, -6.2), color = "core", order = 0.45 }, -- white-hot brow edge
	{ shape = "Block", size = Vector3.new(7.4, 0.8, 0.9), at = Vector3.new(0, 10.4, -16.6), tilt = -14, color = "core", order = 0.5 }, -- nose edge
	{ shape = "Ball", size = Vector3.new(2.2, 2.2, 2.2), at = Vector3.new(-5.2, 11, -3.2), color = "dark", order = 0.55 }, -- eyes
	{ shape = "Ball", size = Vector3.new(2.2, 2.2, 2.2), at = Vector3.new(5.2, 11, -3.2), color = "dark", order = 0.55 },
}
-- Horns: per side an outer crescent (chord 18, centre at y 17, cresting at 26) bulging back and an inner one bulging
-- forward below it, so the pair reads as a curl.
-- Rework r1: each horn is a curl of polished brass balls (own Metal parts) on a 1.3-turn spiral in the head's side
-- plane, from the crown (thick) back, down and forward round the cheek (thin), cresting at 24 tall at full size.
local HORN_BALLS = 13 -- spiral points; segments join consecutive points (a continuous tapering tube)
local function hornPoint(i, sideX)
	local u = (i - 1) / (HORN_BALLS - 1)
	local th = rad(80) + u * rad(470) -- from above-front, back over the top, down and round the cheek
	local r = 8.2 * (1 - 0.62 * u)
	return Vector3.new(sideX * (6.4 + 2.2 * u), 15.5 + r * math.sin(th), 2 + r * math.cos(th)), 4.6 * (1 - 0.55 * u)
end

function Moves.E(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local length = fp.length or 95
	local width = fp.width or 26
	local p1 = st.parts[1]
	local at = (type(p1) == "table" and p1.at) or st.contactAt
	local dur = math.max(0.1, sweepOf(st))
	local reduced = st.quality == "Reduced"
	local endAt = at + dur
	local colors = { brass = POLISHED, shine = SHINE, enamel = OXBLOOD_ENAMEL, core = CORE, dark = DARK }
	local parts = {}
	for i, spec in RAM do
		local mat = if spec.color == "enamel" or spec.color == "dark" then Enum.Material.SmoothPlastic elseif spec.color == "brass" then METAL else Enum.Material.Neon
		parts[i] = own(st, spec.shape, colors[spec.color], mat, spec.size,
			if spec.shape == "Ball" then "sphere" elseif spec.color == "core" then "beam" else "tex:GoldLeaf")
		if parts[i] and spec.color == "enamel" then
			parts[i].Reflectance = 0.25
		end
	end
	local haze = own(st, "Block", DARK, Enum.Material.SmoothPlastic, Vector3.one)
	local beamBody = own(st, "Cylinder", BURNISHED, METAL, Vector3.one, "beam")
	local beamBands = { own(st, "Cylinder", OXBLOOD_ENAMEL, Enum.Material.SmoothPlastic, Vector3.one, "disc"),
		own(st, "Cylinder", OXBLOOD_ENAMEL, Enum.Material.SmoothPlastic, Vector3.one, "disc") }
	local horns = {}
	local hornStep = if reduced then 2 else 1
	for side = 1, 2 do
		for j = 1, HORN_BALLS - hornStep, hornStep do
			table.insert(horns, { side = if side == 1 then 1 else -1, i = j, j = j + hornStep,
				p = own(st, "Cylinder", if (j // hornStep) % 2 == 0 then POLISHED else POLISHED_SHADE, METAL, Vector3.one, "beam") })
		end
	end
	-- the oxblood shadow inside each horn's curl (the construct's dark value)
	local curls = { own(st, "Cylinder", OXBLOOD_ENAMEL:Lerp(DARK, 0.5), Enum.Material.SmoothPlastic, Vector3.one, "disc"),
		own(st, "Cylinder", OXBLOOD_ENAMEL:Lerp(DARK, 0.5), Enum.Material.SmoothPlastic, Vector3.one, "disc") }
	local clods = {}
	for i = 1, (if reduced then 4 else 10) do
		clods[i] = { p = own(st, "Block", if i % 3 == 0 then FURROW else EARTH, Enum.Material.SmoothPlastic, Vector3.one, "boulder"),
			side = if i % 2 == 0 then 1 else -1, born = (i - 1) / (if reduced then 4 else 10) }
	end
	local trench = {}
	local segs = if reduced then 4 else 8
	for i = 1, segs do
		trench[i] = own(st, "Block", FURROW, Enum.Material.SmoothPlastic, Vector3.one)
	end
	local light = castLight(st, SHINE, 24)
	local front = crescent(st, "CrescentThick", FURROW, Enum.Material.SmoothPlastic)
	local loopH = nil
	local crashed = false
	local released = false
	plateLayer(st, function(t)
		return math.max(st.momentum or 0, 0.6 * smooth(window(t, st.windupAt, st.releaseAt))) * (1 - window(t, endAt, st.tailUntil))
	end)
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, st.releaseAt))
		local run = smooth(window(t, st.releaseAt, endAt)) * (1 - smooth(window(t, endAt, endAt + 0.3)))
		pose(motion, "head", rot(-22, 0, 0), load)
		pose(motion, "spine", rot(-10, 0, 0), load)
		pose(motion, "hindL", rot(-30, 0, 0), load)
		pose(motion, "hindR", rot(-30, 0, 0), load)
		spread(motion, 50, 5, math.max(load, run))
		local gallop = math.sin((t - st.releaseAt) * 22)
		pose(motion, "foreL", rot(35 * gallop, 0, 0), run)
		pose(motion, "foreR", rot(-35 * gallop, 0, 0), run)
		pose(motion, "hindL", rot(-30 * gallop, 0, 0), run)
		pose(motion, "hindR", rot(30 * gallop, 0, 0), run)
		pose(motion, "tail", rot(-25, 0, 0), run)
	end
	addLayer(st, function(t)
		local form = 0.55 * smooth(window(t, st.windupAt + 0.05, st.releaseAt)) + 0.45 * smooth(window(t, st.releaseAt + 0.05, at))
		local ghost = 0.6 * (1 - smooth(window(t, st.releaseAt + 0.05, at))) -- rework r1: dim early layers (J7)
		local k = window(t, at, endAt)
		local crash = window(t, endAt, endAt + 0.12)
		local fade = window(t, endAt, st.tailUntil)
		if form <= 0.001 then
			return true
		end
		-- Studio s1: never let the dashing caster (and the follow camera) overtake the ram: it stays 16 ahead of the caster.
		local rootE = casterRoot(st)
		local casterAlong = if rootE then (rootE.Position - origin):Dot(dir) else 0
		local along = math.min(length - 10, math.max(30 + (length - 14 - 30) * k, casterAlong + 40)) -- r1: whole head in frame
		local facing = CFrame.Angles(0, rad(E_YAW), 0):VectorToWorldSpace(dir)
		local base = origin + dir * along
		local F = CFrame.lookAlong(base, facing)
		local s = (0.55 + 0.45 * form) * (1 + 0.06 * (st.momentum or 0))
		local camera = Workspace.CurrentCamera
		local camPos = camera and camera.CFrame.Position or (origin - dir * 24)
		local away = (base - camPos)
		away = if away.Magnitude > 1e-3 then away.Unit else dir
		for i, spec in RAM do
			local p = parts[i]
			if p then
				local show = smooth(window(form, spec.order * 0.7, spec.order * 0.7 + 0.25))
				local scatter = crash * (1 + hash(i * 3.1))
				local cf = F * CFrame.new(spec.at * s) * rot(spec.tilt or 0, 0, 0)
				cf = cf + (cf.Position - (F * CFrame.new(0, 8 * s, 0)).Position) * scatter * 0.8 + UP * 6 * fade * hash(i)
				p.Size = spec.size * s * (0.6 + 0.4 * show)
				p.CFrame = cf * rot(70 * scatter * hash(i * 1.7), 50 * scatter, 0)
				p.Transparency = if show <= 0.01 then 1 else math.max(1 - show, fade ^ 1.2, ghost)
			end
		end
		if haze then
			haze.Size = Vector3.new(13, 14, 15) * s
			haze.CFrame = F * CFrame.new(0, 9.5 * s, 0) + away * 1.2
			haze.Transparency = 1 -- Studio s3: the dark box enclosed the ram from the follow camera (horn hazes keep the dark)
		end
		for _, h in horns do
			if h.p then
				local show = smooth(window(form, 0.3 + 0.03 * h.i, 0.5 + 0.03 * h.i))
				local a3, d = hornPoint(h.i, h.side)
				local b3 = hornPoint(h.j, h.side)
				local a = F:PointToWorldSpace(a3 * s)
				local b = F:PointToWorldSpace(b3 * s)
				local mid = (a + b) * 0.5
				mid += (mid - base) * crash * 0.6
				local seg = b - a
				local w = d * s * (0.5 + 0.5 * show)
				h.p.Size = Vector3.new(seg.Magnitude + w * 0.6, w, w) -- ridged: the overlap shows each ring of the horn
				h.p.CFrame = CFrame.lookAt(mid, mid + seg) * CFrame.Angles(0, rad(90), 0)
				h.p.Reflectance = 0.2
				h.p.Transparency = if show <= 0.01 then 1 else math.max(1 - show, fade ^ 1.3, ghost)
			end
		end
		for ci, c in curls do
			if c then
				local sx = if ci == 1 then 1 else -1
				local show = smooth(window(form, 0.5, 0.75))
				c.Size = Vector3.new(0.6, 9 * s * show, 9 * s * show)
				c.CFrame = (F * CFrame.new(Vector3.new(sx * 5.6, 15.5, 2) * s)) + F:VectorToWorldSpace(Vector3.new(sx, 0, 0)) * crash * 6
				c.Transparency = if show <= 0.01 then 1 else math.max(1 - show, fade ^ 1.3, ghost)
			end
		end
		stamp(st, "ram", 26 * s * form * (1 - fade))
		-- The battering-ram beam back to the caster (until the ram leaves it behind).
		local root = casterRoot(st)
		local casterPos = (root and root.Position) or origin + UP * 2
		local backPt = F:PointToWorldSpace(Vector3.new(0, 8 * s, 6 * s))
		local tail = Vector3.new(casterPos.X, backPt.Y, casterPos.Z) + dir * 2
		local span = (backPt - tail)
		local beamOn = form * (1 - window(t, at, at + 0.25))
		if beamBody then
			if span.Magnitude > 1 and beamOn > 0.02 then
				local mid = (backPt + tail) * 0.5
				beamBody.Size = Vector3.new(span.Magnitude, 3.4 * beamOn, 3.4 * beamOn)
				beamBody.CFrame = CFrame.lookAt(mid, backPt) * CFrame.Angles(0, rad(90), 0)
				beamBody.Transparency = math.max(0.1, ghost)
				for j, band in beamBands do
					if band then
						band.Size = Vector3.new(1.2, 3.9 * beamOn, 3.9 * beamOn)
						band.CFrame = CFrame.lookAt(tail + span * (j / 3), backPt) * CFrame.Angles(0, rad(90), 0)
						band.Transparency = math.max(0.05, ghost)
					end
				end
			else
				beamBody.Transparency = 1
				for _, band in beamBands do
					if band then
						band.Transparency = 1
					end
				end
			end
		end
		moveLight(light, base + UP * 12, 1.4 * form * (1 - fade) * (1 - ghost))
		if not released and t >= st.releaseAt then
			released = true
			cue("GiltRamCharge", st, base)
			loopH = sburst(st, "BrassSparks", { at = function()
				return cameraFacing((st.eJaw or base) + UP * 1.5)
			end, size = 14, loopFor = math.max(0.3, endAt - t), color = TINT })
			dust(st, origin + dir * 8 + UP * 2, 18, 1.2)
		end
		local jaw = F:PointToWorldSpace(Vector3.new(0, 1, -12 * s))
		st.eJaw = jaw
		-- Ploughed clods: earth slabs peel up off both sides of the jaw while it runs (debris colour).
		for i, c in clods do
			if c.p then
				local life = window(k, c.born * 0.8, c.born * 0.8 + 0.25)
				if t >= at and life > 0 and life < 1 then
					local born = origin + dir * (12 + (length - 26) * c.born * 0.8)
					local out = right * c.side * (3 + 7 * life) + UP * (5 * math.sin(life * math.pi)) - dir * 1.5 * life
					c.p.Size = Vector3.new(2.2, 0.9, 1.6) * (1 + hash(i))
					c.p.CFrame = CFrame.new(born + out + UP * 0.5) * rot(70 * life * c.side, 40 * i, 30 * life)
					c.p.Transparency = window(life, 0.7, 1)
				else
					c.p.Transparency = 1
				end
			end
		end
		-- The furrow: dark trench segments behind the sweep front.
		local frontAlong = math.max(length * k, math.min(length, along - 6)) -- Studio s4: never behind the dashing caster
		local burnOut = window(t, st.tailUntil - 0.5, st.tailUntil)
		for i, seg in trench do
			if seg then
				local s0 = (i - 1) / segs * length
				local segLen = math.clamp(frontAlong - s0, 0, length / segs)
				if t >= at and segLen > 0.2 then
					seg.Size = Vector3.new(4.2 * (1 - 0.4 * burnOut), 0.25, segLen)
					seg.CFrame = CFrame.lookAlong(origin + dir * (s0 + segLen * 0.5) + UP * 0.12, dir)
					seg.Transparency = 0.1 + 0.9 * burnOut
				else
					seg.Transparency = 1
				end
			end
		end
		if front then
			if t >= at and t <= endAt + 0.12 then
				crescentAt(front, "CrescentThick", origin + dir * (frontAlong - 3) + UP * 0.3, right, dir, width * 1.02, 0.25,
					0.35 + 0.65 * window(t, endAt, endAt + 0.12))
				stamp(st, "furrowFront", width * (1 - crash))
			else
				hide(front)
			end
		end
		if not crashed and t >= endAt then
			crashed = true
			local tip = origin + dir * (length - 6)
			cue("GiltRamCrash", st, tip)
			stopFlip(loopH)
			gong(st, tip + UP * 9, 30, 0.8)
			dust(st, tip + UP * 5, 30, 1.4)
			sparks(st, tip + UP * 6, 24, 0.8)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(tip + UP * 0.3), size = 30, lifetime = 0.6, color = TINT_FLOOR })
		end
		return t < st.tailUntil
	end)
	addLayer(st, darkRing(st, origin + dir * (length - 6), 4, width * 0.6, endAt, endAt + 0.9))
end

-- F · Shoulder check (LEAP, D-S at the hop's end). A short hop and a sideways slam into the right shoulder; a brass
-- gong 18 across stands upright at the impact for a moment (normal = the slam side turned 40 degrees toward the
-- camera: an ellipse, never a camera-facing bullseye), its white-hot boss lit, its rim thick; it shudders and throws
-- two ripple rings in its own plane while a dark ring runs out to the disc edge.
function Moves.F(st)
	local fp = st.footprint or {}
	local origin, dir, right = frameOf(st)
	local dest = typeof(fp.origin) == "Vector3" and fp.origin or origin
	local radius = fp.radius or 16
	local reduced = st.quality == "Reduced"
	local r0 = st.releaseAt
	local at = st.contactAt
	local D = 18 * (1 + 0.06 * (st.momentum or 0))
	local disc = own(st, "Cylinder", BRASS, METAL, Vector3.one, "disc") -- Studio s6: a plain metal gong face (DiscRipple read as a bullseye)
	local rim = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = SHINE, outline = false, size = Vector3.one, cframe = PARK })
	local haze = mesh(st, "DiscRipple", { material = Enum.Material.Glass, color = DARK, outline = false, transparency = 0.4, size = Vector3.one, cframe = PARK })
	local ripples = {}
	for i = 1, (if reduced then 1 else 2) do
		ripples[i] = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = NEON_BRASS, outline = false, size = Vector3.one, cframe = PARK })
	end
	local boss = own(st, "Ball", CORE, Enum.Material.Neon, Vector3.one, "sphere")
	local post = own(st, "Block", BURNISHED, Enum.Material.SmoothPlastic, Vector3.one, "beam")
	local light = castLight(st, SHINE, 16)
	local hit = false
	plateLayer(st, function(t)
		return math.max(st.momentum or 0, envelope(t, r0 - 0.1, r0 + 0.4, 0.08, 0.3))
	end)
	st.perform = function(t, motion)
		local crouch = smooth(window(t, st.windupAt, r0 - 0.3)) * (1 - smooth(window(t, r0 - 0.3, r0 - 0.2)))
		local air = math.sin(math.pi * clamp01((t - (r0 - 0.3)) / 0.3))
		local slam = smooth(window(t, r0 - 0.08, r0 + 0.06)) * (1 - smooth(window(t, r0 + 0.25, st.tailUntil)))
		lift(motion, -0.6, crouch)
		pose(motion, "spine", rot(-8, 0, 0), crouch)
		lift(motion, 2.4, if t > r0 - 0.3 and t < r0 then air else 0)
		pose(motion, "foreL", rot(30, 0, 0), air)
		pose(motion, "foreR", rot(30, 0, 0), air)
		pose(motion, "spine", rot(0, -14, -22), slam)
		shove(motion, 0, 0.9, slam)
		pose(motion, "head", rot(-8, -24, 0), slam)
		pose(motion, "foreR", rot(-28, 0, 0), slam)
		spread(motion, 40, 0, slam)
	end
	addLayer(st, function(t)
		if t < r0 - 0.04 then
			stamp(st, "hop", window(t, st.windupAt, r0))
			return true
		end
		local pop = easeOut(window(t, r0 - 0.04, r0 + 0.06), 2.2)
		local fade = window(t, at + 0.45, st.tailUntil)
		local shudder = math.sin((t - at) * 2 * math.pi * 14) * math.exp(-math.max(0, t - at) * 4) * (if t >= at then 1 else 0)
		local tilt = rad(28) -- Studio s4: 40 showed too much face (a bullseye of ripples)
		local normal = (right * math.cos(tilt) - dir * math.sin(tilt)).Unit
		local size = D * (0.35 + 0.65 * pop) * (1 + 0.04 * shudder) * (1 - 0.2 * fade)
		local centre = dest + dir * 12 + right * 4 + UP * (size * 0.5 + 1.2 - 4 * fade)
		local F = discFrame(centre, normal, UP) * CFrame.fromAxisAngle(Vector3.xAxis, rad(3 * shudder))
		local tr = fade ^ 1.3
		if disc then
			disc.Size = Vector3.new(0.9, size, size)
			disc.CFrame = F * CFrame.Angles(0, 0, math.pi / 2)
			disc.Reflectance = 0.15
			disc.Transparency = tr
		end
		place(rim, F, Vector3.new(size * 1.04, 1.7, size * 1.04), tr)
		local camera = Workspace.CurrentCamera
		local toCam = if camera then flat(camera.CFrame.Position - centre) else -dir
		toCam = if toCam.Magnitude > 1e-3 then toCam.Unit else -dir
		place(haze, F - toCam * 0.9, Vector3.new(size * 1.1, 0.5, size * 1.1), if tr >= 0.999 then 1 else 0.4 + 0.6 * fade)
		for i, h in ripples do
			local rk = window(t, at + (i - 1) * 0.12, at + (i - 1) * 0.12 + 0.45)
			if rk > 0 and rk < 1 then
				local rs = size * (1.05 + 0.85 * easeOut(rk, 2))
				place(h, F, Vector3.new(rs, 0.5 * (1 - rk), rs), 0.35 + 0.65 * rk)
			else
				place(h, F, Vector3.one, 1)
			end
		end
		if boss then
			boss.Size = Vector3.one * 3.6 * (size / D)
			boss.CFrame = CFrame.new(centre + normal * 0.5 * (if normal:Dot(toCam) >= 0 then 1 else -1))
			boss.Color = CORE:Lerp(WHITE, 0.5 + 0.5 * window(t, at, at + 0.1) * (1 - window(t, at + 0.2, at + 0.5)))
			boss.Transparency = tr
		end
		if post then
			post.Size = Vector3.new(1.4, math.max(0.1, centre.Y - dest.Y - size * 0.45), 1.4)
			post.CFrame = CFrame.new(dest + dir * 12 + right * 4 + UP * (post.Size.Y * 0.5))
			post.Transparency = tr
		end
		stamp(st, "gong", size * (1 - fade))
		moveLight(light, centre + toCam * 4 + UP * 6, 0.5 * pop * (1 - fade)) -- Studio s3: no lit floor wash
		if not hit and t >= at then
			hit = true
			cue("GongCheck", st, centre)
			gong(st, centre + toCam * 1.5, 30, 0.8)
			dust(st, dest + UP * 2, 18, 1.1)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(dest + UP * 0.3), size = radius * 1.2, lifetime = 0.55, color = TINT_FLOOR })
		end
		return t < st.tailUntil
	end)
	addLayer(st, darkRing(st, dest, 3, radius, at, at + 0.4))
end

-- R · Load transfer (CHARGE, F-M). It digs in and paws three times (the three charge tiers): each paw kicks oxblood
-- dust and a dark floor ring, and adds one brass pressure band tightening around its shoulders while the plate goes
-- white. At release a cone of brass shards leaves the white-hot plate and flies AWAY along the cast direction, low
-- (2-10 off the floor, one crest wave 16+ at the cone's near end), narrowing and thinning toward its far point; every
-- shard's long axis lies along its flight (rework r2). A dark crescent front runs to the fan edge (law 10).
function Moves.R(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local radius = fp.radius or 32
	local half = rad((fp.angle or 140) / 2)
	local reduced = st.quality == "Reduced"
	local w0, r0 = st.windupAt, st.releaseAt
	local paws = { w0 + (r0 - w0) * 0.2, w0 + (r0 - w0) * 0.45, w0 + (r0 - w0) * 0.7 }
	local bands = {}
	for i = 1, 3 do
		bands[i] = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = BRASS, outline = false, size = Vector3.one, cframe = PARK })
	end
	local n = if reduced then 9 else 18
	local shards = {}
	for i = 1, n do
		-- Rework r2 (lead return 3 Dec: still a sunburst splayed up and out round the caster): a travelling cone pointed
		-- AWAY along dir. s = place along the cone (0 near end, 1 far point); lateral and height narrow with s.
		local s = ((i * 0.618) % 1)
		-- the crest wave: one pair of tall blades at the cone's near end (16+), sloping gently down toward the far point;
		-- x06 (a crest leaping up) read as standing columns, x03 (a crest column) as a spire
		local crest = i <= 2 -- a pair at both qualities (full5: Reduced's single blade read lopsided)
		if crest then
			s = 0.05
		end
		local side = if i % 2 == 0 then 1 else -1
		local sh0 = {
			hot = mesh(st, "Shard", { material = Enum.Material.Neon, color = if i % 4 == 0 then NEON_BRASS else DEEP_BRASS, outline = false, size = Vector3.one, cframe = PARK }),
			core = if not reduced or i % 2 == 0 then mesh(st, "Shard", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.one, cframe = PARK }) else nil,
			s = s,
			-- its near-end slot (lateral, height): it flies on a straight line from there to the cone's far point, so every
			-- shard's long axis slants inward and down toward the point (never end-on to the follow camera)
			-- x04: a wide near end splayed round the pet; flight lines converge only partly, so they streak away
			lat = if crest then side * 3 else side * (2.5 + 4.5 * hash(i * 5.7)),
			h = if crest then 14 else 2.2 + 4 * hash(i * 1.3),
			crest = crest,
			tipLat = 0,
			tipH = 0,
			len = (if crest then 15 else 10) + 3 * hash(i * 3.9),
			delay = 0.035 * ((i - 1) % 3) + 0.02 * hash(i * 7.1), -- three waves
		}
		sh0.tipLat = sh0.lat * (if crest then 0.3 else 0.65) -- low shards nearly parallel: streaks receding, not a burst
		sh0.tipH = if crest then 4.5 else math.max(1.6, sh0.h * 0.6) -- x08: a gentler crest slope ran along the camera ray (end-on diamonds)
		shards[i] = sh0
	end
	local front = crescent(st, "CrescentThin", FURROW, Enum.Material.SmoothPlastic)
	local hotPlate = own(st, "Block", CORE, Enum.Material.Neon, Vector3.one) -- the white-hot plate: the cone's source
	local light = castLight(st, SHINE, 22)
	local pawed = {}
	local released = false
	plateLayer(st, function(t)
		local tiers = 0
		for _, p in paws do
			if t >= p then
				tiers += 1
			end
		end
		local g = math.max(st.momentum or 0, tiers / 3)
		return g * (1 - window(t, r0 + 0.2, st.tailUntil))
	end)
	st.perform = function(t, motion)
		local dig = smooth(window(t, w0, w0 + 0.15)) * (1 - smooth(window(t, r0 - 0.05, r0 + 0.05)))
		local heave = smooth(window(t, r0 - 0.05, r0 + 0.08)) * (1 - smooth(window(t, r0 + 0.3, st.tailUntil)))
		pose(motion, "spine", rot(-12, 0, 0), dig)
		pose(motion, "head", rot(-24, 10 * math.sin((t - w0) * 7), 0), dig)
		pose(motion, "hindL", rot(-22, 0, 8), dig)
		pose(motion, "hindR", rot(-22, 0, -8), dig)
		spread(motion, 45, 10, dig)
		local paw = 0
		for _, p in paws do
			paw = math.max(paw, envelope(t, p - 0.12, p + 0.08, 0.1, 0.06))
		end
		pose(motion, "foreR", rot(42 * paw - 18 * (1 - paw), 0, 0), dig)
		pose(motion, "spine", rot(16, 0, 0), heave)
		pose(motion, "head", rot(26, 0, 0), heave)
		pose(motion, "jaw", rot(-14, 0, 0), heave)
		lift(motion, 0.8, heave)
	end
	addLayer(st, function(t)
		local root = casterRoot(st)
		local body = (root and root.Position) or (origin + UP * 2)
		local floor = Vector3.new(body.X, origin.Y, body.Z)
		for i, p in paws do
			if not pawed[i] and t >= p then
				pawed[i] = true
				local foot = floor + dir * 2 + right * 0.8
				cue("Paw" .. i, st, foot)
				dust(st, foot + UP * 1.5, 9 + 2 * i, 0.9)
				addLayer(st, darkRing(st, origin + dir * 6, 1, 2 + 0.6 * i, t, t + 0.45)) -- s10: inside the fan (law 10)
				burst(st, "Impact", "DustSkirt", { at = CFrame.new(foot + UP * 0.3), size = 8 + 2 * i, lifetime = 0.5, color = TINT })
			end
		end
		local burstK = window(t, r0, r0 + 0.15)
		for i, h in bands do
			local on = smooth(window(t, paws[i], paws[i] + 0.12))
			if on > 0.01 and burstK < 1 then
				local squeeze = 1 + 0.12 * math.sin((t - paws[i]) * 20) * math.exp(-(t - paws[i]) * 5)
				local d = (7.6 - 1.0 * i) * squeeze * (1 + 1.6 * burstK)
				place(h, CFrame.new(floor + UP * (0.9 + 1.15 * i + 3 * burstK)), Vector3.new(d, 0.9, d), math.max(1 - on, burstK))
				h:SetColor(BRASS:Lerp(CORE, (i / 3) * on))
			else
				place(h, PARK, Vector3.one, 1)
			end
		end
		stamp(st, "pressureBands", if t < r0 then 4 * #pawed else 0)
		if t < r0 then
			moveLight(light, body + UP * 3, 0.4 * #pawed)
			return true
		end
		if not released then
			released = true
			local src = sourcePoint(st) or body + UP * 2
			cue("ShardCone", st, src)
			sparks(st, src + dir * 2, 22, 0.7)
			dust(st, origin + dir * radius * 0.55 + UP * 3, 30, 1.4)
		end
		local src = st.rSrc or sourcePoint(st) or body + UP * 2
		st.rSrc = src
		local fade = window(t, r0 + 0.5, st.tailUntil)
		local camera = Workspace.CurrentCamera
		-- rework r2: the cone's near end runs 3 -> 10 out in 0.1 s, then holds mid-flight 10 -> 13 (cone 10-25 out)
		local CONE = 12
		local function slot(sh, tt)
			local k = tt - r0 - sh.delay
			if k < 0 then
				return nil
			end
			local base = 3 + 9 * easeOut(clamp01(k / 0.12), 2) + 3 * clamp01((k - 0.12) / 0.55)
			-- progress from the near-end slot toward the far point: starts at s, creeps on through the hold
			local pr = math.min(1, sh.s + 0.4 * clamp01((k - 0.08) / 0.6))
			local along = base + pr * CONE
			local lat = sh.lat + (sh.tipLat - sh.lat) * pr
			local y = sh.h + (sh.tipH - sh.h) * pr
			local rise = smooth(clamp01(k / 0.1)) -- out of the plate in 0.1 s, already ahead of the caster
			lat = math.clamp(lat * rise, -0.75 * along, 0.75 * along)
			y = 3 + (y - 3) * rise
			return origin + dir * along + right * lat + UP * y, along
		end
		for i, sh in shards do
			local pos, along = slot(sh, t)
			if not pos then
				place(sh.hot, PARK, Vector3.one, 1)
				if sh.core then
					place(sh.core, PARK, Vector3.one, 1)
				end
			else
				-- the long axis points where the shard is flying: at the cone's far point (x09: the crest's quick lob out of the
				-- plate stood a blade upright at the held frame when the axis followed the instantaneous velocity)
				local kk = t - r0 - sh.delay
				local tipAt = origin + dir * (3 + 9 + 3 * clamp01((kk - 0.12) / 0.55) + CONE) + right * sh.tipLat + UP * sh.tipH
				local aim = tipAt - pos
				local axis = if aim.Magnitude > 1 then aim.Unit else dir
				local look = if camera then flat(camera.CFrame.Position - pos) else -dir
				look = if look.Magnitude > 1e-3 then look.Unit else -dir
				local grow = math.min(1, (t - r0 - sh.delay) / 0.08)
				local L = sh.len * (1 + 0.08 * (st.momentum or 0)) * (1 - 0.45 * sh.s) * (0.4 + 0.6 * grow)
				local thin = 1.35 * (1 - 0.6 * sh.s) -- thinning toward the far point; slim, so no end-on blob
				local cf = alongFrame(pos, axis, look)
				local tr = math.max(0.08 + 0.5 * sh.s ^ 1.5, fade ^ 1.2)
				place(sh.hot, cf, Vector3.new(0.138 * L * thin, L, 0.162 * L * thin), tr)
				if sh.core then
					-- the white-hot streak trailing behind the shard along its flight, never behind the source
					local trail = math.min(L * 0.7, math.max(0, along - 8)) -- x07: long trails radiated back toward the camera
					place(sh.core, cf * CFrame.new(0, -trail * 0.5, 0), Vector3.new(0.138 * L * thin * 0.35, math.max(0.1, trail), 0.162 * L * thin * 0.35),
						if trail < 1 then 1 else math.min(1, tr + 0.3 + 0.3 * sh.s))
				end
				if not sh.landed and t >= r0 + 0.45 and sh.s > 0.7 then
					sh.landed = true
					if not reduced or i % 2 == 0 then
						sparks(st, pos, 7, 0.4)
					end
				end
			end
		end
		if hotPlate then
			local hk = envelope(t, r0 - 0.04, r0 + 0.35, 0.04, 0.3)
			hotPlate.Size = Vector3.new(3.6, 0.5, 3.0) * (0.6 + 0.4 * hk)
			hotPlate.CFrame = CFrame.lookAlong(src, dir) * CFrame.Angles(rad(-35), 0, 0)
			hotPlate.Transparency = if hk <= 0.01 then 1 else 1 - hk
		end
		stamp(st, "shardCone", 16 * (1 - fade) * window(t, r0, r0 + 0.3))
		if front then
			local fk = window(t, r0, r0 + 0.2)
			local r = math.max(3, radius * easeOut(fk, 2))
			local fc = fanFrontChord(r, half)
			crescentAt(front, "CrescentThin", origin + dir * (r - 0.216 * fc - 0.8) + UP * 0.35, right, dir, fc, 1,
				0.15 + 0.85 * window(t, r0 + 0.2, r0 + 0.45))
		end
		moveLight(light, origin + dir * radius * 0.5 + UP * 10, 1.4 * (1 - fade))
		return t < st.tailUntil
	end)
	addLayer(st, darkRing(st, origin + dir * radius * 0.5, 3, radius * 0.3, r0, r0 + 0.8)) -- Studio s1: no wide ring behind the caster
end

-- ── Q set piece: cathedral dusk, one per client ─────────────────────────────────────────────────
-- The grade and the Atmosphere go through the shared SkySetPiece arbiter (b4sky), which captures the base once for
-- every overlapping sky cast and restores it when the last one ends.
local SkySetPiece = optional(controllers, "SkySetPiece")
local ashSky = nil

local function acquireSky(st, center)
	if ashSky and not ashSky.done then
		if st.tailUntil > ashSky.untilAt then
			ashSky.untilAt = st.tailUntil
		end
		return ashSky
	end
	local sk = { center = center, startAt = st.windupAt + 0.3, fullAt = st.windupAt + 0.9, untilAt = st.tailUntil,
		reduced = st.quality == "Reduced" }
	local piece = SkySetPiece and SkySetPiece.Push("L06")
	if not piece then
		return nil
	end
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
	local near = 1 - clamp01((d - 150) / 60)
	local amount = math.min(on, 1 - off) * near
	sk.amount = amount
	-- Cathedral dusk: the world dims a step toward a warm smoke grey; the brass colossus keeps its brass and the
	-- oxblood enamel stays deep (the Q's dark value layer, with the oxblood-black dust).
	local a = sk.atmo
	sk.piece:Set({
		ColorCorrection = { Saturation = -0.08 * amount, -- r1: -0.22 turned the brass head wood-brown
			Brightness = (if sk.reduced then -0.04 else -0.08) * amount,
			Contrast = 0.1 * amount, TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(236, 234, 242), amount) }, -- r1: a cool smoke dusk (the warm tint browned the stone)
		Atmosphere = a and {
			Color = a.Color:Lerp(Color3.fromRGB(136, 134, 142), amount),
			Decay = a.Decay:Lerp(Color3.fromRGB(72, 40, 38), amount),
			Haze = a.Haze + (2.0 - a.Haze) * amount,
			Glare = a.Glare + (0 - a.Glare) * amount,
			Density = a.Density + (math.max(a.Density, 0.3) - a.Density) * amount,
		} or nil,
	})
end

-- Q · Last buttress (RUSH, MULTI: L-XL sweep 1.0 s + L-XL turned 180 degrees swept far -> near). Lead ruling 2 Dec
-- 17:58 (built differently, S40 precedent): a 16-stud lunge; the colossus head builds around the caster boar-sized and
-- grows brick by brick to 45 tall as it charges on at the server sweep front, yawed toward the camera (three-quarter),
-- tethered to the caster by a brass light beam; at the lane end it breaks through the cathedral buttress, whose blocks
-- fall back along the lane far -> near (part 2), culled in the camera cone and 14 studs around the caster.
local Q_YAW = 66 -- degrees the head turns off the lane (Studio s1: 38 showed the back of the skull; 66 shows the left
-- cheek, snout, tusks and ear in profile, still running down the lane three-quarter)
local Q_H = 45 -- studs: the head's height at full size
local Q_BUILT = 0.32 -- Studio s1: 0.55 finished the head after the held frame -- run fraction at which the head reaches full size
local Q_WALL = 124 -- studs along the lane: the buttress
-- The colossus head in its own frame (-Z snout, +Y up, origin on the floor under the head), studs at full size (H 45).
-- `order` is the build fraction at which a piece is placed (bottom first), `tone` its colour role.
local HEAD = {
	{ shape = "Block", size = Vector3.new(16, 8, 24), at = Vector3.new(0, 4.5, -8), tone = "burnished", order = 0.0 }, -- jaw
	{ shape = "Block", size = Vector3.new(22, 22, 22), at = Vector3.new(0, 19, 6), tone = "brass", order = 0.12 }, -- skull
	{ shape = "Cylinder", size = Vector3.new(22, 14, 14), at = Vector3.new(0, 13, -18), axisZ = true, tone = "brass", order = 0.22 }, -- snout
	{ shape = "Cylinder", size = Vector3.new(2.6, 14.8, 14.8), at = Vector3.new(0, 13, -12), axisZ = true, tone = "enamel", order = 0.3 }, -- band
	{ shape = "Cylinder", size = Vector3.new(2.6, 14.8, 14.8), at = Vector3.new(0, 13, -23), axisZ = true, tone = "enamel", order = 0.34 }, -- band
	{ shape = "Cylinder", size = Vector3.new(2, 12.6, 12.6), at = Vector3.new(0, 13, -29.6), axisZ = true, tone = "enamel", order = 0.38 }, -- nose disc
	{ shape = "Block", size = Vector3.new(22.8, 2.6, 22.8), at = Vector3.new(0, 25.5, 6), tone = "enamel", order = 0.45 }, -- brow band
	{ shape = "Block", size = Vector3.new(24, 6, 10), at = Vector3.new(0, 30, -3), tone = "shine", order = 0.55 }, -- brow
	{ shape = "Block", size = Vector3.new(24.4, 1.1, 1.4), at = Vector3.new(0, 33, -8.2), tone = "core", order = 0.6 }, -- white-hot brow edge
	{ shape = "Ball", size = Vector3.new(4, 4, 4), at = Vector3.new(-11.2, 22, -4), tone = "dark", order = 0.5 }, -- eyes
	{ shape = "Ball", size = Vector3.new(4, 4, 4), at = Vector3.new(11.2, 22, -4), tone = "dark", order = 0.5 },
	{ shape = "Ball", size = Vector3.new(1.4, 1.4, 1.4), at = Vector3.new(-12.9, 22.7, -5.2), tone = "core", order = 0.52 }, -- glints
	{ shape = "Ball", size = Vector3.new(1.4, 1.4, 1.4), at = Vector3.new(12.9, 22.7, -5.2), tone = "core", order = 0.52 },
	{ shape = "Block", size = Vector3.new(8, 6, 22), at = Vector3.new(0, 33, 8), tone = "burnished", order = 0.7 }, -- crown ridge
	{ shape = "Block", size = Vector3.new(5, 16, 8), at = Vector3.new(-11.5, 37, 12), roll = 25, tone = "brass", order = 0.85 }, -- ears
	{ shape = "Block", size = Vector3.new(5, 16, 8), at = Vector3.new(11.5, 37, 12), roll = -25, tone = "brass", order = 0.85 },
	-- Rework r1 (lead return 2 Dec: the head read wood-brown): lit brass edges on the camera side (Full only).
	{ shape = "Block", size = Vector3.new(0.9, 0.9, 22.4), at = Vector3.new(-11.2, 30.1, 6), tone = "shine", order = 0.6, full = true }, -- skull top-left edge
	{ shape = "Block", size = Vector3.new(0.9, 22, 0.9), at = Vector3.new(-11.2, 19, -5.2), tone = "shine", order = 0.4, full = true }, -- skull front-left edge
	{ shape = "Block", size = Vector3.new(0.9, 0.9, 20), at = Vector3.new(-5.2, 19.6, -18), tone = "shine", order = 0.45, full = true }, -- snout top edge
}
-- Tusks (SpikeSingle, white-hot ivory brass: the brightest 5% on the hero) and the bristles along the crown (to 45).
local TUSKS = { { base = Vector3.new(-8.5, 8, -25), dir = Vector3.new(-0.35, 1, -0.4), len = 18 },
	{ base = Vector3.new(8.5, 8, -25), dir = Vector3.new(0.35, 1, -0.4), len = 18 } }
local BRISTLES = { -4, 1, 6, 11, 16 } -- z along the ridge (studs), each 10 long from y 36

-- Brick slots on the head's camera-visible faces (left cheek, crown, snout top), bottom first.
local function brickSlots(count)
	local slots = {}
	for i = 1, count do
		local u = (i - 0.5) / count
		local face = i % 3
		local p, n
		if face == 0 then -- left cheek of the skull (x = -11)
			p = Vector3.new(-11.3, 9 + 20 * u, -3 + 18 * hash(i * 1.7))
			n = Vector3.new(-1, 0, 0)
		elseif face == 1 then -- snout and jaw side
			p = Vector3.new(-7.4 - 0.5 * hash(i), 4 + 14 * u, -26 + 20 * hash(i * 2.9))
			n = Vector3.new(-1, 0, 0)
		else -- crown and snout top
			p = Vector3.new(-9 + 18 * hash(i * 4.1), 20.4 + 10 * u, -24 + 36 * u)
			n = Vector3.new(0, 1, 0)
		end
		slots[i] = { p = p, n = n, order = u * 0.9 + 0.05 * hash(i * 6.3), tone = if i % 2 == 0 then POLISHED_SHADE else POLISHED }
	end
	table.sort(slots, function(a, b)
		return a.order < b.order
	end)
	return slots
end

function Moves.Q(st)
	local origin, dir, right = frameOf(st)
	local reduced = st.quality == "Reduced"
	local w0, r0 = st.windupAt, st.releaseAt
	local partsFp = (st.footprint or {}).parts or {}
	local laneFp = partsFp[1] or {}
	local length = laneFp.length or 130
	local width = laneFp.width or 34
	if typeof(laneFp.origin) == "Vector3" then
		origin = laneFp.origin
	end
	local runAt = partAt(st, 1)
	local runDur = partSweep(st, 1, 1.0)
	local hitAt = runAt + runDur -- the head meets the buttress
	local buildFrom = r0 + 0.05
	local buildTo = math.max(buildFrom + 0.3, runAt + runDur * Q_BUILT * 0.3)
	local fallAt = partAt(st, 2)
	local fallDur = partSweep(st, 2, 0.6)
	local casterStart = typeof(st.origin) == "Vector3" and st.origin or origin
	local wallPos = origin + dir * Q_WALL
	local tones = { brass = POLISHED, burnished = POLISHED_SHADE, shine = SHINE, enamel = OXBLOOD_ENAMEL, core = CORE, dark = DARK }
	acquireSky(st, origin + dir * 60)
	-- Acquisition order: the head's identity pieces first (the Director shares the Reduced mesh budget).
	local head = {}
	for i, spec in HEAD do
		local mat = if spec.tone == "core" or spec.tone == "shine" then Enum.Material.Neon elseif spec.tone == "brass" or spec.tone == "burnished" then METAL else Enum.Material.SmoothPlastic
		-- Soft-hero retrofit (G08): the head stays a brick build (mesh-requests: brick by design) under the StudTile
		-- texture; its Neon edges are beams, other Neon pieces panes, balls spheres.
		local sz = spec.size
		local long = math.max(sz.X, sz.Y, sz.Z)
		local mid = sz.X + sz.Y + sz.Z - long - math.min(sz.X, sz.Y, sz.Z)
		local kit = if spec.shape == "Ball" then "sphere" elseif mat == Enum.Material.Neon then (if mid <= 0.3 * long then "beam" else "pane") else "tex:StudTile"
		local p = if spec.full and reduced then nil else own(st, spec.shape, tones[spec.tone], mat, spec.size, kit)
		if p then
			p.Reflectance = if spec.tone == "enamel" then 0 elseif spec.tone == "brass" or spec.tone == "burnished" then 0.22 else 0
		end
		head[i] = p
	end
	local tusks = {}
	for i = 1, 2 do
		tusks[i] = mesh(st, "SpikeSingle", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.one, cframe = PARK })
	end
	local noseRim = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.one, cframe = PARK })
	local tether = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = BRASS, outline = false, size = Vector3.one, cframe = PARK })
	local tetherCore = if not reduced then mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.one, cframe = PARK }) else nil
	local bristles = {}
	for i = 1, (if reduced then 2 else #BRISTLES) do
		bristles[i] = own(st, "Block", POLISHED_SHADE, METAL, Vector3.one, "spike")
	end
	local slots = brickSlots(if reduced then 12 else 40)
	local bricks = {}
	for i, slot in slots do
		bricks[i] = mesh(st, "Brick2x4", { material = METAL, color = slot.tone, size = Vector3.one, cframe = PARK })
	end
	-- The runway of light: an oxblood-dark carpet and two rows of brass lamps lighting in sequence down the lane.
	local nLamps = if reduced then 4 else 12
	local lamps = {}
	for side = 1, 2 do
		for i = 1, nLamps do
			local u = (i - 0.5) / nLamps
			table.insert(lamps, { p = own(st, "Ball", SHINE, Enum.Material.Neon, Vector3.one, "sphere"), u = u,
				pos = origin + dir * (8 + (Q_WALL - 12) * u) + right * (if side == 1 then 1 else -1) * (width * 0.5 - 1.5) })
		end
	end
	local nCarpet = if reduced then 2 else 6
	local carpet = {}
	for i = 1, nCarpet do
		carpet[i] = own(st, "Block", OXBLOOD_ENAMEL, Enum.Material.SmoothPlastic, Vector3.one)
	end
	local edges = { own(st, "Block", BURNISHED, Enum.Material.Neon, Vector3.one), own(st, "Block", BURNISHED, Enum.Material.Neon, Vector3.one) }
	-- The cathedral buttress (smoke-grey stone): two piers of three courses with pinnacles, a pointed arch of voussoirs
	-- and the invisible wall (ForceField) that flashes into being as the head nears.
	local stones = {}
	local function stone(cf, size, kind)
		local p = own(st, "Block", STONE:Lerp(STONE_DARK, 0.25 * hash(#stones * 3.3)), Enum.Material.SmoothPlastic, size, "tex:StudTile")
		if p then
			table.insert(stones, { p = p, home = cf, size = size, kind = kind, id = #stones + 1 })
		end
	end
	local B = CFrame.lookAlong(wallPos, -dir) -- the buttress faces the camera
	local courses = if reduced then 2 else 3
	for side = -1, 1, 2 do
		for c = 1, courses do
			local h = 45 / courses
			stone(B * CFrame.new(side * 15, h * (c - 0.5), 0), Vector3.new(6.5, h - 0.4, 8), "pier")
		end
		if not reduced then
			stone(B * CFrame.new(side * 15, 48.5, 0) * CFrame.Angles(0, rad(45), 0), Vector3.new(3.6, 7, 3.6), "pinnacle")
		end
	end
	local nv = if reduced then 2 else 4
	for side = -1, 1, 2 do
		for i = 1, nv do
			local th = rad(66.4) * (i - 0.5) / nv
			local x = side * (-8 + 20 * math.cos(th))
			local y = 28 + 20 * math.sin(th)
			stone(B * CFrame.new(x, y, 0) * CFrame.Angles(0, 0, -side * (math.pi / 2 - th)), Vector3.new(4.6, 5, 6), "arch")
		end
	end
	stone(B * CFrame.new(0, 49, 0), Vector3.new(4.2, 6, 6.2), "arch") -- keystone
	local wall = own(st, "Block", SHINE, Enum.Material.ForceField, Vector3.one, "pane")
	local light = castLight(st, SHINE, 46)
	local lunged, built, broke = false, false, false
	local landed = {}
	plateLayer(st, function(t)
		return math.max(st.momentum or 0, smooth(window(t, w0 + 0.6, r0))) * (1 - window(t, hitAt, hitAt + 0.4))
	end)
	st.perform = function(t, motion)
		local back = smooth(window(t, w0, w0 + 0.6)) * (1 - smooth(window(t, r0 - 0.15, r0 + 0.05)))
		local paw = envelope(t, w0 + 0.7, w0 + 1.4, 0.15, 0.15) * (0.5 + 0.5 * math.sin((t - w0) * 18))
		local lunge = smooth(window(t, r0 - 0.15, r0 + 0.1)) * (1 - smooth(window(t, r0 + 0.5, hitAt)))
		local watch = smooth(window(t, r0 + 0.4, r0 + 0.8)) * (1 - smooth(window(t, st.tailUntil - 0.6, st.tailUntil)))
		shove(motion, 3, 0, back)
		pose(motion, "spine", rot(-10, 0, 0), back)
		pose(motion, "head", rot(-26, 0, 0), back)
		spread(motion, 40, 10, back)
		pose(motion, "foreR", rot(40 * paw - 10, 0, 0), back)
		shove(motion, -2.5, 0, lunge)
		pose(motion, "spine", rot(-14, 0, 0), lunge)
		pose(motion, "hindL", rot(-35, 0, 0), lunge)
		pose(motion, "hindR", rot(-35, 0, 0), lunge)
		pose(motion, "head", rot(14, 0, 0), watch)
		pose(motion, "jaw", rot(-12, 0, 0), watch)
		spread(motion, -15, 25, watch)
	end
	-- The runway of light (wind-up), fading over the tail.
	addLayer(st, function(t)
		local lay = window(t, w0 + 0.1, w0 + 1.0)
		local fade = window(t, st.tailUntil - 0.8, st.tailUntil)
		for _, l in lamps do
			if l.p then
				local lit = smooth(window(lay, l.u - 0.08, l.u))
				local pulse = 0.85 + 0.15 * math.sin((t - w0) * 10 + l.u * 12)
				l.p.Size = Vector3.one * (1.5 * lit * pulse)
				l.p.CFrame = CFrame.new(l.pos + UP * 0.9)
				l.p.Transparency = if lit <= 0.01 then 1 else math.max(0.05, fade)
			end
		end
		local laid = (Q_WALL - 8) * lay
		for i, seg in carpet do
			if seg then
				local s0 = (i - 1) / nCarpet * (Q_WALL - 8)
				local segLen = math.clamp(laid - s0, 0, (Q_WALL - 8) / nCarpet)
				if segLen > 0.2 then
					seg.Size = Vector3.new(6, 0.14, segLen)
					seg.CFrame = CFrame.lookAlong(origin + dir * (4 + s0 + segLen * 0.5) + UP * 0.1, dir)
					seg.Transparency = 0.2 + 0.8 * fade
				else
					seg.Transparency = 1
				end
			end
		end
		for j, e in edges do
			if e then
				local s = if j == 1 then 1 else -1
				e.Size = Vector3.new(0.35, 0.12, math.max(0.1, laid))
				e.CFrame = CFrame.lookAlong(origin + dir * (4 + laid * 0.5) + right * s * (width * 0.5 - 1.5) + UP * 0.12, dir)
				e.Transparency = if laid < 0.5 then 1 else 0.25 + 0.75 * fade
			end
		end
		stamp(st, "runway", laid * (1 - fade))
		return t < st.tailUntil
	end)
	-- The colossus head, its bricks, the tether, the buttress and the fall.
	addLayer(st, function(t)
		local k = window(t, runAt, hitAt) -- the server sweep front: length * k
		-- Studio s3: the build runs from the lunge to just past the sweep start, so the held frame (the Director's
		-- contact beat) already shows the head near full size.
		local buildK = clamp01((t - buildFrom) / (buildTo - buildFrom))
		local s = if t < r0 - 0.1 then 0 else 0.15 + 0.85 * smooth(buildK)
		local shatter = window(t, hitAt + 0.05, hitAt + 0.65)
		local camera = Workspace.CurrentCamera
		local camPos = camera and camera.CFrame.Position or (origin - dir * 24 + UP * 13)
		local root = casterRoot(st)
		local casterPos = (root and root.Position) or casterStart
		local facing = CFrame.Angles(0, rad(Q_YAW), 0):VectorToWorldSpace(dir)
		-- The head rides the sweep front: its snout tip (30 * s ahead of the frame origin) at the front, never behind the
		-- caster's lunge, stopping at the buttress.
		local frontAlong = math.min(length * k, Q_WALL - 4)
		-- Studio s2: the head keeps its nearest face well ahead of the lunging caster (and the follow camera): it starts
		-- boar-sized around the caster and is 55+ ahead of it at full size (held 70-100 out, lead ruling).
		local rootQ = casterRoot(st)
		local casterAlong = if rootQ then math.max(0, (rootQ.Position - origin):Dot(dir)) else 16
		local along = math.min(Q_WALL - 22, math.max(frontAlong - 22 * s, casterAlong + 4 + 64 * smooth(clamp01((s - 0.15) / 0.85))))
		local base = origin + dir * along
		local F = CFrame.lookAlong(base, facing)
		local headOn = if s <= 0 then 0 else 1 - shatter
		st.qHead = base
		for i, spec in HEAD do
			local p = head[i]
			if p then
				local show = smooth(window(buildK, spec.order * 0.95, spec.order * 0.95 + 0.12))
				if t < r0 - 0.1 or show <= 0.01 then
					p.Transparency = 1
				else
					local scatterDir = (F:PointToWorldSpace(spec.at * s) - (base + UP * 18 * s))
					local cf = F * CFrame.new(spec.at * s) * (if spec.axisZ then CFrame.Angles(0, rad(90), 0) else CFrame.identity)
						* rot(0, 0, spec.roll or 0)
					cf = cf + scatterDir * 0.9 * shatter + dir * 10 * shatter + UP * (8 * shatter - 18 * shatter * shatter)
					p.Size = spec.size * s * (0.7 + 0.3 * show)
					p.CFrame = cf * rot(60 * shatter * hash(i), 40 * shatter, 0)
					p.Transparency = math.max(1 - show, shatter ^ 1.5)
				end
			end
		end
		local tuskShow = smooth(window(buildK, 0.4, 0.55)) * headOn
		for i, h in tusks do
			local spec = TUSKS[i]
			local L = spec.len * s
			place(h, alongFrame(F:PointToWorldSpace(spec.base * s), F:VectorToWorldSpace(spec.dir.Unit), F.LookVector),
				Vector3.new(0.141 * L * 2.2, L, 0.163 * L * 2.2), if tuskShow <= 0.01 then 1 else 1 - tuskShow)
		end
		place(noseRim, F * CFrame.new(0, 13 * s, -30.7 * s) * CFrame.Angles(rad(90), 0, 0), Vector3.new(13.6, 1.4, 13.6) * s,
			if buildK < 0.4 or headOn <= 0.01 then 1 else 1 - headOn)
		for i, b in bristles do
			local z = BRISTLES[if reduced then i * 2 else i]
			local show = smooth(window(buildK, 0.75, 0.95)) * headOn
			if b then
				b.Size = Vector3.new(1.4, 10, 2.2) * s
				b.CFrame = F * CFrame.new(0, 40.5 * s, z * s) * rot(-18, 0, 0)
				b.Transparency = if show <= 0.01 then 1 else 1 - show
			end
		end
		-- Bricks: each flies from the nearest lit lamp onto its slot when the build reaches it, flashes white-hot as it
		-- snaps on, then holds the slot (riding the head) until the break throws it.
		local placedCount = 0
		for i, slot in slots do
			local h = bricks[i]
			if h then
				local tSnap = buildFrom + (buildTo - buildFrom) * slot.order
				local tFly = tSnap - 0.22
				local target = F * CFrame.new(slot.p * s) * (if slot.n.Y > 0.5 then CFrame.identity else CFrame.Angles(0, 0, rad(90)))
				local bsize = Vector3.new(4, 1.4, 2) * math.max(0.4, s)
				if t < tFly or s <= 0 then
					place(h, PARK, Vector3.one, 1)
				elseif t < tSnap then
					local u = smooth((t - tFly) / 0.22)
					local from = origin + dir * (8 + (Q_WALL - 12) * clamp01(along / Q_WALL)) + right * ((if i % 2 == 0 then 1 else -1) * (width * 0.5 - 1.5)) + UP
					local pos = from:Lerp(target.Position, u) + UP * (10 * u * (1 - u))
					place(h, CFrame.new(pos) * rot(200 * (1 - u), 90 * (1 - u), 0), bsize, 0)
				else
					placedCount += 1
					local flash = 1 - window(t, tSnap, tSnap + 0.08)
					local throw = target.Position + (target.Position - (base + UP * 20 * s)) * shatter * 0.9 + dir * 12 * shatter
						+ UP * (10 * shatter - 22 * shatter * shatter)
					place(h, CFrame.new(throw) * target.Rotation * rot(90 * shatter * hash(i), 0, 0), bsize, shatter ^ 1.5)
					h:SetColor(slot.tone:Lerp(CORE, flash))
				end
			end
		end
		stamp(st, "colossusHead", Q_H * s * headOn)
		stamp(st, "bricks", placedCount)
		-- The tether: a brass light beam from the caster's plate to the back of the head through the run.
		local tetherOn = (if t >= r0 then 1 else 0) * (1 - window(t, hitAt, hitAt + 0.25))
		local from = sourcePoint(st) or (casterPos + UP * 2)
		local to = F:PointToWorldSpace(Vector3.new(0, 16 * s, 14 * s))
		local span = to - from
		if tetherOn > 0.01 and span.Magnitude > 2 then
			local fr = alongFrame(from, span, -dir)
			place(tether, fr, Vector3.new(1.5, span.Magnitude, 1.5), 0.1)
			place(tetherCore, fr, Vector3.new(0.6, span.Magnitude, 0.6), 0.05)
		else
			place(tether, PARK, Vector3.one, 1)
			place(tetherCore, PARK, Vector3.one, 1)
		end
		moveLight(light, base + UP * 30 * s - dir * 6, 1.6 * math.min(1, s * 2) * headOn)
		if not lunged and t >= r0 then
			lunged = true
			cue("ButtressLunge", st, casterPos)
			sparks(st, casterPos + UP * 2, 16, 0.6)
			dust(st, casterPos + UP * 2, 20, 1.2)
			sburst(st, "BrassSparks", { at = function()
				return cameraFacing((st.qHead or base) + UP * 2)
			end, size = 26, loopFor = math.max(0.3, hitAt - t), color = TINT })
		end
		if not built and buildK >= 1 then
			built = true
			cue("ColossusBuilt", st, base)
			burst(st, "Energy", "Starburst", { at = cameraFacing(F:PointToWorldSpace(Vector3.new(0, 33, -8))), size = 16, lifetime = 0.3, color = TINT })
		end
		-- The buttress: it flashes into being as the head nears (stone lit brass by the flash), breaks at the hit, and its
		-- blocks fall back along the lane far -> near through part 2's sweep.
		local appear = window(t, hitAt - 0.4, hitAt - 0.15)
		local nearCone = function(p)
			local d = flat(p - camPos)
			if d.Magnitude < 32 then
				return true
			end
			return flat(p - casterPos).Magnitude < 14
		end
		local count = #stones
		for idx, sStone in stones do
			local p = sStone.p
			if appear <= 0 then
				p.Transparency = 1
			elseif t < hitAt then
				p.Size = sStone.size * (0.85 + 0.15 * appear)
				p.CFrame = sStone.home
				p.Color = SHINE:Lerp(STONE, appear)
				p.Transparency = 1 - appear
			else
				-- Each block lands at its own point down the lane, in order from the far end, through part 2's sweep.
				local u = (idx - 0.5) / count
				local landAlong = Q_WALL - 6 - (Q_WALL - 18) * u
				local landPt = origin + dir * landAlong + right * ((hash(idx * 4.4) - 0.5) * width * 0.7)
				local tLand = fallAt + fallDur * u
				local fk = clamp01((t - hitAt) / math.max(0.1, tLand - hitAt))
				if sStone.doomed == nil then
					sStone.doomed = nearCone(landPt) -- decided once, at the break
				end
				local doomed = sStone.doomed
				local start = sStone.home.Position
				local pos = start:Lerp(landPt + UP * sStone.size.Y * 0.3, fk) + UP * (16 * 4 * fk * (1 - fk))
				local gone = if doomed then window(fk, 0.55, 0.7) else window(t, st.tailUntil - 0.7, st.tailUntil)
				p.Size = sStone.size
				p.CFrame = CFrame.new(pos) * sStone.home.Rotation * rot(260 * fk * (hash(idx) - 0.5), 180 * fk * hash(idx * 2), 0)
				p.Color = STONE
				p.Transparency = gone
				if fk >= 1 and not landed[idx] and not doomed then
					landed[idx] = true
					if not reduced or idx % 2 == 0 then
						rubble(st, landPt + UP * 3, 16, 0.8)
						dust(st, landPt + UP * 3, 14, 1.1)
					end
				elseif doomed and fk >= 0.6 and not landed[idx] then
					landed[idx] = true
					if not reduced then
						rubble(st, pos, 10, 0.6)
					end
				end
			end
		end
		if wall then
			local w = appear * (1 - window(t, hitAt, hitAt + 0.15))
			wall.Size = Vector3.new(24, 28, 0.6)
			wall.CFrame = B * CFrame.new(0, 14, 0)
			wall.Transparency = if w <= 0.01 then 1 else 1 - 0.6 * w
		end
		stamp(st, "buttress", if t < hitAt then 52 * appear else 52 * (1 - window(t, fallAt, fallAt + fallDur)))
		if not broke and t >= hitAt then
			broke = true
			local impact = wallPos + UP * 20 - dir * 4
			cue("ButtressBreak", st, impact)
			gong(st, impact, 48, 0.9)
			rubble(st, impact + UP * 4, 50, 1.0)
			dust(st, wallPos + UP * 10, 56, 1.6)
			burst(st, "Energy", "Starburst", { at = cameraFacing(impact), size = 22, lifetime = 0.3, color = TINT })
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(wallPos + UP * 0.3), size = 40, lifetime = 0.7, color = TINT_FLOOR })
		end
		return t < st.tailUntil
	end)
	addLayer(st, darkRing(st, wallPos, 6, width * 0.7, hitAt, hitAt + 1.0))
end

-- ── Idle plate: between casts the boar's shoulder plate glows with its live Momentum (AbilityHookL06) ──────────
-- One overlay part per L06 companion whose owner has Momentum, sampled at 5 Hz, hidden while a cast draws the plate
-- (that cast's plateLayer owns it), faded through the warning rule like every species part, removed when the switch
-- is off, the counter empties or the companion goes.
local idlePlates = {} -- model -> { part, glow }
local idleAcc = 0
local castModels = {} -- model -> true for this frame's L06 pet casts

local function dropIdle(model)
	local entry = idlePlates[model]
	if entry then
		entry.part:Destroy()
		idlePlates[model] = nil
	end
end

local function stepIdlePlates(dt)
	table.clear(castModels)
	for _, st in casts do
		if st.kind == "pet" and st.model then
			castModels[st.model] = true
		end
	end
	idleAcc += dt
	if idleAcc >= 0.2 then
		idleAcc = 0
		for _, owner in Players:GetPlayers() do
			local model = companionModel(owner.UserId)
			if model and model:GetAttribute("SpeciesId") == KIT_ID then
				local g = liveMomentum(owner.UserId, KIT_ID)
				if g > 0.02 then
					local entry = idlePlates[model]
					if not entry then
						local part = Instance.new("Part")
						part.Name = "L06IdlePlate"
						part.Anchored = true
						part.CanCollide = false
						part.CanQuery = false
						part.CanTouch = false
						part.CastShadow = false
						part.Material = Enum.Material.Neon
						part.Parent = getFolder()
						entry = { part = part, glow = g }
						idlePlates[model] = entry
					end
					entry.glow = g
				else
					dropIdle(model)
				end
			end
		end
	end
	for model, entry in idlePlates do
		if not model.Parent then
			dropIdle(model)
		else
			local cf, size = petPlate(model)
			if not cf or castModels[model] then
				entry.part.Transparency = 1
			else
				local g = entry.glow * (0.85 + 0.15 * math.sin(os.clock() * 6))
				entry.part.Size = size
				entry.part.CFrame = cf
				entry.part.Color = BRASS:Lerp(CORE, g)
				local opaque = (0.38 + 0.6 * g) * math.min(1, warningOpacity(cf.Position))
				entry.part.Transparency = 1 - opaque
			end
		end
	end
end

local function clearIdlePlates()
	for model in idlePlates do
		dropIdle(model)
	end
end

function L06.PlateState()
	local out = {}
	for model, entry in idlePlates do
		table.insert(out, { model = model:GetFullName(), glow = entry.glow, transparency = entry.part.Transparency })
	end
	return out
end

-- ── Event handling ───────────────────────────────────────────────────────────────────────────────
local recent = {}
L06.Recent = recent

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
	st.momentum = momentumOf(st)
	if st.kind == "pet" then
		st.model = st.model or companionModel(st.userId)
	end
	local move = Moves[st.slot]
	if move then
		local ok, err = pcall(move, st)
		if not ok then
			noteError(err)
			warn("[L06] " .. tostring(err))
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
local lastStep = os.clock()
local function step()
	local nowClock = os.clock()
	local dt = math.min(0.25, nowClock - lastStep)
	lastStep = nowClock
	if not enabled() then
		if next(casts) then
			for _, st in casts do
				finishState(st)
			end
		end
		if next(idlePlates) then
			clearIdlePlates()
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
		L06.Stats.poseMicros += us
		L06.Stats.poseFrames += 1
		L06.Stats.poseMaxMicros = math.max(L06.Stats.poseMaxMicros, us)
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
	do
		local ok, err = pcall(stepIdlePlates, dt)
		if not ok then
			noteError(err)
		end
	end
	if not L06.frozen then
		local ok, err = pcall(stepSky, now)
		if not ok then
			noteError(err)
		end
	end
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function L06.Start()
	if started then
		return
	end
	started = true
	L06.connections = {}
	RunService:BindToRenderStep("L06SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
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
		if not remote or L06.stopped then
			return
		end
		L06.connections[#L06.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
			local ok, err = pcall(onEvent, kind, payload)
			if not ok then
				stats.errors += 1
				stats.lastError = tostring(err)
			end
		end)
	end)
	-- Warm the sheets this kit plays (sheets requested while the switch is off are warmed when it turns on, v236).
	if Flip and Flip.Preload then
		local list = { { "Energy", "Starburst" }, { "Impact", "ImpactFlash" }, { "Impact", "SpeedCone" },
			{ "Impact", "ShockRingGround" }, { "Impact", "DustSkirt" } }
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
function L06.Debug()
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
	return { stats = stats, pose = L06.Stats, live = live, sky = ashSky ~= nil,
		species = Species ~= nil, speciesEffects = Species and (function()
			local out = {}
			for k in Species do
				table.insert(out, k)
			end
			return out
		end)() or nil }
end

-- Studio capture helper: wait for the next L06 cast of `slot` (optionally `kind` "avatar"/"pet"), then freeze the
-- Cast Director clock (which also holds these layers) at st[field] + offset. Returns the cast's clocks.
function L06.WaitFreeze(slot, field, offset, kind, timeout)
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
		L06.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

function L06.FreezeAt(castId, field, offset)
	local st = casts[castId]
	if not IS_STUDIO or not st then
		return { error = "no cast" }
	end
	if Director and Director.Thaw then
		Director.Thaw()
	end
	L06.frozen = false
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	local deadline = os.clock() + 10
	while clockOf(castId) < target and os.clock() < deadline do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		L06.frozen = true
	end
	return { castId = castId, frozenAt = clockOf(castId) - st.windupAt }
end

function L06.Thaw()
	L06.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy (bindings, listeners, live casts, the ash sky, hidden bodies) and require a fresh clone.
function L06.Stop()
	L06.stopped = true
	RunService:UnbindFromRenderStep("L06SpeciesLayers")
	for _, c in L06.connections or {} do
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

function L06.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	L06.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("L06StudioBridge")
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

function L06.LayerLog(castId)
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
function L06.Probe(effect, at, size)
	if not IS_STUDIO or not Flip then
		return nil
	end
	local ok, h = pcall(Flip.Burst, LIB, effect or "FireBurst", { at = CFrame.new(at or Vector3.new(10, 10, 340)), size = size or 40, castId = "l18probe",
		quality = "Full", speciesId = KIT_ID, color = TINT, loopFor = 3 })
	return { ok = ok, handle = ok and h ~= nil, err = (not ok) and tostring(h) or nil, budget = Flip.Budget and Flip.Budget("l18probe") }
end

-- Studio bench: re-pose cost of n L06 atlas bodies with a full cast pose (the re-pose is per L06 body only).
function L06.Bench(n, frames)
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
			pose(motion, "hindR", rot(70, 10, 0), 1)
			pose(motion, "hindL", rot(-30, 0, 0), 1)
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

L06.Moves = Moves

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("L06StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "L06StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = L06[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

L06.Start()

return L06
