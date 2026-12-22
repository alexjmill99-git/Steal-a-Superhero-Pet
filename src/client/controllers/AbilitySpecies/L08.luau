--!nonstrict
-- L08 Dawnpyre species layers for the pet ability overhaul (Phase 4 batch 4 test pet, claude-ability-l08-1202).
--
-- Kit: Shared.Pets.AbilityKits.L08 (roster-3 "L08 Dawnpyre": phoenix fire and rebirth, Tier 4, Heavy). This module draws
-- what is specific to the species on top of the Cast Director's shared spectacle stack: feathers of flame (the spur
-- kicks, the X finisher), the firebird wings and comet tail of the dive with its gust and flame trench, the ash piles and
-- the flame-feather geyser of the ash step, the 30-long fire wing and its burning fan, and the Rise set piece (ash-grey
-- world, ember egg, the 60-wide scarlet-and-gold firebird, the wingbeat's wall of flame, the fold), plus the Rebirth hook
-- (ash pile and rising burst, driven by the owner attribute PetRebirth<id> from the server op "rebirth"). Hero meshes come
-- from VfxMeshPool (FeatherBlade and friends), plain parts from a small own pool, the Niagara layers play through
-- AbilityFlipbookPlayer (shared Energy/Impact bakes plus the species bakes in Shared.Vfx.L08DawnpyreNiagara, registered as
-- AbilityLibrary.Dawnpyre), and the pet performance re-poses the AtlasPetRig junglefowl.
-- The avatar's body belongs to the universal cast clip (AvatarCastAnimator); L08 draws only hand-side flame there.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "L08" (and PetRebirthL08 attributes on players). It listens to
-- EchowingNet.CastFX itself; the Cast Director loads it from controllers/AbilitySpecies. Plumbing copied from L08
-- (batch 3, S50 lineage) with S30's probe-plan law 11 (G16).
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at, tailUntil) on
-- CastDirector.Clock(castId), so hit-stop pauses these layers with the rest of the cast; casts end on the cast clock.
-- The rebirth runs on the server clock (it is not a cast).
-- Ownership in motion: the dive wings, the hand / CastOrigin flame and the fire wing follow the caster every frame;
-- released fronts, trench, geyser, wall and bird stay at their server positions.
--
-- Performance: keyed by anatomical channel through CHANNEL (channel -> atlas group), so a rebuilt rig is a map edit.
-- Studio entry: L08.Debug(), L08.WaitFreeze(...), L08.FreezeAt(...), L08.Thaw(), L08.LayerLog(), L08.Bench(n, frames),
-- L08.Stats (poseMicros / poseFrames / poseMaxMicros), L08.TestRebirth(point, delay) (client-only visual check).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local L08 = {}

local KIT_ID = "L08"
local LIB = "Dawnpyre" -- species Niagara library (L08DawnpyreNiagara, registered at module start)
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
-- Soft-hero retrofit G02 (claude-retrofit-g02-1209, 9 Dec): the firebird body balls are SphereShell kit meshes with flame
-- points on the torso and chest, its ash haze ball and the ash piles are smoke on the shared soft field, and the egg
-- shell and ember cores are SphereShell meshes. Each keeps the old part as the fallback.
local Soft = optional(controllers, "AbilitySoftVolume")
local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local Vfx = SharedFolder:FindFirstChild("Vfx")
local Species = nil -- the species bakes (L08DawnpyreNiagara), registered as AbilityLibrary.Dawnpyre
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("L08DawnpyreNiagara")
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
local SPECIES_EFFECTS = { "FlameLick", "AshSmoke", "FireBurst", "EggCrack" } -- L08 Niagara systems (take t01)

local casts = {} -- castId -> state
local stats = { accepted = 0, ignored = 0, frames = 0, errors = 0, lastError = nil, meshDenied = 0, ownDenied = 0, recent = {},
	law11Faded = 0, rebirths = 0 }
L08.Stats = { poseMicros = 0, poseFrames = 0, poseMaxMicros = 0 }
local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end
local started = false
-- ── Audio envelope hooks (no sounds yet; L08/deliver/audio-cues.md lists the cues) ──────────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function L08.SetAudioHook(fn)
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

-- A species bake from the species library (L08DawnpyreNiagara). No shared stand-in: a layer without its sheet is left out.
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
		beamHolder.Name = "L08BeamAnchors"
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
	fxFolder = Workspace:FindFirstChild("L08Fx")
	if not fxFolder then
		fxFolder = Instance.new("Folder")
		fxFolder.Name = "L08Fx"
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
	p:SetAttribute("L08Shape", shape)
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
	local list = ownFree[p:GetAttribute("L08Shape") or "Block"]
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
L08.CHANNEL = CHANNEL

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

-- Wing buzz: both wings flutter about the body's long axis at `hz` (the tymbal note made visible), `amp` degrees.
-- Wings spread forward-outward (yaw) and raised (roll), w = 0..1.
local function spread(motion, yaw, raise, w)
	pose(motion, "wingR", rot(0, yaw, raise), w)
	pose(motion, "wingL", rot(0, -yaw, -raise), w)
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
	if st.soft and Soft then
		pcall(Soft.End, st.soft)
		st.soft = nil
	end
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
-- Heat ("hotter each time it is hurt"): the caster's Heat counter (hook.taken -> AbilityHook<key> attribute) shifts the
-- flame cores from gold toward white-hot and grows the flames up to 15%. Read once at acceptance.
local function heatOf(st)
	local owner = Players:GetPlayerByUserId(st.userId)
	if not owner then
		return 0
	end
	local key = if st.kind == "pet" then (st.species or KIT_ID) else "avatar"
	local raw = owner:GetAttribute("AbilityHook" .. tostring(key))
	if type(raw) ~= "string" then
		return 0
	end
	local ok, data = pcall(function()
		return game:GetService("HttpService"):JSONDecode(raw)
	end)
	if not ok or type(data) ~= "table" then
		return 0
	end
	local counters = data.counters or data
	local heat = counters and counters.Heat
	if type(heat) == "table" then
		heat = heat.value or heat.v
	end
	return if type(heat) == "number" then clamp01(heat / 10) else 0
end

-- The hot colour of a flame at heat h: gold -> white-hot.
local function hotColor(st)
	return GOLD:Lerp(CORE, 0.25 + 0.75 * (st.heat or 0))
end

local function heatScale(st)
	return 1 + 0.15 * (st.heat or 0)
end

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

-- FeatherBlade (MeshKit): a flat feather vane facing -Z, rising from its root pivot along +Y and bending to +X.
local FEATHER = Vector3.new(0.34164, 1, 0.10201)

local function feather(st, color, material, transparency)
	return mesh(st, "FeatherBlade", { material = material or Enum.Material.Neon, color = color, outline = false,
		transparency = transparency or 0, size = FEATHER * 4, cframe = PARK })
end

