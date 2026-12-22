--!nonstrict
-- L02 Rapierfin species layers for the pet ability overhaul (Phase 4 batch 5, claude-ability-l02-1203).
--
-- Kit: Shared.Pets.AbilityKits.L02 (roster-1 "L02 Rapierfin": master duelist, Tier 5, Rapid). This module draws what
-- is specific to the species on top of the Cast Director's shared spectacle stack: the hair-thin silver lines of the
-- En garde string (lunge, parry, cut, the flying X) that hang and then slice, the perfect-string flourish whirl and the
-- riposte cut on its target (hook "The duelist", server op "riposte"), the Flèche streak through its row of piercing
-- rings, the Riposte sidestep and the one standing cut behind the pack, the carved R of the Signature flying out to
-- brand the fan, and the A thousand cuts set piece (salute rapier, storm-blue sky, passes criss-crossing the lane into a
-- silver lattice 35-48 tall, the sheathe and the click). Hero meshes come from VfxMeshPool (CutLine, CutX, RingTorus,
-- CrescentThin, SpikeSingle), plain parts from a small own pool, the Niagara layers play through AbilityFlipbookPlayer
-- (shared Energy/Impact bakes plus the species bakes in Shared.Vfx.L02RapierfinNiagara, registered as
-- AbilityLibrary.Rapierfin), and the pet performance re-poses the AtlasPetRig sailfish.
-- The avatar's body belongs to the universal cast clip (AvatarCastAnimator); L02 draws a hand rapier and the hand-side
-- lines there.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "L02". It listens to EchowingNet.CastFX itself; the Cast Director loads it
-- from controllers/AbilitySpecies. Plumbing assembled from the L08 template parts (batch 4, S50 lineage) with S30's
-- probe-plan law 11 (G16) and the J3 Reduced fix.
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at, tailUntil) on
-- CastDirector.Clock(castId), so hit-stop pauses these layers with the rest of the cast; casts end on the cast clock.
-- Ownership in motion: the hand rapier, the bill-tip lines while they are drawn and the Flèche streak head follow the
-- caster every frame; hung lines, rings, the letter in flight, the lattice and every floor mark stay at their server
-- positions.
--
-- Performance: keyed by anatomical channel through CHANNEL (channel -> atlas group, in the pose part), so a rebuilt rig
-- is a map edit. Studio entry: L02.Debug(), L02.WaitFreeze(...), L02.FreezeAt(...), L02.Thaw(), L02.LayerLog(),
-- L02.Bench(n, frames), L02.Stats (poseMicros / poseFrames / poseMaxMicros).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local L02 = {}

local KIT_ID = "L02"
local LIB = "Rapierfin" -- species Niagara library (L02RapierfinNiagara, registered at module start)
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
-- Retrofit G04 (9 Dec): the Q lattice and E hoops are Beam lines (AbilitySoftLine), the heads are orbs (AbilitySoftOrb).
local Line = optional(controllers, "AbilitySoftLine")
local Orb = optional(controllers, "AbilitySoftOrb")
local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local Vfx = SharedFolder:FindFirstChild("Vfx")
local Species = nil -- the species bakes (L02RapierfinNiagara), registered as AbilityLibrary.Rapierfin
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("L02RapierfinNiagara")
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
local CORE = Color3.fromRGB(240, 248, 255) -- kit core: white-hot steel
local FLAME = Color3.fromRGB(200, 212, 226) -- FLAME slot: rapier silver (kit complement; the default emissive tint)
local ASH = Color3.fromRGB(30, 40, 66) -- kit dark: slate navy (alpha haze); not near-black
local GOLD = Color3.fromRGB(28, 64, 128) -- GOLD slot: storm blue (kit saturated)
local SCARLET = Color3.fromRGB(226, 34, 30) -- Q identity hue: flame scarlet feathers
local EMBER = Color3.fromRGB(255, 150, 60) -- ember glow (ash piles, the ember egg)
local ASH_LIGHT = Color3.fromRGB(112, 100, 96) -- ash pile grey
local BURN_DARK = Color3.fromRGB(96, 38, 26) -- Rework r1: scorch and burn lines on the floor (ember dark, never a bright disc)
local TINT = { emissive = FLAME, core = CORE, dark = ASH }
local TINT_GOLD = { emissive = GOLD, core = CORE, dark = ASH }
local TINT_SCARLET = { emissive = SCARLET, core = CORE, dark = ASH }
-- Studio phase (gate g1): floor rings in palette darks (no bright floor discs): a dim ember emissive, no white core.
local TINT_FLOOR = { emissive = Color3.fromRGB(46, 62, 98), core = Color3.fromRGB(52, 66, 96), dark = ASH }
local SPECIES_EFFECTS = { "SteelSpark", "ShearWake", "RingBurst", "StormHaze", "LatticeFlash" } -- L02 Niagara systems (take t01)

local casts = {} -- castId -> state
local stats = { accepted = 0, ignored = 0, frames = 0, errors = 0, lastError = nil, meshDenied = 0, ownDenied = 0, recent = {},
	law11Faded = 0, rebirths = 0 }
L02.Stats = { poseMicros = 0, poseFrames = 0, poseMaxMicros = 0 }
local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end
local started = false
-- ── Audio envelope hooks (no sounds yet; L02/deliver/audio-cues.md lists the cues) ──────────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function L02.SetAudioHook(fn)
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

-- A species bake from the species library (L02RapierfinNiagara). No shared stand-in: a layer without its sheet is left out.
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
		beamHolder.Name = "L02BeamAnchors"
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
	fxFolder = Workspace:FindFirstChild("L02Fx")
	if not fxFolder then
		fxFolder = Instance.new("Folder")
		fxFolder.Name = "L02Fx"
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
	p:SetAttribute("L02Shape", shape)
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
	local list = ownFree[p:GetAttribute("L02Shape") or "Block"]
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
	-- batch 5 template fix (lead 2 Dec 18:50, from L14): test against the live warning floor when it is higher than the cast's
	if liveWarningFloor and liveWarningFloor > floorY then
		floorY = liveWarningFloor
	end
	if bottomOf(part) >= floorY + LAW11_LOW then
		return 1
	end
	local cf, sz = part.CFrame, part.Size * 0.5
	local f = law11Factor(part.Position, floorY)
	if f >= 1 then
		-- the long-axis ends too (a tilted spike or line reaches a warning with its tip)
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
	for _, h in st.softHandles or {} do
		law11Handle(h, floorY)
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
L02.CHANNEL = CHANNEL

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

-- Channel map (batch rule). Phase 2 (10 Dec): the body is RapierfinRig, a skinned swimmer rig (Bones on RapierfinSkin,
-- no Articulation). The performances still write atlas group names through CHANNEL; the bone path below maps each group
-- to the rig's Bones (BONE_MAP). The atlas path stays as the fallback for an AtlasPetRig sailfish.
local CHANNEL = table.freeze({
	spine = "Body", sail = "Body", head = "Head", bill = "Head", jaw = "FaceJaw", finL = "FinL", finR = "FinR",
	tail = "Tail", emitter = "Emitter", emitterL = "EmitterL", emitterR = "EmitterR",
})
L02.CHANNEL = CHANNEL

-- ── Skinned plan rig (RapierfinRig; canary method b56\p2\FAMILY-NOTES.md, L06 part 02) ─────────────────────────────
-- Bones are found in the model-pivot basis PetController's setBone uses: model-space deltas (-Z forward, +X right,
-- + pitch raises the front) become bone-local as basis^-1 * delta * basis. Bones BodyPlanPose drives (profile.drives:
-- Body, Head, PectoralL/R, TailBase, TailStock, Fluke, FlukeL/R) get the delta composed onto this frame's PetController
-- pose; the others are written absolutely and reset when no cast poses them.
-- BONE_MAP: channel -> { { bone, weight } }. The tail chain shares the tail beat (base leads, fluke snaps).
local BONE_MAP = {
	spine = { { "Body", 1 } },
	sail = { { "Body", 1 } },
	head = { { "Head", 1 } },
	bill = { { "Head", 1 } },
	jaw = { { "Jaw", 1 } },
	finL = { { "PectoralL", 1 } },
	finR = { { "PectoralR", 1 } },
	tail = { { "TailBase", 0.5 }, { "TailStock", 0.4 }, { "Fluke", 0.35 } },
}
local ROOT_BONES = { "Root", "Body" } -- body(): lunge/roll/turn on the first that exists
local BONE_GAIN = 1.5 -- angle gain on the skinned body (L06 canary: the atlas angles read weakly at follower distance)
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
	local species = model:GetAttribute("SpeciesId") or "L02"
	local profile = if BodyPlanPose.Has(species) then BodyPlanPose.Get(species) else nil
	local driven = {}
	for _, name in (profile and profile.drives) or {} do
		driven[name] = true
	end
	local probe = bones.PectoralL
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
	L02.BoneRig = rig -- Studio check: L02.BoneRig.map / .swap
	return rig
end

-- PetController (Character + 1) rewrites driven bones every frame; if it skipped one (culled, frozen), its Transform
-- still equals what this wrote last frame, so the delta composes onto last frame's base instead of accumulating.
-- Bone.Transform reads back in single precision, so an exact == never matches (FAMILY-NOTES 7, L04): tolerance test.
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

-- Channel-keyed pose: pose(motion, "tail", rot(...), w).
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

-- Whole-body motion about the root pivot (model space: -Z forward, +X right), blended by w.
local function body(motion, cf, w)
	if w > 0.001 then
		motion.root = (motion.root or CFrame.identity) * CFrame.new():Lerp(cf, math.min(w, 1.5))
	end
end

