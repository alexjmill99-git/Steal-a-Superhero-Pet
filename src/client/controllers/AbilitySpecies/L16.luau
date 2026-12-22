--!nonstrict
-- L16 Foilwing species layers for the pet ability overhaul (Phase 4 batch 4, claude-ability-l16-1202).
--
-- Kit: Shared.Pets.AbilityKits.L16 (roster-3 "L16 Foilwing": strobe flashes, Tier 2, Rapid). This module draws what is
-- specific to the species on top of the Cast Director's shared spectacle stack: the strobe wing-cuts of the Blink string
-- and the gold silhouettes each flash leaves, the four wings' slatted light screens and the moire lock rosette of the
-- relay, the vibrating hoop column and floor fringes of the hover, the two closing wave walls and their beat bars, and
-- the Sunfoil exposure set piece (bottle-green time grade, four flashes, four burned gold silhouettes, the square of
-- beams and the falling oil-slick sheet of light). Hero meshes come from VfxMeshPool, plain parts from a small own pool,
-- the Niagara layers play through AbilityFlipbookPlayer (shared Energy/Impact bakes plus the species bakes in
-- Shared.Vfx.L16FoilwingNiagara, registered as AbilityLibrary.Foilwing), and the pet performance re-poses the AtlasPetRig
-- dragonfly; its hind wing pair is a species layer (the atlas body has one wing group per side).
-- The avatar's body belongs to the universal cast clip (AvatarCastAnimator); L16 draws only the hand-side foil fan there.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "L16". It listens to EchowingNet.CastFX itself; the Cast Director loads it
-- from controllers/AbilitySpecies. Plumbing copied from L08 (batch 4, S50 lineage via L18) with S30's probe-plan law 11
-- (G16) and L08's Reduced-quality fix (the local ReducedEffects attribute wins at acceptance).
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at, tailUntil, the
-- Blink's movement start/finish) on CastDirector.Clock(castId), so hit-stop pauses these layers with the rest of the
-- cast; casts end on the cast clock.
-- Ownership in motion: the foil fan follows the avatar's hand and the hind wings follow the pet's posed Body every frame;
-- wing-cuts, screens, walls, the hoop column, silhouettes, beams and the sheet stay at their server positions.
--
-- Performance: keyed by anatomical channel through CHANNEL (channel -> atlas group) and HIND_WING (virtual channels
-- drawn as species wings), so a rebuilt rig is a map edit.
-- Studio entry: L16.Debug(), L16.WaitFreeze(...), L16.FreezeAt(...), L16.Thaw(), L16.LayerLog(), L16.Bench(n, frames),
-- L16.Stats (poseMicros / poseFrames / poseMaxMicros).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local L16 = {}

local KIT_ID = "L16"
local LIB = "Foilwing" -- species Niagara library (L16FoilwingNiagara, registered at module start)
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
local MeshKit = optional(Vfx, "MeshKit") -- soft-hero retrofit G04: kit pane stand-ins
local Species = nil -- the species bakes (L16FoilwingNiagara), registered as AbilityLibrary.Foilwing
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("L16FoilwingNiagara")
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
local CORE = Color3.fromRGB(246, 255, 226) -- kit core: white-hot with a green-gold cast
local GREEN = Color3.fromRGB(52, 214, 84) -- kit saturated: iridescent green (r1: was 40,222,132, which read cyan/teal)
local DARK = Color3.fromRGB(18, 70, 50) -- kit dark: deep bottle green (alpha haze behind energy); not near-black
local GOLD = Color3.fromRGB(255, 204, 72) -- kit complement: foil gold (cuts, silhouette line work)
local BOTTLE = Color3.fromRGB(20, 150, 92) -- Q: the oil-slick sheet's green end
local VIOLET = Color3.fromRGB(150, 70, 226) -- Q: oil-slick middle band
local MAGENTA = Color3.fromRGB(226, 70, 190) -- Q: oil-slick far end
local WHITE = Color3.new(1, 1, 1)
local CHAMPAGNE = Color3.fromRGB(255, 238, 166) -- E: pale foil (third wing beam)
local BRONZE = Color3.fromRGB(236, 146, 58) -- E: burnt foil (fourth wing beam)
local TINT = { emissive = GREEN, core = CORE, dark = DARK }
local TINT_GOLD = { emissive = GOLD, core = CORE, dark = DARK }
local TINT_CHAMP = { emissive = CHAMPAGNE, core = CORE, dark = DARK }
local TINT_BRONZE = { emissive = BRONZE, core = CORE, dark = DARK }
local TINT_VIOLET = { emissive = VIOLET, core = CORE, dark = DARK }
-- Floor rings in palette darks (no bright floor discs): a dim green emissive, no white core.
local TINT_FLOOR = { emissive = Color3.fromRGB(30, 110, 72), core = Color3.fromRGB(40, 96, 70), dark = DARK }
local SPECIES_EFFECTS = { "ExposureFlash", "FoilGlitter", "FringeShimmer", "SheetSplash" } -- L16 Niagara systems (take t01)

local casts = {} -- castId -> state
local stats = { accepted = 0, ignored = 0, frames = 0, errors = 0, lastError = nil, meshDenied = 0, ownDenied = 0, recent = {},
	law11Faded = 0 }
L16.Stats = { poseMicros = 0, poseFrames = 0, poseMaxMicros = 0 }
local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end
local started = false
-- ── Audio envelope hooks (no sounds yet; L16/deliver/audio-cues.md lists the cues) ──────────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function L16.SetAudioHook(fn)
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

-- A species bake from the species library (L16FoilwingNiagara). No shared stand-in: a layer without its sheet is left out.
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
		beamHolder.Name = "L16BeamAnchors"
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

-- ── Own cast geometry (slats, bars, sheet strips, silhouette balls): pooled plain parts ─────────────────────
local fxFolder
local function getFolder()
	if fxFolder and fxFolder.Parent then
		return fxFolder
	end
	fxFolder = Workspace:FindFirstChild("L16Fx")
	if not fxFolder then
		fxFolder = Instance.new("Folder")
		fxFolder.Name = "L16Fx"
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
	p:SetAttribute("L16Shape", shape)
	p.CFrame = PARK
	p.Parent = getFolder()
	return p
end

local Stand = {} -- kit stand-ins (soft-hero retrofit G04), defined below

local function releaseOwn(p)
	if not p then
		return
	end
	if getmetatable(p) == Stand then
		p:Destroy()
		return
	end
	p.CFrame = PARK
	p.Transparency = 1
	local list = ownFree[p:GetAttribute("L16Shape") or "Block"]
	if list and #list < 400 then
		table.insert(list, p)
	else
		p:Destroy()
	end
end


-- ── Kit pane stand-ins (soft-hero retrofit G04, 9 Dec; L03's G05 stand-in) ──────────────────────────────────────
-- own(..., "pane") returns a stand-in with the Part fields the moves write (Size, CFrame, Transparency, Color) and the
-- law 11 pass reads (Position), forwarded to a pooled GlassPane fitted to the same box: the box's thinnest axis is the
-- pane's thickness. Neon for a light bar, SmoothPlastic for a dark plate. No motion code changes; without the pool or
-- MeshKit it is the old Part.
local KIT_FIELDS = { Size = true, CFrame = true, Transparency = true, Color = true, Material = true }

-- The box's thinnest axis turned onto local Z (a pane's thickness).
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
	local h = d.h
	if h.released then
		return
	end
	local cf, size, t = d.CFrame, d.Size, d.Transparency
	if t >= 0.995 or cf == PARK then
		h:SetTransparency(1)
		return
	end
	local mcf, msize = thinZ(cf, size)
	msize = Vector3.new(msize.X, msize.Y, math.max(0.3, msize.Z))
	h:SetSize(msize)
	h:PivotTo(mcf * CFrame.new(MeshKit.PivotLocal("GlassPane", msize)))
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
	if k == "Color" then
		if not d.h.released then
			d.h.Part.Color = v
		end
		return
	elseif k == "Material" then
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

local function kitOwn(st, color, material)
	if not (Pool and MeshKit and MeshKit.Get("GlassPane")) then
		return nil
	end
	local d = { Size = Vector3.one, CFrame = PARK, Transparency = 1, Color = color or GOLD, Material = material }
	local ok, h = pcall(Pool.Acquire, "GlassPane", { castId = st.castId, quality = st.quality, lifetime = 120, cframe = PARK,
		color = d.Color, material = Enum.Material.Neon, outline = false, transparency = 1 })
	if not ok or not h then
		stats.meshDenied += 1
		return nil
	end
	d.h = h
	h.Part.Material = if material == Enum.Material.SmoothPlastic then material else Enum.Material.Neon
	h.Part.Color = d.Color
	h:SetTransparency(1)
	return setmetatable({ _d = d }, Stand)
end

-- own(st, shape, color, material, size, kit): a part for this cast, released at End (a kit pane when `kit`).
local function own(st, shape, color, material, size, kit)
	local cap = OWN_CAP[st.quality] or OWN_CAP.Full
	if st.ownCount >= cap then
		stats.ownDenied += 1
		return nil
	end
	if kit then
		local k = kitOwn(st, color, material)
		if k then
			k.Size = size or Vector3.one
			st.ownCount += 1
			table.insert(st.own, k)
			return k
		end
	end
	local p = newOwn(shape)
	p.Color = color or GOLD
	p.Material = material or Enum.Material.SmoothPlastic
	p.Reflectance = 0
	p.Size = size or Vector3.one
	p.Transparency = 1
	p.CFrame = PARK
	st.ownCount += 1
	table.insert(st.own, p)
	return p
end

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

-- ── Cast performance: the AtlasPetRig dragonfly ──────────────────────────────────────────────────
-- PetController poses the anchored BlockArt with BulkMoveTo at RenderPriority.Character + 1. This step runs after it
-- (Character + 2) and adds the species performance on top: every articulation group turns about its own pivot, children
-- follow, and a root motion can lift, tilt or move the whole body. Model axes: -Z forward, +X right. Positive pitch
-- raises the front of a group; positive yaw turns it left; positive roll lifts a right wing's tip (negative lifts the
-- left's). motion.hidden = true hides the body for that frame (the strobe: seen only on the flash).
-- Channel map (batch rule): performances are keyed by anatomical channel; a rebuilt rig only edits these tables.
local CHANNEL = table.freeze({
	spine = "Body", head = "Head", jaw = "FaceJaw", abdomen = "Tail",
	wingL = "WingL", wingR = "WingR",
	foreL = "ForeL", midL = "MidL", hindL = "HindL", foreR = "ForeR", midR = "MidR", hindR = "HindR",
	emitter = "Emitter", emitterL = "EmitterL", emitterR = "EmitterR",
})
L16.CHANNEL = CHANNEL
-- Virtual channels: the atlas dragonfly has one wing group per side (both membranes), so the hind pair that beats against
-- the fore pair is a species layer drawn off the posed `parent` group, rooted `back` studs behind the fore wing's pivot.
-- A four-wing rig landing later moves these channels into CHANNEL.
local HIND_WING = table.freeze({
	hindWingL = { parent = "Body", fore = "WingL", side = -1, back = 1.5 },
	hindWingR = { parent = "Body", fore = "WingR", side = 1, back = 1.5 },
})
L16.HIND_WING = HIND_WING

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

-- Channel-keyed pose: pose(motion, "wingR", rot(...), w).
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

-- Fore wings spread forward-outward (yaw) and raised (roll), w = 0..1.
local function spread(motion, yaw, raise, w)
	pose(motion, "wingR", rot(0, yaw, raise), w)
	pose(motion, "wingL", rot(0, -yaw, -raise), w)
end

-- Legs tucked under the thorax in flight.
local function legsTuck(motion, w)
	for _, leg in { "foreL", "midL", "hindL", "foreR", "midR", "hindR" } do
		pose(motion, leg, rot(-35, 0, 0), w)
	end
end

-- World-space offset applied to the whole body (the Q catches the pet at a corner of the square).
local function moveTo(motion, model, worldOffset, w)
	if w > 0.001 and model and model.PrimaryPart then
		local local_ = model.PrimaryPart.CFrame:VectorToObjectSpace(worldOffset * math.min(w, 1))
		motion.root = CFrame.new(local_) * (motion.root or CFrame.identity)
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

