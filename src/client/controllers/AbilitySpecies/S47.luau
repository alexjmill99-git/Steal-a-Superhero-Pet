--!nonstrict
-- S47 Sunorbit species layers for the pet ability overhaul (Phase 4 batch 4, claude-ability-s47-1202).
--
-- Kit: Shared.Pets.AbilityKits.S47 (roster-3 "S47 Sunorbit": solar fire, Tier 3, Heavy). This module draws what is
-- specific to the species on top of the Cast Director's shared spectacle stack: the tilted sun-coloured shock discs of
-- the brow jabs (and the banked suns thrown out and back by the finisher), the comet shell and the three-helix sun drill
-- of the surge with its erupting cut line, the flung sun's closing orbit of the brake, the sun stretched into a 16-tall
-- blade of fire that whips round the slingshot, and the Three-body pass set piece (three 14-across suns orbiting the
-- field at three heights until they blur into tilted rings under a reddened sky, then spiralling in one after another
-- as 45-tall fire columns, the third leaving a slow fireball). The Orbit hook's banked suns circle the mane between
-- casts (owner attribute AbilityHook<key>, counters.Sun, from the baseline gain/spend ops). Hero meshes come from
-- VfxMeshPool, plain parts from a small own pool, the Niagara layers play through AbilityFlipbookPlayer (shared
-- Energy/Impact bakes plus the species bakes in Shared.Vfx.S47SunorbitNiagara, registered as AbilityLibrary.Sunorbit),
-- and the pet performance re-poses the AtlasPetRig bison.
-- The avatar's body belongs to the universal cast clip (AvatarCastAnimator); S47 draws only hand- and head-side suns.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "S47" (and AbilityHook attributes for the idle suns). It listens to
-- EchowingNet.CastFX itself; the Cast Director loads it from controllers/AbilitySpecies. Plumbing copied from S47
-- (batch 4, S50 lineage via L18, with the batch-4 Reduced qualityOf fix) with S30's probe-plan law 11 (G16).
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at, tailUntil) on
-- CastDirector.Clock(castId), so hit-stop pauses these layers with the rest of the cast; casts end on the cast clock.
-- Ownership in motion: the comet shell and the mane/hand suns follow the caster every frame; released discs, the
-- drill front, the flung sun, the blade and the Q suns fly at their server positions; impacts are planted.
--
-- Performance: keyed by anatomical channel through CHANNEL (channel -> atlas group), so a rebuilt rig is a map edit.
-- Studio entry: S47.Debug(), S47.WaitFreeze(...), S47.FreezeAt(...), S47.Thaw(), S47.LayerLog(), S47.Bench(n, frames),
-- S47.Stats (poseMicros / poseFrames / poseMaxMicros), S47.Suns() (the tracked hook state).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local S47 = {}

local KIT_ID = "S47"
local LIB = "Sunorbit" -- species Niagara library (S47SunorbitNiagara, registered at module start)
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
local Orb = optional(controllers, "AbilitySoftOrb") -- shared orb helper (soft-hero retrofit): kit-mesh suns with a flipbook glow
-- Soft-hero retrofit G02 (claude-retrofit-g02-1209, 9 Dec): the F, F-extra and E drill suns are orbs, the M1 shock discs
-- are kit lenses with a DiscRipple band, and the R fan-edge fire band is flame points on the shared soft field.
local Soft = optional(controllers, "AbilitySoftVolume")
local Ground = optional(controllers, "GroundReaction")
local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local Vfx = SharedFolder:FindFirstChild("Vfx")
local Species = nil -- the species bakes (S47SunorbitNiagara), registered as AbilityLibrary.Sunorbit
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("S47SunorbitNiagara")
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
local CORE = Color3.fromRGB(255, 250, 222) -- kit core: incandescent white-yellow
local FLAME = Color3.fromRGB(232, 104, 26) -- kit saturated: burnt orange
local UMBER = Color3.fromRGB(74, 30, 26) -- kit dark: maroon-umber (alpha haze and smoke); not near-black
local SOLAR = Color3.fromRGB(255, 208, 48) -- kit complement: solar yellow
local RUST = Color3.fromRGB(178, 58, 34) -- Tier 3 third accent: rust red (the reddened sky, the outer ring bands)
local SCORCH = Color3.fromRGB(92, 40, 26) -- floor scorch and fronts (palette dark, never a bright disc)
local WHITE = Color3.new(1, 1, 1)
local TINT = { emissive = FLAME, core = CORE, dark = UMBER }
local TINT_SOLAR = { emissive = SOLAR, core = CORE, dark = UMBER }
local TINT_RUST = { emissive = RUST, core = CORE, dark = UMBER }
local TINT_FLOOR = { emissive = Color3.fromRGB(140, 52, 24), core = Color3.fromRGB(110, 56, 34), dark = UMBER }
local SPECIES_EFFECTS = { "SolarFlare", "SolarLick", "SunBurst", "FireColumn", "UmberSmoke" } -- S47 Niagara systems (take t01)

local casts = {} -- castId -> state
local stats = { accepted = 0, ignored = 0, frames = 0, errors = 0, lastError = nil, meshDenied = 0, ownDenied = 0, recent = {},
	law11Faded = 0 }
S47.Stats = { poseMicros = 0, poseFrames = 0, poseMaxMicros = 0 }
local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end
local started = false
-- ── Audio envelope hooks (no sounds yet; S47/deliver/audio-cues.md lists the cues) ──────────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function S47.SetAudioHook(fn)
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

-- A species bake from the species library (S47SunorbitNiagara). No shared stand-in: a layer without its sheet is left out.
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
		beamHolder.Name = "S47BeamAnchors"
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

-- ── Own cast geometry (discs, drill and cut line, suns, trails, the fireball): pooled plain parts ─────────────────────
local fxFolder
local function getFolder()
	if fxFolder and fxFolder.Parent then
		return fxFolder
	end
	fxFolder = Workspace:FindFirstChild("S47Fx")
	if not fxFolder then
		fxFolder = Instance.new("Folder")
		fxFolder.Name = "S47Fx"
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
	p:SetAttribute("S47Shape", shape)
	p.CFrame = PARK
	p.Parent = getFolder()
	return p
end

local function releaseOwn(p)
	if not p then
		return
	end
	p.CFrame = PARK
	p.Transparency = 1
	local list = ownFree[p:GetAttribute("S47Shape") or "Block"]
	if list and #list < 400 then
		table.insert(list, p)
	else
		p:Destroy()
	end
end

-- own(st, shape, color, material, size): a part for this cast, released at End.
local function own(st, shape, color, material, size)
	local cap = OWN_CAP[st.quality] or OWN_CAP.Full
	if st.ownCount >= cap then
		stats.ownDenied += 1
		return nil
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
local LAW11_LOW = 4.5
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

-- A skinned rig's socket is a Bone: its posed frame is TransformedWorldCFrame (WorldCFrame is its rest frame).
local function socketFrame(socket)
	return if socket:IsA("Bone") then socket.TransformedWorldCFrame else socket.WorldCFrame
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
			return socketFrame(socket).Position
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

-- ── Cast performance: the AtlasPetRig bison ─────────────────────────────────────────────────────────
-- PetController poses the anchored BlockArt with BulkMoveTo at RenderPriority.Character + 1. This step runs after it
-- (Character + 2) and adds the species performance on top: every articulation group turns about its own pivot, children
-- follow, and a root motion can lift or rear the whole body. Model axes: -Z forward, +X right. Positive pitch raises the
-- front of a group (a leg swings forward, the head lifts); positive yaw turns it left; positive roll tips it to the left.
-- Channel map (batch rule): performances are keyed by anatomical channel; a rebuilt rig only edits this table.
local CHANNEL = table.freeze({
	spine = "Body", head = "Head", jaw = "FaceJaw", earL = "EarL", earR = "EarR", tail = "Tail",
	foreL = "ForeL", foreR = "ForeR", hindL = "HindL", hindR = "HindR", hornL = "HornL", hornR = "HornR",
	emitter = "Emitter", emitterL = "EmitterL", emitterR = "EmitterR",
})
S47.CHANNEL = CHANNEL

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

-- Rear: the whole body pitches about the hind feet (model space +Z is the rump), `deg` positive lifts the front.
local REAR_PIVOT = Vector3.new(0, -2.5, 2.6)
local function rear(motion, deg, w)
	if w > 0.001 then
		motion.rootPivot = REAR_PIVOT
		motion.root = (motion.root or CFrame.identity) * rot(deg * math.min(w, 1.5), 0, 0)
	end
end
-- Gallop: fore and hind pairs swing in alternation at `hz`, `amp` degrees, w = 0..1.
local function gallop(motion, t, hz, amp, w)
	if w <= 0.001 then
		return
	end
	local s = math.sin(t * hz * 2 * math.pi)
	local c = math.cos(t * hz * 2 * math.pi)
	pose(motion, "foreL", rot(amp * s, 0, 0), w)
	pose(motion, "foreR", rot(amp * c, 0, 0), w)
	pose(motion, "hindL", rot(-amp * c, 0, 0), w)
	pose(motion, "hindR", rot(-amp * s, 0, 0), w)
	lift(motion, 0.35 * math.abs(s), w)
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
	if st.orbs and Orb then
		pcall(Orb.End, st.orbs)
		st.orbs = nil
	end
	if st.soft and Soft then
		pcall(Soft.End, st.soft)
		st.soft = nil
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

-- ── Shared visual pieces ─────────────────────────────────────────────────────────────────────────
local HttpService = game:GetService("HttpService")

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

local function sweepOf(st, i)
	local fp = st.footprint or {}
	local p = st.parts[i or 1]
	local fpPart = fp.parts and fp.parts[i or 1]
	local sweep = (type(p) == "table" and p.sweep) or (fpPart and fpPart.sweep) or fp.sweep
	return if type(sweep) == "table" and type(sweep.duration) == "number" then sweep.duration else 0
end

local function frameOf(st)
	local fp = st.footprint or {}
	local origin = typeof(fp.origin) == "Vector3" and fp.origin or (st.origin or Vector3.zero)
	local dir = st.direction
	return origin, dir, rightOf(dir)
end

-- The footprint of MULTI part i (origin, radius).
local function partShape(st, i)
	local fp = st.footprint or {}
	local p = fp.parts and fp.parts[i] or fp
	local origin = typeof(p.origin) == "Vector3" and p.origin or (typeof(fp.origin) == "Vector3" and fp.origin) or st.origin or Vector3.zero
	return origin, p.radius or 16
end

local function cameraPos()
	local camera = Workspace.CurrentCamera
	return if camera then camera.CFrame.Position else Vector3.new(0, 1e6, 0)
end

-- True when a point sits in the follow camera's near cone (inside `near` studs, or within `deg` of the camera's look
-- and closer than `far`): opaque geometry there would put the camera inside a shape (review lesson).
local function nearCamera(pos, near, deg, far)
	local camera = Workspace.CurrentCamera
	if not camera then
		return false
	end
	local d = pos - camera.CFrame.Position
	local dist = d.Magnitude
	if dist < (near or 10) then
		return true
	end
	if far and dist < far and dist > 1e-3 then
		return d.Unit:Dot(camera.CFrame.LookVector) > math.cos(rad(deg or 30)) and (pos - camera.CFrame.Position).Y < 6
	end
	return false
end

local function setPart(p, cf, size, transparency)
	if not p then
		return
	end
	if transparency >= 0.995 then
		p.Transparency = 1
		p.CFrame = PARK
		return
	end
	p.Size = size
	p.CFrame = cf
	p.Transparency = transparency
end

-- A Ball part of diameter d.
local function setBall(p, pos, d, transparency)
	setPart(p, CFrame.new(pos), Vector3.one * math.max(0.05, d), transparency)
end

-- ── Fire-line segments on the kit BeamCylinder (legacy29 p2, 11 Dec) ─────────────────────────────────────────────
-- The E auger strands, the F orbit ellipse and sun trail and the Q orbit-ring trails were chains of Neon blocks (plain
-- parts, plainShare E 0.11 / F 0.15 / Q 0.23). segBeam(st, color) returns a stand-in that takes the same writes
-- setSegment / setPart make (Size, CFrame, Transparency, Color) and draws a pooled Neon BeamCylinder down the block's
-- long (Z) axis, a tenth wider so the round tube matches the square block's read. The handle lives in st.meshes, so the
-- law 11 pass tests the drawn mesh (L17 lesson) and End frees it. When the pool refuses it is the old Neon block.
local SegBeam = {}
local SEG_FIELDS = { Size = true, CFrame = true, Transparency = true, Color = true, Material = true }
local SEG_TURN = CFrame.Angles(math.pi / 2, 0, 0) -- mesh +Y onto the block's +Z

