--!nonstrict
-- S57 Sunwheel species layers for the pet ability overhaul (Phase 4 batch 2, claude-ability-s57-1130).
--
-- Kit: Shared.Pets.AbilityKits.S57 (roster-1 "S57 Sunwheel": super speed, lightning runner, Tier 4, Rapid, gold and
-- white). Template: S50 Sevenbell and S35 Luckdial (atlas bodies). This module draws what is specific to the species on
-- top of the Cast Director's shared spectacle stack: the light runner (a neon copy of the atlas cheetah built from
-- AtlasPetRig, the cheetah "at speed"), the footfall discs of daylight (the hook, drawn from the server's ground Mark
-- plants and ignited as pillars of light on its detonations), the hero geometry (pooled VfxMeshPool meshes and own
-- parts in Workspace.S57Fx), the Niagara layers (AbilityFlipbookPlayer: shared Energy/Impact bakes plus the species
-- bakes in Shared.Vfx.S57SunwheelNiagara, library "Sunwheel"), the noon sky (one per client) and the cast performance
-- of the AtlasPetRig cheetah, keyed by anatomical channel through CHANNEL. The avatar's body belongs to the universal
-- cast clip (AvatarCastAnimator); S57 only adds a sun glow at the avatar's casting hand.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "S57" (plus that cast's ground Mark verbs). It listens to EchowingNet.CastFX
-- itself; the Cast Director loads it from controllers/AbilitySpecies.
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, movement start/finish,
-- parts[].at, tailUntil) on CastDirector.Clock(castId), so hit-stop and the gate's freeze hold these layers too. Casts
-- end on the cast clock only. The footfall discs live on the server clock for their 3 s (they outlive their cast).
-- Ownership in motion: the hand glow follows the avatar's right hand each frame; the pet performance re-poses the
-- atlas groups at Character + 2 after PetController's BulkMoveTo; the light runner and every released piece land at
-- server positions (footprints, validated move ends, the hook's plant points).
-- Law 11: every pooled mesh and own part below floor + 4 fades through GroundReaction.WarningFactor each frame
-- (S13's per-part pass, column tested at no lower than the floor, B7); discs and the runner fade the same way.
--
-- Studio test entry: S57.Debug(), S57.LayerLog(), S57.WaitFreeze(), S57.Bench() through the S57StudioBridge.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")

local S57 = {}

local KIT_ID = "S57"
local player = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local UP = Vector3.yAxis
local rad = math.rad
local TAU = 2 * math.pi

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
local Line = optional(controllers, "AbilitySoftLine") -- soft-hero retrofit G04 (9 Dec)
local Orb = optional(controllers, "AbilitySoftOrb")
local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local Vfx = SharedFolder:FindFirstChild("Vfx")
local MeshKit = optional(Vfx, "MeshKit")
local AtlasRig = optional(SharedFolder:FindFirstChild("Pets"), "AtlasPetRig")
local LIB = "Sunwheel" -- species Niagara library (S57SunwheelNiagara, registered as AbilityLibrary.Sunwheel)
local Species = nil
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("S57SunwheelNiagara")
	if libModule and mine then
		local ok, lib = pcall(require, libModule)
		local ok2, entries = pcall(require, mine)
		if ok and ok2 and type(lib) == "table" and type(entries) == "table" and next(entries) ~= nil then
			lib.Sunwheel = lib.Sunwheel or entries
			Species = entries
		end
	end
end

-- ── Palette (kit) ────────────────────────────────────────────────────────────────────────────────
local CORE = Color3.fromRGB(255, 251, 234) -- kit core: white-hot daylight
local GOLD = Color3.fromRGB(255, 190, 40) -- kit saturated: sun gold
local GOLD_HOT = Color3.fromRGB(255, 220, 110)
local PALE = Color3.fromRGB(255, 232, 160) -- kit accent: pale white-gold
local UMBER = Color3.fromRGB(74, 40, 14) -- kit dark: umber (alpha haze, scorch; never near-black)
local AMBER = Color3.fromRGB(150, 78, 20) -- the amber between gold and umber (dark rims, smoke tint)
local TINT = { emissive = GOLD, core = CORE, dark = UMBER }

local casts = {} -- castId -> state
local stats = { accepted = 0, ignored = 0, frames = 0, errors = 0, lastError = nil, meshDenied = 0, recent = {}, discs = 0, ignitions = 0, law11Faded = 0 }
local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end
local started = false

-- ── Audio envelope hooks (no sounds yet; S57/audio-cues.md in scratch lists the cues) ─────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function S57.SetAudioHook(fn)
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

local function qualityOf(st)
	if Director and Director.Quality and not st.ghost then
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

-- ── Per-layer stage log (acceptance step 3): first visible, peak and last visible, cast-clock seconds after
-- windupAt, per named layer. stamp(st, name, amount) with amount > 0 while the layer shows.
local layerLogs = {}
local layerOrder = {}
local function stamp(st, name, amount)
	if not st or not st.t or not amount or amount <= 0 or st.ghost then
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
	local relT = math.floor((st.t - st.windupAt) * 1000 + 0.5) / 1000
	local row = log.layers[name]
	if not row then
		row = { first = relT, peak = relT, last = relT, peakAmount = amount }
		log.layers[name] = row
	else
		row.last = relT
		if amount > row.peakAmount then
			row.peakAmount, row.peak = amount, relT
		end
	end
end

-- ── Pooled hero meshes ───────────────────────────────────────────────────────────────────────────
local PARK = CFrame.new(0, -4096, 0)

local function mesh(st, name, opts, poolId)
	if not Pool then
		return nil
	end
	opts = opts or {}
	opts.castId = poolId or st.castId
	opts.quality = st.quality
	opts.lifetime = opts.lifetime or 12
	if opts.outline == nil then
		opts.outline = false -- energy heroes take a palette haze, never a dark stroke (pilot correction)
	end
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

local fxFolder
local function fxParent()
	if not fxFolder or not fxFolder.Parent then
		fxFolder = Workspace:FindFirstChild("S57Fx")
		if not fxFolder then
			fxFolder = Instance.new("Folder")
			fxFolder.Name = "S57Fx"
			fxFolder.Parent = Workspace
		end
	end
	return fxFolder
end

local beamHolder
local function attachment(st, position)
	if not beamHolder or not beamHolder.Parent then
		beamHolder = Instance.new("Part")
		beamHolder.Name = "S57BeamAnchors"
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

-- ── Own parts (columns, rays, arcs, spokes, discs): pooled per client in Workspace.S57Fx ─────────────────
local BLOCK, BALL, CYL = Enum.PartType.Block, Enum.PartType.Ball, Enum.PartType.Cylinder
local NEON, PLASTIC = Enum.Material.Neon, Enum.Material.SmoothPlastic
local Z90 = CFrame.Angles(0, 0, math.pi / 2) -- a Cylinder's X axis turned up (columns and flat discs)
local partFree = {}
local ownLive = 0

local function takePart(shape, color, material)
	local list = partFree[shape]
	local p = list and table.remove(list)
	if not p then
		p = Instance.new("Part")
		p.Shape = shape
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Name = "S57Own"
		p.CFrame = PARK
		p.Parent = fxParent()
	end
	p.Color = color or GOLD
	p.Material = material or NEON
	p.Transparency = 1
	ownLive += 1
	return p
end

local law11Own = setmetatable({}, { __mode = "k" })
local Stand = {} -- kit stand-ins (soft-hero retrofit G04), defined below
local function givePart(p)
	if not p then
		return
	end
	if getmetatable(p) == Stand then
		law11Own[p] = nil
		p:Destroy()
		return
	end
	law11Own[p] = nil
	p.Transparency = 1
	p.CFrame = PARK
	partFree[p.Shape] = partFree[p.Shape] or {}
	table.insert(partFree[p.Shape], p)
	ownLive -= 1
end


-- ── Kit stand-ins (soft-hero retrofit G04, 9 Dec; L03's G05 stand-in, L11's line and orb kinds) ────────────────────
-- ownPart(..., kit) returns a stand-in with the Part fields the layers write (Size, CFrame, Transparency, Color) and the
-- law 11 pass reads (Position), forwarded to a soft helper or a pooled kit mesh fitted to the same box. No motion code
-- changes. Without the helper or the pool it is the old Part.
--   line  a straight light line (AbilitySoftLine body on Energy/BeamStrip) down the box's longest axis
--   pane  GlassPane, the box's thinnest axis its thickness (light fins)
--   beam  Neon BeamCylinder along the long axis, a third wider (spokes)
--   disc  RimDisc for a Cylinder part's disc (wheel fill, kicked stones)
--   orb   a Ball as a Neon SphereShell orb with its glow sheet (the wheel hub)
--   tube  BeamCylinder in the part's own SmoothPlastic, same width (ignite haze sleeves; legacy29 p2, 11 Dec)
local KIT_MESH = { pane = "GlassPane", beam = "BeamCylinder", disc = "RimDisc", tube = "BeamCylinder" }
local KIT_FIELDS = { Size = true, CFrame = true, Transparency = true, Color = true, Material = true }
local LINE_SETTINGS = { bodyTaper = 1, overlap = 0.1, bodySolid = 0.9, bodyBrightness = 1.6 } -- L02/L11 (G04)

local function lineSetOf(st)
	if st.lineSet == nil then
		st.lineSet = false
		if Line then
			local ok, set = pcall(Line.New, { castId = st.castId, quality = st.quality, speciesId = KIT_ID, library = "Energy",
				strip = "BeamStrip", colour = { emissive = GOLD, core = PALE }, onError = noteError, settings = LINE_SETTINGS })
			st.lineSet = ok and set or false
		end
	end
	return st.lineSet or nil
end

local function orbSetOf(st)
	if st.orbSet == nil then
		st.orbSet = false
		if Orb and Pool then
			local ok, set = pcall(Orb.New, { castId = st.castId, quality = st.quality, speciesId = KIT_ID, colour = CORE, core = CORE,
				tint = TINT, onError = noteError })
			st.orbSet = ok and set or false
		end
	end
	return st.orbSet or nil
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
	local off = t >= 0.995 or cf == PARK
	if d.bolt then
		if off then
			Line.Hide(d.bolt)
			return
		end
		local mcf, msize = longY(cf, size)
		local half = msize.Y * 0.5
		local w = math.max(msize.X, msize.Z)
		Line.Pose(d.bolt, (mcf * CFrame.new(0, -half, 0)).Position, (mcf * CFrame.new(0, half, 0)).Position,
			{ alpha = 1 - t, width = w * 1.3, body = w * 1.3, amp = 0 })
		return
	end
	if d.orb then
		if off then
			Orb.Hide(d.orb)
			return
		end
		Orb.Place(d.orb, cf.Position, math.max(size.X, size.Y, size.Z), 1 - t)
		return
	end
	local h = d.h
	if h.released then
		return
	end
	if off then
		h:SetTransparency(1)
		return
	end
	local name = KIT_MESH[d.kit]
	local mcf, msize = cf, size
	if d.kit == "beam" then
		mcf, msize = longY(cf, size)
		local w = math.max(msize.X, msize.Z) * 1.33
		msize = Vector3.new(w, msize.Y, w)
	elseif d.kit == "tube" then
		mcf, msize = longY(cf, size)
		local w = math.max(msize.X, msize.Z)
		msize = Vector3.new(w, msize.Y, w)
	elseif d.kit == "pane" then
		mcf, msize = thinZ(cf, size)
		msize = Vector3.new(msize.X, msize.Y, math.max(0.3, msize.Z))
	elseif d.kit == "disc" then
		-- a Roblox Cylinder runs along X: the disc's thickness (RimDisc Y) goes onto the part's X
		mcf = cf * CFrame.Angles(0, 0, -math.pi / 2)
		msize = Vector3.new(size.Y, size.X, size.Z)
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
	if k == "Color" then
		if d.orb then
			d.orb.body.Part.Color = v
		elseif d.h and not d.h.released then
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
	if d.bolt then
		pcall(Line.Hide, d.bolt)
	elseif d.orb then
		pcall(Orb.Hide, d.orb)
	elseif d.h and not d.h.released then
		pcall(function()
			d.h:Release()
		end)
	end
end

local function kitOwn(st, kit, color, material)
	local d = { kit = kit, Size = Vector3.one, CFrame = PARK, Transparency = 1, Color = color or GOLD, Material = material }
	if kit == "line" then
		local set = lineSetOf(st)
		if not set then
			return nil
		end
		local c = d.Color
		local ok, bolt = pcall(Line.Bolt, set, { body = 1, bodyLegs = 1, colour = { emissive = c, core = c:Lerp(CORE, 0.3) } })
		if not ok or not bolt then
			return nil
		end
		d.bolt = bolt
	elseif kit == "orb" then
		local set = orbSetOf(st)
		if not set then
			return nil
		end
		local ok, orb = pcall(Orb.Add, set, { colour = d.Color, core = false, shell = 0, glow = 3, hero = true })
		if not ok or not orb then
			stats.meshDenied += 1
			return nil
		end
		d.orb = orb
	else
		local name = KIT_MESH[kit]
		local entry = name and MeshKit and MeshKit.Get(name)
		if not (entry and Pool) then
			return nil
		end
		local ok, h = pcall(Pool.Acquire, name, { castId = st.castId, quality = st.quality, lifetime = 120, cframe = PARK, color = d.Color,
			material = if entry.kind == "energy" then NEON else PLASTIC, outline = false, transparency = 1 })
		if not ok or not h then
			stats.meshDenied += 1
			return nil
		end
		d.h = h
		h.Part.Material = if kit == "beam" then NEON else (material or PLASTIC)
		h.Part.Color = d.Color
		h:SetTransparency(1)
	end
	return setmetatable({ _d = d }, Stand)
end

local function ownPart(st, shape, color, material, kit)
	local cap = if st.quality == "Reduced" then 140 else 320
	if #st.own >= cap then
		return nil
	end
	if kit then
		local k = kitOwn(st, kit, color, material)
		if k then
			table.insert(st.own, k)
			return k
		end
	end
	local p = takePart(shape, color, material)
	table.insert(st.own, p)
	return p
end

-- A column of own parts: base at `foot`, `height` tall, `width` across.
local function poseColumn(p, foot, height, width, transparency)
	if not p then
		return
	end
	if height <= 0.05 or transparency >= 0.999 then
		p.Transparency = 1
		return
	end
	p.Size = Vector3.new(height, width, width)
	p.CFrame = CFrame.new(foot + UP * (height * 0.5)) * Z90
	p.Transparency = transparency
end

-- A flat disc of own parts lying on the floor.
local function poseDisc(p, centre, radius, thickness, transparency, lift)
	if not p then
		return
	end
	if radius <= 0.05 or transparency >= 0.999 then
		p.Transparency = 1
		return
	end
	p.Size = Vector3.new(thickness, 2 * radius, 2 * radius)
	p.CFrame = CFrame.new(centre + UP * (lift or 0.1)) * Z90
	p.Transparency = transparency
end

-- A bar of own parts (Block) from a to b.
local function poseBar(p, a, b, width, transparency, height)
	if not p then
		return
	end
	local d = b - a
	local len = d.Magnitude
	if len < 0.05 or transparency >= 0.999 then
		p.Transparency = 1
		return
	end
	p.Size = Vector3.new(width, height or width, len)
	p.CFrame = CFrame.lookAt(a + d * 0.5, b, if math.abs(d.Unit.Y) > 0.98 then Vector3.xAxis else UP)
	p.Transparency = transparency
end

-- ── Law 11: per-part warning fade (S13's batch 1 pass; column tested at no lower than the floor, B7) ───────────────
local LAW11_LOW = 4
local function warningOpacity(position)
	if Ground and Ground.WarningFactor then
		local ok, k = pcall(Ground.WarningFactor, position, true)
		if ok and type(k) == "number" then
			return k
		end
	end
	return 1
end

local function fadeTo(transparency, opacity)
	return 1 - (1 - transparency) * opacity
end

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
	if h.law11Applied ~= nil and h.transparency == h.law11Applied then
		h.transparency = h.law11Base or h.transparency
	end
	local f = if (h.transparency or 1) < 1 and bottomOf(part) < floorY + LAW11_LOW then law11Factor(part.Position, floorY) else 1
	if f < 1 then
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
		part.Transparency = rec.base -- its layer did not set it this frame
	end
	local f = if part.Transparency < 1 and bottomOf(part) < floorY + LAW11_LOW then law11Factor(part.Position, floorY) else 1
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
	for _, p in st.own do
		law11Part(p, floorY)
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

local floorParams, floorParamsFrame = nil, -1
local function floorBelow(position)
	if not floorParams or floorParamsFrame ~= stats.frames then
		-- One exclusion list per frame (the casts call this many times a frame).
		floorParamsFrame = stats.frames
		floorParams = RaycastParams.new()
		floorParams.FilterType = Enum.RaycastFilterType.Exclude
		local exclude = { fxParent() }
		for _, name in { "EchowingCompanions", "VfxMeshPool", "AbilityFlipbookFx", "AbilityReactionLocal", "S57BeamAnchors" } do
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
	end
	local hit = Workspace:Raycast(position + UP * 6, -UP * 40, floorParams)
	return if hit then hit.Position else position
end

local function casterFeet(st)
	local root = casterRoot(st)
	local p = if root then root.Position else (st.origin or Vector3.zero)
	return floorBelow(p)
end

local function cameraFacing(position)
	local camera = Workspace.CurrentCamera
	if not camera then
		return CFrame.new(position)
	end
	return CFrame.lookAt(position, camera.CFrame.Position)
end

-- ── Cast performance: the AtlasPetRig cheetah ───────────────────────────────────────────────────
-- PetController poses the anchored BlockArt with BulkMoveTo at RenderPriority.Character + 1. This step runs after it
-- (Character + 2) and adds the species performance: every articulation group turns about its own pivot, children
-- follow, and a root motion can lift or lean the whole body. Model axes: -Z forward, +X right. Positive pitch raises
-- the front of a group (nose up, foreleg forward); positive yaw turns it left.
-- Performances are keyed by anatomical channel; CHANNEL maps them to this body's groups, so a rebuilt rig is a map edit.
local CHANNEL = {
	spine = "Body", head = "Head", jaw = "FaceJaw", earL = "EarL", earR = "EarR",
	foreL = "ForeL", foreR = "ForeR", hindL = "HindL", hindR = "HindR", tail = "Tail",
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
	rig = { model = model, groups = groups, byName = {}, parts = parts, frames = table.create(count), count = count, member = {} }
	for _, g in groups do
		rig.byName[g.name] = g
		table.insert(parts, g.pivot)
		rig.member[g.pivot] = true
		for _, piece in g.pieces do
			table.insert(parts, piece)
			rig.member[piece] = true
		end
	end
	rigs[model] = rig
	return rig
end

-- motion = { root = CFrame (model space, about rootPivot), rootPivot = Vector3 (model space), [group] = CFrame }.
-- base (light runner only) = { frame = model frame, rest = part -> model-space rest CFrame }: pose from rest instead of
-- the parts' current frames.
local function applyPose(model, motion, base)
	local rig = rigOf(model)
	if not rig then
		return
	end
	local modelFrame = if base then base.frame else model.PrimaryPart.CFrame
	local rest = base and base.rest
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
		local pv = if rest then modelFrame * rest[g.pivot] else g.pivot.CFrame
		if m then
			local basis = CFrame.new(pv.Position) * modelFrame.Rotation
			d = parentDelta * basis * m * basis:Inverse()
		end
		deltas[g] = d
		n += 1
		frames[n] = d * pv
		for _, piece in g.pieces do
			n += 1
			frames[n] = d * (if rest then modelFrame * rest[piece] else piece.CFrame)
		end
	end
	Workspace:BulkMoveTo(rig.parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

-- Pose accumulator by channel: ch(motion, "foreL", cframe, weight).
local function ch(motion, channel, cf, w)
	local name = CHANNEL[channel]
	if not name or w <= 0.001 then
		return
	end
	local part = CFrame.identity:Lerp(cf, math.min(w, 1.5))
	motion[name] = if motion[name] then motion[name] * part else part
end

local function rootAdd(motion, cf)
	motion.root = (motion.root or CFrame.identity) * cf
end

-- A rotary gallop: fore pair and hind pair swing out of phase, the spine flexes twice per stride. phase in strides.
local function gallop(motion, phase, amp, w)
	if w <= 0.001 then
		return
	end
	local a = phase * TAU
	ch(motion, "foreL", rot(amp * 58 * math.sin(a), 0, 0), w)
	ch(motion, "foreR", rot(amp * 58 * math.sin(a + 0.6), 0, 0), w)
	ch(motion, "hindL", rot(-amp * 52 * math.sin(a + 2.4), 0, 0), w)
	ch(motion, "hindR", rot(-amp * 52 * math.sin(a + 3.0), 0, 0), w)
	ch(motion, "spine", rot(amp * 7 * math.sin(2 * a), 0, 0), w)
	ch(motion, "head", rot(-amp * 6 * math.sin(2 * a + 1), 0, 0), w)
	ch(motion, "tail", rot(-18 + amp * 14 * math.sin(a), amp * 10 * math.sin(a * 0.5), 0), w)
	rootAdd(motion, CFrame.new(0, w * amp * 0.45 * math.abs(math.sin(a)), 0))
end

-- A crouch (load) and a full stretch (sprint) for the start of a run.
local function crouch(motion, w)
	if w <= 0.001 then
		return
	end
	motion.rootPivot = motion.rootPivot or Vector3.new(0, 0, 1.8)
	rootAdd(motion, CFrame.new(0, -0.7 * w, 0.3 * w) * rot(-6 * w, 0, 0))
	ch(motion, "spine", rot(-8, 0, 0), w)
	ch(motion, "head", rot(-14, 0, 0), w)
	ch(motion, "foreL", rot(26, 0, 0), w)
	ch(motion, "foreR", rot(18, 0, 0), w)
	ch(motion, "hindL", rot(30, 0, 0), w)
	ch(motion, "hindR", rot(34, 0, 0), w)
	ch(motion, "tail", rot(24, 0, 0), w)
	ch(motion, "earL", rot(-24, 0, 0), w)
	ch(motion, "earR", rot(-24, 0, 0), w)
end

local function stretch(motion, w)
	if w <= 0.001 then
		return
	end
	rootAdd(motion, CFrame.new(0, 0.5 * w, -0.4 * w) * rot(-4 * w, 0, 0))
	ch(motion, "spine", rot(4, 0, 0), w)
	ch(motion, "head", rot(-10, 0, 0), w)
	ch(motion, "foreL", rot(64, 0, 0), w)
	ch(motion, "foreR", rot(56, 0, 0), w)
	ch(motion, "hindL", rot(-58, 0, 0), w)
	ch(motion, "hindR", rot(-50, 0, 0), w)
	ch(motion, "tail", rot(-8, 0, 0), w)
	ch(motion, "earL", rot(-30, 0, 0), w)
	ch(motion, "earR", rot(-30, 0, 0), w)
end

-- ── The light runner: the cheetah at speed, a neon copy of the atlas body ─────────────────────────────────
-- Built once from AtlasPetRig.Build("S57") (no SpeciesId or OwnerUserId, no face art), recoloured gold and white
-- neon, parked and reused (at most three per client). Posed from its rest frames each frame.
local runnerFree = {}
local runnerLive = 0

local function buildRunner()
	if not AtlasRig or not AtlasRig.Build then
		return nil
	end
	local ok, model = pcall(AtlasRig.Build, KIT_ID)
	if not ok or not model or not model.PrimaryPart then
		return nil
	end
	model.Name = "S57LightRunner"
	model:SetAttribute("SpeciesId", nil)
	model:SetAttribute("OwnerUserId", nil)
	local root = model.PrimaryPart
	local rest, parts, orphans, base = {}, {}, {}, {}
	for _, d in model:GetDescendants() do
		if d:IsA("Decal") or d:IsA("Texture") or d:IsA("SurfaceGui") or d:IsA("SurfaceAppearance") or d:IsA("Script") or d:IsA("LocalScript") then
			d:Destroy()
		end
	end
	local i = 0
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			rest[p] = root.CFrame:ToObjectSpace(p.CFrame)
			p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
			if p ~= root then
				i += 1
				base[p] = p.Transparency
				p.Material = NEON
				-- Gold body with white-hot pieces at the paws, face and spine line (every third small piece).
				local small = p.Size.Magnitude < 1.6
				p.Color = if small and hash(i * 3.1) > 0.45 then CORE elseif hash(i * 1.7) > 0.7 then GOLD_HOT else GOLD
				table.insert(parts, p)
			end
		end
	end
	model.Parent = fxParent()
	local r = { model = model, root = root, rest = rest, parts = parts, base = base, alpha = -1 }
	local rig = rigOf(model)
	for _, p in parts do
		if not (rig and rig.member[p]) then
			table.insert(orphans, p)
		end
	end
	r.orphans = orphans
	return r
end

local function setRunnerAlpha(r, alpha)
	if math.abs(alpha - r.alpha) < 0.02 then
		return
	end
	r.alpha = alpha
	for _, p in r.parts do
		p.Transparency = math.max(alpha, r.base[p] or 0)
	end
end

local function acquireRunner(st)
	local r = table.remove(runnerFree) or buildRunner()
	if not r then
		return nil
	end
	runnerLive += 1
	setRunnerAlpha(r, 1)
	st.runners = st.runners or {}
	table.insert(st.runners, r)
	return r
end

-- frame: floor point and facing (-Z forward). alpha: 0 solid. motion: channel pose (built with ch/gallop).
local function poseRunner(r, frame, motion, alpha)
	if not r then
		return
	end
	if alpha >= 0.99 then
		setRunnerAlpha(r, 1)
		return
	end
	local law = warningOpacity(frame.Position)
	setRunnerAlpha(r, 1 - (1 - alpha) * law)
	r.root.CFrame = frame
	if #r.orphans > 0 then
		local f = table.create(#r.orphans)
		for k, p in r.orphans do
			f[k] = frame * r.rest[p]
		end
		Workspace:BulkMoveTo(r.orphans, f, Enum.BulkMoveMode.FireCFrameChanged)
	end
	applyPose(r.model, motion or {}, { frame = frame, rest = r.rest })
end

local function releaseRunner(r)
	setRunnerAlpha(r, 1)
	r.root.CFrame = PARK
	pcall(function()
		r.model:PivotTo(PARK)
	end)
	runnerLive -= 1
	if #runnerFree < 3 then
		table.insert(runnerFree, r)
	else
		r.model:Destroy()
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
		windupAt = kit.windupAt or payload.acceptedAt,
		releaseAt = kit.releaseAt or payload.releaseAt,
		contactAt = kit.contactAt or kit.releaseAt,
		tailUntil = kit.tailUntil or (kit.releaseAt + 1),
		footprint = kit.footprint,
		parts = kit.parts or {},
		move = kit.movement,
		origin = payload.origin,
		direction = unitFlat(payload.direction or (payload.aim and payload.origin and (payload.aim - payload.origin)) or -Vector3.zAxis),
		aim = payload.aim,
		meshes = {},
		flips = {},
		own = {},
		layers = {},
		quality = "Full",
		pulses = {},
		resolved = false,
		predisc = {},
	}
	if typeof(kit.footprint) == "table" and typeof(kit.footprint.direction) == "Vector3" then
		st.direction = unitFlat(kit.footprint.direction, st.direction)
	end
	local fp = kit.footprint
	local floorAt = (typeof(fp) == "table" and (typeof(fp.origin) == "Vector3" and fp.origin or (fp.parts and fp.parts[1] and fp.parts[1].origin))) or payload.origin
	st.floorY = if typeof(floorAt) == "Vector3" then floorAt.Y else 0
	return st
end

-- A state for ignitions this client did not see accepted (another caster's late Mark): stepped on the server clock.
local ghostSerial = 0
local function ghostState(castId)
	ghostSerial += 1
	local now = serverNow()
	local st = {
		castId = "S57ghost#" .. ghostSerial .. "#" .. tostring(castId), ghost = true, slot = "ghost", kind = "pet",
		windupAt = now, releaseAt = now, contactAt = now, tailUntil = now + 1.6,
		meshes = {}, flips = {}, own = {}, layers = {}, quality = "Reduced", pulses = {}, predisc = {}, floorY = 0,
	}
	casts[st.castId] = st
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
		givePart(p)
	end
	if st.lineSet then
		pcall(Line.End, st.lineSet)
	end
	if st.orbSet then
		pcall(Orb.End, st.orbSet)
	end
	st.lineSet, st.orbSet = nil, nil
	for _ in {} do
	end
	table.clear(st.own)
	for _, r in st.runners or {} do
		releaseRunner(r)
	end
	st.runners = nil
	if st.extra then
		for _, inst in st.extra do
			inst:Destroy()
		end
	end
	casts[st.castId] = nil
end

-- ── Footprint helpers and the hook's plant points (identical to the server's pathPoints / plantPoints) ─────────
local function partAt(st, index)
	for _, part in st.parts do
		if part.index == index then
			return part.at
		end
	end
	return st.contactAt
end

-- `plant at="path"` spiral (server AbilityMechanics pathPoints): s in [0, 1] continuous.
local function spiralPoint(fp, turns, s)
	local dir = unitFlat(fp.direction or -Vector3.zAxis)
	local side = rightOf(dir)
	local r0 = fp.radius or fp.outer or 16
	local a = math.pi + s * turns * TAU
	return fp.origin + (dir * math.cos(a) + side * math.sin(a)) * (r0 * (0.92 - 0.8 * s))
end

-- `plant at="path"` along a straight route with zigzag (fan spine for R).
local function routePoints(a, b, count, zigzag, dir)
	local side = rightOf(dir)
	local out = {}
	for i = 1, count do
		local p = a:Lerp(b, i / count)
		if zigzag then
			p += side * (zigzag * 0.5) * (if i % 2 == 1 then -1 else 1)
		end
		out[i] = p
	end
	return out
end

-- ── The footfall discs of daylight (the hook) ─────────────────────────────────────────────────────────
-- Drawn from the server's plant Marks (echo id), kept for their server lifetime, faded through law 11 and ignited as
-- pillars on the server's detonation Marks. Each disc: an umber halo (alpha), a gold rim, a white face and a short
-- pale glint, so it reads as a coin of daylight at follower distance.
local discs = {} -- echo id -> disc
local Q_DISC = 0.72 -- Q's rim discs: halo 4.7, inside the RING's 10-wide band
local DISC_R = 5.5 -- visual radius (the ignition strike is the kit's 7); halo 6.5 fits every strike shape

local function drawDisc(parts, pos, appear, out, now, seed, scale)
	local law = warningOpacity(pos)
	local pulse = 0.5 + 0.5 * math.sin(now * 8 + seed * 6)
	local show = appear * (1 - out)
	local R = DISC_R * (scale or 1)
	local function fade(t)
		return 1 - (1 - t) * law
	end
	poseDisc(parts[1], pos, (R + 1.0 * (scale or 1)) * (0.6 + 0.4 * appear), 0.12, fade(1 - 0.5 * show), 0.06)
	poseDisc(parts[2], pos, R * (0.4 + 0.6 * appear), 0.22, fade(1 - show), 0.14)
	poseDisc(parts[3], pos, R * 0.6 * (0.4 + 0.6 * appear), 0.3, fade(1 - show * (0.85 + 0.15 * pulse)), 0.2)
	poseColumn(parts[4], pos, 2.2 + 1.2 * pulse, 0.9, fade(1 - show * 0.55))
end

local function discParts()
	return { takePart(CYL, UMBER, PLASTIC), takePart(CYL, GOLD, NEON), takePart(CYL, CORE, NEON), takePart(CYL, PALE, NEON) }
end

local function removeDisc(key)
	local d = discs[key]
	if not d then
		return
	end
	discs[key] = nil
	for _, p in d.parts do
		givePart(p)
	end
	stats.discs -= 1
end

local function plantDisc(key, pos, life, ownerCast, scale)
	local now = serverNow()
	local d = discs[key]
	if d then
		d.expires = math.max(d.expires, now + life)
		return d
	end
	d = { key = key, pos = pos, born = now, expires = now + life, parts = discParts(), seed = hash(stats.discs + now), owner = ownerCast, scale = scale }
	discs[key] = d
	stats.discs += 1
	return d
end

local function nearestDisc(pos, within)
	local best, bestD = nil, within
	for key, d in discs do
		local dist = flat(d.pos - pos).Magnitude
		if dist <= bestD then
			best, bestD = key, dist
		end
	end
	return best
end

local function stepDiscs(now)
	for key, d in discs do
		if now >= d.expires then
			removeDisc(key)
		elseif d.st and not d.st.done and d.st.t and d.st.t < d.at then
			drawDisc(d.parts, d.pos, 0, 1, now, d.seed)
		else
			local appear = easeOut(window(now, d.born, d.born + 0.12), 2)
			local out = smooth(window(now, d.expires - 0.35, d.expires))
			drawDisc(d.parts, d.pos, appear, out, now, d.seed, d.scale)
		end
	end
end

-- A predicted disc a cast draws before the server plants it (E's spiral, Q's rim): own parts, from t0 to t1, handed
-- over to the server disc when the plant Mark lands near it.
local function predisc(st, pos, t0, t1, scale)
	local parts = { ownPart(st, CYL, UMBER, PLASTIC), ownPart(st, CYL, GOLD, NEON), ownPart(st, CYL, CORE, NEON), ownPart(st, CYL, PALE, NEON) }
	local rec = { pos = pos, handed = false }
	table.insert(st.predisc, rec)
	local seed = hash(#st.predisc * 2.3)
	addLayer(st, function(t)
		if t < t0 or rec.handed or t > t1 then
			for _, p in parts do
				if p then
					p.Transparency = 1
				end
			end
			return t <= t1 and not rec.handed
		end
		drawDisc(parts, pos, easeOut(window(t, t0, t0 + 0.1), 2), 0, t, seed, scale)
		stamp(st, "predisc", 1)
		return true
	end)
	return rec
end

-- ── Shared pieces ────────────────────────────────────────────────────────────────────────────────
-- A shaft of light thrown up by a paw strike (M1): a gold column with a white-hot core and an umber haze sleeve,
-- the species SunPillar bake at its foot.
local function shaft(st, foot, height, width, t0, life, name)
	local col = mesh(st, "PillarColumn", { material = NEON, color = GOLD, size = Vector3.new(width, height, width) })
	local core = mesh(st, "PillarColumn", { material = NEON, color = CORE, size = Vector3.new(width * 0.42, height, width * 0.42) })
	local haze = ownPart(st, CYL, UMBER, PLASTIC, "tube") -- legacy29 p2: half-clear umber tube (see ignite)
	local fired = false
	return function(t)
		if t < t0 then
			hide(col)
			hide(core)
			if haze then
				haze.Transparency = 1
			end
			return true
		end
		if not fired then
			fired = true
			cue("Shaft", st, foot)
			burst(st, LIB, "SunPillar", { at = cameraFacing(foot), size = height * 1.45, lifetime = 0.55, passes = if st.quality == "Reduced" then { "emissive", "core" } else nil })
			burst(st, "Energy", "SparkShower", { at = CFrame.new(foot + UP), size = height * 0.8, lifetime = 0.45 })
		end
		local k = window(t, t0, t0 + life)
		local h = height * easeOut(window(t, t0, t0 + 0.07), 2)
		local w = width * (1 - 0.55 * k)
		local law = warningOpacity(foot) -- law 11 at the shaft's foot (see ignite)
		if col then
			col:SetSize(Vector3.new(w, math.max(0.2, h), w))
			col:PivotTo(CFrame.new(foot) * CFrame.Angles(0, t * 5, 0))
			col:SetTransparency(fadeTo(clamp01(k ^ 1.5), law))
		end
		if core then
			core:SetSize(Vector3.new(w * 0.42, math.max(0.2, h * 1.04), w * 0.42))
			core:PivotTo(CFrame.new(foot))
			core:SetTransparency(fadeTo(clamp01(k * 1.5), law))
		end
		poseColumn(haze, foot, h * 0.75, width * 2.6, clamp01(0.55 + 0.45 * k))
		stamp(st, name or "shaft", h * (1 - k))
		if k >= 1 then
			free(st, col)
			free(st, core)
			return false
		end
		return true
	end
end

-- A flat fan of sun rays from `vertex` across a fan footprint (the drawn front of a fan, law 10), `n` rays.
local function sunFan(st, vertex, dir, radius, angle, t0, life, n, growFor)
	local rays = {}
	for i = 1, n do
		rays[i] = { ray = ownPart(st, BLOCK, GOLD, NEON, "pane"), core = ownPart(st, BLOCK, CORE, NEON, "pane") } -- legacy29 p2: kit panes
	end
	local half = rad(angle * 0.5) * 0.94
	local right = rightOf(dir)
	return function(t)
		local k = window(t, t0, t0 + life)
		local grow = easeOut(window(t, t0, t0 + (growFor or 0.06)), 2)
		local on = t >= t0
		for i, r in rays do
			local a = if n > 1 then -half + (i - 1) / (n - 1) * half * 2 else 0
			local d = dir * math.cos(a) + right * math.sin(a)
			local tip = vertex + d * radius * 0.97 * grow
			local wBase = (radius * math.sin(half * 2 / math.max(1, n - 1)) * 0.55) * (1 - 0.5 * k)
			poseBar(r.ray, vertex + UP * 0.12, tip + UP * 0.12, math.max(0.6, wBase), if on then clamp01(0.08 + k ^ 1.2) else 1, 0.18)
			poseBar(r.core, vertex + UP * 0.2, vertex:Lerp(tip, 0.8) + UP * 0.2, math.max(0.3, wBase * 0.3), if on then clamp01(k * 1.6) else 1, 0.2)
		end
		if on then
			stamp(st, "sunFan", radius * grow * (1 - k))
		end
		return t < t0 + life
	end
end

local function groundRing(st, center, r0, r1, t0, t1, color, thick)
	local h = mesh(st, "RingTorus", { material = NEON, color = color or GOLD, size = Vector3.new(1, 0.104, 1) * 2 * r0 })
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
		h:SetTransparency(clamp01(k ^ 1.6))
		if k >= 1 then
			free(st, h)
			return false
		end
		return true
	end
end

-- The avatar's sun glow: a small sun disc and halo at the casting hand from wind-up to just past release.
local function handGlow(st, untilT)
	if st.kind ~= "avatar" then
		return
	end
	local ball = ownPart(st, BALL, CORE, NEON)
	local halo = mesh(st, "RingTorus", { material = NEON, color = GOLD, size = Vector3.new(2.6, 0.3, 2.6) })
	addLayer(st, function(t)
		local _, hand = avatarParts(st.userId)
		local g = envelope(t, st.windupAt, untilT, 0.12, 0.15)
		if not hand or g <= 0 then
			if ball then
				ball.Transparency = 1
			end
			hide(halo)
			return t < untilT
		end
		local at = hand.Position
		if ball then
			ball.Size = Vector3.one * (0.6 + 0.8 * g)
			ball.CFrame = CFrame.new(at)
			ball.Transparency = 1 - g
		end
		if halo then
			halo:SetSize(Vector3.new(1, 0.12, 1) * (1.6 + 1.6 * g))
			halo:PivotTo(cameraFacing(at) * CFrame.Angles(math.pi / 2, 0, 0))
			halo:SetTransparency(1 - 0.85 * g)
		end
		stamp(st, "handGlow", g)
		return t < untilT
	end)
end

-- A pillar of light where a footfall disc ignites (E and Q). On the detonation frame t0 every disc shows its base
-- column (6 tall) and its flash at the disc; the climb to `height` runs `climbDelay` later (lay order, <= 0.25 s).
-- index: 1-based ignition order in this detonation (the first ones also get the Niagara bake and a ground ring).
local function ignite(st, pos, t0, climbDelay, index, height)
	stats.ignitions += 1
	height = height or 35
	local reduced = st.quality == "Reduced"
	local useMesh = index <= (if reduced then 6 else 12)
	local col = if useMesh then mesh(st, "PillarColumn", { material = NEON, color = GOLD, size = Vector3.new(11, height, 11) }) else nil
	local core = if useMesh then mesh(st, "PillarColumn", { material = NEON, color = CORE, size = Vector3.new(2.8, height, 2.8) }) else nil
	local colOwn = if not useMesh then ownPart(st, CYL, GOLD, NEON) else nil
	local coreOwn = if not useMesh then ownPart(st, CYL, CORE, NEON) else nil
	-- legacy29 p2 (11 Dec): the umber haze sleeve is a half-clear dark tube (S48 r5 ruling: a dark slab behind a hero is
	-- a panes/tube item, not smoke) on the kit BeamCylinder; past the mesh budget it stays the fallback part.
	local haze = ownPart(st, CYL, UMBER, PLASTIC, if useMesh then "tube" else nil)
	local flash = ownPart(st, CYL, CORE, NEON)
	local scorch = ownPart(st, CYL, AMBER, PLASTIC)
	local fired = false
	local climbAt = t0 + climbDelay
	addLayer(st, function(t)
		if t < t0 then
			return true
		end
		if not fired then
			fired = true
			cue("Ignite", st, pos)
			if index <= (if reduced then 2 else 5) then
				burst(st, LIB, "SunPillar", { at = cameraFacing(pos), size = height * 1.45, lifetime = 0.8, passes = if reduced then { "emissive", "core" } else nil })
			end
			if index <= (if reduced then 2 else 6) then
				burst(st, "Impact", "ShockRingGround", { at = CFrame.new(pos), size = 18, lifetime = 0.5, color = TINT })
			end
		end
		-- Base column on the detonation frame, climb to the peak in lay order, hold, thin and fade.
		local base = 6 * easeOut(window(t, t0, t0 + 0.03), 2)
		local climb = easeOut(window(t, climbAt, climbAt + 0.08), 2)
		local h = base + (height - base) * climb
		local fade = window(t, climbAt + 0.5, climbAt + 1.1)
		-- An older disc right under the follow camera (a trail behind the caster) erupts as a ghost, so the pillar never
		-- walls the camera off from the caster (law 8); full strength from 22 studs out.
		local camera = Workspace.CurrentCamera
		if camera then
			local near = clamp01((flat(pos - camera.CFrame.Position).Magnitude - 8) / 14)
			-- ...and one standing on the local avatar (the last stride of an F trail) ghosts too: it would hide the caster.
			local character = player and player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if root then
				near = math.min(near, clamp01((flat(pos - root.Position).Magnitude - 5) / 8))
			end
			fade = math.max(fade, 0.78 * (1 - near))
		end
		local w = 11 * (1 - 0.6 * fade)
		-- Law 11 sampled at the pillar's own foot every frame as well (gate 4 found a 3-sample opaque PillarColumn
		-- streak when only the per-part pass at the column centre applied).
		local law = warningOpacity(pos)
		if col then
			col:SetSize(Vector3.new(w, math.max(0.3, h), w))
			col:PivotTo(CFrame.new(pos) * CFrame.Angles(0, t * 4 + index, 0))
			col:SetTransparency(fadeTo(clamp01(fade ^ 1.3), law))
		end
		if core then
			core:SetSize(Vector3.new(w * 0.4, math.max(0.3, h * 1.03), w * 0.4))
			core:PivotTo(CFrame.new(pos))
			core:SetTransparency(fadeTo(clamp01(fade * 1.5), law))
		end
		poseColumn(colOwn, pos, h, w * 0.9, fadeTo(clamp01(fade ^ 1.3), law))
		poseColumn(coreOwn, pos, h * 1.02, w * 0.36, fadeTo(clamp01(fade * 1.5), law))
		poseColumn(haze, pos, h * 0.6, 9.5 * (1 + 0.3 * fade), clamp01(0.62 + 0.38 * fade))
		local fl = window(t, t0, t0 + 0.22)
		poseDisc(flash, pos, DISC_R + 2.5 * fl, 0.3, clamp01(fl ^ 0.8), 0.25)
		poseDisc(scorch, pos, DISC_R + 1.5, 0.1, clamp01(0.45 + 0.55 * window(t, t0 + 0.3, t0 + 1.5)), 0.05)
		stamp(st, "pillar", h * (1 - fade))
		if t > climbAt + 1.5 then
			free(st, col)
			free(st, core)
			return false
		end
		return true
	end)
end

-- ── Move scripts ─────────────────────────────────────────────────────────────────────────────────
local Moves = {}

-- M1 · Sunstep. Four short dashes in a zigzag (real Dash per beat). Each paw strike leaves a disc (the server's plant
-- at the dash end) and throws a shaft of light 12 tall; the footprint flashes as sun rays (fan beats), a sun stamp
-- (beat 3) or a light lane (finisher: twin shafts 16 tall and a sunburst).
function Moves.M1(st)
	handGlow(st, st.contactAt + 0.1)
	local beat = st.beat or 1
	local fp = st.footprint or {}
	local move = st.move
	local strike = if move and typeof(move.to) == "Vector3" then move.to elseif typeof(fp.origin) == "Vector3" then fp.origin else (st.origin or Vector3.zero)
	strike = floorBelow(strike)
	local from = if move and typeof(move.from) == "Vector3" then move.from else strike - st.direction * 6
	local dir = unitFlat(strike - from, st.direction)
	local right = rightOf(dir)
	local t0 = st.contactAt
	local moveStart = (move and move.start) or st.releaseAt
	local moveEnd = (move and move.finish) or st.contactAt
	-- 1. The dash streak: a gold sheaf of speed lines between the dash ends while the caster crosses.
	local sheaf = mesh(st, "StreakSheaf", { material = NEON, color = GOLD_HOT, size = Vector3.new(2.2, 1.2, 7) })
	addLayer(st, function(t)
		if not sheaf then
			return false
		end
		local on = envelope(t, moveStart - 0.02, moveEnd + 0.22, 0.03, 0.2)
		if on <= 0 then
			sheaf:SetTransparency(1)
			return t < moveEnd + 0.25
		end
		local head = from:Lerp(strike, window(t, moveStart, moveEnd))
		local len = math.max(2, flat(head - from).Magnitude)
		sheaf:SetSize(Vector3.new(2.4, 1.4, len))
		sheaf:PivotTo(CFrame.lookAt(head - dir * len * 0.5 + UP * 2.2, head + UP * 2.2))
		sheaf:SetTransparency(1 - on * 0.9)
		stamp(st, "dashSheaf", on)
		return true
	end)
	-- 2. The paw strike: shaft(s), footprint flash and dust.
	if not st.finisher then
		local paw = if beat == 2 then 1.4 else -1.4
		addLayer(st, shaft(st, strike + right * paw, 12, 3.6, t0, 0.42))
		if fp.kind == "fan" and typeof(fp.origin) == "Vector3" then
			addLayer(st, sunFan(st, fp.origin, unitFlat(fp.direction or dir), fp.radius or 24, fp.angle or 120, t0, 0.32, if st.quality == "Reduced" then 5 else 7))
		elseif typeof(fp.origin) == "Vector3" then
			-- Beat 3: a sun stamp, a disc flash the size of the footprint with eight short rays.
			local disc = ownPart(st, CYL, PALE, NEON)
			local radius = fp.radius or 13.6
			addLayer(st, sunFan(st, fp.origin, dir, radius, 360, t0, 0.3, 8, 0.05))
			addLayer(st, function(t)
				if t < t0 then
					return true
				end
				local k = window(t, t0, t0 + 0.3)
				poseDisc(disc, fp.origin, radius * 0.55 * easeOut(window(t, t0, t0 + 0.05)), 0.16, clamp01(0.1 + k ^ 1.3), 0.15)
				return k < 1
			end)
		end
		addLayer(st, function(t)
			if t >= t0 and not st.dusted then
				st.dusted = true
				burst(st, "Impact", "DustSkirt", { at = CFrame.new(strike), size = 10, lifetime = 0.5, color = TINT })
			end
			return t < t0 + 0.1
		end)
	else
		addLayer(st, shaft(st, strike + right * 2.2, 16, 4.4, t0, 0.5, "finisherShaft"))
		addLayer(st, shaft(st, strike - right * 2.2, 16, 4.4, t0 + 0.03, 0.5, "finisherShaft"))
		local star = mesh(st, "StarBurst", { material = NEON, color = GOLD, size = Vector3.new(14, 15, 14) })
		local starCore = mesh(st, "StarBurst", { material = NEON, color = CORE, size = Vector3.new(9, 10, 9) })
		local lane = ownPart(st, BLOCK, PALE, NEON)
		local laneCore = ownPart(st, BLOCK, CORE, NEON)
		local laneHaze = ownPart(st, BLOCK, UMBER, PLASTIC)
		local lo = if typeof(fp.origin) == "Vector3" then fp.origin else strike
		local ld = unitFlat(fp.direction or dir)
		local len, wid = fp.length or 50, fp.width or 16
		addLayer(st, groundRing(st, strike, 2, 6.6, t0, t0 + 0.4, GOLD, 1))
		addLayer(st, function(t)
			if t < t0 then
				hide(star)
				hide(starCore)
				return true
			end
			if not st.blasted then
				st.blasted = true
				cue("FinisherBurst", st, strike)
				burst(st, "Energy", "Starburst", { at = cameraFacing(strike + UP * 7), size = 22, lifetime = 0.5, color = TINT })
				burst(st, "Impact", "DustSkirt", { at = CFrame.new(strike), size = 16, lifetime = 0.7, color = TINT })
			end
			local k = window(t, t0, t0 + 0.45)
			local grow = easeOut(window(t, t0, t0 + 0.07), 2)
			if star then
				star:SetSize(Vector3.new(14, 15, 14) * (0.4 + 0.6 * grow) * (1 + 0.2 * k))
				star:PivotTo(CFrame.new(strike + UP * 7.5) * CFrame.Angles(0, t * 3, 0))
				star:SetTransparency(clamp01(k ^ 1.3))
			end
			if starCore then
				starCore:SetSize(Vector3.new(9, 10, 9) * (0.4 + 0.6 * grow))
				starCore:PivotTo(CFrame.new(strike + UP * 6.5) * CFrame.Angles(0, -t * 4, 0))
				starCore:SetTransparency(clamp01((k - 0.2) * 1.8))
			end
			-- The light lane: the finisher's footprint flashes and fades from the near end out.
			local lk = window(t, t0, t0 + 0.4)
			local reach = len * easeOut(window(t, t0, t0 + 0.08), 2)
			poseBar(lane, lo + UP * 0.12, lo + ld * reach + UP * 0.12, wid * 0.96, clamp01(0.08 + lk ^ 1.2), 0.18)
			poseBar(laneCore, lo + UP * 0.2, lo + ld * reach * 0.85 + UP * 0.2, wid * 0.35, clamp01(lk * 1.6), 0.2)
			poseBar(laneHaze, lo + UP * 0.06, lo + ld * reach + UP * 0.06, wid * 1.05, clamp01(0.5 + 0.5 * lk), 0.1)
			stamp(st, "finisherBurst", 16 * grow * (1 - k))
			if k >= 1 then
				free(st, star)
				free(st, starCore)
				return false
			end
			return true
		end)
	end
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, st.releaseAt)) * (1 - smooth(window(t, moveStart, moveStart + 0.05)))
		local dash = envelope(t, moveStart - 0.02, moveEnd + 0.04, 0.04, 0.06)
		local hit = envelope(t, t0 - 0.03, t0 + 0.22, 0.03, 0.18)
		crouch(motion, load * 0.8)
		stretch(motion, dash)
		local lead = if beat == 2 then "foreR" else "foreL"
		if st.finisher then
			ch(motion, "foreL", rot(-34, 0, 0), hit)
			ch(motion, "foreR", rot(-34, 0, 0), hit)
			ch(motion, "head", rot(18, 0, 0), hit)
			rootAdd(motion, CFrame.new(0, -0.4 * hit, 0))
		else
			ch(motion, lead, rot(-40, 0, 0), hit)
			ch(motion, "head", rot(10, (if beat == 2 then -1 else 1) * 14, 0), hit)
		end
		ch(motion, "tail", rot(10, (if beat == 2 then 1 else -1) * 26, 0), dash + hit)
		ch(motion, "spine", rot(0, (if beat == 2 then -1 else 1) * 10, 0), hit)
	end
end

-- The light runner's path helpers: frame at a floor point facing `forward`.
local function runnerFrame(pos, forward)
	return CFrame.lookAt(pos, pos + unitFlat(forward))
end

-- E · Sunwheel peal. The light runner sprints an inward spiral over the target during the wind-up, laying nine discs
-- (predicted from the server's spiral). On the detonation every standing disc of this caster, older ones first then the
-- spiral in lay order, erupts as a pillar of light 35 tall; a spinning sunwheel glyph fills the footprint, the disc
-- of daylight flashes under it and the dust and umber smoke roll out.
local SPIRAL_TURNS, SPIRAL_COUNT = 1.25, 9

function Moves.E(st)
	handGlow(st, st.releaseAt + 0.1)
	local fp = st.footprint or {}
	local centre = floorBelow(if typeof(fp.origin) == "Vector3" then fp.origin else (st.aim or st.origin))
	local spiralFp = { origin = centre, direction = fp.direction or st.direction, radius = fp.radius or 22 }
	local R = spiralFp.radius
	local reduced = st.quality == "Reduced"
	local runStart, runEnd = st.windupAt + 0.22, st.releaseAt - 0.04
	-- Pre-discs where the runner lays them (the server plants the same points on the detonation frame).
	for i = 1, SPIRAL_COUNT do
		local s = (i - 1) / (SPIRAL_COUNT - 1)
		local pos = floorBelow(spiralPoint(spiralFp, SPIRAL_TURNS, s))
		predisc(st, pos, runStart + s * (runEnd - runStart), st.contactAt + 0.02)
	end
	-- 1. The runner: from the caster to the rim (0.17 s), round the inward spiral, then up out of the centre.
	local runner = acquireRunner(st)
	local startPos
	local trailA, trailB = attachment(st, centre), attachment(st, centre)
	local trail = beam(st, "Energy", "BeamStrip", trailA, trailB, { width = 3.4, textureSpeed = 4, color = TINT })
	local prevPos = {}
	addLayer(st, function(t)
		startPos = startPos or casterFeet(st)
		local alpha = 1
		local pos, fwd = nil, st.direction
		if t >= st.windupAt + 0.05 and t < runStart then
			local k = window(t, st.windupAt + 0.05, runStart)
			local rim = spiralPoint(spiralFp, SPIRAL_TURNS, 0)
			pos = startPos:Lerp(rim, k)
			fwd = rim - startPos
			alpha = 1 - easeOut(k * 3, 2) * 0.95
		elseif t >= runStart and t < runEnd + 0.12 then
			local s = window(t, runStart, runEnd)
			pos = spiralPoint(spiralFp, SPIRAL_TURNS, s)
			fwd = spiralPoint(spiralFp, SPIRAL_TURNS, math.min(1, s + 0.02)) - spiralPoint(spiralFp, SPIRAL_TURNS, math.max(0, s - 0.02))
			pos = floorBelow(pos)
			alpha = 0.05 + 0.9 * window(t, runEnd, runEnd + 0.12)
		end
		if pos then
			local motion = {}
			gallop(motion, (t - st.windupAt) * 7, 1, 1)
			stretch(motion, 0.4)
			poseRunner(runner, runnerFrame(pos, fwd), motion, alpha)
			table.insert(prevPos, 1, { t = t, p = pos })
			if #prevPos > 12 then
				table.remove(prevPos)
			end
			local tail = prevPos[#prevPos].p
			trailA.WorldPosition = tail + UP * 2.4
			trailB.WorldPosition = pos + UP * 2.4
			stamp(st, "runner", 1 - alpha)
		else
			poseRunner(runner, nil, nil, 1)
			if trail and t > runEnd + 0.2 then
				stopFlip(trail)
				trail = nil
			end
		end
		return t < runEnd + 0.25
	end)
	-- 2. The sunwheel glyph: a gold spiral disc spinning over the footprint, brightest at the detonation.
	local glyph = mesh(st, "SpiralDisc", { material = NEON, color = GOLD, size = Vector3.new(2 * R, 0.6, 2 * R) })
	local glyphCore = mesh(st, "SpiralDisc", { material = NEON, color = CORE, size = Vector3.new(R, 0.5, R) })
	local dayDisc = ownPart(st, CYL, PALE, NEON)
	local smoke = ownPart(st, CYL, UMBER, PLASTIC)
	addLayer(st, function(t)
		local build = smooth(window(t, runStart, st.contactAt))
		local fade = window(t, st.contactAt + 0.2, st.contactAt + 1.2)
		local show = build * (1 - fade)
		if glyph then
			glyph:SetSize(Vector3.new(2 * R * 0.94, 0.6, 2 * R * 0.94))
			glyph:PivotTo(CFrame.new(centre + UP * 0.2) * CFrame.Angles(0, -t * (2 + 6 * build), 0))
			glyph:SetTransparency(1 - show * 0.85)
		end
		if glyphCore then
			glyphCore:SetSize(Vector3.new(R * 0.9, 0.5, R * 0.9))
			glyphCore:PivotTo(CFrame.new(centre + UP * 0.3) * CFrame.Angles(0, t * 5, 0))
			glyphCore:SetTransparency(1 - show * envelope(t, st.releaseAt - 0.1, st.contactAt + 0.5, 0.1, 0.4))
		end
		local flashK = window(t, st.contactAt, st.contactAt + 0.6)
		poseDisc(dayDisc, centre, R * 0.95 * easeOut(window(t, st.contactAt, st.contactAt + 0.06)), 0.16, if t < st.contactAt then 1 else clamp01(0.15 + flashK ^ 1.1), 0.12)
		poseDisc(smoke, centre, R * 1.0, 0.08, if t < st.contactAt then 1 else clamp01(0.5 + 0.5 * window(t, st.contactAt + 0.4, st.tailUntil)), 0.04)
		stamp(st, "sunGlyph", R * show)
		if t >= st.contactAt and not st.boomed then
			st.boomed = true
			cue("Peal", st, centre)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(centre), size = 2 * R + 6, lifetime = 0.7, color = TINT })
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(centre), size = 2 * R, lifetime = 0.9, color = TINT })
			burst(st, "Energy", "RingPulse", { at = CFrame.new(centre + UP * 34), size = 2 * R + 14, flat = true, lifetime = 0.8, color = TINT })
			if not reduced then
				burst(st, "Impact", "CraterRim", { at = CFrame.new(centre), size = 2 * R * 0.8, lifetime = 1.6, color = TINT })
				burst(st, "Impact", "SmokeLinger", { at = CFrame.new(centre), size = 2 * R, lifetime = 1.4, color = TINT })
			end
		end
		return t < st.tailUntil
	end)
	addLayer(st, groundRing(st, centre, 4, R + 1, st.contactAt, st.contactAt + 0.55, CORE, 1.4))
	st.perform = function(t, motion)
		local coil = smooth(window(t, st.windupAt, st.releaseAt - 0.1)) * (1 - smooth(window(t, st.releaseAt - 0.1, st.releaseAt + 0.05)))
		local launch = envelope(t, st.releaseAt - 0.08, st.contactAt + 0.5, 0.08, 0.35)
		crouch(motion, coil)
		ch(motion, "head", rot(-10, 0, 0), coil)
		stretch(motion, launch)
		ch(motion, "head", rot(26, 0, 0), launch) -- head thrown up to the pillars
		ch(motion, "jaw", rot(-24, 0, 0), launch)
		rootAdd(motion, CFrame.new(0, 1.2 * launch, 0) * rot(10 * launch, 0, 0))
	end
end

-- F · Stride exposure. One straight sprint (real Dash 80 in 0.16 s). The cheetah becomes a line of light: the light
-- runner and a solid gold line from the dash start to it. On contact the lane is bleached white for a frame and bursts
-- into a wall of light 14 tall along its length (StrideBurst bakes), leaving an umber scorch band and six discs.
function Moves.F(st)
	handGlow(st, st.releaseAt + 0.05)
	local fp = st.footprint or {}
	local move = st.move or {}
	local lo = floorBelow(if typeof(fp.origin) == "Vector3" then fp.origin else (st.origin or Vector3.zero))
	local ld = unitFlat(fp.direction or st.direction)
	local right = rightOf(ld)
	local len, wid = fp.length or 95, fp.width or 26
	local from = if typeof(move.from) == "Vector3" then move.from else lo
	local to = if typeof(move.to) == "Vector3" then move.to else lo + ld * 80
	local ms, mf = move.start or st.releaseAt, move.finish or (st.releaseAt + 0.16)
	local c = st.contactAt
	local reduced = st.quality == "Reduced"
	-- 1. Wind-up: heat at the feet (gold sparks, skid dust) while the body coils.
	addLayer(st, function(t)
		if t >= st.windupAt + 0.05 and not st.heat then
			st.heat = true
			burst(st, "Impact", "SkidDust", { at = CFrame.new(from), size = 10, lifetime = 0.5, direction = -ld, color = TINT })
			burst(st, "Energy", "MuzzleFlare", { at = cameraFacing(from + UP * 2), size = 8, lifetime = 0.35, color = TINT })
		end
		return t < st.windupAt + 0.1
	end)
	-- 2. The line of light and the runner at its head during the dash.
	local runner = acquireRunner(st)
	local line = ownPart(st, BLOCK, GOLD, NEON, "line")
	local lineCore = ownPart(st, BLOCK, CORE, NEON, "line")
	addLayer(st, function(t)
		if t < ms - 0.02 then
			poseRunner(runner, nil, nil, 1)
			return true
		end
		local k = window(t, ms, mf)
		local head = floorBelow(from:Lerp(to, k))
		local fade = window(t, mf, c + 0.18)
		local motion = {}
		stretch(motion, 1)
		poseRunner(runner, runnerFrame(head, ld), motion, if t <= mf + 0.04 then 0.05 else 0.05 + 0.95 * window(t, mf + 0.04, mf + 0.14))
		poseBar(line, from + UP * 2.6, head + UP * 2.6, 2.2 * (1 - 0.6 * fade), clamp01(0.02 + fade ^ 0.8), 2.6 * (1 - 0.6 * fade))
		poseBar(lineCore, from + UP * 2.6, head + UP * 2.6, 0.9 * (1 - fade), clamp01(fade * 1.4), 1.1 * (1 - fade))
		stamp(st, "lightLine", flat(head - from).Magnitude * (1 - fade))
		return t < c + 0.2
	end)
	-- 3. Bleach and burst: the lane footprint flashes white, then the wall of light stands 14 tall along it.
	local bleach = ownPart(st, BLOCK, CORE, NEON)
	local scorch = ownPart(st, BLOCK, UMBER, PLASTIC)
	local segN = if reduced then 8 else 12
	local segs = {}
	for i = 1, segN do
		segs[i] = { slab = ownPart(st, BLOCK, GOLD, NEON, "pane"), core = ownPart(st, BLOCK, CORE, NEON, "pane"), seed = hash(i * 5.3) }
	end
	addLayer(st, function(t)
		if t < c then
			return true
		end
		if not st.burstFired then
			st.burstFired = true
			cue("Exposure", st, lo + ld * len * 0.5)
			local n = if reduced then 3 else 6
			for i = 1, n do
				burst(st, LIB, "StrideBurst", { at = CFrame.new(lo + ld * (len * (i - 0.5) / n)), size = 40, lifetime = 0.8, direction = ld,
					passes = if reduced then { "emissive", "core" } else nil })
			end
			burst(st, "Impact", "SkidDust", { at = CFrame.new(to), size = 16, lifetime = 0.8, direction = ld, color = TINT })
		end
		local b = window(t, c, c + 0.07) -- the frame of white
		local k = window(t, c + 0.04, c + 0.7)
		poseBar(bleach, lo + UP * 0.15, lo + ld * len + UP * 0.15, wid * 0.98, if t < c + 0.07 then 0 else clamp01(0.2 + k ^ 0.9), 0.2)
		bleach.Color = CORE:Lerp(GOLD_HOT, b)
		poseBar(scorch, lo + UP * 0.05, lo + ld * len + UP * 0.05, wid * 1.02, clamp01(0.42 + 0.58 * window(t, c + 0.3, st.tailUntil)), 0.08)
		local rise = easeOut(window(t, c + 0.02, c + 0.09), 2)
		local segLen = len / segN
		local camera = Workspace.CurrentCamera
		local camPos = camera and camera.CFrame.Position
		for i, s in segs do
			-- Herringbone fins on the two lane edges (lead's end-on rule): each fin turned 50 deg off the lane, alternating
			-- sides, so from the follow camera behind the sprint the wall shows its faces; the middle third of the lane (the
			-- camera-to-caster corridor) stays clear, and a fin within 16 studs of the camera fades to a ghost.
			local side = if i % 2 == 1 then -1 else 1
			local mid = lo + ld * (segLen * (i - 0.5)) + right * (side * wid * (0.3 + 0.1 * s.seed))
			local finDir = (ld * math.cos(rad(50)) + right * side * math.sin(rad(50))).Unit
			local crumble = window(t, c + 0.25 + s.seed * 0.15, c + 0.75 + s.seed * 0.1)
			local h = 14 * rise * (1 - 0.5 * crumble) * (0.9 + 0.2 * s.seed)
			s.foot = s.foot or floorBelow(mid)
			local foot = s.foot
			local near = if camPos then clamp01((flat(foot - camPos).Magnitude - 6) / 12) else 1
			local ghost = 1 - 0.75 * near -- 1 at the camera, 0.25 beyond 18 studs
			if s.slab then
				s.slab.Size = Vector3.new(1.4, math.max(0.2, h), segLen * 1.1)
				s.slab.CFrame = CFrame.lookAt(foot + UP * (h * 0.5), foot + UP * (h * 0.5) + finDir)
				s.slab.Transparency = if t < c + 0.02 then 1 else clamp01(math.max(crumble ^ 1.2, ghost - 0.25))
			end
			if s.core then
				s.core.Size = Vector3.new(0.6, math.max(0.2, h * 0.8), segLen * 0.8)
				s.core.CFrame = CFrame.lookAt(foot + UP * (h * 0.42), foot + UP * (h * 0.42) + finDir) + finDir:Cross(UP) * 0.5 * side
				s.core.Transparency = if t < c + 0.02 then 1 else clamp01(math.max(crumble * 1.6, ghost - 0.25))
			end
		end
		stamp(st, "lightWall", 14 * rise * (1 - k))
		return t < st.tailUntil
	end)
	st.perform = function(t, motion)
		local coil = smooth(window(t, st.windupAt, ms)) * (1 - smooth(window(t, ms - 0.02, ms + 0.03)))
		local run = envelope(t, ms - 0.02, mf + 0.05, 0.03, 0.05)
		local skid = envelope(t, mf, c + 0.45, 0.04, 0.3)
		crouch(motion, coil)
		stretch(motion, run)
		ch(motion, "foreL", rot(-30, 0, 0), skid)
		ch(motion, "foreR", rot(-26, 0, 0), skid)
		ch(motion, "hindL", rot(24, 0, 0), skid)
		ch(motion, "hindR", rot(28, 0, 0), skid)
		ch(motion, "head", rot(14, 0, 0), skid)
		ch(motion, "tail", rot(30, 20, 0), skid)
		rootAdd(motion, CFrame.new(0, -0.3 * skid, 0) * rot(8 * skid, 0, 0))
	end
end

-- R · Golden cadence. It runs on the spot, legs a blur (the pet, or the light runner beside the avatar), and kicks
-- twelve discs forward in a second, each skipping out in a high gold arc (peak 18) and a short skip to its spot on
-- the fan spine, where the server plants the footfall discs at the sweep's end. Sun rays sweep the fan with the front.
function Moves.R(st)
	handGlow(st, st.contactAt + 0.9)
	local fp = st.footprint or {}
	local vertex = floorBelow(if typeof(fp.origin) == "Vector3" then fp.origin else (st.origin or Vector3.zero))
	local dir = unitFlat(fp.direction or st.direction)
	local right = rightOf(dir)
	local radius, angle = fp.radius or 32, fp.angle or 140
	local sweepDur = (fp.sweep and fp.sweep.duration) or 0.9
	local c = st.contactAt
	local reduced = st.quality == "Reduced"
	local landings = routePoints(vertex, vertex + dir * radius, 12, 9, dir)
	-- 1. The runner beside the avatar (avatar casts); a pet cast runs on the spot in its own body.
	local runner = if st.kind == "avatar" then acquireRunner(st) else nil
	local blurL = mesh(st, "RingTorus", { material = NEON, color = GOLD_HOT, size = Vector3.new(5, 0.4, 5), transparency = 0.4 })
	local blurR = mesh(st, "RingTorus", { material = NEON, color = GOLD_HOT, size = Vector3.new(5, 0.4, 5), transparency = 0.4 })
	local runEnd = c + sweepDur + 0.1
	local function kickPoint()
		if st.kickAt == st.t and st.kickPoint then
			return st.kickPoint
		end
		local feet = casterFeet(st)
		st.kickAt = st.t
		st.kickPoint = if runner then feet + right * 2 + dir * 6.5 else feet + dir * 3.2
		return st.kickPoint
	end
	addLayer(st, function(t)
		local on = envelope(t, st.windupAt + 0.05, runEnd, 0.1, 0.15)
		local feet = casterFeet(st)
		local body = if runner then feet + right * 2 + dir * 3.5 else feet -- inside the fan (law 10 drawn edge)
		if runner then
			local motion = {}
			gallop(motion, (t - st.windupAt) * 12, 1.15, 1)
			poseRunner(runner, runnerFrame(body, dir), motion, 1 - on * 0.92)
		end
		for i, h in { blurL, blurR } do
			if h then
				local s = if i == 1 then -1 else 1
				local at = body + right * s * 1.6 + UP * 2.6 - dir * 0.5
				h:SetSize(Vector3.new(5.4, 0.36, 5.4))
				h:PivotTo(CFrame.fromMatrix(at, dir, right * s) * CFrame.Angles(0, t * 40, 0))
				h:SetTransparency(1 - on * 0.6)
			end
		end
		if on > 0 and not reduced and t >= (st.dustAt or 0) then
			st.dustAt = t + 0.25
			burst(st, "Impact", "SkidDust", { at = CFrame.new(body - dir * 3), size = 9, lifetime = 0.5, direction = -dir, color = TINT })
		end
		stamp(st, "legBlur", on)
		return t < runEnd + 0.2
	end)
	-- 2. Twelve kicked discs, one per stride, with their arcs.
	local segMain = if reduced then 6 else 9
	local segSkip = if reduced then 2 else 4
	for k = 1, 12 do
		local tk = c + (k - 1) / 12 * sweepDur
		local land = floorBelow(landings[k])
		local apex = 16.5 + 2 * hash(k * 1.9)
		-- The big hop fans out across the footprint (left and right alternately, lead's end-on rule: arcs thrown straight
		-- down the view axis stack into one column), then a short skip carries the stone back to its spot on the spine.
		local order = if k % 2 == 1 then (k + 1) / 2 else 13 - k / 2 -- 1, 12, 2, 11, ...: alternating sides
		local fanA = rad(-62 + 124 * (order - 1) / 11)
		local fanR = radius * (0.42 + 0.3 * hash(k * 4.3))
		local hop = floorBelow(vertex + (dir * math.cos(fanA) + right * math.sin(fanA)) * fanR)
		local flight, skipT = 0.26, 0.12
		local stone = ownPart(st, CYL, CORE, NEON, "disc")
		local rim = ownPart(st, CYL, GOLD, NEON, "disc")
		local arcs = {}
		for i = 1, segMain + segSkip do
			arcs[i] = ownPart(st, BLOCK, if i % 3 == 0 then PALE else GOLD, NEON, "line")
		end
		local o, mid
		local fired = false
		local function arcPoint(s)
			if s <= 1 then
				return o:Lerp(mid, s) + UP * (apex * 4 * s * (1 - s))
			end
			local u = s - 1
			return mid:Lerp(land, u) + UP * (3.5 * 4 * u * (1 - u))
		end
		addLayer(st, function(t)
			if t < tk then
				o = kickPoint()
				mid = hop
				return true
			end
			if not fired then
				fired = true
				cue("Kick", st, o)
				if k % (if reduced then 4 else 2) == 1 then
					burst(st, "Energy", "MuzzleFlare", { at = cameraFacing(o + UP * 1.5), size = 7, lifetime = 0.3, color = TINT })
				end
			end
			-- s: 0..1 main arc, 1..2 skip.
			local s
			if t < tk + flight then
				s = window(t, tk, tk + flight)
			else
				s = 1 + window(t, tk + flight, tk + flight + skipT)
			end
			local p = arcPoint(s)
			local landed = t >= tk + flight + skipT
			local fade = window(t, tk + flight + skipT + 0.45, tk + flight + skipT + 0.8)
			local spin = t * 18 + k
			if landed then
				poseDisc(rim, land, 2.6, 0.2, clamp01(fade), 0.15)
				poseDisc(stone, land, 1.6, 0.26, clamp01(fade), 0.2)
				if not st["skip" .. k] then
					st["skip" .. k] = true
					burst(st, "Energy", "SparkShower", { at = CFrame.new(land + UP), size = 6, lifetime = 0.4, color = TINT })
				end
			else
				if rim then
					rim.Size = Vector3.new(0.3, 5.2, 5.2)
					rim.CFrame = CFrame.new(p + UP * 0.5) * CFrame.Angles(spin, 0, 0.5) * Z90
					rim.Transparency = 0
				end
				if stone then
					stone.Size = Vector3.new(0.4, 3.2, 3.2)
					stone.CFrame = CFrame.new(p + UP * 0.5) * CFrame.Angles(spin, 0, 0.5) * Z90
					stone.Transparency = 0
				end
			end
			-- The arc trail: segments behind the stone, fading after it lands.
			for i, seg in arcs do
				local s0 = if i <= segMain then (i - 1) / segMain else 1 + (i - 1 - segMain) / segSkip
				local s1 = if i <= segMain then i / segMain else 1 + (i - segMain) / segSkip
				if s < s0 then
					if seg then
						seg.Transparency = 1
					end
				else
					local a, b = arcPoint(s0), arcPoint(math.min(s1, s))
					local age = window(t, tk + (s0 / 2) * (flight + skipT), tk + (s0 / 2) * (flight + skipT) + 0.95)
					poseBar(seg, a, b, (if i <= segMain then 2.2 else 1.2) * (1 - 0.45 * age), clamp01(math.max(age ^ 1.6, fade)), nil)
				end
			end
			stamp(st, "skipArcs", apex * (1 - fade) * (if s <= 1 then 1 else 0.6))
			return fade < 1
		end)
	end
	-- 3. The fan: sun rays sweeping out with the server's front, and an umber dust haze under the kicks.
	addLayer(st, sunFan(st, vertex, dir, radius, angle, c, sweepDur + 0.25, if reduced then 5 else 9, sweepDur))
	local haze = ownPart(st, CYL, UMBER, PLASTIC)
	addLayer(st, function(t)
		if t < c then
			return true
		end
		local k = window(t, c, st.tailUntil)
		poseDisc(haze, vertex + dir * radius * 0.6, radius * 0.36 * easeOut(window(t, c, c + sweepDur)), 0.06, clamp01(0.55 + 0.45 * k), 0.04)
		return t < st.tailUntil
	end)
	st.perform = function(t, motion)
		local on = envelope(t, st.windupAt + 0.05, runEnd, 0.1, 0.15)
		gallop(motion, (t - st.windupAt) * 12, 1.2, on)
		ch(motion, "head", rot(-6, 0, 0), on)
		ch(motion, "tail", rot(-30, 0, 0), on)
		ch(motion, "earL", rot(-28, 0, 0), on)
		ch(motion, "earR", rot(-28, 0, 0), on)
	end
end

-- ── Q · Noon sprint ──────────────────────────────────────────────────────────────────────────────
-- The noon sky: one per client. The first Noon sprint on screen raises it; a second Q while it is up extends it.
-- A hard white-gold grade (brighter, high contrast, warm), eased in over 0.12 s (one brightness change, never a
-- flash) and out over 0.7 s.
local noonSky = nil

local function acquireNoon(st)
	if st.kind ~= "avatar" or not player or st.userId ~= player.UserId then
		return nil
	end
	if noonSky and not noonSky.done then
		noonSky.untilAt = math.max(noonSky.untilAt, st.tailUntil)
		noonSky.reused = (noonSky.reused or 0) + 1
		return noonSky
	end
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "S57NoonGrade"
	grade.Enabled = true
	grade.Parent = Lighting
	noonSky = { startAt = st.windupAt + 0.12, untilAt = st.tailUntil, grade = grade, center = st.centre }
	-- The sky itself: the scene Atmosphere is pushed to a white noon glare (density, haze and glare up, white-gold colour)
	-- and restored exactly when the sky ends. Its original values are kept here, one per client.
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmosphere then
		noonSky.atmosphere = atmosphere
		noonSky.atmo0 = { Density = atmosphere.Density, Haze = atmosphere.Haze, Glare = atmosphere.Glare, Color = atmosphere.Color, Decay = atmosphere.Decay }
	end
	return noonSky
end

local function stepNoon(now)
	local sk = noonSky
	if not sk then
		return
	end
	if now > sk.untilAt + 0.05 then
		sk.done = true
		sk.grade:Destroy()
		if sk.atmosphere and sk.atmo0 then
			for key, value in sk.atmo0 do
				sk.atmosphere[key] = value
			end
		end
		noonSky = nil
		return
	end
	local v = smooth(window(now, sk.startAt, sk.startAt + 0.12)) * (1 - smooth(window(now, sk.untilAt - 0.7, sk.untilAt)))
	sk.value = v
	-- Pulled back (lead review): a hard, clear noon, not a beige wash; the white and gold come from the wheel.
	sk.grade.Brightness = 0.02 * v
	sk.grade.Contrast = 0.22 * v
	sk.grade.Saturation = 0.1 * v
	sk.grade.TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(255, 250, 238), v)
	local a, a0 = sk.atmosphere, sk.atmo0
	if a and a0 then
		a.Density = a0.Density + (0.2 - a0.Density) * v
		a.Haze = a0.Haze + (1.1 - a0.Haze) * v
		a.Glare = a0.Glare + (0.5 - a0.Glare) * v
		a.Color = a0.Color:Lerp(Color3.fromRGB(250, 252, 255), v)
		a.Decay = a0.Decay:Lerp(Color3.fromRGB(240, 236, 228), v)
	end
end

-- Wheel frame: contact point on the floor, travel direction, radius, roll angle and tilt (0 upright .. 1 flat, tipping
-- toward `inward`).
-- Wheel frame: floor contact, travel direction, radius, roll angle; psi tips the top toward `away` about the travel line
-- (the crossing's 20 deg lean back, square to the pitched follow camera; 90 deg lies flat); sink lowers the hub.
local function wheelFrame(contact, travel, radius, roll, psi, away, sink)
	travel = unitFlat(travel)
	local axle = rightOf(travel)
	if away and axle:Dot(away) < 0 then
		psi = -psi -- rotating about the travel line tips the top toward +axle; mirror it toward `away`
	end
	local q = CFrame.fromAxisAngle(travel, psi)
	local upIn = q:VectorToWorldSpace(UP)
	local axleW = q:VectorToWorldSpace(axle)
	local hub = contact + upIn * radius - UP * (sink or 0)
	-- Local Y is the axle (RingTorus turns about Y), local X the travel line; spokes turn about Y with the roll.
	return CFrame.fromMatrix(hub, travel, axleW) * CFrame.Angles(0, roll, 0), hub, upIn
end

function Moves.Q(st)
	local fp = st.footprint or {}
	local parts = fp.parts or {}
	local ringFp, laneFp, discFp = parts[1] or {}, parts[2] or {}, parts[3] or {}
	local centre = floorBelow(ringFp.origin or st.aim or st.origin) -- the field (rim lap) centre
	local burstC = floorBelow(discFp.origin or centre) -- where the wheel lands flat (D-XL burst centre)
	st.centre = burstC
	local dir = unitFlat(ringFp.direction or discFp.direction or st.direction)
	local side = rightOf(dir)
	local reduced = st.quality == "Reduced"
	local c = st.contactAt
	local p2 = partAt(st, 2)
	local p3 = partAt(st, 3)
	local laneO = floorBelow(laneFp.origin or (centre - side * 40))
	local laneD = unitFlat(laneFp.direction or side)
	local laneLen = laneFp.length or 80.75
	local laneW = laneFp.width or 22.1
	local sweepDur = (laneFp.sweep and laneFp.sweep.duration) or 0.65
	local back = p2 + sweepDur * 2
	local coastEnd = math.min(back + 0.3, p3 - 0.12) -- rolls back to the lane middle, then topples toward the camera
	local W = 46 -- wheel diameter (hero 45+ tall: the rim lap stands it upright)
	local LEAN, HUB_H = rad(20), 18 -- crossing lean back and hub height (lead review 1 Dec)
	local RIM_R, RUN_R, WHEEL_PATH = 35, 33, 38 -- discs mid-annulus (RING 30-40), law 10
	local lapStart, lapEnd = st.windupAt + 0.12, c
	-- Three quarters of a lap the other way round: near side (still small) -> right -> far -> left, so the full wheel
	-- never passes between the camera and the caster; it ends at the lane's left end.
	local th0, th1 = math.pi, -0.5 * math.pi
	local function ringPos(theta, r)
		return centre + (dir * math.cos(theta) + side * math.sin(theta)) * r
	end
	local function lapTheta(t)
		return th0 + (th1 - th0) * smooth(window(t, lapStart, lapEnd)) ^ 0.92
	end
	local sky = acquireNoon(st)
	-- Rim pre-discs where the runner's lap passes the server's ring points (plant at="ring", count 12, radius 35).
	for i = 0, 11 do
		local a = i * TAU / 12
		local th = a + TAU * math.floor((th0 - a) / TAU) -- the last angle <= th0 equal to a (mod 2pi)
		local s = (th0 - th) / (th0 - th1)
		local tPass = if s <= 1 then lapStart + (lapEnd - lapStart) * s else c - 0.05 -- the unrun quarter lands at the plant
		predisc(st, floorBelow(ringPos(a, RIM_R)), tPass, c + 0.02, Q_DISC)
	end
	-- 1. Wheel state per frame: contact, travel, radius, roll, tilt.
	local runner = acquireRunner(st)
	local rimH = mesh(st, "RingTorus", { material = NEON, color = GOLD, size = Vector3.new(W, 3.4, W) })
	local rimIn = mesh(st, "RingTorus", { material = NEON, color = PALE, size = Vector3.new(W * 0.64, 2, W * 0.64) })
	local rimMid = mesh(st, "RingTorus", { material = NEON, color = GOLD, size = Vector3.new(W * 0.9, 3.4, W * 0.9) }) -- a second band: the rim reads thick
	local rimCore = mesh(st, "RingTorus", { material = NEON, color = CORE, size = Vector3.new(W * 1.02, 1.4, W * 1.02) })
	local spokes = {}
	for j = 1, 4 do
		spokes[j] = { bar = ownPart(st, BLOCK, if j % 2 == 0 then PALE else GOLD, NEON, "beam"), core = ownPart(st, BLOCK, CORE, NEON, "beam") }
	end
	local fill = ownPart(st, CYL, UMBER, PLASTIC, "disc") -- the dark value layer inside the wheel (alpha-blended umber)
	local fillOuter = ownPart(st, CYL, AMBER, PLASTIC, "disc")
	local dust = ownPart(st, CYL, UMBER, PLASTIC, "disc") -- legacy29 p2: kit RimDisc. The dark umber dust ring the wheel throws up where it rolls
	local hub = ownPart(st, BALL, CORE, NEON, "orb")
	local shadow = ownPart(st, CYL, UMBER, PLASTIC, "disc")
	local wake = ownPart(st, BLOCK, PALE, NEON, "pane") -- legacy29 p2 r4: kit panes (floor lane strips)
	local wakeScorch = ownPart(st, BLOCK, UMBER, PLASTIC, "pane")
	-- The trail that curls up into the wheel: a standing sheet of light behind it along its path, tallest at the wheel.
	local TRAIL_N = if reduced then 7 else 12
	local trail = {}
	for i = 1, TRAIL_N do
		trail[i] = ownPart(st, BLOCK, if i <= 2 then PALE else GOLD, NEON, "pane") -- legacy29 p2 r4: GlassPane sheet
	end
	local path = {} -- recent contact points, newest first, ~2.5 studs apart
	local corona = nil
	local hubAt = centre
	local rollAngle, lastContact = 0, nil
	local prevT = nil
	local function wheelState(t)
		-- The wheel curls up out of the trail as it rolls round to the far rim, full there (46 studs).
		local thW = math.min(th0, lapTheta(t) + 0.42)
		if t >= c then
			thW = th1
		end
		local grow = smooth((th0 - thW - 0.15) / (math.pi - 0.15))
		local radius = (W * 0.5) * (0.12 + 0.88 * grow)
		if t < c then
			local th = thW -- the wheel rolls just behind the runner, beside it on the outside
			local contact = ringPos(th, WHEEL_PATH)
			local travel = dir * math.sin(th) - side * math.cos(th) -- theta decreases
			return contact, travel, radius, 0, 0
		elseif t < p2 then
			-- Turn into the field: from the rim to the lane's near end, re-oriented to cross the camera.
			local k = smooth(window(t, c, p2))
			local th = th1 + 0.42
			local rimC = ringPos(th, WHEEL_PATH)
			local travel0 = dir * math.sin(th) - side * math.cos(th)
			local travel = travel0:Lerp(laneD, k)
			return rimC:Lerp(laneO, k), travel, radius, 0, k
		elseif t < back then
			local pass1 = t < p2 + sweepDur
			local x = if pass1 then laneLen * window(t, p2, p2 + sweepDur) else laneLen * (1 - window(t, p2 + sweepDur, back))
			return laneO + laneD * x, if pass1 then laneD else -laneD, radius, 0, 1
		elseif t < coastEnd then
			-- Spent, it rolls back to the middle of the lane, slowing...
			return laneO + laneD * (laneLen * 0.5 * smooth(window(t, back, coastEnd))), laneD, radius, 0, 1
		else
			-- ...and falls back flat (away from the camera, the way it leans), landing as a disc of daylight on the burst
			-- centre (third part).
			local tilt = smooth(window(t, coastEnd, p3))
			return laneO + laneD * (laneLen * 0.5), laneD, radius, tilt, 1
		end
	end
	addLayer(st, function(t)
		local contact, travel, radius, tilt, leanK = wheelState(t)
		contact = floorBelow(contact)
		if lastContact and prevT then
			rollAngle -= flat(contact - lastContact).Magnitude / math.max(1, radius) * (if travel:Dot(contact - lastContact) >= 0 then 1 else -1)
		end
		lastContact, prevT = contact, t
		local show = envelope(t, st.windupAt + 0.3, p3 + 0.3, 0.2, 0.22)
		-- Lean back 20 deg across the field (lead review 1 Dec: square to the 20.6 deg camera pitch) and sink the hub to
		-- about 18 studs, so nearly the whole wheel stands in frame on the crossing; the fall continues the lean to flat.
		local psi = leanK * LEAN + tilt * (math.pi / 2 - LEAN * leanK)
		local sink = leanK * (1 - tilt) * math.max(0, radius * math.cos(LEAN) - HUB_H)
		local frame, hubPos = wheelFrame(contact, travel, radius, rollAngle, psi, dir, sink)
		hubAt = hubPos
		local D = radius * 2
		local function ring(h, scale, thick, alpha)
			if not h then
				return
			end
			if show <= 0 then
				h:SetTransparency(1)
				return
			end
			h:SetSize(Vector3.new(D * scale, thick, D * scale))
			h:PivotTo(frame)
			h:SetTransparency(alpha)
		end
		ring(rimH, 1, 4.6, 1 - show)
		ring(rimCore, 1.02, 1.4, 1 - show * 0.95)
		ring(rimIn, 0.64, 2.4, 1 - show * 0.9)
		ring(rimMid, 0.9, 4, 1 - show)
		for j, s in ipairs(spokes) do
			local f = frame * CFrame.Angles(0, (j - 1) * math.pi / 4, 0)
			if s.bar then
				if show > 0 then
					s.bar.Size = Vector3.new(2.8, 2.8, D * 0.94)
					s.bar.CFrame = f
					s.bar.Transparency = 1 - show
				else
					s.bar.Transparency = 1
				end
			end
			if s.core then
				if show > 0 then
					s.core.Size = Vector3.new(1.1, 1.1, D * 0.9)
					s.core.CFrame = f
					s.core.Transparency = 1 - show * 0.9
				else
					s.core.Transparency = 1
				end
			end
		end
		if fill then
			if show > 0 then
				fill.Size = Vector3.new(0.35, D * 0.94, D * 0.94)
				fill.CFrame = CFrame.new(dir * 0.9) * frame * Z90 -- behind the spokes, seen from the camera
				fill.Transparency = 1 - show * 0.72
			else
				fill.Transparency = 1
			end
		end
		if fillOuter then
			if show > 0 then
				fillOuter.Size = Vector3.new(0.25, D * 1.32, D * 1.32)
				fillOuter.CFrame = CFrame.new(dir * 1.5) * frame * Z90
				fillOuter.Transparency = 1 - show * 0.68
			else
				fillOuter.Transparency = 1
			end
		end
		if hub then
			hub.Size = Vector3.one * (5.5 * show + 0.1)
			hub.CFrame = CFrame.new(hubPos)
			hub.Transparency = 1 - show
		end
		-- Dark value layer under the wheel: its umber shadow and the dust ring it throws up where it rolls.
		-- Only once the wheel is in the field (leanK): on the rim lap a 22-stud shadow would lie past the RING part (law 10).
		poseDisc(shadow, contact + dir * 3, radius * 0.95 * (1 - tilt) * leanK, 0.06, 1 - show * 0.62 * (1 - tilt) * leanK, 0.03)
		poseDisc(dust, contact, (8 + 3 * math.sin(t * 9)) * show * (1 - tilt) * leanK, 0.5, 1 - show * 0.6 * (1 - tilt) * leanK, 0.25)
		if not path[1] or flat(contact - path[1]).Magnitude >= 3.2 then
			table.insert(path, 1, contact)
			if #path > TRAIL_N + 1 then
				table.remove(path)
			end
		end
		for i, seg in ipairs(trail) do
			local a, b = path[i], path[i + 1]
			if seg and a and b and show > 0 and tilt < 0.05 then
				local h = D * 0.8 * (1 - 0.85 * (i - 1) / TRAIL_N) * show
				local mid = (a + b) * 0.5
				seg.Size = Vector3.new(0.7, math.max(0.2, h), flat(a - b).Magnitude + 0.6)
				seg.CFrame = CFrame.lookAt(mid + UP * (h * 0.5), mid + UP * (h * 0.5) + flat(a - b))
				seg.Transparency = clamp01(0.1 + 0.75 * (i - 1) / TRAIL_N)
			elseif seg then
				seg.Transparency = 1
			end
		end
		-- The wake behind the wheel across the lane width (the drawn front of the crossing passes, law 10).
		local crossing = t >= p2 and t < back
		if crossing then
			local trailLen = 16
			local behind = contact - travel * trailLen
			poseBar(wake, behind + UP * 0.14, contact + UP * 0.14, laneW * 0.96, 0.15, 0.18)
			poseBar(wakeScorch, behind - travel * 10 + UP * 0.05, contact + UP * 0.05, laneW * 1.02, 0.5, 0.08)
			if not reduced and t >= (st.sparkAt or 0) then
				st.sparkAt = t + 0.12
				burst(st, "Energy", "SparkShower", { at = CFrame.new(contact + UP), size = 12, lifetime = 0.4, color = TINT })
				burst(st, "Impact", "SkidDust", { at = CFrame.new(contact), size = 14, lifetime = 0.6, direction = -travel, color = TINT })
			end
		else
			if wake then
				wake.Transparency = 1
			end
			if wakeScorch then
				wakeScorch.Transparency = if t >= back and t < st.tailUntil then clamp01(0.5 + 0.5 * window(t, back, st.tailUntil)) else 1
			end
		end
		-- The corona: the species Corona loop camera-facing at the hub while the wheel stands.
		if not corona and t >= st.windupAt + 0.6 then
			corona = burst(st, LIB, "Corona", { at = function()
				return cameraFacing(hubAt)
			end, size = W * 1.6, loopFor = math.max(0.3, p3 - t), passes = if reduced then { "dark", "emissive" } else nil })
			corona = corona or false
		end
		stamp(st, "wheel", D * show)
		stamp(st, "noonSky", sky.value or 0)
		return t < p3 + 0.35 -- show reaches 0 at p3 + 0.3, so the last pose is hidden
	end)
	-- 2. The runner: laps the rim laying discs, then rides inside the wheel across the centre and back.
	addLayer(st, function(t)
		local motion = {}
		local pos, fwd, alpha = nil, dir, 1
		if t >= lapStart and t < c then
			local th = lapTheta(t)
			pos = ringPos(th, RUN_R)
			fwd = dir * math.sin(th) - side * math.cos(th)
			alpha = 0.05
			gallop(motion, (t - lapStart) * 7.5, 1, 1)
			stretch(motion, 0.35)
			ch(motion, "spine", rot(0, 0, -12), 1) -- leaning into the turn
		elseif t >= c and t < coastEnd then
			local contact, travel = wheelState(t)
			pos = contact
			fwd = travel
			alpha = 0.08
			gallop(motion, (t - c) * 8, 1, 1)
		elseif t >= coastEnd and t < p3 + 0.1 then
			-- Leaps up out of the falling wheel onto the burst and dissolves into it.
			local k = window(t, coastEnd, p3 + 0.1)
			local from = laneO + laneD * (laneLen * 0.5)
			pos = from:Lerp(burstC, k) + UP * (8 * 4 * k * (1 - k))
			fwd = burstC - from
			alpha = 0.08 + 0.92 * window(t, p3, p3 + 0.1)
			stretch(motion, 1)
		end
		if pos then
			local ground = floorBelow(pos)
			poseRunner(runner, runnerFrame(if t >= coastEnd then Vector3.new(pos.X, math.max(pos.Y, ground.Y), pos.Z) else ground, fwd), motion, alpha)
			stamp(st, "runner", 1 - alpha)
		else
			poseRunner(runner, nil, nil, 1)
		end
		return t < p3 + 0.2
	end)
	-- 3. The ring part's rim flash (contact) and the burst as a disc of daylight (third part), with the Daybreak bake.
	addLayer(st, groundRing(st, centre, RIM_R - 4, RIM_R + 4, c, c + 0.45, PALE, 1.2))
	-- legacy29 p2: the daylight discs are kit RimDiscs (the 80-stud plain disc was Q's largest plain part).
	local day = ownPart(st, CYL, CORE, NEON, "disc")
	local dayGold = ownPart(st, CYL, GOLD, NEON, "disc")
	local dayScorch = ownPart(st, CYL, UMBER, PLASTIC, "disc")
	local discR = discFp.radius or 40
	addLayer(st, function(t)
		if t < p3 then
			return true
		end
		if not st.daybreak then
			st.daybreak = true
			cue("Daybreak", st, burstC)
			burst(st, LIB, "Daybreak", { at = cameraFacing(burstC), size = 2 * discR * 0.9, lifetime = 1.4 })
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(burstC), size = 2 * discR + 8, lifetime = 0.8, color = TINT })
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(burstC), size = 2 * discR, lifetime = 1.2, color = TINT })
			burst(st, "Energy", "Starburst", { at = cameraFacing(burstC + UP * 8), size = 40, lifetime = 0.6, color = TINT })
			if not reduced then
				burst(st, "Impact", "CraterRim", { at = CFrame.new(burstC), size = 50, lifetime = 2.0, color = TINT })
				burst(st, "Impact", "SmokeLinger", { at = CFrame.new(burstC), size = 2 * discR, lifetime = 1.6, color = TINT })
			end
		end
		-- The wheel lands flat as a 46-wide disc of daylight (white core, gold ring), a dark umber scorch round it, and a
		-- ring of light rolls out to the D-XL edge.
		local grow = easeOut(window(t, p3, p3 + 0.1), 2.2)
		local k = window(t, p3 + 0.15, st.tailUntil - 0.2)
		poseDisc(dayGold, burstC, 23.5 * grow, 0.22, clamp01(0.02 + k ^ 0.7), 0.14)
		poseDisc(day, burstC, 16 * grow, 0.3, clamp01(0.02 + k ^ 0.9), 0.2)
		poseDisc(dayScorch, burstC, 27 * grow, 0.1, clamp01(0.35 + 0.65 * window(t, p3 + 0.5, st.tailUntil)), 0.05)
		stamp(st, "daybreak", 23.5 * grow * (1 - k))
		return t < st.tailUntil
	end)
	addLayer(st, groundRing(st, burstC, 20, discR, p3 + 0.04, p3 + 0.7, CORE, 1.6))
	-- The pet: rears and calls the noon at the start, crouched sprint lean while its light self runs, pounce at the burst.
	st.perform = function(t, motion)
		local rear = envelope(t, st.windupAt, st.windupAt + 0.9, 0.2, 0.35)
		local lean = envelope(t, st.windupAt + 0.6, p3 - 0.1, 0.25, 0.2)
		local pounce = envelope(t, p3 - 0.15, p3 + 0.6, 0.12, 0.4)
		motion.rootPivot = Vector3.new(0, 0, 2.4)
		rootAdd(motion, CFrame.new(0, 1.1 * rear, 0) * rot(22 * rear, 0, 0))
		ch(motion, "head", rot(30, 0, 0), rear)
		ch(motion, "jaw", rot(-30, 0, 0), rear)
		ch(motion, "foreL", rot(50, 0, 0), rear)
		ch(motion, "foreR", rot(40, 0, 0), rear)
		ch(motion, "tail", rot(30, 0, 0), rear)
		crouch(motion, lean * 0.7)
		ch(motion, "head", rot(0, 20 * math.sin(t * 4), 0), lean) -- tracking its light self round the rim
		stretch(motion, pounce)
		ch(motion, "foreL", rot(-40, 0, 0), pounce)
		ch(motion, "foreR", rot(-40, 0, 0), pounce)
	end