-- ── Skinned plan rig (rebuilt L16: Bones on one MeshPart, no Articulation) ─────────────────────────
-- Same path as AbilitySpecies/L07 (S13 / L06 bone path): the motion table the performances write (keyed by CHANNEL's
-- group names) drives the rig's Bones in the model-pivot basis. A do-block keeps the module's top-level locals low.
do
local ROOT_BONES = { "Root", "Body" }
local BONE_MAP = {
	spine = { { "Body", 1 } },
	head = { { "Head", 1 } },
	abdomen = { { "Abdomen", 0.6 }, { "AbdomenTip", 0.5 } },
	wingL = { { "WingL", 1 }, { "HindWingL", 0.75 } },
	wingR = { { "WingR", 1 }, { "HindWingR", 0.75 } },
	foreL = { { "ArmL", 1 }, { "ForearmL", -0.35 } },
	foreR = { { "ArmR", 1 }, { "ForearmR", -0.35 } },
	midL = { { "MidL", 1 }, { "MidLowerL", -0.35 } },
	midR = { { "MidR", 1 }, { "MidLowerR", -0.35 } },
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
	local species = model:GetAttribute("SpeciesId") or "L16"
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
	L16.BoneRig = rig -- Studio check: L16.BoneRig.map / .swap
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

-- ── Shared visual pieces ─────────────────────────────────────────────────────────────────────────
-- A frame at `pos` whose +Y runs along `up` and whose -Z (a FeatherBlade's vane face) faces `look`.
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

local function cameraPos()
	local camera = Workspace.CurrentCamera
	return if camera then camera.CFrame.Position else Vector3.new(0, 10, 30)
end

-- Horizontal right of the camera's look (lateral offsets that read on screen).
local function cameraRight()
	local camera = Workspace.CurrentCamera
	local look = if camera then unitFlat(camera.CFrame.LookVector, -Vector3.zAxis) else -Vector3.zAxis
	return rightOf(look)
end

-- The unit normal `n` or `-n`, whichever faces the camera from `pos`.
local function facingCamera(n, pos)
	return if n:Dot(cameraPos() - pos) >= 0 then n else -n
end

-- A point light parented to a pooled own part, destroyed with the cast.
local function castLight(st, color, range)
	if st.kind ~= "avatar" or not player or st.userId ~= player.UserId then
		return nil
	end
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

-- Species Niagara layers (L16FoilwingNiagara): no shared stand-in, a layer without its sheet is left out.
local function exposure(st, pos, size, life, tint)
	return sburst(st, "ExposureFlash", { at = cameraFacing(pos), size = size, lifetime = life or 0.6, color = tint or TINT_GOLD })
end

local function glitter(st, pos, size, life, tint, loopFor)
	return sburst(st, "FoilGlitter", { at = cameraFacing(pos), size = size, lifetime = (not loopFor) and (life or 0.9) or nil,
		loopFor = loopFor, color = tint or TINT })
end

local function shimmer(st, pos, size, loopFor)
	return sburst(st, "FringeShimmer", { at = cameraFacing(pos), size = size, loopFor = loopFor, color = TINT })
end

local function splash(st, pos, size, life, tint)
	return sburst(st, "SheetSplash", { at = cameraFacing(pos), size = size, lifetime = life or 0.9, color = tint or TINT_GOLD })
end

-- Own part placement: a box at `cf` of `size`, or parked when invisible.
local function setBox(p, cf, size, transparency)
	if not p then
		return
	end
	if transparency >= 0.999 then
		p.Transparency = 1
		p.CFrame = PARK
		return
	end
	p.Size = size
	p.CFrame = cf
	p.Transparency = transparency
end

-- A pooled mesh placed by pivot frame and size, or hidden when invisible.
local function setMesh(h, cf, size, transparency)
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

-- CrescentThin (MeshKit): a slash crescent in its XZ plane bulging to -Z, thin in Y; pivot at the curvature centre,
-- 0.34973 / 0.43152 of its depth behind the box centre along +Z. setCut places the box centre at `centre` with the
-- chord along `along` (length `chord`) and the arc's apex toward `bulge` (depth `depth`), `thick` through the plane.
local CUT_PIVOT = 0.34973 / 0.43152
local function setCut(h, centre, along, bulge, chord, depth, thick, transparency)
	if not h then
		return
	end
	local x = along.Unit
	local z = -bulge
	z = (z - x * z:Dot(x))
	if z.Magnitude < 1e-3 then
		z = x:Cross(UP)
	end
	z = z.Unit
	local y = z:Cross(x)
	setMesh(h, CFrame.fromMatrix(centre + z * CUT_PIVOT * depth, x, y, z), Vector3.new(chord, thick, depth), transparency)
end

local function cut(st, color, material, transparency)
	return mesh(st, "CrescentThin", { material = material or Enum.Material.Neon, color = color, outline = false,
		transparency = transparency or 0, size = Vector3.one, cframe = PARK })
end

-- FeatherBlade (MeshKit): a flat vane facing -Z rising from its root pivot along +Y; used for foil wings.
local function blade(st, color, material, transparency)
	return mesh(st, "FeatherBlade", { material = material or Enum.Material.Neon, color = color, outline = false,
		transparency = transparency or 0, size = Vector3.one, cframe = PARK })
end

local function setBlade(h, root, outward, look, len, width, thick, transparency)
	setMesh(h, alongFrame(root, outward, look), Vector3.new(width, len, thick or 0.15), transparency)
end

-- BeamCylinder (MeshKit): a capped beam along +Y from its base pivot. setRod spans a -> b.
local function rod(st, color, material, transparency)
	return mesh(st, "BeamCylinder", { material = material or Enum.Material.Neon, color = color, outline = false,
		transparency = transparency or 0, size = Vector3.one, cframe = PARK })
end

local function setRod(h, a, b, width, transparency)
	if not h then
		return
	end
	local span = b - a
	local len = span.Magnitude
	if len < 0.05 then
		h:SetTransparency(1)
		h:PivotTo(PARK)
		return
	end
	setMesh(h, alongFrame(a, span, facingCamera(span:Cross(UP).Magnitude > 1e-3 and span:Cross(UP).Unit or Vector3.xAxis, a)),
		Vector3.new(width, len, width), transparency)
end

-- RingTorus (MeshKit): a torus about Y. Horizontal ring of radius r (to the tube centre) and tube height `tall`.
local function ring(st, color, material, transparency)
	return mesh(st, "RingTorus", { material = material or Enum.Material.Neon, color = color, outline = false,
		transparency = transparency or 0, size = Vector3.one, cframe = PARK })
end

local function setRing(h, centre, r, tall, transparency)
	setMesh(h, CFrame.new(centre), Vector3.new(2 * r, tall, 2 * r), transparency)
end

-- A floor ring in palette darks expanding r0 -> r1 over [t0, t1] and fading after `hold` (no bright floor disc).
local function darkRing(st, centre, r0, r1, t0, t1, hold, goldRim)
	local dark = ring(st, DARK, Enum.Material.SmoothPlastic, 0.3)
	local rim = if goldRim and st.quality == "Full" then ring(st, GOLD, Enum.Material.Neon, 0.3) else nil
	return function(t)
		if t < t0 then
			return true
		end
		local k = easeOut(window(t, t0, t1), 2)
		local fade = window(t, t1 + hold, t1 + hold + 0.35)
		local r = r0 + (r1 - r0) * k
		setRing(dark, centre + UP * 0.25, r, 0.35, 0.3 + 0.7 * fade)
		if rim then
			setRing(rim, centre + UP * 0.3, r, 0.12, 0.35 + 0.65 * fade)
		end
		stamp(st, "floorRing", r * (1 - fade))
		if fade >= 1 then
			free(st, dark)
			free(st, rim)
			return false
		end
		return true
	end
end

-- ── Gold silhouettes: the dragonfly burned on the air (M1 flashes, the Q's four exposures) ───────────────────
-- Built from pooled meshes: a gold abdomen rod, gold thorax and head balls, four slim wings (gold Neon plates; with
-- `fill`, a bottle-green fill in front of each plate on the camera side so the gold reads as line work).
local function newFly(st, fill, fillColor, fillMaterial)
	local fly = { abdomen = rod(st, GOLD), wings = {}, fills = {} }
	fly.thorax = own(st, "Ball", GOLD, Enum.Material.Neon, Vector3.one)
	fly.head = own(st, "Ball", GOLD, Enum.Material.Neon, Vector3.one)
	for i = 1, 4 do
		fly.wings[i] = blade(st, GOLD)
		if fill then
			fly.fills[i] = blade(st, fillColor or DARK, fillMaterial or Enum.Material.SmoothPlastic)
		end
	end
	return fly
end

-- Pose a silhouette: thorax at `pos`, body forward `fwd`, plane normal `nrm` (toward the viewer), wingspan `span`,
-- opacity `alpha`, wing raise `raise` (degrees, toward nrm), wing sweep `sweep` (degrees, fore forward / hind back).
local WING_SET = { { fore = true, side = 1 }, { fore = true, side = -1 }, { fore = false, side = 1 }, { fore = false, side = -1 } }
local function poseFly(fly, pos, fwd, nrm, span, alpha, raise, sweep)
	if not fly then
		return
	end
	local tr = 1 - clamp01(alpha)
	fwd = (fwd - nrm * fwd:Dot(nrm))
	fwd = if fwd.Magnitude > 1e-3 then fwd.Unit else nrm:Cross(Vector3.xAxis).Unit
	local right = fwd:Cross(nrm).Unit
	local S = span
	if tr >= 0.999 then
		setRod(fly.abdomen, pos, pos, 1, 1)
		setBox(fly.thorax, CFrame.new(pos), Vector3.one, 1)
		setBox(fly.head, CFrame.new(pos), Vector3.one, 1)
		for i = 1, 4 do
			setMesh(fly.wings[i], CFrame.new(pos), Vector3.one, 1)
			setMesh(fly.fills[i], CFrame.new(pos), Vector3.one, 1)
		end
		return
	end
	setRod(fly.abdomen, pos - fwd * 0.04 * S, pos - fwd * 0.6 * S, 0.06 * S, tr)
	setBox(fly.thorax, CFrame.new(pos), Vector3.one * 0.13 * S, tr)
	setBox(fly.head, CFrame.new(pos + fwd * 0.11 * S), Vector3.one * 0.09 * S, tr)
	local r = rad(raise or 0)
	for i, w in WING_SET do
		local sw = rad((if w.fore then 1 else -1) * (sweep or 10))
		local o = right * w.side * math.cos(sw) + fwd * math.sin(sw)
		o = (o * math.cos(r) + nrm * math.sin(r)).Unit
		local root = pos + fwd * (if w.fore then 0.03 else -0.07) * S + right * w.side * 0.04 * S
		local len = (if w.fore then 0.46 else 0.43) * S
		local width = (if w.fore then 0.095 else 0.115) * S
		local look = if w.side > 0 then nrm else -nrm
		setBlade(fly.wings[i], root - nrm * 0.06, o, look, len * 1.06, width * 1.35, 0.12, tr)
		if fly.fills[i] then
			setBlade(fly.fills[i], root + nrm * 0.1, o, look, len * 0.94, width * 0.8, 0.12, math.min(1, tr + 0.05))
		end
	end
end

-- ── Strobe trail: the last flash places of each caster (the finisher re-flares them) ─────────────────────────
local strobeTrail = {} -- "<userId>:<kind>" -> { { pos, fwd, at } }
local function trailKey(st)
	return tostring(st.userId) .. ":" .. tostring(st.kind)
end

local function pushTrail(st, pos, fwd, at)
	local key = trailKey(st)
	local list = strobeTrail[key] or {}
	strobeTrail[key] = list
	table.insert(list, { pos = pos, fwd = fwd, at = at })
	while #list > 4 do
		table.remove(list, 1)
	end
end

-- ── Hind wings (pet) and the foil fan (avatar): drawn for every cast ─────────────────────────────────────────
-- Hind wing raise for this frame, accumulated by the performance (degrees, + up), read by the hind-wing layer.
local function hindPose(st, raiseL, raiseR, w)
	if w <= 0.001 then
		return
	end
	if st.hindFrame ~= stats.frames then
		st.hindFrame = stats.frames
		st.hind = { hindWingL = 0, hindWingR = 0 }
	end
	st.hind.hindWingL += raiseL * math.min(w, 1.5)
	st.hind.hindWingR += raiseR * math.min(w, 1.5)
end

local function addHindWings(st)
	local wings = {}
	for name in HIND_WING do
		wings[name] = { vane = blade(st, GREEN), edge = if st.quality == "Full" then blade(st, GOLD) else nil }
	end
	addLayer(st, function(t)
		local model = st.model
		local rig = model and model.Parent and rigOf(model)
		local alive = t < st.tailUntil
		for name, cfg in HIND_WING do
			local w = wings[name]
			local parent = rig and rig.byName[cfg.parent]
			local fore = rig and rig.byName[cfg.fore]
			if not alive or not parent or not fore or rig.hidden then
				setMesh(w.vane, PARK, Vector3.one, 1)
				setMesh(w.edge, PARK, Vector3.one, 1)
				continue
			end
			local body = parent.pivot.CFrame
			local look = body.LookVector
			local right = body.RightVector
			local up = body.UpVector
			local raise = rad(((st.hindFrame == stats.frames and st.hind and st.hind[name]) or 0) + 4)
			local o = (right * cfg.side * math.cos(rad(14)) - look * math.sin(rad(14)))
			o = (o * math.cos(raise) + up * math.sin(raise)).Unit
			local n = (up * math.cos(raise) - right * cfg.side * math.sin(raise)).Unit
			local root = fore.pivot.Position - look * cfg.back
			local vlook = if cfg.side > 0 then n else -n
			local fade = window(t, st.tailUntil - 0.15, st.tailUntil)
			setBlade(w.vane, root, o, vlook, 5.0, 1.05, 0.1, 0.12 + 0.88 * fade)
			setBlade(w.edge, root - n * 0.05, o, vlook, 5.3, 1.35, 0.08, 0.2 + 0.8 * fade)
			stamp(st, "hindWings", 5 * (1 - fade))
		end
		return alive
	end)
end

-- The foil fan on the avatar's casting hand: four small foil blades (gold, green) fanned from the hand. `st.fan(t)`
-- (set by the move) returns spread (0..1+), flare (scale) and per-blade flick angles.
local function addFoilFan(st)
	local blades = {}
	for i = 1, 4 do
		blades[i] = blade(st, if i % 2 == 1 then GOLD else GREEN)
	end
	addLayer(st, function(t)
		local src = sourcePoint(st)
		local root = casterRoot(st)
		local visible = src and root and t >= st.windupAt and t < st.tailUntil
		local shape = visible and st.fan and st.fan(t) or nil
		for i, h in blades do
			if not shape then
				setMesh(h, PARK, Vector3.one, 1)
				continue
			end
			local a = rad((-48 + (i - 1) * 32) * (shape.spread or 1) + ((shape.flick and shape.flick[i]) or 0))
			local o = (UP * math.cos(a) + root.RightVector * math.sin(a)).Unit
			local len = 2.4 * (shape.flare or 1)
			local fade = window(t, st.tailUntil - 0.15, st.tailUntil)
			setBlade(h, src, o, -root.LookVector, len, len * 0.32, 0.1, math.max(shape.alpha or 0, fade))
		end
		stamp(st, "foilFan", if shape then (shape.flare or 1) else 0)
		return t < st.tailUntil
	end)
end

local function addCommon(st)
	if st.kind == "pet" then
		addHindWings(st)
	else
		addFoilFan(st)
	end
end

-- Fore and hind pairs beating against each other at `hz` with amplitude `amp` (degrees), weight w.
local function buzz(st, motion, t, hz, amp, w)
	local s = math.sin(t * hz * math.pi * 2)
	spread(motion, 0, amp * s, w)
	hindPose(st, -amp * s, -amp * s, w)
end

local function sweepDur(st, i, default)
	local p = st.parts[i]
	local s = type(p) == "table" and p.sweep
	return if type(s) == "table" and type(s.duration) == "number" then s.duration else default
end

local function partFp(st, i)
	local fp = st.footprint or {}
	return (fp.parts and fp.parts[i]) or fp
end

local function vec(v, fallback)
	return if typeof(v) == "Vector3" then v else fallback
end

-- M1 · Wing spark (BLINK). Four flashes: each beat the caster blinks past the target (server Blink, alternating sides)
-- and, seen only on the flash, cuts one thin foil wing-cut through the target; a gold silhouette of the dragonfly stays
-- where it was seen. Beats 1-2: diagonal cuts across the fan (rising right / left), 10-11 tall; beat 3: a tall level
-- arch racing back down the short lane; finisher: four blades crossed as a star 14 tall on the target while the string's
-- earlier silhouettes flare again. Lead ruling 2 Dec 09:55: each beat's cut and silhouette sit to a different side on
-- screen (M1_SIDE, camera right) inside that beat's footprint, so the four places read apart from the follow camera.
local M1_SIDE = { 5, -6, 3, 0 } -- studs to the camera's right
local M1_TILT = { 35, -35, 0 } -- degrees the cut's chord rises
local M1_CHORD = { 10.6, 11.7, 11 }
local M1_DEPTH = { 4.8, 5.3, 10 } -- beat 3: a tall arch (10) over the 13.6-wide lane
local M1_SIL_SPAN = 8

-- Clamp a point into the beat's footprint (fan or lane from `origin` along `dir`), `margin` studs inside.
local function insideShape(fp, origin, dir, right, p, margin)
	local rel = flat(p - origin)
	local along = rel:Dot(dir)
	local across = rel:Dot(right)
	if fp.kind == "lane" then
		local half = (fp.width or 13.6) * 0.5 - margin
		along = math.clamp(along, margin, (fp.length or 42) - margin)
		across = math.clamp(across, -half, half)
	elseif fp.kind == "fan" then
		local radius = fp.radius or 24
		along = math.clamp(along, margin, radius - margin)
		local half = along * math.tan(rad((fp.angle or 120) * 0.5)) - margin
		across = math.clamp(across, -math.max(0, half), math.max(0, half))
	end
	return origin + dir * along + right * across + UP * (p.Y - origin.Y)
end

-- Strobe (pet): hidden over the wind-up, seen from the blink landing through the cut, hidden again after it.
local function strobePerform(st, landAt, keepAfter)
	local whip = if (st.beat or 1) % 2 == 1 then 22 else -22
	-- Batch rig review (L16 S6): the equipped skin is seen cocking its wings at the take-off spot through the wind-up
	-- and vanishes only when the server blink departs (movement.start), so the wind-up reads into the release.
	local mv = st.kit and st.kit.movement
	local departAt = math.min((type(mv) == "table" and mv.start) or st.releaseAt, landAt)
	st.perform = function(t, motion)
		local seen = t >= landAt - 0.01 and (keepAfter or t <= st.contactAt + 0.12)
		if t < departAt then
			local c = smooth(window(t, st.windupAt or (departAt - 0.15), departAt))
			spread(motion, -12, 38, c) -- the four wings cock up and back
			hindPose(st, 24, 24, c)
			pose(motion, "abdomen", rot(12, 0, 0), c) -- the abdomen lifts before it whips down on the landing
			pose(motion, "head", rot(-8, 0, 0), c)
			legsTuck(motion, 1)
			return
		end
		if not seen and t < st.tailUntil then
			motion.hidden = true
		end
		local k = envelope(t, landAt - 0.01, st.tailUntil, 0.02, 0.18)
		spread(motion, 10, 28, k)
		hindPose(st, -26, -26, k)
		pose(motion, "abdomen", rot(-22, whip, 0), k)
		pose(motion, "head", rot(-14, 0, 0), k)
		pose(motion, "spine", rot(-6, whip * 0.3, 0), k)
		legsTuck(motion, 1)
	end
	st.fan = function(t)
		local k = envelope(t, st.windupAt, st.tailUntil, 0.06, 0.15)
		local s = envelope(t, landAt - 0.03, st.contactAt + 0.12, 0.03, 0.1)
		return { spread = 0.5 + 0.7 * s, flare = 0.8 + 0.5 * s, alpha = 1 - k }
	end
end

-- The flash: the burst at the landing and the gold silhouette left there (offset to its side on screen).
local function strobeFlash(st, origin, dir, right, landAt, fp)
	local beat = math.clamp(st.beat or 1, 1, 4)
	local camR = cameraRight()
	local spot = insideShape(fp, origin, dir, right, origin + dir * 3.5 + camR * M1_SIDE[beat] + UP * 3.5, 1.2)
	if fp.kind == "disc" then
		spot = origin + camR * M1_SIDE[beat] + UP * 3.5 -- finisher: the disc on the target holds the landing point
	end
	local fwd = (dir + camR * 0.35 * (if beat % 2 == 1 then 1 else -1)).Unit
	local fly = newFly(st, st.quality == "Full")
	local flashed = false
	pushTrail(st, spot, fwd, landAt)
	addLayer(st, function(t)
		if t < landAt - 0.01 then
			poseFly(fly, spot, fwd, UP, M1_SIL_SPAN, 0, 0, 10)
			return true
		end
		local fade = window(t, st.contactAt + 0.08, st.tailUntil)
		poseFly(fly, spot, fwd, facingCamera(UP, spot), M1_SIL_SPAN, 1 - fade, 6, 10)
		stamp(st, "silhouette", 1 - fade)
		if not flashed then
			flashed = true
			cue("StrobeFlash", st, spot)
			exposure(st, spot + UP * 1.5, if st.quality == "Full" then 9 else 7, 0.45)
		end
		return t < st.tailUntil
	end)
end

-- Law 10 floor front for a fan or lane beat: a dark crescent (fan) or strip (lane) reaching the footprint edge by contact.
local function beatFront(st, origin, dir, fp, startAt)
	if fp.kind == "lane" then
		local strip = own(st, "Block", DARK, Enum.Material.SmoothPlastic)
		local length = fp.length or 42
		local width = (fp.width or 13.6) * 0.96
		addLayer(st, function(t)
			if t < startAt then
				return true
			end
			local k = window(t, startAt, st.contactAt)
			local fade = window(t, st.contactAt + 0.1, st.tailUntil)
			local len = math.max(0.5, length * k)
			setBox(strip, CFrame.lookAlong(origin + dir * len * 0.5 + UP * 0.12, dir), Vector3.new(width, 0.08, len), 0.3 + 0.7 * fade)
			stamp(st, "front", len * (1 - fade))
			return t < st.tailUntil
		end)
		return
	end
	-- gate1: a CrescentThin front overshot the fan by 12.9 studs; now a dark arc of short tangent slabs held inside
	-- the fan (radius - 0.6, 3 degrees in from each side).
	local radius = fp.radius or 24
	local half = rad((fp.angle or 120) * 0.5) - rad(3)
	local right = rightOf(dir)
	local NSEG = 9
	local segs = {}
	for k = 1, NSEG do
		segs[k] = own(st, "Block", DARK, Enum.Material.SmoothPlastic)
	end
	addLayer(st, function(t)
		if t < startAt then
			return true
		end
		local k = window(t, startAt, st.contactAt)
		local r = math.max(2, (radius - 0.6) * easeOut(k, 2))
		local fade = window(t, st.contactAt + 0.1, st.contactAt + 0.3)
		local len = r * (2 * half / NSEG) * 0.96
		for j, seg in segs do
			local th = -half + (j - 0.5) * (2 * half / NSEG)
			local radial = dir * math.cos(th) + right * math.sin(th)
			local tangent = radial:Cross(UP).Unit
			setBox(seg, CFrame.lookAlong(origin + radial * (r - 0.35) + UP * 0.2, tangent), Vector3.new(0.7, 0.08, len), 0.3 + 0.7 * fade)
		end
		stamp(st, "front", r * (1 - fade))
		return t < st.tailUntil
	end)
end

local function beatCut(st)
	local beat = math.clamp(st.beat or 1, 1, 3)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local mv = st.kit.movement
	local startAt = (type(mv) == "table" and mv.start) or st.releaseAt
	local landAt = (type(mv) == "table" and mv.finish) or st.releaseAt
	local camR = cameraRight()
	local full = st.quality == "Full"
	strobePerform(st, landAt, false)
	strobeFlash(st, origin, dir, right, landAt, fp)
	beatFront(st, origin, dir, fp, startAt)
	local hot = cut(st, if beat == 2 then GREEN else GOLD)
	local core = cut(st, CORE)
	local haze = if full then cut(st, DARK, Enum.Material.SmoothPlastic, 0.45) else nil
	local tilt = rad(M1_TILT[beat])
	local along = (camR * math.cos(tilt) + UP * math.sin(tilt)).Unit
	local bulge = (UP * math.cos(tilt) - camR * math.sin(tilt)).Unit
	local chord, depth = M1_CHORD[beat], M1_DEPTH[beat]
	local height = chord * math.abs(math.sin(tilt)) + depth * math.cos(tilt)
	local laneLen = fp.length or 42
	local hit = false
	local lastGlitter = 0
	addLayer(st, function(t)
		if t < landAt - 0.01 then
			return true
		end
		local open = easeOut(window(t, landAt - 0.01, st.contactAt + 0.02), 2)
		local fade = window(t, st.contactAt + 0.1, st.tailUntil)
		-- beat 3 races back down the lane through the target; beats 1-2 slash on the spot (a short travel along the chord)
		local d = if fp.kind == "lane" then 4 + (laneLen - 9) * easeOut(window(t, landAt, st.contactAt + 0.12), 1.6) else 9
		local base = insideShape(fp, origin, dir, right, origin + dir * d + camR * M1_SIDE[beat], chord * 0.5 + 0.6)
		local centre = base + UP * (1 + height * 0.5) + along * (open - 0.5) * 2.5
		local n = facingCamera(along:Cross(bulge).Unit, centre)
		local c = chord * (0.35 + 0.65 * open)
		setCut(hot, centre, along, bulge, c, depth * (0.4 + 0.6 * open), 0.42, 0.05 + 0.95 * fade ^ 1.4)
		setCut(core, centre + n * 0.25, along, bulge, c * 0.92, depth * 0.55 * (0.4 + 0.6 * open), 0.22, math.min(1, 0.02 + fade * 1.5))
		setCut(haze, centre - n * 0.45, along, bulge, c * 1.12, depth * 1.15, 0.6, 0.45 + 0.55 * fade)
		stamp(st, "wingCut", height * open * (1 - fade))
		if not hit and t >= st.contactAt then
			hit = true
			cue("WingCut", st, centre)
			burst(st, "Impact", "ImpactFlash", { at = cameraFacing(centre), size = 8, lifetime = 0.2, color = TINT_GOLD })
		end
		if t - lastGlitter > (if full then 0.08 else 0.16) and t < st.contactAt + 0.16 then
			lastGlitter = t
			glitter(st, centre - along * c * 0.4, height * 0.9, 0.5, if beat == 2 then TINT else TINT_GOLD)
		end
		return t < st.tailUntil
	end)
end

local function finisherStar(st)
	local _, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local target = vec(fp.origin, st.origin or Vector3.zero)
	local radius = fp.radius or 13.6
	local mv = st.kit.movement
	local landAt = (type(mv) == "table" and mv.finish) or st.releaseAt
	local landing = (type(mv) == "table" and vec(mv.to, nil)) or target
	local full = st.quality == "Full"
	strobePerform(st, landAt, true)
	strobeFlash(st, landing, dir, right, landAt, fp)
	addLayer(st, darkRing(st, target, 2, radius, landAt - 0.02, st.contactAt, 0.25, true))
	-- the string's earlier flashes flare again (pushTrail kept them; this beat's own entry is the last one)
	local earlier = {}
	local list = strobeTrail[trailKey(st)] or {}
	for i = 1, #list - 1 do
		local e = list[i]
		if landAt - e.at < 1.8 and #earlier < (if full then 3 else 1) then
			table.insert(earlier, { e = e, fly = newFly(st, false) })
		end
	end
	local blades = {}
	for i = 1, 4 do
		blades[i] = { hot = cut(st, if i % 2 == 1 then GOLD else GREEN), core = if full or i <= 2 then cut(st, CORE) else nil,
			haze = if full then cut(st, DARK, Enum.Material.SmoothPlastic, 0.45) else nil }
	end
	local light = castLight(st, GOLD, 18)
	local hit = false
	addLayer(st, function(t)
		if t < landAt - 0.01 then
			return true
		end
		local open = easeOut(window(t, landAt - 0.01, st.contactAt + 0.03), 2)
		local fly = window(t, st.contactAt + 0.12, st.tailUntil)
		local fade = window(t, st.contactAt + 0.16, st.tailUntil)
		local centre = target + UP * 8
		local camR = cameraRight()
		local n = facingCamera(unitFlat(cameraPos() - centre), centre)
		for i, b in blades do
			local a = rad(22.5 + (i - 1) * 45)
			local along = (camR * math.cos(a) + UP * math.sin(a)).Unit
			local bulge = n:Cross(along).Unit
			local c = 13 * (0.3 + 0.7 * open)
			local out = along * (if i % 2 == 1 then 1 else -1) * 3 * fly
			setCut(b.hot, centre + out, along, bulge, c, 3.2, 0.5, 0.03 + 0.97 * fade ^ 1.3)
			setCut(b.core, centre + out + n * 0.3, along, bulge, c * 0.9, 1.6, 0.25, math.min(1, 0.02 + fade * 1.4))
			setCut(b.haze, centre + out - n * 0.5, along, bulge, c * 1.1, 4.2, 0.6, 0.45 + 0.55 * fade)
		end
		stamp(st, "star", 13 * open * (1 - fade))
		local flare = envelope(t, st.contactAt - 0.02, st.contactAt + 0.35, 0.03, 0.3)
		for _, e in earlier do
			poseFly(e.fly, e.e.pos, e.e.fwd, facingCamera(UP, e.e.pos), M1_SIL_SPAN, flare, 6, 10)
		end
		moveLight(light, centre, 3 * envelope(t, st.contactAt - 0.02, st.contactAt + 0.3, 0.02, 0.25))
		if not hit and t >= st.contactAt then
			hit = true
			cue("StarCut", st, centre)
			exposure(st, centre, if full then 16 else 12, 0.55)
			glitter(st, centre, 14, 0.8, TINT_GOLD)
			burst(st, "Impact", "ImpactFlash", { at = cameraFacing(centre), size = 12, lifetime = 0.22, color = TINT_GOLD })
		end
		return t < st.tailUntil
	end)
end

function Moves.M1(st)
	addCommon(st)
	if st.finisher or (st.beat or 1) >= 4 then
		finisherStar(st)
	else
		beatCut(st)
	end
end

-- E · Four-wing relay (BARRAGE, MULTI: four L-L lanes sweeping at 0 / 0.12 / 0.24 / 0.36 + the lock D-S on the target).
-- Rework r1 (lead return 2 Dec 13:00: the across-lane slat screens read as a yellow ladder in front of the caster):
-- each wing in turn fires its own flat beam down the lane: a flat blade of light 20 tall and 16-18 long, turned 30-38
-- degrees off the lane axis (alternate wings turn opposite ways), so the follow camera sees each one three-quarter,
-- never face-on (the ladder) nor end-on (a wall). Each blade is drawn as vertical bars at its own pitch between a top
-- and a bottom rail, in its own foil tint, and its leading end is a white-hot head on the part's server sweep front
-- (law 10, with a palette-dark floor strip from the caster to the head). A ribbon of light joins it to its wing. Where
-- the crossed blades overlap in view their bars beat into interference (moire) bands. Then two gratings cross over the
-- target into a moire rosette 26 tall that flashes and bursts (Tier 2 second set piece, part 5).
local E_COLOR = { GOLD, GREEN, CHAMPAGNE, BRONZE }
local E_TINT = { TINT_GOLD, TINT, TINT_CHAMP, TINT_BRONZE }
local E_WING = { "wingR", "wingL", "hindWingR", "hindWingL" }
local E_X = { 2.5, -2.5, 5, -5 } -- lateral offset of each blade's head (studs to the lane's right)
local E_YAW = { 32, -32, 26, -26 } -- degrees each blade turns off the lane axis (its back end swings across the lane)
local E_LEN = { 22, 22, 20, 20 }
local E_PITCH = { Full = { 1.5, 1.7, 1.9, 2.1 }, Reduced = { 3.0, 3.4, 3.8, 4.2 } }
local E_D0 = 5 -- studs: no part of a blade nearer the caster than this (never over the camera)
local E_TALL = 20

local function wingPoint(st, i)
	if st.kind == "pet" then
		local rig = st.model and st.model.Parent and rigOf(st.model)
		if rig then
			local name = E_WING[i]
			local g = rig.byName[CHANNEL[name] or ""]
			if g then
				return g.pivot.Position
			end
			local cfg = HIND_WING[name]
			local body = cfg and rig.byName[cfg.parent]
			local fore = cfg and rig.byName[cfg.fore]
			if body and fore then
				return fore.pivot.Position - body.pivot.CFrame.LookVector * cfg.back
			end
		end
	end
	return sourcePoint(st)
end

function Moves.E(st)
	addCommon(st)
	local full = st.quality == "Full"
	local beams = {}
	for i = 1, 4 do
		local lane = partFp(st, i)
		local b = {
			origin = vec(lane.origin, st.origin or Vector3.zero),
			dir = if typeof(lane.direction) == "Vector3" then unitFlat(lane.direction, st.direction) else st.direction,
			length = lane.length or 95,
			at = partAt(st, i),
			dur = sweepDur(st, i, 0.3),
			bars = {},
		}
		b.right = rightOf(b.dir)
		local y = rad(E_YAW[i])
		b.axis = (b.dir * math.cos(y) + b.right * math.sin(y)).Unit -- the blade's long axis (toward its head)
		b.face = b.axis:Cross(UP).Unit -- the blade's face normal (a bar's look direction)
		local pitch = (E_PITCH[st.quality] or E_PITCH.Full)[i]
		for j = 1, math.floor(E_LEN[i] / pitch) do
			table.insert(b.bars, { back = (j - 0.5) * pitch, w = pitch * 0.5, p = own(st, "Block", E_COLOR[i], Enum.Material.Neon, nil, "pane") })
		end
		b.head = own(st, "Block", CORE, Enum.Material.Neon, nil, "pane")
		b.glow = if full then own(st, "Block", E_COLOR[i], Enum.Material.Neon, nil, "pane") else nil
		b.floor = own(st, "Block", DARK, Enum.Material.SmoothPlastic)
		b.back = own(st, "Block", DARK, Enum.Material.SmoothPlastic, nil, "pane") -- r1c: the blade's bottle-green pane (its dark value)
		b.rails = { rod(st, E_COLOR[i]), if full then rod(st, E_COLOR[i]) else nil }
		beams[i] = b
	end
	local lockFp = partFp(st, 5)
	local lockAt = partAt(st, 5)
	local T = vec(lockFp.origin, beams[1].origin + beams[1].dir * 40)
	local lockR = lockFp.radius or 16
	local light = castLight(st, GREEN, 30)

	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.55, 0.4)
		local hold = load + strike
		lift(motion, 3, hold)
		pose(motion, "spine", rot(-8, 0, 0), hold)
		pose(motion, "abdomen", rot(-22, 0, 0), hold)
		pose(motion, "head", rot(-6, 0, 0), hold)
		legsTuck(motion, 1)
		buzz(st, motion, t, 9, 18, load)
		for i, name in E_WING do
			local w = envelope(t, beams[i].at - 0.1, beams[i].at + 0.16, 0.08, 0.12)
			if HIND_WING[name] then
				hindPose(st, if name == "hindWingL" then 55 else 0, if name == "hindWingR" then 55 else 0, w)
			else
				local s = if name == "wingR" then 1 else -1
				pose(motion, name, rot(0, 35 * s, 30 * s), w)
			end
		end
	end
	st.fan = function(t)
		local flick = {}
		for i = 1, 4 do
			flick[i] = 40 * envelope(t, beams[i].at - 0.08, beams[i].at + 0.15, 0.06, 0.12) * (if i % 2 == 1 then 1 else -1)
		end
		local k = envelope(t, st.windupAt, lockAt + 0.3, 0.2, 0.25)
		return { spread = 0.6 + 0.6 * k, flare = 0.9 + 0.4 * k, flick = flick, alpha = 1 - k }
	end

	-- The four blades and their ribbons from the wings.
	for i, b in beams do
		local launched, ribbon, a0, a1 = false, nil, nil, nil
		local lastGlitter = 0
		local L = E_LEN[i]
		local depth = L * math.cos(rad(E_YAW[i]))
		local function along(p)
			return (p - b.origin):Dot(b.dir)
		end
		addLayer(st, function(t)
			-- r1b burst 0.15 s: every blade stands dim at its start from the release; each fires on its part
			local appear = math.max(0.45 * window(t, st.releaseAt - 0.03, st.releaseAt + 0.02), window(t, b.at - 0.04, b.at + 0.01))
			local k = window(t, b.at, b.at + b.dur)
			local fade = window(t, b.at + b.dur, b.at + b.dur + 0.2)
			local alpha = appear * (1 - fade)
			local tr = 0.04 + 0.96 * (1 - alpha)
			-- the head rides the sweep front from E_D0 + the blade's depth to the lane's end
			local d = E_D0 + depth + (b.length - E_D0 - depth) * k
			local head = b.origin + b.dir * d + b.right * E_X[i]
			local grow = 0.85 + 0.15 * smooth(window(k, 0, 0.2))
			local h = E_TALL * grow
			for _, bar in b.bars do
				local pos = head - b.axis * bar.back
				if alpha <= 0.01 or along(pos) < E_D0 then
					setBox(bar.p, PARK, Vector3.one, 1)
					continue
				end
				local hot = 1 - clamp01(bar.back / (L * 0.45))
				if bar.p then
					bar.p.Color = E_COLOR[i]:Lerp(CORE, 0.6 * hot)
				end
				setBox(bar.p, CFrame.lookAlong(pos + UP * (0.8 + h * 0.5), b.face), Vector3.new(bar.w, h, 0.25), tr)
			end
			local hh = 24 * grow
			setBox(b.head, CFrame.lookAlong(head + UP * (0.8 + hh * 0.5), b.face), Vector3.new(1.4, hh, 0.35), if alpha <= 0.01 then 1 else 0.02 + 0.98 * (1 - alpha))
			setBox(b.glow, CFrame.lookAlong(head - b.axis * 0.9 + UP * (0.8 + hh * 0.5), b.face), Vector3.new(2.4, hh + 1, 0.3), if alpha <= 0.01 then 1 else 0.35 + 0.65 * (1 - alpha))
			-- rails: the blade's top and bottom edges (cut at E_D0 near the caster)
			local back = math.min(L, math.max(0.5, (d - E_D0) / math.max(0.2, b.axis:Dot(b.dir))))
			local tail = head - b.axis * back
			setBox(b.back, CFrame.lookAlong(head - b.axis * back * 0.5 + UP * (0.8 + h * 0.5) - b.face * 0.2, b.face), Vector3.new(back, h, 0.12),
				if alpha <= 0.01 then 1 else 0.45 + 0.55 * (1 - alpha))
			setRod(b.rails[1], tail + UP * (0.8 + h), head + UP * (0.8 + h), 0.45, if alpha <= 0.01 then 1 else tr)
			setRod(b.rails[2], tail + UP * 0.8, head + UP * 0.8, 0.45, if alpha <= 0.01 then 1 else tr)
			-- law 10: a palette-dark floor strip from the caster's side of the lane to the head
			local start = b.origin + b.dir * E_D0 + b.right * E_X[i]
			setBox(b.floor, CFrame.lookAlong(start:Lerp(head, 0.5) + UP * 0.12, b.dir), Vector3.new(3, 0.08, math.max(0.5, d - E_D0)),
				if alpha <= 0.01 then 1 else 0.25 + 0.75 * (1 - alpha))
			stamp(st, "beam" .. i, hh * alpha)
			if t >= b.at - 0.04 and not launched then
				launched = true
				cue("WingBeam", st, head)
				local src = wingPoint(st, i)
				if src then
					exposure(st, src, if full then 9 else 7, 0.35, E_TINT[i])
					a0, a1 = attachment(st, src), attachment(st, tail + UP * 8)
					ribbon = beam(st, "Energy", "BeamStrip", a0, a1, { width = 3, duration = b.dur + 0.25, color = E_TINT[i] })
				end
			end
			if a0 and a1 and alpha > 0 then
				local src = wingPoint(st, i)
				if src then
					a0.WorldPosition = src
				end
				a1.WorldPosition = tail + UP * (0.8 + h * 0.5)
			end
			if ribbon and fade >= 1 then
				stopFlip(ribbon)
				ribbon = nil
			end
			if alpha > 0 and t - lastGlitter > (if full then 0.08 else 0.16) then
				lastGlitter = t
				glitter(st, head + UP * 11 - b.axis * L * 0.4, 14, 0.5, E_TINT[i])
			end
			if alpha > 0 then
				moveLight(light, head + UP * 10, 1.6 * alpha)
			end
			return t < b.at + b.dur + 0.25
		end)
	end

	-- The lock: two gratings crossed at +-14 degrees over the target, a moire rosette 26 tall that flashes and bursts.
	local gratings = {}
	for g = 1, 2 do
		local slats = {}
		for j = 1, (if full then 9 else 4) do
			slats[j] = own(st, "Block", if g == 1 then GOLD else GREEN, Enum.Material.Neon, nil, "pane")
		end
		gratings[g] = { roll = rad(if g == 1 then 14 else -14), slats = slats }
	end
	addLayer(st, darkRing(st, T, 3, lockR, lockAt - 0.12, lockAt, 0.45, true))
	local flashed = false
	addLayer(st, function(t)
		if t < lockAt - 0.2 then
			return true
		end
		local come = easeOut(window(t, lockAt - 0.2, lockAt), 2)
		local blow = window(t, lockAt + 0.08, st.tailUntil)
		local fade = window(t, lockAt + 0.15, st.tailUntil)
		local toCam = towardCamera(T)
		local across = UP:Cross(toCam).Unit
		local white = envelope(t, lockAt - 0.02, lockAt + 0.12, 0.02, 0.08)
		for g, gr in gratings do
			local ax = (across * math.cos(gr.roll) + UP * math.sin(gr.roll)).Unit
			local up = (UP * math.cos(gr.roll) - across * math.sin(gr.roll)).Unit
			local n = #gr.slats
			for j, p in gr.slats do
				local y = -12 + (j - 1) * (24 / math.max(1, n - 1))
				local spreadOut = ax * (if j % 2 == 1 then 1 else -1) * 9 * blow + up * y * 0.3 * blow
				local centre = T + UP * 14 + up * y + spreadOut
				if p then
					p.Color = (if g == 1 then GOLD else GREEN):Lerp(WHITE, white * 0.8)
				end
				setBox(p, CFrame.fromMatrix(centre, ax, up, ax:Cross(up)), Vector3.new(18 * (0.25 + 0.75 * come), 0.5, 0.3), 0.04 + 0.96 * fade ^ 1.2)
			end
		end
		stamp(st, "lock", 26 * come * (1 - fade))
		moveLight(light, T + UP * 12, 5 * envelope(t, lockAt - 0.02, lockAt + 0.3, 0.02, 0.25))
		if not flashed and t >= lockAt then
			flashed = true
			cue("MoireLock", st, T)
			splash(st, T + UP * 10, if full then 36 else 26, 0.9, TINT)
			exposure(st, T + UP * 14, if full then 30 else 22, 0.55)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(T + UP * 0.2), size = lockR * 2.1, lifetime = 0.5, color = TINT_FLOOR })
		end
		return t < st.tailUntil
	end)