local function segApply(d)
	local h = d.h
	if h.released then
		return
	end
	if d.Transparency >= 0.995 or d.CFrame == PARK then
		h:SetTransparency(1)
		return
	end
	local s = d.Size
	local w = math.max(s.X, s.Y) * 1.1
	local len = s.Z
	h:SetSize(Vector3.new(w, len, w))
	h:PivotTo(d.CFrame * SEG_TURN * CFrame.new(0, -len * 0.5, 0)) -- BeamCylinder pivot is its base
	h:SetTransparency(d.Transparency)
end

SegBeam.__index = function(self, k)
	local d = rawget(self, "_d")
	if k == "Position" then
		return d.CFrame.Position
	end
	return d[k]
end

SegBeam.__newindex = function(self, k, v)
	local d = rawget(self, "_d")
	if not SEG_FIELDS[k] or d[k] == v then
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
	segApply(d)
end

local function segBeam(st, color)
	local h = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = color, outline = false, transparency = 1,
		size = Vector3.one, cframe = PARK })
	if not h then
		return own(st, "Block", color, Enum.Material.Neon, Vector3.one)
	end
	return setmetatable({ _d = { h = h, Size = Vector3.one, CFrame = PARK, Transparency = 1, Color = color } }, SegBeam)
end

-- A segment part from a to b, `w` thick (a Block lying along a -> b).
local function setSegment(p, a, b, w, transparency)
	local len = (b - a).Magnitude
	if len < 0.05 then
		setPart(p, PARK, Vector3.one, 1)
		return
	end
	setPart(p, CFrame.lookAt((a + b) * 0.5, b), Vector3.new(w, w, len + w * 0.6), transparency)
end

-- A pooled ellipsoid (SphereShell, opaque Neon reads solid): centre frame `cf`, full size `size`.
local function newLens(st, color, material, transparency)
	return mesh(st, "SphereShell", { material = material or Enum.Material.Neon, color = color, outline = false,
		transparency = transparency or 0, size = Vector3.one, cframe = PARK })
end

local function setLens(h, cf, size, transparency)
	if not h then
		return
	end
	if transparency >= 0.995 then
		h:SetTransparency(1)
		h:PivotTo(PARK)
		return
	end
	h:SetSize(Vector3.new(math.max(0.05, size.X), math.max(0.05, size.Y), math.max(0.05, size.Z)))
	h:PivotTo(cf)
	h:SetTransparency(transparency)
end

-- A sun or fireball from the shared orb helper: a SphereShell body and white-hot core with the looping SolarFlare
-- surface planted on it. Returns nil when the helper or the mesh pool is missing (the caller falls back to Neon balls).
local function softOrb(st, o)
	if not (Orb and Orb.Ready()) then
		return nil
	end
	if not st.orbs then
		st.orbs = Orb.New({ castId = st.castId, quality = st.quality, speciesId = KIT_ID, library = LIB, sheet = "SolarFlare",
			colour = SOLAR, core = CORE, tint = TINT_SOLAR, onError = noteError })
	end
	local ok, orb = pcall(Orb.Add, st.orbs, o)
	if not ok then
		noteError(orb)
		return nil
	end
	return orb
end

-- The cast's soft field on this pet's bakes (UmberSmoke, SolarLick flames), or nil when the helper is missing.
local function softField(st)
	if st.soft == nil then
		st.soft = false
		if Soft and Soft.Ready and Soft.Ready() then
			local ok, field = pcall(Soft.New, { castId = st.castId, quality = st.quality, speciesId = KIT_ID, floorY = st.floorY,
				library = LIB, smoke = "UmberSmoke", hot = "SolarLick", hotTint = FLAME,
				warning = function(pos)
					return warningOpacity(pos)
				end, onError = noteError })
			st.soft = ok and field or false
		end
	end
	return st.soft or nil
end

local function lick(st, pos, size, life, tint)
	return sburst(st, "SolarLick", { at = cameraFacing(pos), size = size, lifetime = life or 0.6, color = tint or TINT })
end

local function smoke(st, pos, size, life)
	return sburst(st, "UmberSmoke", { at = cameraFacing(pos), size = size, lifetime = life or 1.2, passes = { "dark", "emissive" }, color = TINT })
end

local function sunBurst(st, pos, size, life, tint)
	return sburst(st, "SunBurst", { at = cameraFacing(pos), size = size, lifetime = life or 0.7, color = tint or TINT })
end

-- A looping sun surface (SolarFlare, loopFor) that follows a moving part: AbilityFlipbookPlayer follows a BasePart `at`.
local function flare(st, part, size, loopFor, tint)
	if not part then
		return nil
	end
	return sburst(st, "SolarFlare", { at = part, size = size, loopFor = loopFor, color = tint or TINT_SOLAR })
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

-- A flat scorch ring on the floor (palette dark, SmoothPlastic): radius r0 -> r1 over t0..t1, fading after.
local function scorchRing(st, center, r0, r1, t0, t1, hold)
	local h = mesh(st, "RingTorus", { material = Enum.Material.SmoothPlastic, color = SCORCH, outline = false, transparency = 0.2,
		size = Vector3.new(1, 0.104, 1) * 2 * math.max(r0, 1), cframe = PARK })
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
		local fade = window(t, t1 + (hold or 0), t1 + (hold or 0) + 0.5)
		stamp(st, "scorchRing", math.abs(r) * (1 - fade))
		h:SetSize(Vector3.new(2 * r, 0.5, 2 * r))
		h:PivotTo(CFrame.new(center + UP * 0.25))
		h:SetTransparency(0.2 + 0.8 * fade)
		if fade >= 1 then
			free(st, h)
			return false
		end
		return true
	end
end

-- ── The Orbit hook: banked suns (baseline gain onHit / spend damagePerStack) ──────────────────────────────────────
-- The server publishes the caster's counters as JSON on the owner: AbilityHook<key>, key = the pet's species id or
-- "avatar". Hits bank suns (max 3, empty 20 s after the last change); E, F, R and Q spend them at acceptance. The
-- client keeps the previous value so a cast can tell how many it spent when the drop replicates first.
local SUN_LIFE = 20
local sunTrack = {} -- "<userId>:<key>" -> { owner, key, value, prev, changedAt, busyUntil, parts }

local function readSun(raw)
	if type(raw) ~= "string" then
		return 0
	end
	local ok, data = pcall(function()
		return HttpService:JSONDecode(raw)
	end)
	if not ok or type(data) ~= "table" then
		return 0
	end
	local counters = data.counters or data
	local v = counters and counters.Sun
	if type(v) == "table" then
		v = v.value or v.v
	end
	return if type(v) == "number" then math.clamp(math.floor(v + 0.5), 0, 3) else 0
end

local function trackOf(owner, key)
	local id = tostring(owner.UserId) .. ":" .. key
	local tr = sunTrack[id]
	if not tr then
		tr = { owner = owner, key = key, value = 0, prev = 0, changedAt = 0, busyUntil = 0 }
		sunTrack[id] = tr
	end
	local v = readSun(owner:GetAttribute("AbilityHook" .. key))
	if v ~= tr.value then
		tr.prev, tr.value, tr.changedAt = tr.value, v, serverNow()
	end
	return tr
end

local function liveSuns(tr, now)
	if now - tr.changedAt > SUN_LIFE then
		return 0
	end
	return tr.value
end

local function keyOf(st)
	return if st.kind == "pet" then tostring(st.species or KIT_ID) else "avatar"
end

-- At acceptance: (banked suns now, suns this cast spent).
local function sunsOf(st)
	local owner = Players:GetPlayerByUserId(st.userId)
	if not owner then
		return 0, 0
	end
	local tr = trackOf(owner, keyOf(st))
	st.track = tr
	local now = serverNow()
	local value = liveSuns(tr, now)
	if st.slot == "M1" then
		return value, 0
	end
	if value == 0 and tr.prev > 0 and now - tr.changedAt < 1.0 then
		return 0, tr.prev
	end
	return value, value
end

-- The mane: the pet's head-group pivot raised over the hump; the avatar's head.
local function manePoint(kind, userId, model)
	if kind == "pet" then
		model = model or companionModel(userId)
		local rig = model and rigOf(model)
		local head = rig and rig.byName[CHANNEL.head]
		if head then
			return head.pivot.Position + UP * 1.9, 2.7
		end
		return model and model.PrimaryPart and (model.PrimaryPart.Position + UP * 2.6) or nil, 2.7
	end
	local character = avatarParts(userId)
	local head = character and character:FindFirstChild("Head")
	return head and (head.Position + UP * 0.7) or nil, 2.1
end

-- Sun i of n around the mane at time `now` (the same place the idle suns are drawn).
local function maneSun(centre, radius, i, n, now)
	local a = now * 1.7 + (i - 1) * 2 * math.pi / math.max(n, 1)
	local tilt = rad(22)
	return centre + Vector3.new(math.cos(a) * radius, math.sin(a) * radius * math.sin(tilt) + 0.2, math.sin(a) * radius * math.cos(tilt))
end

local function stSunStart(st, i, n)
	local centre, radius = manePoint(st.kind, st.userId, st.model)
	if not centre then
		return (sourcePoint(st) or st.origin or Vector3.zero) + UP * 2
	end
	return maneSun(centre, radius, i, n, serverNow())
end

-- Idle suns, drawn between casts (and hidden while a cast flies them: track.busyUntil).
local function idleParts(tr)
	if tr.parts then
		return tr.parts
	end
	tr.parts = {}
	for i = 1, 3 do
		local core = newOwn("Ball")
		core.Color, core.Material, core.Transparency = CORE, Enum.Material.Neon, 1
		local halo = newOwn("Ball")
		halo.Color, halo.Material, halo.Transparency = SOLAR, Enum.Material.Neon, 1
		tr.parts[i] = { core = core, halo = halo }
	end
	return tr.parts
end

local function dropIdle(tr)
	if tr.parts then
		for _, s in tr.parts do
			law11Own[s.core] = nil
			law11Own[s.halo] = nil
			releaseOwn(s.core)
			releaseOwn(s.halo)
		end
		tr.parts = nil
	end
end

local function stepSuns(now)
	for id, tr in sunTrack do
		local owner = tr.owner
		if not owner or not owner.Parent then
			dropIdle(tr)
			sunTrack[id] = nil
			continue
		end
		local n = liveSuns(tr, now)
		if tr.key == "avatar" and owner:GetAttribute("BatKit") ~= KIT_ID then
			n = 0
		end
		local centre, radius = nil, 2.6
		if n > 0 and now >= tr.busyUntil then
			centre, radius = manePoint(if tr.key == "avatar" then "avatar" else "pet", owner.UserId)
		end
		if not centre then
			if tr.parts then
				dropIdle(tr)
			end
			continue
		end
		local parts = idleParts(tr)
		-- The floor under the mane (law 11): the live warning floor when one is up, else the owner's feet.
		local floorY = liveWarningFloor or (centre.Y - (if tr.key == "avatar" then 5.2 else 5.6))
		for i = 1, 3 do
			local s = parts[i]
			if i <= n then
				local pos = maneSun(centre, radius, i, n, now)
				local pulse = 1 + 0.08 * math.sin(now * 9 + i * 2.1)
				setBall(s.core, pos, 0.95 * pulse, 0)
				setBall(s.halo, pos, 1.55 * pulse, 0.45)
				law11Part(s.core, floorY)
				law11Part(s.halo, floorY)
			else
				setBall(s.core, PARK.Position, 1, 1)
				setBall(s.halo, PARK.Position, 1, 1)
			end
		end
	end
end

local function watchSuns(owner)
	return owner.AttributeChanged:Connect(function(name)
		if name == "AbilityHook" .. KIT_ID then
			trackOf(owner, KIT_ID)
		elseif name == "AbilityHookavatar" then
			trackOf(owner, "avatar")
		end
	end)
end

function S47.Suns()
	local out = {}
	local now = serverNow()
	for id, tr in sunTrack do
		out[id] = { value = tr.value, live = liveSuns(tr, now), prev = tr.prev, changedAt = tr.changedAt, busy = now < tr.busyUntil }
	end
	return out
