--!nonstrict
-- L10 Steelcoat species layers for the pet ability overhaul (Phase 4 batch 5, claude-ability-l10-1203).
--
-- Kit: Shared.Pets.AbilityKits.L10 (roster-1 "L10 Steelcoat": living steel skin, Tier 2, Heavy). This module draws what
-- is specific to the species on top of the Cast Director's shared spectacle stack: the ringing chrome shock crescents of
-- the steel paws (the bell wave finisher), the cannonball (steel ball, drop column, crater and thrown plates, the ringing
-- rebound), the giant spectral hand and the thrown steel ball of the fastball, the crown of steel plates of Unmovable, and
-- the Juggernaut set piece (plates growing over the caster, the 40-tall chrome marmot standing over the target with the
-- field in its hide, the whistle ring, three slams, the 35-across ball rolling the circle, the shrink back). The steel
-- form itself is a client-side material swap on the pet's own atlas parts (restored at End), never a rig edit.
-- Hero meshes come from VfxMeshPool, plain parts from a small own pool, the Niagara layers play through
-- AbilityFlipbookPlayer (shared Energy/Impact bakes plus the species bakes in Shared.Vfx.L10SteelcoatNiagara, registered
-- as AbilityLibrary.Steelcoat), and the pet performance re-poses the AtlasPetRig marmot.
-- The avatar's body belongs to the universal cast clip (AvatarCastAnimator); L10 draws only the chrome fist on its hand
-- and the steel ball round it.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "L10". It listens to EchowingNet.CastFX itself; the Cast Director loads it
-- from controllers/AbilitySpecies. Plumbing from L08 (batch 4, S50 lineage) with S30's probe-plan law 11 (G16).
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at, tailUntil) on
-- CastDirector.Clock(castId), so hit-stop pauses these layers with the rest of the cast; casts end on the cast clock.
-- Ownership in motion: the chrome fist, the steel balls of E and F and the plates growing over the caster follow the
-- caster every frame; crescents, craters, the plate crown, the hand's shoulder and the colossus stay at server positions.
--
-- Performance: keyed by anatomical channel through CHANNEL (channel -> atlas group), so a rebuilt rig is a map edit.
-- Studio entry: L10.Debug(), L10.WaitFreeze(...), L10.FreezeAt(...), L10.Thaw(), L10.LayerLog(), L10.Bench(n, frames),
-- L10.Stats (poseMicros / poseFrames / poseMaxMicros).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local L10 = {}

local KIT_ID = "L10"
local LIB = "Steelcoat" -- species Niagara library (L10SteelcoatNiagara, registered at module start)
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
local Species = nil -- the species bakes (L10SteelcoatNiagara), registered as AbilityLibrary.Steelcoat
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("L10SteelcoatNiagara")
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
local SPECIES_EFFECTS = { "FlameLick", "AshSmoke", "FireBurst", "EggCrack" } -- L10 Niagara systems (take t01)

local casts = {} -- castId -> state
local stats = { accepted = 0, ignored = 0, frames = 0, errors = 0, lastError = nil, meshDenied = 0, ownDenied = 0, recent = {},
	law11Faded = 0, rebirths = 0 }
L10.Stats = { poseMicros = 0, poseFrames = 0, poseMaxMicros = 0 }
local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end
local started = false
-- ── Audio envelope hooks (no sounds yet; L10/deliver/audio-cues.md lists the cues) ──────────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function L10.SetAudioHook(fn)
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

-- A species bake from the species library (L10SteelcoatNiagara). No shared stand-in: a layer without its sheet is left out.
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
		beamHolder.Name = "L10BeamAnchors"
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
	fxFolder = Workspace:FindFirstChild("L10Fx")
	if not fxFolder then
		fxFolder = Instance.new("Folder")
		fxFolder.Name = "L10Fx"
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
	p:SetAttribute("L10Shape", shape)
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
	local list = ownFree[p:GetAttribute("L10Shape") or "Block"]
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
	-- batch 5 law 11 template fix (L14): test against the live warning floor when it is higher than the cast's own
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
L10.CHANNEL = CHANNEL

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

-- ── L10 palette and channel map ─────────────────────────────────────────────────────────────────
-- The keep part above carries the template's palette locals and channel map; L10 reassigns them here (same locals, so
-- the keep part's helpers tint with Steelcoat's colours) and names its own roles below.
CORE = Color3.fromRGB(255, 240, 248) -- white-hot pink-white glint (kit core)
FLAME = Color3.fromRGB(255, 120, 178) -- alpine pink: Neon rims, shock rings, Niagara emissive
ASH = Color3.fromRGB(52, 56, 66) -- gunmetal: alpha haze, dust, outlines (kit dark; not near-black)
GOLD = Color3.fromRGB(84, 100, 120) -- cool steel (r07: neutral greys read lilac under the pink Director tint) -- lit steel (with Reflectance; Studio r01/r02: 206,212,222 and 140,148,164 read white)
SCARLET = Color3.fromRGB(236, 84, 150) -- the Q's pink shock rings
EMBER = Color3.fromRGB(255, 176, 214) -- pale pink glints
ASH_LIGHT = Color3.fromRGB(120, 126, 138) -- brushed steel (plate undersides, rivets)
BURN_DARK = Color3.fromRGB(120, 44, 78) -- rose dark: floor wakes and tracks (no bright floor discs)
TINT = { emissive = FLAME, core = CORE, dark = ASH }
TINT_GOLD = { emissive = GOLD, core = CORE, dark = ASH } -- steel-tinted bakes (crater plates)
TINT_SCARLET = { emissive = SCARLET, core = CORE, dark = ASH }
TINT_FLOOR = { emissive = Color3.fromRGB(120, 44, 78), core = Color3.fromRGB(96, 70, 86), dark = ASH }
SPECIES_EFFECTS = { "SteelSparks", "RingShock", "CraterBurst", "ChromeFlare" } -- L10 Niagara systems (take t01)
local PINK, GUN, CHROME, HOT, ROSE = FLAME, ASH, GOLD, CORE, BURN_DARK
local CHROME_REFL = 0.2 -- Reflectance of chrome parts (the sky and the scene light in the hide)

-- AtlasPetRig marmot (recipe "marmot", cloud v299): groups Body, Head, FaceJaw, EarL, EarR, ForeL, HindL, ForeR, HindR,
-- Tail, Emitter, EmitterL, EmitterR. A rebuilt rig only edits this table.
CHANNEL = table.freeze({
	spine = "Body", head = "Head", jaw = "FaceJaw", earL = "EarL", earR = "EarR", tail = "Tail",
	foreL = "ForeL", foreR = "ForeR", hindL = "HindL", hindR = "HindR",
	emitter = "Emitter", emitterL = "EmitterL", emitterR = "EmitterR",
	legL = "HindL", legR = "HindR", -- the keep part's Bench keys the template's leg channels
})
L10.CHANNEL = CHANNEL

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