end

-- F · Hover fringe (TOTEM, D-S at the caster; Burn 3 s, ticks every 0.5 s). Rework r1 (lead return 2 Dec 13:00: the
-- stacked hoops read end-on as a totem): it hovers in place, the hovering dragonfly is the vertical element (the pet
-- itself on its own casts; a gold dragonfly with a lit bottle-green body on avatar casts) on a thin gold interference
-- axis from the floor, and interference fringes ripple out along the floor as bright (gold / green) and palette-dark
-- rings, a packet on every Burn tick, for the Burn's 3 s. Nothing stands but the axis and the dragonfly.
local F_PET_LIFT = 11 -- studs the pet rises to hover at the axis top
local F_TOP = 12.5 -- studs: the axis top, where the dragonfly hovers

function Moves.F(st)
	addCommon(st)
	local fp = st.footprint or {}
	local C = vec(fp.origin, st.origin or Vector3.zero)
	local R = fp.radius or 16
	local full = st.quality == "Full"
	local endAt = st.contactAt + 3.0
	local ticks = {}
	for k = 0, 6 do
		ticks[k + 1] = st.contactAt + 0.5 * k
	end
	local axis = { rod(st, GOLD), rod(st, CORE) }
	local fly = if st.kind ~= "pet" then newFly(st, true, BOTTLE, Enum.Material.Neon) else nil
	local light = castLight(st, GREEN, 20)

	st.perform = function(t, motion)
		local up = smooth(window(t, st.windupAt, st.contactAt)) * (1 - smooth(window(t, endAt - 0.3, endAt + 0.1)))
		lift(motion, F_PET_LIFT + 0.4 * math.sin(t * 5), up)
		buzz(st, motion, t, 12, 24, up)
		legsTuck(motion, up)
		pose(motion, "abdomen", rot(-12, 0, 0), up)
		pose(motion, "head", rot(-10, 0, 0), up)
	end
	st.fan = function(t)
		local k = envelope(t, st.windupAt, endAt, 0.15, 0.3)
		return { spread = 1.2 * k, flare = 1 + 0.3 * k, flick = { 15 * math.sin(t * 12), -15 * math.sin(t * 12), 15 * math.sin(t * 12), -15 * math.sin(t * 12) }, alpha = 1 - k }
	end

	-- The hover: the axis rises from the floor over the wind-up (the anticipation) to the hovering dragonfly.
	local started = false
	addLayer(st, function(t)
		local a = smooth(window(t, st.windupAt + 0.2, st.contactAt)) * (1 - smooth(window(t, endAt - 0.3, endAt)))
		local pulse = 0
		for _, tk in ticks do
			pulse = math.max(pulse, envelope(t, tk, tk + 0.25, 0.03, 0.2))
		end
		local bob = 0.4 * math.sin(t * 5)
		local top = C + UP * (F_TOP * a + bob)
		setRod(axis[1], C + UP * 0.1, top, 0.45 + 0.35 * pulse, if a <= 0.01 then 1 else 0.05)
		setRod(axis[2], C + UP * 0.1, top, 0.2, if a <= 0.01 then 1 else math.min(1, 0.02 + 0.5 * (1 - pulse)))
		if fly then
			local toCam = unitFlat(cameraPos() - top, -Vector3.zAxis)
			local nrm = (UP * 0.75 + toCam * 0.66).Unit
			poseFly(fly, top + UP * 0.6, -toCam, nrm, 10, a, 22 * math.sin(t * 38), 12)
		end
		moveLight(light, top, a * (0.8 + 1.6 * pulse))
		stamp(st, "hover", (F_TOP + 1) * a)
		if a > 0 and not started then
			started = true
			cue("HoverFringe", st, C)
			exposure(st, top, if full then 9 else 7, 0.45, TINT)
			shimmer(st, C + UP * 5, if full then 14 else 11, endAt - t)
		end
		return t < endAt + 0.05
	end)

	-- The floor fringes: a packet of bright and dark rings per Burn tick (the first reaches the disc edge at contact,
	-- law 10). Bright rings are thin Neon RingWall lines (no bright floor disc); dark rings are palette-dark bands.
	local packet = if full then 4 else 2
	for k, tk in ticks do
		local first = k == 1
		local t0 = if first then tk - 0.15 else tk
		local t1 = if first then tk else tk + 0.85
		local rings, emitted = nil, false
		addLayer(st, function(t)
			if t < t0 then
				return true
			end
			if not rings then
				rings = {}
				for j = 1, packet do
					if j % 2 == 1 then
						local color = if (k + (j - 1) / 2) % 2 == 1 then GOLD else GREEN
						rings[j] = mesh(st, "RingWall", { material = Enum.Material.Neon, color = color, outline = false,
							transparency = 0.2, size = Vector3.one, cframe = PARK })
					else
						rings[j] = ring(st, DARK, Enum.Material.SmoothPlastic, 0.2)
					end
				end
			end
			local e = easeOut(window(t, t0, t1), 1.6)
			local r = 2 + (R - 2) * e
			local fade = if first then window(t, t1 + 0.2, t1 + 0.5) else window(t, t1 - 0.25, t1 + 0.1)
			for j, h in rings do
				local rj = math.max(1, r - (j - 1) * 1.5)
				if j % 2 == 1 then
					setMesh(h, CFrame.new(C + UP * 0.12), Vector3.new(2 * rj, 0.35, 2 * rj), 0.15 + 0.85 * math.max(fade, 0.45 * e))
				else
					setRing(h, C + UP * 0.2, rj, 0.12, 0.2 + 0.8 * fade)
				end
			end
			stamp(st, "fringe", r * (1 - fade))
			if not emitted and full then
				emitted = true
				glitter(st, C + UP * 1.5, 14, 0.7, TINT)
			end
			if fade >= 1 then
				for _, h in rings do
					free(st, h)
				end
				return false
			end
			return true
		end)
	end