-- Places a feather with its root at `root` (+Y = the feather's direction), `len` long and `w` times as wide.
local function setFeather(h, root, len, w, transparency)
	if not h then
		return
	end
	if len < 0.05 or transparency >= 0.999 then
		h:SetTransparency(1)
		h:PivotTo(PARK)
		return
	end
	h:SetSize(Vector3.new(FEATHER.X * len * (w or 1), FEATHER.Y * len, FEATHER.Z * len))
	h:PivotTo(root)
	h:SetTransparency(transparency)
end

local function lick(st, pos, size, life, tint)
	return sburst(st, "FlameLick", { at = cameraFacing(pos), size = size, lifetime = life or 0.8, color = tint or TINT })
end

local function ash(st, pos, size, life)
	return sburst(st, "AshSmoke", { at = cameraFacing(pos), size = size, lifetime = life or 1.2, passes = { "dark", "emissive" }, color = TINT })
end

local function fireBurst(st, pos, size, life, tint)
	return sburst(st, "FireBurst", { at = cameraFacing(pos), size = size, lifetime = life or 0.7, color = tint or TINT })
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

-- A flat ash ring on the floor (palette dark, alpha-blended): no bright floor disc.
local function ashRing(st, center, r0, r1, t0, t1)
	local h = mesh(st, "RingTorus", { material = Enum.Material.Glass, color = ASH, outline = false, transparency = 0.35,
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
		stamp(st, "ashRing", r * (1 - k))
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

-- ── The firebird: pooled feathers in a bird frame (E: wings 30 across; Q: the colossus 60 across) ──────────────
-- Rework r1 (lead return 1): a readable bird, not a fan of flame bars. Bird frame: -Z forward (the head), +Y up, +X
-- right; hs = half span. Each wing is an arm raised `raise` degrees from the shoulder whose leading edge is a band of
-- gold coverts, with N flight feathers in the wing hue: the primaries continue the arm; the inner feathers trail back
-- along the body (chord 1, a profile or three-quarter view shows the wing's face) or hang down in the frontal plane
-- (chord 0, the old fan). fold 0 = spread, 1 = folded to the body. A palette-dark glass haze copy sits behind each
-- flight feather on the far side from the camera (law 5: a deep haze behind energy, never a black stroke).
-- With opts.body: a torso of three balls with a white-hot breast, a neck, a head in profile with a hooked gold beak, a
-- dark eye on the camera side and a gold crest swept back.
local TRAIL = Vector3.new(0, -0.4, 1).Unit -- bird frame: inner flight feathers trail back and a little down

-- ── Soft-hero retrofit pieces ─────────────────────────────────────────────────────────────────────
-- The cast's soft field on this pet's bakes (AshSmoke, FlameLick), or nil when the helper is missing.
local function softField(st)
	if st.soft == nil then
		st.soft = false
		if Soft and Soft.Ready and Soft.Ready() then
			local ok, field = pcall(Soft.New, { castId = st.castId, quality = st.quality, speciesId = KIT_ID, floorY = st.floorY,
				library = LIB, smoke = "AshSmoke", hot = "FlameLick", hotTint = FLAME,
				warning = function(pos)
					return warningOpacity(pos)
				end, onError = noteError })
			st.soft = ok and field or false
		end
	end
	return st.soft or nil
end

-- A stand-in for an own Ball that the move sets through .Size, .CFrame, .Transparency and .Color. `kind` "lens" drives a
-- SphereShell kit mesh (an optional flame token burns on it); "smoke" places smoke lobes across the ball's footprint
-- (n lobes along its widest axis). Returns nil when the pool or the helper is missing, so the caller keeps its part.
local function softBall(st, kind, o)
	local state = { size = Vector3.one, cf = PARK }
	local target
	if kind == "lens" then
		local h = mesh(st, "SphereShell", { material = o.material or Enum.Material.Neon, color = o.color, outline = false, transparency = 1,
			size = Vector3.one, cframe = PARK })
		if not h then
			return nil
		end
		target = { h = h }
	else
		local field = softField(st)
		if not field then
			return nil
		end
		local body = if o.travel then Soft.Body(Vector3.zAxis) else nil
		local lobes = {}
		for i = 1, o.n or 1 do
			lobes[i] = Soft.Lobe(field, o.color, false, body, o.style, o.group)
		end
		target = { lobes = lobes }
	end
	local flame = if o.flame and softField(st) then Soft.Flame(st.soft, o.flame, o.group) else nil
	local function apply(tr)
		local pos = state.cf.Position
		local alpha = if tr >= 0.99 then 0 else math.clamp((1 - tr) * (o.alphaK or 1), 0, 1)
		if target.h then
			target.h:SetSize(state.size)
			target.h:PivotTo(if tr >= 0.99 then PARK else state.cf)
			target.h:SetTransparency(tr)
		else
			local n = #target.lobes
			local wide = math.max(state.size.X, state.size.Z)
			local r = math.max(0.6, math.min(state.size.Y * 0.9, wide / (n + 0.6)))
			for i, tok in target.lobes do
				local off = if n > 1 then (i - (n + 1) / 2) / n * wide * 0.8 else 0
				local az = (i - 1) * 2.4
				Soft.Place(tok, pos + Vector3.new(math.cos(az) * off, -state.size.Y * 0.1, math.sin(az) * off), r, alpha)
			end
		end
		if flame then
			Soft.Place(flame, pos, math.max(0.8, state.size.Y * (o.flameK or 0.5)), alpha)
		end
	end
	return setmetatable({}, {
		__index = function(_, k)
			if k == "Size" then
				return state.size
			elseif k == "CFrame" then
				return state.cf
			elseif k == "Transparency" then
				return state.tr or 1
			end
			return nil
		end,
		__newindex = function(_, k, v)
			if k == "Size" then
				state.size = v
			elseif k == "CFrame" then
				state.cf = v
			elseif k == "Transparency" then
				state.tr = v
				apply(v)
			elseif k == "Color" and target.h and target.h.Part then
				target.h.Part.Color = v
			end
		end,
	})
end

local BIRD_HAZE = { name = "birdHaze", life = 0.6, rise = 0.05 }
local ASH_PILE = { name = "ashPile", life = 1.1, rise = 0.04, spin = 8 }

local function newBird(st, opts)
	local reduced = st.quality == "Reduced"
	local n = if reduced then (opts.nReduced or math.max(4, math.floor(opts.n / 2))) else opts.n
	local bird = { hs = opts.hs, n = n, cov = if reduced then (opts.covReduced or 2) else (opts.cov or 4),
		tailN = if reduced then math.max(3, opts.tailN - 2) else opts.tailN, hue = opts.hue or FLAME, body = opts.body,
		wings = { {}, {} }, coverts = { {}, {} }, tail = {}, crest = {} }
	for side = 1, 2 do
		for k = 1, n do
			bird.wings[side][k] = { hot = feather(st, bird.hue), haze = if not reduced then feather(st, ASH, Enum.Material.Glass, 0.38) else nil }
		end
		for j = 1, bird.cov do
			bird.coverts[side][j] = feather(st, GOLD)
		end
	end
	for j = 1, bird.tailN do
		local mid = j == math.floor((bird.tailN + 1) / 2)
		bird.tail[j] = { hot = feather(st, if mid then CORE elseif j % 2 == 0 then GOLD else bird.hue), haze = if not reduced then feather(st, ASH, Enum.Material.Glass, 0.4) else nil }
	end
	if opts.body then
		local field = softField(st)
		local flameStyle = field and Soft.FlameStyle(field, "birdFlame", { cell = math.max(4, opts.hs * 0.22), colour = FLAME, life = 0.45,
			rise = 0.2, jitter = 0.5, first = 2, front = opts.hs * 0.1 })
		local function lens(color, flame, group)
			return softBall(st, "lens", { color = color, flame = flame, group = group, flameK = 0.55 }) or own(st, "Ball", color, Enum.Material.Neon, Vector3.one)
		end
		bird.rump = lens(bird.hue)
		bird.torso = lens(bird.hue, flameStyle, "torso")
		bird.chest = lens(bird.hue, flameStyle, "chest")
		bird.breast = lens(CORE)
		bird.neck = lens(bird.hue)
		bird.head = lens(bird.hue)
		bird.eye = own(st, "Ball", ASH, Enum.Material.SmoothPlastic, Vector3.one) -- under 1.5 studs: stays
		bird.hazeBody = softBall(st, "smoke", { color = ASH, n = 2, travel = true, style = BIRD_HAZE, alphaK = 1.6 })
			or own(st, "Ball", ASH, Enum.Material.SmoothPlastic, Vector3.one)
		bird.beakA = mesh(st, "SpikeSingle", { material = Enum.Material.Neon, color = GOLD, outline = false, size = Vector3.one, cframe = PARK })
		bird.beakB = mesh(st, "SpikeSingle", { material = Enum.Material.Neon, color = GOLD, outline = false, size = Vector3.one, cframe = PARK })
		-- Reduced: one crest feather (the Director's own pool meshes share the cast's 50-mesh Reduced budget)
		for c = (if reduced then 2 else 1), (if reduced then 2 else 3) do
			table.insert(bird.crest, feather(st, if c == 2 then CORE else GOLD))
		end
	end
	return bird
end

-- The vane face for a feather along `dir` (world): frontal chord faces the bird's front (mirrored per side so the
-- bends mirror); profile chord faces the bird's right flank with the bend trailing back.
local function vaneLook(F, dir, s, chord)
	if chord < 0.5 then
		return if s > 0 then F.LookVector else -F.LookVector
	end
	local trail = F:VectorToWorldSpace(TRAIL)
	local tp = trail - dir * trail:Dot(dir)
	if tp.Magnitude < 1e-3 then
		return F.RightVector
	end
	local lk = dir:Cross(tp.Unit)
	if lk:Dot(F.RightVector) < 0 then
		lk = -lk
	end
	return lk
end

-- Poses the bird. pose = { frame (CFrame, bird frame), raise (deg), fold (0-1), scale (0-1), alpha (0-1, 1 = shown),
-- scream (0-1, head up and beak open), tailLen (studs), tailUp (deg, tail lift), sweepBack (deg, wings swept back),
-- chord (0 frontal fan .. 1 profile wing), bodyAlpha (0-1, the body's share of alpha), headYaw (deg, the head turned on
-- the neck: a body facing the camera with the head in profile), edgeHot (white-hot covert leading edges) }. Returns the
-- scaled half span.
local function poseBird(st, bird, p)
	local hs = bird.hs * (p.scale or 1)
	local F = p.frame
	local fold = p.fold or 0
	local alpha = p.alpha or 1
	local tr = 1 - alpha
	local chord = p.chord or 0
	local hot = hotColor(st)
	local function world(v)
		return F:PointToWorldSpace(v)
	end
	local function vec(v)
		return F:VectorToWorldSpace(v)
	end
	local camera = Workspace.CurrentCamera
	local camPos = if camera then camera.CFrame.Position else F.Position - F.LookVector * 60
	local function away(pos) -- unit vector from the camera through pos: hazes sit behind, gold edges in front
		local d = pos - camPos
		return if d.Magnitude > 1e-3 then d.Unit else F.LookVector
	end
	local sweep = rad(p.sweepBack or 0)
	for side = 1, 2 do
		local s = if side == 1 then 1 else -1
		local raise = rad((p.raise or 25) * (1 - fold) - 50 * fold)
		local shoulder = Vector3.new(s * 0.1 * hs, 0.14 * hs, -0.02 * hs)
		local arm = Vector3.new(s * math.cos(raise) * math.cos(sweep), math.sin(raise), math.sin(sweep) + 0.15 * chord + 0.9 * fold).Unit
		local reach = 0.5 * hs * (1 - 0.8 * fold)
		for k, slot in bird.wings[side] do
			local u = k / bird.n
			local rootL = shoulder + arm * (reach * u)
			local a = raise - rad((1 - u) * 105 + 8 + 60 * fold)
			local frontL = Vector3.new(s * math.cos(a) * math.cos(sweep), math.sin(a), math.sin(sweep) * 0.8 + 0.6 * fold).Unit
			local w = u ^ 2.2
			local sideL = (arm * w + TRAIL * (1 - w)).Unit
			local dirL = frontL * (1 - chord) + sideL * chord
			dirL = if dirL.Magnitude > 1e-3 then dirL.Unit else arm
			local len = hs * (0.4 + 0.22 * u) * (1 - 0.55 * fold) * (0.94 + 0.12 * hash(k * 7.3 + side))
			local root = world(rootL)
			local dir = vec(dirL)
			local lk = vaneLook(F, dir, s, chord)
			setFeather(slot.hot, alongFrame(root, dir, lk), len, if slot.haze then 1.3 else 2.0, tr)
			if slot.haze then
				setFeather(slot.haze, alongFrame(root + away(root) * 0.05 * hs, dir, lk), len * 1.1, 1.5, 1 - alpha * 0.62)
			end
		end
		-- Gold leading edge: short broad coverts along the arm, in front of the flight feathers.
		for j, h in bird.coverts[side] do
			local u = (j - 0.35) / bird.cov
			local rootL = shoulder + arm * (reach * u * 1.02)
			local trailL = TRAIL * chord + Vector3.new(0, -1, 0) * (1 - chord)
			local dirL = (arm * 0.72 + trailL * 0.28).Unit
			local root = world(rootL)
			local dir = vec(dirL)
			setFeather(h, alongFrame(root - away(root) * 0.03 * hs, dir, vaneLook(F, dir, s, chord)), hs * (0.2 + 0.1 * u) * (1 - 0.5 * fold), 1.6, tr)
			if h then
				h:SetColor(if p.edgeHot then CORE else GOLD:Lerp(hot, 0.5))
			end
		end
	end
	local tailLen = (p.tailLen or bird.hs * 0.8) * (p.scale or 1) * (1 - 0.6 * fold)
	for j, slot in bird.tail do
		local u = if bird.tailN > 1 then (j - 1) / (bird.tailN - 1) else 0.5
		local spread = rad((u - 0.5) * 50)
		local lift = rad(p.tailUp or 0)
		-- the tail fans across the frame (frontal) or back along the body (profile), so it never reads edge-on
		local fanAxis = Vector3.xAxis * (1 - chord) + Vector3.zAxis * chord
		local dirL = fanAxis * (math.sin(spread) * 0.8) + Vector3.new(0, -math.cos(lift) * 0.9, 0.45 + math.sin(lift))
		local root = world(Vector3.new(0, -0.08 * hs, 0.16 * hs))
		local len = tailLen * (0.82 + 0.18 * (1 - math.abs(u - 0.5) * 2))
		local tailLook = if chord >= 0.5 then F.RightVector else F.LookVector
		local frame = alongFrame(root, vec(dirL), tailLook)
		setFeather(slot.hot, frame, len, if slot.haze then 1.1 else 1.5, tr)
		if slot.haze then
			setFeather(slot.haze, alongFrame(root + away(root) * 0.04 * hs, vec(dirL), tailLook), len * 1.08, 1.4, 1 - alpha * 0.6)
		end
	end
	if bird.torso then
		local scream = p.scream or 0
		local b = hs * (1 - 0.4 * fold)
		local bodyTr = 1 - alpha * (p.bodyAlpha or 1)
		local function ball(part, cf, d, transparency)
			if part then
				part.Size = Vector3.one * math.max(0.05, d)
				part.CFrame = cf
				part.Transparency = transparency or bodyTr
			end
		end
		local torsoCF = F * CFrame.new(0, 0, 0.03 * hs)
		ball(bird.rump, F * CFrame.new(0, -0.05 * hs, 0.17 * hs), 0.2 * b)
		ball(bird.torso, torsoCF, 0.27 * b)
		ball(bird.chest, F * CFrame.new(0, 0.05 * hs, -0.1 * hs), 0.25 * b)
		ball(bird.breast, F * CFrame.new(0, 0.03 * hs, -0.18 * hs), (p.breast or 0.19) * b) -- the white-hot core at the breast
		ball(bird.hazeBody, torsoCF + away(torsoCF.Position) * 0.08 * hs, 0.32 * b, 1 - alpha * 0.55)
		ball(bird.neck, F * CFrame.new(0, 0.18 * hs, -0.18 * hs), 0.13 * b)
		local headCF = F * CFrame.new(0, 0.29 * hs, -0.22 * hs) * CFrame.Angles(0, rad(p.headYaw or 0), 0) * rot(8 + 34 * scream, 0, 0)
		ball(bird.head, headCF, 0.16 * b)
		if bird.head then
			bird.head.Color = bird.hue:Lerp(hot, 0.25)
		end
		if bird.eye then
			local eSide = if (camPos - headCF.Position):Dot(headCF.RightVector) >= 0 then 1 else -1
			ball(bird.eye, headCF * CFrame.new(eSide * 0.068 * b, 0.022 * b, -0.035 * b), 0.045 * b)
		end
		local beakLen = 0.15 * hs
		for i, bk in { bird.beakA, bird.beakB } do
			if bk then
				-- upper beak hooks down, the lower opens with the scream
				local open = if i == 1 then -6 + 14 * scream else 10 + 24 * scream
				bk:SetSize(Vector3.new(0.05 * hs, beakLen * (if i == 1 then 1 else 0.8), 0.05 * hs))
				bk:PivotTo(headCF * CFrame.new(0, (if i == 1 then 0.01 else -0.015) * hs, -0.065 * hs) * rot(-90 + (if i == 1 then open else -open), 0, 0))
				bk:SetTransparency(tr)
			end
		end
		for ci, h in bird.crest do
			local c = if #bird.crest == 1 then 2 else ci
			local dir = (headCF * CFrame.Angles(rad(28 + 22 * (c - 1) + 12 * scream), 0, 0)).UpVector
			setFeather(h, alongFrame((headCF * CFrame.new(0, 0.05 * hs, 0.03 * hs)).Position, dir, headCF.RightVector), 0.24 * hs * (1 - 0.15 * math.abs(c - 2)), 1, tr)
		end
	end
	return hs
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

-- M1 · Ember spurs. Beats 1 and 2: a spur kick draws one feather of flame 12 (13) tall that sweeps across the fan on a
-- low flame crescent (the damage front), embers peeling off its trailing barbs. Finisher: a hop and a double spur; two
-- feathers 16 tall cross into an X and fly down the short lane.
local function beatFeather(st, side, height)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local radius = fp.radius or 26
	local half = rad((fp.angle or 120) / 2)
	local r0 = st.releaseAt
	local s0 = r0 - 0.1 -- the feather and its front start 0.1 s before release so the front covers the fan at release (law 10)
	local sweepEnd = r0 + 0.08
	height *= heatScale(st)
	local hot = feather(st, FLAME)
	local core = feather(st, CORE)
	local haze = feather(st, ASH, Enum.Material.Glass, 0.4)
	-- r1 (lead return 1, item 5): the floor front is a scorch in palette darks, not a bright Neon crescent
	local front = mesh(st, "CrescentThin", { material = Enum.Material.SmoothPlastic, color = BURN_DARK, outline = false, size = Vector3.one, cframe = PARK })
	local emitted = false
	local lastLick = 0
	st.perform = function(t, motion)
		local load, strike, recover = swingWeights(t, st.windupAt, r0, 0.12, 0.25)
		local leg = if side > 0 then "legR" else "legL"
		pose(motion, leg, rot(-35, 0, 0), load)
		pose(motion, leg, rot(75, side * 18, 0), strike)
		pose(motion, "spine", rot(-12, side * 14, 0), strike)
		spread(motion, 15, 35, strike)
		pose(motion, "tail", rot(15, -side * 10, 0), strike)
		pose(motion, "head", rot(8, -side * 10, 0), load + strike)
	end
	addLayer(st, function(t)
		if t < s0 then
			-- Source: sparks gather at the spur.
			local src = sourcePoint(st)
			if src and not st.charged and t > r0 - 0.08 then
				st.charged = true
				burst(st, "Energy", "SparkShower", { at = CFrame.new(src - UP * 1.5), size = 6, lifetime = 0.3, color = TINT })
			end
			stamp(st, "spurCharge", window(t, st.windupAt, s0))
			return true
		end
		local k = smooth(window(t, s0, sweepEnd))
		local fade = window(t, sweepEnd + 0.05, st.tailUntil)
		local ang = side * half * (1 - 2 * k) -- right -> left for side +1
		local reach = 5 + (radius * 0.72 - 5) * easeOut(window(t, s0, r0 + 0.1), 2)
		local radial = (dir * math.cos(ang) - right * math.sin(ang)).Unit
		local root = origin + radial * reach
		local tilt = (UP + radial * 0.25 + right * side * 0.35 * (1 - k)).Unit
		local len = height * (0.35 + 0.65 * easeOut(window(t, s0, s0 + 0.07), 2)) * (1 - 0.35 * fade)
		local look = if side > 0 then dir else -dir
		setFeather(hot, alongFrame(root, tilt, look), len, 1.65, fade ^ 1.5)
		-- r1: the white-hot core (Neon, CORE -> white with Heat) is the brightest thing in the frame, not the floor
		setFeather(core, alongFrame(root + dir * -0.25, tilt, look), len * 0.95, 2.0, math.min(1, fade * 1.6))
		if core then
			core:SetColor(CORE:Lerp(Color3.new(1, 1, 1), 0.5 + 0.5 * (st.heat or 0)))
		end
		setFeather(haze, alongFrame(root + dir * 0.5, tilt, look), len * 1.1, 1.6, 0.4 + 0.6 * fade)
		stamp(st, "feather", len * (1 - fade))
		-- The damage front: a low flame crescent across the fan, out to the fan edge in 0.2 s.
		if front then
			local fk = window(t, s0, r0 + 0.02)
			local r = math.max(2, radius * easeOut(fk, 2))
			local chord = 2 * r * math.sin(half)
			front:SetSize(Vector3.new(1, 0.03, 0.43) * math.max(chord, r * 1.1))
			front:PivotTo(CFrame.lookAlong(origin + UP * 0.6 - dir * r * 0.35, dir))
			front:SetTransparency(0.2 + 0.8 * window(t, r0 + 0.12, r0 + 0.28))
			stamp(st, "front", r * (1 - fk))
		end
		if not emitted and t >= r0 then
			emitted = true
			cue("SpurKick", st, root)
			lick(st, root + UP * height * 0.5, height * 1.2, 0.5)
			burst(st, "Impact", "ImpactFlash", { at = cameraFacing(root + UP * 1.5), size = 7, lifetime = 0.22, color = TINT })
		end
		if t - lastLick > (if st.quality == "Full" then 0.07 else 0.14) and t < sweepEnd + 0.08 then
			lastLick = t
			lick(st, root + UP * height * 0.7, height * 0.6, 0.45)
		end
		return t < st.tailUntil
	end)
end

local function finisherFeathers(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local length = fp.length or 50
	local width = fp.width or 16
	local p1 = st.parts[1]
	local at = (type(p1) == "table" and p1.at) or st.contactAt
	local dur = math.max(0.1, sweepOf(st))
	local height = 19 * heatScale(st)
	local pair = {}
	for i = 1, 2 do
		pair[i] = { hot = feather(st, FLAME), core = feather(st, CORE), haze = feather(st, ASH, Enum.Material.Glass, 0.4) }
	end
	local ground = mesh(st, "CrescentThick", { material = Enum.Material.Neon, color = FLAME, outline = false, size = Vector3.one, cframe = PARK })
	local landed = false
	st.perform = function(t, motion)
		local load, strike, recover = swingWeights(t, st.windupAt, st.releaseAt, 0.15, 0.3)
		pose(motion, "spine", rot(-18, 0, 0), load)
		lift(motion, 2.6, strike)
		pose(motion, "legL", rot(80, 0, 0), strike)
		pose(motion, "legR", rot(80, 0, 0), strike)
		spread(motion, 10, 60, strike)
		pose(motion, "tail", rot(30, 0, 0), strike)
		pose(motion, "head", rot(-10, 0, 0), strike)
	end
	addLayer(st, function(t)
		if t < st.releaseAt then
			stamp(st, "hopCharge", window(t, st.windupAt, st.releaseAt))
			return true
		end
		local cross = smooth(window(t, st.releaseAt, at))
		local k = window(t, at, at + dur)
		local fade = window(t, at + dur, st.tailUntil)
		local along = 3 + (length - 3) * k
		local centre = origin + dir * along
		for i, f in pair do
			local s = if i == 1 then 1 else -1
			local lean = rad(s * 34 * cross)
			local up = (UP * math.cos(lean) + right * math.sin(lean) + dir * 0.18).Unit
			local root = centre - right * s * (width * 0.42) * cross
			local look = if s > 0 then dir else -dir
			local len = height * (0.5 + 0.5 * cross) * (1 - 0.4 * fade)
			setFeather(f.hot, alongFrame(root, up, look), len, 1.35, fade ^ 1.4)
			setFeather(f.core, alongFrame(root - dir * 0.2, up, look), len * 0.6, 0.85, math.min(1, fade * 1.5))
			if f.core then
				f.core:SetColor(hotColor(st))
			end
			setFeather(f.haze, alongFrame(root + dir * 0.5, up, look), len * 1.1, 1.6, 0.4 + 0.6 * fade)
		end
		stamp(st, "featherX", height * cross * (1 - fade))
		if ground then
			ground:SetSize(Vector3.new(1, 0.04, 0.45) * width * 1.05)
			ground:PivotTo(CFrame.lookAlong(centre + UP * 0.6 + dir * 2, dir) * rot(25, 0, 0))
			ground:SetTransparency(if t < at then 1 else 0.1 + 0.9 * fade)
			stamp(st, "frontX", (1 - fade) * width)
		end
		if t >= at and not st.launched then
			st.launched = true
			cue("SpurCross", st, centre)
			fireBurst(st, centre + UP * 5, 14, 0.6)
			burst(st, "Impact", "SpeedCone", { at = CFrame.lookAlong(origin + UP * 5, dir), size = 20, lifetime = 0.4, direction = dir })
		end
		if k >= 1 and not landed then
			landed = true
			ash(st, centre + UP * 3, 18, 1.0)
			lick(st, centre + UP * 6, 16, 0.6)
		end
		return t < st.tailUntil
	end)
end

function Moves.M1(st)
	if st.finisher or st.beat == 3 then
		finisherFeathers(st)
	elseif st.beat == 2 then
		beatFeather(st, -1, 13)
	else
		beatFeather(st, 1, 12)
	end
end

-- E · Firebird dive (DIVE, L-L). Rework r1 (lead return 1, item 2): the caster rises wreathed in a flame bird, wings of
-- fire 30 across spread behind it; when its own dive lands, the burning bird flies on and dives the lane on a banked
-- swoop seen three-quarter from the follow camera (head and beak in profile, never end-on), crashing at the lane end as
-- the server sweep ends. The Burn line is drawn on the floor in ember darks behind the server sweep front (law 10:
-- the dark crescent front rides the front), with flame tongues standing up as it passes. Nothing stands over or around
-- the camera: the old raked gust crescent (an orange arc that swept over the camera) is gone, and tongues within 16
-- studs of the camera are culled.
local E_YAW = 35 -- degrees: the bird banks off its path (g8: 50 put the near wing edge-on to the follow camera)
local E_HEAD = 55 -- degrees the head turns on the neck: the beak reads in profile
local E_CHORD = 0.25 -- g8: mostly frontal wings, so from behind both wings show their face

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
	local detachAt = math.min(st.releaseAt + 0.16, at)
	local bird = newBird(st, { hs = 15 * heatScale(st), n = 7, nReduced = 5, cov = 3, covReduced = 2, tailN = 5, hue = FLAME, body = true })
	local light = castLight(st, EMBER, 20) -- r1: 36 -> 20, brightness 4 -> 1.2
	local front = mesh(st, "CrescentThick", { material = Enum.Material.SmoothPlastic, color = BURN_DARK, outline = false, size = Vector3.one, cframe = PARK })
	local line = {}
	local segs = if reduced then 4 else 8
	for i = 1, segs do
		line[i] = { slab = own(st, "Block", BURN_DARK, Enum.Material.SmoothPlastic, Vector3.one), ember = own(st, "Ball", EMBER, Enum.Material.Neon, Vector3.one) }
	end
	local trench = {}
	local count = if reduced then 6 else 12
	for i = 1, count do
		trench[i] = { h = feather(st, if i % 3 == 0 then GOLD else FLAME), along = (i - 0.5) / count * length, side = (if i % 2 == 0 then 1 else -1) * width * (0.12 + 0.2 * hash(i * 2.7)), lit = false }
	end
	-- The crash flare: where the bird strikes the lane end, a fan of flame feathers flares 24 tall and burns down.
	local flare = {}
	for i = 1, (if reduced then 3 else 5) do
		flare[i] = { hot = feather(st, if i % 2 == 0 then GOLD else FLAME), haze = if not reduced then feather(st, ASH, Enum.Material.Glass, 0.4) else nil }
	end
	local shroud = nil
	local ended = false
	local p0 = nil -- where the bird leaves the landed caster
	local tip = origin + dir * length * 0.95 + UP * 2.5
	st.perform = function(t, motion)
		local climb = smooth(window(t, st.windupAt, st.releaseAt))
		local dive = smooth(window(t, st.releaseAt, detachAt))
		local land = smooth(window(t, detachAt, detachAt + 0.35))
		pose(motion, "spine", rot(28, 0, 0), climb * (1 - dive))
		pose(motion, "spine", rot(-22, 0, 0), dive * (1 - land))
		spread(motion, -20, 75, climb * (1 - land))
		pose(motion, "legL", rot(-50, 0, 0), climb * (1 - land))
		pose(motion, "legR", rot(-50, 0, 0), climb * (1 - land))
		pose(motion, "tail", rot(-10, 0, 0), climb)
		pose(motion, "head", rot(-15, 0, 0), dive * (1 - land))
	end
	-- The bird's position and heading on the cast clock: on the caster until its dive lands, then a banked swoop out to
	-- the side and down into the lane end, arriving as the server sweep ends.
	local function flight(t, casterPos)
		if t < detachAt or not p0 then
			return casterPos + UP * 1.4, dir, 0
		end
		local k = window(t, detachAt, endAt)
		local tau = k ^ 1.8 -- r1: lingers on the banked turn (three-quarter, near), then plunges into the lane end
		local c = (p0 + tip) * 0.5 + UP * 3 + right * 10
		local pos = p0 * (1 - tau) ^ 2 + c * (2 * (1 - tau) * tau) + tip * tau * tau
		local tangent = (c - p0) * (2 * (1 - tau)) + (tip - c) * (2 * tau)
		return pos, if tangent.Magnitude > 1e-3 then tangent.Unit else dir, k
	end
	addLayer(st, function(t)
		local root = casterRoot(st)
		local casterPos = (root and root.Position) or origin + UP * 2
		if t < detachAt then
			p0 = casterPos + UP * 1.4
		end
		local climb = smooth(window(t, st.windupAt, st.releaseAt))
		local unfurl = smooth(window(t, st.windupAt + 0.05, st.releaseAt - 0.05))
		local dive = smooth(window(t, st.releaseAt, endAt))
		local crash = window(t, endAt, endAt + 0.15)
		local fade = window(t, endAt, st.tailUntil)
		local pos, heading, k = flight(t, casterPos)
		st.eBird = pos
		local flatH = unitFlat(heading, dir)
		local facing = CFrame.Angles(0, rad(E_YAW * unfurl), 0):VectorToWorldSpace(flatH)
		local pitch = if t < detachAt then 25 * climb * (1 - dive) - 16 * dive else math.clamp(math.deg(math.asin(math.clamp(heading.Y, -1, 1))), -35, 20)
		local F = CFrame.lookAlong(pos, facing) * rot(pitch, 0, 0) * CFrame.Angles(0, 0, rad(-18 * k))
		local flap = math.sin((t - st.windupAt) * 9) * 8 * (1 - dive)
		-- r1: on the caster the wings rise in a tall V (they spread behind it without walling the follow camera);
		-- free of the caster the bird opens to its full span for the swoop.
		local free = smooth(window(t, detachAt, detachAt + 0.2))
		-- g7: the follow camera rises with the caster, so the gate's held frame is always the apex (release + 0.03):
		-- there the bird is at full span, three-quarter, wings spread behind it as the dive begins.
		poseBird(st, bird, { frame = F, raise = (48 - 14 * free) * unfurl + flap, fold = math.max(1 - unfurl, crash),
			scale = (0.5 + 0.3 * unfurl) * (1 - free) + 1.1 * free,
			alpha = (1 - crash) * math.min(1, unfurl * 3), tailLen = 13, tailUp = 30 * dive + 20, sweepBack = 22 * dive, chord = E_CHORD,
			bodyAlpha = if t < detachAt then 0.6 else 1, headYaw = E_HEAD, edgeHot = true })
		stamp(st, "fireWings", 30 * unfurl * (1 - crash))
		moveLight(light, pos + UP * 3, 1.2 * unfurl * (1 - fade))
		if not shroud and t >= st.windupAt + 0.05 then
			shroud = sburst(st, "FlameLick", { at = function()
				return cameraFacing((st.eBird or pos) + UP * 0.5)
			end, size = 12, loopFor = math.max(0.3, endAt - t), color = TINT })
			ash(st, origin + UP * 1, 14, 1.0)
			cue("FirebirdRise", st, pos)
		end
		if t >= at and not st.launched then
			st.launched = true
			fireBurst(st, pos, 14, 0.6)
			cue("FirebirdDive", st, pos)
		end
		-- The Burn line: ember-dark floor segments behind the server sweep front, ember points glowing in them.
		local sk = window(t, at, endAt)
		local frontAlong = length * sk
		local burnOut = window(t, st.tailUntil - 0.6, st.tailUntil)
		local camera = Workspace.CurrentCamera
		local camPos = camera and camera.CFrame.Position
		for i, seg in line do
			local s0 = (i - 1) / segs * length
			local segLen = math.clamp(frontAlong - s0, 0, length / segs)
			if t >= at and segLen > 0.2 then
				local mid = origin + dir * (s0 + segLen * 0.5)
				if seg.slab then
					seg.slab.Size = Vector3.new(3.2 * (1 - 0.4 * burnOut), 0.2, segLen)
					seg.slab.CFrame = CFrame.lookAlong(mid + UP * 0.12, dir)
					seg.slab.Transparency = 0.12 + 0.88 * burnOut
				end
				if seg.ember then
					seg.ember.Size = Vector3.one * 0.8
					seg.ember.CFrame = CFrame.new(mid + right * (hash(i * 4.7) - 0.5) * 2 + UP * 0.35)
					seg.ember.Transparency = 0.2 + 0.8 * burnOut
				end
			else
				if seg.slab then
					seg.slab.Transparency = 1
				end
				if seg.ember then
					seg.ember.Transparency = 1
				end
			end
		end
		-- The front: a flat ember-dark crescent on the floor at the server sweep front.
		if front then
			if t >= at and t <= endAt + 0.12 then
				front:SetSize(Vector3.new(1, 0.02, 0.45) * width * 1.02)
				front:PivotTo(CFrame.lookAlong(origin + dir * frontAlong + UP * 0.25, dir))
				front:SetTransparency(0.1 + 0.9 * window(t, endAt, endAt + 0.12))
				stamp(st, "burnFront", width * (1 - window(t, endAt, endAt + 0.12)))
			else
				hide(front)
			end
		end
		-- Flame tongues stand up as the front passes and burn down over the tail; none within 16 studs of the camera.
		for i, item in trench do
			local base = origin + dir * item.along + right * item.side
			local near = camPos and flat(base - camPos).Magnitude < 16
			if t >= at and frontAlong >= item.along and not near then
				local age = t - (at + dur * item.along / length)
				local rise = easeOut(clamp01(age / 0.15), 2)
				local len = (6 + 2.5 * hash(i * 3.3)) * rise * heatScale(st)
				local up = (UP + right * (hash(i) - 0.5) * 0.4 + dir * 0.15).Unit
				setFeather(item.h, alongFrame(base, up, if i % 2 == 0 then dir else -dir), len * (1 - 0.5 * burnOut), 1.2, burnOut)
				if not item.lit then
					item.lit = true
					if not reduced or i % 2 == 0 then
						lick(st, base + UP * 3, 9, 0.9)
					end
				end
			elseif item.h then
				item.h:SetTransparency(1)
			end
		end
		if t >= endAt then
			local fk = easeOut(window(t, endAt, endAt + 0.15), 2)
			local ff = window(t, endAt + 0.35, st.tailUntil)
			local camDir = towardCamera(tip)
			local across = Vector3.new(-camDir.Z, 0, camDir.X)
			for i, f in flare do
				local u = if #flare > 1 then (i - 1) / (#flare - 1) - 0.5 else 0
				local up = (UP + across * u * 0.9).Unit
				local base = tip - UP * 2.4 + across * u * 3
				local len = 24 * heatScale(st) * (0.8 + 0.2 * (1 - math.abs(u) * 2)) * fk * (1 - 0.6 * ff)
				setFeather(f.hot, alongFrame(base, up, camDir), len, 1.1, ff ^ 1.2)
				setFeather(f.haze, alongFrame(base - camDir * 0.6, up, camDir), len * 1.08, 1.4, 0.4 + 0.6 * ff)
			end
			stamp(st, "crashFlare", 24 * fk * (1 - ff))
		end
		if t >= endAt and not ended then
			ended = true
			cue("FirebirdCrash", st, tip)
			fireBurst(st, tip + UP * 4, 22, 0.8)
			ash(st, tip + UP * 3, 24, 1.4)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(tip - UP * 2.2), size = 24, lifetime = 0.6, color = TINT_FLOOR })
		end
		return t < st.tailUntil
	end)
	addLayer(st, ashRing(st, origin + dir * length, 4, width * 0.6, endAt, endAt + 0.9))
end

-- F · Ash step (BLINK, D-S at the blink's end). The caster collapses into a smouldering ash pile; at release it is
-- gone and a second pile 20 on erupts in a geyser of flame feathers 14 tall around a white-hot column, with a ring of
-- flame running out to the disc edge and an ash cloud.
function Moves.F(st)
	local fp = st.footprint or {}
	local dest = typeof(fp.origin) == "Vector3" and fp.origin or (st.origin or Vector3.zero)
	local start = typeof(st.origin) == "Vector3" and st.origin or dest
	local radius = fp.radius or 16
	local reduced = st.quality == "Reduced"
	local r0 = st.releaseAt
	-- r1 (lead return 1, item 3): charcoal ash piles with ember points, a dark ash ring on the floor (no bright disc), a
	-- saturated flame column with a thin white-hot core, so the burst flame is the brightest thing in the frame.
	local pileA = softBall(st, "smoke", { color = ASH, n = 3, style = ASH_PILE, group = "pileA" }) or own(st, "Ball", ASH, Enum.Material.SmoothPlastic, Vector3.one)
	local emberA = own(st, "Ball", EMBER, Enum.Material.Neon, Vector3.one)
	local pileB = softBall(st, "smoke", { color = ASH, n = 3, style = ASH_PILE, group = "pileB" }) or own(st, "Ball", ASH, Enum.Material.SmoothPlastic, Vector3.one)
	local embersB = {}
	for i = 1, (if reduced then 2 else 4) do
		embersB[i] = own(st, "Ball", EMBER, Enum.Material.Neon, Vector3.one)
	end
	local column = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = FLAME, outline = false, size = Vector3.one, cframe = PARK })
	local columnCore = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.one, cframe = PARK })
	local ring = mesh(st, "RingWall", { material = Enum.Material.SmoothPlastic, color = BURN_DARK, outline = false, size = Vector3.one, cframe = PARK })
	local plumes = {}
	local n = if reduced then 5 else 8
	for i = 1, n do
		plumes[i] = { hot = feather(st, if i % 2 == 0 then GOLD else FLAME), haze = if not reduced then feather(st, ASH, Enum.Material.Glass, 0.4) else nil }
	end
	local light = castLight(st, EMBER, 14) -- r1: 30 -> 14 and 5 -> 1 (it lit the sand floor into a bright disc)
	local fired = false
	st.perform = function(t, motion)
		local sink = smooth(window(t, st.windupAt, r0))
		local erupt = smooth(window(t, r0, r0 + 0.12)) * (1 - smooth(window(t, r0 + 0.3, st.tailUntil)))
		pose(motion, "spine", rot(-30, 0, 0), sink * (1 - erupt))
		pose(motion, "head", rot(-25, 0, 0), sink * (1 - erupt))
		lift(motion, -1.6, sink * (1 - smooth(window(t, r0, r0 + 0.05))))
		motion.hidden = motion.hidden or (t > r0 - 0.06 and t < r0 + 0.03)
		pose(motion, "spine", rot(32, 0, 0), erupt)
		spread(motion, 10, 80, erupt)
		pose(motion, "head", rot(30, 0, 0), erupt)
		pose(motion, "tail", rot(25, 0, 0), erupt)
	end
	addLayer(st, function(t)
		local sink = smooth(window(t, st.windupAt, r0))
		local goneA = window(t, r0 + 0.1, st.tailUntil)
		if pileA then
			local s = 0.3 + 0.7 * sink
			pileA.Size = Vector3.new(5.5, 2.2, 5.5) * s
			pileA.CFrame = CFrame.new(start + UP * (0.5 * s))
			pileA.Transparency = math.max(1 - sink * 3, goneA)
		end
		if emberA then
			emberA.Size = Vector3.one * 0.9 * (0.3 + 0.7 * sink)
			emberA.CFrame = CFrame.new(start + UP * (0.9 * (0.3 + 0.7 * sink)) + unitFlat(dest - start, Vector3.zAxis) * 0.6)
			emberA.Transparency = math.max(0.15, 1 - sink * 2.5, goneA * 1.5)
		end
		stamp(st, "ashPile", sink * (1 - goneA))
		if t > st.windupAt + 0.08 and not st.smoked then
			st.smoked = true
			ash(st, start + UP * 2, 12, 0.9)
			cue("AshCollapse", st, start)
		end
		if t < r0 then
			return true
		end
		if not fired then
			fired = true
			cue("AshBurst", st, dest)
			fireBurst(st, dest + UP * 6, 10, 0.75)
			ash(st, dest + UP * 4, 12, 1.3)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(dest + UP * 0.3), size = radius * 2, lifetime = 0.55, color = TINT_FLOOR })
			burst(st, "Energy", "Starburst", { at = cameraFacing(dest + UP * 3), size = 7, lifetime = 0.25, color = TINT })
		end
		local k = easeOut(window(t, r0, r0 + 0.18), 2.2)
		local fade = window(t, r0 + 0.35, st.tailUntil)
		local height = 13 * heatScale(st)
		if pileB then
			pileB.Size = Vector3.new(6, 2.4, 6) * (0.6 + 0.4 * k)
			pileB.CFrame = CFrame.new(dest + UP * 0.6)
			pileB.Transparency = 0.05 + 0.95 * fade
		end
		for i, e in embersB do
			local az = (i - 1) / #embersB * 2 * math.pi + 0.7
			e.Size = Vector3.one * 0.8
			e.CFrame = CFrame.new(dest + Vector3.new(math.cos(az), 0, math.sin(az)) * 2 + UP * 1.1)
			e.Transparency = 0.15 + 0.85 * fade
		end
		for i, plume in plumes do
			local az = (i - 1) / n * 2 * math.pi + 0.3
			local outward = Vector3.new(math.cos(az), 0, math.sin(az))
			local up = (UP + outward * (0.35 + 0.25 * hash(i * 1.9))).Unit
			local len = height * (0.75 + 0.25 * hash(i * 4.1)) * k * (1 - 0.3 * fade)
			setFeather(plume.hot, alongFrame(dest + outward * 1.2, up, outward), len, 0.8, fade ^ 1.3)
			setFeather(plume.haze, alongFrame(dest + outward * 1.6, up, outward), len * 1.05, 0.95, 0.4 + 0.6 * fade)
		end
		stamp(st, "geyser", height * k * (1 - fade))
		if column then
			local h = 13 * k * (1 - fade)
			column:SetSize(Vector3.new(1.9 * (1 - 0.6 * fade), math.max(0.1, h), 1.9 * (1 - 0.6 * fade)))
			column:PivotTo(CFrame.new(dest)) -- r1: the pooled BeamCylinder pivots at its base (it floated 6.5-19.5 before)
			column:SetColor(FLAME:Lerp(SCARLET, 0.15))
			column:SetTransparency(0.05 + 0.95 * window(t, r0 + 0.2, r0 + 0.55))
		end
		if columnCore then
			local h = 11 * k * (1 - fade)
			columnCore:SetSize(Vector3.new(1.15, math.max(0.1, h), 1.15))
			columnCore:PivotTo(CFrame.new(dest + UP * 0.5))
			columnCore:SetColor(CORE:Lerp(Color3.new(1, 1, 1), 0.5 + 0.5 * (st.heat or 0)))
			columnCore:SetTransparency(0.02 + 0.98 * window(t, r0 + 0.18, r0 + 0.5))
		end
		if ring then
			local rk = easeOut(window(t, r0, r0 + 0.2), 2)
			local r = 3 + (radius - 3) * rk
			ring:SetSize(Vector3.new(2 * r, 0.6 * (1 - 0.6 * fade), 2 * r))
			ring:PivotTo(CFrame.new(dest + UP * 0.1))
			ring:SetTransparency(0.15 + 0.85 * window(t, r0 + 0.22, r0 + 0.6))
			stamp(st, "flameRing", r * (1 - window(t, r0 + 0.22, r0 + 0.6)))
		end
		moveLight(light, dest + UP * 5, 1 * (1 - fade))
		return t < st.tailUntil
	end)