-- Fin spread: both pectoral fins swing out (yaw) and lift (roll), w = 0..1 (the sailfish's balance and guard).
local function spread(motion, yaw, raise, w)
	pose(motion, "finR", rot(0, yaw, raise), w)
	pose(motion, "finL", rot(0, -yaw, -raise), w)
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
	if st.lines and Line then
		Line.End(st.lines) -- retrofit G04: the cast's Beam lines
		st.lines = nil
	end
	if st.orbs and Orb then
		Orb.End(st.orbs) -- retrofit G04: the heads
		st.orbs = nil
	end
	st.softHandles = nil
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
-- Palette roles (kit): the template's colour slots are re-valued by the assemble --sub lines (PROGRESS.md):
-- CORE = white-hot steel, FLAME = rapier silver (the default emissive tint), ASH = slate navy (alpha haze),
-- GOLD = storm blue (the saturated role). Readable names for this module:
local STEEL = CORE
local SILVER = FLAME
local SLATE = ASH
local STORM = GOLD
local FLOOR_DARK = Color3.fromRGB(46, 62, 98) -- floor fronts and scars: a dim storm slate, never a bright floor disc
-- Rework 1 (lead return L02-r1, palette note): heroes are lit rapier silver, not white; white-hot steel only at a slice or
-- contact; every line carries a storm-blue edge and a slate-navy haze behind it.
local LINE_SILVER = Color3.fromRGB(128, 146, 184) -- Neon: renders as lit blue-silver, not white
local EDGE_STORM = Color3.fromRGB(44, 96, 190) -- Neon storm-blue edge (the species hue in every held frame)
local TINT_STORM = { emissive = STORM, core = CORE, dark = ASH }

-- The duelist hook state for this cast (abilityKit.hook.riposte from the server op), read once at acceptance.
local function duelOf(st)
	local hook = type(st.kit) == "table" and st.kit.hook
	local r = type(hook) == "table" and hook.riposte
	return if type(r) == "table" then r else nil
end

-- The server time of part `index` (its `index` field, else its position).
local function partTimeOf(st, index)
	for i, p in st.parts do
		if type(p) == "table" and (p.index == index or (p.index == nil and i == index)) and type(p.at) == "number" then
			return p.at
		end
	end
	return nil
end

-- The footprint's own frame (origin and direction as the server resolved them), so floor fronts lie on the damage shape
-- even when the cast's facing and its aim differ (law 10 drawn edge).
local function fpFrame(st)
	local origin, dir = frameOf(st)
	local fp = st.footprint or {}
	if typeof(fp.direction) == "Vector3" then
		dir = unitFlat(fp.direction, dir)
	end
	return origin, dir, rightOf(dir)
end

-- Fits a flat floor front (size X across, Z deep, placed at cf) inside the cast's damage footprint: the size shrinks until
-- every corner of its box lies in the shape (law 10 drawn edge: no floor art outside the damage).
local Tokens = (function()
	local ok, m = pcall(function()
		return require(SharedFolder:WaitForChild("Pets"):WaitForChild("FootprintTokens"))
	end)
	return if ok then m else nil
end)()
local function fitFlat(st, cf, size)
	local fp = st.footprint
	if not Tokens or type(fp) ~= "table" or typeof(fp.origin) ~= "Vector3" then
		return size
	end
	local y = fp.origin.Y + Tokens.SLAB_LIFT
	for _, k in { 1, 0.9, 0.8, 0.7, 0.6, 0.5, 0.4 } do
		local hx, hz = size.X * k * 0.5, size.Z * k * 0.5
		local inside = true
		for _, c in { { hx, hz }, { -hx, hz }, { hx, -hz }, { -hx, -hz } } do
			local q = cf * Vector3.new(c[1], 0, c[2])
			if not Tokens.Contains(fp, Vector3.new(q.X, y, q.Z)) then
				inside = false
				break
			end
		end
		if inside then
			return size * k
		end
	end
	return size * 0.3
end

-- Places a flat floor front with its box centred on cf (the pooled crescent meshes pivot off their centre, which pushed
-- the fronts several studs past the damage edge), sized by fitFlat to stay inside the footprint.
local function placeFlat(st, h, cf, size)
	local s = fitFlat(st, cf, size)
	h:SetSize(s)
	h:PivotTo(cf)
	local part = h.Part
	if part then
		local off = part.Position - cf.Position
		off = Vector3.new(off.X, 0, off.Z)
		if off.Magnitude > 0.05 then
			h:PivotTo(cf - off)
		end
	end
end

-- A frame at `pos` whose +X runs along `dir` (CutLine lies along X).
local function frameX(pos, dir)
	local x = if dir.Magnitude > 1e-4 then dir.Unit else Vector3.xAxis
	local ref = if math.abs(x.Y) > 0.95 then Vector3.zAxis else UP
	local z = x:Cross(ref).Unit
	local y = z:Cross(x)
	return CFrame.fromMatrix(pos, x, y, z)
end

-- A frame at `pos` whose +Y runs along `axis` (SpikeSingle, BeamCylinder, RingTorus axis).
local function frameY(pos, axis)
	local y = if axis.Magnitude > 1e-4 then axis.Unit else UP
	local ref = if math.abs(y.Y) > 0.95 then Vector3.xAxis else UP
	local x = y:Cross(ref).Unit
	local z = x:Cross(y)
	return CFrame.fromMatrix(pos, x, y, z)
end

-- A frame at `pos` facing the camera (for CutX and other planar meshes that face -Z).
local function faceCamera(pos)
	local camera = Workspace.CurrentCamera
	local toCam = if camera then unitFlat(camera.CFrame.Position - pos, -Vector3.zAxis) else Vector3.zAxis
	return CFrame.lookAlong(pos, toCam) -- -Z (the mesh face) toward the camera
end

local function towardDir(dir, right, deg)
	local a = rad(deg)
	return (dir * math.cos(a) + right * math.sin(a)).Unit
end

local function spot(origin, dir, right, f, r, h)
	return origin + dir * f + right * r + UP * h
end

local function spark(st, pos, size, life, tint)
	return sburst(st, "SteelSpark", { at = cameraFacing(pos), size = size, lifetime = life or 0.5, color = tint or TINT })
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

-- ── The silver line: two halves (CutLine, Neon) that meet in the middle and slide apart when it slices, with a slate
-- haze copy behind (law 5: a deep palette haze behind the glowing line, never a black stroke). ────────────────────
-- A handle-like wrapper over an own Neon Block (rework 1: the pooled CutLine mesh stops rendering past ~30 studs, so a
-- long-range line such as the Q lattice is built from own parts, which render at any distance).
local function blockHandle(st, color)
	local p = own(st, "Block", color, Enum.Material.Neon, Vector3.one)
	if not p then
		return nil
	end
	return {
		Part = p,
		SetSize = function(_, v)
			p.Size = v
		end,
		PivotTo = function(_, cf)
			p.CFrame = cf
		end,
		SetColor = function(_, c)
			p.Color = c
		end,
		SetTransparency = function(_, tr)
			p.Transparency = tr
		end,
	}
end

-- Retrofit G04: the long-range lines are Line bolts (AbilitySoftLine) on the straight Energy/BeamStrip, one straight
-- body leg each: the body's storm-blue ribbon is the old edge block and its middle the silver block, so one bolt draws
-- what two blocks drew, and a Beam renders down the whole lane. lineHandle answers the block handle's calls.
local function lineSet(st)
	if st.lines == nil then
		st.lines = false
		if Line and Line.Ready() then
			st.lines = Line.New({ castId = st.castId, quality = st.quality, speciesId = KIT_ID, floorY = st.floorY, library = "Energy",
				strip = "BeamStrip", colour = { emissive = EDGE_STORM, core = LINE_SILVER }, warning = warningOpacity, onError = noteError,
				settings = { bodyTaper = 1, overlap = 0.1, bodyCore = 1 / 1.7, bodySolid = 0.9, bodyBrightness = 2.5 } })
		end
	end
	return st.lines or nil
end

local function lineHandle(st, emissive, core, edgeK)
	local set = lineSet(st)
	if not set then
		return nil
	end
	local bolt = Line.Bolt(set, { body = 1, bodyLegs = 1, colour = { emissive = emissive, core = core } })
	local h = { bolt = bolt, size = Vector3.one, cf = CFrame.identity }
	h.SetSize = function(_, v)
		h.size = v
	end
	h.PivotTo = function(_, cf)
		h.cf = cf
	end
	h.SetColor = function() end
	h.SetTransparency = function(_, tr)
		if tr >= 0.999 then
			Line.Hide(bolt)
			return
		end
		local half = h.cf.RightVector * (h.size.X * 0.5)
		local w = h.size.Y * (edgeK or 1) * 1.7 / 1.45 -- the blue edge band widened, the silver middle (bodyCore) kept at h.size.Y
		Line.Pose(bolt, h.cf.Position - half, h.cf.Position + half, { alpha = 1 - tr, width = w, body = w, amp = 0 })
	end
	return h
end

-- Retrofit G04: a head ball is an orb (SphereShell body, white core, glow sheet); nil without the shared module.
local function headOrb(st, size)
	if not (Orb and Orb.Ready()) then
		return nil
	end
	st.orbs = st.orbs or Orb.New({ castId = st.castId, quality = st.quality, speciesId = KIT_ID, colour = LINE_SILVER, core = STEEL,
		tint = TINT, onError = noteError })
	local o = Orb.Add(st.orbs, { size = size, core = 0.6, coreOff = 0.15, shell = 0, glow = 3.4, hero = true,
		life = math.max(1, st.tailUntil - st.windupAt + 0.5) })
	if o then
		st.softHandles = st.softHandles or {}
		table.insert(st.softHandles, o.body)
		if o.core then
			table.insert(st.softHandles, o.core)
		end
	end
	return o
end

local function newLine(st, opts)
	opts = opts or {}
	if opts.block and lineSet(st) then
		local core = if opts.core then STEEL else LINE_SILVER
		return {
			a = lineHandle(st, EDGE_STORM, core, opts.edgeK or 1.6),
			b = lineHandle(st, EDGE_STORM, core, opts.edgeK or 1.6),
			edgeK = opts.edgeK or 1.6,
			block = true,
		}
	end
	if opts.block then
		return {
			a = blockHandle(st, LINE_SILVER),
			b = blockHandle(st, LINE_SILVER),
			edge = if opts.edge ~= false then blockHandle(st, EDGE_STORM) else nil,
			edgeK = opts.edgeK or 1.6,
			block = true,
		}
	end
	local L = {
		a = mesh(st, "CutLine", { material = Enum.Material.Neon, color = SILVER, outline = false, size = Vector3.one, cframe = PARK }),
		b = mesh(st, "CutLine", { material = Enum.Material.Neon, color = SILVER, outline = false, size = Vector3.one, cframe = PARK }),
		haze = if opts.haze ~= false and (st.quality ~= "Reduced" or opts.haze == true) then mesh(st, "CutLine", { material = Enum.Material.SmoothPlastic, color = SLATE, outline = false, transparency = 0.5, size = Vector3.one, cframe = PARK }) else nil,
		edge = if opts.edge ~= false then mesh(st, "CutLine", { material = Enum.Material.Neon, color = EDGE_STORM, outline = false, size = Vector3.one, cframe = PARK }) else nil,
		shift = opts.shift, -- optional world offset of the edge (a trailing edge)
		edgeK = opts.edgeK or 1.9, -- edge width / line width
		whole = opts.whole, -- one mesh over the whole length while unsplit (no pinch in the middle: the curl)
	}
	return L
end

local function hideLine(L)
	for _, h in { L.a, L.b, L.haze, L.edge } do
		if h then
			h:SetTransparency(1)
			h:PivotTo(PARK)
		end
	end
end

-- Places the line from p0 to p1. thick (studs), alpha 0..1 (1 = shown), split 0..1 (0 = whole, 1 = sliced apart), hot
-- 0..1 (silver -> white-hot).
local function setLine(L, p0, p1, thick, alpha, split, hot)
	local d = p1 - p0
	local len = d.Magnitude
	if len < 0.05 or alpha <= 0.002 then
		hideLine(L)
		return
	end
	local dir = d / len
	local gap = split * 0.12 * len
	local slide = split * 2.5
	local half = math.max(0.05, len * 0.5 - gap * 0.5)
	local colour = LINE_SILVER:Lerp(STEEL, math.clamp(hot, 0, 1) ^ 1.6)
	local w = thick * (1 + (if L.block then 0.2 else 0.8) * hot) * (1 - 0.6 * split) -- Q lattice blocks stay 1-2 studs (rework 2)
	local mid = (p0 + p1) * 0.5
	local tr = 1 - alpha
	for i, h in { L.a, L.b } do
		if h and L.whole and split < 0.01 then
			if i == 1 then
				h:SetSize(Vector3.new(len, w, w))
				h:PivotTo(frameX(mid, dir))
				h:SetColor(colour)
				h:SetTransparency(tr)
			else
				h:SetTransparency(1)
			end
		elseif h then
			local s = if i == 1 then -1 else 1
			local centre = mid + dir * s * (gap * 0.5 + half * 0.5 + slide) - UP * split * 1.2
			h:SetSize(Vector3.new(half, w, w))
			h:PivotTo(frameX(centre, dir))
			h:SetColor(colour)
			h:SetTransparency(tr)
		end
	end
	if L.haze then
		local camera = Workspace.CurrentCamera
		local away = if camera then (mid - camera.CFrame.Position).Unit else -UP
		-- behind the line, never around it (B14: a haze that envelops the line hides it): offset past both radii
		L.haze:SetSize(Vector3.new(len * 1.02, thick * 3.4, thick * 3.4))
		L.haze:PivotTo(frameX(mid + away * (thick * 2.3 + 0.25), dir))
		L.haze:SetTransparency(1 - alpha * 0.62 * (1 - split))
	end
	if L.edge then
		local camera = Workspace.CurrentCamera
		local away = if camera then (mid - camera.CFrame.Position).Unit else -UP
		-- a storm-blue rim just behind the silver line, wider than it, so both sides show blue
		L.edge:SetSize(Vector3.new(len * 1.02 * (1 - 0.3 * split), w * L.edgeK, w * L.edgeK))
		L.edge:PivotTo(frameX(mid + away * (thick * 0.9 + 0.1) + (L.shift or Vector3.zero) - UP * split * 1.2, dir))
		L.edge:SetTransparency(1 - alpha * (1 - split) * 0.95)
	end
end

-- A flat floor front in the floor dark (the damage front of a fan or a lane at the first damaging frame, law 10).
local function floorFront(st, name)
	return mesh(st, name or "CrescentThin", { material = Enum.Material.SmoothPlastic, color = FLOOR_DARK, outline = false, size = Vector3.one, cframe = PARK })
end

-- A flat slate ring on the floor (palette dark, alpha-blended): no bright floor disc.
local function slateRing(st, center, r0, r1, t0, t1)
	local h = mesh(st, "RingTorus", { material = Enum.Material.SmoothPlastic, color = SLATE, outline = false, transparency = 0.5,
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
		stamp(st, "slateRing", r * (1 - k))
		h:SetSize(Vector3.new(2 * r, 0.25 * (1 - 0.5 * k), 2 * r))
		h:PivotTo(CFrame.new(center + UP * 0.3))
		h:SetTransparency(0.5 + 0.5 * k ^ 1.4)
		if k >= 1 then
			free(st, h)
			return false
		end
		return true
	end
end

-- The avatar's hand rapier (manual casts): a thin silver needle on the hand, pointing along the cast, every frame.
local function handRapier(st, untilT)
	if st.kind ~= "avatar" then
		return
	end
	local blade = mesh(st, "SpikeSingle", { material = Enum.Material.Neon, color = SILVER, outline = false, size = Vector3.one, cframe = PARK })
	if not blade then
		return
	end
	addLayer(st, function(t)
		local src = sourcePoint(st)
		if not src or t > untilT then
			hide(blade)
			return t <= untilT
		end
		local axis = (st.direction * 0.85 + UP * 0.5).Unit
		blade:SetSize(Vector3.new(0.22, 4.6, 0.22))
		blade:PivotTo(frameY(src, axis))
		blade:SetTransparency(1 - window(t, st.windupAt, st.windupAt + 0.06))
		return true
	end)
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
-- Phase 2 (skinned RapierfinRig): no atlas rig, so the skin's own parts are hidden (cached per model).
local skinHide = setmetatable({}, { __mode = "k" })
local function hideRigOf(model)
	local rig = rigOf(model)
	if rig or not boneRigOf(model) then
		return rig
	end
	local h = skinHide[model]
	if not h then
		h = { parts = {} }
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				table.insert(h.parts, d)
			end
		end
		skinHide[model] = h
	end
	return h
end
local function setHidden(model, hidden)
	local rig = hideRigOf(model)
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

-- ── The duelist (hook): the riposte cut on its target and the perfect-string flourish ────────────────────────────
-- Riposte: at the riposte part's time a needle of light runs from the bill (hand) to the target, a white X 9 tall stands
-- on the target and a slate ring opens to the riposte disc (radius 8). Drawn at the target's acceptance position
-- (hook.riposte.riposte.point); the struck disc rides on the CastPulse.
local function riposteLayer(st)
	local duel = duelOf(st)
	local rp = duel and duel.riposte
	if type(rp) ~= "table" or typeof(rp.point) ~= "Vector3" then
		return
	end
	local hitAt = partTimeOf(st, rp.part) or st.contactAt
	local target = rp.point
	local needle = newLine(st, { haze = false, edge = false })
	local x = mesh(st, "CutX", { material = Enum.Material.Neon, color = LINE_SILVER, outline = false, size = Vector3.one, cframe = PARK })
	local fired = false
	st.riposteAt = hitAt
	addLayer(st, function(t)
		if t < hitAt - 0.06 then
			return true
		end
		local src = sourcePoint(st) or (st.origin or target)
		local k = window(t, hitAt - 0.06, hitAt)
		local fade = window(t, hitAt + 0.05, hitAt + 0.45)
		local tip = src:Lerp(target + UP * 3, easeOut(k, 2))
		setLine(needle, src, tip, 0.35, 1 - window(t, hitAt + 0.02, hitAt + 0.14), 0, 1)
		if x then
			local s = 9 * (0.6 + 0.4 * easeOut(window(t, hitAt, hitAt + 0.08), 2))
			x:SetSize(Vector3.new(s * 0.8, s, 0.5))
			x:PivotTo(faceCamera(target + UP * 4.5))
			x:SetTransparency(if t < hitAt then 1 else fade ^ 1.2)
		end
		stamp(st, "riposte", (if t >= hitAt then 9 else 0) * (1 - fade))
		if t >= hitAt and not fired then
			fired = true
			cue("Riposte", st, target)
			spark(st, target + UP * 4, 16, 0.5)
		end
		return t < hitAt + 0.5
	end)
	addLayer(st, slateRing(st, target, 2, 8, hitAt, hitAt + 0.5))
end

-- Flourish (perfect string): eight silver lines whirl round the caster in a rising spiral (D-S x0.85, 4 to 13 tall) and
-- slice together, with a slate ring out to the flourish disc.
local function flourishLayer(st)
	local duel = duelOf(st)
	local fl = duel and duel.flourish
	if type(fl) ~= "table" then
		return
	end
	local hitAt = partTimeOf(st, fl.index) or fl.at
	if type(hitAt) ~= "number" then
		return
	end
	local fp = type(fl.footprint) == "table" and fl.footprint or {}
	local radius = fp.radius or 13.6
	local n = if st.quality == "Reduced" then 4 else 8
	local lines = {}
	for i = 1, n do
		lines[i] = newLine(st, { haze = i % 2 == 0 })
	end
	local fired = false
	local drawFrom = hitAt - 0.16
	addLayer(st, function(t)
		if t < drawFrom then
			return true
		end
		local root = casterRoot(st)
		local c = (root and Vector3.new(root.Position.X, st.floorY, root.Position.Z)) or (st.origin or Vector3.zero)
		local fade = window(t, hitAt + 0.08, hitAt + 0.5)
		local split = smooth(window(t, hitAt, hitAt + 0.2))
		for i, L in lines do
			local u = (i - 1) / n
			local shown = window(t, drawFrom + u * 0.14, drawFrom + u * 0.14 + 0.03)
			local az = u * 2 * math.pi
			local r = radius * 0.78
			local p0 = c + Vector3.new(math.cos(az), 0, math.sin(az)) * r + UP * (2 + 9 * u)
			local az1 = az + 1.1
			local p1 = c + Vector3.new(math.cos(az1), 0, math.sin(az1)) * r + UP * (4 + 9 * u)
			setLine(L, p0, p0:Lerp(p1, shown), 0.3, shown * (1 - fade), split, if t >= hitAt then 1 - fade else 0.2)
		end
		stamp(st, "flourish", 13 * (1 - fade) * window(t, drawFrom, hitAt))
		if t >= hitAt and not fired then
			fired = true
			cue("Flourish", st, c)
			spark(st, c + UP * 7, 24, 0.55)
		end
		return t < hitAt + 0.55
	end)
	addLayer(st, slateRing(st, st.origin or Vector3.zero, 3, radius, hitAt, hitAt + 0.45))
end

-- ── M1 · En garde ────────────────────────────────────────────────────────────────────────────────────────────────
-- Each stroke draws a hair-thin silver line 24 long from the bill (the hand on a manual cast) over the last 0.09 s of the
-- wind-up; it hangs through travel, then slices at contact (white-hot, the halves slide apart and drop), while a flat
-- floor-dark front crosses the beat's footprint (law 10). Beats: 1 lunge (thrust down the short lane, rising to 10),
-- 2 parry (rising backhand across the fan, 17 tall), 3 cut (steep falling forehand, 19 tall), finisher: an X 18 tall
-- written in the air that flies down the short lane and slices.
local BEATS = {
	{ p0 = { 3, -5, 1.5 }, p1 = { 24, 5, 10 }, front = "lane", spark = 0.7 }, -- across the view axis, never end-on (G4)
	{ p0 = { 5.1, -6.1, 1 }, p1 = { 10.7, 9, 17 }, front = "fan", spark = 0.5 },
	{ p0 = { 8.2, 5.7, 19 }, p1 = { 13.9, -8, 1 }, front = "fan", spark = 0.5 },
}

local function strokeBeat(st, index)
	local spec = BEATS[index] or BEATS[1]
	local origin, dir, right = fpFrame(st)
	local fp = st.footprint or {}
	local r0, c0 = st.releaseAt, st.contactAt
	if c0 <= r0 then
		c0 = r0 + 0.08
	end
	local draw0 = r0 - 0.09
	local p0 = spot(origin, dir, right, spec.p0[1], spec.p0[2], spec.p0[3])
	local p1 = spot(origin, dir, right, spec.p1[1], spec.p1[2], spec.p1[3])
	local line = newLine(st, { whole = true })
	local front = floorFront(st, "CrescentThin")
	local fired, sliced = false, false
	handRapier(st, st.tailUntil)
	st.perform = function(t, motion)
		local load, strike, recover = swingWeights(t, st.windupAt, r0, 0.38, 0.25) -- p2: strike held to r0 + 0.38 (gate peak r0 + 0.39)
		if index == 1 then -- lunge: the tail drives, the body thrusts forward, bill level
			pose(motion, "tail", rot(0, 35, 0), load)
			pose(motion, "tail", rot(0, -40, 0), strike)
			pose(motion, "spine", rot(-6, 0, 0), load)
			body(motion, CFrame.new(0, 0, -2.2), strike)
			pose(motion, "bill", rot(6, 0, 0), strike)
			spread(motion, -25, -10, strike)
		elseif index == 2 then -- parry: the head sweeps the bill across and up, the left fin raised as a guard
			pose(motion, "head", rot(-10, 30, -15), load)
			pose(motion, "head", rot(25, -35, 20), strike)
			body(motion, CFrame.Angles(0, 0, rad(-18)), strike)
			pose(motion, "finL", rot(0, -20, -45), strike)
			pose(motion, "tail", rot(0, 25, 0), strike)
		else -- cut: the head rises then falls through the cut, the body rolls into it
			pose(motion, "head", rot(35, -15, 0), load)
			pose(motion, "head", rot(-30, 25, 0), strike)
			body(motion, CFrame.Angles(rad(-8), 0, rad(22)), strike)
			pose(motion, "tail", rot(0, -30, 0), strike)
			spread(motion, 15, 30, strike)
		end
		pose(motion, "sail", rot(0, 0, 0), recover)
	end
	addLayer(st, function(t)
		if t < draw0 then
			stamp(st, "stance", window(t, st.windupAt, draw0))
			return true
		end
		local src = sourcePoint(st)
		local drawK = easeOut(window(t, draw0, r0), 1.6)
		local split = smooth(window(t, c0, c0 + 0.2))
		local fade = window(t, c0 + 0.12, st.tailUntil)
		local a = p0
		if src and t < r0 then
			a = p0:Lerp(src, 0.25 * (1 - drawK)) -- the line leaves the bill tip
		end
		local tip = a:Lerp(p1, drawK)
		local hot = if t < c0 then 0.15 + 0.25 * drawK else 1 - window(t, c0 + 0.03, c0 + 0.2) * 0.6
		setLine(line, a, tip, 0.9, 1 - fade, split, hot)
		stamp(st, "line", math.abs(p1.Y - p0.Y) * drawK * (1 - fade))
		-- The damage front at the slice: a flat floor-dark crescent across the fan or a bar running down the lane.
		if front then
			local fk = window(t, c0 - 0.03, c0 + 0.06)
			local gone = window(t, c0 + 0.1, c0 + 0.28)
			if fk <= 0 or gone >= 1 then
				hide(front)
			elseif spec.front == "lane" then
				local length, width = fp.length or 42.5, fp.width or 13.6
				-- the crescent's bulge stays inside the lane end and sides (law 10 drawn edge)
				local along = (1 + 0.25 * width) + (length - 1 - 0.7 * width) * math.min(1, easeOut(fk, 2))
				local fcf = CFrame.lookAlong(origin + dir * along + UP * 0.2, dir)
				placeFlat(st, front, fcf, Vector3.new(1, 0.03, 0.43) * width * 0.94)
				front:SetTransparency(0.25 + 0.75 * gone)
				stamp(st, "front", width * (1 - gone))
			else
				local radius = fp.radius or 24
				local half = rad((fp.angle or 120) / 2)
				local r = math.max(2, radius * easeOut(fk, 2))
				-- a chord across the fan at half its radius, its ends and bulge inside the fan edge (law 10 drawn edge)
				local w = math.min(2 * 0.5 * r * math.tan(half), 1.4 * r)
				local fcf = CFrame.lookAlong(origin + UP * 0.2 + dir * r * 0.5, dir)
				placeFlat(st, front, fcf, Vector3.new(1, 0.03, 0.25) * w)
				front:SetTransparency(0.25 + 0.75 * gone)
				stamp(st, "front", r * (1 - gone))
			end
		end
		if not fired and t >= r0 then
			fired = true
			cue("EnGarde" .. index, st, p1)
			burst(st, "Energy", "SparkShower", { at = CFrame.new(p1), size = 5, lifetime = 0.25, color = TINT })
		end
		if not sliced and t >= c0 then
			sliced = true
			spark(st, (p0 + p1) * 0.5, 14 * spec.spark + 6, 0.45)
		end
		return t < st.tailUntil
	end)
end

-- Finisher (rework 1: the X was F01's finisher): the bill writes a rapier curl, one continuous silver line that loops a
-- full circle 15 tall and ends in a flick up and out, in the plane facing the camera, during the wind-up; a storm-blue
-- trailing edge rides below-outside the line. At release the curl flies down the short lane on the server sweep and
-- slices at the lane end (white-hot only at the slice).
local CURL_N = 16
local function curlPoint(u)
	-- u 0..0.78: a slightly tightening loop from the bottom, anticlockwise, 1.1 turns; u 0.78..1: the flick up and out
	if u <= 0.78 then
		local k = u / 0.78
		local th = -math.pi * 0.5 + k * math.pi * 2.2
		local r = 7.2 * (1 - 0.12 * k)
		return Vector2.new(-1.5 + r * math.cos(th), 8.2 + r * math.sin(th)), Vector2.new(math.cos(th), math.sin(th))
	end
	local k = (u - 0.78) / 0.22
	local th = -math.pi * 0.5 + math.pi * 2.2
	local r = 7.2 * 0.88
	local a = Vector2.new(-1.5 + r * math.cos(th), 8.2 + r * math.sin(th))
	local b = Vector2.new(10.5, 17.5)
	return a:Lerp(b, k), Vector2.new(0.6, -0.8)
end

local function finisherX(st)
	local origin, dir = fpFrame(st)
	local fp = st.footprint or {}
	local length = fp.length or 42.5
	local width = fp.width or 13.6
	local p1 = st.parts[1]
	local hitAt = (type(p1) == "table" and p1.at) or st.contactAt
	local dur = math.max(0.1, sweepOf(st))
	local reduced = st.quality == "Reduced"
	local n = if reduced then 10 else CURL_N
	local segs = {}
	for i = 1, n do
		segs[i] = newLine(st, { haze = not reduced or i % 2 == 0, edgeK = 1.4, whole = true })
	end
	local front = floorFront(st, "CrescentThin")
	local light = castLight(st, STEEL, 18)
	local landed = false
	handRapier(st, st.tailUntil)
	st.perform = function(t, motion)
		-- p2: the flick lands by release (the gate holds the release frame) and holds through the flight
		local r = st.releaseAt
		local rise = smooth(window(t, r - 0.1, r - 0.01))
		local recover = smooth(window(t, r + 0.35, r + 0.65))
		local load = smooth(window(t, st.windupAt, r - 0.1)) * (1 - rise)
		local strike = rise * (1 - recover)
		local write = window(t, st.windupAt, st.releaseAt)
		-- the bill writes the curl: the head circles once (pitch and yaw out of phase), the body rolls with it, then flicks
		local a = write * math.pi * 2.2
		pose(motion, "head", rot(28 * math.sin(a), 32 * math.cos(a), 0), load)
		body(motion, CFrame.Angles(0, 0, rad(16 * math.cos(a))), load)
		body(motion, CFrame.new(0, 0.8, -2.4), strike)
		pose(motion, "head", rot(-20, -25, 0), strike)
		pose(motion, "tail", rot(0, 40, 0), strike)
		spread(motion, 20, 45, strike)
		pose(motion, "sail", rot(0, 0, 0), recover)
	end
	addLayer(st, function(t)
		local write = smooth(window(t, st.windupAt + 0.03, st.releaseAt - 0.02))
		local k = window(t, hitAt, hitAt + dur)
		local fade = window(t, hitAt + dur + 0.05, st.tailUntil)
		local split = smooth(window(t, hitAt + dur, hitAt + dur + 0.22))
		local along = 5 + (length - 10) * easeOut(window(t, st.releaseAt, hitAt + dur), 1.4)
		local centre = origin + dir * along + UP * 0.5
		local scale = (0.75 + 0.25 * write) * (1 - 0.25 * fade)
		local camera = Workspace.CurrentCamera
		local toCam = if camera then unitFlat(camera.CFrame.Position - centre, -dir) else -dir
		local across = Vector3.new(-toCam.Z, 0, toCam.X)
		local function at(v2)
			return centre + across * v2.X * scale + UP * v2.Y * scale
		end
		local top = 0
		local hotK = if t >= hitAt + dur then 1 - window(t, hitAt + dur + 0.1, hitAt + dur + 0.4) else 0.1 + 0.15 * k
		for i, L in segs do
			local u0, u1 = (i - 1) / n, i / n
			local shown = clamp01((write - u0) / (u1 - u0))
			local a, nrm = curlPoint(u0)
			local b = curlPoint(u1)
			-- trailing edge: pushed outward from the loop and down (a storm-blue ribbon behind the stroke)
			L.shift = (across * nrm.X + UP * nrm.Y) * 0.55 * scale - UP * 0.25
			local pa = at(a)
			local pb = at(b)
			local over = (pb - pa) * 0.35 -- the tapered segment ends overlap, so the curl reads as one line
			setLine(L, pa - over, (pa - over):Lerp(pb + over, shown), 1.8, (if shown > 0 then 1 else 0) * (1 - fade), split, hotK)
			if shown > 0 then
				top = math.max(top, (math.max(pa.Y, pb.Y) - origin.Y))
			end
		end
		stamp(st, "curl", top * (1 - fade))
		moveLight(light, centre + UP * 9, 1.2 * write * (1 - fade))
		if front then
			if t >= hitAt and t <= hitAt + dur + 0.2 then
				local fcf = CFrame.lookAlong(origin + dir * ((1 + 0.25 * width) + (length - 1 - 0.7 * width) * k) + UP * 0.2, dir)
				placeFlat(st, front, fcf, Vector3.new(1, 0.03, 0.43) * width * 0.94)
				front:SetTransparency(0.25 + 0.75 * window(t, hitAt + dur, hitAt + dur + 0.2))
				stamp(st, "frontX", width * (1 - window(t, hitAt + dur, hitAt + dur + 0.2)))
			else
				hide(front)
			end
		end
		if t >= st.releaseAt and not st.launched then
			st.launched = true
			cue("FlourishX", st, centre)
			burst(st, "Impact", "SpeedCone", { at = CFrame.lookAlong(origin + UP * 6, dir), size = 16, lifetime = 0.35, direction = dir })
		end
		if k >= 1 and not landed then
			landed = true
			spark(st, centre + UP * 8, 30, 0.6)
			burst(st, "Energy", "Starburst", { at = cameraFacing(centre + UP * 8), size = 10, lifetime = 0.22, color = TINT })
		end
		return t < st.tailUntil
	end)
end

function Moves.M1(st)
	if st.finisher or st.beat == 4 then
		finisherX(st)
	else
		strokeBeat(st, math.clamp(st.beat or 1, 1, 3))
	end
	riposteLayer(st)
	flourishLayer(st)
end

-- ── E · Flèche (RUSH, L-L) ─────────────────────────────────────────────────────────────────────────────────────────
-- Through the wind-up a row of seven piercing rings (Reduced five) strung down the lane along the streak, 10 across near
-- the caster growing to 22 at the far end and rising with the streak (top 24+), each axis yawed 50 degrees off the lane
-- (alternately) and pitched 15 up, so each reads as an ellipse, never a bullseye or a hoop over the caster. At release it runs one lunge down the lane: a silver streak
-- whose white-hot head rides the server sweep front, the caster's dash carrying the near end. Each ring bursts as the
-- head pierces it (white flash, shards, RingBurst Niagara). A floor-dark groove is cut behind the front, a dark bar
-- crosses the lane at the front (law 10), and the ShearWake hangs along the path through the tail.
function Moves.E(st)
	local origin, dir, right = fpFrame(st)
	local fp = st.footprint or {}
	local length = fp.length or 95
	local width = fp.width or 26
	local reduced = st.quality == "Reduced"
	local p1 = st.parts[1]
	local hitAt = (type(p1) == "table" and p1.at) or st.contactAt
	local dur = math.max(0.1, sweepOf(st))
	local endAt = hitAt + dur
	local w0, r0 = st.windupAt, st.releaseAt
	local rings = {}
	local count = if reduced then 5 else 7
	-- Rework 1 (lead return L02-r1 item 1): a row of piercing rings strung down the lane along the streak, small near the
	-- caster and rising toward the far end (the last ring's top 24+), each axis yawed 62 degrees off the lane
	-- and pitched 15 degrees up so it reads as an ellipse from the follow camera (never a hoop over the caster, never end-on). Silver
	-- faces, a storm-blue inner edge and a slate-navy haze behind; the row is complete before release, then each bursts.
	-- Rework 2 (lead return L02-r2 item 2): the row hangs ALONG the path, one ring every 12 studs from 10 out (10, 22 ..
	-- 82 on the 95 lane; Reduced every 18), rising toward the far end (last ring's top 26), each tilted across the lane.
	local spacing = math.min(12, (length - 13) / (count - 1))
	if reduced then
		spacing = math.min(18, (length - 13) / (count - 1))
	end
	local lastAlong = 10 + spacing * (count - 1)
	local function ringH(along)
		return 4 + 16.2 * clamp01((along - 10) / math.max(1, lastAlong - 10)) -- the last ring's top reaches 26
	end
	for i = 1, count do
		local u = (i - 1) / (count - 1)
		local s = if i % 2 == 0 then 1 else -1
		local along = 10 + spacing * (i - 1)
		local yawed = towardDir(dir, right, 48) -- one tilt for the whole row: parallel ellipses standing across the lane
		rings[i] = {
			along = along,
			h = ringH(along),
			d = 8 + 4 * u, -- rework 2: nearly one size, so perspective shows the row receding (rings grown to 18 read as one cluster)
			side = s * 1.5, -- one row on the streak's path (a wide zig-zag read as two stacks); the rise separates them on screen
			axis = (yawed * math.cos(rad(15)) + UP * math.sin(rad(15))).Unit,
			-- rework 2: the silver face is a polygon of own Neon blocks (the pooled RingTorus, like CutLine, stops
			-- rendering past ~30 studs, which left only the near rings in the held frame); the pooled storm-blue edge
			-- and slate haze stay (they show where the ring is near)
			segs = {},
			edge = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = EDGE_STORM, outline = false, size = Vector3.one, cframe = PARK }),
			haze = if not reduced then mesh(st, "RingTorus", { material = Enum.Material.SmoothPlastic, color = SLATE, outline = false, transparency = 0.35, size = Vector3.one, cframe = PARK }) else nil,
			appearAt = w0 + (r0 - w0) * (0.08 + 0.62 * u),
			burst = false,
		}
	end
	local SEGS = if reduced then 7 else 10
	-- Retrofit G04: each hoop side is a straight Line bolt (silver body, white-hot middle) in place of an own Neon block.
	for _, ring in rings do
		for k = 1, SEGS do
			ring.segs[k] = if lineSet(st) then { bolt = Line.Bolt(st.lines, { body = 1, bodyLegs = 1, colour = { emissive = LINE_SILVER, core = STEEL } }) }
				else own(st, "Block", LINE_SILVER, Enum.Material.Neon, Vector3.one)
		end
	end
	local streak = newLine(st, { haze = not reduced })
	local headO = headOrb(st, 2.2)
	local head = if headO then nil else own(st, "Ball", STEEL, Enum.Material.Neon, Vector3.one)
	local groove = own(st, "Block", FLOOR_DARK, Enum.Material.SmoothPlastic, Vector3.one)
	local front = floorFront(st, "CrescentThick")
	local light = castLight(st, STEEL, 22)
	local wakes = 0
	handRapier(st, st.tailUntil)
	st.perform = function(t, motion)
		local coil = smooth(window(t, w0, r0))
		local lunge = smooth(window(t, r0 - 0.04, r0 + 0.08))
		local settle = smooth(window(t, endAt + 0.2, endAt + 0.6)) -- p2: lunge held past the gate peak
		-- coil: an S-bend (head one way, tail the other), fins folded back; lunge: straight as a blade, bill level
		pose(motion, "head", rot(8, 22, 0), coil * (1 - lunge))
		pose(motion, "tail", rot(0, -45, 0), coil * (1 - lunge))
		pose(motion, "spine", rot(-10, -10, 0), coil * (1 - lunge))
		pose(motion, "tail", rot(0, 25 * math.sin((t - r0) * 40), 0), lunge * (1 - settle))
		spread(motion, -40, -15, math.max(coil, lunge) * (1 - settle))
		body(motion, CFrame.new(0, 0.6, -1.5), lunge * (1 - settle))
	end
	addLayer(st, function(t)
		local camera = Workspace.CurrentCamera
		local camPos = camera and camera.CFrame.Position
		local frontAlong = length * window(t, hitAt, endAt)
		local fade = window(t, endAt + 0.1, st.tailUntil)
		-- Rings: appear one by one through the wind-up (complete before release), burst as the head passes.
		local tallestRing = 0
		for _, ring in rings do
			local centre = origin + dir * ring.along + right * ring.side + UP * ring.h
			local shown = smooth(window(t, ring.appearAt, ring.appearAt + 0.1))
			local passed = t >= hitAt and frontAlong >= ring.along
			if passed and not ring.burst then
				ring.burst = true
				ring.burstAt = t
				sburst(st, "RingBurst", { at = cameraFacing(centre), size = ring.d * 1.3, lifetime = 0.6, color = TINT })
				cue("RingBurst", st, centre)
			end
			local bk = if ring.burstAt then window(t, ring.burstAt, ring.burstAt + 0.2) else 0
			local d = ring.d * (0.75 + 0.25 * shown) * (1 + 0.4 * bk)
			local zAxis = ring.axis:Cross(UP)
			zAxis = if zAxis.Magnitude > 1e-3 then zAxis.Unit else right
			local cf = CFrame.fromMatrix(centre, zAxis:Cross(ring.axis), ring.axis, zAxis)
			local away = if camPos then (centre - camPos).Unit else dir
			-- rings the follow camera reaches (it rides the dash) fade out before they fill the screen (rework 2: only
			-- inside 8-16 studs, so the near rings of the row stay in the held frame)
			local camK = if camPos then clamp01(((centre - camPos).Magnitude - 12) / 10) else 1
			shown *= camK
			local hidden = shown <= 0.01
			local segTr = if hidden then 1 else math.max(1 - shown, bk ^ 1.5)
			local segColour = LINE_SILVER:Lerp(STEEL, if ring.burstAt then 1 - bk else 0)
			local R = d * 0.5
			local n = #ring.segs
			local segLen = 2 * R * math.sin(math.pi / math.max(n, 3)) * 1.1
			local th = 1.1 * (1 - 0.6 * bk)
			for k, seg in ring.segs do
				if seg.bolt then
					if segTr >= 0.999 then
						Line.Hide(seg.bolt)
					else
						local a = (k - 0.5) / n * 2 * math.pi
						local mid = centre + (cf.RightVector * math.cos(a) + cf.LookVector * math.sin(a)) * R
						local tangent = -cf.RightVector * math.sin(a) + cf.LookVector * math.cos(a)
						Line.Pose(seg.bolt, mid - tangent * segLen * 0.5, mid + tangent * segLen * 0.5,
							{ alpha = 1 - segTr, width = th, body = th * 1.4, amp = 0 })
					end
				elseif segTr >= 0.999 then
					seg.Transparency = 1
					seg.CFrame = PARK
				else
					local a = (k - 0.5) / n * 2 * math.pi
					local mid = centre + (cf.RightVector * math.cos(a) + cf.LookVector * math.sin(a)) * R
					local tangent = -cf.RightVector * math.sin(a) + cf.LookVector * math.cos(a)
					seg.Size = Vector3.new(th, th, segLen)
					seg.CFrame = CFrame.lookAlong(mid, tangent)
					seg.Color = segColour
					seg.Transparency = segTr
				end
			end
			if ring.edge then
				ring.edge:SetSize(Vector3.new(d * 0.86, 0.9 * (1 - 0.6 * bk), d * 0.86))
				ring.edge:PivotTo(cf + away * 0.3)
				ring.edge:SetTransparency(if hidden then 1 else math.max(1 - shown, bk ^ 1.2))
			end
			if ring.haze then
				ring.haze:SetSize(Vector3.new(d * 1.12, 2.6, d * 1.12))
				ring.haze:PivotTo(cf + away * 1.2)
				ring.haze:SetTransparency(if hidden then 1 else math.max(1 - shown * 0.65, 0.35 + 0.65 * bk))
			end
			if shown > 0 and bk < 1 then
				tallestRing = math.max(tallestRing, ring.h + d * 0.5 * math.sqrt(1 - ring.axis.Y ^ 2))
			end
		end
		stamp(st, "rings", tallestRing)
		-- The streak: from the lane start to the front, its head white-hot at the front.
		if t >= r0 then
			local root = casterRoot(st)
			-- the streak never starts inside the dash camera's first 16 studs (seen end-on there it read as a white wedge, G4)
			local camAlong = if camPos then (camPos - origin):Dot(dir) else -100
			local tailAlong = math.max(0, camAlong + 16)
			local tail = origin + dir * tailAlong + UP * ringH(tailAlong)
			local headPos = origin + dir * math.max(frontAlong, 2) + UP * ringH(math.max(frontAlong, 2))
			if t < hitAt and root then
				headPos = root.Position + dir * 1.5
			end
			if (headPos - origin):Dot(dir) <= tailAlong + 0.5 then
				tail = headPos
			end
			setLine(streak, tail:Lerp(headPos, window(t, endAt, st.tailUntil)), headPos, 0.8, 1 - fade, 0, 0.5 - 0.4 * window(t, endAt, endAt + 0.3))
			if headO then
				local headCam = if camPos then clamp01(((headPos - camPos).Magnitude - 12) / 10) else 1
				local hk = 1 - window(t, endAt, endAt + 0.15)
				Orb.Place(headO, headPos, math.max(0.05, 2.2 * hk), hk * headCam)
			end
			if head then
				-- the white-hot head fades where the dash camera reaches it (no white disc over the screen)
				local headCam = if camPos then clamp01(((headPos - camPos).Magnitude - 12) / 10) else 1
				head.Size = Vector3.one * 2.2 * (1 - window(t, endAt, endAt + 0.15))
				head.CFrame = CFrame.new(headPos)
				head.Transparency = 1 - (1 - window(t, endAt, endAt + 0.15)) * headCam
			end
			stamp(st, "streak", frontAlong * (1 - fade))
			moveLight(light, headPos + UP * 2, 1.4 * (1 - window(t, endAt, endAt + 0.3)))
			-- The groove behind the front and the dark bar at the front.
			if groove then
				local len = math.max(0.2, frontAlong)
				groove.Size = Vector3.new(1.4 * (1 - 0.5 * fade), 0.14, len)
				groove.CFrame = CFrame.lookAlong(origin + dir * (len * 0.5) + UP * 0.1, dir)
				groove.Transparency = 0.15 + 0.85 * fade
			end
			if front then
				if t >= hitAt and t <= endAt + 0.12 then
					front:SetSize(Vector3.new(1, 0.02, 0.45) * width * 1.02)
					front:PivotTo(CFrame.lookAlong(origin + dir * frontAlong + UP * 0.2, dir))
					front:SetTransparency(0.15 + 0.85 * window(t, endAt, endAt + 0.12))
					stamp(st, "front", width * (1 - window(t, endAt, endAt + 0.12)))
				else
					hide(front)
				end
			end
			-- ShearWake along the path (Full 3, Reduced 1), planted as the front passes.
			local want = if reduced then 1 else 3
			if wakes < want and t >= hitAt and frontAlong >= length * (wakes + 0.5) / want then
				wakes += 1
				local p = origin + dir * (length * (wakes - 0.5) / want) + UP * 4
				sburst(st, "ShearWake", { at = cameraFacing(p), size = 60, lifetime = 0.9, color = TINT })
			end
		else
			if headO then
				Orb.Hide(headO)
			end
			if head then
				head.Transparency = 1
			end
		end
		if t >= r0 and not st.launched then
			st.launched = true
			cue("Fleche", st, origin)
			burst(st, "Impact", "SpeedCone", { at = CFrame.lookAlong(origin + UP * 4, dir), size = 22, lifetime = 0.4, direction = dir })
		end
		if t >= endAt and not st.ended then
			st.ended = true
			local tip = origin + dir * length + UP * 3
			spark(st, tip, 26, 0.55)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(origin + dir * length + UP * 0.2), size = 22, lifetime = 0.55, color = TINT_STORM })
		end
		return t < st.tailUntil
	end)
	riposteLayer(st)
end

-- ── F · Riposte (BLINK, D-S at the blink's end) ────────────────────────────────────────────────────────────────────
-- It steps aside from nothing: through the wind-up the caster leans and slides to its right, leaving two upright
-- silver after-lines and a slate haze where it stood. At release it is gone and appears behind the pack: one cut, a
-- crescent slash 28 across standing diagonal through the pack (its plane facing the camera, a white-hot line along its
-- chord), a floor-dark ring running out to the disc edge, and a steel spark burst.
function Moves.F(st)
	local fp = st.footprint or {}
	local dest = typeof(fp.origin) == "Vector3" and fp.origin or (st.origin or Vector3.zero)
	local start = typeof(st.origin) == "Vector3" and st.origin or dest
	local radius = fp.radius or 16
	local reduced = st.quality == "Reduced"
	local r0 = st.releaseAt
	local _, dir, right = frameOf(st)
	local after = { newLine(st, { haze = false }), newLine(st, { haze = false }) }
	local slash = mesh(st, "CrescentThin", { material = Enum.Material.Neon, color = LINE_SILVER, outline = false, size = Vector3.one, cframe = PARK })
	-- rework 1 (L02-r1 item 4): a storm-blue edge crescent just behind the silver cut, a touch larger, so the arc reads
	-- silver on blue over the pack
	local slashEdge = mesh(st, "CrescentThin", { material = Enum.Material.Neon, color = EDGE_STORM, outline = false, size = Vector3.one, cframe = PARK })
	local slashHaze = if not reduced then mesh(st, "CrescentThin", { material = Enum.Material.SmoothPlastic, color = SLATE, outline = false, transparency = 0.45, size = Vector3.one, cframe = PARK }) else nil
	local chord = newLine(st, { haze = false, edge = false })
	local ring = mesh(st, "RingWall", { material = Enum.Material.SmoothPlastic, color = FLOOR_DARK, outline = false, size = Vector3.one, cframe = PARK })
	local light = castLight(st, STEEL, 16)
	local fired = false
	handRapier(st, r0 + 0.5)
	st.perform = function(t, motion)
		local step = smooth(window(t, st.windupAt, r0))
		local cut = smooth(window(t, r0, r0 + 0.1)) * (1 - smooth(window(t, r0 + 0.5, st.tailUntil))) -- p2: held past the gate peak
		body(motion, CFrame.new(1.6, 0, 0) * CFrame.Angles(0, 0, rad(-30)), step * (1 - cut))
		pose(motion, "tail", rot(0, 35, 0), step * (1 - cut))
		spread(motion, -30, -20, step)
		motion.hidden = motion.hidden or (t > r0 - 0.05 and t < r0 + 0.03)
		pose(motion, "head", rot(-20, -50, 0), cut)
		pose(motion, "tail", rot(0, 45, 0), cut)
		body(motion, CFrame.Angles(0, 0, rad(25)), cut)
	end
	addLayer(st, function(t)
		local step = smooth(window(t, st.windupAt, r0))
		local goneA = window(t, r0, r0 + 0.35)
		-- the after-lines where it stood: two upright silver lines 7 tall, a stride apart
		for i, L in after do
			-- folded into the destination (lead 19:05, law 10): the after-lines mark where it will appear, inside the disc
			local base = dest + right * (-0.8 + (i - 1) * 1.6)
			setLine(L, base + UP * 0.5, base + UP * (0.5 + 7 * step), 0.25, step * (1 - goneA), goneA, 0.3)
		end
		stamp(st, "sidestep", 7 * step * (1 - goneA))
		if t > st.windupAt + 0.06 and not st.stepped then
			st.stepped = true
			cue("Sidestep", st, start)
			burst(st, "Energy", "SparkShower", { at = CFrame.new(start + UP * 3), size = 7, lifetime = 0.3, color = TINT })
		end
		if t < r0 then
			return true
		end
		if not fired then
			fired = true
			cue("RiposteCut", st, dest)
			spark(st, dest + UP * 8, 30, 0.6)
		end
		-- the cut opens just after the landing and holds as one clear arc until the tail (rework 1)
		local k = easeOut(window(t, r0 + 0.02, r0 + 0.1), 2)
		local fade = window(t, r0 + 0.48, st.tailUntil)
		local camera = Workspace.CurrentCamera
		local fwd = if camera then unitFlat(dest - camera.CFrame.Position, dir) else dir
		local pos = dest + UP * 5 + fwd * 15 -- through the pack beyond the caster, not over the follow camera
		local across = fwd:Cross(UP).Unit
		local cf = CFrame.fromMatrix(pos, across, -fwd, -UP) * CFrame.Angles(0, rad(35), 0)
		local W = 20 * (0.4 + 0.6 * k)
		if slash then
			slash:SetSize(Vector3.new(1, 0.05, 0.42) * W)
			slash:PivotTo(cf)
			slash:SetColor(LINE_SILVER:Lerp(STEEL, 1 - window(t, r0 + 0.04, r0 + 0.16)))
			slash:SetTransparency(if k <= 0 then 1 else fade ^ 1.3)
		end
		if slashEdge then
			slashEdge:SetSize(Vector3.new(1.04, 0.05, 0.47) * W)
			slashEdge:PivotTo(cf + fwd * 0.4)
			slashEdge:SetTransparency(if k <= 0 then 1 else fade ^ 1.1)
		end
		if slashHaze then
			slashHaze:SetSize(Vector3.new(1.16, 0.05, 0.66) * W)
			slashHaze:PivotTo(cf + fwd * 0.9)
			slashHaze:SetTransparency(if k <= 0 then 1 else 0.35 + 0.65 * fade)
		end
		local diag = (across * math.cos(rad(35)) - UP * math.sin(rad(35))).Unit
		setLine(chord, pos - diag * W * 0.45, pos + diag * W * 0.45, 0.4, (if k > 0 then 1 else 0) * (1 - fade), smooth(window(t, r0 + 0.3, r0 + 0.5)), 1 - window(t, r0 + 0.06, r0 + 0.2))
		stamp(st, "cut", W * 0.75 * (1 - fade))
		if ring then
			local rk = easeOut(window(t, r0, r0 + 0.12), 2)
			local r = 3 + (radius - 3.6) * rk -- the wall's outer face stays inside the disc edge (law 10)
			ring:SetSize(Vector3.new(2 * r, 0.5 * (1 - 0.6 * fade), 2 * r))
			ring:PivotTo(CFrame.new(dest + UP * 0.1))
			ring:SetTransparency(0.2 + 0.8 * window(t, r0 + 0.15, r0 + 0.55))
			stamp(st, "ringCut", r * (1 - window(t, r0 + 0.15, r0 + 0.55)))
		end
		moveLight(light, pos, 1.3 * (1 - fade))
		return t < st.tailUntil
	end)
	riposteLayer(st)
end

-- ── R · Signature (MARK, F-M) ─────────────────────────────────────────────────────────────────────────────────────
-- Three strokes carve its initial into the air 20 tall, 9 ahead of the caster, in the plane facing the follow camera:
-- the stem, the bowl (four short chords), the leg. At release the letter flies forward (to 22 out at contact) while a
-- floor-dark brand front sweeps the 140 degree fan to its edge; at contact the letter flashes white and bursts into
-- steel sparks over the pack (the Mark verb's glyph brands each enemy).
local LETTER = { -- (u across, v up) in studs; strokes { from, to, segments }
	{ { -5, 0 }, { -5, 20 } }, -- stem
	{ { -5, 20 }, { 2.5, 19 }, { 5.5, 15.5 }, { 3, 11 }, { -5, 10.2 } }, -- bowl
	{ { -2.5, 10.2 }, { 6, 0 } }, -- leg
}
local STROKES = { { 0.05, 0.27 }, { 0.3, 0.52 }, { 0.55, 0.72 } } -- fractions of the wind-up

function Moves.R(st)
	local origin, dir, right = fpFrame(st)
	local fp = st.footprint or {}
	local radius = fp.radius or 32
	local half = rad((fp.angle or 140) / 2)
	local reduced = st.quality == "Reduced"
	local w0, r0, c0 = st.windupAt, st.releaseAt, st.contactAt
	if c0 <= r0 then
		c0 = r0 + 0.25
	end
	local segs = {}
	for s, stroke in LETTER do
		for j = 1, #stroke - 1 do
			table.insert(segs, { stroke = s, j = j, n = #stroke - 1, a = stroke[j], b = stroke[j + 1],
				L = newLine(st, { haze = not reduced or s ~= 2, whole = true }) }) -- one mesh per stroke while unsplit (no beads)
		end
	end
	local front = floorFront(st, "CrescentThick")
	local light = castLight(st, STEEL, 20)
	local branded = false
	handRapier(st, c0 + 0.3)
	st.perform = function(t, motion)
		local w = window(t, w0, r0)
		local carve = smooth(window(t, w0, w0 + 0.08)) * (1 - smooth(window(t, r0, r0 + 0.25)))
		-- the bill traces the strokes: stem (head down), bowl (head round), leg (head down-right)
		local p, y = 0, 0
		if w < STROKES[1][2] then
			p = 35 - 70 * window(w, STROKES[1][1], STROKES[1][2])
		elseif w < STROKES[2][2] then
			local a = window(w, STROKES[2][1], STROKES[2][2]) * math.pi
			p, y = 35 * math.cos(a), -30 * math.sin(a)
		else
			local k = window(w, STROKES[3][1], STROKES[3][2])
			p, y = -5 - 30 * k, -25 * k
		end
		pose(motion, "head", rot(p, y, 0), carve)
		pose(motion, "tail", rot(0, -y * 0.6, 0), carve)
		spread(motion, 20, 40, carve)
		local thrust = smooth(window(t, r0 - 0.05, r0 + 0.08)) * (1 - smooth(window(t, c0, c0 + 0.4)))
		body(motion, CFrame.new(0, 0, -1.8), thrust)
		pose(motion, "head", rot(10, 0, 0), thrust)
	end
	addLayer(st, function(t)
		local w = window(t, w0, r0)
		local fly = easeOut(window(t, r0, c0), 1.6)
		local fade = window(t, c0 + 0.1, st.tailUntil)
		local shatter = smooth(window(t, c0, c0 + 0.25))
		local dist = 13 + 11 * fly
		local base = origin + dir * dist + UP * (1 + 1.5 * fly)
		local scale = 1 - 0.15 * fly
		local tallest = 0
		for _, seg in segs do
			local span = STROKES[seg.stroke]
			local k = window(w, span[1] + (span[2] - span[1]) * (seg.j - 1) / seg.n, span[1] + (span[2] - span[1]) * seg.j / seg.n)
			local a = base + right * seg.a[1] * scale + UP * seg.a[2] * scale
			local b = base + right * seg.b[1] * scale + UP * seg.b[2] * scale
			local over = (b - a).Unit * 0.9 -- strokes overlap at the joints so the letter reads as one line, not beads
			a, b = a - over, b + over
			local hot = if t < r0 then 0.6 else (if t < c0 then 0.8 else 1 - fade)
			setLine(seg.L, a, a:Lerp(b, k), 1.5, (if k > 0 then 1 else 0) * (1 - fade), shatter, hot)
			if k > 0 then
				tallest = math.max(tallest, math.max(seg.a[2], seg.b[2]) * scale)
			end
		end
		stamp(st, "letter", tallest * (1 - fade))
		moveLight(light, base + UP * 10, 1.0 * smooth(w) * (1 - fade))
		-- The brand front: a floor-dark crescent across the fan from the letter out to the fan edge at contact.
		if front then
			if t >= r0 and t <= c0 + 0.25 then
				local r = 9 + (radius - 9) * window(t, r0, c0)
				-- a chord across the fan at half its radius, ends and bulge inside the fan edge (law 10 drawn edge)
				local w = math.min(2 * 0.5 * r * math.tan(half), 1.4 * r)
				local fcf = CFrame.lookAlong(origin + UP * 0.2 + dir * r * 0.5, dir)
				placeFlat(st, front, fcf, Vector3.new(1, 0.03, 0.25) * w)
				front:SetTransparency(0.2 + 0.8 * window(t, c0, c0 + 0.25))
				stamp(st, "brandFront", r * (1 - window(t, c0, c0 + 0.25)))
			else
				hide(front)
			end
		end
		if t >= w0 + 0.03 and not st.carving then
			st.carving = true
			cue("SignatureCarve", st, base)
		end
		if t >= r0 and not st.launched then
			st.launched = true
			cue("SignatureFly", st, base)
			burst(st, "Energy", "SparkShower", { at = CFrame.new(base + UP * 10), size = 10, lifetime = 0.35, color = TINT })
		end
		if t >= c0 and not branded then
			branded = true
			cue("SignatureBrand", st, base)
			spark(st, base + UP * 10, 34, 0.6)
			burst(st, "Energy", "Starburst", { at = cameraFacing(base + UP * 10), size = 14, lifetime = 0.25, color = TINT })
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(origin + dir * radius * 0.55 + UP * 0.3), size = radius * 1.4, lifetime = 0.7, color = TINT_STORM })
		end
		return t < st.tailUntil
	end)
	riposteLayer(st)
end

-- ── Q set piece: the sky darkens to storm blue, one per client ────────────────────────────────────────────────────
-- Through the shared SkySetPiece arbiter (batch 4 b4sky), which captures the base once for every overlapping sky cast
-- and restores it when the last one ends.
local SkySetPiece = optional(controllers, "SkySetPiece")
local ashSky = nil -- (template name kept for the shared Debug/Stop entry points) the live storm sky, one per client

-- rework 1: the storm darkens slowly to its darkest under the full lattice (w0 + 3.1)
local function acquireSky(st, center)
	-- rework 2: the sky is darkest as the Q lattice completes (w0 + 3.6 = c + 2.15)
	if ashSky and not ashSky.done then
		if st.tailUntil > ashSky.untilAt then
			ashSky.untilAt = st.tailUntil
		end
		return ashSky
	end
	local sk = { center = center, startAt = st.windupAt + 0.5, fullAt = st.windupAt + 3.6, untilAt = st.tailUntil,
		reduced = st.quality == "Reduced", castId = st.castId }
	local piece = SkySetPiece and SkySetPiece.Push("L02")
	sk.piece = piece
	if piece and piece:Base("Atmosphere", "Color") ~= nil then
		local function base(key)
			return piece:Base("Atmosphere", key)
		end
		sk.atmo = { Color = base("Color"), Decay = base("Decay"), Haze = base("Haze"), Glare = base("Glare"),
			Density = base("Density") }
	end
	if piece then
		-- rework 1: the storm darkens the world through Lighting (Neon lines are self-lit, so they keep their silver and
		-- white while the field, sky and creatures go storm blue); the base is read once through the arbiter
		sk.light = { Brightness = piece:Base("Lighting", "Brightness"), Ambient = piece:Base("Lighting", "Ambient"),
			OutdoorAmbient = piece:Base("Lighting", "OutdoorAmbient"), ClockTime = piece:Base("Lighting", "ClockTime"), ColorShift_Top = piece:Base("Lighting", "ColorShift_Top") }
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
	-- The sky runs on its cast's clock (hit-stop and gate holds pause it), like every other layer.
	if sk.castId and casts[sk.castId] then
		now = clockOf(sk.castId)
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
	local near = 1 - clamp01((d - 140) / 60)
	local amount = math.min(on, 1 - off) * near
	sk.amount = amount
	-- Storm blue: the world cools and darkens a step toward slate blue; the Neon silver lattice keeps its white.
	local a = sk.atmo
	sk.piece:Set({
		-- no ColorCorrection darkening (it greyed the white-hot core lines too); the world darkens through Lighting
		ColorCorrection = { Saturation = -0.25 * amount,
			Brightness = 0,
			Contrast = 0.1 * amount, TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(196, 208, 240), amount) }, -- a light cool tint: a strong blue tint turned the silver and white lattice blue (rework 1)
		Lighting = sk.light and sk.light.Brightness and {
			Brightness = sk.light.Brightness * (1 - (if sk.reduced then 0.45 else 0.6) * amount),
			Ambient = sk.light.Ambient and sk.light.Ambient:Lerp(Color3.fromRGB(40, 58, 100), amount) or nil,
			OutdoorAmbient = sk.light.OutdoorAmbient and sk.light.OutdoorAmbient:Lerp(Color3.fromRGB(52, 74, 124), amount) or nil,
			ClockTime = sk.light.ClockTime and (sk.light.ClockTime + (19.2 - sk.light.ClockTime) * amount) or nil, -- the sky goes storm blue
			ColorShift_Top = sk.light.ColorShift_Top and sk.light.ColorShift_Top:Lerp(Color3.fromRGB(70, 100, 170), amount) or nil,
		} or nil,
		Atmosphere = a and {
			Color = a.Color:Lerp(Color3.fromRGB(70, 96, 146), amount),
			Decay = a.Decay:Lerp(Color3.fromRGB(30, 40, 66), amount),
			-- rework 1: no thicker air (density 0.36 / haze 2.4 fogged every lattice line past ~25 studs); the storm is the
			-- grade, the sky colour and the floor bank
			Haze = a.Haze + (math.min(a.Haze, 0.6) - a.Haze) * amount,
			Glare = a.Glare + (0 - a.Glare) * amount,
			Density = a.Density,
		} or nil,
	})
end

-- Q · A thousand cuts (BLINK, MULTI of four L-XL lanes). Timeline (cast clock; w0 = acceptance, r0 = release = w0 + 1.4,
-- c = contact = r0 + 0.05, parts at c, c + 0.9, c + 1.7, c + 2.95, tail to c + 4.05):
--   w0 .. w0 + 0.7  the salute: a phantom rapier 46 tall rises before the caster, bill and blade raised; the sky starts
--                   to darken to storm blue (full at w0 + 1.0).
--   w0 + 0.7 .. r0  the blade tips forward down the lane and fades; the pet vanishes at w0 + 1.15.
--   phase 1 (r0 .. c + 0.9): five passes criss-cross the lane, each a white-hot head with a silver line left behind.
--   phase 2 (c + 0.9 .. c + 1.7): ten passes. Phase 3 (c + 1.7 .. c + 2.45): too many to count (Full 25, Reduced 10).
--   The lattice (lines from wall to wall of the lane, 35 tall over the near half, rising to 48 at the far end so the
--   hero reaches the Q minimum) hangs dim and shimmering; slate storm haze rolls along the lane floor.
--   c + 2.0: it reappears at the start, back turned (facing the camera), and slowly sheathes its bill.
--   c + 2.95 (the click): every line flashes white-hot and cuts at once (the halves slide apart and fall), a lattice flash
--   at four points down the lane, the Launch. The tail lets the halves fall and the storm lift.
local Q_LANE_W = 33 -- lines end at +-16.5 (the lane is 34 wide)
local Q_NEAR_H = 35 -- the roster's lattice height
local Q_FAR_H = 48 -- the far end rises to 48 (law 1: the hero reaches 45+)
local Q_SALUTE_H = 46 -- the salute rapier

function Moves.Q(st)
	local fp = st.footprint or {}
	local partsFp = fp.parts or {}
	local laneFp = partsFp[1] or fp
	local origin = typeof(laneFp.origin) == "Vector3" and laneFp.origin or (st.origin or Vector3.zero)
	local dir = if typeof(laneFp.direction) == "Vector3" then unitFlat(laneFp.direction, st.direction) else st.direction
	local right = rightOf(dir)
	local length = laneFp.length or 130
	local reduced = st.quality == "Reduced"
	local w0, r0 = st.windupAt, st.releaseAt
	local c = partAt(st, 1)
	local phase2, phase3, click = partAt(st, 2), partAt(st, 3), partAt(st, 4)
	local back = c + 2.0
	acquireSky(st, origin + dir * length * 0.5)

	-- The salute rapier (allocated first: the pool budget is 120 Full / 50 Reduced meshes per cast): a needle blade 46 tall over a bell guard, slate haze behind it.
	local blade = mesh(st, "SpikeSingle", { material = Enum.Material.Neon, color = SILVER, outline = false, size = Vector3.one, cframe = PARK })
	local bladeHaze = if not reduced then mesh(st, "SpikeSingle", { material = Enum.Material.SmoothPlastic, color = SLATE, outline = false, transparency = 0.45, size = Vector3.one, cframe = PARK }) else nil
	local guard = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = STEEL, outline = false, size = Vector3.one, cframe = PARK })
	-- The passes: deterministic per cast, alternating walls, criss-crossing (rising and falling diagonals).
	-- each line is three own Neon blocks (two halves and the storm-blue edge; the pooled CutLine vanished past ~30 studs);
	-- the slate dark is the storm bank, the sky and the floor scars. Counts fit the own cap (Full 100, Reduced 45) with
	-- the heads, scars and light (rework 1)
	local counts = if reduced then { 3, 4, 7 } else { 5, 8, 13 }
	-- phase 1 starts as the pet vanishes (w0 + 1.1), so the first passes already cross the lane at the release beat
	-- rework 2: phase 3 completes by c + 2.15, so the whole lattice hangs 0.8 s before the click (the held frame)
	local windows = { { w0 + 1.1, r0 + 0.3 }, { phase2, phase3 - 0.05 }, { phase3, c + 2.15 } }
	local seed = 0
	for i = 1, #tostring(st.castId) do
		seed += string.byte(tostring(st.castId), i) * i
	end
	local passes = {}
	local halfW = Q_LANE_W * 0.5
	for ph = 1, 3 do
		local n = counts[ph]
		local a0, a1 = windows[ph][1], windows[ph][2]
		for k = 1, n do
			local i = #passes + 1
			local s = if i % 2 == 0 then 1 else -1
			-- Rework 2 (lead return L02-r2 item 1): a woven lattice wall, not one dominant X. Each pass crosses the lane
			-- from near one wall to near the other at its own depth (spread evenly from 24 to the far end) and in its own
			-- height band, rising or falling by 6-16 studs, so neighbouring lines cross as a trellis of diamonds at many
			-- heights instead of all passing through one point; every fifth pass is a steep stroke for varied angles.
			-- The lattice stands 35 near and rises to 48 at the far end.
			local function topAt(f)
				return Q_NEAR_H + (Q_FAR_H - Q_NEAR_H) * clamp01((f - 14) / (length - 24))
			end
			local slot = ((i - 1 + hash(seed + i * 3.1)) / 26) % 1 -- depth coverage, jittered (26 = the Full pass count)
			local fa = 14 + (length - 24) * slot ^ 1.35 -- denser where the follow camera sees the lattice whole
			local fb = math.clamp(fa + (1 + 5 * hash(seed + i * 5.7)) * (if hash(seed + i * 4.4) < 0.5 then 1 else -1), 12, length - 4)
			local xa = s * halfW * (0.75 + 0.25 * hash(seed + i * 6.3))
			local xb = -s * halfW * (0.75 + 0.25 * hash(seed + i * 8.1))
			local top = topAt(fa)
			local rising = hash(seed + i * 9.2) < 0.5
			local span = top * (0.17 + 0.28 * hash(seed + i * 2.3))
			if i % 5 == 0 then
				span = top * (0.55 + 0.3 * hash(seed + i * 2.3)) -- a steep stroke
				xb = xb * 0.4
			end
			local mid = span * 0.5 + 1 + (top - span - 1) * hash(seed + i * 7.9) ^ 1.6 -- most bands low, in the camera's view
			local ha, hb = mid - span * 0.5, mid + span * 0.5
			if not rising then
				ha, hb = hb, ha
			end
			if i == 1 then -- the first pass reaches the tall far end (the lattice's 48 shows from the first beat)
				fa, fb = length - 12, length - 16
				ha, hb = 2, topAt(length - 16)
			end
			local t0 = a0 + (a1 - a0) * (k - 1) / n
			passes[i] = {
				a = origin + dir * fa + right * xa + UP * ha,
				b = origin + dir * fb + right * xb + UP * hb,
				t0 = t0,
				t1 = t0 + math.max(0.05, math.min(0.14, (a1 - a0) / n * 1.2)),
				L = newLine(st, { block = true, edgeK = 1.45, core = i % 3 == 0 }), -- G04: Beam lines (were own Neon blocks): visible down the whole lane
				core = i % 3 == 0, -- every third line is a white-hot core line (the white value at the held lattice)
				phase = ph,
			}
		end
	end
	local heads = {}
	for i = 1, (if reduced then 1 else 3) do
		local orb = headOrb(st, 2)
		heads[i] = { orb = orb, ball = if orb then nil else own(st, "Ball", STEEL, Enum.Material.Neon, Vector3.one),
			blur = newLine(st, { haze = false, edge = false }) }
	end
	-- Floor scars under the first passes (Full): slate cuts on the floor, the dark value under the lattice.
	local scars = {}
	for i = 1, (if reduced then 0 else 12) do
		scars[i] = own(st, "Block", FLOOR_DARK, Enum.Material.SmoothPlastic, Vector3.one)
	end
	local light = castLight(st, Color3.fromRGB(190, 210, 255), 50)
	local loops = {}
	local function loop(effect, pos, size, untilT, tint)
		local h = sburst(st, effect, { at = function()
			return cameraFacing(pos)
		end, size = size, loopFor = math.max(0.3, untilT - (st.t or w0)), color = tint or TINT })
		if h then
			table.insert(loops, h)
		end
		return h
	end
	handRapier(st, w0 + 1.1)
	st.perform = function(t, motion)
		-- the salute: the body rears, bill straight up, fins out
		local salute = smooth(window(t, w0, w0 + 0.45)) * (1 - smooth(window(t, w0 + 0.8, w0 + 1.1)))
		pose(motion, "spine", rot(55, 0, 0), salute)
		pose(motion, "head", rot(30, 0, 0), salute)
		spread(motion, 25, 60, salute)
		pose(motion, "tail", rot(-25, 0, 0), salute)
		local dive = smooth(window(t, w0 + 0.8, w0 + 1.1))
		body(motion, CFrame.new(0, 0, -3), dive * (1 - smooth(window(t, w0 + 1.1, w0 + 1.2))))
		motion.hidden = motion.hidden or (t > w0 + 1.15 and t < back)
		if t >= back then
			-- back turned (facing the camera), then the slow sheathe: the bill lowers from high to level, the click
			-- snaps the head, then it turns back to the lane
			local turned = 1 - smooth(window(t, click + 0.5, click + 1.0))
			body(motion, CFrame.Angles(0, math.pi, 0), turned)
			local sheathe = smooth(window(t, back + 0.1, click - 0.05))
			pose(motion, "head", rot(40 * (1 - sheathe), 0, 0), turned)
			local snap = window(t, click - 0.03, click + 0.03) * (1 - window(t, click + 0.03, click + 0.25))
			pose(motion, "head", rot(-12, 0, 0), snap)
			pose(motion, "tail", rot(0, 12 * snap, 0), 1)
			spread(motion, -30, -15, turned * sheathe)
		end
	end
	-- The salute rapier and the sky.
	addLayer(st, function(t)
		local rise = smooth(window(t, w0 + 0.05, w0 + 0.5))
		local tip = smooth(window(t, w0 + 0.75, r0 - 0.05))
		local gone = window(t, r0 - 0.25, r0 + 0.05)
		local root = casterRoot(st)
		local base = origin + dir * 7 + UP * 3
		if root and t < w0 + 0.75 then
			base = Vector3.new(root.Position.X, origin.Y, root.Position.Z) + dir * 7 + UP * 3
			st.qBase = base
		end
		base = st.qBase or base
		local axis = (UP * math.cos(rad(80 * tip)) + dir * math.sin(rad(80 * tip))).Unit
		local h = Q_SALUTE_H * (0.15 + 0.85 * rise)
		if blade then
			blade:SetSize(Vector3.new(1.3, h, 1.3))
			blade:PivotTo(frameY(base, axis))
			blade:SetColor(SILVER:Lerp(STEEL, 0.3 + 0.7 * tip))
			blade:SetTransparency(if rise <= 0 then 1 else gone)
		end
		if bladeHaze then
			local camera = Workspace.CurrentCamera
			local away = if camera then unitFlat(base - camera.CFrame.Position, dir) else dir
			bladeHaze:SetSize(Vector3.new(4, h * 1.02, 4))
			bladeHaze:PivotTo(frameY(base + away * 1.5, axis))
			bladeHaze:SetTransparency(if rise <= 0 then 1 else 0.45 + 0.55 * gone)
		end
		if guard then
			guard:SetSize(Vector3.new(5.5, 0.8, 5.5) * (0.3 + 0.7 * rise))
			guard:PivotTo(frameY(base, axis))
			guard:SetTransparency(if rise <= 0 then 1 else gone)
		end
		stamp(st, "salute", h * (1 - gone) * (if rise > 0 then 1 else 0))
		if t >= w0 + 0.05 and not st.saluted then
			st.saluted = true
			cue("Salute", st, base)
			burst(st, "Energy", "SparkShower", { at = CFrame.new(base + UP * Q_SALUTE_H * 0.9), size = 10, lifetime = 0.4, color = TINT })
		end
		if t >= w0 + 1.15 and not st.vanished then
			st.vanished = true
			cue("Vanish", st, base)
			spark(st, base + UP * 2, 18, 0.45)
		end
		return t < r0 + 0.1
	end)
	-- The passes and the lattice.
	addLayer(st, function(t)
		local split = smooth(window(t, click, click + 0.3))
		local fall = window(t, click + 0.25, st.tailUntil)
		local tallest, drawn = 0, 0
		local headUse = 1
		for i, p in passes do
			if t >= p.t0 then
				local k = easeOut(window(t, p.t0, p.t1), 1.3)
				local tip = p.a:Lerp(p.b, k)
				local hang = 0.55 + 0.25 * math.sin((t - p.t1) * 9 + i)
				local hot
				if t < p.t1 + 0.05 then
					hot = 1
				elseif t < click then
					hot = 0.35 + 0.25 * (1 - window(t, p.t1, p.t1 + 0.3)) + 0.15 * hang
				else
					hot = 1 - 0.7 * window(t, click + 0.1, click + 0.5)
				end
				-- the early passes stay dim (the held frame is the full lattice, J7), and the lattice brightens as phase 3 fills it
				local full = 0.4 + 0.6 * smooth(window(t, phase3, phase3 + 0.6))
				local alpha = (if t < click then (if p.core then math.max(full, 0.85) else full) * (0.8 + 0.2 * (1 - window(t, p.t1, p.t1 + 0.3))) else 1) * (1 - fall)
				-- rework 2: every line 1-2 studs (with its storm-blue edge) so none dominates; far lines a little thicker
				local thick = (0.85 + 0.0065 * (p.a - origin):Dot(dir)) * (if p.core then 1.12 else 1)
				if t < click then
					hot = math.max(0, hot * (0.55 + 0.45 * full) - 0.25 * (1 - full))
					hot = math.max(hot, 0.5 * full) -- the full lattice reads rapier silver
					if p.core then
						hot = math.max(hot, 0.75 + 0.25 * full) -- core lines are white-hot from their first pass (three values in every lattice frame)
					end
				end
				setLine(p.L, p.a, tip, thick, alpha, split, hot)
				drawn += 1
				tallest = math.max(tallest, math.max(p.a.Y, tip.Y) - origin.Y)
				-- the moving head: a white-hot ball with a short blur behind it
				if k < 1 and heads[headUse] then
					local hd = heads[headUse]
					headUse += 1
					if hd.orb then
						Orb.Place(hd.orb, tip, 2, 1)
					end
					if hd.ball then
						hd.ball.Size = Vector3.one * 2
						hd.ball.CFrame = CFrame.new(tip)
						hd.ball.Transparency = 0
					end
					local back8 = tip - (p.b - p.a).Unit * 8
					setLine(hd.blur, back8, tip, 0.9, 0.9, 0, 1)
				end
				if not p.cued then
					p.cued = true
					if p.phase == 1 or i % 4 == 0 then
						cue("Pass", st, p.a)
					end
					if i <= #scars then
						local mid = Vector3.new((p.a.X + p.b.X) * 0.5, origin.Y, (p.a.Z + p.b.Z) * 0.5)
						local flatSpan = Vector3.new(p.b.X - p.a.X, 0, p.b.Z - p.a.Z)
						p.scar = scars[i]
						p.scar.Size = Vector3.new(0.9, 0.12, flatSpan.Magnitude * 0.9)
						p.scar.CFrame = CFrame.lookAlong(mid + UP * 0.08, if flatSpan.Magnitude > 0.1 then flatSpan.Unit else dir)
					end
				end
				if p.scar then
					p.scar.Transparency = 0.2 + 0.8 * fall
				end
			else
				hideLine(p.L)
				if scars[i] then
					scars[i].Transparency = 1
				end
			end
		end
		for j = headUse, #heads do
			local hd = heads[j]
			if hd.orb then
				Orb.Hide(hd.orb)
			end
			if hd.ball then
				hd.ball.Transparency = 1
			end
			hideLine(hd.blur)
		end
		if t >= phase2 and not st.stormed then
			st.stormed = true
			-- the slate storm bank rolls in under the filling lattice (the dark value layer, rework 1: not in the early
			-- frames): one near the start where the follow camera looks across the lattice, the rest down the lane
			-- a low floor bank (camera-facing sheets hid every line behind the near one at 66/9 up: kept under 12 tall)
			local spots = if reduced then { 0.2, 0.6 } else { 0.1, 0.25, 0.42, 0.62, 0.85 }
			for _, u in spots do
				loop("StormHaze", origin + dir * (length * u) + UP * 1.5, if reduced then 12 else 10, st.tailUntil - 0.3, TINT_STORM)
			end
		end
		stamp(st, "lattice", tallest * (1 - fall) * (if drawn > 0 then 1 else 0))
		stamp(st, "passes", drawn * (1 - fall))
		moveLight(light, origin + dir * length * 0.45 + UP * 20, (if t < r0 then 0 elseif t < click then 0.8 else 2.2 * (1 - window(t, click, click + 0.6))))
		for ph, when in { c, phase2, phase3 } do
			if t >= when and not st["phase" .. ph] then
				st["phase" .. ph] = true
				cue("Flurry" .. ph, st, origin + dir * length * 0.5)
			end
		end
		if t >= back and not st.backed then
			st.backed = true
			cue("Reappear", st, origin)
			spark(st, origin + UP * 3, 14, 0.4)
		end
		if t >= click and not st.clicked then
			st.clicked = true
			cue("Click", st, origin)
			for i = 1, (if reduced then 2 else 4) do
				local f = length * (i - 0.5) / (if reduced then 2 else 4)
				local h = Q_NEAR_H * 0.5 + (Q_FAR_H - Q_NEAR_H) * 0.4 * (f / length)
				sburst(st, "LatticeFlash", { at = cameraFacing(origin + dir * f + UP * h), size = 70, lifetime = 0.9, color = TINT })
			end
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(origin + dir * length * 0.5 + UP * 0.2), size = 60, lifetime = 0.7, color = TINT_STORM })
		end
		return t < st.tailUntil
	end)
	riposteLayer(st)