end

-- R · Beat offset (WAVE, MULTI: two F-M fronts; A at 0 sweeping 0.45, B at 0.1 sweeping 0.35). Rework r1 (lead return
-- 2 Dec 13:00: the standing cyan panels repeated other batch 4 Rs and sat in the taken cyan family): front and hind
-- wings clap; wave A (gold, the front wings) and wave B (green, the hind wings) leave as low fronts of light on and
-- just above the floor, each with a white-hot crest, riding their server sweep fronts. Between them the beat pattern
-- travels the fan as interference bars: arcs alternating bright (gold, green) and palette-dark, the bright bars pulsing
-- in height and heat faster as B closes on A, with thin gold sparks jumping from the bars at the beat maxima. Where B
-- meets A at the fan's edge the bars flare and the sparks leap to full height.
function Moves.R(st)
	addCommon(st)
	local origin, dir, right = frameOf(st)
	local p1 = partFp(st, 1)
	local Rr = p1.radius or 32
	local half = rad((p1.angle or 140) * 0.5)
	local full = st.quality == "Full"
	local N = if full then 10 else 7 -- segments per arc
	local M = if full then 5 else 3 -- interference bars from behind B out to A
	local S = if full then 7 else 4 -- sparks
	local walls = {
		{ at = partAt(st, 1), dur = sweepDur(st, 1, 0.45), color = GOLD, segs = {}, cores = {} },
		{ at = partAt(st, 2), dur = sweepDur(st, 2, 0.35), color = GREEN, segs = {}, cores = {} },
	}
	for w, wall in walls do
		for k = 1, N do
			wall.segs[k] = own(st, "Block", wall.color, Enum.Material.Neon, nil, "pane")
			wall.cores[k] = if w == 1 then own(st, "Block", CORE, Enum.Material.Neon, nil, "pane") else nil
		end
	end
	local bars = {}
	for m = 1, M do
		local dark = m % 2 == 0
		local b = { dark = dark, segs = {}, color = if dark then DARK elseif m % 4 == 1 then GOLD else GREEN }
		for k = 1, N do
			b.segs[k] = own(st, "Block", b.color, if dark then Enum.Material.SmoothPlastic else Enum.Material.Neon, nil, if dark then nil else "pane")
		end
		bars[m] = b
	end
	local shade = {} -- a palette-dark fan on the floor from the caster out to the leading front (the dark value)
	for k = 1, N do
		shade[k] = own(st, "Block", DARK, Enum.Material.SmoothPlastic)
	end
	local sparks = {}
	for k = 1, S do
		sparks[k] = { rod = rod(st, GOLD), ang = -half * 0.8 + (k - 1) * (2 * half * 0.8 / math.max(1, S - 1)) }
	end
	local meetAt = math.max(walls[1].at + walls[1].dur, walls[2].at + walls[2].dur)
	local R0 = 2.5
	local function radiusOf(wall, t)
		return R0 + (Rr - R0) * window(t, wall.at, wall.at + wall.dur)
	end
	local gap0 = math.max(4, radiusOf(walls[1], walls[2].at) - R0)
	local light = castLight(st, GOLD, 26)
	-- one arc segment k of N at radius r: `depth` radially, `h` tall from `y0` over the floor
	local function arcSeg(p, r, k, depth, h, y0, tr)
		if not p then
			return
		end
		local th = -half + (k - 0.5) * (2 * half / N)
		local radial = (dir * math.cos(th) + right * math.sin(th)).Unit
		local tangent = radial:Cross(UP).Unit
		local len = math.max(0.4, r * (2 * half / N) * 0.94)
		setBox(p, CFrame.lookAlong(origin + radial * r + UP * (y0 + h * 0.5), tangent), Vector3.new(depth, h, len), tr)
	end

	st.perform = function(t, motion)
		local load, strike, recover = swingWeights(t, st.windupAt, st.releaseAt, 0.2, 0.4)
		pose(motion, "spine", rot(18, 0, 0), load + strike * 0.6)
		pose(motion, "abdomen", rot(-12 + 10 * math.sin(t * 44), 0, 0), load)
		pose(motion, "head", rot(-8, 0, 0), load + strike)
		lift(motion, 1.5, load + strike)
		buzz(st, motion, t, 7, 32, load)
		spread(motion, 0, -45, strike) -- the clap: fore wings slam down ...
		hindPose(st, 45, 45, strike) -- ... as the hind wings slam up
		legsTuck(motion, 1 - recover)
	end
	st.fan = function(t)
		local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.2, 0.4)
		local s = math.sin(t * 44) * 18 * load
		return { spread = 0.8 + 0.6 * strike, flare = 1 + 0.4 * strike, flick = { s, -s, s, -s },
			alpha = 1 - envelope(t, st.windupAt, st.tailUntil, 0.1, 0.2) }
	end

	local clapped, met = false, false
	addLayer(st, function(t)
		local fadeAll = window(t, meetAt + 0.1, meetAt + 0.45)
		local rs = {}
		for w, wall in walls do
			-- gate1 burst 0.12 s: both fronts form at the caster on the clap (release); B leaves on its part
			local appear = math.max(window(t, st.releaseAt - 0.03, st.releaseAt + 0.02), window(t, wall.at - 0.05, wall.at + 0.02))
			local r = radiusOf(wall, t)
			rs[w] = r
			local alpha = appear * (1 - fadeAll)
			local tr = if alpha <= 0.01 then 1 else 0.04 + 0.96 * (1 - alpha)
			for k = 1, N do
				arcSeg(wall.segs[k], r, k, 1.4, 3.2, 0.1, tr)
				arcSeg(wall.cores[k], r + 0.2, k, 0.6, 0.55, 3.3, tr) -- the white-hot crest on the leading edge
			end
			stamp(st, if w == 1 then "waveA" else "waveB", 3 * alpha)
		end
		-- Interference bars between the fronts.
		local barsOn = window(t, st.releaseAt - 0.02, st.releaseAt + 0.03) * (1 - fadeAll) -- r1 full run: burst 0.17 s
		local close = 1 - clamp01(math.abs(rs[1] - rs[2]) / gap0)
		local flare = envelope(t, meetAt - 0.03, meetAt + 0.35, 0.03, 0.3)
		-- the bars fill from 8 studs behind the trailing front out to the leading one (the beat pattern the fronts drag)
		local lo, hi = math.max(R0 + 0.5, math.min(rs[1], rs[2]) - 8), math.max(rs[1], rs[2])
		local gap = math.max(0.6, hi - lo)
		local shadeDepth = math.max(0.5, hi - R0 - 1)
		for k = 1, N do
			arcSeg(shade[k], R0 + 0.3 + shadeDepth * 0.5, k, shadeDepth, 0.06, 0.04, if barsOn <= 0.01 and hi < R0 + 1 then 1 else 0.35 + 0.65 * fadeAll)
		end
		local phase = 2 * math.pi * (5 + 9 * close) * (t - walls[2].at)
		for m, b in bars do
			local r = lo + gap * m / (M + 1)
			local depth = math.max(0.3, gap / (M + 1) * 0.85)
			for k = 1, N do
				local p = b.segs[k]
				local h, tr
				if b.dark then
					h, tr = 0.2, 0.15
				else
					local pulse = 0.5 + 0.5 * math.cos(phase + k * 0.9 + m * math.pi * 0.5)
					h = 0.3 + 1.9 * pulse + 1.5 * flare
					tr = 0.05 + 0.45 * (1 - pulse) * (1 - flare)
					if p then
						p.Color = b.color:Lerp(CORE, 0.55 * math.max(pulse * close, flare))
					end
				end
				tr = if barsOn <= 0.01 then 1 else 1 - (1 - tr) * barsOn
				arcSeg(p, r, k, depth, h, 0.08, tr)
			end
		end
		-- Sparks: thin gold streaks jumping from the bars at the beat maxima, full height where the fronts meet.
		local rm = (lo + hi) * 0.5
		local topH = 0
		for k, sp in sparks do
			local pulse = 0.5 + 0.5 * math.cos(phase + k * 1.7)
			local h = math.max(18 * flare, 2 + 14 * pulse ^ 4 * (0.4 + 0.6 * close))
			local radial = (dir * math.cos(sp.ang) + right * math.sin(sp.ang)).Unit
			local foot = origin + radial * rm + UP * 0.1
			topH = math.max(topH, h * barsOn)
			setRod(sp.rod, foot, foot + UP * h, 0.45, if barsOn <= 0.01 then 1 else 0.05 + 0.95 * (1 - barsOn))
		end
		stamp(st, "beatBars", topH)
		moveLight(light, origin + dir * rm + UP * 4, (1.5 * close + 3 * flare) * (1 - fadeAll))
		if not clapped and t >= st.releaseAt then
			clapped = true
			cue("WingClap", st, origin)
			local src = sourcePoint(st)
			if src then
				burst(st, "Energy", "SparkShower", { at = CFrame.new(src), size = 8, lifetime = 0.35, color = TINT_GOLD })
			end
		end
		if not met and t >= meetAt then
			met = true
			cue("BeatMeet", st, origin + dir * rm)
			for k, sp in sparks do
				if full or k % 2 == 1 then
					local radial = (dir * math.cos(sp.ang) + right * math.sin(sp.ang)).Unit
					exposure(st, origin + radial * rm + UP * 9, if full then 10 else 8, 0.4, if k % 2 == 1 then TINT_GOLD else TINT)
				end
			end
			glitter(st, origin + dir * rm + UP * 3, 30, 0.8, TINT_GOLD)
		end
		return t < st.tailUntil
	end)