end

-- R · Wing of flame (SPIN, F-M). One fire wing 30 long sweeps the 140 degree fan in the last 0.15 s of the wind-up from
-- the caster's left to its right and leaves the whole fan burning at release. Rework r1 (lead return 1, item 4): the
-- wing's arm rises outward (the wing reads as a raised wing 30 long, its tip high and far from the camera) with short
-- feathers (3 to 8.5 tall); the arc ends 50 degrees right instead of 70, and every feather or tongue within 26 studs of
-- the camera or more than 38 degrees off its look is culled, so the near arc never fills the camera side.
function Moves.R(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local radius = fp.radius or 32
	local half = rad((fp.angle or 140) / 2)
	local reduced = st.quality == "Reduced"
	local r0 = st.releaseAt
	local s0 = r0 - 0.15
	local wingLen = 30
	local n = if reduced then 6 else 11
	local wing = {}
	for i = 1, n do
		wing[i] = {
			hot = feather(st, if i % 4 == 0 then GOLD else FLAME),
			core = if i > n - 5 then feather(st, CORE) else nil,
			haze = if not reduced or i % 2 == 0 then feather(st, ASH, Enum.Material.Glass, 0.4) else nil,
		}
	end
	local sheet = {}
	local rows = if reduced then { 0.55, 0.9 } else { 0.35, 0.65, 0.92 }
	local cols = if reduced then 4 else 5
	for _, rf in rows do
		for c = 1, cols do
			table.insert(sheet, { h = feather(st, FLAME), r = rf * radius, a = -half + (c - 0.5) / cols * 2 * half, lit = false })
		end
	end
	local edge = feather(st, CORE) -- r1: the wing's white-hot leading edge along the raised arm (brightest 5%)
	local light = castLight(st, EMBER, 18)
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, s0))
		local sweepK = smooth(window(t, s0, r0 + 0.02))
		local rec = smooth(window(t, r0 + 0.25, st.tailUntil))
		local yaw = 70 - 140 * sweepK
		pose(motion, "wingR", rot(0, yaw * (1 - rec), 70), math.max(load, sweepK) * (1 - rec))
		pose(motion, "wingL", rot(0, 0, -25), load * (1 - rec))
		pose(motion, "spine", rot(0, (yaw * 0.35), 0), sweepK * (1 - rec))
		pose(motion, "spine", rot(0, 30, 0), load * (1 - sweepK))
		pose(motion, "head", rot(5, -yaw * 0.3, 0), sweepK * (1 - rec))
		pose(motion, "tail", rot(10, -yaw * 0.4, 0), sweepK * (1 - rec))
	end
	addLayer(st, function(t)
		local unfurl = smooth(window(t, st.windupAt, s0))
		local sweepK = smooth(window(t, s0, r0 + 0.02))
		local fade = window(t, r0 + 0.25, st.tailUntil)
		local endAng = math.min(half, rad(50))
		local ang = (-half - rad(40) * (1 - unfurl)) + (half + endAng) * sweepK -- left -> right
		local radial = (dir * math.cos(ang) + right * math.sin(ang)).Unit
		local src = sourcePoint(st) or (origin + UP * 3)
		local armRoot = Vector3.new(src.X, origin.Y + 3, src.Z)
		local arm = (radial + UP * 0.42).Unit
		local len = wingLen * (0.25 + 0.75 * unfurl) * (1 - 0.5 * fade)
		local look = -dir -- vanes face the camera behind the caster; the bend trails to the left of the sweep
		local camera = Workspace.CurrentCamera
		local camCF = camera and camera.CFrame
		local function culled(p)
			if not camCF then
				return false
			end
			local d = flat(p - camCF.Position)
			if d.Magnitude < 26 then
				return true
			end
			local lookFlat = unitFlat(camCF.LookVector, dir)
			return d.Unit:Dot(lookFlat) < math.cos(rad(38))
		end
		setFeather(edge, alongFrame(armRoot + arm * 6, arm, look), math.max(0, len - 5), 0.75, fade ^ 1.3)
		for i, f in wing do
			local u = i / n
			local root = armRoot + arm * (len * (0.12 + 0.88 * u))
			local tall = (3 + 5.5 * u) * heatScale(st) * (0.4 + 0.6 * unfurl) * (1 - 0.6 * fade)
			local up = (UP - radial * 0.15 - right * math.cos(ang) * 0.3 + dir * math.sin(ang) * 0.3).Unit
			local gone = culled(root)
			setFeather(f.hot, alongFrame(root, up, look), if gone then 0 else tall, 1.2, if gone then 1 else fade ^ 1.3)
			if f.core then
				setFeather(f.core, alongFrame(root - look * 0.2, up, look), if gone then 0 else tall * 0.75, 1.0, if gone then 1 else math.min(1, fade * 1.5))
				f.core:SetColor(CORE:Lerp(Color3.new(1, 1, 1), 0.4 + 0.6 * (st.heat or 0)))
			end
			if f.haze then
				setFeather(f.haze, alongFrame(root + look * 0.5, up, look), if gone then 0 else tall * 1.1, 1.4, if gone then 1 else 0.4 + 0.6 * fade)
			end
		end
		stamp(st, "fireWing", len * (1 - fade))
		moveLight(light, armRoot + arm * len * 0.7 + UP * 4, 0.5 * unfurl * (1 - fade)) -- r1: 5 -> 0.5, range 40 -> 18 (it lit the sand)
		-- The burning sheet: each tongue lights as the wing passes its angle and burns over the tail.
		for i, cell in sheet do
			local base = origin + (dir * math.cos(cell.a) + right * math.sin(cell.a)) * cell.r
			if t >= s0 and (ang >= cell.a or t >= r0) and not culled(base) then
				local burn = window(t, r0 + 0.3, st.tailUntil)
				local tall = (4 + 2.5 * hash(i * 2.1)) * (1 - 0.5 * burn)
				setFeather(cell.h, alongFrame(base, (UP + right * (hash(i) - 0.5) * 0.5).Unit, if i % 2 == 0 then dir else -dir), tall, 1.3, 0.05 + 0.95 * burn)
				if not cell.lit then
					cell.lit = true
					if not reduced or i % 2 == 0 then
						lick(st, base + UP * 2.5, 7, 0.8)
					end
				end
			elseif cell.h then
				cell.h:SetTransparency(1)
			end
		end
		if t >= r0 and not st.launched then
			st.launched = true
			local tip = armRoot + radial * len
			cue("WingSweep", st, tip)
			fireBurst(st, tip + UP * 8, 20, 0.6)
			burst(st, "Energy", "Starburst", { at = cameraFacing(tip + UP * 10), size = 12, lifetime = 0.25, color = TINT })
			ash(st, origin + dir * radius * 0.6 + UP * 3, 30, 1.3)
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(origin + UP * 0.3), size = radius * 1.6, lifetime = 0.8, color = TINT })
		end
		return t < st.tailUntil
	end)
	addLayer(st, ashRing(st, origin, 6, radius * 0.95, r0, r0 + 0.9))