-- Rear up on the hind legs (the marmot's sentinel stand), pivoting about the hind feet.
local function rear(motion, deg, w)
	if w > 0.001 then
		motion.rootPivot = motion.rootPivot or Vector3.new(0, -2.4, 2.2)
		motion.root = (motion.root or CFrame.identity) * rot(deg * math.min(w, 1.5), 0, 0)
	end
end

-- Curl into a ball (E, F, Q): spine and head tuck, forelegs and hind legs fold under, the tail wraps over.
local function curl(motion, w)
	pose(motion, "spine", rot(-35, 0, 0), w)
	pose(motion, "head", rot(-55, 0, 0), w)
	pose(motion, "jaw", rot(-10, 0, 0), w)
	pose(motion, "foreL", rot(-75, 0, 0), w)
	pose(motion, "foreR", rot(-75, 0, 0), w)
	pose(motion, "hindL", rot(75, 0, 0), w)
	pose(motion, "hindR", rot(75, 0, 0), w)
	pose(motion, "tail", rot(70, 0, 0), w)
	pose(motion, "earL", rot(0, 0, 25), w)
	pose(motion, "earR", rot(0, 0, -25), w)
	lift(motion, 0.8, w)
end

-- Steel form requests (the material swap is applied after the frame's performances, see applySteel).
local function steelAll(motion, w)
	motion.steel = math.max(motion.steel or 0, w)
end

local function steelPart(motion, channel, w)
	local group = CHANNEL[channel]
	if group and w > 0.001 then
		motion.steelGroups = motion.steelGroups or {}
		motion.steelGroups[group] = math.max(motion.steelGroups[group] or 0, w)
	end
end

-- Forelegs spread (the Bench pose in the keep part, and a brace): yaw outward, raise (roll) degrees.
local function spread(motion, yaw, raise, w)
	pose(motion, "foreR", rot(0, -yaw, raise), w)
	pose(motion, "foreL", rot(0, yaw, -raise), w)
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

-- An own part for this cast, parked and hidden until placed. refl = Reflectance (chrome).
local function ownPart(st, shape, color, material, refl)
	local p = own(st, shape, color, material or Enum.Material.SmoothPlastic, Vector3.one)
	if p then
		p.Reflectance = refl or 0
		p.Transparency = 1
		p.CFrame = PARK
	end
	return p
end

-- An ellipsoid: an own Block with a Sphere SpecialMesh (Ball parts are always round). The mesh is destroyed at End.
local function ellipsoid(st, color, refl, material)
	local p = ownPart(st, "Block", color, material, refl)
	if p then
		local m = Instance.new("SpecialMesh")
		m.Name = "L10Ellipsoid"
		m.MeshType = Enum.MeshType.Sphere
		m.Parent = p
		st.extra = st.extra or {}
		table.insert(st.extra, m)
	end
	return p
end

local function place(p, cf, size, transparency)
	if not p then
		return
	end
	if transparency >= 0.999 then
		p.Transparency = 1
		p.CFrame = PARK
		return
	end
	p.Size = Vector3.new(math.max(0.05, size.X), math.max(0.05, size.Y), math.max(0.05, size.Z))
	p.CFrame = cf
	p.Transparency = transparency
end

local function setMesh(h, cf, size, transparency)
	if not h then
		return
	end
	if transparency >= 0.999 then
		h:SetTransparency(1)
		h:PivotTo(PARK)
		return
	end
	h:SetSize(Vector3.new(math.max(0.05, size.X), math.max(0.05, size.Y), math.max(0.05, size.Z)))
	h:PivotTo(cf)
	h:SetTransparency(transparency)
end

-- A chrome pooled mesh (Reflectance on its energy part; the pool resets it on reuse).
local function chromeMesh(st, name, outlineColor)
	local h = mesh(st, name, { material = Enum.Material.Metal, color = CHROME, outline = outlineColor ~= nil,
		outlineColor = outlineColor, size = Vector3.one, cframe = PARK })
	if h and h.Part then
		h.Part.Reflectance = CHROME_REFL
	end
	return h
end

local function neonMesh(st, name, color)
	return mesh(st, name, { material = Enum.Material.Neon, color = color, outline = false, size = Vector3.one, cframe = PARK })
end

local function hazeMesh(st, name, transparency)
	return mesh(st, name, { material = Enum.Material.Glass, color = GUN, outline = false, transparency = transparency or 0.4,
		size = Vector3.one, cframe = PARK })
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

-- Species Niagara (take t01): sparks at contacts, the ringing shock, the crater, the chrome glint.
local function sparks(st, pos, size, life)
	return sburst(st, "SteelSparks", { at = cameraFacing(pos), size = size, lifetime = life or 0.6, color = TINT })
end

local function ringShock(st, at, size, life, tint)
	return sburst(st, "RingShock", { at = if typeof(at) == "Vector3" then cameraFacing(at) else at, size = size,
		lifetime = life or 0.55, color = tint or TINT })
end

local function craterBurst(st, pos, size, life, tint)
	return sburst(st, "CraterBurst", { at = cameraFacing(pos), size = size, lifetime = life or 1.0, color = tint or TINT_GOLD })
end

local function chromeFlare(st, pos, size, life)
	return sburst(st, "ChromeFlare", { at = cameraFacing(pos), size = size, lifetime = life or 0.45, color = TINT })
end

-- A flat ring on the floor in palette darks (alpha-blended Glass): no bright floor disc.
local function floorRing(st, center, r0, r1, t0, t1, color)
	local h = mesh(st, "RingTorus", { material = Enum.Material.SmoothPlastic, color = color or ROSE, outline = false, transparency = 0.35, -- full2: Glass read as a bright pink floor disc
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
		stamp(st, "floorRing", r * (1 - k))
		h:SetSize(Vector3.new(2 * r, 0.7 * (1 - 0.5 * k), 2 * r))
		h:PivotTo(CFrame.new(center + UP * 0.3))
		h:SetTransparency(0.35 + 0.65 * k ^ 1.4)
		if k >= 1 then
			free(st, h)
			return false
		end
		return true
	end
end

-- Where the cast's caster body is now (the server moves it on E and F), with a fallback.
local function casterPos(st, fallback)
	local root = casterRoot(st)
	return (root and root.Position) or fallback or st.origin or Vector3.zero
end

-- The centre of a steel ball round the caster: the pet's body or the avatar's torso.
local function ballCentre(st, d, fallback)
	local p = casterPos(st, fallback)
	if st.kind == "pet" then
		return p + UP * 0.3
	end
	return p - UP * math.max(0, 3 - d * 0.5) -- the avatar root is ~3 above the floor: the ball sits on the floor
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

-- ── Pet body: visibility and the steel form ──────────────────────────────────────────────────────
-- The rig's parts get LocalTransparencyModifier = 1 while a performance asks for `hidden` (PetController rewrites the
-- root's modifier each frame, so it is re-applied every frame). The steel form lerps each piece's Color toward chrome,
-- raises its Reflectance and switches it to Metal past half way, per group weight (motion.steel for the whole body,
-- motion.steelGroups[group] for one limb), and restores the saved values when no cast asks (and on Stop, through
-- setHidden(model, false), which the keep part's Stop calls for every model in hiddenModels).
local hiddenModels = {} -- model -> true while hidden or steeled
local steelSaved = {} -- model -> { [part] = { Color, Material, Reflectance } }

local function restoreSteel(model)
	local saved = steelSaved[model]
	if not saved then
		return
	end
	steelSaved[model] = nil
	for part, o in saved do
		if part.Parent then
			part.Color = o.Color
			part.Material = o.Material
			part.Reflectance = o.Reflectance
		end
	end
end

local function showBody(model, rig)
	rig = rig or rigOf(model)
	if rig and rig.hidden then
		rig.hidden = false
		for _, part in rig.parts do
			if part.Parent then
				part.LocalTransparencyModifier = 0
			end
		end
	end
end

local function setHidden(model, hidden)
	local rig = rigOf(model)
	if not rig then
		hiddenModels[model] = nil
		steelSaved[model] = nil
		return
	end
	if hidden then
		for _, part in rig.parts do
			part.LocalTransparencyModifier = 1
		end
		rig.hidden = true
		hiddenModels[model] = true
	else
		showBody(model, rig)
		restoreSteel(model)
		hiddenModels[model] = nil
	end
end

local function applySteel(model, motion)
	local w = motion.steel or 0
	local groups = motion.steelGroups
	if w <= 0.001 and not groups then
		restoreSteel(model)
		return
	end
	local rig = rigOf(model)
	if not rig then
		return
	end
	local saved = steelSaved[model]
	if not saved then
		saved = {}
		steelSaved[model] = saved
	end
	hiddenModels[model] = true
	for _, g in rig.groups do
		local gw = math.min(1, math.max(w, (groups and groups[g.name]) or 0))
		for _, part in g.pieces do
			local o = saved[part]
			if gw > 0.001 then
				if not o then
					o = { Color = part.Color, Material = part.Material, Reflectance = part.Reflectance }
					saved[part] = o
				end
				part.Color = o.Color:Lerp(CHROME, 0.35 + 0.65 * gw)
				part.Reflectance = o.Reflectance + (CHROME_REFL - o.Reflectance) * gw
				part.Material = if gw > 0.5 then Enum.Material.Metal else o.Material
			elseif o then
				part.Color = o.Color
				part.Material = o.Material
				part.Reflectance = o.Reflectance
				saved[part] = nil
			end
		end
	end
end

-- After the frame's performances: hide what asked to be hidden, show what no longer does, steel what asks for it.
local function applyHidden(petMotions)
	for model, motion in petMotions do
		if motion.hidden then
			setHidden(model, true)
		end
		applySteel(model, motion)
	end
	for model in hiddenModels do
		local m = petMotions[model]
		if not m or not model.Parent then
			setHidden(model, false)
		elseif not m.hidden then
			showBody(model)
			if not steelSaved[model] then
				hiddenModels[model] = nil
			end
		end
	end
end

-- ── Skinned plan rig (rebuilt L10: Bones on one MeshPart, no Articulation) ─────────────────────────
-- Same path as AbilitySpecies/L07 (S13 / L06 bone path): the motion table the performances write (keyed by CHANNEL's
-- group names) drives the rig's Bones in the model-pivot basis. A do-block keeps the module's top-level locals low.
do
local ROOT_BONES = { "Root", "Body" }
local BONE_MAP = {
	spine = { { "Body", 1 } },
	head = { { "Head", 1 } },
	tail = { { "TailBase", 0.6 } },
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
	local species = model:GetAttribute("SpeciesId") or "L10"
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
	L10.BoneRig = rig -- Studio check: L10.BoneRig.map / .swap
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
applyPose = applyBonePose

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

-- Past half steel the colour map comes off so the whole hide reads as chrome, and goes back with the fur.
local bare = setmetatable({}, { __mode = "k" }) -- part -> { texture, surface }
local function skinMaps(model, on)
	local skin = skins[model]
	if not skin then
		return
	end
	for _, part in skin.parts do
		local o = bare[part]
		if on and not o then
			local sa = part:FindFirstChildWhichIsA("SurfaceAppearance")
			bare[part] = { texture = part.TextureID, surface = sa }
			if sa then
				sa.Parent = nil
			end
			part.TextureID = ""
		elseif not on and o then
			part.TextureID = o.texture
			if o.surface then
				o.surface.Parent = part
			end
			bare[part] = nil
		end
	end
end
local keepRestoreSteel = restoreSteel
restoreSteel = function(model)
	skinMaps(model, false)
	keepRestoreSteel(model)
end
local keepApplySteel = applySteel
applySteel = function(model, motion)
	if not boneRigOf(model) then
		return keepApplySteel(model, motion)
	end
	local w = motion.steel or 0
	for _, v in motion.steelGroups or {} do
		w = math.max(w, v * 0.6) -- one limb turning steel shades the whole hide part way
	end
	motion.steel = w
	keepApplySteel(model, motion)
	if w > 0.001 then
		rigOf(model)
		skinMaps(model, w > 0.5)
	end
end
end


-- The avatar's chrome fist: a chrome shell over the casting hand (the avatar's joints stay the clip's).
local function chromeFist(st)
	if st.kind == "pet" then
		return function() end
	end
	local fist = ownPart(st, "Ball", CHROME, Enum.Material.SmoothPlastic, CHROME_REFL)
	local rim = ownPart(st, "Ball", PINK, Enum.Material.Neon)
	return function(w)
		local _, hand = avatarParts(st.userId)
		local fp = st.footprint
		if hand and fp and (fp.kind == "lane" or fp.kind == "fan" or fp.angle) then
			-- rw10 (law 10): a low hand prop behind a lane's or fan's start edge counts as floor art outside the footprint
			local o, d = frameOf(st)
			if flat(hand.Position - o):Dot(d) < 1.5 then
				w = 0
			end
		end
		if not hand or w <= 0.02 then
			place(fist, PARK, Vector3.one, 1)
			place(rim, PARK, Vector3.one, 1)
			return
		end
		local d = 1.5 + 0.5 * w
		place(fist, hand.CFrame * CFrame.new(0, -hand.Size.Y * 0.3, 0), Vector3.one * d, 0.05 + 0.95 * (1 - w))
		local camera = Workspace.CurrentCamera
		local away = if camera then (hand.Position - camera.CFrame.Position).Unit else UP
		place(rim, hand.CFrame * CFrame.new(0, -hand.Size.Y * 0.3, 0) + away * 0.12, Vector3.one * d * 1.08, 0.2 + 0.8 * (1 - w))
	end
end

-- ── M1 · Steel paws ──────────────────────────────────────────────────────────────────────────────
-- Beats 1 and 2: the punching foreleg flashes to chrome and the hit throws a ringing chrome shock crescent 10 (11) tall
-- (pink Neon body, a white-hot inner edge, a gunmetal Glass haze behind it, two thin echo crescents ringing out behind);
-- beat 1 rings across the fan, beat 2 flies down the short lane as a tilted pair. Finisher: both forelegs chrome, a
-- double punch throws a bell-shock wave 15 tall across the wide fan with the ring at the paws.
-- A crescent standing on its base: CrescentThick/Thin lie flat (X across, Z depth, the pivot at the +Z end); turned
-- +90 degrees about X the depth stands up from the pivot.
local function standCrescent(h, base, dir, width, height, thick, transparency, roll)
	if not h then
		return
	end
	local cf = CFrame.lookAlong(base, dir) * CFrame.Angles(0, 0, rad(roll or 0)) * rot(90, 0, 0)
	setMesh(h, cf, Vector3.new(width, thick, height), transparency)
end

local function punchPerform(st, side, finisher)
	local fist = chromeFist(st)
	st.perform = function(t, motion)
		local load, strike, recover = swingWeights(t, st.windupAt, st.releaseAt, 0.12, 0.25)
		local flash = smooth(window(t, st.windupAt + 0.04, st.releaseAt)) * (1 - smooth(window(t, st.releaseAt + 0.2, st.releaseAt + 0.38)))
		if finisher then
			rear(motion, 28, load)
			pose(motion, "foreL", rot(-40, 0, 10), load)
			pose(motion, "foreR", rot(-40, 0, -10), load)
			rear(motion, 8, strike)
			pose(motion, "foreL", rot(85, -10, 0), strike)
			pose(motion, "foreR", rot(85, 10, 0), strike)
			pose(motion, "spine", rot(-14, 0, 0), strike)
			pose(motion, "head", rot(-12, 0, 0), strike)
			steelPart(motion, "foreL", flash)
			steelPart(motion, "foreR", flash)
			steelPart(motion, "spine", flash * 0.4)
		else
			local leg = if side > 0 then "foreR" else "foreL"
			pose(motion, leg, rot(-35, 0, 0), load)
			pose(motion, "spine", rot(0, side * 18, 0), load)
			pose(motion, leg, rot(80, side * -12, 0), strike)
			pose(motion, "spine", rot(-6, side * -14, 0), strike)
			pose(motion, "head", rot(4, side * -10, 0), load + strike)
			pose(motion, "tail", rot(10, side * 12, 0), strike)
			steelPart(motion, leg, flash)
		end
		pose(motion, "earL", rot(-15, 0, 0), strike)
		pose(motion, "earR", rot(-15, 0, 0), strike)
	end
	addLayer(st, function(t)
		local flash = smooth(window(t, st.windupAt + 0.04, st.releaseAt)) * (1 - smooth(window(t, st.releaseAt + 0.2, st.releaseAt + 0.38)))
		-- full4 (law 10): the chrome fist is a hand-side prop, but low by the fan's apex it reads as floor art outside the
		-- fan; it shows only while the hand is ahead of the apex inside the wedge
		local _, hand = avatarParts(st.userId)
		local o, d = frameOf(st)
		local v = if hand then flat(hand.Position - o) else Vector3.zero
		local inFan = v.Magnitude < 1e-3 or (v:Dot(d) > 1 and v.Unit:Dot(d) > math.cos(rad(((st.footprint and st.footprint.angle) or 120) / 2 - 8)))
		fist(if inFan then flash else 0)
		if t >= st.releaseAt - 0.06 and not st.glinted then
			st.glinted = true
			local src = sourcePoint(st)
			if src then
				chromeFlare(st, src + UP * 0.5, if finisher then 12 else 8, 0.35)
			end
		end
		return t < st.releaseAt + 0.45
	end)
end

local function beatCrescent(st, side, height)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local lane = fp.kind == "lane" or st.beat == 2
	local radius = fp.radius or 21.6
	local half = rad((fp.angle or 120) / 2)
	local length = fp.length or 42.5
	local width = fp.width or 13.6
	local r0 = st.releaseAt
	local at = st.contactAt
	local dur = math.max(0.12, sweepOf(st))
	local s0 = r0 - 0.1 -- the crescent starts 0.1 s before release so the front covers the footprint at contact (law 10)
	punchPerform(st, side, false)
	local pair = {}
	for i = 1, (if lane then 2 else 1) do
		pair[i] = { hot = neonMesh(st, "CrescentThick", PINK), core = neonMesh(st, "CrescentThin", HOT),
			haze = mesh(st, "CrescentThick", { material = Enum.Material.Glass, color = ROSE, outline = false, transparency = 0.6,
			size = Vector3.one, cframe = PARK }) }
	end
	local echoes = {}
	for i = 1, (if st.quality == "Full" then 2 else 1) do
		echoes[i] = mesh(st, "CrescentThin", { material = Enum.Material.Neon, color = PINK, outline = false, transparency = 0.5,
			size = Vector3.one, cframe = PARK })
	end
	local front = mesh(st, "CrescentThin", { material = Enum.Material.SmoothPlastic, color = ROSE, outline = false, size = Vector3.one, cframe = PARK })
	addLayer(st, function(t)
		if t < s0 then
			stamp(st, "pawCharge", window(t, st.windupAt, s0))
			return true
		end
		local fade = window(t, (if lane then at + dur else at) + 0.06, st.tailUntil)
		local grow = easeOut(window(t, s0, s0 + 0.08), 2)
		local h = height * (0.4 + 0.6 * grow) * (1 - 0.3 * fade)
		local dist
		if lane then
			dist = 3 + (length - 6) * smooth(window(t, s0, at + dur))
		else
			dist = 3 + (radius * 0.72 - 3) * easeOut(window(t, s0, at + 0.08), 2)
		end
		for i, c in pair do
			local back = (i - 1) * 3.5
			local d = math.max(2, dist - back)
			local w = if lane then width * 0.95 else math.max(10, 2 * d * math.sin(half) * 0.9)
			local roll = if lane then (if i == 1 then 24 else -24) * side else 0
			local base = origin + dir * d
			standCrescent(c.hot, base, dir, w, h, w * 0.07, fade ^ 1.4, roll)
			standCrescent(c.core, base + dir * 0.4, dir, w * 0.82, h * 0.86, w * 0.02, math.min(1, fade * 1.6), roll)
			standCrescent(c.haze, base - dir * 0.7, dir, w * 1.03, h * 0.96, w * 0.08, 0.6 + 0.4 * fade, roll)
		end
		for i, e in echoes do
			local d = math.max(1.5, dist - 3.5 * i - (if lane then 3.5 else 0))
			local w = if lane then width * 0.8 else math.max(8, 2 * d * math.sin(half) * 0.8)
			standCrescent(e, origin + dir * d, dir, w, h * (0.8 - 0.12 * i), w * 0.02, math.min(1, 0.5 + 0.2 * i + fade))
		end
		stamp(st, "shockCrescent", h * (1 - fade))
		if front then
			-- The damage front on the floor: a low rose-dark crescent out to the footprint edge by contact.
			local fk = window(t, s0, at + (if lane then dur else 0.02))
			local reach = if lane then 3 + (length - 3) * fk else math.max(2, radius * easeOut(fk, 2))
			local chord = if lane then width else 2 * reach * math.sin(half) * 0.55 -- full1: the full chord overshot the fan sides (law 10)
			front:SetSize(Vector3.new(math.max(chord, reach * 0.6), 0.02 * chord, 0.43 * math.max(chord, reach * 0.6)))
			front:PivotTo(CFrame.lookAlong(origin + UP * 0.4 + dir * (if lane then reach - 2 else reach * 0.3), dir))
			front:SetTransparency(0.25 + 0.75 * window(t, at + 0.12, at + 0.3))
		end
		if not st.rang and t >= at then
			st.rang = true
			local p = origin + dir * dist + UP * h * 0.5
			cue("SteelPunch", st, p)
			ringShock(st, p, h * 2.2, 0.5)
			sparks(st, origin + dir * math.max(2, dist - 1) + UP * 1.5, 12, 0.5)
		end
		return t < st.tailUntil
	end)
end

-- Rework r1 (lead): the finisher's hero is the shoulder-barge gong wave, an opaque steel ring standing ACROSS the strike
-- direction (its axis turned 35 degrees off the strike so the follow camera sees an ellipse, never a dome over the caster
-- or an end-on bullseye): a riveted steel band with a pink Neon inner band and a white-hot core ring, a gunmetal-pink dark
-- band behind it, rolling out from the paws across the fan and growing 6 -> 15 tall, two thin pink ringing echoes peeling
-- off behind it. Floor art is gunmetal-pink, inside the footprint, never black.
local GUNPINK = Color3.fromRGB(92, 56, 78)
local TINT_GUNPINK = { emissive = Color3.fromRGB(120, 44, 78), core = Color3.fromRGB(110, 78, 96), dark = Color3.fromRGB(92, 56, 78) }

local function finisherBell(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local radius = fp.radius or 32
	local half = rad((fp.angle or 140) / 2)
	local r0 = st.releaseAt
	local at = st.contactAt
	local s0 = r0 - 0.1
	local height = 16.5 -- rw02: 15 gave cover 0.18 under the finisher 0.20
	local full = st.quality == "Full"
	punchPerform(st, 0, true)
	local gong = chromeMesh(st, "RingTorus", nil)
	local band = neonMesh(st, "RingTorus", PINK)
	local core = neonMesh(st, "RingTorus", HOT)
	local dark = mesh(st, "RingTorus", { material = Enum.Material.SmoothPlastic, color = GUNPINK, outline = false, size = Vector3.one, cframe = PARK })
	local echoes = {}
	for i = 1, (if full then 2 else 1) do
		echoes[i] = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = PINK, outline = false, transparency = 0.45, size = Vector3.one, cframe = PARK })
	end
	local front = mesh(st, "CrescentThick", { material = Enum.Material.SmoothPlastic, color = GUNPINK, outline = false, size = Vector3.one, cframe = PARK })
	local axis = CFrame.Angles(0, rad(35), 0):VectorToWorldSpace(dir)
	local function ring(h, centre, d, thick, transparency)
		if h then
			setMesh(h, CFrame.lookAlong(centre, axis) * rot(90, 0, 0), Vector3.new(d, thick, d), transparency)
		end
	end
	addLayer(st, function(t)
		if t < s0 then
			stamp(st, "bellCharge", window(t, st.windupAt, s0))
			return true
		end
		local fade = window(t, at + 0.12, st.tailUntil)
		local grow = easeOut(window(t, s0, at), 2)
		local dist = 3 + (radius * 0.5 - 3) * easeOut(window(t, s0, at + 0.12), 2)
		local d = height * (0.4 + 0.6 * grow) * (1 - 0.3 * fade)
		local camera = Workspace.CurrentCamera
		local base = origin + dir * dist
		local centre = base + UP * (d * 0.5)
		local away = if camera then (centre - camera.CFrame.Position).Unit else dir
		local wob = math.sin((t - s0) * 26) * 0.04 * (1 - fade)
		ring(gong, centre, d * (1 + wob), d * 0.16, fade ^ 1.3)
		ring(band, centre - away * 0.15, d * 0.86 * (1 + wob), d * 0.1, math.min(1, 0.05 + fade * 1.3))
		ring(core, centre - away * 0.3, d * 0.75 * (1 + wob), d * 0.06, math.min(1, 0.1 + fade * 1.6))
		ring(dark, centre + away * 0.6, d * 1.08, d * 0.1, math.min(1, 0.15 + fade))
		for i, e in echoes do
			local ed = math.max(2, dist - 3.2 * i)
			local ee = d * (0.85 - 0.12 * i)
			ring(e, origin + dir * ed + UP * (ee * 0.5), ee, ee * 0.05, math.min(1, 0.45 + 0.15 * i + fade))
		end
		stamp(st, "gongWave", d * (1 - fade))
		if front then
			local fk = window(t, s0, at + 0.02)
			local r = math.max(2, radius * easeOut(fk, 2))
			local chord = 2 * r * math.sin(half)
			front:SetSize(Vector3.new(1, 0.03, 0.43) * math.max(chord, r * 1.1))
			front:PivotTo(CFrame.lookAlong(origin + UP * 0.5 - dir * r * 0.35, dir))
			front:SetTransparency(0.3 + 0.7 * window(t, at + 0.12, at + 0.3))
			stamp(st, "bellFront", r * (1 - fk))
		end
		if not st.rang and t >= at then
			st.rang = true
			cue("SteelBell", st, base)
			ringShock(st, CFrame.lookAlong(centre, axis), 26, 0.55)
			sparks(st, base + UP * 2, 18, 0.6)
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(origin + dir * radius * 0.4 + UP * 0.3), size = radius * 0.8, lifetime = 0.6, color = TINT_GUNPINK })
		end
		return t < st.tailUntil
	end)
	addLayer(st, floorRing(st, origin + dir * 8, 3, radius * 0.45, at, at + 0.6, GUNPINK))
end

function Moves.M1(st)
	if st.finisher or st.beat == 3 then
		finisherBell(st)
	elseif st.beat == 2 then
		beatCrescent(st, 1, 11)
	else
		beatCrescent(st, -1, 10)
	end
end

-- ── E · Cannonball (LEAP, D-M at the landing) ────────────────────────────────────────────────────
-- It curls on the ground, leaps (the server Leap: 30 up, 0.75 s, landing on release), turns to solid steel at the apex
-- (a chrome glint and the body's steel form; a chrome ball 9 across closes round it) and drops with a pink-and-white drop
-- column 30 tall trailing above it. At contact: a gunmetal crater rim, a white flash at the ball, 14 torn steel plates
-- thrown up and out to 24 studs and falling back, and the crater burst. Tier 2 second set piece: the ball rebounds and
-- rings (two upright ringing shocks and sparks), then turns back to fur.
function Moves.E(st)
	local fp = st.footprint or {}
	local land = typeof(fp.origin) == "Vector3" and fp.origin or (st.origin or Vector3.zero)
	local start = typeof(st.origin) == "Vector3" and st.origin or land
	local radius = fp.radius or 22
	local reduced = st.quality == "Reduced"
	local w0, r0 = st.windupAt, st.releaseAt
	local at = st.contactAt
	local takeoff = r0 - 0.75
	local apexAt = r0 - 0.375
	local unsteelAt = r0 + 0.55
	local D = 9
	local ball = chromeMesh(st, "SphereHex", GUN)
	local seam = neonMesh(st, "RingTorus", HOT) -- r03: white-hot seam (brightest pixels on the ball)
	local column = neonMesh(st, "BeamCylinder", PINK)
	local columnCore = neonMesh(st, "BeamCylinder", HOT)
	local columnHaze = hazeMesh(st, "BeamCylinder", 0.45)
	local rimMesh = mesh(st, "CraterRim", { material = Enum.Material.SmoothPlastic, color = GUN, outline = false, size = Vector3.one, cframe = PARK })
	local plates = {}
	for i = 1, (if reduced then 6 else 14) do
		local az = (i - 0.5) / (if reduced then 6 else 14) * 2 * math.pi + 0.2
		plates[i] = { h = chromeMesh(st, "BrickPlate", PINK), az = az, spd = 0.85 + 0.3 * hash(i * 3.1), spin = (hash(i * 1.7) - 0.5) * 900 }
	end
	local light = castLight(st, PINK, 26)
	local apexPos = nil
	st.perform = function(t, motion)
		local crouch = smooth(window(t, w0, takeoff))
		local air = smooth(window(t, takeoff, takeoff + 0.15))
		local uncurl = smooth(window(t, unsteelAt, st.tailUntil - 0.2))
		curl(motion, math.max(crouch * 0.6, air) * (1 - uncurl))
		pose(motion, "hindL", rot(-30, 0, 0), crouch * (1 - air))
		pose(motion, "hindR", rot(-30, 0, 0), crouch * (1 - air))
		local steelW = smooth(window(t, apexAt - 0.15, apexAt)) * (1 - smooth(window(t, unsteelAt, unsteelAt + 0.3)))
		steelAll(motion, steelW)
		if st.kind == "pet" and t > at then
			local hop = math.sin(math.pi * clamp01((t - at - 0.08) / 0.42))
			lift(motion, 3 * hop, if t < at + 0.5 then 1 else 0)
		end
	end
	local fist = chromeFist(st)
	addLayer(st, function(t)
		local steelW = smooth(window(t, apexAt - 0.15, apexAt)) * (1 - smooth(window(t, unsteelAt, unsteelAt + 0.3)))
		fist(math.max(steelW, smooth(window(t, w0, takeoff)) * 0.6))
		local hop = if st.kind == "pet" and t > at then 3 * math.sin(math.pi * clamp01((t - at - 0.08) / 0.42)) else 0
		local centre = ballCentre(st, D, start) + UP * hop
		if t >= apexAt - 0.05 and not apexPos then
			apexPos = centre
			cue("SteelTurn", st, centre)
			chromeFlare(st, centre, 16, 0.45)
		end
		-- The ball: closes round the caster at the apex, holds through the landing and rebound, opens as it turns back.
		local close = easeOut(window(t, apexAt - 0.12, apexAt + 0.05), 2)
		local open = window(t, unsteelAt, unsteelAt + 0.3)
		local shown = close * (1 - open)
		if ball then
			if shown > 0.02 then
				local spinA = (t - apexAt) * 9
				local cf = CFrame.new(centre) * CFrame.fromAxisAngle(rightOf(st.direction), spinA * (1 - window(t, at, at + 0.4)))
				setMesh(ball, cf, Vector3.one * D * (0.6 + 0.4 * close) * (1 + 0.15 * open), 1 - shown)
			else
				setMesh(ball, PARK, Vector3.one, 1)
			end
		end
		if seam then
			setMesh(seam, CFrame.new(centre) * CFrame.fromAxisAngle(st.direction, rad(70)), Vector3.new(D * 1.02, D * 0.104, D * 1.02), if shown > 0.02 then 0.15 + 0.85 * (1 - shown) else 1)
		end
		stamp(st, "steelBall", D * shown)
		-- The drop column: from the apex down to the ball while it falls, then it thins out over 0.3 s.
		if apexPos and t < at + 0.35 then
			local top = apexPos + UP * 2
			local bottom = if t < at then centre + UP * (D * 0.5) else land + UP * 1
			local len = math.max(0.1, top.Y - bottom.Y)
			local thin = window(t, at, at + 0.35)
			local base = Vector3.new(bottom.X, bottom.Y, bottom.Z)
			setMesh(column, CFrame.new(base), Vector3.new(0.12825 * 26 * (1 - 0.6 * thin), len, 0.1284 * 26 * (1 - 0.6 * thin)), 0.2 + 0.8 * thin)
			setMesh(columnCore, CFrame.new(base), Vector3.new(0.12825 * 10 * (1 - thin), len * 0.98, 0.1284 * 10 * (1 - thin)), 0.05 + 0.95 * thin)
			setMesh(columnHaze, CFrame.new(base + towardCamera(base) * -1.2), Vector3.new(0.12825 * 40, len * 1.02, 0.1284 * 40), 0.45 + 0.55 * thin)
			stamp(st, "dropColumn", len * (1 - thin))
		else
			setMesh(column, PARK, Vector3.one, 1)
			setMesh(columnCore, PARK, Vector3.one, 1)
			setMesh(columnHaze, PARK, Vector3.one, 1)
		end
		if t < at then
			moveLight(light, centre + UP * 3, 1.2 * close)
			return true
		end
		if not st.landed then
			st.landed = true
			cue("CannonballLand", st, land)
			craterBurst(st, land + UP * 4, 50, 1.1)
			burst(st, "Impact", "ImpactFlash", { at = cameraFacing(land + UP * 3), size = 14, lifetime = 0.22, color = TINT })
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(land + UP * 0.3), size = radius * 2, lifetime = 0.6, color = TINT_FLOOR })
		end
		-- The crater rim and the thrown plates.
		local ck = easeOut(window(t, at, at + 0.12), 2)
		local cfade = window(t, st.tailUntil - 0.5, st.tailUntil)
		if rimMesh then
			setMesh(rimMesh, CFrame.new(land + UP * 0.2), Vector3.new(1, 0.22951, 0.96825) * (radius * 1.8) * ck, 0.05 + 0.95 * cfade)
		end
		stamp(st, "crater", radius * ck * (1 - cfade))
		local camDir = towardCamera(land)
		local tallest = 0
		for i, p in plates do
			local k = clamp01((t - at) / (0.9 * p.spd))
			local out = Vector3.new(math.cos(p.az), 0, math.sin(p.az))
			local nearCam = out:Dot(camDir) > 0.45 -- r03: thrown plates near the camera filled the frame top
			local r = 4 + (radius * 0.55) * easeOut(k, 1.6)
			local y = 4 * 26 * k * (1 - k) * p.spd -- up to 26 at k = 0.5, back on the floor at k = 1
			local fall = window(k, 0.85, 1)
			local pos = land + out * r + UP * (1 + y)
			tallest = math.max(tallest, y + 2.5)
			local cf = CFrame.lookAlong(pos, out) * CFrame.Angles(rad(p.spin * (t - at)), rad(p.az * 40), 0)
			if nearCam then
				setMesh(p.h, PARK, Vector3.one, 1)
			else
				setMesh(p.h, cf, Vector3.new(4.5, 0.9, 5.5), if k >= 1 then 0.05 + 0.95 * cfade else 0.05 * fall)
			end
		end
		stamp(st, "thrownPlates", tallest * (1 - cfade))
		-- The rebound rings (Tier 2 second set piece).
		if not st.rebound and t >= at + 0.5 then
			st.rebound = true
			cue("CannonballRing", st, centre)
			ringShock(st, CFrame.lookAlong(centre, rightOf(st.direction)), 22, 0.6)
			ringShock(st, centre + UP * 1, 30, 0.7, TINT_SCARLET)
			sparks(st, centre - UP * (D * 0.45), 14, 0.6)
		end
		moveLight(light, centre + UP * 4, 1.4 * (1 - window(t, at + 0.2, at + 0.7)))
		return t < st.tailUntil
	end)
	addLayer(st, floorRing(st, land, 4, radius * 0.95, at, at + 1.0, GUN))
end

-- ── F · Fastball (RUSH, L-L x0.85 sweeping 0.45) ─────────────────────────────────────────────────
-- A giant spectral hand 16 long (pale pink Glass with a pink rim hull) reaches down from high on the caster's right,
-- closes on the curled steel ball and throws it sidearm down the lane on release; the ball (chrome, 7 across) rides the
-- caster's dash at the sweep front behind a white-hot bow shock crescent 9 tall with pink shock crescents peeling behind
-- it, sparks grinding off its underside, and a rose-dark skid line behind the front. At the lane end it rings and opens.
function Moves.F(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local length = fp.length or 80.75
	local width = fp.width or 22.1
	local reduced = st.quality == "Reduced"
	local w0, r0 = st.windupAt, st.releaseAt
	local at = st.contactAt
	local dur = math.max(0.1, sweepOf(st))
	local endAt = at + dur
	local start = typeof(st.origin) == "Vector3" and st.origin or origin
	local D = 8.5 -- full1: a 7-stud ball counted as floor art past the lane end (law 10); the ball is a standing hero
	-- Rework r1 (lead): the giant hand is an opaque steel glove with readable fingers (four and a thumb) and a pink rim,
	-- palm down on top of the curled ball, fingers wrapped over its far side; at the throw it flicks forward and the
	-- fingers open. Pieces: cuff, palm, four two-joint fingers, a two-joint thumb; each with a pink Neon rim copy pushed
	-- away from the camera (Reduced: palm and cuff rims only).
	local glove = {}
	local function piece(name, rim)
		glove[name] = { p = ownPart(st, "Block", Color3.fromRGB(132, 148, 172), Enum.Material.Metal, 0.3), -- rw06: CHROME read navy
			rim = if rim then ownPart(st, "Block", PINK, Enum.Material.Neon) else nil }
	end
	piece("cuff", true)
	piece("palm", true)
	for f = 1, 4 do
		piece("f" .. f .. "a", not reduced)
		piece("f" .. f .. "b", not reduced)
	end
	piece("t1", not reduced)
	piece("t2", not reduced)
	local FINGER_X = { -2.9, -1.0, 1.0, 2.9 } -- rw06: spread with gaps so four fingers read from behind
	local FINGER_L = { 0.82, 1, 0.95, 0.78 }
	local function glovePlace(name, cf, size, transparency, away)
		local g = glove[name]
		if not g then
			return
		end
		place(g.p, cf, size, transparency)
		if g.rim then
			place(g.rim, cf + away * 0.2, size * 1.05, if transparency >= 0.999 then 1 else math.max(transparency, 0.1))
		end
	end
	-- wrist position, finger direction y, back-of-hand normal z, curl 0 (open) .. 1 (gripped)
	local function poseGlove(wrist, y, z, curl, transparency, camPos)
		local x = y:Cross(z).Unit
		local away = (wrist - camPos)
		away = if away.Magnitude > 1e-3 then away.Unit else y
		local palmL, palmW, palmT = 6.4, 6.4, 1.9 -- rw07: cover 0.41 over F's 0.3; still 15 tall
		glovePlace("palm", CFrame.fromMatrix(wrist + y * (palmL * 0.5), x, y, z), Vector3.new(palmW, palmL, palmT), transparency, away)
		local elbow = wrist - y * 1.0 + z * 3 + UP * 2
		local seg = wrist - elbow
		glovePlace("cuff", alongFrame((wrist + elbow) * 0.5, seg, z), Vector3.new(palmW * 0.78, seg.Magnitude + 1, palmT * 1.7), transparency, away)
		for f = 1, 4 do
			local L = FINGER_L[f]
			local splay = rad((f - 2.5) * 11)
			local yf = (y * math.cos(splay) + x * math.sin(splay)).Unit
			local base = wrist + y * palmL + x * FINGER_X[f] * 1.1
			local a1, a2 = rad(80 * curl + 8), rad(70 * curl + 6)
			local d1 = yf * math.cos(a1) - z * math.sin(a1)
			local d2 = yf * math.cos(a1 + a2) - z * math.sin(a1 + a2)
			local l1, l2 = 3.8 * L, 3.1 * L
			glovePlace("f" .. f .. "a", alongFrame(base + d1 * (l1 * 0.5), d1, z), Vector3.new(1.25, l1 + 0.4, 1.35), transparency, away)
			local mid = base + d1 * l1
			glovePlace("f" .. f .. "b", alongFrame(mid + d2 * (l2 * 0.5), d2, z), Vector3.new(1.1, l2 + 0.3, 1.2), transparency, away)
		end
		local tb = wrist + y * 1.8 + x * (palmW * 0.5 + 0.3)
		local t1 = (y * 0.55 + x * (0.75 - 0.35 * curl) - z * (0.25 + 0.45 * curl)).Unit
		local t2 = (t1 + (y * 0.3 - x * 0.4 - z * 0.6) * curl).Unit
		glovePlace("t1", alongFrame(tb + t1 * 1.6, t1, z), Vector3.new(1.6, 3.4, 1.6), transparency, away)
		glovePlace("t2", alongFrame(tb + t1 * 3.2 + t2 * 1.4, t2, z), Vector3.new(1.4, 3.0, 1.4), transparency, away)
	end
	local ball = chromeMesh(st, "SphereHex", GUN)
	local bow = neonMesh(st, "CrescentThick", EMBER)
	local bowHaze = nil -- rw03: the gunmetal Glass bow haze read as a green see-through dome round the ball (dropped)
	local wakes = {}
	for i = 1, (if reduced then 1 else 3) do
		wakes[i] = mesh(st, "CrescentThin", { material = Enum.Material.Neon, color = PINK, outline = false, transparency = 0.3, size = Vector3.one, cframe = PARK })
	end
	local segs = if reduced then 4 else 8
	local skid = {}
	for i = 1, segs do
		skid[i] = ownPart(st, "Block", ROSE, Enum.Material.SmoothPlastic)
	end
	local lastSpark = 0
	local ended = false
	st.perform = function(t, motion)
		local gather = smooth(window(t, w0, r0 - 0.12))
		local open = smooth(window(t, endAt + 0.05, endAt + 0.35))
		curl(motion, gather * (1 - open))
		steelAll(motion, smooth(window(t, r0 - 0.2, r0 - 0.08)) * (1 - open))
		lift(motion, 2.5, gather * (1 - smooth(window(t, r0, r0 + 0.08))))
	end
	local fist = chromeFist(st)
	addLayer(st, function(t)
		fist(smooth(window(t, w0, r0 - 0.1)) * (1 - window(t, endAt + 0.05, endAt + 0.3)))
		local centre = ballCentre(st, D, start)
		-- The glove: drops onto the ball from above with the fingers open, closes round it, lifts it, flicks forward
		-- through the throw (the fingers open on release) and fades on the follow-through. It rides with the ball (r05).
		local appear = easeOut(window(t, w0, w0 + 0.18), 2)
		-- rw11/rw12: the caster dashes the whole lane at contact (the edge trial found the glove riding to the lane end, 12
		-- past it; rw13: still over at at + 0.08), so the glove flicks the ball away just before contact and is gone as the
		-- dash lands; its anchor freezes at `at`
		local grip = smooth(window(t, w0 + 0.1, r0 - 0.1))
		local swing = smooth(window(t, at - 0.18, at))
		local gone = window(t, at - 0.03, at + 0.05)
		if t < at or not st.gloveAnchor then
			st.gloveAnchor = centre
		end
		local anchor = st.gloveAnchor
		local R = D * 0.5
		-- Rework r1 (rw01): palm-down on top, the fingers hid behind the ball; now the glove stands at the ball's right
		-- rear with its back to the camera, fingers rising and curling over the ball, and flicks forward on the throw.
		local tilt = rad(8 + 70 * swing)
		local y = (UP * math.cos(tilt) + dir * math.sin(tilt)).Unit
		local z0 = (right * 0.75 - dir * 0.65).Unit
		local z = (z0 - y * z0:Dot(y)).Unit
		-- full4/rw09 (law 10): lifted 6 so no glove piece lies flat by the floor, and 5 forward so it stays over the lane
		local palmC = anchor + z * (R + 1.9) + UP * (6 + 6 * (1 - appear)) + dir * (5 + 4 * swing)
		local wrist = palmC - y * 3.2
		local camera = Workspace.CurrentCamera
		local camPos = if camera then camera.CFrame.Position else wrist - dir * 20
		local nearCam = flat(wrist - camPos).Magnitude < 10
		if nearCam or gone >= 1 or appear <= 0.01 then
			for _, g in glove do
				place(g.p, PARK, Vector3.one, 1)
				place(g.rim, PARK, Vector3.one, 1)
			end
		else
			local curl = math.max(0.08, 0.35 * grip * (1 - smooth(window(t, at - 0.08, at))))
			poseGlove(wrist, y, z, curl, math.max(1 - appear, gone) ^ 1.5, camPos)
		end
		local handLen = 14.8
		stamp(st, "spectralHand", handLen * appear * (1 - gone))
		if not st.grabbed and t >= r0 - 0.12 then
			st.grabbed = true
			cue("HandGrab", st, centre)
			chromeFlare(st, centre + UP * 1, 7, 0.3) -- Rework r1: a small glint, so the glove frame wins the held peak
		end
		-- The ball round the caster from the grab until it opens at the lane end; it spins forward as it rolls.
		local close = easeOut(window(t, r0 - 0.2, r0 - 0.08), 2)
		local open = window(t, endAt + 0.05, endAt + 0.3)
		local shown = close * (1 - open)
		local rollA = (t - at) * 18
		setMesh(ball, CFrame.new(centre) * CFrame.fromAxisAngle(right, -math.max(0, rollA)), Vector3.one * D * (0.6 + 0.4 * close), if shown > 0.02 then 1 - shown else 1)
		stamp(st, "fastball", D * shown)
		-- The bow shock at the sweep front and the pink wakes peeling behind it.
		local sk = window(t, at, endAt)
		local frontAlong = 2 + (length - 2) * sk
		local front = origin + dir * frontAlong
		local bowFade = window(t, endAt, endAt + 0.2)
		if t >= r0 - 0.02 and bowFade < 1 then
			local w = width * 0.9
			-- rw05: a 9-tall white bow by the trailing camera out-covered the glove frame; smaller and pink-white
			standCrescent(bow, front, dir, w * 0.55, 6 * (0.6 + 0.4 * close), w * 0.04, 0.35 + 0.65 * bowFade)
			standCrescent(bowHaze, front - dir * 1.5, dir, w * 0.74, 9.5, w * 0.07, 0.75 + 0.25 * bowFade)
			for i, h in wakes do
				local d = frontAlong - 5 * i
				if d < 10 then -- Studio r01: wakes near the caster filled the camera
					setMesh(h, PARK, Vector3.one, 1)
				else
					standCrescent(h, origin + dir * d, dir, w * (0.6 - 0.08 * i), 8 - 1.5 * i, w * 0.02, math.min(1, 0.3 + 0.15 * i + bowFade), (if i % 2 == 0 then 18 else -18))
				end
			end
			stamp(st, "bowShock", 9 * (1 - bowFade))
		else
			setMesh(bow, PARK, Vector3.one, 1)
			setMesh(bowHaze, PARK, Vector3.one, 1)
			for _, h in wakes do
				setMesh(h, PARK, Vector3.one, 1)
			end
		end
		-- The skid line: rose-dark floor segments behind the front.
		local out = window(t, st.tailUntil - 0.4, st.tailUntil)
		for i, seg in skid do
			local s0 = (i - 1) / segs * length
			local segLen = math.clamp(frontAlong - s0, 0, length / segs)
			if seg and t >= at and segLen > 0.2 then
				seg.Size = Vector3.new(3.4 * (1 - 0.4 * out), 0.2, segLen)
				seg.CFrame = CFrame.lookAlong(origin + dir * (s0 + segLen * 0.5) + UP * 0.12, dir)
				seg.Transparency = 0.15 + 0.85 * out
			elseif seg then
				seg.Transparency = 1
			end
		end
		if t >= at and t < endAt and t - lastSpark > (if reduced then 0.14 else 0.07) then
			lastSpark = t
			sparks(st, centre - UP * (D * 0.4), 10, 0.45)
		end
		if t >= at and not st.thrown then
			st.thrown = true
			cue("Fastball", st, centre)
			burst(st, "Impact", "SpeedCone", { at = CFrame.lookAlong(origin + UP * 3 + dir * 10, dir), size = 14, lifetime = 0.4, direction = dir })
		end
		if t >= endAt and not ended then
			ended = true
			cue("FastballEnd", st, centre)
			ringShock(st, centre + UP * 1, 18, 0.5) -- rw14: a 26 end ring out-covered the glove frame by 0.006
			burst(st, "Impact", "SkidDust", { at = CFrame.lookAlong(centre - UP * 2.5, dir), size = 18, lifetime = 0.7, color = TINT_FLOOR })
		end
		return t < st.tailUntil
	end)
end

-- ── R · Unmovable (NOVA, D-S) ────────────────────────────────────────────────────────────────────
-- It plants and goes full steel (the whole body chrome, a glint). On the change a crown of 12 upright riveted chrome
-- plates 16 tall bursts up round it out to the disc edge, a thin pink shock band 16 tall racing out through them; the
-- plates hold as the Guard construct (a ringing shock off them every half second: attacks bounce off) and sink. The
-- camera-side plates are culled so nothing opaque stands between the camera and the caster.
function Moves.R(st)
	local fp = st.footprint or {}
	local centre = typeof(fp.origin) == "Vector3" and fp.origin or (st.origin or Vector3.zero)
	local radius = fp.radius or 16
	local reduced = st.quality == "Reduced"
	local w0, r0 = st.windupAt, st.releaseAt
	local at = st.contactAt
	-- Rework r1 (lead): the steel collar of plates read as a small standing panel fan (batch 4 S24/S31/L16 return); it is
	-- dropped. The two crossed ringing hoops and the chrome body carry R.
	local hoops = {}
	for i = 1, 2 do
		hoops[i] = { h = mesh(st, "RingTorus", { material = Enum.Material.SmoothPlastic, color = SCARLET, outline = false, size = Vector3.one,
			cframe = PARK }), core = if reduced then nil else neonMesh(st, "RingTorus", HOT),
			yaw = if i == 1 then 45 else -45, lag = (i - 1) * 0.05 }
	end
	local light = castLight(st, Color3.fromRGB(220, 226, 240), 22) -- full2: a pink light turned the floor magenta
	local lastRing = 0
	st.perform = function(t, motion)
		local plant = smooth(window(t, w0, r0 - 0.1))
		local hold = 1 - smooth(window(t, st.tailUntil - 0.35, st.tailUntil))
		pose(motion, "hindL", rot(0, 0, -18), plant * hold)
		pose(motion, "hindR", rot(0, 0, 18), plant * hold)
		pose(motion, "foreL", rot(10, 0, -14), plant * hold)
		pose(motion, "foreR", rot(10, 0, 14), plant * hold)
		pose(motion, "spine", rot(-6, 0, 0), plant * hold)
		pose(motion, "head", rot(18, 0, 0), plant * hold)
		pose(motion, "tail", rot(-25, 0, 0), plant * hold)
		lift(motion, -0.5, plant * hold)
		local shudder = math.sin((t - r0) * 70) * (1 - window(t, r0, r0 + 0.3))
		pose(motion, "spine", rot(0, 0, 3 * shudder), if t > r0 then 1 else 0)
		steelAll(motion, smooth(window(t, r0 - 0.12, r0)) * hold)
	end
	local fist = chromeFist(st)
	addLayer(st, function(t)
		fist(smooth(window(t, r0 - 0.12, r0)) * (1 - window(t, st.tailUntil - 0.35, st.tailUntil)))
		if t >= r0 - 0.08 and not st.changed then
			st.changed = true
			local body = casterPos(st, centre)
			cue("SteelChange", st, body)
			chromeFlare(st, body + UP * 2, 18, 0.5)
		end
		if t < r0 - 0.05 then
			stamp(st, "plant", window(t, w0, r0))
			return true
		end
		local rise = easeOut(window(t, r0 - 0.05, at + 0.12), 2.2)
		local sink = smooth(window(t, st.tailUntil - 0.4, st.tailUntil))
		local camDir = towardCamera(centre)
		-- The shock ring 16 tall: two upright ringing hoops crossed round the steel marmot (45 degrees off the view axis so
		-- they read as ellipses), standing on the floor, wobbling as they ring; they hold with the guard and sink.
		local ringTop = 0
		local camYaw = math.atan2(camDir.X, camDir.Z)
		for _, hp in hoops do
			local bk = easeOut(window(t, r0 + hp.lag, at + 0.2 + hp.lag), 2)
			if bk <= 0.001 or sink >= 0.98 then
				setMesh(hp.h, PARK, Vector3.one, 1)
				setMesh(hp.core, PARK, Vector3.one, 1)
			else
				local d = (5 + 12.5 * bk) * (1 - 0.6 * sink)
				local wob = math.sin((t - r0) * 18 + hp.yaw) * 6 * (1 - window(t, at, at + 0.8))
				local cf = CFrame.new(centre + UP * (d * 0.5)) * CFrame.Angles(0, camYaw + rad(hp.yaw + wob), 0) * rot(90, 0, 0)
				local ring = 1 - window(t, at + 0.15, at + 0.5) * 0.45
				setMesh(hp.h, cf, Vector3.new(d, d * 0.07, d), (1 - ring) + 0.05)
				setMesh(hp.core, cf, Vector3.new(d * 0.975, d * 0.018, d * 0.975), math.min(1, 0.1 + (1 - ring) * 1.6 + sink))
				ringTop = math.max(ringTop, d)
			end
		end
		stamp(st, "shockRings", ringTop)
		if t >= at and not st.ringed then
			st.ringed = true
			cue("SteelRing", st, centre)
			ringShock(st, CFrame.new(centre + UP * 8) * CFrame.Angles(rad(-70), 0, 0), radius * 2.4, 0.6)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(centre + UP * 0.3), size = radius * 2, lifetime = 0.55, color = TINT_FLOOR })
			local nSpark = if reduced then 2 else 4
			for i = 1, nSpark do
				local az = (i - 0.5) / nSpark * 2 * math.pi + 0.4
				local radial = Vector3.new(math.cos(az), 0, math.sin(az))
				sparks(st, centre + radial * radius * 0.9 + UP * 1.5, 10, 0.5)
			end
		end
		-- Guard: a ringing shock off the crown every half second while it holds (attacks bounce off).
		if t > at + 0.3 and t < st.tailUntil - 0.4 and t - lastRing > 0.5 then
			lastRing = t
			ringShock(st, casterPos(st, centre) + UP * 3, 14, 0.45, TINT_SCARLET)
		end
		moveLight(light, centre + UP * 8, 1.2 * rise * (1 - sink))
		return t < st.tailUntil
	end)
	addLayer(st, floorRing(st, centre, 4, radius, at, st.tailUntil, ROSE))
end

-- ── Q set piece: a gunmetal grade, one per client (shared SkySetPiece arbiter) ──────────────────────
local SkySetPiece = optional(controllers, "SkySetPiece")
local ashSky = nil

local function acquireSky(st, center)
	if not SkySetPiece then
		return nil
	end
	if ashSky and not ashSky.done then
		if st.tailUntil > ashSky.untilAt then
			ashSky.untilAt = st.tailUntil
		end
		return ashSky
	end
	local sk = { center = center, startAt = st.windupAt + 0.3, fullAt = st.windupAt + 1.0, untilAt = st.tailUntil,
		reduced = st.quality == "Reduced" }
	local piece = SkySetPiece.Push("L10")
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

-- Gunmetal grade (the Q's dark value layer with its dust and haze): the world cools and darkens a step toward
-- gunmetal blue-grey so the mirror chrome and the alpine-pink rims and rings carry the frame. Tier 2: no sky change.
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
	local a = sk.atmo
	sk.piece:Set({
		-- r10: a 206,212,228 tint capped whites at 0.81 and greyed the Q's white core; a light cool grade keeps it white
		ColorCorrection = { Saturation = -0.18 * amount, Brightness = (if sk.reduced then -0.03 else -0.05) * amount,
			Contrast = 0.2 * amount, TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(240, 244, 252), amount) },
		Atmosphere = a and {
			Color = a.Color:Lerp(Color3.fromRGB(120, 128, 146), amount),
			Decay = a.Decay:Lerp(Color3.fromRGB(56, 60, 74), amount),
			Haze = a.Haze + (1.8 - a.Haze) * amount,
			Glare = a.Glare + (0 - a.Glare) * amount,
			Density = a.Density + (math.max(a.Density, 0.3) - a.Density) * amount,
		} or nil,
	})
end

-- Q · Juggernaut of steel (COLOSSUS, MULTI at the target). See the PROGRESS Decisions for the timeline: steel plates
-- grow over the caster; the colossus (a solid chrome marmot, ear tips 40 over the floor, raised paws 45+) rises behind
-- the target three-quarter toward the camera, the field reflected in its lower hide; it whistles (part 1: the D-XL push
-- ring sweeps out, an upright pink ring hoop over its head), slams left, right and both (parts 2-4 at their discs), curls
-- into a chrome ball 35 across that rolls the 26-stud circle through parts 5-12 (each disc is where the ball is), and
-- rolls back to the caster shrinking. Built from own parts (ellipsoids) and pooled plates: no 122-part body clone.
local Q_H = 46 -- studs: the colossus' frame height (ear tips ~40.7, paws overhead ~45)
local Q_AHEAD = 98 -- studs: Rework r2: the colossus sits this far ahead of the caster so feet to ear tips fit (q02: at 75
-- the Director's release camera cut it at the brow; lead: "60-75 is fine ... the read comes first")
local Q_RECLINE = 20 -- degrees: Rework r2: sitting up on its haunches, nearly upright (r1's 42-degree rear-back hid the marmot)
local Q_LUNGE_GAP = 32 -- studs: it bounds toward the slam discs after the whistle and stops this far behind the target
local Q_YAW = -38 -- degrees off facing the camera (three-quarter; r2: turned in toward the field)
local Q_SIDE = 34 -- studs to the caster's right (q03: centred, its head sat under the HUD health bar)
local Q_RING = 26 -- studs: the ball's circle round the target (parts 5-12)
local Q_BALL = 35 -- studs: the ball's diameter (roster)

-- Colossus body pieces: name, local centre and diameters (fractions of Q_H, frame: -Z = its front, +X = its right),
-- hide role (low = the field reflected, mid, high = the sky reflected, pale = the chest/cheek patch, dark = eyes and
-- nose, hot = eye glints) and whether the piece leans with the upper body.
-- Rework r2 (lead: "stacked grey lumps, a snowman"): a marmot sitting up on its haunches. A pear body (broad haunch
-- with the torso and a shoulder yoke overlapping it, no waist or neck pinch), a broad flat head with small round ears
-- set wide, a short pale muzzle between pale cheek pouches, a pale chest patch, hind feet planted forward, a short
-- thick tail; the forepaws (arms, below) are raised in front of the chest with four digits each.
-- full6 (law 10): feet 0.19 H (8.7) tall, a standing shape; 4.6-tall feet counted as floor art 54 out of the footprint
local COLOSSUS = {
	{ "haunch", Vector3.new(0, 0.20, 0.03), Vector3.new(0.58, 0.40, 0.52), "low", false },
	{ "footL", Vector3.new(-0.15, 0.095, -0.17), Vector3.new(0.13, 0.19, 0.25), "low", false },
	{ "footR", Vector3.new(0.15, 0.095, -0.17), Vector3.new(0.13, 0.19, 0.25), "low", false },
	{ "tail", Vector3.new(0, 0.15, 0.29), Vector3.new(0.13, 0.13, 0.22), "low", false },
	{ "torso", Vector3.new(0, 0.42, 0.0), Vector3.new(0.46, 0.44, 0.40), "mid", true },
	{ "yoke", Vector3.new(0, 0.59, -0.01), Vector3.new(0.36, 0.17, 0.31), "mid", true },
	{ "chest", Vector3.new(0, 0.44, -0.17), Vector3.new(0.26, 0.34, 0.08), "pale", true },
	{ "head", Vector3.new(0, 0.73, -0.03), Vector3.new(0.36, 0.24, 0.29), "high", true },
	{ "cheekL", Vector3.new(-0.09, 0.685, -0.12), Vector3.new(0.12, 0.10, 0.10), "pale", true },
	{ "cheekR", Vector3.new(0.09, 0.685, -0.12), Vector3.new(0.12, 0.10, 0.10), "pale", true },
	{ "muzzle", Vector3.new(0, 0.69, -0.16), Vector3.new(0.12, 0.09, 0.10), "pale", true },
	{ "nose", Vector3.new(0, 0.72, -0.21), Vector3.new(0.05, 0.035, 0.035), "dark", true },
	{ "eyeL", Vector3.new(-0.08, 0.765, -0.135), Vector3.new(0.05, 0.05, 0.035), "dark", true },
	{ "eyeR", Vector3.new(0.08, 0.765, -0.135), Vector3.new(0.05, 0.05, 0.035), "dark", true },
	{ "glintL", Vector3.new(-0.072, 0.775, -0.152), Vector3.new(0.02, 0.02, 0.01), "hot", true },
	{ "glintR", Vector3.new(0.088, 0.775, -0.152), Vector3.new(0.02, 0.02, 0.01), "hot", true },
	{ "earL", Vector3.new(-0.15, 0.835, 0.0), Vector3.new(0.09, 0.085, 0.04), "high", true },
	{ "earR", Vector3.new(0.15, 0.835, 0.0), Vector3.new(0.09, 0.085, 0.04), "high", true },
}
local HEADSET = { head = true, cheekL = true, cheekR = true, muzzle = true, nose = true, eyeL = true, eyeR = true,
	glintL = true, glintR = true, earL = true, earR = true }
-- Mirror chrome shading (r2: "flat grey with a pink rim"): each big piece gets a gunmetal shade shell on its shadow
-- side, a white-hot specular sliver on its lit upper edge and an alpine-pink rim shell on its lit far edge.
local SHADED = { haunch = true, torso = true, head = true }
local RIMMED = { haunch = true, torso = true, head = true }
-- Steel plates grown out of the fur: local centre and outward normal (upper = leans with the body). Sides and back
-- only, so the face, chest patch and paws stay clear.
local PLATES = {
	{ Vector3.new(0, 0.50, 0.20), Vector3.new(0, 0.3, 1), true },
	{ Vector3.new(-0.22, 0.45, 0.05), Vector3.new(-1, 0.2, 0.3), true },
	{ Vector3.new(0.22, 0.45, 0.05), Vector3.new(1, 0.2, 0.3), true },
	{ Vector3.new(-0.16, 0.60, 0.06), Vector3.new(-0.6, 0.8, 0.2), true },
	{ Vector3.new(0.16, 0.60, 0.06), Vector3.new(0.6, 0.8, 0.2), true },
	{ Vector3.new(0, 0.66, 0.13), Vector3.new(0, 0.6, 1), true },
	{ Vector3.new(-0.28, 0.22, 0.06), Vector3.new(-1, 0, 0.2), false },
	{ Vector3.new(0.28, 0.22, 0.06), Vector3.new(1, 0, 0.2), false },
	{ Vector3.new(0, 0.30, 0.26), Vector3.new(0, 0.1, 1), false },
}
local HIP = Vector3.new(0, 0.22, 0.03)
local NECK = Vector3.new(0, 0.64, -0.02)
local SHOULDER = Vector3.new(0.16, 0.56, -0.08)
local PAW_REST = Vector3.new(0.10, 0.50, -0.22)
local PAW_WHISTLE = Vector3.new(0.065, 0.545, -0.25) -- paws held up in front of the chest (q05: at the chin they hid the muzzle)
local PAW_RAISED = Vector3.new(0.21, 0.99, -0.12)

local function floorColour(pos)
	if Ground and Ground.Sample then
		local ok, s = pcall(Ground.Sample, pos + UP * 2)
		if ok and type(s) == "table" then
			local c = s.color or s.Color
			if typeof(c) == "Color3" then
				return c
			end
		end
	end
	return Color3.fromRGB(110, 140, 90)
end

function Moves.Q(st)
	local fp = st.footprint or {}
	local partsFp = fp.parts or {}
	local ringFp = partsFp[1] or {}
	local _, dir, right = frameOf(st)
	local center = typeof(ringFp.origin) == "Vector3" and ringFp.origin or (st.origin or Vector3.zero)
	local ringR = ringFp.radius or 40
	local reduced = st.quality == "Reduced"
	local w0, r0 = st.windupAt, st.releaseAt
	local c = partAt(st, 1)
	local ringDur = 0.5
	local s1, s2, s3 = partAt(st, 2), partAt(st, 3), partAt(st, 4)
	local lap = {}
	for k = 1, 8 do
		lap[k] = partAt(st, 4 + k)
	end
	local lapEnd = lap[8] + (lap[8] - lap[7])
	local retEnd = math.min(st.tailUntil - 0.05, lapEnd + 0.42)
	local casterStart = typeof(st.origin) == "Vector3" and st.origin or center
	local function slamPoint(i)
		local p = partsFp[i]
		return (p and typeof(p.origin) == "Vector3") and p.origin or center
	end
	local slamL, slamR, slamB = slamPoint(2), slamPoint(3), slamPoint(4)
	-- Rework r1 (lead): it stands Q_AHEAD in front of the caster toward the target (25-40), reared back on its haunches,
	-- three-quarter to the camera, whole body in frame; mirror chrome = the field in its lower hide, a gunmetal horizon
	-- band across the torso (its shadow side), the sky in its chest and head, pink rims on the far edges.
	-- r2 filming: placed in the viewer's camera frame (ahead along its flat look, to its right), so the whole colossus is
	-- in frame whichever way the caster faces; the caster-frame placement left it off screen on a turned camera
	local cam0 = Workspace.CurrentCamera
	local camF = if cam0 then unitFlat(cam0.CFrame.LookVector, dir) else unitFlat(center - casterStart, dir)
	local camR = camF:Cross(UP).Unit
	local base = casterStart + camF * Q_AHEAD + camR * Q_SIDE
	base = Vector3.new(base.X, center.Y, base.Z)
	local camDir0 = towardCamera(base)
	local lungeDist = math.max(0, (Vector3.new(center.X, base.Y, center.Z) - base).Magnitude - Q_LUNGE_GAP)
	local facing = CFrame.Angles(0, rad(Q_YAW), 0):VectorToWorldSpace(camDir0)
	local ground = floorColour(base)
	local camRight0 = (-camDir0):Cross(UP).Unit
	-- Rework r2: mirror chrome. Lit chrome in Metal at Reflectance 0.5 (the field in the low hide, the sky in the head),
	-- a pale chest/cheek patch, gunmetal shade shells on the shadow side, white-hot specular slivers, pink rims.
	local roleColour = {
		low = Color3.fromRGB(112, 122, 142):Lerp(ground, 0.2),
		mid = Color3.fromRGB(122, 134, 156),
		high = Color3.fromRGB(142, 158, 186),
		pale = Color3.fromRGB(204, 210, 222),
		dark = GUN,
		hot = HOT,
	}
	local Q_REFL = 0.5
	acquireSky(st, center)
	-- The colossus: ellipsoid pieces, shade, specular and rim shells, two arms with paws and digits, plates.
	local body = {}
	for _, spec in COLOSSUS do
		local role = spec[4]
		local p
		if role == "hot" then
			p = ellipsoid(st, HOT, 0, Enum.Material.Neon)
		elseif role == "dark" then
			p = ellipsoid(st, GUN, 0.15, Enum.Material.SmoothPlastic)
		elseif role == "pale" then
			p = ellipsoid(st, roleColour.pale, 0.3, Enum.Material.SmoothPlastic)
		else
			p = ellipsoid(st, roleColour[role], Q_REFL, Enum.Material.Metal)
		end
		local piece = { part = p, spec = spec }
		if SHADED[spec[1]] then
			piece.shade = ellipsoid(st, Color3.fromRGB(66, 72, 88), 0.3, Enum.Material.Metal)
			piece.spec2 = ellipsoid(st, HOT, 0, Enum.Material.Neon)
		end
		if RIMMED[spec[1]] and not (reduced and spec[1] == "haunch") then
			piece.rim = ellipsoid(st, PINK, 0, Enum.Material.Neon)
		end
		body[spec[1]] = piece
	end
	local arms = {}
	for side = 1, 2 do
		local digits = {}
		for d = 1, 4 do
			digits[d] = ellipsoid(st, roleColour.pale, 0.3, Enum.Material.SmoothPlastic)
		end
		arms[side] = { arm = ellipsoid(st, roleColour.mid, Q_REFL, Enum.Material.Metal),
			paw = ellipsoid(st, roleColour.high, Q_REFL, Enum.Material.Metal), digits = digits }
	end
	local plates = {}
	for i, spec in PLATES do
		if not reduced or i % 2 == 1 then
			table.insert(plates, { h = chromeMesh(st, "BrickPlate", PINK), spec = spec })
		end
	end
	-- Plates growing over the caster during the wind-up.
	local casterPlates = {}
	for i = 1, (if reduced then 4 else 8) do
		local az = (i - 0.5) / (if reduced then 4 else 8) * 2 * math.pi
		casterPlates[i] = { h = chromeMesh(st, "BrickPlate", PINK), az = az, el = (hash(i * 4.3) - 0.3) * 1.1, lag = hash(i * 1.9) * 0.4 }
	end
	local hoop = neonMesh(st, "RingTorus", SCARLET)
	local hoopCore = neonMesh(st, "RingTorus", HOT)
	local pushRing = mesh(st, "RingWall", { material = Enum.Material.Neon, color = SCARLET, outline = false, transparency = 0.35, size = Vector3.one, cframe = PARK })
	local ball = chromeMesh(st, "SphereHex", GUN)
	local seam = neonMesh(st, "RingTorus", PINK)
	local track = mesh(st, "RingTorus", { material = Enum.Material.Glass, color = ROSE, outline = false, transparency = 0.5, size = Vector3.one, cframe = PARK })
	local light = castLight(st, Color3.fromRGB(226, 232, 244), 60) -- r04: a pink key light turned the steel violet
	local hiddenFrom, hiddenUntil = w0 + 1.0, retEnd
	-- Pet: gathers head-first (weight back, brow dipped, forepaws drawn in), curls and turns to steel as the plates grow,
	-- is gone while the colossus stands, comes back as the steel curl with the ball, sheds the steel and unfurls head first.
	st.perform = function(t, motion)
		local out = t < retEnd
		local tuck = if out then smooth(window(t, w0 + 0.42, w0 + 0.85)) else 1
		local headLoad = smooth(window(t, w0, w0 + 0.2)) * (1 - tuck)
		local load = smooth(window(t, w0 + 0.05, w0 + 0.27)) * (1 - tuck)
		pose(motion, "head", rot(-66, 0, 0), headLoad)
		pose(motion, "spine", rot(-18, 0, 0), load)
		pose(motion, "foreL", rot(-58, 0, 0), load)
		pose(motion, "foreR", rot(-58, 0, 0), load)
		pose(motion, "hindL", rot(36, 0, 0), load)
		pose(motion, "hindR", rot(36, 0, 0), load)
		pose(motion, "tail", rot(52, 0, 0), load)
		if load > 0.001 then
			motion.root = (motion.root or CFrame.identity) * CFrame.new(0, -0.55 * load, 1.8 * load)
		end
		-- Uncurl: the brow peeks out first, then the paws plant, then a short sentinel lift before it settles.
		local peek = smooth(window(t, retEnd + 0.8, retEnd + 1.45))
		local unfurl = smooth(window(t, retEnd + 1.15, retEnd + 2.0))
		local curled = tuck * (1 - unfurl)
		curl(motion, curled)
		pose(motion, "head", rot(55, 0, 0), tuck * (peek - unfurl))
		local sentinel = window(t, retEnd + 1.7, retEnd + 2.5)
		if sentinel > 0 and sentinel < 1 then
			local k = math.sin(math.pi * sentinel)
			pose(motion, "head", rot(24, 0, 0), k)
			pose(motion, "spine", rot(9, 0, 0), k)
		end
		steelAll(motion, tuck * (1 - smooth(window(t, retEnd + 0.45, retEnd + 0.95))))
		motion.hidden = motion.hidden or (t > hiddenFrom and t < hiddenUntil)
	end
	local fist = chromeFist(st)
	-- Wind-up: steel plates sprout and grow over the caster, chrome glints.
	addLayer(st, function(t)
		fist(smooth(window(t, w0, w0 + 0.5)) * (1 - window(t, w0 + 1.1, w0 + 1.4)))
		local cp = casterPos(st, casterStart)
		local fade = window(t, w0 + 1.05, w0 + 1.35)
		local tall = 0
		for i, p in casterPlates do
			local k = easeOut(window(t, w0 + 0.05 + p.lag * 0.6, w0 + 0.95), 1.8)
			local outFlat = Vector3.new(math.cos(p.az), 0, math.sin(p.az))
			if k <= 0.01 or fade >= 1 or outFlat:Dot(towardCamera(cp)) > 0.3 then
				setMesh(p.h, PARK, Vector3.one, 1)
			else
				local out = Vector3.new(math.cos(p.az) * math.cos(p.el), math.sin(p.el) + 0.25, math.sin(p.az) * math.cos(p.el)).Unit
				local r = (if st.kind == "pet" then 2.4 else 1.8) + 2.2 * k
				local size = 0.6 + 2.2 * k -- Rework r1: 4-stud plates by the camera out-covered the colossus
				local pos = cp + UP * (if st.kind == "pet" then 0.6 else -0.4) + out * r
				setMesh(p.h, alongFrame(pos, out, dir), Vector3.new(size, 0.45 + 0.4 * k, size * 1.2), fade)
				tall = math.max(tall, r + size)
			end
		end
		stamp(st, "growingPlates", tall * (1 - fade))
		if t >= w0 + 0.25 and not st.glint1 then
			st.glint1 = true
			cue("PlatesGrow", st, cp)
			chromeFlare(st, cp + UP * 6.5, 7, 0.35) -- above the brow: the gather under it stays readable
		end
		if t >= w0 + 0.7 and not st.glint2 then
			st.glint2 = true
			chromeFlare(st, cp + UP * 3, 20, 0.5)
			sparks(st, cp + UP * 1, 14, 0.6)
		end
		return t < w0 + 1.4
	end)
	-- The colossus: rise, whistle, three slams, curl.
	local slammed = {}
	addLayer(st, function(t)
		local riseK = easeOut(window(t, w0 + 0.85, r0 - 0.15), 2.2)
		local curlK = smooth(window(t, s3 + 0.2, lap[1] - 0.3))
		local shown = window(t, w0 + 0.85, w0 + 1.0) * (1 - window(t, s3 + 0.45, lap[1] - 0.3))
		local H = Q_H * (0.3 + 0.7 * riseK) * (1 - 0.6 * curlK)
		local sink = (1 - riseK) * 0.25 * Q_H
		local whistle = smooth(window(t, r0 - 0.3, c)) * (1 - smooth(window(t, c + 0.3, c + 0.5)))
		local raiseL = smooth(window(t, c + 0.15, s1 - 0.15)) * (1 - smooth(window(t, s1 - 0.15, s1)))
		local slamLk = smooth(window(t, s1 - 0.15, s1)) * (1 - smooth(window(t, s1 + 0.1, s1 + 0.3)))
		local raiseR = smooth(window(t, s1 + 0.05, s2 - 0.15)) * (1 - smooth(window(t, s2 - 0.15, s2)))
		local slamRk = smooth(window(t, s2 - 0.15, s2)) * (1 - smooth(window(t, s2 + 0.1, s2 + 0.3)))
		local raiseB = smooth(window(t, s2 + 0.1, s3 - 0.15)) * (1 - smooth(window(t, s3 - 0.15, s3)))
		local slamBk = smooth(window(t, s3 - 0.15, s3)) * (1 - curlK)
		local lean = 2 + 90 * math.max(slamLk, slamRk, slamBk) - 4 * whistle - 6 * math.max(raiseL, raiseR, raiseB)
		-- r2: it stands Q_AHEAD out so the whole body fits; it lunges toward the slam discs after the whistle
		local lungeK = smooth(window(t, c + 0.2, s1 - 0.1))
		local baseNow = base + unitFlat(center - base, dir) * (lungeDist * lungeK)
		-- Rework r1: reared back on its haunches (a whistling marmot) so its head stays in frame 32 ahead of the caster;
		-- it pitches forward over its paws only to slam
		-- full4: the haunch, feet and tail sit on the floor; the upper body rears back from the hip
		local F = CFrame.lookAlong(baseNow - UP * sink, facing)
		local U = F * CFrame.new(HIP * H) * CFrame.Angles(rad(Q_RECLINE * riseK - lean), 0, 0) * CFrame.new(-HIP * H)
		local camera = Workspace.CurrentCamera
		local camPos = if camera then camera.CFrame.Position else base + camDir0 * 80
		local tr = 1 - shown
		local headTilt = rad(-16 + 4 * whistle) -- q06: tipped up, the face turned to the sky
		local shadowDir = (-camRight0 * 0.8 - UP * 0.35).Unit
		for name, piece in body do
			local spec = piece.spec
			local frame = if spec[5] then U else F
			local local0 = spec[2] * H
			if HEADSET[name] then
				-- the head tips up to whistle
				local neck = NECK * H
				frame = frame * CFrame.new(neck) * CFrame.Angles(headTilt, 0, 0) * CFrame.new(-neck)
			end
			local cf = frame * CFrame.new(local0)
			local size = spec[3] * H
			local trP = if shown > 0.02 then tr else 1
			place(piece.part, cf, size, trP)
			if piece.shade then
				-- q01: a shell offset only sideways covered half the piece; pushed back it peeks out as a crescent
				local awayS = (cf.Position - camPos)
				awayS = if awayS.Magnitude > 1e-3 then awayS.Unit else -camDir0
				place(piece.shade, cf + shadowDir * 0.07 * size.X + awayS * 0.1 * size.Z, size * 0.99, trP)
				-- q07: a sliver on the surface didn't show; a white-hot shell pushed back less than the pink rim reads as a
				-- bright specular edge just inside the rim light
				local awayW = (cf.Position - camPos)
				awayW = if awayW.Magnitude > 1e-3 then awayW.Unit else -camDir0
				place(piece.spec2, cf + awayW * 0.018 * H + camRight0 * 0.007 * H + UP * 0.008 * H, size, trP)
			end
			if piece.rim then
				local away = (cf.Position - camPos)
				away = if away.Magnitude > 1e-3 then away.Unit else -facing
				place(piece.rim, cf + away * 0.03 * H + camRight0 * 0.014 * H + UP * 0.014 * H, size, if shown > 0.02 then 0.2 + 0.8 * tr else 1)
			end
		end
		-- Arms: shoulder -> paw, the paw posed (rest, whistle, raised) or planted on its slam disc.
		for side, a in arms do
			local sx = if side == 1 then -1 else 1 -- 1 = its left (-X), 2 = its right
			local function lp(v)
				return U:PointToWorldSpace(Vector3.new(v.X * sx, v.Y, v.Z) * H)
			end
			local shoulder = lp(SHOULDER)
			local raise = if side == 1 then math.max(raiseL, raiseB) else math.max(raiseR, raiseB)
			local slamK = if side == 1 then math.max(slamLk, slamBk) else math.max(slamRk, slamBk)
			local slamAt = if slamBk > 0.01 then slamB + right * (if side == 1 then 5 else -5) else (if side == 1 then slamL else slamR)
			local paw = lp(PAW_REST)
			paw = paw:Lerp(lp(PAW_WHISTLE), whistle)
			paw = paw:Lerp(lp(PAW_RAISED), raise)
			paw = paw:Lerp(slamAt + UP * 0.05 * H, slamK)
			local seg = paw - shoulder
			local len = seg.Magnitude
			place(a.arm, alongFrame((shoulder + paw) * 0.5, seg, facing), Vector3.new(0.10 * H, len + 0.04 * H, 0.10 * H), if shown > 0.02 then tr else 1)
			local trA = if shown > 0.02 then tr else 1
			local pawCF = alongFrame(paw, seg, facing)
			place(a.paw, pawCF, Vector3.new(0.10, 0.08, 0.085) * H, trA)
			-- four digits at the end of the paw, spread across it (r2: "visible digits")
			for d, dg in a.digits do
				local x = (d - 2.5) * 0.024 * H
				place(dg, pawCF * CFrame.new(x, 0.05 * H, -0.01 * H) * CFrame.Angles(0, 0, rad((d - 2.5) * -8)), Vector3.new(0.026, 0.055, 0.03) * H, trA)
			end
		end
		for _, p in plates do
			local spec = p.spec
			local frame = if spec[3] then U else F
			local grow = easeOut(window(t, w0 + 1.0, r0 + 0.2), 1.6) -- the plates keep growing past the rise
			local n = frame:VectorToWorldSpace(spec[2].Unit)
			local pos = frame:PointToWorldSpace(spec[1] * H) + n * 0.01 * H
			if shown > 0.02 and grow > 0.02 then
				setMesh(p.h, alongFrame(pos, n, facing), Vector3.new(0.12, 0.025, 0.10) * H * (0.4 + 0.6 * grow), tr)
			else
				setMesh(p.h, PARK, Vector3.one, 1)
			end
		end
		local top = (0.835 + 0.0375) * H
		if raiseL + raiseR + raiseB > 0.05 then
			top = math.max(top, (PAW_RAISED.Y + 0.035) * H)
		end
		stamp(st, "colossus", top * shown)
		moveLight(light, baseNow + camDir0 * 18 + camRight0 * 14 + UP * 0.65 * H, 1.2 * shown)
		if t >= r0 - 0.15 and not st.headGlint then
			-- full1: the white core at the held peak: a chrome glint on its brow as it draws breath to whistle
			st.headGlint = true
			chromeFlare(st, U:PointToWorldSpace(Vector3.new(0, 0.72, -0.23) * H), 16, 0.6)
			-- r09: the Director's release dim greyed a single glint; one per eye stacks the additive cores to white
			chromeFlare(st, U:PointToWorldSpace(Vector3.new(-0.08, 0.77, -0.16) * H), 16, 0.7)
			chromeFlare(st, U:PointToWorldSpace(Vector3.new(0.08, 0.77, -0.16) * H), 16, 0.7)
		end
		if shown > 0.02 and not st.risen then
			st.risen = true
			cue("ColossusRise", st, base)
			chromeFlare(st, base + UP * 10, 24, 0.5)
			craterBurst(st, base + UP * 4, 44, 1.0)
		end
		-- The whistle (Rework r1): a pink shock ring leaves its mouth along the muzzle and widens as it travels (dim and
		-- small next to the colossus, so the held frame is the colossus, not the ring); the D-XL push ring sweeps the floor.
		if t >= c - 0.08 and t < c + 0.6 and hoop then
			local k = easeOut(window(t, c - 0.08, c + 0.5), 1.6)
			local neck = NECK * H
			local headF = U * CFrame.new(neck) * CFrame.Angles(rad(-16 + 4 * whistle), 0, 0) * CFrame.new(-neck)
			local mouth = headF:PointToWorldSpace(Vector3.new(0, 0.675, -0.215) * H)
			local out = headF:VectorToWorldSpace(Vector3.new(0, 0.35, -1)).Unit
			local d = 4 + 14 * k
			local at = mouth + out * (2 + 14 * k)
			setMesh(hoop, alongFrame(at, out, UP), Vector3.new(d, d * 0.08, d), 0.15 + 0.85 * window(t, c + 0.25, c + 0.6))
			setMesh(hoopCore, alongFrame(at + out * 0.2, out, UP), Vector3.new(d * 0.84, d * 0.1, d * 0.84), 0.2 + 0.8 * window(t, c + 0.15, c + 0.45))
			stamp(st, "whistleRing", (at.Y - center.Y) + d * 0.5)
		elseif hoop then
			setMesh(hoop, PARK, Vector3.one, 1)
			setMesh(hoopCore, PARK, Vector3.one, 1)
		end
		if pushRing then
			if t >= c and t < c + ringDur + 0.3 then
				local k = window(t, c, c + ringDur)
				local r = math.max(2, ringR * easeOut(k, 1.4))
				local f = window(t, c + ringDur, c + ringDur + 0.3)
				setMesh(pushRing, CFrame.new(center), Vector3.new(2 * r, 3 * (1 - 0.5 * f), 2 * r), 0.55 + 0.45 * f) -- r07: a 6-tall band swamped the floor
				stamp(st, "pushRing", r * (1 - f))
			else
				setMesh(pushRing, PARK, Vector3.one, 1)
			end
		end
		if t >= c and not st.whistled then
			st.whistled = true
			local headPos = U:PointToWorldSpace(Vector3.new(0, 0.75, -0.1) * H)
			cue("SteelWhistle", st, headPos)
			ringShock(st, headPos, 24, 0.5, TINT_SCARLET) -- Rework r1: was 70 + a 40 RingPulse, the ring flash the picker held
		end
		-- The slams.
		for i, at in { s1, s2, s3 } do
			if t >= at and not slammed[i] then
				slammed[i] = true
				local both = i == 3
				local p = if i == 1 then slamL elseif i == 2 then slamR else slamB
				cue(if both then "SlamBoth" else "Slam", st, p)
				craterBurst(st, p + UP * 4, if both then 52 else 40, 1.0) -- r2: 64 held the picker on the last slam
				burst(st, "Impact", "ShockRingGround", { at = CFrame.new(p + UP * 0.3), size = if both then 60 else 44, lifetime = 0.6, color = TINT_FLOOR })
				ringShock(st, CFrame.new(p + UP * 1.5) * CFrame.Angles(rad(-90), 0, 0), if both then 60 else 40, 0.6, TINT_SCARLET)
				sparks(st, p + UP * 2, if both then 26 else 18, 0.6)
				addLayer(st, floorRing(st, p, 4, if both then 30 else 22, at, at + 1.2, GUN))
			end
		end
		return t < lap[1]
	end)
	-- The ball: forms where the colossus curls, rolls out to the circle, laps it through parts 5-12, rolls back shrinking.
	local lastSpark = 0
	local function lapPos(theta)
		return center + dir * (Q_RING * math.cos(theta)) + right * (Q_RING * math.sin(theta))
	end
	addLayer(st, function(t)
		local formK = smooth(window(t, s3 + 0.25, lap[1] - 0.3))
		if formK <= 0.01 then
			setMesh(ball, PARK, Vector3.one, 1)
			setMesh(seam, PARK, Vector3.one, 1)
			return true
		end
		local D = Q_BALL * (0.3 + 0.7 * formK)
		local pos, heading
		if t < lap[1] then
			local k = smooth(window(t, lap[1] - 0.3, lap[1]))
			local curlAt = base + unitFlat(center - base, dir) * lungeDist
			pos = curlAt:Lerp(lapPos(0), k)
			heading = unitFlat(lapPos(0) - curlAt, dir)
		elseif t < lapEnd then
			local theta = 0
			for k = 1, 8 do
				local tA = lap[k]
				local tB = if k < 8 then lap[k + 1] else lapEnd
				if t >= tA and t < tB then
					theta = rad(45 * (k - 1) + 45 * (t - tA) / math.max(1e-3, tB - tA))
				end
			end
			pos = lapPos(theta)
			heading = (-dir * math.sin(theta) + right * math.cos(theta)).Unit
		else
			local k = smooth(window(t, lapEnd, retEnd))
			local home = casterPos(st, casterStart)
			pos = lapPos(0):Lerp(Vector3.new(home.X, center.Y, home.Z), k)
			heading = unitFlat(home - lapPos(0), dir)
			D = Q_BALL * (1 - 0.9 * k)
		end
		local gone = window(t, retEnd, retEnd + 0.1)
		local centre = Vector3.new(pos.X, center.Y + D * 0.5, pos.Z)
		local travelled = (t - (lap[1] - 0.3)) * 70
		local axis = heading:Cross(UP)
		axis = if axis.Magnitude > 1e-3 then axis.Unit else right
		local cf = CFrame.new(centre) * CFrame.fromAxisAngle(axis, -travelled / math.max(1, D * 0.5))
		-- Law 8: where the lap passes between the follow camera and the caster, the ball turns see-through for those frames.
		local see = 0
		local camera = Workspace.CurrentCamera
		local home = casterPos(st, casterStart)
		if camera then
			local a0 = camera.CFrame.Position
			local seg = home - a0
			local u = math.clamp((centre - a0):Dot(seg) / math.max(1e-3, seg:Dot(seg)), 0, 1)
			if (a0 + seg * u - centre).Magnitude < D * 0.5 + 2 then
				see = 1
			end
			-- r08: near the camera the 35-wide ball filled a screen side; it fades out over 8 studs before it gets there
			see = math.max(see, math.clamp((D * 0.5 + 40 - (centre - a0).Magnitude) / 12, 0, 1)) -- full2: the near lap frame out-covered the colossus
		end
		setMesh(ball, cf, Vector3.one * D, if gone >= 1 then 1 else math.max(gone, see))
		setMesh(seam, cf * CFrame.Angles(0, 0, rad(90)), Vector3.new(D * 1.02, D * 0.104, D * 1.02), if gone >= 1 or see >= 1 then 1 else 0.15 + 0.85 * math.max(gone, see))
		stamp(st, "steelBall", D * (1 - gone))
		if track then
			local tk = window(t, lap[1], lapEnd)
			local tf = window(t, st.tailUntil - 0.5, st.tailUntil)
			if tk > 0 then
				setMesh(track, CFrame.new(center + UP * 0.25), Vector3.new(2 * Q_RING, 0.6, 2 * Q_RING), 1 - (0.55 * math.min(1, tk * 1.5)) * (1 - tf))
			else
				setMesh(track, PARK, Vector3.one, 1)
			end
		end
		if t >= lap[1] and t < lapEnd and t - lastSpark > (if reduced then 0.18 else 0.09) then
			lastSpark = t
			sparks(st, centre - UP * (D * 0.45) - heading * D * 0.3, 22, 0.55)
		end
		if t >= lap[1] and not st.rolling then
			st.rolling = true
			cue("BallRoll", st, centre)
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(Vector3.new(pos.X, center.Y + 0.3, pos.Z)), size = 30, lifetime = 0.8, color = TINT_FLOOR })
		end
		if t >= retEnd and not st.home then
			st.home = true
			local home = casterPos(st, casterStart)
			cue("ShrinkBack", st, home)
			chromeFlare(st, home + UP * 2, 14, 0.45)
		end
		return t < st.tailUntil
	end)
end

-- ── Event handling ───────────────────────────────────────────────────────────────────────────────
local recent = {}
L10.Recent = recent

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
			warn("[L10] " .. tostring(err))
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
		L10.Stats.poseMicros += us
		L10.Stats.poseFrames += 1
		L10.Stats.poseMaxMicros = math.max(L10.Stats.poseMaxMicros, us)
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
	if not L10.frozen then
		local ok, err = pcall(stepSky, now)
		if not ok then
			noteError(err)
		end
	end
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function L10.Start()
	if started then
		return
	end
	started = true
	L10.connections = {}
	RunService:BindToRenderStep("L10SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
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
		if not remote or L10.stopped then
			return
		end
		L10.connections[#L10.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
			local ok, err = pcall(onEvent, kind, payload)
			if not ok then
				stats.errors += 1
				stats.lastError = tostring(err)
			end
		end)
	end)
	-- Warm the sheets this kit plays (sheets requested while the switch is off are warmed when it turns on, v236).
	if Flip and Flip.Preload then
		local list = { { "Energy", "RingPulse" }, { "Impact", "ImpactFlash" }, { "Impact", "SpeedCone" },
			{ "Impact", "ShockRingGround" }, { "Impact", "DustSkirt" }, { "Impact", "SkidDust" } }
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

function L10.Debug()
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
	return { stats = stats, pose = L10.Stats, live = live, sky = ashSky ~= nil,
		species = Species ~= nil, speciesEffects = Species and (function()
			local out = {}
			for k in Species do
				table.insert(out, k)
			end
			return out
		end)() or nil }
end

-- Studio capture helper: wait for the next L10 cast of `slot` (optionally `kind` "avatar"/"pet"), then freeze the
-- Cast Director clock (which also holds these layers) at st[field] + offset. Returns the cast's clocks.
function L10.WaitFreeze(slot, field, offset, kind, timeout)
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
		L10.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

function L10.FreezeAt(castId, field, offset)
	local st = casts[castId]
	if not IS_STUDIO or not st then
		return { error = "no cast" }
	end
	if Director and Director.Thaw then
		Director.Thaw()
	end
	L10.frozen = false
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	local deadline = os.clock() + 10
	while clockOf(castId) < target and os.clock() < deadline do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		L10.frozen = true
	end
	return { castId = castId, frozenAt = clockOf(castId) - st.windupAt }
end

function L10.Thaw()
	L10.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy (bindings, listeners, live casts, the ash sky, hidden bodies) and require a fresh clone.
function L10.Stop()
	L10.stopped = true
	RunService:UnbindFromRenderStep("L10SpeciesLayers")
	for _, c in L10.connections or {} do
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

function L10.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	L10.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("L10StudioBridge")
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

function L10.LayerLog(castId)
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
function L10.Probe(effect, at, size)
	if not IS_STUDIO or not Flip then
		return nil
	end
	local ok, h = pcall(Flip.Burst, LIB, effect or "FireBurst", { at = CFrame.new(at or Vector3.new(10, 10, 340)), size = size or 40, castId = "l18probe",
		quality = "Full", speciesId = KIT_ID, color = TINT, loopFor = 3 })
	return { ok = ok, handle = ok and h ~= nil, err = (not ok) and tostring(h) or nil, budget = Flip.Budget and Flip.Budget("l18probe") }
end

-- Studio bench: re-pose cost of n L10 atlas bodies with a full cast pose (the re-pose is per L10 body only).
function L10.Bench(n, frames)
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

L10.Moves = Moves

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("L10StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "L10StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = L10[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

L10.Start()

return L10