end

-- ── Q set piece: the time grade (the world drains to a bottle-green dark), one per client ─────────────────────
-- Rework r1 (lead return 2 Dec 13:00: a pale green camera wash): the darkening now comes from the world's lighting
-- (Lighting.Brightness, Ambient, OutdoorAmbient and a bottle-green Atmosphere), so lit surfaces go dark while Neon
-- (the gold silhouettes, the beams and the oil-slick sheet) keeps its glow; a light ColorCorrection only tints it.
-- It is partial over the flashes and full from the beams to the drop, so the held peak is the square, not flash 1.
-- The Director manages Lighting.ExposureCompensation and its own grades; this touches neither.
-- b4sky (2 Dec): the grade, the Lighting and the Atmosphere go through the shared SkySetPiece arbiter, which captures
-- the base once for every overlapping sky cast and restores it when the last one ends (it replaces the adopt-a-changed-
-- base guard here: another sky cast's mid-cast value is no longer taken as a base).
local SkySetPiece = optional(controllers, "SkySetPiece")
local timeSky = nil
local SKY_PROPS = { "ClockTime", "Brightness", "Ambient", "OutdoorAmbient", "EnvironmentDiffuseScale" }

local function acquireSky(st, center, sched)
	if st.kind ~= "avatar" or not player or st.userId ~= player.UserId then
		return nil
	end
	if timeSky and not timeSky.done then
		if st.tailUntil > timeSky.untilAt then
			timeSky.untilAt = st.tailUntil
			timeSky.castId = st.castId
			timeSky.sched = sched
		end
		return timeSky
	end
	local sk = { castId = st.castId, center = center, sched = sched, untilAt = st.tailUntil, reduced = st.quality == "Reduced",
		base = {} }
	local piece = SkySetPiece.Push("L16")
	sk.piece = piece
	for _, prop in SKY_PROPS do
		sk.base[prop] = piece:Base("Lighting", prop)
	end
	if piece:Base("Atmosphere", "Color") ~= nil then
		local function base(key)
			return piece:Base("Atmosphere", key)
		end
		sk.atmo = { Color = base("Color"), Decay = base("Decay"), Haze = base("Haze"), Glare = base("Glare"), Density = base("Density") }
	end
	timeSky = sk
	return sk
end

local function endSky(sk)
	if sk.done then
		return
	end
	sk.done = true
	if sk.piece then
		sk.piece:Pop() -- the grade, Lighting and Atmosphere return to base once no other sky cast holds them
	end
	if timeSky == sk then
		timeSky = nil
	end
end

local function stepSky(now)
	local sk = timeSky
	if not sk then
		return
	end
	if sk.castId then
		now = clockOf(sk.castId)
	end
	if now > sk.untilAt + 0.05 then
		endSky(sk)
		return
	end
	local s = sk.sched
	local level = 0.3 * smooth(window(now, s.startAt, s.lowAt)) + 0.2 * window(now, s.firstAt, s.midAt) + 0.5 * smooth(window(now, s.fullFrom, s.fullAt))
	-- time resumes when the sheet lands (the exposure is taken): the grade lifts over 0.55 s after the drop
	local off = math.max(smooth(window(now, sk.untilAt - 0.8, sk.untilAt)), smooth(window(now, s.releaseFrom or sk.untilAt, s.releaseTo or sk.untilAt)))
	local camera = Workspace.CurrentCamera
	local d = if camera then (camera.CFrame.Position - sk.center).Magnitude else 0
	local near = 1 - clamp01((d - 110) / 60)
	local amount = math.min(level, 1 - off) * near
	sk.amount = amount
	-- r1b: Brightness and ambient alone left the sunlit floor lime; the sun also sinks to dusk (S52 / S19 precedent)
	local b = sk.base
	local props = {
		Lighting = {
			ClockTime = b.ClockTime + (math.max(b.ClockTime, 18.0) - b.ClockTime) * amount,
			EnvironmentDiffuseScale = b.EnvironmentDiffuseScale * (1 - 0.9 * amount),
			Brightness = b.Brightness * (1 - 0.85 * amount),
			Ambient = sk.base.Ambient:Lerp(Color3.fromRGB(18, 54, 40), amount),
			OutdoorAmbient = sk.base.OutdoorAmbient:Lerp(Color3.fromRGB(24, 68, 48), amount),
		},
		ColorCorrection = {
			Saturation = -0.3 * amount,
			Brightness = -0.08 * amount,
			Contrast = 0.15 * amount,
			TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(205, 236, 218), amount),
		},
	}
	local a = sk.atmo
	if a then
		props.Atmosphere = {
			Color = a.Color:Lerp(Color3.fromRGB(34, 76, 58), amount),
			Decay = a.Decay:Lerp(Color3.fromRGB(12, 40, 30), amount),
			Haze = a.Haze + (2.4 - a.Haze) * amount,
			Glare = a.Glare + (0 - a.Glare) * amount,
			Density = a.Density + (math.max(a.Density, 0.36) - a.Density) * amount,
		}
	end
	sk.piece:Set(props)