end

-- ── Q set piece: the world dims to ash grey, one per client ─────────────────────────────────────────────────────
-- b4sky (2 Dec): the grade and the Atmosphere go through the shared SkySetPiece arbiter, which captures the base once
-- for every overlapping sky cast and restores it when the last one ends (a second cast no longer saves a mid-cast sky).
local SkySetPiece = optional(controllers, "SkySetPiece")
local ashSky = nil

local function acquireSky(st, center)
	if st.kind ~= "avatar" or not player or st.userId ~= player.UserId then
		return nil
	end
	if ashSky and not ashSky.done then
		if st.tailUntil > ashSky.untilAt then
			ashSky.untilAt = st.tailUntil
		end
		return ashSky
	end
	local sk = { center = center, startAt = st.windupAt + 0.3, fullAt = st.windupAt + 0.9, untilAt = st.tailUntil,
		reduced = st.quality == "Reduced" }
	local piece = SkySetPiece.Push("L08")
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
	-- Ash grey: the world desaturates and darkens a step; the Neon firebird keeps its scarlet and gold.
	local a = sk.atmo
	sk.piece:Set({
		ColorCorrection = { Saturation = -0.38 * amount, -- Studio phase: -0.62 turned the scarlet feathers maroon
			Brightness = (if sk.reduced then -0.06 else -0.14) * amount, -- r1 g13: Reduced has no Niagara cores to stay white
			Contrast = 0.12 * amount, TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(214, 210, 208), amount) },
		Atmosphere = a and {
			Color = a.Color:Lerp(Color3.fromRGB(150, 142, 140), amount),
			Decay = a.Decay:Lerp(Color3.fromRGB(70, 60, 58), amount),
			Haze = a.Haze + (2.2 - a.Haze) * amount,
			Glare = a.Glare + (0 - a.Glare) * amount,
			Density = a.Density + (math.max(a.Density, 0.34) - a.Density) * amount,
		} or nil,
	})