end

local Moves = {}

-- Phase weights for a swing: load over the wind-up, strike through release, recover after.
local function swingWeights(t, w0, r, ext, rec)
	local lead = math.min(0.12, (r - w0) * 0.4)
	local load = smooth(window(t, w0, r - lead))
	local strike = smooth(window(t, r - lead, r + ext))
	local recover = smooth(window(t, r + ext, r + ext + rec))
	return load * (1 - strike), strike * (1 - recover), recover
end

-- Pet-body visibility (kept from the plumbing: the step hides what a performance asks to hide; S47 never hides).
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

-- ── M1 · Brow jab ────────────────────────────────────────────────────────────────────────────────
-- Beats 1 and 2: the head drives up and to one side and throws a sun-coloured shock disc that grows to 10 (11) tall as
-- it flies across the fan: a solar-yellow face, a white-hot toothed rim, a white core, a maroon haze disc behind. Its
-- normal is yawed 50 degrees off the throw and leaned back, so it reads as an ellipse, never face-on to the camera.
-- A low scorch crescent (palette dark) reaches the fan edge at release (law 10). Finisher: the bison rears and slams;
-- a double-rim disc 14 tall runs down the short lane on the server sweep front, and every banked sun flies out ahead
-- of it and back to the mane.
local DISC_YAW = 50
local DISC_LEAN = 12

local function discNormal(dir, right, side, yaw, lean)
	local n = (dir * math.cos(rad(yaw)) + right * side * math.sin(rad(yaw))).Unit
	return (n * math.cos(rad(lean)) + UP * math.sin(rad(lean))).Unit
end

-- Cylinder parts lie along their X axis: a disc whose face normal is n.
local function discFrame(pos, n)
	return CFrame.lookAt(pos, pos + n) * CFrame.Angles(0, math.pi / 2, 0)
end

-- MeshKit ShockDisc lies in XZ with Y as its normal: stand it up with Y = n.
local function rimFrame(pos, n)
	return CFrame.lookAt(pos, pos + n) * CFrame.Angles(-math.pi / 2, 0, 0)
end

local function newDisc(st, faceColor, double)
	-- retrofit G02: the haze, face and core are flattened SphereShell lenses (kit meshes); the old cylinders are the fallback
	local haze = newLens(st, UMBER, Enum.Material.Glass, 1)
	local face = newLens(st, faceColor, Enum.Material.Neon, 1)
	local core = newLens(st, CORE, Enum.Material.Neon, 1)
	local d = {
		hazeL = haze,
		faceL = face,
		coreL = core,
		haze = if haze then nil else own(st, "Cylinder", UMBER, Enum.Material.Glass, Vector3.one),
		face = if face then nil else own(st, "Cylinder", faceColor, Enum.Material.Neon, Vector3.one),
		core = if core then nil else own(st, "Cylinder", CORE, Enum.Material.Neon, Vector3.one),
		rim = mesh(st, "ShockDisc", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.one, cframe = PARK }),
	}
	if double then
		d.rim2 = mesh(st, "ShockDisc", { material = Enum.Material.Neon, color = SOLAR, outline = false, size = Vector3.one, cframe = PARK })
		d.bandL = mesh(st, "DiscRipple", { material = Enum.Material.Neon, color = FLAME, outline = false, size = Vector3.one, cframe = PARK })
		d.band = if d.bandL then nil else own(st, "Cylinder", FLAME, Enum.Material.Neon, Vector3.one)
	end
	return d
end

-- Places a disc of diameter D at pos with normal n (toward the camera side is -n: the haze sits behind along n).
local function setDisc(d, pos, n, D, fade)
	if D < 0.1 or fade >= 0.995 then
		setPart(d.haze, PARK, Vector3.one, 1)
		setPart(d.face, PARK, Vector3.one, 1)
		setPart(d.core, PARK, Vector3.one, 1)
		setPart(d.band, PARK, Vector3.one, 1)
		for _, h in { d.hazeL, d.faceL, d.coreL } do
			setLens(h, PARK, Vector3.one, 1)
		end
		for _, h in { d.rim, d.rim2, d.bandL } do
			if h then
				h:SetTransparency(1)
				h:PivotTo(PARK)
			end
		end
		return
	end
	local camSide = if (cameraPos() - pos):Dot(n) > 0 then 1 else -1 -- which face of the disc the camera sees
	setPart(d.haze, discFrame(pos - n * camSide * 0.6, n), Vector3.new(0.3, D * 1.18, D * 1.18), 0.42 + 0.58 * fade)
	setPart(d.face, discFrame(pos, n), Vector3.new(0.35, D, D), 0.12 + 0.88 * fade ^ 1.3)
	if d.band then
		setPart(d.band, discFrame(pos + n * camSide * 0.1, n), Vector3.new(0.38, D * 0.62, D * 0.62), 0.05 + 0.95 * fade ^ 1.3)
	end
	setPart(d.core, discFrame(pos + n * camSide * 0.2, n), Vector3.new(0.4, D * 0.5, D * 0.5), math.min(1, fade * 1.5))
	-- lenses: Z along the normal; a lens edge is rounder than a cylinder's, so each is a little wider
	local function lensAt(off)
		local c = pos + n * camSide * off
		return CFrame.lookAt(c, c + n)
	end
	setLens(d.hazeL, lensAt(-0.6), Vector3.new(D * 1.22, D * 1.22, 0.5), 0.42 + 0.58 * fade)
	setLens(d.faceL, lensAt(0), Vector3.new(D * 1.04, D * 1.04, 0.6), 0.12 + 0.88 * fade ^ 1.3)
	setLens(d.coreL, lensAt(0.25), Vector3.new(D * 0.54, D * 0.54, 0.7), math.min(1, fade * 1.5))
	if d.bandL then
		d.bandL:SetSize(Vector3.new(D * 0.66, 0.4, D * 0.66))
		d.bandL:PivotTo(rimFrame(pos + n * camSide * 0.12, n))
		d.bandL:SetTransparency(0.05 + 0.95 * fade ^ 1.3)
	end
	if d.rim then
		d.rim:SetSize(Vector3.new(D * 1.08, 0.9, D * 1.08))
		d.rim:PivotTo(rimFrame(pos + n * camSide * 0.05, n))
		d.rim:SetTransparency(fade ^ 1.2)
	end
	if d.rim2 then
		d.rim2:SetSize(Vector3.new(D * 0.74, 0.7, D * 0.74))
		d.rim2:PivotTo(rimFrame(pos + n * camSide * 0.15, n))
		d.rim2:SetTransparency(fade ^ 1.2)
	end
end

local function beatDisc(st, side, height)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local radius = fp.radius or 26
	local half = rad((fp.angle or 120) / 2)
	local r0 = st.releaseAt
	local s0 = r0 - 0.1 -- the disc and its front start 0.1 s before release so the front covers the fan at release (law 10)
	local flyEnd = r0 + 0.14
	local reduced = st.quality == "Reduced"
	local disc = newDisc(st, SOLAR, false)
	local nArc = if reduced then 7 else 11
	local arc = {}
	for i = 1, nArc do
		arc[i] = own(st, "Block", SCORCH, Enum.Material.SmoothPlastic, Vector3.one)
	end
	local throwDir = (dir * math.cos(rad(14)) + right * side * math.sin(rad(14))).Unit
	local n = discNormal(throwDir, rightOf(throwDir), side, DISC_YAW, DISC_LEAN)
	local emitted = false
	local lastLick = 0
	st.perform = function(t, motion)
		local load, strike, recover = swingWeights(t, st.windupAt, r0, 0.12, 0.25)
		pose(motion, "head", rot(-25, side * -8, 0), load)
		pose(motion, "spine", rot(-6, 0, 0), load)
		pose(motion, "foreL", rot(-12, 0, 0), load)
		pose(motion, "foreR", rot(-12, 0, 0), load)
		pose(motion, "head", rot(30, -side * 20, side * -10), strike)
		pose(motion, "spine", rot(4, -side * 8, 0), strike)
		pose(motion, "hindL", rot(-18, 0, 0), strike)
		pose(motion, "hindR", rot(-18, 0, 0), strike)
		pose(motion, "tail", rot(25, side * 15, 0), strike)
		lift(motion, 0.4, strike)
	end
	addLayer(st, function(t)
		if t < s0 then
			local src = sourcePoint(st)
			if src and not st.charged and t > r0 - 0.09 then
				st.charged = true
				burst(st, "Energy", "SparkShower", { at = CFrame.new(src), size = 6, lifetime = 0.3, color = TINT_SOLAR })
			end
			stamp(st, "browCharge", window(t, st.windupAt, s0))
			return true
		end
		local k = easeOut(window(t, s0, flyEnd), 2.2)
		local fade = window(t, flyEnd + 0.06, st.tailUntil)
		local src = sourcePoint(st) or (origin + UP * 4)
		local from = Vector3.new(src.X, origin.Y, src.Z)
		local D = height * (0.4 + 0.6 * k) * (1 - 0.25 * fade)
		local pos = from + throwDir * (2 + (radius * 0.55 - 2) * k) + UP * (D * 0.5 + 0.5)
		setDisc(disc, pos, n, D, fade)
		stamp(st, "disc", D * (1 - fade))
		-- The front: a flat scorch arc (palette dark) on the fan, reaching 0.96 of the edge by release + 0.02.
		local fk = window(t, s0, r0 + 0.02)
		local fr = math.max(2, radius * 0.96 * easeOut(fk, 2))
		local ff = window(t, r0 + 0.12, r0 + 0.3)
		for i, seg in arc do
			local a0 = -half + (i - 1) / nArc * 2 * half
			local a1 = -half + i / nArc * 2 * half
			local p0 = origin + (dir * math.cos(a0) + right * math.sin(a0)) * fr + UP * 0.2
			local p1 = origin + (dir * math.cos(a1) + right * math.sin(a1)) * fr + UP * 0.2
			if ff < 1 then
				setPart(seg, CFrame.lookAt((p0 + p1) * 0.5, p1), Vector3.new(2.6, 0.2, (p1 - p0).Magnitude), 0.2 + 0.8 * ff)
			else
				setPart(seg, PARK, Vector3.one, 1)
			end
		end
		stamp(st, "front", fr * (1 - ff))
		if not emitted and t >= r0 then
			emitted = true
			cue("BrowJab", st, pos)
			sunBurst(st, pos, 11, 0.45, TINT_SOLAR)
		end
		if t - lastLick > (if reduced then 0.16 else 0.08) and t < flyEnd + 0.05 then
			lastLick = t
			lick(st, pos + UP * D * 0.35, D * 0.8, 0.4, TINT_SOLAR)
		end
		return t < st.tailUntil
	end)
end