end

local recent = {} -- castId -> finished state, kept 8 s for the Studio capture helpers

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
	st.duel = duelOf(st)
	local move = Moves[st.slot]
	if move then
		local ok, err = pcall(move, st)
		if not ok then
			noteError(err)
			warn("[L02] " .. tostring(err))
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

-- ── Idle body trails (Tier 5, lead ruling 2 Dec 18:20, batch 4 L01 pattern): between casts the bill leaves a thin
-- silver shear streak (its rapier) with a steel glint off the snout; throttled per model, Reduced fewer and no glint.
local idleNext = setmetatable({}, { __mode = "k" })
local idleCount = setmetatable({}, { __mode = "k" })
local function stepIdle(now, busy)
	local folder = Workspace:FindFirstChild("EchowingCompanions")
	local camera = Workspace.CurrentCamera
	if not folder or not camera or not Flip then
		return
	end
	local reduced = player and player:GetAttribute("ReducedEffects") == true
	for _, model in folder:GetChildren() do
		if not model:IsA("Model") or model:GetAttribute("SpeciesId") ~= KIT_ID or busy[model] or hiddenModels[model] then
			continue
		end
		if (idleNext[model] or 0) > now then
			continue
		end
		idleNext[model] = now + (if reduced then 0.75 else 0.32)
		local pp = model.PrimaryPart
		if not pp or (pp.Position - camera.CFrame.Position).Magnitude > 90 then
			continue
		end
		local tip = findAttachment(model, "CastOrigin")
		if not tip then
			continue
		end
		local n = (idleCount[model] or 0) + 1
		idleCount[model] = n
		local ctx = { castId = "L02#idle#" .. tostring(model:GetAttribute("OwnerUserId")), quality = if reduced then "Reduced" else "Full" }
		local at = tip.WorldPosition + pp.CFrame.LookVector * 0.6
		if Species and Species.ShearWake then
			sburst(ctx, "ShearWake", { at = cameraFacing(at), size = if reduced then 4 else 5.5, lifetime = 0.5, brightness = 0.85, color = TINT })
		else
			burst(ctx, "Energy", "SparkShower", { at = CFrame.new(at), size = 2.5, lifetime = 0.35, color = TINT })
		end
		if not reduced and n % 3 == 0 then
			sburst(ctx, "SteelSpark", { at = cameraFacing(at), size = 3, lifetime = 0.35, brightness = 0.8, color = TINT })
		end
		stats.idleTrails = (stats.idleTrails or 0) + 1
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
		L02.Stats.poseMicros += us
		L02.Stats.poseFrames += 1
		L02.Stats.poseMaxMicros = math.max(L02.Stats.poseMaxMicros, us)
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
	if not L02.frozen then
		local ok, err = pcall(stepSky, now)
		if not ok then
			noteError(err)
		end
		local busy = {}
		for model in petMotions do
			busy[model] = true
		end
		ok, err = pcall(stepIdle, now, busy)
		if not ok then
			noteError(err)
		end
	end
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function L02.Start()
	if started then
		return
	end
	started = true
	L02.connections = {}
	RunService:BindToRenderStep("L02SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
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
		if not remote or L02.stopped then
			return
		end
		L02.connections[#L02.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
			local ok, err = pcall(onEvent, kind, payload)
			if not ok then
				stats.errors += 1
				stats.lastError = tostring(err)
			end
		end)
	end)
	-- Warm the sheets this kit plays (sheets requested while the switch is off are warmed when it turns on, v236).
	if Flip and Flip.Preload then
		local list = { { "Energy", "SparkShower" }, { "Energy", "Starburst" }, { "Energy", "RingPulse" },
			{ "Impact", "ImpactFlash" }, { "Impact", "SpeedCone" }, { "Impact", "ShockRingGround" }, { "Impact", "DustSkirt" },
			{ "Impact", "DustSkirt" } }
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