end

-- Q · Rise (COLOSSUS, MULTI: D-XL flame wall + D-L fold at the target). Timeline in the PROGRESS Decisions: the caster
-- burns away, one ember hangs over the target while the world dims to ash grey, the ember cracks like an egg, the
-- firebird (60 across, scarlet and gold, tail to the floor) unfolds three-quarter toward the camera and screams; at
-- release one wingbeat sends a wall of flame out across the field (a ring of flame feathers at the server sweep front,
-- the near arc culled in the camera cone); it folds inward and the rooster drops out, renewed, the team healed.
-- Rework r1 (lead ruling 2 Dec 07:30: no shrink): a 60-across firebird reaching 45+ at the held peak, 45-60 studs ahead,
-- turned 25-35 degrees toward the camera from profile so the head, crest and beak read in profile; wings raised in a
-- high V (tips ~45-50, which may clip the frame top), tail feathers to the floor. Measured against the gate camera
-- (13 up, 23 behind the caster, looking down 20.5 deg, FOV 70-82): the frame top is ~44 at 83 studs from the camera.
local Q_BODY = 15 -- studs: the bird's body over the floor (r1: 10 -> 15, the wing V reaches 45+, the head ~25 under the frame top)
local Q_RAISE = 52 -- degrees: wing raise at the held peak (r1: 22 -> 52, a high V)
local Q_FWD = 60 -- studs ahead of the caster along the camera look (r1: 30 -> 60)
local Q_YAW = 25 -- degrees off facing the camera (r1 g6: at 50-60 both wings trailed to one side and the far wing hid behind
-- the near one; the body now faces the camera three-quarter so the V opens across the frame, and the head turns)
local Q_HEAD = 65 -- degrees the head turns on the neck: 25 + 65 = the beak in full profile
local Q_PITCH = 16 -- degrees nose up: a rising phoenix, chest out
local Q_CHORD = 0.3 -- mostly frontal wings (faces toward the camera), inner feathers trailing back a little