end

-- ── Hook verbs: plants and ignitions (ground Mark CastVerbs with an echo id) ──────────────────────────────────
local function onVerb(payload)
	if payload.verb ~= "Mark" then
		return
	end
	local st = casts[payload.castId] or (S57.Recent and S57.Recent[payload.castId])
	local ignitions = {}
	for _, target in payload.targets or {} do
		local pos = target.from or target.to
		if target.enemyId == nil and target.ground and typeof(pos) == "Vector3" and target.echo ~= nil then
			if target.phase == "detonate" then
				if target.skipped then
					removeDisc(target.echo)
				else
					table.insert(ignitions, { echo = target.echo, pos = pos })
				end
			elseif target.phase == "apply" then
				-- Hand any predicted disc near this plant over to the server disc.
				if st and st.predisc then
					for _, rec in st.predisc do
						if not rec.handed and flat(rec.pos - pos).Magnitude < 3.5 then
							rec.handed = true
						end
					end
				end
				local d = plantDisc(target.echo, pos, (target.duration and target.duration > 0) and target.duration or 3, payload.castId,
					if st and st.slot == "Q" then Q_DISC else nil)
				if st and not st.done and type(payload.at) == "number" then
					d.st, d.at = st, payload.at -- shown once the planting cast's clock reaches the plant (freeze-safe)
				end
			end
		end
	end
	if #ignitions == 0 then
		return
	end
	-- The detonation lists objects oldest first (Hooks.Planted): older discs, then this cast's own in lay order.
	local host = if st and not st.done then st else ghostState(payload.castId)
	-- Ignite on the server's detonation time (payload.at) on the cast clock: a Director freeze (gate holds) or hit-stop
	-- holds the eruption with the cast instead of drawing it ahead of the frozen frame.
	local t0 = if type(payload.at) == "number" then payload.at else clockOf(host.castId)
	if host.ghost then
		t0 = math.min(t0, serverNow())
	end
	local n = #ignitions
	local span = math.min(0.22, 0.03 * (n - 1))
	for k, ig in ipairs(ignitions) do
		local key = if discs[ig.echo] then ig.echo else nearestDisc(ig.pos, 4)
		local at = ig.pos
		if key then
			at = discs[key].pos
			removeDisc(key)
		end
		if host.predisc then
			for _, rec in host.predisc do
				if not rec.handed and flat(rec.pos - at).Magnitude < 3.5 then
					rec.handed = true
				end
			end
		end
		ignite(host, floorBelow(at), t0, if n > 1 then (k - 1) / (n - 1) * span else 0, k, 35)
	end
	if host.slot == "E" or host.slot == "Q" then
		host.ignited = (host.ignited or 0) + n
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
	local script = Moves[st.slot]
	if script then
		local ok, err = pcall(script, st)
		if not ok then
			noteError(err)
			warn("[S57] " .. tostring(err))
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
	if kind == "CastVerb" then
		if casts[payload.castId] or (S57.Recent and S57.Recent[payload.castId]) or S57.Known[payload.castId] then
			local ok, err = pcall(onVerb, payload)
			if not ok then
				noteError(err)
			end
		end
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
S57.Recent = recent
S57.Known = {} -- castId -> true for every S57 cast accepted on this client (late verbs after the cast ended)
-- Re-pose cost per pet body per frame (S13's convention, read by tools/ability_gate).
S57.Stats = { poseMicros = 0, poseFrames = 0, poseMaxMicros = 0, runnerMicros = 0, runnerFrames = 0 }

local function step()
	if not enabled() then
		if next(casts) then
			for _, st in casts do
				finishState(st)
			end
		end
		for key in discs do
			removeDisc(key)
		end
		if noonSky then
			stepNoon(math.huge)
		end
		return
	end
	stats.frames += 1
	local now = serverNow()
	if not S57.prewarmed then
		-- Build one light runner as soon as the switch is on, so the first cast does not build 147 parts mid-cast.
		S57.prewarmed = true
		task.defer(function()
			if #runnerFree == 0 and runnerLive == 0 then
				local r = buildRunner()
				if r then
					runnerLive += 1
					releaseRunner(r)
				end
			end
		end)
	end
	-- Performances first, so the sockets the layers read are this frame's pose.
	local petMotions = {}
	for _, st in casts do
		local t = if st.ghost then now else clockOf(st.castId)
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
		S57.Stats.poseMicros += us
		S57.Stats.poseFrames += 1
		S57.Stats.poseMaxMicros = math.max(S57.Stats.poseMaxMicros, us)
		if not ok then
			stats.errors += 1
			stats.lastError = tostring(err)
		end
	end
	-- Casts end on the cast clock: a Director.Freeze hold (gate tool) keeps them alive.
	for id, st in casts do
		qualityOf(st)
		local alive = false
		local r0 = os.clock()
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
		if st.runners then
			S57.Stats.runnerMicros += (os.clock() - r0) * 1e6
			S57.Stats.runnerFrames += 1
		end
		law11Pass(st)
		if (not alive and st.t > st.releaseAt) or st.t > st.tailUntil + 0.5 then
			if not st.ghost then
				recent[id] = st
				task.delay(8, function()
					recent[id] = nil
				end)
			end
			finishState(st)
		end
	end
	stepDiscs(now)
	stepNoon(now)
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function S57.Start()
	if started then
		return
	end
	started = true
	S57.connections = {}
	RunService:BindToRenderStep("S57SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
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
		if not remote or S57.stopped then
			return
		end
		S57.connections[#S57.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
			if kind == "CastAccepted" and type(payload) == "table" and type(payload.abilityKit) == "table" and (payload.abilityKit.kitId or payload.abilityKit.speciesId) == KIT_ID then
				S57.Known[payload.castId] = true
				local id = payload.castId
				task.delay(12, function()
					S57.Known[id] = nil
				end)
			end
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
		local list = { { "Energy", "SparkShower" }, { "Energy", "Starburst" }, { "Energy", "MuzzleFlare" }, { "Energy", "RingPulse" },
			{ "Energy", "BeamStrip" }, { "Impact", "DustSkirt" }, { "Impact", "ShockRingGround" }, { "Impact", "CraterRim" },
			{ "Impact", "SkidDust" }, { "Impact", "SmokeLinger" } }
		if Species then
			for _, effect in { "SunPillar", "StrideBurst", "Corona", "Daybreak" } do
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

function S57.Debug()
	local live = {}
	for id, st in casts do
		local budget = nil
		if Flip and Flip.Budget then
			local ok, b = pcall(Flip.Budget, id)
			budget = ok and b or nil
		end
		local meshN = 0
		for _ in st.meshes do
			meshN += 1
		end
		table.insert(live, { castId = id, slot = st.slot, beat = st.beat, kind = st.kind, layers = #st.layers, quality = st.quality, flipBudget = budget,
			flips = #st.flips, meshes = meshN, own = #st.own, runners = st.runners and #st.runners or 0, ignited = st.ignited, ghost = st.ghost })
	end
	local discList = {}
	for key, d in discs do
		table.insert(discList, { id = key, x = math.floor(d.pos.X * 10) / 10, z = math.floor(d.pos.Z * 10) / 10, left = math.floor((d.expires - serverNow()) * 100) / 100 })
	end
	return { stats = stats, live = live, discs = discList, ownLive = ownLive, runnerLive = runnerLive, noon = noonSky and noonSky.value or 0, species = Species ~= nil, atlas = AtlasRig ~= nil }
end

-- Studio capture helper: wait for the next S57 cast of `slot` (optionally `kind` "avatar"/"pet"), then freeze the
-- Cast Director clock (which also holds these layers) at st[field] + offset. Returns the cast's clocks.
function S57.WaitFreeze(slot, field, offset, kind, timeout)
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
		S57.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

-- Studio: thaw, run the same cast on to st[field] + offset, freeze again (several stills from one cast).
function S57.FreezeAt(castId, field, offset)
	local st = casts[castId]
	if not IS_STUDIO or not st then
		return { error = "no cast" }
	end
	if Director and Director.Thaw then
		Director.Thaw()
	end
	S57.frozen = false
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	local deadline = os.clock() + 10
	while clockOf(castId) < target and os.clock() < deadline do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		S57.frozen = true
	end
	return { castId = castId, frozenAt = clockOf(castId) - st.windupAt }
end

function S57.Thaw()
	S57.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy (binding, listener, live casts, discs, sky) and require a fresh clone whose Source
-- the command bar has set. The Studio bridge is re-pointed at the new copy.
function S57.Stop()
	S57.stopped = true
	RunService:UnbindFromRenderStep("S57SpeciesLayers")
	for _, c in S57.connections or {} do
		c:Disconnect()
	end
	for _, st in casts do
		finishState(st)
	end
	for key in discs do
		removeDisc(key)
	end
	if noonSky then
		stepNoon(math.huge)
	end
	for _, r in runnerFree do
		r.model:Destroy()
	end
	table.clear(runnerFree)
end

function S57.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	S57.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("S57StudioBridge")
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
function S57.LayerLog(castId)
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
function S57.ProbeBurst(library, effect, opts)
	if not IS_STUDIO or not Flip then
		return nil
	end
	opts = opts or {}
	local at = opts.at
	if typeof(at) == "Vector3" then
		at = CFrame.new(at)
	end
	opts.at = at
	opts.castId = opts.castId or "s57probe"
	opts.quality = opts.quality or "Full"
	opts.speciesId = KIT_ID
	opts.color = opts.color or TINT
	local ok, h = pcall(Flip.Burst, library, effect, opts)
	return { ok = ok, err = (not ok) and tostring(h) or nil, emitters = ok and h and #h.emitters or nil, dropped = ok and h and h.dropped or nil }
end

-- Studio bench: re-pose cost of n S57 atlas bodies with a full cast pose (the re-pose is per S57 body only).
function S57.Bench(n, frames)
	if not IS_STUDIO or not AtlasRig then
		return nil
	end
	local models = {}
	for i = 1, n or 5 do
		local m = AtlasRig.Build(KIT_ID)
		m:PivotTo(CFrame.new(40 + i * 12, -200, 300))
		m.Parent = fxParent()
		models[i] = m
	end
	local total, peak = 0, 0
	for f = 1, frames or 120 do
		local t0 = os.clock()
		for _, m in models do
			local motion = {}
			gallop(motion, f / 20, 1, 1)
			crouch(motion, 0.5)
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

S57.Moves = Moves

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("S57StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "S57StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = S57[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

S57.Start()

return S57