local function finisherDisc(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local length = fp.length or 50
	local at = partAt(st, 1)
	local dur = math.max(0.1, sweepOf(st))
	local D = 17
	local disc = newDisc(st, FLAME, true)
	local n = discNormal(dir, right, 1, 62, 10)
	local endAt = at + dur
	-- Banked suns fly out ahead of the disc and back to the mane (visual only; they stay banked).
	local suns = {}
	local tr = st.track
	local nSuns = st.suns or 0
	for i = 1, nSuns do
		-- 2.8-stud suns: a solid white core 1.6 across inside a see-through solar halo, the sun surface looping on it
		local orb = softOrb(st, { size = 2.8, core = 1.6 / 2.8, coreOff = 0, shell = 0.35, glow = 3.6, life = math.max(0.5, st.tailUntil - st.releaseAt + 0.2) })
		suns[i] = { orb = orb, from = stSunStart(st, i, nSuns), lastLick = 0 }
		if not orb then
			suns[i].core = own(st, "Ball", CORE, Enum.Material.Neon, Vector3.one)
			suns[i].halo = own(st, "Ball", SOLAR, Enum.Material.Neon, Vector3.one)
		end
	end
	if tr and nSuns > 0 then
		tr.busyUntil = math.max(tr.busyUntil, st.tailUntil)
	end
	local landed = false
	st.perform = function(t, motion)
		local load, strike, recover = swingWeights(t, st.windupAt, st.releaseAt, 0.15, 0.3)
		rear(motion, 18, load)
		lift(motion, 1.4, load)
		pose(motion, "foreL", rot(40, 0, 0), load)
		pose(motion, "foreR", rot(40, 0, 0), load)
		pose(motion, "head", rot(25, 0, 0), load)
		rear(motion, -6, strike)
		pose(motion, "head", rot(-35, 0, 0), strike)
		pose(motion, "foreL", rot(-15, 0, 0), strike)
		pose(motion, "foreR", rot(-15, 0, 0), strike)
		pose(motion, "tail", rot(35, 0, 0), strike + load)
	end
	addLayer(st, function(t)
		if t < st.releaseAt - 0.05 then
			stamp(st, "rearCharge", window(t, st.windupAt, st.releaseAt))
			return true
		end
		local grow = easeOut(window(t, st.releaseAt - 0.05, at), 2)
		local k = window(t, at, endAt)
		local fade = window(t, endAt + 0.05, st.tailUntil)
		local along = 3 + (length - 3) * k
		local size = D * (0.55 + 0.45 * grow) * (1 - 0.3 * fade)
		local pos = origin + dir * along + UP * (size * 0.5 + 0.4)
		setDisc(disc, pos, n, size, fade)
		stamp(st, "finisherDisc", size * (1 - fade))
		if t >= at and not st.launched then
			st.launched = true
			cue("BrowSlam", st, pos)
			burst(st, "Impact", "SpeedCone", { at = CFrame.lookAlong(origin + UP * 5, dir), size = 18, lifetime = 0.35, direction = dir })
		end
		if k >= 1 and not landed then
			landed = true
			sunBurst(st, pos, 22, 0.7)
			smoke(st, pos + UP * 1, 18, 1.0)
		end
		-- The banked suns: out to the lane end with the front, back to the mane over the tail.
		local farPoint = origin + dir * (length * 0.95)
		for i, s in suns do
			local lateral = (i - (nSuns + 1) / 2) * 4
			local outK = smooth(window(t, st.releaseAt, endAt))
			local backK = smooth(window(t, endAt + 0.05, st.tailUntil - 0.04))
			local outPos = s.from:Lerp(farPoint + right * lateral + UP * (6 + i), outK)
			outPos += UP * math.sin(outK * math.pi) * 3
			local home = stSunStart(st, i, nSuns)
			local pos2 = outPos:Lerp(home, backK)
			pos2 += right * math.sin(backK * math.pi) * (4 + 2 * i)
			if s.orb then
				Orb.Place(s.orb, pos2, 2.8, 1)
			else
				setBall(s.core, pos2, 1.6, 0)
				setBall(s.halo, pos2, 2.8, 0.35)
			end
			if t - s.lastLick > 0.07 and backK < 0.95 then
				s.lastLick = t
				lick(st, pos2, 6, 0.35, TINT_SOLAR)
			end
			if outK >= 1 and not s.burst then
				s.burst = true
				sunBurst(st, pos2, 10, 0.45, TINT_SOLAR)
			end
		end
		return t < st.tailUntil
	end)
end

function Moves.M1(st)
	if st.finisher or st.beat == 3 then
		finisherDisc(st)
	elseif st.beat == 2 then
		beatDisc(st, -1, 13)
	else
		beatDisc(st, 1, 13)
	end
end

-- ── E · Perihelion surge (RUSH, L-L sweep) ────────────────────────────────────────────────────────
-- The bison charges with a comet shell of fire around its head (a white-hot comet head at the brow and a tight plume of
-- flame blades streaming back and up; ~12 tall, built differently from the kit's 22: lead ruling 2 Dec 10:45). The hero
-- is the drill: the three suns spiral down a sun auger that bores along the lane at the server sweep front (its tip on
-- the floor is the damaging front, law 10). Return 1 (2 Dec): a helix whose axis runs down the lane is seen end-on from
-- the follow camera (a tall oval), so the auger's axis stands up from the front and leans back over the lane (22 deg
-- off vertical): the follow camera sees the helix from the side - three fire strands winding round a tapering axis, each
-- carried by a white-hot sun - 25 tall. Spent suns ride larger and burst at the lane end. Behind the front the furrow
-- erupts as a cut line of flame tongues over a scorch line (RUSH: the cut line detonates along the path).
local E_TALL = 26.5 -- auger axis length (top ~24.6 up)
local E_LEAN = 22 -- degrees off vertical, the top leaning back toward the caster
local E_RTOP = 7.5 -- strand radius at the top, tapering to E_RTIP at the floor (a drill bit)
local E_RTIP = 1.4
local E_TURNS = 2.6
local E_AHEAD = 9 -- before release the auger winds up this far ahead of the caster

function Moves.E(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local length = fp.length or 95
	local width = fp.width or 26
	local at = partAt(st, 1)
	local dur = math.max(0.1, sweepOf(st))
	local endAt = at + dur
	local reduced = st.quality == "Reduced"
	local axisDir = (UP * math.cos(rad(E_LEAN)) - dir * math.sin(rad(E_LEAN))).Unit -- tip on the floor, top leaning back
	local ax1 = right
	local ax2 = axisDir:Cross(ax1).Unit
	local segs = if reduced then 14 else 30 -- legacy29 p2: kit beams, Reduced 14 a strand (42 + 6) inside the pool's 50
	local helices = {}
	for k = 1, 3 do
		local h = { segs = {} }
		for i = 1, segs do
			h.segs[i] = segBeam(st, if k == 2 then SOLAR else FLAME)
		end
		h.orb = softOrb(st, { size = 3.6, core = 0.62, coreOff = 0.3, glow = 3.4, hero = k == 1, life = math.max(0.5, st.tailUntil - st.windupAt + 0.2) })
		if not h.orb then
			h.sunHalo = own(st, "Ball", SOLAR, Enum.Material.Neon, Vector3.one)
			h.sunCore = own(st, "Ball", CORE, Enum.Material.Neon, Vector3.one)
		end
		helices[k] = h
	end
	local spentSuns = {}
	for i = 1, math.min(3, st.spent or 0) do
		spentSuns[i] = { burst = false }
	end
	-- The comet shell: a white-hot head and a sheath of blades (BladeSickle, curved back), maroon haze copies behind.
	local nBlades = if reduced then 4 else 7
	local blades = {}
	for i = 1, nBlades do
		blades[i] = {
			hot = mesh(st, "BladeSickle", { material = Enum.Material.Neon, color = if i % 2 == 0 then SOLAR else FLAME, outline = false, size = Vector3.one, cframe = PARK }),
			haze = if reduced then nil else mesh(st, "BladeSickle", { material = Enum.Material.Glass, color = UMBER, outline = false, transparency = 0.45, size = Vector3.one, cframe = PARK }),
		}
	end
	local head = newLens(st, SOLAR)
	local headCore = newLens(st, CORE)
	local headFlip = nil
	-- The cut line: scorch slabs revealed behind the front, tongues erupting as it passes.
	local nCut = if reduced then 6 else 12
	local cut = {}
	for i = 1, nCut do
		cut[i] = { slab = own(st, "Block", SCORCH, Enum.Material.SmoothPlastic, Vector3.one), along = (i - 0.5) / nCut * length,
			side = (if i % 2 == 0 then 1 else -1) * width * (0.08 + 0.16 * hash(i * 3.3)), lit = false }
	end
	local light = castLight(st, SOLAR, 16) -- r5: range 24 at 1.6 lit the nearby mobs pale yellow
	local spin = 0
	local lastT = nil
	local ended = false
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, st.releaseAt))
		local charge = smooth(window(t, st.releaseAt - 0.05, st.releaseAt + 0.1)) * (1 - smooth(window(t, endAt, endAt + 0.35)))
		local paw = math.max(0, math.sin(window(t, st.windupAt, st.releaseAt - 0.1) * math.pi * 2))
		pose(motion, "head", rot(-30, 0, 0), load)
		pose(motion, "foreR", rot(-35 * paw, 0, 0), load * (1 - charge))
		pose(motion, "hindL", rot(-15, 0, 0), load * (1 - charge))
		pose(motion, "hindR", rot(-15, 0, 0), load * (1 - charge))
		rear(motion, -6, load * (1 - charge))
		gallop(motion, t, 7, 28, charge)
		pose(motion, "spine", rot(-4, 0, 0), charge)
		pose(motion, "tail", rot(45, 0, 0), charge)
		pose(motion, "earL", rot(-20, 0, 0), charge)
		pose(motion, "earR", rot(-20, 0, 0), charge)
	end
	addLayer(st, function(t)
		local dt = if lastT then math.max(0, t - lastT) else 0
		lastT = t
		local load = smooth(window(t, st.windupAt, st.releaseAt))
		spin += dt * (3 + 9 * load)
		local k = window(t, at, endAt)
		local fade = window(t, endAt + 0.05, endAt + 0.4)
		local cutFade = window(t, endAt + 0.25, st.tailUntil)
		local rootCf = casterRoot(st)
		local casterPos = rootCf and rootCf.Position or origin
		local headPos = sourcePoint(st) or (casterPos + UP * 3)
		local frontAlong = length * k
		local front = origin + dir * frontAlong
		local casterAlong = math.max(0, (casterPos - origin):Dot(dir))
		-- The auger: before release it winds up E_AHEAD in front of the caster (growing as the suns spin up); from
		-- release its tip rides the server sweep front down the lane.
		local tipAlong = math.max(casterAlong + E_AHEAD, frontAlong)
		local grow = 0.35 + 0.65 * load
		local tipPos = origin + dir * tipAlong + UP * 0.4
		local tall = E_TALL * grow * (1 - 0.5 * fade)
		local cam = cameraPos()
		for kk, h in helices do
			local phase = (kk - 1) * 2 * math.pi / 3
			local prev = nil
			local sunAt = nil
			for i = 0, segs do
				local s = i / segs -- 0 at the tip, 1 at the top
				local a = phase + s * E_TURNS * 2 * math.pi + spin
				local radius = (E_RTIP + (E_RTOP - E_RTIP) * s ^ 0.8) * grow * (1 - 0.5 * fade)
				local p = tipPos + axisDir * (tall * s) + (ax1 * math.cos(a) + ax2 * math.sin(a)) * radius
				if i > 0 then
					local seg = h.segs[i]
					local hidden = nearCamera((p + prev) * 0.5, 14, 32, 30) or fade >= 1
					setSegment(seg, prev, p, (1.1 + 1.3 * s) * (1 - 0.4 * fade), if hidden then 1 else 0.02 + 0.98 * fade ^ 1.3)
					if seg then
						seg.Color = if s < 0.12 then CORE elseif kk == 2 then SOLAR else FLAME
					end
				end
				if i == math.floor(segs * 0.62) then
					sunAt = p
				end
				prev = p
			end
			-- Each strand carries its sun: a white-hot core on a solar-yellow body (the core sits toward the camera).
			local spentHere = kk <= (st.spent or 0)
			local sd = (if spentHere then 4.6 else 3.6) * grow * (1 - fade)
			local showSun = t >= st.windupAt + 0.1 and fade < 1 and sunAt and not nearCamera(sunAt, 12, 30, 26)
			if h.orb then
				if showSun then
					Orb.Place(h.orb, sunAt, sd, 1)
				else
					Orb.Hide(h.orb)
				end
			elseif showSun then
				setBall(h.sunHalo, sunAt, sd, 0)
				setBall(h.sunCore, sunAt + (cam - sunAt).Unit * sd * 0.3, sd * 0.62, 0)
			else
				setBall(h.sunHalo, PARK.Position, 1, 1)
				setBall(h.sunCore, PARK.Position, 1, 1)
			end
		end
		stamp(st, "drill", (tipPos.Y - origin.Y) + tall * math.cos(rad(E_LEAN)) * (1 - fade))
		-- Spent suns burst at the lane end.
		for i, s in spentSuns do
			if k >= 1 and not s.burst then
				s.burst = true
				task.delay(0.08 * i, function()
					if not st.done then
						sunBurst(st, front + UP * 6 + right * (i - 2) * 5, 16, 0.6)
					end
				end)
			end
		end
		-- Comet shell around the caster's head: axis streams back and up.
		local cometOn = smooth(window(t, st.releaseAt - 0.25, st.releaseAt)) * (1 - fade)
		-- A tight plume: streams up and back from the brow (22 tall), spread at most ~5 studs, never fanned at the camera.
		local axis = (UP * 0.7 - dir * 0.71).Unit
		local headAt = headPos + dir * 2.2 + UP * 0.6
		setLens(head, CFrame.lookAt(headAt, headAt + dir), Vector3.new(4.2, 4.2, 6) * (0.4 + 0.6 * cometOn), if cometOn < 0.02 then 1 else 0.05)
		setLens(headCore, CFrame.lookAt(headAt - dir * 0.3, headAt + dir), Vector3.new(2.6, 2.6, 4) * (0.4 + 0.6 * cometOn), if cometOn < 0.02 then 1 else 0)
		local sideAxis = axis:Cross(dir).Unit
		local upAxis = sideAxis:Cross(axis).Unit
		for i, b in blades do
			local a = (i - 1) / nBlades * 2 * math.pi + spin * 0.4
			local ring = sideAxis * math.cos(a) + upAxis * math.sin(a)
			local len = (12 + 2 * math.sin(spin * 1.3 + i * 1.7)) * cometOn
			local root = headAt + ring * 1.4
			local tip = headAt + axis * len + ring * (1.4 + 2.6 * cometOn)
			local mid = (root + tip) * 0.5
			local bladeLen = (tip - root).Magnitude
			local hidden = nearCamera(tip, 12, 32, 26) or nearCamera(mid, 12, 32, 26) or bladeLen < 0.3
			if b.hot then
				if hidden then
					b.hot:SetTransparency(1)
					b.hot:PivotTo(PARK)
				else
					-- BladeSickle lies in XZ with its long axis X: X along the blade, the curve bulging outward (ring).
					local x = (tip - root).Unit
					local z = -ring
					z = (z - x * z:Dot(x)).Unit
					local y = z:Cross(x)
					b.hot:SetSize(Vector3.new(1, 0.04571, 0.77886) * bladeLen * Vector3.new(1, 1.6, 0.3))
					b.hot:PivotTo(CFrame.fromMatrix(mid, x, y, z))
					b.hot:SetTransparency(0.04)
					if b.haze then
						b.haze:SetSize(Vector3.new(1, 0.04571, 0.77886) * bladeLen * Vector3.new(1.08, 2.2, 0.38))
						b.haze:PivotTo(CFrame.fromMatrix(mid + ring * 0.7 - (cameraPos() - mid).Unit * 0.6, x, y, z))
						b.haze:SetTransparency(0.45)
					end
				end
			end
			if b.haze and (hidden or not b.hot) then
				b.haze:SetTransparency(1)
				b.haze:PivotTo(PARK)
			end
		end
		stamp(st, "comet", (headAt.Y - origin.Y + 9.5) * cometOn)
		if cometOn > 0.05 and not headFlip and head then
			headFlip = flare(st, head.Part, 9, math.max(0.3, endAt + 0.3 - t)) -- return 1: 16 washed the frame pale
		end
		moveLight(light, headAt + UP * 2, 0.8 * cometOn)
		-- The cut line: slabs and tongues revealed behind the front.
		for i, c in cut do
			local behind = frontAlong - c.along
			if behind > 0 then
				local p = origin + dir * c.along + right * c.side
				setPart(c.slab, CFrame.lookAlong(p + UP * 0.15, dir), Vector3.new(2.4, 0.3, length / nCut * 1.05), 0.1 + 0.9 * cutFade)
				if not c.lit and not nearCamera(p, 14) then
					c.lit = true
					lick(st, p + UP * 5, 12, 0.7)
					if i % 3 == 0 then
						smoke(st, p + UP * 3, 14, 1.0)
					end
				end
			else
				setPart(c.slab, PARK, Vector3.one, 1)
			end
		end
		stamp(st, "cutLine", math.min(frontAlong, length) * (1 - cutFade))
		if t >= at and not st.released then
			st.released = true
			cue("SurgeRelease", st, headAt)
			burst(st, "Impact", "SpeedCone", { at = CFrame.lookAlong(headAt, dir), size = 10, lifetime = 0.3, direction = dir })
		end
		if k >= 1 and not ended then
			ended = true
			cue("SurgeEnd", st, front)
			sunBurst(st, front + UP * 6, 28, 0.8)
			smoke(st, front + UP * 4, 26, 1.3)
		end
		return t < st.tailUntil
	end)