function L02.Debug()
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
	return { stats = stats, pose = L02.Stats, live = live, sky = ashSky ~= nil,
		species = Species ~= nil, speciesEffects = Species and (function()
			local out = {}
			for k in Species do
				table.insert(out, k)
			end
			return out
		end)() or nil }
end

-- Studio capture helper: wait for the next L02 cast of `slot` (optionally `kind` "avatar"/"pet"), then freeze the
-- Cast Director clock (which also holds these layers) at st[field] + offset. Returns the cast's clocks.
function L02.WaitFreeze(slot, field, offset, kind, timeout)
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
		L02.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

function L02.FreezeAt(castId, field, offset)
	local st = casts[castId]
	if not IS_STUDIO or not st then
		return { error = "no cast" }
	end
	if Director and Director.Thaw then
		Director.Thaw()
	end
	L02.frozen = false
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	local deadline = os.clock() + 10
	while clockOf(castId) < target and os.clock() < deadline do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		L02.frozen = true
	end
	return { castId = castId, frozenAt = clockOf(castId) - st.windupAt }
end

function L02.Thaw()
	L02.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy (bindings, listeners, live casts, the ash sky, hidden bodies) and require a fresh clone.
function L02.Stop()
	L02.stopped = true
	RunService:UnbindFromRenderStep("L02SpeciesLayers")
	for _, c in L02.connections or {} do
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

function L02.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	L02.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("L02StudioBridge")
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

function L02.LayerLog(castId)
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
function L02.Probe(effect, at, size)
	if not IS_STUDIO or not Flip then
		return nil
	end
	local ok, h = pcall(Flip.Burst, LIB, effect or "SteelSpark", { at = CFrame.new(at or Vector3.new(10, 10, 340)), size = size or 40, castId = "l18probe",
		quality = "Full", speciesId = KIT_ID, color = TINT, loopFor = 3 })
	return { ok = ok, handle = ok and h ~= nil, err = (not ok) and tostring(h) or nil, budget = Flip.Budget and Flip.Budget("l18probe") }
end

-- Studio bench: re-pose cost of n L02 atlas bodies with a full cast pose (the re-pose is per L02 body only).
function L02.Bench(n, frames)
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

L02.Moves = Moves

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("L02StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "L02StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = L02[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

L02.Start()

return L02