function Moves.Q(st)
	local fp = st.footprint or {}
	local partsFp = fp.parts or {}
	local wallFp = partsFp[1] or {}
	local center = typeof(wallFp.origin) == "Vector3" and wallFp.origin or (st.origin or Vector3.zero)
	local wallR = wallFp.radius or 40
	local reduced = st.quality == "Reduced"
	local w0 = st.windupAt
	local crackAt = w0 + 0.95
	local unfoldEnd = crackAt + 0.7
	local wallAt = partAt(st, 1)
	local p1 = st.parts[1]
	local wallDur = (type(p1) == "table" and type(p1.sweep) == "table" and p1.sweep.duration) or 0.55
	local foldAt = partAt(st, 2)
	local casterStart = typeof(st.origin) == "Vector3" and st.origin or center
	local function birdBase()
		if not st.birdBase then
			local away = -towardCamera(casterStart)
			st.birdBase = Vector3.new(casterStart.X, center.Y, casterStart.Z) + away * Q_FWD
		end
		return st.birdBase
	end
	acquireSky(st, center)
	local bird = newBird(st, { hs = 30 * heatScale(st), n = 9, nReduced = 7, cov = 5, covReduced = 2, tailN = 7, hue = SCARLET, body = true })
	-- r1 g9: Reduced acquires the base flames right after the bird (the Director's pool meshes share the cast's
	-- 50-mesh Reduced budget, so the last acquisitions were denied); the wall comes last.
	local baseFlames = {}
	if reduced then
		for i = 1, 5 do
			baseFlames[i] = feather(st, if i == 2 or i == 4 then CORE elseif i == 3 then GOLD else FLAME)
		end
	end
	local ember = softBall(st, "lens", { color = EMBER }) or own(st, "Ball", EMBER, Enum.Material.Neon, Vector3.one)
	local shell = softBall(st, "lens", { color = GOLD, material = Enum.Material.Glass }) or own(st, "Ball", GOLD, Enum.Material.SmoothPlastic, Vector3.one)
	local shards = {}
	for i = 1, (if reduced then 0 else 6) do -- r1 g11: Reduced drops the shell shards (the EggCrack Niagara stays)
		shards[i] = mesh(st, "Shard", { material = Enum.Material.Neon, color = GOLD, outline = false, size = Vector3.one, cframe = PARK })
	end
	local wall = {}
	local slots = if reduced then 5 else 22
	for i = 1, slots do
		wall[i] = { hot = feather(st, if i % 3 == 0 then GOLD else SCARLET), az = (i - 0.5) / slots * 2 * math.pi, lit = false }
	end
	-- r1 g8: Reduced draws the FlameLick loop thin, so 4 mesh flame tongues burn at the bird's base (the budget comes
	-- from the wall, 12 -> 8 broader tongues): the bird stays solid and Reduced keeps its flame and white-hot values.
	local light = castLight(st, Color3.fromRGB(255, 120, 60), 45) -- Studio phase: 70 -> 45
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
	st.perform = function(t, motion)
		local burn = smooth(window(t, w0, w0 + 0.35))
		pose(motion, "spine", rot(30, 0, 0), burn)
		spread(motion, 10, 70, burn)
		pose(motion, "head", rot(25, 0, 0), burn)
		motion.hidden = motion.hidden or (t > w0 + 0.35 and t < foldAt + 0.02)
		local drop = 1 - smooth(window(t, foldAt, foldAt + 0.3))
		if t >= foldAt then
			lift(motion, 6 * drop, 1)
			local flap = math.sin((t - foldAt) * 22) * (1 - smooth(window(t, foldAt + 0.3, foldAt + 0.9)))
			spread(motion, 0, 50 * flap, 1)
			pose(motion, "head", rot(0, 14 * math.sin((t - foldAt) * 18), 0), drop)
		end
	end
	-- The caster burns away: flame and ash at the caster (the avatar is wrapped, the pet's body vanishes).
	addLayer(st, function(t)
		if t >= w0 + 0.02 and not st.burned then
			st.burned = true
			local src = casterRoot(st)
			local at = (src and src.Position) or casterStart
			fireBurst(st, at + UP * 2, 12, 0.7)
			ash(st, at + UP * 2, 16, 1.4)
			cue("BurnAway", st, at)
		end
		stamp(st, "burnAway", 1 - window(t, w0, w0 + 0.45))
		return t < w0 + 0.5
	end)
	-- Ember, egg and crack.
	addLayer(st, function(t)
		local pos = birdBase() + UP * Q_BODY
		local show = window(t, w0 + 0.35, w0 + 0.5)
		local cracked = t >= crackAt
		if ember then
			local pulse = 0.5 + 0.5 * math.sin((t - w0) * 18)
			ember.Size = Vector3.one * (0.9 + 0.35 * pulse) * (1 + 0.8 * window(t, w0 + 0.6, crackAt))
			ember.CFrame = CFrame.new(pos)
			ember.Transparency = if cracked then 1 else 1 - show * 0.85
		end
		if shell then
			local egg = window(t, w0 + 0.6, crackAt)
			shell.Size = Vector3.new(2.2, 3, 2.2) * egg
			shell.CFrame = CFrame.new(pos)
			shell.Transparency = if cracked or egg <= 0 then 1 else 0.15
		end
		stamp(st, "ember", if cracked then 0 else show)
		if cracked and not st.crackFired then
			st.crackFired = true
			cue("EggCrack", st, pos)
			sburst(st, "EggCrack", { at = cameraFacing(pos), size = 22, lifetime = 0.6, color = TINT_GOLD })
			burst(st, "Energy", "RingPulse", { at = cameraFacing(pos), size = 14, lifetime = 0.45, color = TINT_GOLD })
			loop("AshSmoke", birdBase() + UP * (Q_BODY - 2), if reduced then 120 else 62, st.tailUntil - 0.4)
		end
		for i, h in shards do
			if h then
				if not cracked then
					h:SetTransparency(1)
				else
					local k = window(t, crackAt, crackAt + 0.6)
					local az = (i - 1) / #shards * 2 * math.pi
					local out = Vector3.new(math.cos(az), 0.6 + 0.4 * hash(i), math.sin(az))
					h:SetSize(Vector3.new(0.8, 2.2, 0.5))
					h:PivotTo(CFrame.new(pos + out * 9 * easeOut(k, 2) - UP * 6 * k * k) * rot(k * 300 + i * 40, i * 60, 0))
					h:SetTransparency(window(t, crackAt + 0.3, crackAt + 0.6))
				end
			end
		end
		return t < crackAt + 0.7
	end)
	-- The firebird: unfold, scream, one wingbeat, hold, fold.
	addLayer(st, function(t)
		if t < crackAt then
			poseBird(st, bird, { frame = PARK, alpha = 0, scale = 0.05 })
			return true
		end
		local camDir = towardCamera(birdBase())
		local facing = CFrame.Angles(0, rad(Q_YAW), 0):VectorToWorldSpace(camDir)
		local grow = easeOut(window(t, crackAt, unfoldEnd), 2.2)
		local unfold = smooth(window(t, crackAt + 0.15, unfoldEnd))
		local scream = smooth(window(t, unfoldEnd - 0.25, unfoldEnd)) * (1 - smooth(window(t, wallAt + 0.15, wallAt + 0.5)))
		-- One wingbeat on the release (r1: small, so the held frames keep the high V): up over the scream, down through
		-- the release, back to the V.
		local up = smooth(window(t, wallAt - 0.3, wallAt - 0.08)) * (1 - smooth(window(t, wallAt - 0.08, wallAt + 0.02)))
		local down = smooth(window(t, wallAt - 0.08, wallAt + 0.04)) * (1 - smooth(window(t, wallAt + 0.04, wallAt + 0.3)))
		local beat = down
		local foldK = smooth(window(t, foldAt - 0.4, foldAt))
		local body = birdBase() + UP * (Q_BODY + 2 * beat)
		-- Bird frame: -Z (head) toward the camera turned Q_YAW, nose up Q_PITCH so the wing plane faces the pitched camera.
		local F = CFrame.lookAlong(body, facing) * rot(Q_PITCH, 0, 0)
		local hs = poseBird(st, bird, {
			frame = F,
			raise = Q_RAISE + 12 * up - 20 * down,
			fold = math.max(1 - unfold, foldK),
			scale = math.max(0.05, grow * (1 - 0.95 * foldK)),
			alpha = math.min(1, grow * 2) * (1 - window(t, foldAt - 0.05, foldAt + 0.05)),
			scream = scream,
			tailLen = Q_BODY * 1.05,
			tailUp = 5,
			chord = Q_CHORD,
			headYaw = Q_HEAD,
			breast = if reduced then 0.33 else 0.19, -- Reduced: the white-hot value without the Niagara cores
		})
		stamp(st, "firebird", 2 * hs * (1 - foldK) * math.min(1, grow * 2))
		if #baseFlames > 0 then
			local camDir = towardCamera(birdBase())
			local across = Vector3.new(-camDir.Z, 0, camDir.X)
			local show = math.min(1, grow * 2) * (1 - foldK)
			for i, h in baseFlames do
				local u = (i - 3) / 2
				local up = (UP + across * u * 0.45).Unit
				local len = (17 + 4 * math.sin((t - w0) * 9 + i * 1.7)) * (1 - 0.3 * math.abs(u)) * show
				local core = i == 2 or i == 4
				setFeather(h, alongFrame(birdBase() + across * u * 13 + camDir * (if core then 3 else 2), up, camDir), if core then len * 0.75 else len, if core then 1.4 else 2.3, if show > 0.05 then 0.05 else 1)
			end
		end
		moveLight(light, body + UP * 4 + facing * 6, 2 * grow * (1 - foldK)) -- Studio phase: 6 lit the sand floor bright gold (g3)
		if scream > 0.5 and not st.screamed then
			st.screamed = true
			cue("PhoenixScream", st, body)
			burst(st, "Energy", "RingPulse", { at = cameraFacing(body + UP * 0.3 * hs), size = 26, lifetime = 0.5, color = TINT_SCARLET })
			loop("FlameLick", body + UP * 6, if reduced then 72 else 52, foldAt, TINT_SCARLET)
		end
		if t >= wallAt and not st.beatFired then
			st.beatFired = true
			cue("Wingbeat", st, body)
			sburst(st, "FireBurst", { at = cameraFacing(body - UP * 4), size = 44, lifetime = 0.8, color = TINT_SCARLET })
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(center + UP * 0.3), size = 40, lifetime = 0.7, color = TINT_FLOOR })
		end
		if t >= foldAt and not st.folded then
			st.folded = true
			cue("FoldRenewed", st, body)
			burst(st, "Energy", "Starburst", { at = cameraFacing(body), size = 18, lifetime = 0.3, color = TINT_GOLD })
			burst(st, "Impact", "ShockDome", { at = CFrame.new(center + UP * 0.3), size = 30, lifetime = 0.6, color = TINT })
			local r = casterRoot(st)
			local landing = (r and r.Position) or casterStart
			sburst(st, "FireBurst", { at = cameraFacing(landing + UP * 2), size = 14, lifetime = 0.6, color = TINT_GOLD })
		end
		return t < st.tailUntil
	end)
	-- The wall of flame: a ring of flame feathers 12 tall at the server sweep front (radius grows with the sweep), the
	-- near arc in the camera cone and the slots over the caster culled; Niagara flame along the ring.
	addLayer(st, function(t)
		if t < wallAt then
			return true
		end
		local k = window(t, wallAt, wallAt + wallDur)
		local r = math.max(2, wallR * k)
		local burn = window(t, wallAt + wallDur, wallAt + wallDur + 0.7)
		local camDir = towardCamera(center)
		local casterPos = (casterRoot(st) or CFrame.new(casterStart)).Position
		local height = 12 * heatScale(st) * (1 - 0.5 * burn)
		local shown = 0
		for i, slot in wall do
			local radial = Vector3.new(math.cos(slot.az), 0, math.sin(slot.az))
			local base = center + radial * r
			local nearCone = radial:Dot(camDir) > math.cos(rad(32)) and r > 10
			local cam = Workspace.CurrentCamera
			local overCaster = flat(base - casterPos).Magnitude < 12 or (cam ~= nil and flat(base - cam.CFrame.Position).Magnitude < 28)
			if nearCone or overCaster or burn >= 1 then
				setFeather(slot.hot, PARK, 0, 1, 1)
			else
				local tangent = Vector3.new(-radial.Z, 0, radial.X)
				local look = (radial * 0.75 + tangent * 0.45).Unit -- off radial so side arcs never go edge-on
				local up = (UP + radial * 0.3).Unit
				setFeather(slot.hot, alongFrame(base, up, look), height * (0.85 + 0.3 * hash(i * 5.1)), if reduced then 4.5 else 2.2, burn ^ 1.2)
				shown += 1
				if not slot.lit and k > 0.35 and i % 3 == 0 then
					slot.lit = true
					lick(st, base + UP * 5, 16, 0.9, TINT_SCARLET)
				end
			end
		end
		stamp(st, "flameWall", r * (1 - burn) * (if shown > 0 then 1 else 0))
		return burn < 1
	end)
	addLayer(st, ashRing(st, center, 6, wallR * 0.95, wallAt, wallAt + wallDur + 1.2))