end

-- ── F · Aphelion brake (VORTEX, MULTI of D-S at moveEnd) ─────────────────────────────────────────
-- It skids to a halt; the sun is flung wide from its mane onto a tilted orbit (radius 16, inclined 25 degrees about the
-- camera's right axis so the orbit reads as an ellipse with its far side ~14 up), swings round the far side and back,
-- and its orbit closes into a spiral as the Pull (part 1) drags the pack inward; it crashes into the centre (part 2):
-- a sun burst and a short fire column 12 tall. Its trail is a fire ribbon of the sun's recent positions; the near arc
-- inside the camera cone is culled. Spent suns follow on the same orbit and burst with it.
local F_R = 16
local F_TILT = 42 -- return 1: at 25 the orbit lay nearly flat and read as one more floor ring; at 50 it stands up behind
local F_H = 6.5 -- the caster as a leaning ellipse (far apex ~20 up) and the near half sinks under the floor (hidden)
local F_SUN = 10 -- return 1: the flung sun is the hero (12+ at the apex), not a 6-stud ball

function Moves.F(st)
	local _, dir = frameOf(st)
	local centre = partShape(st, 1)
	local crashAt = partAt(st, 2)
	local pullAt = partAt(st, 1)
	local reduced = st.quality == "Reduced"
	local camLook = unitFlat(centre - cameraPos(), dir)
	local camRight = rightOf(camLook)
	local tiltFwd = (camLook * math.cos(rad(F_TILT)) + UP * math.sin(rad(F_TILT))).Unit
	local life = math.max(0.5, st.tailUntil - st.windupAt + 0.2)
	local sunOrb = softOrb(st, { size = F_SUN, core = 0.56, coreOff = 0.25, glow = 3.4, hero = true, life = life })
	local sun = if sunOrb then { orb = sunOrb } else { core = own(st, "Ball", CORE, Enum.Material.Neon, Vector3.one), body = own(st, "Ball", SOLAR, Enum.Material.Neon, Vector3.one) }
	local extra = {}
	for i = 1, math.min(3, st.spent or 0) do
		local o = softOrb(st, { size = 3.2, core = 2.0 / 3.2, coreOff = 0, glow = 3.4, life = life })
		extra[i] = if o then { orb = o } else { core = own(st, "Ball", CORE, Enum.Material.Neon, Vector3.one), body = own(st, "Ball", FLAME, Enum.Material.Neon, Vector3.one) }
	end
	local nTrail = if reduced then 9 else 18
	local trail = {}
	for i = 1, nTrail do
		trail[i] = segBeam(st, if i < 4 then CORE elseif i < 9 then SOLAR else FLAME)
	end
	-- The orbit itself: a tilted fire ellipse the sun rides, drawn whole (near arc in the camera cone culled) and
	-- closing with the sun's radius into the spiral.
	local nOrbit = if reduced then 12 else 22
	local orbitSegs = {}
	for i = 1, nOrbit do
		orbitSegs[i] = segBeam(st, FLAME)
	end
	local history = {}
	local column = mesh(st, "PillarColumn", { material = Enum.Material.Neon, color = FLAME, outline = false, size = Vector3.one, cframe = PARK })
	local columnCore = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.one, cframe = PARK })
	local ring = scorchRing(st, centre, F_R, 3, pullAt, crashAt, 0.3)
	addLayer(st, ring)
	local light = castLight(st, SOLAR, 22)
	local sunFlip = nil
	local crashed = false
	local start = stSunStart(st, 1, 1)
	local function orbitPos(phi, r)
		return centre + UP * F_H + (camRight * math.cos(phi) + tiltFwd * math.sin(phi)) * r
	end
	-- Orbit angle: flung out to the right (phi 0) by release, round the far side (pi/2), the left (pi), the near side
	-- (3 pi / 2, culled) and back in, spiralling to the centre by the crash.
	-- Return 1: the sun swings out slowly and whips in (an orbit falling inward), so it rides the far apex of the
	-- ellipse (phi ~ pi/2, high behind the caster) across the first pull (contact), then drops round and spirals in.
	local function phiAt(t)
		local a = window(t, st.releaseAt - 0.08, crashAt)
		return -0.4 + a ^ 1.6 * 2 * math.pi
	end
	local function radiusAt(t)
		local out = easeOut(window(t, st.windupAt + 0.1, st.releaseAt), 2)
		local inK = smooth(window(t, pullAt, crashAt))
		return F_R * out * (1 - inK)
	end
	st.perform = function(t, motion)
		local load, strike, recover = swingWeights(t, st.windupAt, st.releaseAt, 0.3, 0.35)
		pose(motion, "head", rot(10, -30, 0), load)
		pose(motion, "head", rot(-10, 35, 0), strike)
		pose(motion, "foreL", rot(35, 0, 0), strike)
		pose(motion, "foreR", rot(35, 0, 0), strike)
		pose(motion, "hindL", rot(-20, 0, 0), strike)
		pose(motion, "hindR", rot(-20, 0, 0), strike)
		rear(motion, -10, strike)
		pose(motion, "tail", rot(30, -20, 0), strike)
		pose(motion, "spine", rot(0, 12, 0), strike)
	end
	addLayer(st, function(t)
		local fling = smooth(window(t, st.windupAt, st.releaseAt))
		local fade = window(t, crashAt + 0.05, st.tailUntil)
		local r = radiusAt(t)
		local phi = phiAt(t)
		local pos = if t < st.releaseAt - 0.08 then start:Lerp(orbitPos(-0.4, r), fling) else orbitPos(phi, r)
		local alive = t < crashAt
		local d = F_SUN * (0.4 + 0.6 * fling) * (1 - 0.35 * smooth(window(t, pullAt + 0.15, crashAt)))
		if sun.orb then
			if alive then
				Orb.Place(sun.orb, pos, d, 1)
			else
				Orb.Hide(sun.orb)
			end
		else
			setBall(sun.body, pos, d, if alive then 0 else 1)
			setBall(sun.core, pos + (cameraPos() - pos).Unit * d * 0.25, d * 0.56, if alive then 0 else 1)
		end
		stamp(st, "sun", if alive then (pos.Y - centre.Y + d * 0.5) else 0)
		for i, s in extra do
			local lag = 0.45 * i
			local p2 = orbitPos(phi - lag, r * (1 - 0.08 * i))
			local show = alive and t >= st.releaseAt
			if s.orb then
				if show then
					Orb.Place(s.orb, p2, 3.2, 1)
				else
					Orb.Hide(s.orb)
				end
			else
				setBall(s.body, p2, 3.2, if show then 0 else 1)
				setBall(s.core, p2, 2.0, if show then 0 else 1)
			end
		end
		if alive then
			table.insert(history, 1, pos)
			if #history > nTrail + 1 then
				table.remove(history)
			end
		end
		for i, seg in trail do
			local a, b = history[i], history[i + 1]
			if a and b and math.min(a.Y, b.Y) > centre.Y + 0.6 and not nearCamera((a + b) * 0.5, 10, 34, 28) then
				setSegment(seg, a, b, (2.6 - 1.6 * i / nTrail) * (1 - fade), math.min(1, 0.04 + i / nTrail * 0.35 + fade))
			else
				setPart(seg, PARK, Vector3.one, 1)
			end
		end
		local shown = alive and t >= st.releaseAt - 0.08
		for i, seg in orbitSegs do
			local a0 = phi + (i - 1) / nOrbit * 2 * math.pi
			local a1 = phi + i / nOrbit * 2 * math.pi
			local p0, p1 = orbitPos(a0, r), orbitPos(a1, r)
			if shown and r > 1.5 and math.min(p0.Y, p1.Y) > centre.Y + 0.6 and not nearCamera((p0 + p1) * 0.5, 10, 34, 28) then
				local lead = (i - 1) / nOrbit -- 0 just ahead of the sun, 1 just behind it
				setSegment(seg, p0, p1, 1.5, 0.08 + 0.3 * (1 - lead))
				seg.Color = if lead > 0.9 then CORE elseif lead > 0.7 then SOLAR else FLAME
			else
				setPart(seg, PARK, Vector3.one, 1)
			end
		end
		stamp(st, "orbit", r)
		if alive and t >= st.releaseAt - 0.08 and not sunFlip and sun.body then -- an orb carries its own SolarFlare glow
			sunFlip = flare(st, sun.body, 24, math.max(0.2, crashAt - t))
		end
		if alive and (st.lastLick == nil or t - st.lastLick > (if reduced then 0.12 else 0.06)) and t > st.releaseAt then
			st.lastLick = t
			if not nearCamera(pos, 12) then
				lick(st, pos, 7, 0.35)
			end
		end
		moveLight(light, pos, if alive then 1.2 else 1.2 * (1 - fade))
		-- The crash: sun burst, a short column 12 tall, umber smoke.
		local ck = window(t, crashAt, crashAt + 0.16)
		local h = 12 * easeOut(ck, 2) * (1 - 0.4 * fade)
		if column then
			if t < crashAt then
				column:SetTransparency(1)
			else
				column:SetSize(Vector3.new(0.48226 * 9, h, 0.48226 * 9) * Vector3.new(1 - 0.5 * fade, 1, 1 - 0.5 * fade))
				column:PivotTo(CFrame.new(centre))
				column:SetTransparency(0.05 + 0.95 * fade ^ 1.2)
			end
		end
		if columnCore then
			if t < crashAt then
				columnCore:SetTransparency(1)
			else
				columnCore:SetSize(Vector3.new(0.12825 * 16, h * 0.9, 0.1284 * 16) * Vector3.new(1 - 0.6 * fade, 1, 1 - 0.6 * fade))
				columnCore:PivotTo(CFrame.new(centre))
				columnCore:SetTransparency(math.min(1, fade * 1.4))
			end
		end
		stamp(st, "column", h * (1 - fade))
		if t >= crashAt and not crashed then
			crashed = true
			cue("BrakeCrash", st, centre)
			sunBurst(st, centre + UP * 4, 26, 0.8)
			smoke(st, centre + UP * 3, 22, 1.2)
			for i = 1, #extra do
				task.delay(0.07 * i, function()
					if not st.done then
						sunBurst(st, centre + UP * (5 + 2 * i) + camRight * (i - 2) * 3, 12, 0.5, TINT_SOLAR)
					end
				end)
			end
		end
		return t < st.tailUntil
	end)