end

-- Q · Sunfoil exposure (TIME, MULTI: four D-S flashes under the corners at 0 / 0.4 / 0.8 / 1.2, the D-L drop at 2.2).
-- Timeline in the PROGRESS Decisions. The world drains toward a bottle-green dark while four gold viewfinder brackets
-- frame an exposure square standing over the target (42 across, bottom edge 7 up, leaning back 28-58 degrees so it
-- faces the follow camera). Four flashes (bottom-left, top-right, top-left, bottom-right): in each the dragonfly is
-- caught at that corner, wings frozen, and a large gold-outlined silhouette with a lit bottle-green body stays burned
-- on the air; a light column strikes the floor ring under it. Then the silhouettes fire gold beams to each other,
-- drawing the square; an oil-slick sheet of faceted light (bottle green -> violet -> magenta across the diagonal)
-- drops into the square from its top beam behind a white-hot leading edge, hangs, and falls flat onto the target: the
-- stored hits land together, a gold rim runs out to the D-L edge and a curtain of light splashes up.
-- Rework r1 (lead return 2 Dec 13:00): silhouettes lit (were dark-filled), the sheet faceted and opaque with a
-- white-hot leading edge, the grade a real bottle-green dark that is full only from the beams, flash-1 layers dimmed.
local Q_BOTTOM = 6 -- studs: the frame's bottom edge over the floor (r1c: 7 -> 6, the top silhouettes clipped)
local Q_LEAN = 28 -- degrees: the least the frame leans back (its top edge 44 up, 19.7 further away)
local Q_LEAN_MAX = 58 -- degrees: the most it leans back to keep its top in the camera's frame (top 29 up, 35.6 further)
local Q_HALF = 21 -- half side (kit: corners at sides +-21, the bottom pair over forward -3, the top over +24)
local Q_SIL_SPAN = 18 -- studs: silhouette wingspan (lead r1: 16-20)
local Q_SIL_FILL = Color3.fromRGB(150, 104, 28) -- r1c: a deep burned gold inside the bright gold outline (green fills read as leaves)
local Q_CORNER = { { -1, -1 }, { 1, 1 }, { -1, 1 }, { 1, -1 } } -- (x, y) in the frame per flash (part 1..4)
local Q_YAW = { 35, 160, -140, -40 } -- degrees each silhouette's body turns in the frame (a new angle each flash)
local Q_EDGES = { { 1, 3 }, { 3, 2 }, { 2, 4 }, { 4, 1 } } -- bottom-left -> top-left -> top-right -> bottom-right -> back
local Q_GRID = { Full = 6, Reduced = 4 } -- facets per side of the sheet
local Q_FLASH = { Full = { 11, 14, 14, 16 }, Reduced = { 9, 11, 11, 12 } } -- ExposureFlash size per flash (r1: flash 1 dimmed)
local Q_STRIP_COLORS = { BOTTLE, Color3.fromRGB(40, 170, 140), Color3.fromRGB(70, 120, 200), VIOLET, Color3.fromRGB(190, 70, 214), MAGENTA, Color3.fromRGB(236, 96, 170) }