end

-- Rebirth (hook): the pet burns to ash where it fell (fallAt) and rises at riseAt with a D-M blast. Driven by the owner
-- attribute PetRebirth<id> (server op "rebirth"), not by a cast: a pseudo cast state runs on the server clock.
function Moves.Rebirth(st)
	local center = st.origin
	local radius = st.radius or 22
	local r0 = st.releaseAt
	local pile = softBall(st, "smoke", { color = ASH_LIGHT, n = 3, style = ASH_PILE, group = "rebirth" }) or own(st, "Ball", ASH_LIGHT, Enum.Material.SmoothPlastic, Vector3.one)
	local embers = softBall(st, "lens", { color = EMBER }) or own(st, "Ball", EMBER, Enum.Material.Neon, Vector3.one)
	local plumes = {}
	for i = 1, (if st.quality == "Reduced" then 5 else 9) do
		plumes[i] = feather(st, if i % 3 == 0 then GOLD else FLAME)
	end
	local ring = mesh(st, "RingWall", { material = Enum.Material.Neon, color = FLAME, outline = false, size = Vector3.one, cframe = PARK })
	st.perform = function(t, motion)
		motion.hidden = motion.hidden or (t > st.windupAt + 0.25 and t < r0)
		local rise = smooth(window(t, r0, r0 + 0.25)) * (1 - smooth(window(t, r0 + 0.6, st.tailUntil)))
		lift(motion, 3 * rise, 1)
		spread(motion, 10, 85, rise)
		pose(motion, "spine", rot(30, 0, 0), rise)
		pose(motion, "head", rot(35, 0, 0), rise)
	end
	addLayer(st, function(t)
		if not st.fell then
			st.fell = true
			fireBurst(st, center + UP * 3, 12, 0.6)
			ash(st, center + UP * 3, 18, 1.6)
			cue("RebirthFall", st, center)
		end
		local heap = smooth(window(t, st.windupAt, st.windupAt + 0.3))
		local gone = window(t, r0, r0 + 0.4)
		if pile then
			pile.Size = Vector3.new(5, 2, 5) * heap
			pile.CFrame = CFrame.new(center + UP * 0.6)
			pile.Transparency = if heap <= 0 then 1 else math.max(0.02, gone)
		end
		if embers then
			local pulse = 0.5 + 0.5 * math.sin((t - st.windupAt) * (6 + 14 * window(t, st.windupAt, r0)))
			embers.Size = Vector3.new(2.2, 0.8, 2.2) * heap
			embers.CFrame = CFrame.new(center + UP * 0.8)
			embers.Transparency = if heap <= 0 or t >= r0 then 1 else 0.6 - 0.45 * pulse
		end
		stamp(st, "ash", heap * (1 - gone))
		if t < r0 then
			return true
		end
		if not st.risen then
			st.risen = true
			cue("RebirthRise", st, center)
			fireBurst(st, center + UP * 8, 30, 0.8)
			ash(st, center + UP * 4, 34, 1.5)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(center + UP * 0.3), size = radius * 2, lifetime = 0.7, color = TINT_FLOOR })
			burst(st, "Energy", "Starburst", { at = cameraFacing(center + UP * 6), size = 14, lifetime = 0.3, color = TINT_GOLD })
		end
		local k = easeOut(window(t, r0, r0 + 0.2), 2)
		local fade = window(t, r0 + 0.4, st.tailUntil)
		for i, h in plumes do
			local az = (i - 1) / #plumes * 2 * math.pi
			local outward = Vector3.new(math.cos(az), 0, math.sin(az))
			setFeather(h, alongFrame(center + outward * 1.5, (UP + outward * 0.45).Unit, outward), 18 * k * (0.8 + 0.2 * hash(i)) * (1 - 0.4 * fade), 1.4, fade ^ 1.3)
		end
		stamp(st, "rebirthBurst", 18 * k * (1 - fade))
		if ring then
			local r = 3 + (radius - 3) * easeOut(window(t, r0, r0 + 0.25), 2)
			ring:SetSize(Vector3.new(2 * r, 5 * (1 - 0.6 * fade), 2 * r))
			ring:PivotTo(CFrame.new(center + UP * 0.2))
			ring:SetTransparency(0.1 + 0.9 * window(t, r0 + 0.25, r0 + 0.7))
		end
		return t < st.tailUntil
	end)
	addLayer(st, ashRing(st, center, 4, radius * 0.95, r0, r0 + 1.0))