end

-- ── R · Slingshot brow (ORBIT, F-M) ───────────────────────────────────────────────────────────────
-- The sun leaves the brow, swings out round the caster (radius 28 in front, drawing in to 12 behind so it never passes
-- the camera; hidden inside the camera's cone) and comes round to cross the 140-degree fan left to right in the last
-- 0.15 s of the wind-up, stretched into a vertical blade of fire 16 tall (a Neon lens: solar yellow body, white-hot
-- core, maroon haze copy behind). A low fire band stands along the whole fan edge from release (law 10: fan sweeps are
-- radial on the server, so the edge is lit at the first damaging frame); then the blade flies outward and bursts.
-- Spent suns trail as thinner blades on inner orbits.
local R_R = 28
local R_TALL = 16.5
local R_H = 8.6

function Moves.R(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local radius = fp.radius or 32
	local halfDeg = (fp.angle or 140) / 2
	local reduced = st.quality == "Reduced"
	local w0, r0 = st.windupAt, st.releaseAt
	local sweep0, sweep1 = r0 - 0.15, r0 + 0.02
	local function angleAt(t) -- degrees from forward, positive to the left, decreasing over time
		if t < sweep0 then
			local k = smooth(window(t, w0, sweep0))
			return -30 + (-(360 - halfDeg) - -30) * k -- -30 -> -290 (= +70)
		end
		local k = window(t, sweep0, sweep1)
		return -(360 - halfDeg) - (2 * halfDeg) * k -- +70 -> -70
	end
	local function radiusAt(a, t)
		local grow = easeOut(window(t, w0, w0 + (r0 - w0) * 0.45), 2)
		local c = (1 + math.cos(rad(a))) / 2
		return (3 + (R_R - 3) * grow) * (0.43 + 0.57 * c)
	end
	local function at(a, r, h)
		local d = dir * math.cos(rad(a)) - right * math.sin(rad(a))
		return origin + d * r + UP * h, d
	end
	local blades = {}
	for i = 1, 1 + math.min(2, st.spent or 0) do
		blades[i] = { body = newLens(st, SOLAR), core = newLens(st, CORE), haze = if reduced then nil else newLens(st, UMBER, Enum.Material.Glass, 0.45),
			lag = (i - 1) * 16, rk = if i == 1 then 1 else (if i == 2 then 0.79 else 0.61), tall = if i == 1 then R_TALL else 10 }
	end
	local nBand = if reduced then 7 else 14
	local band = {}
	for i = 1, nBand do
		band[i] = { base = own(st, "Block", UMBER, Enum.Material.SmoothPlastic, Vector3.one), lit = false }
	end
	-- retrofit G02: the band's fire is flame points on the soft field (one group per segment); the Neon blocks are the
	-- fallback when the helper is missing. The 0.5-tall umber base stays (floor item).
	local field = softField(st)
	local bandStyle = field and Soft.FlameStyle(field, "rBand", { cell = 11, colour = FLAME, life = 0.55, rise = 0.25, jitter = 0.8, first = 3, gap = 0.06 })
	for i, b in band do
		if bandStyle then
			b.flame = Soft.Flame(field, bandStyle, i)
		end
		if not b.flame then
			b.fire = own(st, "Block", FLAME, Enum.Material.Neon, Vector3.one)
		end
	end
	local light = castLight(st, SOLAR, 22)
	local flip = nil
	local exited = false
	st.perform = function(t, motion)
		local load, strike, recover = swingWeights(t, w0, r0, 0.14, 0.3)
		pose(motion, "head", rot(5, 40, 18), load)
		pose(motion, "spine", rot(0, 14, 0), load)
		pose(motion, "earL", rot(-25, 0, 0), load)
		pose(motion, "earR", rot(-25, 0, 0), load)
		pose(motion, "head", rot(8, -50, -14), strike)
		pose(motion, "spine", rot(0, -16, 0), strike)
		pose(motion, "foreL", rot(-10, 0, 0), strike)
		pose(motion, "hindL", rot(-25, 0, 0), strike)
		pose(motion, "hindR", rot(-25, 0, 0), strike)
		pose(motion, "tail", rot(20, 30, 0), strike)
		rear(motion, 6, strike)
	end
	addLayer(st, function(t)
		local out = window(t, r0 + 0.02, r0 + 0.4)
		local fade = window(t, r0 + 0.3, st.tailUntil)
		for i, b in blades do
			local a = angleAt(t) + b.lag
			local r = radiusAt(a, t) * b.rk + 16 * easeOut(out, 2)
			local flat01 = smooth(window(t, sweep0 - 0.12, sweep0 + 0.02))
			local h = R_H * (0.5 + 0.5 * flat01) * b.tall / R_TALL
			local pos, radial = at(a, r, math.max(h, 2.2))
			local tangent = radial:Cross(UP).Unit
			local tall = (3.6 + (b.tall - 3.6) * flat01) * (1 - 0.5 * fade)
			local wide = 3.6 + (1.4 - 3.6) * flat01
			local thick = 3.6 + (5.0 - 3.6) * flat01
			local behind = math.abs(a % 360 - 180) < 55 or nearCamera(pos, 12, 34, 30)
			local tr = if behind or t > r0 + 0.45 then 1 else fade ^ 1.4
			local cf = CFrame.fromMatrix(pos, radial, UP, tangent)
			setLens(b.body, cf, Vector3.new(wide, tall, thick), tr)
			local camSide = (cameraPos() - pos).Unit
			setLens(b.core, cf + camSide * 0.4, Vector3.new(wide * 0.55, tall * 0.8, thick * 0.5), math.min(1, tr + 0.02))
			setLens(b.haze, cf - camSide * 0.9, Vector3.new(wide * 1.5, tall * 1.12, thick * 1.35), if tr >= 1 then 1 else 0.45 + 0.55 * fade)
			if i == 1 then
				stamp(st, "blade", if tr < 1 then tall else 0)
				if not flip and t >= w0 + 0.05 and b.body then
					flip = flare(st, b.body.Part, 14, math.max(0.2, r0 + 0.35 - t))
				end
				moveLight(light, pos, if tr < 1 then 1.0 else 0)
				if t >= r0 + 0.38 and not exited then
					exited = true
					sunBurst(st, pos, 16, 0.55)
				end
			end
		end
		-- The fan edge band: lit behind the blade during the sweep, the whole edge from release.
		local swept = window(t, sweep0, sweep1)
		local bandFade = window(t, r0 + 0.35, st.tailUntil)
		for i, b in band do
			local s = (i - 0.5) / nBand
			local a = halfDeg - 2 * halfDeg * s
			local litNow = swept >= s - 0.02 or t >= r0
			local p, radial = at(a, radius * 0.94, 0)
			local tangent = radial:Cross(UP).Unit
			local segLen = 2 * math.pi * radius * 0.94 * (2 * halfDeg / 360) / nBand * 1.08
			if litNow and not nearCamera(p, 12, 30, 30) then
				local hgt = 3 * (1 - 0.6 * bandFade)
				if b.flame then
					Soft.Place(b.flame, p + UP * (0.5 + hgt * 0.4), math.max(1.5, math.min(segLen * 0.7, hgt)), 1 - bandFade)
				else
					setPart(b.fire, CFrame.fromMatrix(p + UP * (0.5 + hgt / 2), tangent, UP, -radial), Vector3.new(segLen, hgt, 0.7), 0.05 + 0.95 * bandFade)
				end
				setPart(b.base, CFrame.fromMatrix(p + UP * 0.25, tangent, UP, -radial), Vector3.new(segLen, 0.5, 2.2), 0.1 + 0.9 * bandFade)
				if not b.lit then
					b.lit = true
					if i % (if reduced then 3 else 2) == 0 then
						lick(st, p + UP * 4, 9, 0.6)
					end
				end
			else
				setPart(b.fire, PARK, Vector3.one, 1)
				setPart(b.base, PARK, Vector3.one, 1)
				if b.flame then
					Soft.Place(b.flame, p, 1, 0)
				end
			end
		end
		stamp(st, "edgeBand", 3 * (1 - bandFade) * (if t >= r0 then 1 else swept))
		if t >= r0 and not st.released then
			st.released = true
			cue("SlingshotRelease", st, origin)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(origin + UP * 0.3), size = radius * 1.6, lifetime = 0.5, color = TINT_FLOOR })
			for i = 1, (if reduced then 2 else 4) do
				local a = halfDeg * (2 * hash(i * 5.1) - 1)
				local p = at(a, radius * (0.35 + 0.4 * hash(i * 1.7)), 0)
				if not nearCamera(p, 14) then
					lick(st, p + UP * 4, 10, 0.6)
				end
			end
		end
		return t < st.tailUntil
	end)
end

-- ── Q set piece: the reddened sky, one per client ────────────────────────────────────────────────
-- Return 1 (2 Dec): a light grade alone left a lime world. The sky reddens through this client's own Lighting (S52's
-- night pattern, one per client, restored exactly when the owning cast ends): the clock runs on to a low sun, the sun
-- light turns rust, ambient sinks to maroon-umber and the atmosphere goes rust red. Neon is unlit, so the suns keep their
-- incandescent white-yellow; the grade stays near white (a rust tint turned the suns salmon in run 2).
-- b4sky (2 Dec): the grade, the Lighting and the Atmosphere go through the shared SkySetPiece arbiter, which captures
-- the base once for every overlapping sky cast and restores it when the last one ends (S47 Q then L01 Q left the sky
-- stuck at this sunset when each cast saved and restored its own copy).
local SkySetPiece = optional(controllers, "SkySetPiece")
local redSky = nil
local SKY_CLOCK = 18.05 -- a low sun: long rust light, a red horizon through the atmosphere
local SKY_AMBIENT = Color3.fromRGB(58, 20, 16) -- maroon-umber (palette dark family)
local SKY_OUTDOOR = Color3.fromRGB(96, 34, 24)
local SKY_SHIFT = Color3.fromRGB(255, 96, 52) -- rust sunlight on lit faces
local SKY_ATMO = Color3.fromRGB(206, 74, 44) -- rust red (third accent family)
local SKY_DECAY = Color3.fromRGB(104, 30, 22)