local function sheetColor(u)
	local n = #Q_STRIP_COLORS
	local x = clamp01(u) * (n - 1) + 1
	local i = math.clamp(math.floor(x), 1, n - 1)
	return Q_STRIP_COLORS[i]:Lerp(Q_STRIP_COLORS[i + 1], x - i)
end

-- The lean for this cast: the least lean (tallest frame) whose top edge and top silhouettes stay inside the local
-- camera's vertical field of view, 3 degrees under the frame top; Q_LEAN_MAX when none does (the top may then clip,
-- as the tall-hero ruling allows).
local function chooseLean(B0, dir)
	local camera = Workspace.CurrentCamera
	if not camera then
		return rad(Q_LEAN)
	end
	local cf = camera.CFrame
	local limit = rad(camera.FieldOfView * 0.5 - 3)
	for deg = Q_LEAN, Q_LEAN_MAX, 2 do
		local L = rad(deg)
		local top = B0 + (UP * math.cos(L) + dir * math.sin(L)) * (2 * Q_HALF) + UP * Q_SIL_SPAN * 0.7
		local p = cf:PointToObjectSpace(top)
		if -p.Z > 1 and math.atan2(p.Y, -p.Z) <= limit then
			return L
		end
	end
	return rad(Q_LEAN_MAX)
end