end

-- ── Rebirth watcher: the owner attribute PetRebirth<id> (server op "rebirth") starts a pseudo cast on the server clock ──
local HttpService = game:GetService("HttpService")
local rebirthSeen = {} -- "<userId>:<fallAt>" -> true

local function startRebirth(owner, data)
	if type(data) ~= "table" or type(data.fallAt) ~= "number" or type(data.point) ~= "table" then
		return
	end
	local key = tostring(owner.UserId) .. ":" .. string.format("%.3f", data.fallAt)
	if rebirthSeen[key] then
		return
	end
	rebirthSeen[key] = true
	local riseAt = data.riseAt or (data.fallAt + 1.6)
	local point = Vector3.new(data.point[1] or 0, data.point[2] or 0, data.point[3] or 0)
	local castId = "rebirth:" .. key
	local st = {
		castId = castId,
		kit = {},
		slot = "Rebirth",
		kind = "pet",
		userId = owner.UserId,
		species = KIT_ID,
		windupAt = data.fallAt,
		releaseAt = riseAt,
		contactAt = riseAt,
		tailUntil = riseAt + 1.4,
		footprint = {},
		parts = {},
		origin = point,
		direction = -Vector3.zAxis,
		radius = data.radius or 22,
		meshes = {},
		own = {},
		ownCount = 0,
		flips = {},
		layers = {},
		quality = "Full",
		pulses = {},
		hitCounts = {},
		resolved = false,
		started = serverNow(),
		floorY = point.Y,
		serverClock = true,
	}
	qualityOf(st)
	st.heat = heatOf(st)
	casts[castId] = st
	stats.rebirths += 1
	local ok, err = pcall(Moves.Rebirth, st)
	if not ok then
		noteError(err)
		finishState(st)
	end
end

local function watchRebirths(owner)
	local name = "PetRebirth" .. KIT_ID
	local function read()
		local raw = owner:GetAttribute(name)
		if type(raw) ~= "string" then
			return
		end
		local ok, data = pcall(HttpService.JSONDecode, HttpService, raw)
		if ok then
			startRebirth(owner, data)
		end
	end
	return owner:GetAttributeChangedSignal(name):Connect(read)
end

-- Studio: play the rebirth visual at `point` (default: in front of the local avatar) with no server op.
function L08.TestRebirth(point, delay)
	if not IS_STUDIO then
		return false
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local p = point or (root and (root.Position + root.CFrame.LookVector * 10 - UP * 3)) or Vector3.zero
	local now = serverNow()
	startRebirth(player, { fallAt = now, riseAt = now + (delay or 1.6), point = { p.X, p.Y, p.Z }, radius = 22 })
	return true
end
-- ── Event handling ───────────────────────────────────────────────────────────────────────────────
local recent = {}
L08.Recent = recent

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
	st.heat = heatOf(st)
	local move = Moves[st.slot]
	if move then
		local ok, err = pcall(move, st)
		if not ok then
			noteError(err)
			warn("[L08] " .. tostring(err))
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
		L08.Stats.poseMicros += us
		L08.Stats.poseFrames += 1
		L08.Stats.poseMaxMicros = math.max(L08.Stats.poseMaxMicros, us)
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
	if not L08.frozen then
		local ok, err = pcall(stepSky, now)
		if not ok then
			noteError(err)
		end
	end
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function L08.Start()
	if started then
		return
	end
	started = true
	L08.connections = {}
	RunService:BindToRenderStep("L08SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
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
		if not remote or L08.stopped then
			return
		end
		L08.connections[#L08.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
			local ok, err = pcall(onEvent, kind, payload)
			if not ok then
				stats.errors += 1
				stats.lastError = tostring(err)
			end
		end)
	end)
	-- Rebirth: watch every player's PetRebirthL08 attribute (the server op publishes falls on the owner).
	for _, p in Players:GetPlayers() do
		table.insert(L08.connections, watchRebirths(p))
	end
	table.insert(L08.connections, Players.PlayerAdded:Connect(function(p)
		table.insert(L08.connections, watchRebirths(p))
	end))
	-- Warm the sheets this kit plays (sheets requested while the switch is off are warmed when it turns on, v236).
	if Flip and Flip.Preload then
		local list = { { "Energy", "SparkShower" }, { "Energy", "Starburst" }, { "Energy", "RingPulse" },
			{ "Impact", "ImpactFlash" }, { "Impact", "SpeedCone" }, { "Impact", "ShockRingGround" }, { "Impact", "DustSkirt" },
			{ "Impact", "ShockDome" } }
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

function L08.Debug()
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
	return { stats = stats, pose = L08.Stats, live = live, sky = ashSky ~= nil,
		species = Species ~= nil, speciesEffects = Species and (function()
			local out = {}
			for k in Species do
				table.insert(out, k)
			end
			return out
		end)() or nil }
end

-- Studio capture helper: wait for the next L08 cast of `slot` (optionally `kind` "avatar"/"pet"), then freeze the
-- Cast Director clock (which also holds these layers) at st[field] + offset. Returns the cast's clocks.
function L08.WaitFreeze(slot, field, offset, kind, timeout)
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
		L08.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

function L08.FreezeAt(castId, field, offset)
	local st = casts[castId]
	if not IS_STUDIO or not st then
		return { error = "no cast" }
	end
	if Director and Director.Thaw then
		Director.Thaw()
	end
	L08.frozen = false
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	local deadline = os.clock() + 10
	while clockOf(castId) < target and os.clock() < deadline do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		L08.frozen = true
	end
	return { castId = castId, frozenAt = clockOf(castId) - st.windupAt }
end

function L08.Thaw()
	L08.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy (bindings, listeners, live casts, the ash sky, hidden bodies) and require a fresh clone.
function L08.Stop()
	L08.stopped = true
	RunService:UnbindFromRenderStep("L08SpeciesLayers")
	for _, c in L08.connections or {} do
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

function L08.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	L08.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("L08StudioBridge")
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

function L08.LayerLog(castId)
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
function L08.Probe(effect, at, size)
	if not IS_STUDIO or not Flip then
		return nil
	end
	local ok, h = pcall(Flip.Burst, LIB, effect or "FireBurst", { at = CFrame.new(at or Vector3.new(10, 10, 340)), size = size or 40, castId = "l18probe",
		quality = "Full", speciesId = KIT_ID, color = TINT, loopFor = 3 })
	return { ok = ok, handle = ok and h ~= nil, err = (not ok) and tostring(h) or nil, budget = Flip.Budget and Flip.Budget("l18probe") }
end

-- Studio bench: re-pose cost of n L08 atlas bodies with a full cast pose (the re-pose is per L08 body only).
function L08.Bench(n, frames)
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

L08.Moves = Moves

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("L08StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "L08StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = L08[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

L08.Start()

return L08