local function acquireSky(st, center)
	if st.kind ~= "avatar" or not player or st.userId ~= player.UserId then
		return nil
	end
	if redSky and not redSky.done then
		-- A second cast extends the sky: it follows the newest cast's clock from here (already full).
		redSky.owner = st
		redSky.startAt, redSky.fullAt, redSky.untilAt = st.windupAt - 1, st.windupAt, st.tailUntil
		return redSky
	end
	local sk = { center = center, startAt = st.windupAt + 0.2, fullAt = st.windupAt + 1.1, untilAt = st.tailUntil,
		reduced = st.quality == "Reduced", owner = st }
	local piece = SkySetPiece.Push("S47")
	sk.piece = piece
	local function lit(key)
		return piece:Base("Lighting", key)
	end
	sk.saved = { clock = lit("ClockTime"), brightness = lit("Brightness"), ambient = lit("Ambient"), outdoor = lit("OutdoorAmbient"),
		shiftTop = lit("ColorShift_Top") }
	if piece:Base("Atmosphere", "Color") ~= nil then
		local function base(key)
			return piece:Base("Atmosphere", key)
		end
		sk.atmo = { Color = base("Color"), Decay = base("Decay"), Haze = base("Haze"), Glare = base("Glare"), Density = base("Density") }
	end
	redSky = sk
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
	if redSky == sk then
		redSky = nil
	end
end

-- The sky runs on its owning cast's clock (G19: a frozen gate hold keeps it); it ends when that cast ends.
local function stepSky(_now)
	local sk = redSky
	if not sk then
		return
	end
	local owner = sk.owner
	if not owner or owner.done or (owner.t or 0) > sk.untilAt + 0.05 then
		endSky(sk)
		return
	end
	local now = owner.t or 0
	local on = smooth(window(now, sk.startAt, sk.fullAt))
	local off = smooth(window(now, sk.untilAt - 0.8, sk.untilAt))
	local camera = Workspace.CurrentCamera
	local d = if camera then (camera.CFrame.Position - sk.center).Magnitude else 0
	local near = 1 - clamp01((d - 160) / 60)
	local amount = math.min(on, 1 - off) * near
	sk.amount = amount
	local sv = sk.saved
	local props = {
		ColorCorrection = {
			TintColor = WHITE:Lerp(Color3.fromRGB(255, 240, 232), amount),
			Saturation = 0.18 * amount,
			Contrast = 0.14 * amount,
			Brightness = -0.06 * amount,
		},
		Lighting = {
			ClockTime = sv.clock + (SKY_CLOCK - sv.clock) * amount,
			Brightness = sv.brightness * (1 - 0.78 * amount), -- r5: at x0.5 the lime yard floor still read bright yellow
			Ambient = sv.ambient:Lerp(SKY_AMBIENT, amount),
			OutdoorAmbient = sv.outdoor:Lerp(SKY_OUTDOOR, amount),
			ColorShift_Top = sv.shiftTop:Lerp(SKY_SHIFT, amount),
		},
	}
	local a = sk.atmo
	if a then
		props.Atmosphere = {
			Color = a.Color:Lerp(SKY_ATMO, amount),
			Decay = a.Decay:Lerp(SKY_DECAY, amount),
			Haze = a.Haze + (1.6 - a.Haze) * amount,
			Glare = a.Glare + (0.6 - a.Glare) * amount,
			Density = a.Density + (math.max(a.Density, 0.34) - a.Density) * amount,
		}
	end
	sk.piece:Set(props)
end

-- ── Q · Three-body pass (ORBIT, MULTI of three D-XL at the target; two phases) ───────────────────────────────
-- Phase 1: three suns lift off the mane, climb to three orbits round the field centre (radius 30 / 23 / 16 at height
-- 13 / 20 / 28, each ring tilted toward the camera by a different amount and rolled a different way, so they read as
-- three crossing ellipses at three heights) and speed up until each trail closes into a ring; the sky reddens. Phase
-- 2: one after another each orbit decays - the sun spirals into the centre (3/4 turn) and lands as a fire column 45
-- tall with a fire ring running out across the field at the server sweep front; its ring fades over 0.8 s. The third
-- leaves a slow fireball rising. Maroon haze bands behind the rings, umber smoke at the column bases and the rust
-- atmosphere are the dark value layer. Rings scale down when the camera is close to the centre.
local Q_RINGS = {
	{ r = 30, h = 9, tilt = 12, roll = 0 },
	{ r = 23, h = 15, tilt = 22, roll = 14 },
	{ r = 16, h = 20, tilt = 32, roll = -18 },
}
local Q_SUN = 14
local Q_COLUMN = 45
local Q_FRONT = Color3.fromRGB(112, 36, 26) -- the fire-ring front: a dark rust band on the floor (return 1: no bright floor art)
local TINT_DARKFLOOR = { emissive = Color3.fromRGB(96, 34, 22), core = Color3.fromRGB(122, 50, 32), dark = UMBER }

function Moves.Q(st)
	local centre = partShape(st, 1)
	local reduced = st.quality == "Reduced"
	local w0, r0 = st.windupAt, st.releaseAt
	local cam = cameraPos()
	local camLook = unitFlat(centre - cam, st.direction)
	local camRight = rightOf(camLook)
	local dCam = flat(centre - cam).Magnitude
	-- The orbits keep their size; their shared centre moves away from the camera until the near side of the widest
	-- ring is 22 studs off, so all three read as whole ellipses in frame (run 1: rings and 14-wide suns passed the lens).
	local scale = 1
	local shift = math.max(0, Q_RINGS[1].r + 22 - dCam)
	local orbitCentre = centre + camLook * shift
	local spiralTo = centre + UP * 4
	acquireSky(st, centre)
	local light = castLight(st, SOLAR, 22) -- r6: range 40 lit the whole yard floor yellow under the red sky
	local nSeg = if reduced then 10 else 24 -- legacy29 p2: kit beams, Reduced 10 a ring inside the pool's 50
	local rings = {}
	for k, spec in Q_RINGS do
		local basis = CFrame.fromMatrix(Vector3.zero, camRight, UP, -camLook)
		local tilt = CFrame.fromAxisAngle(Vector3.xAxis, rad(spec.tilt)) -- far side up (toward the camera's view)
		local roll = CFrame.fromAxisAngle(Vector3.zAxis, rad(spec.roll))
		local ring = {
			r = spec.r * scale,
			h = spec.h,
			frame = CFrame.new(orbitCentre + UP * spec.h) * basis * roll * tilt,
			impactAt = partAt(st, k),
			segs = {},
			phase = (k - 1) * 2.1,
			sun = newLens(st, SOLAR),
			core = newLens(st, CORE),
			haze = mesh(st, "RingTorus", { material = Enum.Material.Glass, color = UMBER, outline = false, transparency = 0.4, size = Vector3.one, cframe = PARK }),
			start = stSunStart(st, k, 3),
			flip = nil,
			landed = false,
		}
		ring.decayAt = ring.impactAt - 0.3
		for i = 1, nSeg do
			ring.segs[i] = segBeam(st, FLAME)
		end
		rings[k] = ring
	end
	local columns = {}
	for k = 1, 3 do
		columns[k] = {
			body = mesh(st, "PillarColumn", { material = Enum.Material.Neon, color = FLAME, outline = false, size = Vector3.one, cframe = PARK }),
			core = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.one, cframe = PARK }),
			wall = mesh(st, "RingWall", { material = Enum.Material.SmoothPlastic, color = Q_FRONT, outline = false, size = Vector3.one, cframe = PARK }),
			offset = if k == 1 then Vector3.zero else camRight * (if k == 2 then -4 else 4) + camLook * (if k == 2 then 2 else -2),
		}
	end
	for k = 1, 3 do -- a scorch ring (palette dark) opens at each column's base
		addLayer(st, scorchRing(st, centre + columns[k].offset, 3, 10, partAt(st, k), partAt(st, k) + 0.25, 1.4))
	end
	-- The 10-stud fireball: core 7 across, 1.5 studs toward the camera; SolarFlare 34 across loops on it to the tail.
	local fireball = { orb = softOrb(st, { size = 10, core = 0.7, coreOff = 0.15, glow = 3.4, hero = true,
		life = math.max(0.5, st.tailUntil - partAt(st, 3)) }), flip = nil }
	if not fireball.orb then
		fireball.body = own(st, "Ball", SOLAR, Enum.Material.Neon, Vector3.one)
		fireball.core = own(st, "Ball", CORE, Enum.Material.Neon, Vector3.one)
	end
	local lastT = nil
	st.perform = function(t, motion)
		local toss = smooth(window(t, w0, w0 + 0.45)) * (1 - smooth(window(t, w0 + 0.9, w0 + 1.3)))
		local hold = smooth(window(t, w0 + 0.9, r0)) * (1 - smooth(window(t, partAt(st, 3) + 0.2, partAt(st, 3) + 0.8)))
		pose(motion, "head", rot(35, 0, 0), toss)
		rear(motion, 12, toss)
		lift(motion, 1.0, toss)
		pose(motion, "foreL", rot(30, 0, 0), toss)
		pose(motion, "foreR", rot(20, 0, 0), toss)
		pose(motion, "tail", rot(40, 0, 0), toss + hold)
		pose(motion, "head", rot(14, 0, 0), hold)
		for k = 1, 3 do
			local nod = envelope(t, partAt(st, k) - 0.08, partAt(st, k) + 0.25, 0.08, 0.2)
			pose(motion, "head", rot(-22, (k - 2) * 10, 0), nod)
			pose(motion, if k % 2 == 1 then "foreL" else "foreR", rot(-15, 0, 0), nod)
		end
	end
	addLayer(st, function(t)
		local dt = if lastT then math.max(0, t - lastT) else 0
		lastT = t
		local lastImpact = partAt(st, 3)
		local blurPeak = 0
		for k, ring in rings do
			-- Angular speed ramps from 1.5 to 14 rad/s over the climb and the orbit (the trail closes near 14).
			local speedK = smooth(window(t, w0 + 0.8, r0 - 0.3))
			local omega = 1.5 + 12.5 * speedK
			ring.phase += omega * dt
			local climb = smooth(window(t, w0 + 0.15 * k, w0 + 0.8 + 0.1 * k))
			local decay = smooth(window(t, ring.decayAt, ring.impactAt))
			local trailLen = math.min(2 * math.pi, omega * 0.45) * (1 - decay)
			local blur = clamp01((trailLen / (2 * math.pi) - 0.5) / 0.5)
			blurPeak = math.max(blurPeak, blur)
			local ghost = window(t, ring.impactAt - 0.05, ring.impactAt + 0.55)
			local orbitR = ring.r
			local function onRing(phi, r, hk)
				local local3 = Vector3.new(math.cos(phi) * r, 0, math.sin(phi) * r)
				return (ring.frame * local3):Lerp(spiralTo, hk)
			end
			-- The sun: lift from the mane, ride its orbit, then spiral (3/4 turn) into the centre.
			local sunPos
			if t < ring.decayAt then
				sunPos = ring.start:Lerp(onRing(ring.phase, orbitR * climb, 0), climb)
				ring.decayPhase = ring.phase
			else
				local p = ring.decayPhase + decay * 1.5 * math.pi
				sunPos = onRing(p, orbitR * (1 - decay), decay)
			end
			local alive = t < ring.impactAt
			local d = Q_SUN * (0.12 + 0.88 * climb) * math.clamp((sunPos - cam).Magnitude / 34, 0.3, 1)
			local stretch = 1 + 0.9 * blur * (1 - decay)
			local tangentPos = onRing(ring.phase + 0.05, orbitR, 0)
			local look = (tangentPos - sunPos)
			local lookCf = if look.Magnitude > 1e-3 then CFrame.lookAt(sunPos, sunPos + look) else CFrame.new(sunPos)
			setLens(ring.sun, lookCf, Vector3.new(d * (1 - 0.3 * blur), d * (1 - 0.3 * blur), d * stretch), if alive then 0 else 1)
			setLens(ring.core, lookCf + (cam - sunPos).Unit * d * 0.3, Vector3.new(d * 0.55, d * 0.55, d * 0.55 * stretch), if alive then 0 else 1)
			if alive and climb > 0.05 and not ring.flip and ring.sun then
				ring.flip = flare(st, ring.sun.Part, Q_SUN * 3.6, math.max(0.3, ring.impactAt - t))
			end
			stamp(st, "sun" .. k, if alive then (sunPos.Y - centre.Y + d * 0.5) else 0)
			-- The trail / blurred ring: segments behind the sun along its orbit; after the decay starts the ring stays
			-- as a fading ghost on the orbit while the sun spirals in.
			local headPhase = if t < ring.decayAt then ring.phase else ring.decayPhase
			local span = if t < ring.decayAt then trailLen else 2 * math.pi * blurPeak
			for i, seg in ring.segs do
				local s0 = (i - 1) / nSeg
				local s1 = i / nSeg
				local a0 = headPhase - span * s0
				local a1 = headPhase - span * s1
				local p0 = onRing(a0, orbitR * climb, 0)
				local p1 = onRing(a1, orbitR * climb, 0)
				local tr = if t < ring.decayAt then 0.04 + 0.45 * s0 * (1 - blur) else 0.06 + 0.94 * ghost
				local hidden = span < 0.05 or climb < 0.3 or nearCamera((p0 + p1) * 0.5, 12, 30, 30)
				setSegment(seg, p0, p1, (3.3 - 1.4 * s0) * (0.75 + 0.25 * blur) * (if reduced then 1.3 else 1), if hidden then 1 else tr)
				if seg then
					seg.Color = if s0 < 0.12 then CORE elseif s0 < 0.45 then SOLAR elseif s0 < 0.8 then FLAME else RUST
				end
			end
			if ring.haze then
				local hk = blur * (1 - ghost)
				if hk > 0.05 then
					ring.haze:SetSize(Vector3.new(2 * orbitR + 3, 2.2, 2 * orbitR + 3))
					ring.haze:PivotTo(ring.frame + (ring.frame.Position - cam).Unit * 1.5)
					ring.haze:SetTransparency(1 - 0.6 * hk)
				else
					ring.haze:SetTransparency(1)
					ring.haze:PivotTo(PARK)
				end
			end
			stamp(st, "ring" .. k, (ring.h + orbitR * math.sin(rad(Q_RINGS[k].tilt))) * blur * (1 - ghost))
			-- Impact k: the column, its fire ring at the sweep front, burst and smoke.
			local col = columns[k]
			local base = centre + col.offset
			local rise = easeOut(window(t, ring.impactAt, ring.impactAt + 0.2), 2.2)
			local colFade = window(t, ring.impactAt + 0.7, math.max(ring.impactAt + 1.5, st.tailUntil - 0.4))
			if t >= ring.impactAt and colFade < 1 then
				local h = Q_COLUMN * rise
				local wdt = 8.5 * (1 - 0.5 * colFade)
				if col.body then
					col.body:SetSize(Vector3.new(0.48226 * wdt / 0.48226, h, 0.48226 * wdt / 0.48226))
					col.body:PivotTo(CFrame.new(base) * CFrame.Angles(0, t * 2.4 + k, 0))
					col.body:SetTransparency(0.26 + 0.74 * colFade ^ 1.3) -- the white-hot core shows through the orange body
				end
				if col.core then
					col.core:SetSize(Vector3.new(3.6 * (1 - 0.6 * colFade), h * 1.02, 3.6 * (1 - 0.6 * colFade)))
					col.core:PivotTo(CFrame.new(base))
					col.core:SetTransparency(math.min(1, colFade * 1.5))
				end
				stamp(st, "column" .. k, h * (1 - colFade))
			else
				for _, h in { col.body, col.core } do
					if h then
						h:SetTransparency(1)
						h:PivotTo(PARK)
					end
				end
			end
			if col.wall then
				local sw = math.max(0.1, sweepOf(st, k))
				local wk = window(t, ring.impactAt, ring.impactAt + sw)
				local wf = window(t, ring.impactAt + sw, ring.impactAt + sw + 0.45)
				local rr = 40 * easeOut(wk, 1.6)
				if t >= ring.impactAt and wf < 1 and dCam > rr + 10 then
					col.wall:SetSize(Vector3.new(2 * rr, 2.4 * (1 - 0.6 * wf), 2 * rr))
					col.wall:PivotTo(CFrame.new(centre))
					col.wall:SetTransparency(0.1 + 0.9 * wf)
				else
					col.wall:SetTransparency(1)
					col.wall:PivotTo(PARK)
				end
				stamp(st, "fireRing" .. k, rr * (1 - wf))
			end
			if t >= ring.impactAt and not ring.landed then
				ring.landed = true
				cue("ColumnImpact" .. k, st, base)
				sburst(st, "FireColumn", { at = cameraFacing(base + UP * Q_COLUMN * 0.5), size = 56, lifetime = 1.4, color = TINT })
				sunBurst(st, base + UP * 4, 34, 0.8)
				smoke(st, base + UP * 4, 34, 1.6)
				burst(st, "Impact", "ShockRingGround", { at = CFrame.new(centre + UP * 0.3), size = 40, lifetime = 0.6, color = TINT_DARKFLOOR })
				if (st.spent or 0) >= k then -- a spent sun: an extra blast round this column
					task.delay(0.12, function()
						if not st.done then
							sunBurst(st, base + UP * 16, 26, 0.6, TINT_SOLAR)
						end
					end)
				end
			end
			if alive and t > ring.decayAt and (ring.lastLick == nil or t - ring.lastLick > (if reduced then 0.1 else 0.05)) then
				ring.lastLick = t
				lick(st, sunPos, 12, 0.45, TINT_SOLAR)
			end
		end
		-- The third leaves a slow fireball rising.
		local fb = window(t, lastImpact + 0.1, st.tailUntil)
		local fbFade = window(t, st.tailUntil - 0.5, st.tailUntil)
		if t >= lastImpact + 0.1 then
			local pos = centre + UP * (12 + 18 * easeOut(fb, 1.6))
			if fireball.orb then
				Orb.Place(fireball.orb, pos, 10 * (1 - 0.3 * fbFade), 1 - fbFade, 1 - math.min(1, fbFade * 1.3))
			else
				setBall(fireball.body, pos, 10 * (1 - 0.3 * fbFade), fbFade)
				setBall(fireball.core, pos + (cam - pos).Unit * 1.5, 7 * (1 - 0.3 * fbFade), math.min(1, fbFade * 1.3))
			end
			if not fireball.flip then
				fireball.flip = (if fireball.orb then true else flare(st, fireball.body, 34, math.max(0.3, st.tailUntil - t))) or true
				smoke(st, pos - UP * 4, 30, 1.6)
			end
			stamp(st, "fireball", pos.Y - centre.Y + 5)
		else
			if fireball.orb then
				Orb.Hide(fireball.orb)
			else
				setBall(fireball.body, PARK.Position, 1, 1)
				setBall(fireball.core, PARK.Position, 1, 1)
			end
		end
		local glow = math.max(blurPeak * 0.8, envelope(t, partAt(st, 1), lastImpact + 0.8, 0.05, 0.6) * 1.5)
		moveLight(light, centre + UP * 14, glow * 0.6)
		return t < st.tailUntil
	end)