function Moves.Q(st)
	addCommon(st)
	local dir = st.direction
	local right = rightOf(dir)
	local dropFp = partFp(st, 5)
	local T = vec(dropFp.origin, (st.origin or Vector3.zero) + dir * 40)
	local dropR = dropFp.radius or 30
	local full = st.quality == "Full"
	local lean = chooseLean(T - dir * 3 + UP * Q_BOTTOM, dir)
	st.qLean = math.deg(lean) -- Studio: reported by the layer log
	local v = (UP * math.cos(lean) + dir * math.sin(lean)).Unit
	local standCF = CFrame.fromMatrix(T - dir * 3 + UP * Q_BOTTOM + v * Q_HALF, right, v, right:Cross(v))
	local flatCF = CFrame.fromMatrix(T + UP * 0.35, right, dir, right:Cross(dir))
	local flashAt, floorPts, standCorners = {}, {}, {}
	for i = 1, 4 do
		flashAt[i] = partAt(st, i)
		local c = Q_CORNER[i]
		standCorners[i] = standCF * Vector3.new(c[1] * Q_HALF, c[2] * Q_HALF, 0)
		floorPts[i] = vec(partFp(st, i).origin, Vector3.new(standCorners[i].X, T.Y, standCorners[i].Z))
	end
	local dropAt = partAt(st, 5)
	local beamFrom, beamTo = flashAt[4] + 0.1, flashAt[4] + 0.3
	local sheetFrom, sheetTo = beamTo - 0.05, beamTo + 0.2 -- the sheet drops in from the top beam
	local fallFrom = dropAt - 0.25
	local function frameAt(t)
		local k = window(t, fallFrom, dropAt)
		return standCF:Lerp(flatCF, k * k)
	end
	acquireSky(st, T, { startAt = st.windupAt + 0.1, lowAt = st.releaseAt, firstAt = flashAt[1], midAt = flashAt[4],
		fullFrom = flashAt[4] - 0.1, fullAt = beamTo, releaseFrom = dropAt + 0.05, releaseTo = dropAt + 0.6 })

	-- Pieces. r1 full run: the Reduced mesh pool ran out (no white beam cores or leading edge), so the hero pieces are
	-- taken first and Reduced silhouettes carry no fill plates.
	local beams = {}
	for e = 1, 4 do
		beams[e] = { gold = rod(st, GOLD), core = rod(st, CORE) }
	end
	local edge = { hot = rod(st, CORE), glow = if full then rod(st, GOLD) else nil }
	local flies = {}
	for i = 1, 4 do
		flies[i] = newFly(st, full, Q_SIL_FILL, Enum.Material.Neon)
	end
	local brackets = {}
	if full then
		for i = 1, 4 do
			brackets[i] = { rod(st, GOLD), rod(st, GOLD) }
		end
	end
	local column = { rod(st, GOLD), if full then rod(st, CORE) else nil }
	-- Exposure shafts (gate1: hero 35.5 < 45 with the frame kept in view): at each flash a shaft of sunlight stands
	-- from the floor up through that corner to 52 studs and stays until the sheet falls (the tall-hero ruling).
	local shafts = {}
	for i = 1, 4 do
		shafts[i] = { gold = rod(st, GOLD), core = rod(st, CORE) }
	end
	for i = 1, 4 do
		addLayer(st, darkRing(st, floorPts[i], 3, partFp(st, i).radius or 16, flashAt[i] - 0.1, flashAt[i], 0.35, true))
	end
	local G = Q_GRID[st.quality] or Q_GRID.Full
	local facets = {}
	for gx = 1, G do
		for gy = 1, G do
			local checker = (gx + gy) % 2 == 0
			local u = ((gx - 0.5) / G + (gy - 0.5) / G) * 0.5 + (if checker then 0.06 else -0.06)
			local color = sheetColor(u)
			table.insert(facets, { gx = gx, gy = gy, color = color, tilt = if checker then 1 else -1,
				p = own(st, "Block", color, Enum.Material.Neon, nil, "pane") })
		end
	end
	local haze = own(st, "Block", DARK, Enum.Material.SmoothPlastic, nil, "pane")
	addLayer(st, darkRing(st, T, Q_HALF, dropR, dropAt - 0.08, dropAt, 0.8, true))
	local light = castLight(st, CORE, 24)
	local flashSize = Q_FLASH[st.quality] or Q_FLASH.Full

	st.perform = function(t, motion)
		local rise = smooth(window(t, st.windupAt, st.releaseAt))
		local model = st.model
		legsTuck(motion, 1)
		if t < flashAt[1] - 0.02 then
			lift(motion, 4, rise)
			buzz(st, motion, t, 10, 20, rise)
			pose(motion, "head", rot(-10, 0, 0), rise)
			return
		end
		if t < dropAt + 0.05 then
			local shown = nil
			for i = 1, 4 do
				if t >= flashAt[i] - 0.02 and t <= flashAt[i] + 0.15 then
					shown = i
				end
			end
			if shown and model and model.PrimaryPart then
				moveTo(motion, model, standCorners[shown] - model.PrimaryPart.Position, 1)
				spread(motion, 0, 8, 1)
				hindPose(st, -8, -8, 1)
			else
				motion.hidden = true
			end
			return
		end
		local back = envelope(t, dropAt, st.tailUntil, 0.05, 0.4)
		spread(motion, 15, 40, back)
		hindPose(st, -30, -30, back)
	end
	st.fan = function(t)
		local k = envelope(t, st.windupAt, st.tailUntil, 0.4, 0.3)
		local flick = {}
		for i = 1, 4 do
			flick[i] = 35 * envelope(t, flashAt[i] - 0.03, flashAt[i] + 0.2, 0.03, 0.15) * (if i % 2 == 1 then 1 else -1)
		end
		return { spread = 0.6 + 0.8 * k, flare = 1 + 0.5 * k, flick = flick, alpha = 1 - k }
	end

	local flashed = {}
	local dropped = false
	addLayer(st, function(t)
		local F = frameAt(t)
		local corners = {}
		for i = 1, 4 do
			local c = Q_CORNER[i]
			corners[i] = F * Vector3.new(c[1] * Q_HALF, c[2] * Q_HALF, 0)
		end
		local n = facingCamera(F.ZVector, F.Position)
		local fall = window(t, fallFrom, dropAt)
		local land = window(t, dropAt, st.tailUntil)
		-- Viewfinder brackets (anticipation): each corner's bracket draws in, then gives way to its flash.
		for i, br in brackets do
			local k = smooth(window(t, st.windupAt + 0.3, st.releaseAt))
			local gone = window(t, flashAt[i] - 0.02, flashAt[i] + 0.05)
			local c = Q_CORNER[i]
			local inX = F.XVector * -c[1]
			local inY = F.YVector * -c[2]
			local tr = 0.15 + 0.85 * math.max(1 - k, gone)
			setRod(br[1], corners[i], corners[i] + inX * 5 * k, 0.35, tr)
			setRod(br[2], corners[i], corners[i] + inY * 5 * k, 0.35, tr)
		end
		-- Flashes: silhouettes (they stay lit until the fall), the light column and the burst.
		local col = nil
		for i = 1, 4 do
			if t >= flashAt[i] - 0.02 and t <= flashAt[i] + 0.3 then
				col = i
			end
			local on = window(t, flashAt[i] - 0.02, flashAt[i])
			local alpha = on * (1 - fall)
			local y = rad(Q_YAW[i])
			local fwd = F.XVector * math.cos(y) + F.YVector * math.sin(y)
			poseFly(flies[i], corners[i] + n * 0.6, fwd, n, Q_SIL_SPAN, alpha, 4, 12)
			if not flashed[i] and t >= flashAt[i] then
				flashed[i] = true
				cue("SunfoilFlash", st, corners[i])
				exposure(st, corners[i], flashSize[i], 0.5)
				glitter(st, corners[i], if i == 1 then 14 else 20, 0.8, TINT_GOLD)
			end
		end
		if col then
			local k = window(t, flashAt[col] - 0.02, flashAt[col] + 0.3)
			setRod(column[1], floorPts[col] + UP * 0.2, corners[col], 1.6 - k, 0.05 + 0.95 * k)
			setRod(column[2], floorPts[col] + UP * 0.2, corners[col], 0.7 * (1 - k), math.min(1, 0.02 + 1.2 * k))
		else
			setRod(column[1], T, T, 1, 1)
			setRod(column[2], T, T, 1, 1)
		end
		for i, sh in shafts do
			local on = window(t, flashAt[i] - 0.02, flashAt[i] + 0.04)
			local off = window(t, fallFrom, dropAt)
			local foot = Vector3.new(standCorners[i].X, T.Y + 0.1, standCorners[i].Z)
			local top = foot + UP * 52 * on
			local hot = envelope(t, flashAt[i] - 0.02, flashAt[i] + 0.3, 0.02, 0.25)
			local tr = if on <= 0.001 then 1 else 0.08 + 0.92 * off
			setRod(sh.gold, foot, top, 1.1 + 0.8 * hot, tr)
			setRod(sh.core, foot, top, 0.45 + 0.4 * hot, math.min(1, tr + 0.05))
		end
		stamp(st, "shafts", if t >= flashAt[1] and t < dropAt then 52 else 0)
		stamp(st, "flash", if col then 1 else 0)
		stamp(st, "silhouettes", if t >= flashAt[1] and t < dropAt then (corners[2].Y + Q_SIL_SPAN * 0.3 - T.Y) else 0)
		-- Beams: each silhouette fires at the next corner, drawing the square.
		local bk = easeOut(window(t, beamFrom, beamTo), 2)
		for e, b in beams do
			local a, c = corners[Q_EDGES[e][1]], corners[Q_EDGES[e][2]]
			local tip = a:Lerp(c, bk)
			local tr = if bk <= 0.001 then 1 else 0.02 + 0.98 * land
			setRod(b.gold, a + n * 0.4, tip + n * 0.4, 1.4, tr)
			setRod(b.core, a + n * 0.7, tip + n * 0.7, 0.55, math.min(1, tr + 0.02))
		end
		stamp(st, "beams", bk * (1 - land))
		if bk > 0 and not st.qGlitter then
			st.qGlitter = true -- FoilGlitter along each beam as it fires (the design's path layer)
			for e = 1, 4 do
				local a, c = corners[Q_EDGES[e][1]], corners[Q_EDGES[e][2]]
				glitter(st, a:Lerp(c, 0.5), if full then 30 else 22, 0.9, if e % 2 == 1 then TINT_GOLD else TINT_VIOLET)
			end
		end
		-- The sheet: faceted oil-slick light dropping into the square from the top beam behind a white-hot leading
		-- edge; it hangs, falls flat and drains to the palette dark (gate1/gate2: no bright lying floor sheet).
		local fill = easeOut(window(t, sheetFrom, sheetTo), 1.6)
		local front = Q_HALF - 2 * Q_HALF * fill -- frame-local y of the leading edge
		local w = 2 * Q_HALF / G
		local dim = window(t, dropAt, dropAt + 0.35)
		for _, f in facets do
			local p = f.p
			local x = -Q_HALF + (f.gx - 0.5) * w
			local y = -Q_HALF + (f.gy - 0.5) * w
			local shown = fill > 0.001 and y >= front
			if p then
				p.Color = f.color:Lerp(DARK, 0.85 * dim)
				p.Material = if dim > 0.4 then Enum.Material.SmoothPlastic else Enum.Material.Neon -- gate2: Neon kept the dark glowing
			end
			local cf = F * CFrame.new(x, y, 0) * CFrame.Angles(rad(7 * f.tilt), rad(-7 * f.tilt), 0)
			local gone = window(t, dropAt + 0.15, dropAt + 0.7) -- the lying sheet drains and goes (no dark floor slab)
			setBox(p, cf, Vector3.new(w - 0.45, w - 0.45, 0.25), if shown and gone < 1 then 0.04 + 0.3 * dim + 0.66 * gone else 1)
		end
		local h = 2 * Q_HALF * fill
		setBox(haze, F * CFrame.new(0, Q_HALF - h * 0.5, 0) - n * 0.5, Vector3.new(2 * Q_HALF + 2, h + 1, 0.15),
			if fill <= 0.001 then 1 else 0.1 + 0.9 * window(t, dropAt, dropAt + 0.5))
		local ea, eb = F * Vector3.new(-Q_HALF, front, 0) + n * 0.5, F * Vector3.new(Q_HALF, front, 0) + n * 0.5
		local edgeTr = if fill <= 0.001 or land >= 0.999 then 1 else 0.02 + 0.98 * window(t, dropAt + 0.05, dropAt + 0.3)
		setRod(edge.hot, ea, eb, 0.9, edgeTr)
		setRod(edge.glow, ea - n * 0.2, eb - n * 0.2, 1.9, math.min(1, edgeTr + 0.3))
		stamp(st, "sheet", fill * (1 - land) * 2 * Q_HALF)
		-- Light: a pop at each flash, a glow while the sheet hangs, the drop.
		local pop = 0
		for i = 1, 4 do
			pop = math.max(pop, envelope(t, flashAt[i] - 0.01, flashAt[i] + 0.2, 0.01, 0.18))
		end
		local lightAt = if col then corners[col] else F.Position + n * 6
		-- r1: the hanging glow lit the floor lime (it undid the dark grade at the held peak); a low, short-range glow now
		moveLight(light, lightAt, math.max(3 * pop, 0.5 * fill * (1 - fall), 5 * envelope(t, dropAt - 0.02, dropAt + 0.3, 0.02, 0.28)))
		if not dropped and t >= dropAt then
			dropped = true
			cue("SheetDrop", st, T)
			exposure(st, T + UP * 4, if full then 44 else 30, 0.6, TINT_VIOLET)
			if full then
				for e = 1, 4 do
					local a, c = corners[Q_EDGES[e][1]], corners[Q_EDGES[e][2]]
					splash(st, a:Lerp(c, 0.5) + UP * 5, 30, 1.0, if e % 2 == 1 then TINT_GOLD else TINT_VIOLET)
				end
			else
				splash(st, T + UP * 5, 40, 1.0, TINT_VIOLET)
			end
			glitter(st, T + UP * 6, 40, 1.2, TINT_GOLD)
			shimmer(st, T + UP * 6, if full then 44 else 30, math.max(0.3, st.tailUntil - dropAt - 0.3))
		end
		return t < st.tailUntil
	end)
end

-- ── Event handling ───────────────────────────────────────────────────────────────────────────────
local recent = {}
L16.Recent = recent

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
	local move = Moves[st.slot]
	if move then
		local ok, err = pcall(move, st)
		if not ok then
			noteError(err)
			warn("[L16] " .. tostring(err))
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
		L16.Stats.poseMicros += us
		L16.Stats.poseFrames += 1
		L16.Stats.poseMaxMicros = math.max(L16.Stats.poseMaxMicros, us)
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
	if not L16.frozen then
		local ok, err = pcall(stepSky, now)
		if not ok then
			noteError(err)
		end
	end
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function L16.Start()
	if started then
		return
	end
	started = true
	L16.connections = {}
	RunService:BindToRenderStep("L16SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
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
		if not remote or L16.stopped then
			return
		end
		L16.connections[#L16.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
			local ok, err = pcall(onEvent, kind, payload)
			if not ok then
				stats.errors += 1
				stats.lastError = tostring(err)
			end
		end)
	end)
	-- Warm the sheets this kit plays (sheets requested while the switch is off are warmed when it turns on, v236).
	if Flip and Flip.Preload then
		local list = { { "Energy", "SparkShower" }, { "Energy", "BeamStrip" }, { "Impact", "ImpactFlash" },
			{ "Impact", "ShockRingGround" } }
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

function L16.Debug()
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
	return { stats = stats, pose = L16.Stats, live = live, sky = timeSky ~= nil,
		species = Species ~= nil, speciesEffects = Species and (function()
			local out = {}
			for k in Species do
				table.insert(out, k)
			end
			return out
		end)() or nil }
end

-- Studio capture helper: wait for the next L16 cast of `slot` (optionally `kind` "avatar"/"pet"), then freeze the
-- Cast Director clock (which also holds these layers) at st[field] + offset. Returns the cast's clocks.
function L16.WaitFreeze(slot, field, offset, kind, timeout)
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
		L16.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

function L16.FreezeAt(castId, field, offset)
	local st = casts[castId]
	if not IS_STUDIO or not st then
		return { error = "no cast" }
	end
	if Director and Director.Thaw then
		Director.Thaw()
	end
	L16.frozen = false
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	local deadline = os.clock() + 10
	while clockOf(castId) < target and os.clock() < deadline do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		L16.frozen = true
	end
	return { castId = castId, frozenAt = clockOf(castId) - st.windupAt }
end

function L16.Thaw()
	L16.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy (bindings, listeners, live casts, the time grade, hidden bodies) and require a fresh clone.
function L16.Stop()
	L16.stopped = true
	RunService:UnbindFromRenderStep("L16SpeciesLayers")
	for _, c in L16.connections or {} do
		c:Disconnect()
	end
	for _, st in casts do
		finishState(st)
	end
	if timeSky then
		endSky(timeSky)
	end
	for model in hiddenModels do
		setHidden(model, false)
	end
end

function L16.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	L16.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("L16StudioBridge")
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

function L16.LayerLog(castId)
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
function L16.Probe(effect, at, size)
	if not IS_STUDIO or not Flip then
		return nil
	end
	local ok, h = pcall(Flip.Burst, LIB, effect or "ExposureFlash", { at = CFrame.new(at or Vector3.new(10, 10, 340)), size = size or 40, castId = "l16probe",
		quality = "Full", speciesId = KIT_ID, color = TINT, loopFor = 3 })
	return { ok = ok, handle = ok and h ~= nil, err = (not ok) and tostring(h) or nil, budget = Flip.Budget and Flip.Budget("l16probe") }
end

-- Studio bench: re-pose cost of n L16 atlas bodies with a full cast pose (the re-pose is per L16 body only).
function L16.Bench(n, frames)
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
			spread(motion, 20, 40, 1)
			pose(motion, "spine", rot(18, 12, 0), 1)
			pose(motion, "head", rot(-14, 0, 0), 1)
			pose(motion, "abdomen", rot(-22, 20, 0), 1)
			legsTuck(motion, 1)
			lift(motion, 3, 1)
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

L16.Moves = Moves

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("L16StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "L16StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = L16[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

L16.Start()

return L16