end

local recent = {}
S47.Recent = recent

-- Skinned companion pose (near5-1210): with AbilityOverhaul on, CastDirector poses only the avatar for a migrated
-- kit, and the Articulation performance in this module needs the legacy block rig, so a pet cast asks PetController
-- for this species' BodyPlanProfiles casts[action] pose on the server cast clock (the legacy path's pose).
local petPoser
local function posePetCaster(payload, st)
	if petPoser == nil then
		petPoser = optional(controllers, "PetController") or false -- required lazily: no load-order cycle
	end
	if petPoser and petPoser.Pose then
		pcall(petPoser.Pose, st.userId, payload.action, st.windupAt, st.releaseAt, "Pet", payload.aim, payload.solo,
			payload.targetId, st.slot, st.species or KIT_ID)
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
	if st.kind == "pet" then
		posePetCaster(payload, st)
	end
	st.suns, st.spent = sunsOf(st)
	local move = Moves[st.slot]
	if move then
		local ok, err = pcall(move, st)
		if not ok then
			noteError(err)
			warn("[S47] " .. tostring(err))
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
		for _, tr in sunTrack do
			dropIdle(tr)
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
		S47.Stats.poseMicros += us
		S47.Stats.poseFrames += 1
		S47.Stats.poseMaxMicros = math.max(S47.Stats.poseMaxMicros, us)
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
		if st.soft then
			local okF, errF = pcall(Soft.Flush, st.soft, st.t)
			if not okF then
				noteError(errF)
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
	if not S47.frozen then
		local ok, err = pcall(stepSky, now)
		if not ok then
			noteError(err)
		end
		ok, err = pcall(stepSuns, now)
		if not ok then
			noteError(err)
		end
	end
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function S47.Start()
	if started then
		return
	end
	started = true
	S47.connections = {}
	RunService:BindToRenderStep("S47SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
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
		if not remote or S47.stopped then
			return
		end
		S47.connections[#S47.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
			local ok, err = pcall(onEvent, kind, payload)
			if not ok then
				stats.errors += 1
				stats.lastError = tostring(err)
			end
		end)
	end)
	-- Orbit hook: watch every player's AbilityHookS47 / AbilityHookavatar (the banked suns drawn round the mane).
	for _, p in Players:GetPlayers() do
		table.insert(S47.connections, watchSuns(p))
		trackOf(p, KIT_ID)
		trackOf(p, "avatar")
	end
	table.insert(S47.connections, Players.PlayerAdded:Connect(function(p)
		table.insert(S47.connections, watchSuns(p))
	end))
	-- Warm the sheets this kit plays (sheets requested while the switch is off are warmed when it turns on, v236).
	if Flip and Flip.Preload then
		local list = { { "Energy", "SparkShower" }, { "Impact", "SpeedCone" }, { "Impact", "ShockRingGround" },
			{ "Impact", "ImpactFlash" }, { "Impact", "DustSkirt" } }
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

function S47.Debug()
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
	return { stats = stats, pose = S47.Stats, live = live, sky = redSky ~= nil,
		species = Species ~= nil, speciesEffects = Species and (function()
			local out = {}
			for k in Species do
				table.insert(out, k)
			end
			return out
		end)() or nil }
end

-- Studio capture helper: wait for the next S47 cast of `slot` (optionally `kind` "avatar"/"pet"), then freeze the
-- Cast Director clock (which also holds these layers) at st[field] + offset. Returns the cast's clocks.
function S47.WaitFreeze(slot, field, offset, kind, timeout)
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
		S47.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

function S47.FreezeAt(castId, field, offset)
	local st = casts[castId]
	if not IS_STUDIO or not st then
		return { error = "no cast" }
	end
	if Director and Director.Thaw then
		Director.Thaw()
	end
	S47.frozen = false
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	local deadline = os.clock() + 10
	while clockOf(castId) < target and os.clock() < deadline do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		S47.frozen = true
	end
	return { castId = castId, frozenAt = clockOf(castId) - st.windupAt }
end

function S47.Thaw()
	S47.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy (bindings, listeners, live casts, the red sky, idle suns, hidden bodies) and require a fresh clone.
function S47.Stop()
	S47.stopped = true
	RunService:UnbindFromRenderStep("S47SpeciesLayers")
	for _, c in S47.connections or {} do
		c:Disconnect()
	end
	for _, st in casts do
		finishState(st)
	end
	if redSky then
		endSky(redSky)
	end
	for model in hiddenModels do
		setHidden(model, false)
	end
	for id, tr in sunTrack do
		dropIdle(tr)
		sunTrack[id] = nil
	end
end

function S47.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	S47.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("S47StudioBridge")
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

function S47.LayerLog(castId)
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
function S47.Probe(effect, at, size)
	if not IS_STUDIO or not Flip then
		return nil
	end
	local ok, h = pcall(Flip.Burst, LIB, effect or "SunBurst", { at = CFrame.new(at or Vector3.new(10, 10, 340)), size = size or 40, castId = "s47probe",
		quality = "Full", speciesId = KIT_ID, color = TINT, loopFor = 3 })
	return { ok = ok, handle = ok and h ~= nil, err = (not ok) and tostring(h) or nil, budget = Flip.Budget and Flip.Budget("s47probe") }
end

-- Studio bench: re-pose cost of n S47 atlas bodies with a full cast pose (the re-pose is per S47 body only).
function S47.Bench(n, frames)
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
			rear(motion, 12, 1)
			pose(motion, "head", rot(30, -20, 0), 1)
			pose(motion, "spine", rot(0, 10, 0), 1)
			pose(motion, "foreL", rot(30, 0, 0), 1)
			pose(motion, "foreR", rot(-20, 0, 0), 1)
			pose(motion, "hindL", rot(-18, 0, 0), 1)
			pose(motion, "tail", rot(40, 0, 0), 1)
			lift(motion, 1.0, 1)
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

S47.Moves = Moves

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("S47StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "S47StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = S47[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

S47.Start()

return S47
