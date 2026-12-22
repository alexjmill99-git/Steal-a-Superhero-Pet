--!nonstrict
-- S54 Typhoon species layers for the pet ability overhaul (Phase 4 batch 6, claude-ability-s54-1203).
--
-- Kit: Shared.Pets.AbilityKits.S54 (roster-4 "S54 Typhoon": wind, albatross, Tier 4, Heavy, ocean grey and white gold).
-- This module draws what is specific to the species on top of the Cast Director's shared spectacle stack: the upright
-- wind crescents of the wing sweeps (ocean-grey bodies, white-gold crests, sea-grey haze) and the finisher's nested
-- double crescent; the Typhoon turn's horizontal cyclone drum rolling down the lane (axis across the lane, side-on to
-- the follow camera) ahead of the wingtip-banked albatross; the Wind shear's two flat wind slabs sliding opposite ways
-- at knee and head height; the Dynamic soar's 20-tall wake ribbon from the top of the climb down to the pull-out and its
-- downwash front; and the Eye crossing set piece (a turning cloud disc 150 across overhead, rain bands, an eyewall ring
-- of rolling cloud drums 50 tall opening across the field, the calm with a white-gold sunshaft in the eye, then the far
-- eyewall crossing back face-on with violet-white lightning). Hook: Layers (server op "layers"): every CastPulse
-- beat = "layers" carries the floor/body/sky stamps (a three-tier glyph over each enemy) and the lightning strikes
-- (a violet-white bolt from the sky and a scorch at each struck enemy). Plain parts come from a small own pool, the
-- Niagara layers play through AbilityFlipbookPlayer (shared Energy/Impact bakes plus the species bakes in
-- Shared.Vfx.S54TyphoonNiagara, registered as AbilityLibrary.Typhoon), and the pet performance re-poses the
-- AtlasPetRig albatross. The avatar's body belongs to the universal cast clip (AvatarCastAnimator); S54 draws only
-- hand-side wind there.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "S54". It listens to EchowingNet.CastFX itself; the Cast Director loads it
-- from controllers/AbilitySpecies. Plumbing from the batch 5 atlas template (S50/L08 lineage, K3 law 11 fix).
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at, tailUntil) on
-- CastDirector.Clock(castId), so hit-stop pauses these layers with the rest of the cast; casts end on the cast clock.
-- Ownership in motion: the wing wind (pet wing or avatar hand), the bank's drum, the soar wake head and the shear slabs
-- follow the caster every frame; released crescents, the downwash front, the eyewalls, the shaft and the strikes stay at
-- their server positions.
--
-- Performance: keyed by anatomical channel through CHANNEL (channel -> atlas group), so a rebuilt rig is a map edit.
-- Studio entry: S54.Debug(), S54.WaitFreeze(...), S54.FreezeAt(...), S54.Thaw(), S54.LayerLog(), S54.Bench(n, frames),
-- S54.Stats (poseMicros / poseFrames / poseMaxMicros).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local S54 = {}

local KIT_ID = "S54"
local LIB = "Typhoon" -- species Niagara library (S54TyphoonNiagara, registered at module start)
local player = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local UP = Vector3.yAxis
local rad = math.rad
local PARK = CFrame.new(0, -4096, 0)

-- ── Species data (batch 6 template: palette, tints, Niagara systems and the channel map are in the head part) ──
-- Kit palette: core white gold, saturated ocean grey-blue (dark on the floor, J8), dark blue-black sea grey, complement
-- white gold. CLOUD is the storm-cloud grey of drums and walls, GOLD_HOT the sunshaft, BOLT the violet-white lightning.
local WHITE = Color3.fromRGB(255, 248, 226) -- kit core: white-gold white (white-hot cores)
local OCEAN = Color3.fromRGB(66, 76, 88) -- kit saturated: slate ocean grey (wind bodies; r1: 74,98,120 read cyan, rwfull5's 92,104,116 lit pale in sun)
local SEA = Color3.fromRGB(32, 38, 46) -- kit dark: blue-black sea grey (hazes, undersides, floor scours); not near-black
local GOLD = Color3.fromRGB(236, 204, 120) -- kit complement: white gold (crests, rims, seams)
local CLOUD = Color3.fromRGB(118, 130, 142) -- storm-cloud grey (drum and wall bodies, lit tops)
local GOLD_HOT = Color3.fromRGB(255, 212, 104) -- the sunshaft and the brightest crest glints
local BOLT = Color3.fromRGB(222, 210, 255) -- violet-white lightning (far wall, hook strike)
local SCOUR = Color3.fromRGB(44, 56, 70) -- floor scours and wake marks (palette dark family, never a bright disc)
local FLAME = OCEAN -- own()'s default part colour (the kit's saturated role)
local TINT = { emissive = Color3.fromRGB(122, 118, 104), core = WHITE, dark = SEA } -- r1: wind glow pewter, not cyan
local TINT_GOLD = { emissive = GOLD, core = WHITE, dark = SEA }
local TINT_DEEPGOLD = { emissive = Color3.fromRGB(196, 146, 58), core = WHITE, dark = SEA } -- w03: gold volumes (additive TINT_GOLD read white)
local TINT_BOLT = { emissive = BOLT, core = WHITE, dark = SEA }
local TINT_FLOOR = { emissive = Color3.fromRGB(70, 86, 100), core = Color3.fromRGB(96, 108, 118), dark = SEA }
local TINT_CLOUD = { emissive = CLOUD, core = GOLD, dark = SEA }
local SPECIES_EFFECTS = { "CycloneDrum", "EyewallCloud", "SunShaft", "StormBolt", "ShearStreaks", "WakeSpray" } -- S54 take t01
-- ── Cast performance: the AtlasPetRig albatross ────────────────────────────────────────────────────────────────
-- Same axes as the template: -Z forward, +X right; positive pitch raises the front of a group (a wing's leading edge
-- up), positive yaw turns it left, positive roll lifts its right side. motion.root re-poses the whole body about rootPivot.
-- Channel map (batch rule): performances are keyed by anatomical channel; a rebuilt rig only edits this table.
local CHANNEL = table.freeze({
	spine = "Body", head = "Head", jaw = "FaceJaw", tail = "Tail",
	wingL = "WingL", wingR = "WingR", legL = "LegL", legR = "LegR",
	emitter = "Emitter", emitterL = "EmitterL", emitterR = "EmitterR",
})
S54.CHANNEL = CHANNEL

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
local Soft = optional(controllers, "AbilitySoftVolume") -- shared soft-hero helper (retrofit F1)
local Ground = optional(controllers, "GroundReaction")
local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local Vfx = SharedFolder:FindFirstChild("Vfx")
local Species = nil -- the species bakes (S54TyphoonNiagara), registered as AbilityLibrary.Typhoon
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("S54TyphoonNiagara")
	if libModule and mine then
		local ok, lib = pcall(require, libModule)
		local ok2, entries = pcall(require, mine)
		if ok and ok2 and type(lib) == "table" and type(entries) == "table" and next(entries) ~= nil then
			lib[LIB] = lib[LIB] or entries
			Species = entries
		end
	end
end


local casts = {} -- castId -> state
local stats = { accepted = 0, ignored = 0, frames = 0, errors = 0, lastError = nil, meshDenied = 0, ownDenied = 0, recent = {},
	law11Faded = 0, rebirths = 0 }
S54.Stats = { poseMicros = 0, poseFrames = 0, poseMaxMicros = 0 }
local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end
local started = false
-- ── Audio envelope hooks (no sounds yet; S54/deliver/audio-cues.md lists the cues) ──────────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function S54.SetAudioHook(fn)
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

-- A species bake from the species library (S54TyphoonNiagara). No shared stand-in: a layer without its sheet is left out.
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
		beamHolder.Name = "S54BeamAnchors"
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
	fxFolder = Workspace:FindFirstChild("S54Fx")
	if not fxFolder then
		fxFolder = Instance.new("Folder")
		fxFolder.Name = "S54Fx"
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
	p:SetAttribute("S54Shape", shape)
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
	local list = ownFree[p:GetAttribute("S54Shape") or "Block"]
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
	-- S54 Studio (lead note 18:50, L14 fix): test against the live warning floor when it is higher than the cast's own
	if liveWarningFloor and liveWarningFloor > floorY then
		floorY = liveWarningFloor
	end
	if bottomOf(part) >= floorY + LAW11_LOW then
		return 1
	end
	local cf, sz = part.CFrame, part.Size * 0.5
	local f = law11Factor(part.Position, floorY)
	if f >= 1 then
		-- S54 Studio (lead note 18:50, L14 fix): the long-axis ends too (a tilted spike reaches a warning with its tip)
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
-- (CHANNEL and S54.CHANNEL are in the head part.)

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

-- A whole-body turn (yaw, degrees, about the model's vertical through its pivot) or rear (pitch, degrees).
local function turnBody(motion, pitch, yaw, w)
	if w > 0.001 then
		motion.root = (motion.root or CFrame.identity) * CFrame.identity:Lerp(rot(pitch, yaw, 0), math.min(w, 1.5))
	end
end

-- A whole-body bank (roll, degrees; positive lifts the right side, so the left wingtip goes down).
local function bankBody(motion, roll, w)
	if w > 0.001 then
		motion.root = (motion.root or CFrame.identity) * CFrame.identity:Lerp(rot(0, 0, roll), math.min(w, 1.5))
	end
end

-- Wings: `up` degrees of flap (positive raises both tips), `fwd` degrees of sweep (positive sweeps both tips forward).
-- side = 1 right wing only, -1 left wing only, nil both.
local function wings(motion, up, fwd, w, side)
	if side == nil or side > 0 then
		pose(motion, "wingR", rot(0, fwd, up), w)
	end
	if side == nil or side < 0 then
		pose(motion, "wingL", rot(0, -fwd, -up), w)
	end
end

-- Glide set: wings level and full, tail fanned, legs tucked back, head forward.
local function glide(motion, w)
	pose(motion, "legL", rot(-60, 0, 0), w)
	pose(motion, "legR", rot(-60, 0, 0), w)
	pose(motion, "tail", rot(6, 0, 0), w)
	pose(motion, "head", rot(-6, 0, 0), w)
end

-- Wings spread for the bench and holds: `reach` degrees of forward sweep, `splay` degrees of lift. w = 0..1.
local function spread(motion, reach, splay, w)
	wings(motion, splay * 0.5, reach, w)
end

-- ── Skinned plan rig (TyphoonRig: 19 Bones on TyphoonSkin, no Articulation; phase 2 rework, 10 Dec) ─────────────
-- The keep part's rigOf needs Articulation + BlockArt and returns nil on TyphoonRig, so applyPose did nothing and every
-- cast showed only the follower flap. This path (S13 Haildrum's bone path, L06 canary method) drives the rig's Bones
-- from the same motion table the performances write (keyed by CHANNEL's group names), in the model-pivot basis
-- PetController's setBone uses: model-space deltas (-Z forward, +X right, + pitch raises the front, + roll lifts the
-- right side) become bone-local as basis^-1 * delta * basis. Bones BodyPlanPose drives (profile.drives) get the delta
-- composed onto this frame's PetController pose; the others (Root) are written absolutely and reset when no cast
-- poses them. TyphoonRig: Root > Body > NeckMid > Head, Wing{L,R} > Wrist{L,R}, Leg{L,R} > Foot{L,R}, TailFan; L at -X.
-- No jaw bone (the beak beats ride on the head); no Crest bones in this rig although the profile lists them.
local BONE_MAP = {
	spine = { { "Body", 1 } },
	head = { { "NeckMid", 0.35 }, { "Head", 0.7 } },
	jaw = { { "Head", 0.15 } },
	tail = { { "TailFan", 1 } },
	wingL = { { "WingL", 1 }, { "WristL", 0.45 } }, -- the wrist follows the arm so the primaries curl with the stroke
	wingR = { { "WingR", 1 }, { "WristR", 0.45 } },
	legL = { { "LegL", 1 }, { "FootL", 0.6 } },
	legR = { { "LegR", 1 }, { "FootR", 0.6 } },
}
local ROOT_BONES = { "Root", "Body" } -- lift/bank/turn/climb: the first that exists (TyphoonRig: Root, not driven)
local ROOT_PIVOT = Vector3.new(0, 3, 0) -- banks, wheels and climbs turn about the bird's mass, not its feet
local BONE_GAIN = 1.3 -- angle gain on the skinned body (p2 pose rounds; see Decisions)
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
	local species = model:GetAttribute("SpeciesId") or "S54"
	local profile = if BodyPlanPose.Has(species) then BodyPlanPose.Get(species) else nil
	local driven = {}
	for _, name in (profile and profile.drives) or {} do
		driven[name] = true
	end
	local probe = bones.WingL or bones.LegL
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
	S54.BoneRig = rig -- Studio check: S54.BoneRig.map / .swap
	return rig
end

-- PetController (Character + 1) rewrites driven bones every frame; if it skipped one (culled, frozen), its Transform
-- still equals what this wrote last frame, so the delta composes onto last frame's base instead of accumulating.
-- Bone.Transform reads back in single precision, so "still holds" is a tolerance test, never == (FAMILY-NOTES 7: an
-- exact test let L04's legs wind up to 149 deg while a gate hold froze the pet).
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
		local p = CFrame.new(motion.rootPivot or ROOT_PIVOT)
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
	for bone, isDrv in rig.touched do
		if not acc[bone] then
			if isDrv then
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
	if st.softField and Soft then
		Soft.End(st.softField)
	end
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
-- Layers (abilityKit.hook.layers from the server op): the caster's live stamps per enemy at acceptance
-- ({ window, radius, enemies = { [id] = { floor, body, sky } } }). Read once at acceptance; CastPulse beat = "layers"
-- updates it during the cast.
local function layersOf(st)
	local hook = st.kit and st.kit.hook
	local l = type(hook) == "table" and hook.layers or nil
	if type(l) ~= "table" then
		return nil
	end
	return l
end

-- The crest colour of a wind front: white gold, pushed toward the hot gold on the finisher and the far wall.
local function crestColor(hot)
	return if hot then GOLD:Lerp(GOLD_HOT, 0.6) else GOLD
end

local function hash2(a, b)
	return hash(a * 7.31 + b * 3.17)
end

-- Unit vector from `pos` toward the camera (3D), or `fallback`.
local function toCamera(pos, fallback)
	local camera = Workspace.CurrentCamera
	if camera then
		local d = camera.CFrame.Position - pos
		if d.Magnitude > 1e-3 then
			return d.Unit
		end
	end
	return fallback or Vector3.zAxis
end

-- True when a point sits inside the camera cone near the camera: opaque art there would stand between the camera and
-- the caster (S13's R rule) or fill the view.
local function nearCamera(pos, dist, cone)
	local camera = Workspace.CurrentCamera
	if not camera then
		return false
	end
	local d = flat(pos - camera.CFrame.Position)
	if d.Magnitude < (dist or 10) then
		return true
	end
	if cone then
		local look = unitFlat(camera.CFrame.LookVector, Vector3.zAxis)
		return d.Magnitude < cone and d.Unit:Dot(look) > math.cos(rad(30))
	end
	return false
end

-- ── Claw triplet: three parallel cuts (VfxMeshPool ClawCut3, XY plane facing -Z) ────────────────────────────────
-- Layers, back to front: an oxblood Glass haze (law 5: a deep palette haze behind energy, never a black stroke), the
-- hot crimson edge (Neon, a little larger, behind), the claw-silver body (Neon) and a cold white core (Neon, in front,
-- a little smaller): read as "a silver line with a red edge" with the white-hot value on the cut itself.
local CLAW = Vector3.new(0.76711, 1, 0.02595)
local NEON = Enum.Material.Neon

-- ── Wind crescents ───────────────────────────────────────────────────────────────────────────────
-- An upright wind crescent: a sea-grey haze behind an ocean-grey body, a white-gold crest along its outer arc and a
-- white core sliver. CrescentThick lies in its XZ plane bulging to -Z with its pivot at the curvature centre; placed
-- with X across and Y as the face normal, the bulge points up and the pivot sits under the arch (crescentCF).
local CRESCENT = Vector3.new(1, 0.07017, 0.4358) -- CrescentThick native
local CREST = Vector3.new(1, 0.01915, 0.43152) -- CrescentThin native
-- Native pivot (curvature centre) to bbox-centre offsets along Z: a crescent's tips sit (pz - Z / 2) x scale above its
-- pivot, so each mesh is lowered by that much to stand its tips on the floor at `pos` (Studio r01: the arch floated
-- 8 studs up and read 26 tall instead of 13).
local TIP = { CrescentThick = 0.48237 - 0.4358 / 2, CrescentThin = 0.34973 - 0.43152 / 2, CrescentNested = 0.36208 - 0.42528 / 2 }

local function newCrescent(st, opts)
	opts = opts or {}
	local reduced = st.quality == "Reduced"
	local c = {}
	if not reduced and opts.haze ~= false then
		c.haze = mesh(st, "CrescentThick", { material = Enum.Material.SmoothPlastic, color = SEA, outline = false, transparency = 0.5, size = CRESCENT, cframe = PARK })
	end
	c.bodyMesh = opts.bodyMesh or "CrescentThick"
	-- r1: a Neon ocean body read cyan-blue; the body is lit slate ocean grey, the crest the only neon gold
	c.body = mesh(st, opts.bodyMesh or "CrescentThick", { material = Enum.Material.SmoothPlastic, color = opts.body or OCEAN, outline = false, size = CRESCENT, cframe = PARK })
	c.crest = mesh(st, "CrescentThin", { material = NEON, color = opts.crest or GOLD, outline = false, size = CREST, cframe = PARK })
	if opts.core ~= false and not (reduced and opts.coreReduced == false) then
		c.core = mesh(st, "CrescentThin", { material = NEON, color = WHITE, outline = false, size = CREST, cframe = PARK })
	end
	return c
end

local function parkCrescent(c)
	for _, key in { "haze", "body", "crest", "core" } do
		local h = c and c[key]
		if h then
			h:SetTransparency(1)
			h:PivotTo(PARK)
		end
	end
end

-- The frame of an upright crescent: pivot `pos` (under the arch), face normal `face` (toward the viewer), rolled
-- `roll` degrees about the face normal (a diagonal sweep).
local function crescentCF(pos, face, roll)
	local f = face.Unit
	local x = UP:Cross(f)
	if x.Magnitude < 1e-3 then
		x = Vector3.xAxis
	end
	return CFrame.fromMatrix(pos, x.Unit, f) * CFrame.Angles(0, rad(roll or 0), 0)
end

-- Places a crescent `width` studs across (its arch rises about 0.57 x width over its pivot). alpha 0..1; crestAlpha lets
-- the white-gold crest outlive the body.
local function setCrescent(c, pos, face, roll, width, alpha, crestAlpha)
	if not c then
		return
	end
	local ca = crestAlpha or alpha
	if (alpha <= 0.003 and ca <= 0.003) or width < 0.2 then
		parkCrescent(c)
		return
	end
	local cf = crescentCF(pos, face, roll)
	local function place(h, native, tip, k, back, transparency)
		if h then
			local s = width * k
			h:SetSize(Vector3.new(native.X, math.max(native.Y, 0.012), native.Z) * s)
			h:PivotTo(cf * CFrame.new(0, back, tip * s)) -- local +Z points down: the tips stand on `pos`
			h:SetTransparency(transparency)
		end
	end
	place(c.haze, CRESCENT, TIP.CrescentThick, 1.12, -0.5, 1 - 0.45 * math.max(alpha, ca))
	place(c.body, CRESCENT, TIP[c.bodyMesh] or TIP.CrescentThick, 1.0, 0, 1 - alpha)
	place(c.crest, CREST, TIP.CrescentThin, 1.035, 0.15, 1 - ca)
	place(c.core, CREST, TIP.CrescentThin, 0.97, 0.3, 1 - alpha)
end

-- ── Niagara helpers ──────────────────────────────────────────────────────────────────────────────
local function spray(st, pos, size, life, tint)
	return sburst(st, "WakeSpray", { at = cameraFacing(pos), size = size, lifetime = life or 0.6, color = tint or TINT_GOLD })
end

local function haze(st, pos, size, life)
	return sburst(st, "WakeSpray", { at = cameraFacing(pos), size = size, lifetime = life or 1.4, passes = { "dark" }, color = TINT })
end

-- ── Soft heroes (owner rule 3 Dec, "Hard and soft heroes"; lead r1: every S54 soft hero) ──────────────────────
-- Cloud, wind and spray are Niagara volumes (AbilityFlipbookPlayer.Volume) over a dark MeshKit core, after L04's soft
-- ash block. A puff volume is fed at choreographed emission points (softPuff): each point births a churning sprite
-- every `gap` s, so a ring of drums or a band of wind keeps its shape while its body is Niagara. Once per frame
-- softFlush leaves each holder on the bounds of its live points (the gate reads that box as the soft hero's extent).
-- Law 11: a point low inside a live enemy warning takes the warning opacity, under the birth threshold.
-- Soft-hero retrofit G01 (8 Dec): the module's own puff code is now the shared AbilitySoftVolume helper (F1). Each key
-- below is one helper style on the species bake; each emission point is a lobe token in a group (one drum, one wake
-- curl, one shear tier), so a ring of drums is born drum by drum instead of anywhere in the ring's box. One hot key per
-- move sets the field's glow sheet, cell, brightness and tint.
local function softField(st)
	if st.softField == nil then
		st.softField = false
		if Soft and Soft.Ready and Soft.Ready() and Species then
			st.softField = Soft.New({
				castId = st.castId, quality = st.quality, speciesId = KIT_ID, floorY = st.floorY, library = LIB,
				smoke = "EyewallCloud", hot = "EyewallCloud",
				warning = function(pos)
					return warningOpacity(pos)
				end,
				onError = noteError,
				settings = { tint = 1, spin = 30 }, -- the species bakes take their colours as they are
			})
			st.softStyles, st.softTok = {}, {}
		end
	end
	return st.softField or nil
end

local function softVolume(st, key, effect, pass, cell, life, tint, extra)
	local field = softField(st)
	if not field or not (Species and Species[effect]) then
		return nil
	end
	extra = extra or {}
	local colour = tint[pass] or tint.dark or tint.emissive
	local style = { name = key, sheet = effect, library = LIB, pass = pass, cells = { cell }, life = life, tint = 1, first = 2,
		spin = extra.spin, rise = (extra.rise or cell * 0.05) / cell, reserve = extra.reserve, colour = colour, hot = pass == "emissive" }
	if style.hot then
		field.hotTint = colour
		field.cfg.hotCell = { cell, cell }
		field.cfg.hotLife = life
		field.cfg.hotBrightness = extra.brightness or 1.6
	else
		Soft.Reserve(field, colour, 1, style) -- claim the emitter at cast set-up, before the bursts
	end
	st.softStyles[key] = style
	return style
end

-- One emission point this frame: id names the point; the text before ':' (or the whole id) is its body's group.
local function softPuff(st, key, id, pos, r, alpha, gap, group)
	local field = st.softField
	local style = field and st.softStyles[key]
	if not style or alpha <= 0.003 then
		return
	end
	if gap and not style.gap then
		style.gap = gap
		if style.hot then
			field.cfg.hotGap = gap -- the move's glow points keep their own cadence
		end
	end
	local tok = st.softTok[id]
	if not tok then
		if group == nil then
			group = string.match(id, "^(.-):") or id
		end
		tok = Soft.Lobe(field, style.colour, style.hot, nil, style, group or nil)
		st.softTok[id] = tok
	end
	Soft.Place(tok, pos, r, alpha)
end

local function softFlush(st)
	if st.softField then
		Soft.Flush(st.softField, st.t or 0)
	end
end

-- A locked volume riding a moving body (its particles travel and roll with the holder); fed by `rate`.
local function rideVolume(st, effect, pass, cell, rate, life, tint, extra)
	if not (Flip and Flip.Volume and Species and Species[effect]) then
		return nil
	end
	local opts = { at = PARK, box = Vector3.one, size = cell, rate = rate, lifetime = life, color = tint, passes = { pass },
		spin = 40, rise = 0, locked = true, hero = pass == "dark", castId = st.castId, quality = st.quality, speciesId = KIT_ID }
	for k, v in extra or {} do
		opts[k] = v
	end
	local ok, h = pcall(Flip.Volume, LIB, effect, opts)
	if not ok then
		noteError(h)
		return nil
	end
	if h then
		table.insert(st.flips, h)
	end
	return h
end

-- Opacity of a whole volume (a riding body's fade and its warning factor).
local function volumeAlpha(h, alpha)
	if h and h.emitters then
		local seq = NumberSequence.new(1 - clamp01(alpha))
		for _, e in h.emitters do
			e.Transparency = seq
		end
	end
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

-- A wind scour on the floor: a sea-grey slab with a faint ocean streak in it (palette darks, no bright disc). Returns a
-- setter set(a, b, width, alpha, glow).
local function newScour(st, withLine)
	local slab = own(st, "Block", SCOUR, Enum.Material.SmoothPlastic, Vector3.one)
	local line = if withLine ~= false then own(st, "Block", OCEAN, Enum.Material.SmoothPlastic, Vector3.one) else nil
	return function(a, b, width, alpha, glow)
		local d = flat(b - a)
		local len = d.Magnitude
		if alpha <= 0.003 or len < 0.1 then
			if slab then
				slab.Transparency = 1
			end
			if line then
				line.Transparency = 1
			end
			return
		end
		local mid = (a + b) * 0.5
		local cf = CFrame.lookAlong(mid + UP * 0.1, d.Unit)
		if slab then
			slab.Size = Vector3.new(width, 0.16, len)
			slab.CFrame = cf
			slab.Transparency = 1 - 0.9 * alpha
		end
		if line then
			local g = glow or 0
			line.Size = Vector3.new(width * (0.18 + 0.2 * g), 0.2, len * 0.9)
			line.CFrame = cf * CFrame.new(0, 0.03, 0)
			line.Transparency = 1 - alpha * (0.45 + 0.4 * g)
		end
	end
end

-- A flat sea-grey ring on the floor (RingTorus): no bright floor disc.
local function floorRing(st, center, r0, r1, t0, t1, material)
	local h = mesh(st, "RingTorus", { material = material or Enum.Material.SmoothPlastic, color = SEA, outline = false, transparency = 0.35,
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
		h:SetSize(Vector3.new(2 * r, 0.6 * (1 - 0.5 * k), 2 * r))
		h:PivotTo(CFrame.new(center + UP * 0.25))
		h:SetTransparency(0.35 + 0.65 * k ^ 1.4)
		if k >= 1 then
			free(st, h)
			return false
		end
		return true
	end
end

-- A wing (or the avatar's hand): the posed wing group carries the flap and the cast pose; `out` studs along the wing
-- from its root (4.2 = near the tip on the atlas albatross). Falls back to CastOriginR/L, then the root.
local function wingPoint(st, side, out)
	if st.kind == "pet" then
		local model = st.model or companionModel(st.userId)
		st.model = model
		local rig = model and rigOf(model)
		local g = rig and rig.byName[if side > 0 then CHANNEL.wingR else CHANNEL.wingL]
		if g and g.pivot then
			return (g.pivot.CFrame * CFrame.new(side * (out or 4.2), 0.2, 0)).Position
		end
		local socket = model and findAttachment(model, if side > 0 then "CastOriginR" else "CastOriginL")
		if socket then
			return socket.WorldPosition
		end
		local root = model and model.PrimaryPart and model.PrimaryPart.CFrame
		if root then
			return (root * CFrame.new(side * (out or 4.2), 1.2, 0)).Position
		end
		return nil
	end
	return sourcePoint(st)
end

-- The wing wind: a white-gold streak sheaf trailing the sweeping wing (or the hand) during the stroke.
local function wingWind(st, side, t0, t1)
	local sheaf = mesh(st, "StreakSheaf", { material = NEON, color = GOLD, outline = false, size = Vector3.one, cframe = PARK })
	local last = nil
	addLayer(st, function(t)
		if not sheaf then
			return false
		end
		local p = wingPoint(st, side, 4.6)
		local on = envelope(t, t0, t1, 0.06, 0.12)
		if p and last and on > 0.01 and (p - last).Magnitude > 0.05 then
			local d = (p - last).Unit
			sheaf:SetSize(Vector3.new(1.3, 0.7, 5.5) * (0.6 + 0.4 * on))
			sheaf:PivotTo(CFrame.lookAlong(p - d * 2.2, d))
			sheaf:SetTransparency(1 - 0.85 * on)
		else
			hide(sheaf)
		end
		last = p
		stamp(st, "wingWind", on)
		return t < t1 + 0.05
	end)
end

-- ── Layers glyphs and lightning strikes (hook op "layers") ─────────────────────────────────────────
-- Glyph state per enemy, merged over every S54 caster this client sees: the last stamp time per layer. One live S54
-- cast (the newest) draws them: three stacked bars over the enemy (floor low, body middle, sky top), white gold when
-- held, sea grey when not; all three flash violet-white as the strike lands.
local glyphs = {} -- [enemyId string] = { floor = t?, body = t?, sky = t?, at = Vector3, struckAt = t?, window = s }
local glyphOwner = nil

local function enemyModel(id)
	for _, m in CollectionService:GetTagged("BatEnemy") do
		if tostring(m:GetAttribute("EnemyId")) == id then
			return m
		end
	end
	return nil
end

local function noteStamps(stamps, now, win)
	for id, s in stamps or {} do
		local g = glyphs[id] or {}
		glyphs[id] = g
		g.window = win or 6
		for _, name in { "floor", "body", "sky" } do
			if s[name] then
				g[name] = math.max(g[name] or 0, now)
			end
		end
		if typeof(s.at) == "Vector3" then
			g.at = s.at
		end
		if s.struck then
			g.struckAt = now
			g.floor, g.body, g.sky = nil, nil, nil
		end
	end
end

local function glyphLayer(st)
	local cap = if st.quality == "Reduced" then 6 else 12
	local bars = {} -- allocated on demand (only the glyph owner draws), so a cast with no stamped enemy costs nothing
	local function bar(i)
		if bars[i] == nil then
			bars[i] = own(st, "Block", SEA, NEON, Vector3.one) or false
		end
		return bars[i] or nil
	end
	local models = {}
	addLayer(st, function(t)
		local now = serverNow()
		local mine = glyphOwner == st
		local n = 0
		if mine then
			for id, g in glyphs do
				local win = g.window or 6
				local held = { floor = g.floor and now - g.floor <= win, body = g.body and now - g.body <= win, sky = g.sky and now - g.sky <= win }
				local flash = g.struckAt and now - g.struckAt < 0.6
				if not (held.floor or held.body or held.sky or flash) then
					glyphs[id] = nil
					continue
				end
				if n >= cap then
					break
				end
				local model = models[id]
				if model == nil or (model and not model.Parent) then
					model = enemyModel(id) or false
					models[id] = model
				end
				local top
				if model then
					local cf, size = model:GetBoundingBox()
					top = cf.Position + UP * (size.Y * 0.5 + 1.4)
				elseif g.at then
					top = g.at + UP * 6
				end
				if top then
					n += 1
					local face = towardCamera(top)
					for k, name in { "floor", "body", "sky" } do
						local b = bar((n - 1) * 3 + k)
						if b then
							local on = held[name]
							b.Size = Vector3.new(if k == 2 then 3.0 else 2.4, 0.42, 0.42)
							b.CFrame = CFrame.lookAlong(top + UP * ((k - 1) * 0.75), face)
							b.Color = if flash then BOLT elseif on then GOLD else SEA
							b.Transparency = if flash or on then 0.05 else 0.55
						end
					end
				end
			end
		end
		for i, b in bars do
			if b and i > n * 3 then
				b.Transparency = 1
			end
		end
		stamp(st, "layerGlyphs", n)
		return t < st.tailUntil
	end)
end

-- ── Bright bolts (phase 2, lead D5, 10 Dec): the approved F2 bolt helper (controllers/AbilitySoftLine) ─────────────
-- The BoltFork Neon meshes read as thin dark rods at 30 fps (evidence phase). Every bolt is now a Line.Bolt: a solid
-- jagged body with a white-hot middle (WHITE) inside a violet edge (BOLT_EDGE, the Decisions' violet-white lightning
-- deepened so the edge reads against the core), the shared BoltStrip strands and dark edge over it. Bolts are pooled per
-- cast (a leg holds its Beams until Line.End), so a Q striking a whole pack reuses the same few. Without the shared
-- module a bolt falls back to the old BoltFork mesh.
local Line = optional(controllers, "AbilitySoftLine")
local BOLT_EDGE = Color3.fromRGB(122, 98, 236) -- p2-bolt r1: 168,146,255 at the default body brightness saturated to plain white
local TINT_LINE = { emissive = BOLT_EDGE, core = WHITE, dark = SEA }

local function lineSet(st, floorY)
	if st.lines == nil then
		st.lines = false
		if Line and Line.Ready() then
			st.lines = Line.New({ castId = st.castId, quality = st.quality, speciesId = KIT_ID, floorY = floorY,
				colour = TINT_LINE, settings = { bodyBrightness = 1.6, brightness = 2.6 }, warning = function(p)
					return warningOpacity(p, true)
				end, onError = noteError })
		end
	end
	return st.lines or nil
end

-- A pooled bright bolt: { b = Line bolt } or { fork = BoltFork mesh } (fallback). forks: Full branch count.
local function takeBolt(st, floorY, forks)
	st.boltFree = st.boltFree or {}
	local bolt = table.remove(st.boltFree)
	if bolt then
		return bolt
	end
	local set = lineSet(st, floorY)
	if set then
		return { b = Line.Bolt(set, { width = 6, body = 3.2, forks = forks or 0, reducedForks = 0 }) }
	end
	return { fork = mesh(st, "BoltFork", { material = NEON, color = BOLT, outline = false, size = Vector3.one, cframe = PARK }) }
end

local function giveBolt(st, bolt)
	if bolt.b then
		Line.Hide(bolt.b)
	elseif bolt.fork then
		hide(bolt.fork)
	end
	table.insert(st.boltFree, bolt)
end

-- Draws the bolt from `top` down to `foot` at alpha `on` (0 hides it); grow 0..1 draws it from the top down.
local function poseBolt(bolt, top, foot, on, t, grow)
	if on <= 0.003 then
		if bolt.b then
			Line.Hide(bolt.b)
		elseif bolt.fork then
			hide(bolt.fork)
		end
		return
	end
	if bolt.b then
		local len = (top - foot).Magnitude
		Line.Pose(bolt.b, top, foot, { alpha = on, width = 6, body = 3.2, amp = math.max(1, len * 0.09), kink = 3, t = t,
			grow = grow or 1, taper = 0.6, forkAt = 0.35, forkLen = 0.3, spread = 34 })
	elseif bolt.fork then
		local h = (top - foot).Magnitude
		bolt.fork:SetSize(Vector3.new(0.60959 * h, h, 0.6))
		bolt.fork:PivotTo(CFrame.lookAlong(foot, towardCamera(foot)))
		bolt.fork:SetTransparency(1 - on)
	end
end

-- Line.End with the cast: shadows the keep part's finishState for every later part (onHits, step).
local finishStateBase = finishState
local function finishState(st)
	if st.lines then
		pcall(Line.End, st.lines)
		st.lines = false
	end
	return finishStateBase(st)
end

-- One lightning strike (op "layers"): a bright bolt 30 tall from the sky onto the struck enemy (white-hot core, violet
-- edge, AbilitySoftLine), the StormBolt bake, a scorch ring of the strike radius in sea grey and a brief violet light.
local function strikeAt(st, pos, radius)
	local bolt = takeBolt(st, pos.Y - 3, 0)
	local light = castLight(st, BOLT, 26)
	local t0 = st.t or serverNow()
	local lean = Vector3.new(hash2(pos.X, t0) - 0.5, 0, hash2(pos.Z, t0) - 0.5) * 6
	cue("LayersStrike", st, pos)
	sburst(st, "StormBolt", { at = CFrame.new(pos + UP * 12), size = 34, lifetime = 0.5, color = TINT_BOLT })
	burst(st, "Impact", "ShockRingGround", { at = CFrame.new(pos + UP * 0.3), size = radius * 2, lifetime = 0.5, color = TINT_FLOOR })
	addLayer(st, floorRing(st, pos, 1.5, radius * 0.95, t0, t0 + 0.6))
	addLayer(st, function(t)
		local k = t - t0
		local on = if k < 0.05 then 1 elseif k < 0.1 then 0.3 elseif k < 0.16 then 1 else 1 - window(k, 0.16, 0.45)
		poseBolt(bolt, pos + UP * 30 + lean, pos, on, t, 1) -- whole at once (a grow from k = 0 drew nothing in held frames)
		moveLight(light, pos + UP * 6, 3 * on)
		stamp(st, "strikeBolt", 30 * on)
		if k >= 0.5 then
			giveBolt(st, bolt)
			return false
		end
		return true
	end)
end

-- Reads every new CastPulse beat = "layers" of this cast: notes the stamps and draws each strike.
local function layersPulses(st)
	st.pulseSeen = 0
	addLayer(st, function(t)
		local list = st.pulses
		while st.pulseSeen < #list do
			st.pulseSeen += 1
			local p = list[st.pulseSeen]
			local l = type(p) == "table" and p.beat == "layers" and p.layers or nil
			if type(l) == "table" then
				noteStamps(l.stamps, serverNow(), l.window)
				for _, s in l.strikes or {} do
					if typeof(s.at) == "Vector3" then
						strikeAt(st, s.at, s.radius or 8)
					end
				end
			end
		end
		return t < st.tailUntil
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

-- A low floor front across a fan (thin sea-grey segments drawn inside the fan): it covers the fan at the first damaging
-- frame (law 10) and reads as the wing's downdraft on the floor, never as a bright disc.
local function fanFront(st, origin, dir, radius, half, from, to)
	local n = if st.quality == "Reduced" then 5 else 9
	local segs = {}
	for i = 1, n do
		segs[i] = own(st, "Block", SCOUR, Enum.Material.SmoothPlastic, Vector3.one)
	end
	local yaw0 = math.atan2(dir.X, dir.Z)
	return function(t)
		local fk = if t < from then 0 else window(t, from, to)
		local alpha = if t < from then 0 else 1 - window(t, to + 0.1, to + 0.35)
		local r = math.max(2, radius * easeOut(fk, 2)) * 0.92
		local span = half * 0.9
		local chord = 2 * r * math.sin(span / n) * 1.05
		for i, seg in segs do
			if seg then
				if alpha <= 0.003 then
					seg.Transparency = 1
				else
					local a = yaw0 - span + (i - 0.5) / n * 2 * span
					local radial = Vector3.new(math.sin(a), 0, math.cos(a))
					seg.Size = Vector3.new(1.2, 0.06, chord)
					seg.CFrame = CFrame.lookAlong(origin + radial * (r - 0.6) + UP * 0.12, radial:Cross(UP))
					seg.Transparency = 1 - 0.85 * alpha
				end
			end
		end
		stamp(st, "front", r * (1 - fk) * alpha)
	end
end

-- M1 · Primary sweep. Beats 1 and 2: one enormous wing sweeps and throws an upright wind crescent 30 wide (arch about
-- 15 tall over the floor) across the fan, rolling from the sweeping side to the other. Beat 3 (finisher): both wings
-- clap forward; a nested crescent rides the F-L sweep front outward, 18-21 tall, white-gold leading edge.
local function beatCrescent(st, side)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local radius = fp.radius or 30
	local half = rad((fp.angle or 140) / 2)
	local r0 = st.releaseAt
	local s0 = r0 - 0.08 -- the crescent leaves the wing before release so it spans the fan at release (law 10)
	local width = 30 -- roster: 30 wide
	local at = math.min(radius * 0.6, (width * 0.5) / math.max(0.3, math.sin(half))) -- the crescent's chord spans the fan here
	local cres = newCrescent(st)
	local front = fanFront(st, origin, dir, radius, half, s0, r0 + 0.02)
	local fired = false
	wingWind(st, side, st.windupAt + 0.05, r0 + 0.08)
	st.perform = function(t, motion)
		local load, strike, recover = swingWeights(t, st.windupAt, r0, 0.12, 0.25)
		-- the sweeping wing rises and swings back, then sweeps forward and down through the crescent
		wings(motion, 55, -35, load, side)
		wings(motion, -25, 45, strike, side)
		wings(motion, 10, 10, recover, side)
		wings(motion, 15, 0, load + strike, -side) -- the other wing braces
		pose(motion, "spine", rot(4, -side * 10, 0), load)
		pose(motion, "spine", rot(-6, side * 16, side * 8), strike)
		pose(motion, "head", rot(-4, side * 10, 0), strike)
		pose(motion, "tail", rot(14, -side * 16, 0), strike)
		lift(motion, 0.8, load + strike)
	end
	addLayer(st, function(t)
		front(t)
		if t < s0 then
			stamp(st, "wingLoad", window(t, st.windupAt, s0))
			return true
		end
		local k = easeOut(window(t, s0, r0 + 0.04), 2)
		local fade = window(t, r0 + 0.12, st.tailUntil)
		-- the crescent flies out from the wing to mid-fan and keeps drifting, rolling from the sweeping side
		local along = 3 + (at - 3) * k + 4 * fade
		local pos = origin + dir * along + right * side * 3 * (1 - k) + UP * 0.2
		local face = (toCamera(pos + UP * 6, -dir) * 0.75 - dir * 0.25)
		face = Vector3.new(face.X, face.Y * 0.4, face.Z).Unit
		local roll = side * (28 - 34 * k)
		local w = width * (0.45 + 0.55 * k) * (1 + 0.06 * fade)
		setCrescent(cres, pos, face, roll, w, 1 - fade ^ 1.2, 1 - fade)
		stamp(st, "crescent", w * 0.5 * k * (1 - fade))
		if not fired and t >= r0 then
			fired = true
			cue("WingSweep", st, pos)
			spray(st, pos + UP * 8, 22, 0.55)
			burst(st, "Impact", "ImpactFlash", { at = cameraFacing(pos + UP * 9), size = 6, lifetime = 0.2, color = TINT_GOLD })
		end
		return t < st.tailUntil
	end)
end

local function finisherCrescent(st)
	local origin, dir = frameOf(st)
	local fp = st.footprint or {}
	local radius = fp.radius or 38
	local half = rad((fp.angle or 160) / 2)
	local at = (type(st.parts[1]) == "table" and st.parts[1].at) or st.contactAt
	local dur = math.max(0.1, sweepOf(st))
	-- r1: three nested arcs standing upright behind the pack read as a rainbow. One nested crescent now leans 42 deg
	-- forward along the sweep and rolls 14 deg, a crescent wave travelling outward over the fan.
	local inner = newCrescent(st, { crest = crestColor(true) }) -- w02: the nested mesh's twin arcs still read as a rainbow
	local front = fanFront(st, origin, dir, radius, half, at - 0.02, at + dur)
	local light = castLight(st, GOLD, 22)
	wingWind(st, 1, st.windupAt + 0.05, at + 0.1)
	wingWind(st, -1, st.windupAt + 0.05, at + 0.1)
	st.perform = function(t, motion)
		local load, strike, recover = swingWeights(t, st.windupAt, st.releaseAt, 0.15, 0.3)
		-- both wings rise high and back, the body rears, then both clap forward and down
		turnBody(motion, 16, 0, load + 0.5 * strike)
		lift(motion, 1.6, load + strike)
		wings(motion, 70, -40, load)
		wings(motion, -30, 55, strike)
		wings(motion, 5, 10, recover)
		pose(motion, "head", rot(-12, 0, 0), strike)
		pose(motion, "tail", rot(22, 0, 0), load + strike)
		pose(motion, "legL", rot(-40, 0, 0), load + strike)
		pose(motion, "legR", rot(-40, 0, 0), load + strike)
	end
	addLayer(st, function(t)
		front(t)
		if t < st.releaseAt - 0.05 then
			stamp(st, "clapLoad", window(t, st.windupAt, st.releaseAt))
			return true
		end
		local k = window(t, at - 0.03, at + dur)
		local fade = window(t, at + dur + 0.05, st.tailUntil)
		-- the arch rides the sweep front: front radius r, the crescent chord follows the fan up to 36 wide
		local r = math.max(3, radius * easeOut(k, 1.4))
		local w = math.clamp(2 * r * math.sin(half) * 0.92, 10, 36)
		local along = math.max(1.5, r - 0.13 * w) -- the arch's front edge on the sweep front
		local pos = origin + dir * along + UP * 0.2
		local face = flat(-dir).Unit
		local lean = rad(34) -- w03: 52 deg laid it on the floor (picker frame 4 tall)
		face = face * math.cos(lean) + UP * math.sin(lean) -- the arch top leans forward, away from the camera
		setCrescent(inner, pos, face, 22, w, 1 - fade ^ 1.2, 1 - fade)
		stamp(st, "clapCrescent", w * 0.57 * math.cos(lean) * (1 - fade))
		moveLight(light, pos + UP * 10, 1.6 * (1 - fade))
		if t >= at and not st.launched then
			st.launched = true
			cue("WingClap", st, pos)
			spray(st, origin + dir * 6 + UP * 6, 34, 0.6, TINT_GOLD)
			burst(st, "Impact", "SpeedCone", { at = CFrame.lookAlong(origin + UP * 5, dir), size = 22, lifetime = 0.4, direction = dir })
		end
		if k >= 1 and not st.landed then
			st.landed = true
			haze(st, origin + dir * (radius * 0.8) + UP * 8, 30, 1.0)
		end
		return t < st.tailUntil
	end)
end

function Moves.M1(st)
	if st.finisher or st.beat == 3 then
		finisherCrescent(st)
	elseif st.beat == 2 then
		beatCrescent(st, -1)
	else
		beatCrescent(st, 1)
	end
end

-- E · Typhoon turn (SPIN, L-L sweep 0.75, dash 55). The albatross banks hard on its left wingtip and races down the lane;
-- a horizontal cyclone drum 24 across rolls just ahead of it like a drill. Rework r1 (lead, 3 Dec): the helix hoops read
-- as a wire spring end-on and passed over the camera. The drum is now a SOFT hero (cloud): a dark sea-grey core
-- cylinder rolling inside a locked Niagara cloud volume (EyewallCloud billows, slate cloud grey, riding and rolling with
-- the drum), CycloneDrum streak sheets spiralling gold on its surface, a few thin white-gold wind lines and a sea-grey
-- scour behind it. Its axis crosses the lane yawed 28 deg so the follow camera sees it three-quarter (an end face and
-- the rolling side), and it never comes nearer than 20 ahead of the cast origin (outside the camera).
local E_D = 24 -- studs: drum diameter (roster: 24 across)
local E_YAW = rad(28) -- the drum axis turned off the cross axis: a three-quarter cylinder from the follow camera
local E_MIN_AHEAD = 20 -- studs: the drum centre's nearest point ahead of the cast origin
local CLOUD_LIT = Color3.fromRGB(150, 158, 166) -- the cloud volume's tint (the baked dark pass is mid grey; lands slate)

function Moves.E(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local lane = (fp.parts and fp.parts[1]) or fp -- the MULTI lane part (it sweeps during the dash)
	if typeof(lane.origin) == "Vector3" then
		origin = lane.origin
	end
	local length = lane.length or fp.length or 95
	local width = lane.width or fp.width or 26
	local reduced = st.quality == "Reduced"
	local r0 = st.releaseAt
	local at = (type(st.parts[1]) == "table" and st.parts[1].at) or st.contactAt
	local dur = math.max(0.1, sweepOf(st))
	local drumLen = math.min(width, 26) * 0.96
	local axis = (right * math.cos(E_YAW) + dir * math.sin(E_YAW)).Unit
	-- the dark core: a slate log rolling inside the cloud (pooled BeamCylinder; w01's 0.58 d core hid the 12-stud cloud
	-- cells, w02's own Cylinder counted as a plain primitive)
	local core = mesh(st, "BeamCylinder", { material = Enum.Material.SmoothPlastic, color = Color3.fromRGB(58, 66, 78), outline = false, size = Vector3.one, cframe = PARK })
	local lines = nil -- id2: the gold WindLines read as wire hoops at t1.30 (r1 item 2); the CycloneDrum streak volume carries the spiral
	local cloud, streaks = nil, nil -- created at release (the volume fills the drum whole at once)
	local scour = newScour(st)
	local light = castLight(st, GOLD, 26)
	local spin = 0
	local lastT = nil
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, r0 - 0.05))
		local bank = smooth(window(t, r0 - 0.12, r0 + 0.05)) * (1 - smooth(window(t, at + dur, at + dur + 0.35)))
		-- load: wings raised and swept back, body low; bank: rolled 70 deg onto the left wingtip, wings full span
		wings(motion, 40, -25, load * (1 - bank))
		pose(motion, "spine", rot(-8, 0, 0), load * (1 - bank))
		bankBody(motion, 70, bank)
		lift(motion, 2.6, bank)
		wings(motion, 8, 12, bank)
		pose(motion, "head", rot(0, 0, -45), bank) -- the head stays level with the horizon
		pose(motion, "tail", rot(0, 18, 0), bank)
		glide(motion, bank)
	end
	addLayer(st, function(t)
		local dt = if lastT then math.max(0, t - lastT) else 0
		lastT = t
		if t < r0 - 0.06 then
			stamp(st, "bankLoad", window(t, st.windupAt, r0))
			return true
		end
		local grow = easeOut(window(t, r0 - 0.06, at + 0.12), 2)
		local k = window(t, at, at + dur)
		local fade = window(t, at + dur + 0.1, at + dur + 0.6)
		local tailFade = window(t, at + dur + 0.3, st.tailUntil)
		local d = E_D * (0.55 + 0.45 * grow) * (1 + 0.12 * fade)
		local frontAlong = math.max(d * 0.5, length * k)
		-- the drum stays ahead of the banked bird and at least E_MIN_AHEAD ahead of the origin, so it never rolls back
		-- over the follow camera; it rides the server front from the moment the front passes it
		local root = casterRoot(st)
		local birdAlong = if root then math.max(0, (root.Position - origin):Dot(dir)) else 0
		local centreAlong = math.max(frontAlong - d * 0.5, birdAlong + 2 + d * 0.5, E_MIN_AHEAD)
		local c = origin + dir * centreAlong + UP * (d * 0.5 + 0.2)
		spin += (7 + 5 * grow) * dt -- radians per second: the drum rolls forward like a drill
		local alpha = grow * (1 - fade)
		local warn = warningOpacity(c - UP * d * 0.4)
		-- frame: Y = the drum axis, rolled about it; X/Z the cross-section (the roll turns the leading face down)
		local fwd = UP:Cross(axis).Unit
		if fwd:Dot(dir) < 0 then
			fwd = -fwd
		end
		local rollCF = CFrame.fromMatrix(c, fwd, axis) * CFrame.Angles(0, spin, 0)
		if not st.launched then
			st.launched = true
			cue("TyphoonTurn", st, origin)
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(origin + UP * 0.3), size = 16, lifetime = 0.6, color = TINT_FLOOR })
			cloud = rideVolume(st, "EyewallCloud", "dark", if reduced then 34 else 30, if reduced then 16 else 26, 0.9,
				{ dark = CLOUD_LIT }, { reserve = if reduced then 16 else 40 })
			streaks = rideVolume(st, "CycloneDrum", "emissive", E_D * 0.9, if reduced then 4 else 7, 0.7, TINT_DEEPGOLD,
				{ brightness = 0.7, reserve = if reduced then 3 else 6 })
			if Flip and Flip.VolumeEmit then
				pcall(Flip.VolumeSet, cloud, rollCF, Vector3.new(d * 0.7, drumLen * 0.9, d * 0.7))
				pcall(Flip.VolumeEmit, cloud, if reduced then 8 else 14) -- the drum appears whole at release
			end
		end
		local box = Vector3.new(d * 0.72, drumLen * 0.88, d * 0.72)
		if Flip and Flip.VolumeSet then
			if cloud then
				pcall(Flip.VolumeSet, cloud, rollCF, box)
				volumeAlpha(cloud, alpha * warn)
			end
			if streaks then
				pcall(Flip.VolumeSet, streaks, rollCF, box * 1.05)
				volumeAlpha(streaks, alpha * warn)
			end
		end
		if core then
			if alpha * warn <= 0.003 then
				hide(core)
			else
				core:SetSize(Vector3.new(d * 0.4, drumLen * 0.8, d * 0.4))
				core:PivotTo(rollCF * CFrame.new(0, -drumLen * 0.4, 0)) -- BeamCylinder pivots at its base
				core:SetTransparency(1 - alpha * warn)
			end
		end
		if lines then
			if alpha * warn <= 0.003 then
				hide(lines)
			else
				lines:SetSize(Vector3.new(d * 1.02, drumLen * 0.8, d * 1.02))
				lines:PivotTo(rollCF * CFrame.new(0, -drumLen * 0.4, 0) * CFrame.Angles(0, -spin * 0.4, 0))
				lines:SetTransparency(1 - 0.55 * alpha * warn)
			end
		end
		stamp(st, "cycloneDrum", d * alpha)
		-- the scour behind the drum
		scour(origin, origin + dir * math.max(0.5, frontAlong - d * 0.3), width * 0.75, (1 - tailFade) * grow, 1 - k)
		stamp(st, "scour", frontAlong * (1 - tailFade))
		moveLight(light, c + UP * d * 0.3, 0.7 * alpha)
		if k >= 1 and not st.burstDone then
			st.burstDone = true
			local endPos = origin + dir * length
			cue("DrumBurst", st, endPos)
			if Flip and Flip.VolumeEnd then
				pcall(Flip.VolumeEnd, cloud)
				pcall(Flip.VolumeEnd, streaks)
			end
			sburst(st, "CycloneDrum", { at = CFrame.new(endPos + UP * 10), size = 46, lifetime = 0.8, color = TINT_GOLD })
			spray(st, endPos + UP * 8, 40, 0.8)
			haze(st, endPos + UP * 8, 44, 1.4)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(endPos + UP * 0.3), size = width * 1.4, lifetime = 0.7, color = TINT_FLOOR })
		end
		return t < st.tailUntil
	end)
end

-- F · Wind shear (WALL, D-S MULTI: knee part 1 floor, head part 2 body). Two flat layers of wind slide over each other
-- in opposite directions: a knee slab (two tiers of ocean-grey streaks at 0.8 and 2.6) turning one way and a head slab
-- (tiers at 8.5 and 12; white-gold upper tier, the 12+ hero) turning the other; white-gold glints spark along the seam
-- where they shear. The head slab's arc in the camera cone is culled (never between the camera and the bird).
function Moves.F(st)
	local origin = frameOf(st)
	local fp = st.footprint or {}
	local parts = fp.parts or {}
	local radius = (parts[1] and parts[1].radius) or fp.radius or 16
	local center = typeof(parts[1] and parts[1].origin) == "Vector3" and parts[1].origin or origin
	local reduced = st.quality == "Reduced"
	local r0 = st.releaseAt
	local at1, at2 = partAt(st, 1), partAt(st, 2)
	local per = if reduced then 5 else 8 -- own parts are capped per cast (Full 100, Reduced 45)
	-- r01: pooled StreakSheafs left the head slab unmeasured (hero 2.9) and a DiscRipple read as a bright floor disc.
	-- r03: standing blades read as a fence of panels round the caster. Each slab is now flat: a ring of own streak
	-- blades lying in the layer, banked 25 deg outward so the band reads from the follow camera 13 up (lit ocean-grey
	-- bodies, white-gold outer edges, a sea-grey shade under the head blades). Where the layers shear, thin wind
	-- vortices twist from the knee slab up through the head slab on the far side (the 12+ hero, measured from the floor).
	local tiers = {
		{ y = 1.0, w = 1.3, part = 1, dirn = 1, color = OCEAN, edge = GOLD },
		{ y = 2.8, w = 1.1, part = 1, dirn = 1, color = OCEAN, edge = nil },
		{ y = 8.0, w = 1.5, part = 2, dirn = -1, color = OCEAN, edge = GOLD, shade = true },
		{ y = 11.4, w = 1.3, part = 2, dirn = -1, color = CLOUD, edge = GOLD, shade = true },
	}
	local nVort = if reduced then 2 else 3
	local nVseg = if reduced then 7 else 8
	-- retrofit G01: the blades were own Blocks; each is now a StreakSheaf kit mesh (a sheaf of wind streaks) with a Neon
	-- BeamCylinder edge and a sea-grey sheaf shade. The vortices were stacks of own Blocks; each is now a slate
	-- FunnelTornado core inside a column of ShearStreaks smoke points (one group per vortex) with white-gold glow at the top.
	local vortices = {}
	for v = 1, nVort do
		vortices[v] = {
			core = mesh(st, "FunnelTornado", { material = Enum.Material.SmoothPlastic, color = OCEAN, outline = false, size = Vector3.one, cframe = PARK }),
		}
	end
	local function sheaf(color, material)
		return mesh(st, "StreakSheaf", { material = material or Enum.Material.SmoothPlastic, color = color, outline = false, size = Vector3.one, cframe = PARK })
	end
	for _, tier in tiers do
		tier.streaks = {}
		for j = 1, per do
			tier.streaks[j] = {
				h = sheaf(tier.color),
				e = if tier.edge and not (reduced and tier.y > 10) then mesh(st, "BeamCylinder", { material = NEON, color = tier.edge, outline = false, size = Vector3.one, cframe = PARK }) else nil,
				sh = if tier.shade and not reduced then sheaf(SEA) else nil,
				a0 = (j - 1) / per * 2 * math.pi + hash(j * 3.1 + tier.y) * 0.4,
				r = radius * (0.55 + 0.4 * hash(j * 7.7 + tier.y)),
			}
		end
	end
	local discs = {}
	-- r1 (lead): the wind layers are soft heroes: each slab's blades (the dark core) carry ShearStreaks volumes, slate
	-- wind for the knee layer, slate with white-gold glints for the head layer, born along the turning blades
	local SLATE = Color3.fromRGB(96, 104, 114) -- w02: lighter slate read as white scratches
	softVolume(st, "shearKnee", "ShearStreaks", "dark", if reduced then 22 else 18, 0.55, { dark = SLATE })
	softVolume(st, "shearHead", "ShearStreaks", "dark", if reduced then 22 else 18, 0.55, { dark = SLATE })
	softVolume(st, "shearVortex", "ShearStreaks", "dark", 16, 0.55, { dark = SLATE }, { spin = 60 }) -- retrofit G01: the vortex columns
	if not reduced then
		softVolume(st, "shearGold", "ShearStreaks", "emissive", 14, 0.45, TINT_DEEPGOLD, { brightness = 0.8 })
	end
	local light = castLight(st, GOLD, 24)
	local glintAt = 0
	local angle = { 0, 0 }
	local lastT = nil
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, r0 - 0.05))
		local s1 = smooth(window(t, at1 - 0.08, at1 + 0.05)) * (1 - smooth(window(t, at2, at2 + 0.1)))
		local s2 = smooth(window(t, at2 - 0.06, at2 + 0.06)) * (1 - smooth(window(t, at2 + 0.3, st.tailUntil)))
		-- hover with the wings flat; they scissor: right forward / left back for the knee slab, reversed for the head slab
		lift(motion, 2.2, load + s1 + s2)
		wings(motion, 30, -20, load * (1 - s1))
		wings(motion, 0, 40, s1, 1)
		wings(motion, 0, -30, s1, -1)
		wings(motion, 0, -30, s2, 1)
		wings(motion, 0, 40, s2, -1)
		pose(motion, "tail", rot(0, 18, 0), s1)
		pose(motion, "tail", rot(0, -18, 0), s2)
		pose(motion, "spine", rot(0, 10, 0), s1)
		pose(motion, "spine", rot(0, -10, 0), s2)
		glide(motion, load + s1 + s2)
	end
	addLayer(st, function(t)
		local dt = if lastT then math.max(0, t - lastT) else 0
		lastT = t
		if t < r0 - 0.06 then
			stamp(st, "shearLoad", window(t, st.windupAt, r0))
			return true
		end
		local toCam = towardCamera(center)
		local fade = window(t, st.tailUntil - 0.45, st.tailUntil)
		local best = 0
		for i = 1, 2 do
			angle[i] += (if i == 1 then 1 else -1) * 3.2 * dt
		end
		for _, tier in tiers do
			local pAt = if tier.part == 1 then at1 else at2
			local grow = easeOut(window(t, pAt - 0.08, pAt + 0.02), 2) -- full radius by the part's first damaging frame
			local alpha = grow * (1 - fade)
			local a = angle[tier.part]
			for _, s in tier.streaks do
				if s.h then
					local az = s.a0 + a
					local radial = Vector3.new(math.cos(az), 0, math.sin(az))
					local r = s.r * (0.3 + 0.7 * grow)
					local pos = center + radial * r + UP * tier.y
					local culled = tier.part == 2 and (radial:Dot(toCam) > math.cos(rad(40)) or nearCamera(pos, 10))
					if alpha <= 0.003 or culled then
						hide(s.h)
						hide(s.e)
						hide(s.sh)
					else
						local tangent = radial:Cross(UP) * tier.dirn
						local len = 7 + 0.45 * r -- r06: long thin streaks, not planks
						-- lookAlong(tangent): X points outward or inward by the turn direction; bank the outer edge up
						local cf = CFrame.lookAlong(pos, tangent)
						local outward = if cf.RightVector:Dot(radial) > 0 then 1 else -1
						cf = cf * CFrame.Angles(0, 0, rad(25) * outward)
						s.h:SetSize(Vector3.new(tier.w, 0.55, len))
						s.h:PivotTo(cf)
						s.h:SetTransparency(1 - 0.8 * alpha)
						local key = if tier.part == 1 then "shearKnee" else "shearHead"
						softPuff(st, key, key .. tier.y .. ":" .. tostring(s.a0), pos, len * 0.35, alpha, 0.14, false) -- one slab: ungrouped, born across the layer as before
						if tier.edge and tier.part == 2 then
							softPuff(st, "shearGold", "g" .. tier.y .. ":" .. tostring(s.a0), pos + UP * 0.4, len * 0.25, alpha, 0.2) -- grouped by tier (the glow emitter also serves the reserve and vortex groups)
						end
						if s.e then
							-- a BeamCylinder's axis is Y from its base: lay it along the blade (-Z), base at the back end
							s.e:SetSize(Vector3.new(0.55, len * 1.02, 0.55)) -- round Neon reads dimmer than the 0.4 block it replaced
							s.e:PivotTo(cf * CFrame.new(outward * tier.w * 0.5, 0.05, len * 0.51) * CFrame.Angles(-math.pi / 2, 0, 0))
							s.e:SetTransparency(1 - alpha)
						end
						if s.sh then
							s.sh:SetSize(Vector3.new(tier.w * 1.3, 0.45, len * 1.06))
							s.sh:PivotTo(cf * CFrame.new(0, -0.45, 0))
							s.sh:SetTransparency(1 - 0.55 * alpha)
						end
					end
				end
			end
			if tier.part == 2 then
				best = math.max(best, tier.y * alpha)
			end
		end
		stamp(st, "headSlab", best)
		-- the shear vortices: twisting stacks of short blades from the knee slab to the head slab's top, on the far half
		-- (never in the camera's half), turning with the head slab
		local vA = easeOut(window(t, at2 - 0.08, at2 + 0.06), 2) * (1 - fade)
		local awayAz = math.atan2(-toCam.Z, -toCam.X)
		local vTop = 0
		for v, vx in vortices do
			local az = awayAz + ((v - 0.5) / nVort - 0.5) * rad(150) + angle[2] * 0.15
			local radial = Vector3.new(math.cos(az), 0, math.sin(az))
			local base = center + radial * radius * 0.72
			local spinDir = if v % 2 == 0 then 1 else -1
			if vA <= 0.003 then
				hide(vx.core)
			else
				local top = 0.6 + 12 * (0.4 + 0.6 * vA)
				-- the funnel core: 40-50% of the column's width, turning on its axis (a radial mesh: spin reads as flow)
				if vx.core then
					vx.core:SetSize(Vector3.new(2.2, top, 2.2))
					vx.core:PivotTo(CFrame.new(base) * CFrame.Angles(0, t * 9 * spinDir, 0))
					vx.core:SetTransparency(1 - 0.9 * vA)
				end
				-- the same twisting points the blocks stood on, now smoke points of the column (group v)
				for k = 1, nVseg do
					local y = 0.6 + (k - 0.5) * (12 / nVseg) * (0.4 + 0.6 * vA)
					local spinA = t * 9 * spinDir + k * 0.8
					local orbit = Vector3.new(math.cos(spinA), 0, math.sin(spinA)) * (0.5 + 0.12 * k)
					local hotSeg = k > nVseg - 3
					if hotSeg and not reduced then
						softPuff(st, "shearGold", "v" .. v .. ":" .. k, base + orbit + UP * y, 1.6, vA, 0.2)
					end
					softPuff(st, "shearVortex", "x" .. v .. ":" .. k, base + orbit + UP * y, 1.6 + 0.12 * k, vA, 0.18)
				end
				vTop = math.max(vTop, top + 0.85)
			end
		end
		stamp(st, "shearVortex", vTop)
		for _, dsk in discs do
			if dsk.h then
				local grow = easeOut(window(t, at1 - 0.08, at1 + 0.02), 2)
				local rr = radius * 0.95 * grow
				if rr < 0.5 then
					hide(dsk.h)
				else
					dsk.h:SetSize(Vector3.new(2 * rr, 0.08, 2 * rr))
					dsk.h:PivotTo(CFrame.new(center + UP * dsk.y) * CFrame.Angles(0, angle[1] * 0.5, 0))
					dsk.h:SetTransparency(0.25 + 0.75 * fade)
				end
			end
		end
		-- glints along the seam where the slabs shear (white gold at 5 up, never in the camera cone)
		if t >= at2 and t < st.tailUntil - 0.4 and t - glintAt > (if reduced then 0.16 else 0.08) then
			glintAt = t
			local az = hash(t * 13.7) * 2 * math.pi
			local radial = Vector3.new(math.cos(az), 0, math.sin(az))
			if radial:Dot(toCam) < 0.6 then
				spray(st, center + radial * radius * (0.5 + 0.4 * hash(t * 5.3)) + UP * 5.2, 9, 0.35, TINT_GOLD)
			end
		end
		moveLight(light, center + UP * 6, 0.6 * (1 - fade) * window(t, at1, at1 + 0.1))
		if t >= at1 and not st.knee then
			st.knee = true
			cue("ShearKnee", st, center)
			sburst(st, "ShearStreaks", { at = CFrame.new(center + UP * 1.6), size = radius * 2.3, loopFor = math.max(0.3, at2 + 0.5 - t), color = TINT })
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(center + UP * 0.3), size = radius * 2, lifetime = 0.6, color = TINT_FLOOR })
		end
		if t >= at2 and not st.head then
			st.head = true
			cue("ShearHead", st, center)
			sburst(st, "ShearStreaks", { at = CFrame.new(center + UP * 10), size = radius * 2.3, loopFor = math.max(0.3, st.tailUntil - 0.4 - t), color = TINT_GOLD })
			haze(st, center + UP * 6, 30, 1.0)
		end
		return t < st.tailUntil
	end)
end

-- R · Dynamic soar (DIVE, F-M at the dive end -8, sweep 0.35; dive 26, height 16). It climbs on the wind (body pitched
-- up, wings high), wheels at the top (a banked turn), and comes down in a long shallow pass. Rework r1 (lead, 3 Dec): the
-- wake read as one tilted glass panel. The wake is now layered curling wind rising off the pass line: a row of breaking
-- wind curls (WaveCurl cores in slate ocean grey, a lower darker curl in front of each in Full) standing along the
-- bird's recorded path, each as tall as the pass above it (20 near the top of the climb, low at the pull-out), turned
-- across the view so they never read end-on, white-gold crests on their lips, and soft WakeSpray volumes (slate spray
-- with gold-lit crest spray) rising off them. At the pull-out the downwash runs out across the fan as a low curling
-- front (WaveFront) on the server sweep front.
local R_SEGS = 6

function Moves.R(st)
	local fp = st.footprint or {}
	local origin = typeof(fp.origin) == "Vector3" and fp.origin or (st.origin or Vector3.zero)
	local dir = typeof(fp.direction) == "Vector3" and unitFlat(fp.direction, st.direction) or st.direction
	local radius = fp.radius or 32
	local half = rad((fp.angle or 140) / 2)
	local reduced = st.quality == "Reduced"
	local r0 = st.releaseAt
	local at = (type(st.parts[1]) == "table" and st.parts[1].at) or st.contactAt
	local dur = math.max(0.1, sweepOf(st))
	local moveFrom, moveTo = r0 - 0.5, r0 + 0.3
	local nSeg = if reduced then 4 else R_SEGS
	local segs = {}
	local rightV = dir:Cross(UP).Unit
	for i = 1, nSeg do
		segs[i] = {
			curl = mesh(st, "WaveCurl", { material = Enum.Material.SmoothPlastic, color = OCEAN, outline = false, size = Vector3.one, cframe = PARK }), -- w03: (74,82,92) read navy
			low = if not reduced then mesh(st, "WaveCurl", { material = Enum.Material.SmoothPlastic, color = Color3.fromRGB(62, 70, 80), outline = false, size = Vector3.one, cframe = PARK }) else nil,
			crest = mesh(st, "BeamCylinder", { material = NEON, color = GOLD, outline = false, size = Vector3.one, cframe = PARK }), -- retrofit G01: was an own Neon Block
			born = nil,
		}
	end
	softVolume(st, "wake", "WakeSpray", "dark", if reduced then 34 else 30, 0.9, { dark = Color3.fromRGB(150, 158, 166) }, { rise = 4 })
	softVolume(st, "wakeGold", "WakeSpray", "emissive", 18, 0.6, TINT_DEEPGOLD, { brightness = 0.9, rise = 3 })
	-- retrofit G01: the wheel loop's body was own Blocks and its edge own Neon Blocks. The body is now WakeSpray smoke points
	-- on the same arc (one group per pair of points), the edge Neon BeamCylinder chords.
	softVolume(st, "loop", "WakeSpray", "dark", 16, 0.8, { dark = Color3.fromRGB(150, 158, 166) }, { rise = 1 })
	local nLoop = if reduced then 8 else 16
	local loop = {}
	for i = 1, nLoop do
		loop[i] = { edge = mesh(st, "BeamCylinder", { material = NEON, color = GOLD, outline = false, size = Vector3.one, cframe = PARK }) }
	end
	local path = {}
	local downwash = mesh(st, "WaveFront", { material = Enum.Material.SmoothPlastic, color = Color3.fromRGB(48, 64, 82), outline = false, size = Vector3.one, cframe = PARK })
	local crest = mesh(st, "WaveFront", { material = NEON, color = GOLD, outline = false, size = Vector3.one, cframe = PARK })
	local front = fanFront(st, origin, dir, radius, half, at - 0.02, at + dur)
	local light = castLight(st, GOLD, 24)
	local apex = nil
	st.perform = function(t, motion)
		local climb = smooth(window(t, st.windupAt, moveFrom)) * (1 - smooth(window(t, moveFrom + 0.05, moveFrom + 0.25)))
		local wheel = window(t, moveFrom, moveFrom + 0.3)
		local dive = smooth(window(t, moveFrom + 0.2, moveFrom + 0.35)) * (1 - smooth(window(t, moveTo - 0.15, moveTo)))
		local flare = smooth(window(t, moveTo - 0.15, moveTo)) * (1 - smooth(window(t, moveTo + 0.3, st.tailUntil)))
		-- climb: nose up, wings high; wheel: a banked turn at the top; dive: nose down, wings swept; flare: wings forward
		turnBody(motion, 35, 0, climb)
		wings(motion, 45, -10, climb)
		lift(motion, 3.5, climb)
		if wheel > 0 and wheel < 1 then
			local w = math.sin(math.pi * wheel)
			bankBody(motion, -55, w)
			turnBody(motion, 0, -360 * smooth(wheel), 1)
		end
		turnBody(motion, -24, 0, dive)
		wings(motion, 10, -40, dive)
		glide(motion, dive)
		turnBody(motion, 20, 0, flare)
		wings(motion, 35, 35, flare)
		pose(motion, "tail", rot(25, 0, 0), flare)
		pose(motion, "legL", rot(35, 0, 0), flare)
		pose(motion, "legR", rot(35, 0, 0), flare)
	end
	addLayer(st, function(t)
		local root = casterRoot(st)
		if t < moveFrom - 0.05 then
			stamp(st, "climbLoad", window(t, st.windupAt, moveFrom))
			return true
		end
		-- record the bird's path through the move (the wake is laid where it actually flew)
		if root and t <= moveTo + 0.05 then
			local p = root.Position
			if #path == 0 or (p - path[#path]).Magnitude > 0.6 then
				table.insert(path, p)
			end
			if not apex or p.Y > apex.Y then
				apex = p
			end
		end
		if not st.climbed then
			st.climbed = true
			cue("SoarClimb", st, (root and root.Position) or origin)
			spray(st, ((root and root.Position) or origin) + UP * 3, 16, 0.6)
		end
		local fade = window(t, at + dur + 0.1, st.tailUntil)
		local alpha = window(t, moveFrom, moveFrom + 0.1) * (1 - fade)
		-- the wake: nSeg curls on a diagonal across the fan ahead (w02: stations on the recorded path stood beside the
		-- follow camera, since the pet climbs from its spot behind the avatar): from the far side of the fan, where the
		-- pass begins high (20 tall), to the pull-out near side (low); each rises as the pass sweeps over it; turned
		-- across the view (three-quarter, never end-on)
		local top = 0
		local camera = Workspace.CurrentCamera
		local camRight = if camera then flat(camera.CFrame.RightVector) else rightV
		camRight = if camRight.Magnitude > 1e-3 then camRight.Unit else rightV
		local wakeFrom = origin + dir * (radius * 0.75) - rightV * (radius * 0.45)
		local wakeTo = origin + dir * (radius * 0.35) + rightV * (radius * 0.4)
		local passK = window(t, moveFrom + 0.15, moveTo + 0.05)
		for i, sg in segs do
			local u = (i - 0.5) / nSeg
			local p = nil
			if passK >= u * 0.9 then
				p = wakeFrom:Lerp(wakeTo, u) + UP * ((st.floorY or 0) + 16 * (1 - u) + 1 - wakeFrom.Y)
			end
			local camFade = 1
			if p and not sg.born then
				sg.born = t
			end
			local a2 = alpha * camFade
			if not p or a2 <= 0.003 then
				hide(sg.curl)
				hide(sg.low)
				hide(sg.crest)
			else
				local floorY = st.floorY or 0
				local base = Vector3.new(p.X, floorY, p.Z)
				local rise = easeOut(clamp01((t - sg.born) / 0.45), 2)
				local h = math.clamp(4 + (p.Y - floorY), 5, 20) * (0.35 + 0.65 * rise)
				local wdt = 9 + 2 * hash(i * 3.7)
				local cf = CFrame.fromMatrix(base, camRight, UP) * CFrame.Angles(0, rad(18 * (hash(i * 5.1) - 0.5)), 0)
				if sg.curl then
					sg.curl:SetSize(Vector3.new(wdt, h, h * 0.7))
					sg.curl:PivotTo(cf)
					sg.curl:SetTransparency(1 - 0.92 * a2)
				end
				if sg.low then
					sg.low:SetSize(Vector3.new(wdt * 0.8, h * 0.5, h * 0.36))
					sg.low:PivotTo(cf * CFrame.new(1.5, 0, 2.5)) -- in front (toward the camera), offset: the second layer
					sg.low:SetTransparency(1 - 0.9 * a2)
				end
				local lip = (cf * CFrame.new(0, h * 0.93, -h * 0.15)).Position
				if sg.crest then
					-- the BeamCylinder's Y axis laid along camRight, base at the lip's left end
					sg.crest:SetSize(Vector3.new(0.6, wdt * 0.85, 0.6))
					sg.crest:PivotTo(CFrame.fromMatrix(lip - camRight * (wdt * 0.425), camRight, UP) * CFrame.Angles(0, 0, -math.pi / 2))
					sg.crest:SetTransparency(1 - a2)
				end
				softPuff(st, "wake", "w" .. i, (cf * CFrame.new(0, h * 0.7, -h * 0.1)).Position, h * 0.45, a2, 0.22)
				softPuff(st, "wakeGold", "g" .. i, lip + UP * 0.6, h * 0.25, a2, 0.28, false)
				top = math.max(top, h)
			end
		end
		stamp(st, "wakeRibbon", top * alpha)
		-- the wheel: a vertical loop of wind across the lane, drawn on around the apex as the bird turns at the top
		local loopK = if apex then window(t, moveFrom - 0.1, moveFrom + 0.3) else 0
		local loopR = 6
		for i, lp in loop do
			local u = (i - 0.5) / nLoop
			local on = alpha * (if u <= loopK then 1 else 0)
			if on <= 0.003 or not apex then
				hide(lp.edge)
			else
				local ang = u * 2 * math.pi
				local c0 = apex + rightV * 16 + UP * (loopR - 1)
				local radial = rightV * math.sin(ang) - UP * math.cos(ang)
				local p = c0 + radial * loopR
				local chord = 2 * loopR * math.sin(math.pi / nLoop) * 1.1
				local cf = CFrame.fromMatrix(p, dir, radial)
				softPuff(st, "loop", "L" .. math.ceil(i / 2) .. ":" .. i, p, 1.9, on, 0.2)
				if lp.edge then
					-- the chord runs along cf's Z: the BeamCylinder's Y axis turned onto it, base at the chord's start
					lp.edge:SetSize(Vector3.new(0.6, chord, 0.6))
					lp.edge:PivotTo(cf * CFrame.new(1.6, -0.1, -chord * 0.5) * CFrame.Angles(math.pi / 2, 0, 0))
					lp.edge:SetTransparency(1 - on)
				end
				top = math.max(top, p.Y + 0.3 - (st.floorY or 0))
			end
		end
		stamp(st, "wheelLoop", if apex then (apex.Y + 2 * loopR - (st.floorY or 0)) * alpha * loopK else 0)
		-- the downwash front across the fan on the sweep (its crest on the server front)
		if t >= at - 0.02 then
			local k = window(t, at - 0.02, at + dur)
			local r = math.max(2, radius * easeOut(k, 1.5)) * 0.97
			local s = r / 0.604
			local hgt = math.min(0.29 * s, 7)
			local a2 = (1 - window(t, at + dur, at + dur + 0.5)) * (1 - fade)
			local cf = CFrame.lookAlong(origin + UP * 0.1, dir)
			if downwash then
				downwash:SetSize(Vector3.new(s * 0.98, hgt, 0.33558 * s))
				downwash:PivotTo(cf)
				downwash:SetTransparency(1 - 0.8 * a2)
			end
			if crest then
				crest:SetSize(Vector3.new(s, hgt * 1.08, 0.33558 * s * 1.01))
				crest:PivotTo(cf * CFrame.new(0, 0.15, 0))
				crest:SetTransparency(1 - 0.4 * a2)
			end
			stamp(st, "downwash", hgt * a2)
			front(t)
		end
		moveLight(light, (root and root.Position) or origin, 0.7 * alpha)
		if t >= at and not st.pulled then
			st.pulled = true
			local p = (root and root.Position) or origin
			cue("SoarPullOut", st, p)
			spray(st, p + dir * 4 + UP * 2, 30, 0.6)
			haze(st, origin + dir * radius * 0.8 + UP * 6, 20, 1.0) -- rwfull4: 36 at half the fan filled the lower frame dark (camera side)
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(origin + UP * 0.3), size = radius * 1.6, lifetime = 0.7, color = TINT_FLOOR })
		end
		return t < st.tailUntil
	end)
	addLayer(st, floorRing(st, origin + dir * 6, 4, radius * 0.6, at, at + 0.8))
end

-- ── Q set piece: a storm grade, one per client ───────────────────────────────────────────────────────────────
-- Through the shared SkySetPiece arbiter (b4sky): it captures the base once for every overlapping sky cast and restores
-- it when the last one ends. The storm grade dims and cools the scene; the calm lifts it warm toward the sunshaft.
local SkySetPiece = optional(controllers, "SkySetPiece")
local ashSky = nil

local function acquireSky(st, center)
	if ashSky and not ashSky.done then
		if st.tailUntil > ashSky.untilAt then
			ashSky.untilAt = st.tailUntil
		end
		return ashSky
	end
	local sk = { castId = st.castId, center = center, startAt = st.windupAt + 0.2, fullAt = st.windupAt + 1.0, untilAt = st.tailUntil,
		calmFrom = math.huge, calmTo = math.huge, reduced = st.quality == "Reduced" }
	local piece = SkySetPiece and SkySetPiece.Push("S54") or nil
	if not piece then
		return nil
	end
	sk.piece = piece
	sk.base = { Brightness = piece:Base("Lighting", "Brightness"), Ambient = piece:Base("Lighting", "Ambient"),
		OutdoorAmbient = piece:Base("Lighting", "OutdoorAmbient") }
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
	-- r03: on real time the grade ran out while the gate held the cast clock (held frames showed no storm); the owning
	-- cast's clock (hit-stop and holds aware) drives it, real time once that cast is gone
	now = clockOf(sk.castId)
	if now > sk.untilAt + 0.05 then
		endSky(sk)
		return
	end
	local on = smooth(window(now, sk.startAt, sk.fullAt))
	local off = smooth(window(now, sk.untilAt - 0.8, sk.untilAt))
	local camera = Workspace.CurrentCamera
	local d = if camera then (camera.CFrame.Position - sk.center).Magnitude else 0
	local near = 1 - clamp01((d - 130) / 60)
	-- r02: deepest in the calm, lighter at contact (the picker held a near-black contact frame); on^2 ramps it
	local amount = math.min(on * on, 1 - off) * near
	-- r1 w06: the grade eases 35% once the far wall starts, so the identity (eyewall / calm) out-covers the far wall's tail
	amount *= 1 - 0.35 * smooth(window(now, sk.calmTo + 0.2, sk.calmTo + 0.6))
	local calm = smooth(window(now, sk.calmFrom - 0.1, sk.calmFrom + 0.2)) * (1 - smooth(window(now, sk.calmTo, sk.calmTo + 0.35))) * near
	sk.amount = amount
	-- Storm grade: darker, cooler and desaturated toward ocean grey; the calm lifts it warm toward the sunshaft's white
	-- gold while the darkness holds (the gold reads against it). Lighting only through the arbiter; a light Atmosphere
	-- (never heavy: far lines must stay visible past 25 studs).
	-- r01: a ColorCorrection-only grade left the field bright yellow-green; the storm now also drops Lighting.Brightness
	-- and the ambients toward sea grey (the calm keeps the dark and warms the tint toward the shaft).
	-- r07: a strong cool tint turned every white neon grey-blue (no white core at the peak): a mild tint only
	local cool = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(222, 230, 242), amount)
	local a = sk.atmo
	local b = sk.base
	local lighting = nil
	if b and b.Brightness then
		lighting = { Brightness = b.Brightness + (math.min(b.Brightness, 1.3) - b.Brightness) * amount }
		if b.Ambient then
			lighting.Ambient = b.Ambient:Lerp(Color3.fromRGB(78, 88, 104), amount)
		end
		if b.OutdoorAmbient then
			lighting.OutdoorAmbient = b.OutdoorAmbient:Lerp(Color3.fromRGB(92, 104, 122), amount)
		end
	end
	sk.piece:Set({
		Lighting = lighting,
		ColorCorrection = { Saturation = -0.4 * amount, Brightness = (if sk.reduced then -0.08 else -0.12) * amount,
			Contrast = 0.15 * amount, TintColor = cool:Lerp(Color3.fromRGB(255, 246, 228), 0.7 * calm) },
		Atmosphere = a and {
			Color = a.Color:Lerp(Color3.fromRGB(92, 104, 118), amount),
			Decay = a.Decay:Lerp(Color3.fromRGB(40, 50, 62), amount),
			Haze = a.Haze + (1.0 - a.Haze) * amount,
			Glare = a.Glare + (0 - a.Glare) * amount,
			Density = a.Density + (math.max(a.Density, 0.28) - a.Density) * amount,
		} or nil,
	})
end

-- Q · Eye crossing (SKY, MULTI: D-XL rain, D-XL eyewall sweep, three L-XL lanes for the far eyewall). Framing and
-- timeline in the PROGRESS Decisions. Wind-up: the albatross spirals up on full wings, the storm grade closes in and a
-- cloud disc 150 across turns overhead (cloud billows and turning cloud arms at 36-40 up around an open eye). Part 1:
-- rain bands sweep in over the field. Part 2: the eyewall, a ring of rolling cloud drums 50 tall, opens from the eye and
-- crosses the field outward on the server sweep (its arc in the camera's cone is lowered to a floor scud line). Calm:
-- a white-gold sunshaft in the eye, rain stops, half a second of silence (the identity frame). Parts 3-5: the far
-- eyewall, a straight wall of the same drums 87 wide, crosses back from 110 out toward the caster face-on with
-- violet-white lightning in it; it sinks and dissolves before it reaches the caster's line.
local Q_DRUM_TOP = 47 -- studs: the top of a drum's upper billow (the flipbook crowns carry it to ~50)
local Q_DISC_Y = 38 -- studs: the overhead cloud disc (visible over the far field; the camera stays below it)
local Q_DISC_R = 75 -- studs: 150 across

-- A cloud drum (r1, lead: the eyewall cloud is a soft hero): a dark sea-grey core column (own Cylinder) inside two or
-- three stacked cloud lobes that are emission points of the ring's EyewallCloud volumes (the lowest lobe darkest), and on
-- the eye side a white-gold lit lobe (the gold emissive volume). r01-r08 drew the lobes as own Ball parts, which read
-- as balloons (owner rule 3 Dec). Returns set(base, scale, alpha, low, spin, inward): base = floor point, scale 0..1 of
-- the full height, low = only the floor scud (the camera arc). soft = false draws the core only (the far wall's cloud
-- is one riding volume).
local DRUM_LOBES = {
	{ y = 9, r = 9, key = "ringBase" },
	{ y = 24, r = 8.5, key = "ringCloud" },
	{ y = 39.5, r = 7.5, key = "ringCloud" },
}

local function newDrum(st, reduced, rim, id, soft)
	-- w02: own Cylinder cores counted as plain primitives; the core is a pooled BeamCylinder (axis Y, pivot at its base)
	local core = mesh(st, "BeamCylinder", { material = Enum.Material.SmoothPlastic, color = Color3.fromRGB(66, 76, 88), outline = false, size = Vector3.one, cframe = PARK })
	local roll = math.random() * 2 * math.pi
	return function(base, scale, alpha, low, spin, inward)
		if core then
			if alpha <= 0.003 or scale <= 0.01 then
				hide(core)
			elseif low then
				core:SetSize(Vector3.new(7, 2.4, 7))
				core:PivotTo(CFrame.new(base))
				core:SetTransparency(1 - 0.8 * alpha)
			else
				-- w01: 8-wide cores read as one black wall behind the field; a thin spine inside the cloud
				local hgt = 20 * scale -- w04: 26 poked out above the lobes as dark poles
				core:SetSize(Vector3.new(3.5, hgt, 3.5))
				core:PivotTo(CFrame.new(base + UP * 2))
				core:SetTransparency(1 - alpha)
			end
		end
		if soft == false or low or alpha <= 0.003 or scale <= 0.01 then
			return
		end
		for i, b in DRUM_LOBES do
			if not (reduced and i == 2) then
				local ph = roll + (spin or 0) * (if i % 2 == 0 then -1.3 else 1) + i * 2.1
				local wob = Vector3.new(math.cos(ph), 0, math.sin(ph)) * 2.2
				local key = if reduced then "ringCloud" else b.key
				softPuff(st, key, id .. ":" .. i, base + UP * (b.y * scale) + wob, b.r * (0.55 + 0.45 * scale), alpha, 0.3)
			end
		end
		if rim and inward and not reduced then
			softPuff(st, "ringGold", id .. ":rim", base + UP * (20 * scale) + inward * 6, 7, alpha, 0.25, false) -- glints across the eyewall front (ungrouped, as before)
		end
	end
end

function Moves.Q(st)
	local fp = st.footprint or {}
	local partsFp = fp.parts or {}
	local p1 = partsFp[1] or {}
	local center = typeof(p1.origin) == "Vector3" and p1.origin or (typeof(fp.origin) == "Vector3" and fp.origin) or (st.origin or Vector3.zero)
	local fieldR = p1.radius or 40
	local reduced = st.quality == "Reduced"
	local w0, r0 = st.windupAt, st.releaseAt
	local rainAt = partAt(st, 1)
	local wall1At = partAt(st, 2)
	local wall1Dur = (partsFp[2] and partsFp[2].sweep and partsFp[2].sweep.duration) or 0.9
	local wall2At = partAt(st, 3)
	local wall2Dur = (partsFp[3] and partsFp[3].sweep and partsFp[3].sweep.duration) or 0.9
	local calmFrom, calmTo = wall1At + wall1Dur, wall2At
	-- the far wall's frame: the lanes run from their origin (110 out) back toward the caster along their direction
	local p3 = partsFp[3] or {}
	local laneDir = typeof(p3.direction) == "Vector3" and unitFlat(p3.direction, -st.direction) or -st.direction
	local laneLen = p3.length or 110.5
	local _, dir = frameOf(st)
	local casterAt = center - dir * fieldR -- the field's near edge (the caster's line)
	local p4 = partsFp[4] or {}
	local laneStart = typeof(p4.origin) == "Vector3" and p4.origin or (casterAt - laneDir * laneLen) -- the middle lane's far end
	local across = laneDir:Cross(UP).Unit
	local wallWidth = 87

	local sky = acquireSky(st, center)
	if sky then
		sky.calmFrom, sky.calmTo = calmFrom, calmTo
		sky.fullAt = math.max(sky.fullAt, calmFrom) -- deepest from the eyewall into the calm (the identity frame)
	end
	local toCam = towardCamera(center)

	-- Overhead: turning cloud arms around an open eye, and billow loops on the far rim.
	local arms = {}
	for i = 1, (if reduced then 3 else 6) do
		arms[i] = mesh(st, "CrescentThick", { material = Enum.Material.SmoothPlastic, color = Color3.fromRGB(124, 136, 150), outline = false, size = Vector3.one, cframe = PARK })
	end
	-- Rain: falling streak columns over the field.
	local rain = {}
	for i = 1, (if reduced then 6 else 12) do
		rain[i] = { h = mesh(st, "StreakSheaf", { material = NEON, color = CLOUD, outline = false, size = Vector3.one, cframe = PARK }), seed = i }
	end
	-- The sunshaft first (own parts are capped per cast: Full 100, Reduced 45; the identity layer is never denied).
	-- r04: pooled BeamCylinders did not draw at ~64 studs (the calm showed only the motes); own Cylinder parts
	-- w02 (plain primitives blocked at 0.235): the shaft's gold glow is a SunShaft Niagara volume (hero) round a thin
	-- white-gold core; only the core is a part
	local shaft = rideVolume(st, "SunShaft", "emissive", 60, 0, 1.0, { emissive = GOLD_HOT }, { brightness = 2.6, spin = 0, reserve = if reduced then 10 else 20 })
	-- retrofit G01: the white-hot core of the gold glow is a Neon BeamCylinder kit mesh (axis Y, pivot at its base), not
	-- an own Cylinder (a glow line inside a soft volume stays geometry only as a Neon kit mesh)
	local shaftCore = mesh(st, "BeamCylinder", { material = NEON, color = GOLD_HOT:Lerp(WHITE, 0.85), outline = false, size = Vector3.one, cframe = PARK })
	-- The eyewall ring and the far wall drums.
	local nRing = if reduced then 7 else 12
	local ring = {}
	for i = 1, nRing do
		ring[i] = { set = newDrum(st, reduced, true, "r" .. i), az = (i - 0.5) / nRing * 2 * math.pi + 0.13 }
	end
	local nWall = if reduced then 6 else 10
	local wall = {}
	for i = 1, nWall do
		wall[i] = { set = newDrum(st, reduced, false, "w" .. i, false), off = ((i - 0.5) / nWall - 0.5) * wallWidth, lag = 2.5 * hash(i * 4.1) }
	end
	-- the soft eyewall (created at cast start so the cast's emitter budget holds them before the bursts): the ring's
	-- cloud lobes (light slate tops, darker sea-grey bases, the gold lit eye side) and the far wall's riding cloud body
	softVolume(st, "ringCloud", "EyewallCloud", "dark", if reduced then 70 else 60, 1.0, { dark = Color3.fromRGB(176, 184, 194) },
		{ reserve = if reduced then 40 else 90, rise = 1 })
	if not reduced then
		softVolume(st, "ringBase", "EyewallCloud", "dark", 56, 1.0, { dark = Color3.fromRGB(112, 122, 134) }, { reserve = 40, rise = 0.5 })
		softVolume(st, "ringGold", "EyewallCloud", "emissive", 30, 0.8, { emissive = GOLD_HOT }, { reserve = 36, brightness = 3.0, rise = 0 }) -- rwfull3: the eye-side rims carry the white-hot core of the eyewall peak (three values)
	end
	local wallCloud = rideVolume(st, "EyewallCloud", "dark", if reduced then 56 else 46, 0, 0.9, { dark = Color3.fromRGB(150, 160, 172) },
		{ reserve = if reduced then 30 else 60, spin = 25 })
	-- the far wall's floor scud: a low sea-grey front across the lanes that carries the damage line on to the caster's
	-- line after the drums have sunk (law 10 ground edge)
	-- retrofit G01: the scud was 1.2-tall own Blocks (Q's plain share 0.093). It is now a flat floor strip (floor art,
	-- under 0.6 thick) carrying the ground edge, under a low cloud front: one smoke lobe per strip in a travelling body
	-- (the front crosses ~110 studs in under a second, so its smoke rides a locked volume with it)
	local scud = {}
	local scudBody = Soft and Soft.Body(laneDir) or nil
	for i = 1, (if reduced then 5 else 8) do
		scud[i] = own(st, "Block", SCOUR, Enum.Material.SmoothPlastic, Vector3.one)
	end
	-- p2 D5: bright AbilitySoftLine bolts (white-hot core, violet edge), taken when the far wall first flashes so their
	-- Beams never hold the player's budget during wall 1 and the calm (the eye's gold volumes need it)
	local bolts = {}
	local nBolts = if reduced then 2 else 4
	local shaftLight = castLight(st, GOLD_HOT, 34) -- r08: range 60 x 4 washed the whole field yellow in the calm
	local boltLight = castLight(st, BOLT, 50)
	local spin = 0
	local lastT = nil

	st.perform = function(t, motion)
		local rise = smooth(window(t, w0, r0))
		local hold = 1 - smooth(window(t, st.tailUntil - 0.8, st.tailUntil))
		local calm = smooth(window(t, calmFrom - 0.1, calmFrom + 0.15)) * (1 - smooth(window(t, calmTo - 0.1, calmTo)))
		local stroke = smooth(window(t, calmTo - 0.15, calmTo)) * (1 - smooth(window(t, calmTo + 0.1, calmTo + 0.45)))
		-- rise and spiral on full wings, hover over the field; in the calm the wings hold level and the head lifts into
		-- the shaft; the far wall comes in on a hard downstroke
		lift(motion, 5.5, rise * hold)
		turnBody(motion, 0, 360 * smooth(window(t, w0, r0)) + 25 * math.sin((t - w0) * 1.7), rise * hold)
		bankBody(motion, -20 * math.sin((t - w0) * 2.4), rise * hold * (1 - calm))
		wings(motion, 20 + 14 * math.sin((t - w0) * 5), 0, rise * hold * (1 - calm) * (1 - stroke))
		wings(motion, 4, 6, calm)
		pose(motion, "head", rot(30, 0, 0), calm)
		wings(motion, -35, 30, stroke)
		glide(motion, rise * hold)
	end

	-- Overhead disc, rain bands and the shaft.
	addLayer(st, function(t)
		local dt = if lastT then math.max(0, t - lastT) else 0
		lastT = t
		spin += 0.35 * dt
		local form = smooth(window(t, w0 + 0.1, r0))
		local gone = window(t, st.tailUntil - 0.9, st.tailUntil)
		local discA = form * (1 - gone)
		for i, h in arms do
			if h then
				if discA <= 0.003 then
					hide(h)
				else
					local az = (i - 1) / #arms * 2 * math.pi + spin
					local radial = Vector3.new(math.cos(az), 0, math.sin(az))
					local r = Q_DISC_R * (0.55 + 0.25 * form)
					local pos = center + radial * r + UP * (Q_DISC_Y + 2 * math.sin(az * 2))
					-- a long flat cloud arm curving around the eye (tangent), lying in the disc plane
					h:SetSize(Vector3.new(1, 0.07017, 0.4358) * 52)
					h:PivotTo(CFrame.lookAlong(pos, -radial) * CFrame.Angles(0, rad(25), 0))
					h:SetTransparency(1 - 0.8 * discA)
				end
			end
		end
		stamp(st, "cloudDisc", Q_DISC_Y * discA)
		if form > 0.2 and not st.discBillows then
			st.discBillows = true
			cue("StormGather", st, center)
			local n = if reduced then 4 else 8
			for i = 1, n do
				local az = (i - 0.5) / n * 2 * math.pi
				local radial = Vector3.new(math.cos(az), 0, math.sin(az))
				if radial:Dot(toCam) < 0.3 then -- the far rim (the near rim is over the camera, out of frame)
					sburst(st, "EyewallCloud", { at = cameraFacing(center + radial * Q_DISC_R * 0.8 + UP * Q_DISC_Y), size = 56,
						loopFor = math.max(0.5, st.tailUntil - 0.8 - t), color = TINT_CLOUD })
				end
			end
		end
		-- rain: from the rain part to the calm, streak columns falling over the field (never in the camera cone)
		local rainA = window(t, rainAt - 0.1, rainAt + 0.1) * (1 - window(t, calmFrom - 0.15, calmFrom + 0.05))
		local rainB = window(t, calmTo, calmTo + 0.2) * (1 - window(t, st.tailUntil - 0.8, st.tailUntil))
		local ra = math.max(rainA, rainB * 0.7)
		for _, rd in rain do
			if rd.h then
				local cycle = 0.32
				local phase = ((t + hash(rd.seed * 1.9) * cycle) % cycle) / cycle
				local epoch = math.floor((t + hash(rd.seed * 1.9) * cycle) / cycle)
				local rr = fieldR * 0.92 * math.sqrt(hash2(rd.seed, epoch))
				local az = hash2(rd.seed + 31, epoch) * 2 * math.pi
				local base = center + Vector3.new(math.cos(az), 0, math.sin(az)) * rr
				local pos = base + UP * (26 - 24 * phase)
				if ra <= 0.003 or nearCamera(pos, 14) then
					hide(rd.h)
				else
					rd.h:SetSize(Vector3.new(1.6, 0.8, 12))
					rd.h:PivotTo(CFrame.lookAlong(pos, (-UP + dir * 0.25).Unit))
					rd.h:SetTransparency(1 - 0.7 * ra)
				end
			end
		end
		stamp(st, "rainBands", 26 * ra)
		if t >= rainAt and not st.rained then
			st.rained = true
			cue("RainBands", st, center)
		end
		-- the sunshaft in the calm: a white-gold column 55 tall with a white core, motes rising in it
		-- r06: the picker holds the ring at full radius just before the calm; the shaft opens over the end of wall 1
		local calmA = smooth(window(t, calmFrom - 0.4, calmFrom - 0.05)) * (1 - smooth(window(t, calmTo + 0.15, calmTo + 0.6)))
		local shaftH = 55
		local glowA = calmA
		if shaft and Flip and Flip.VolumeSet then
			if glowA > 0.05 and not st.shaftOn then
				st.shaftOn = true
				pcall(Flip.VolumeSet, shaft, CFrame.new(center + UP * (shaftH * 0.5)), Vector3.new(2, shaftH * 0.55, 2), if reduced then 8 else 16)
				pcall(Flip.VolumeEmit, shaft, if reduced then 6 else 12)
			end
			pcall(Flip.VolumeSet, shaft, CFrame.new(center + UP * (shaftH * 0.5)), Vector3.new(2, shaftH * 0.55, 2))
			volumeAlpha(shaft, glowA)
			if glowA <= 0.003 and st.shaftOn and not st.shaftOff and t > calmTo then
				st.shaftOff = true
				pcall(Flip.VolumeEnd, shaft)
			end
		end
		-- rwfull3/w08: the eye's first light opens as the eyewall crosses (a thin white-gold sliver in the eye, the
		-- white-hot core of the crossing's held frame), widening into the shaft's core in the calm
		local eyeA = smooth(window(t, wall1At + 0.05, wall1At + 0.3)) * (1 - smooth(window(t, calmTo + 0.15, calmTo + 0.6)))
		local coreA = math.max(calmA, eyeA)
		if shaftCore then
			if coreA <= 0.003 then
				hide(shaftCore)
			else
				local wdt = 3.8 -- a round Neon mesh shades at its sides: wider than the old 3-stud part to carry the same white
				shaftCore:SetSize(Vector3.new(wdt, shaftH, wdt)) -- w03: 2.2 read as a pale thread
				shaftCore:PivotTo(CFrame.new(center))
				shaftCore:SetTransparency(1 - coreA)
			end
		end
		moveLight(shaftLight, center + UP * 12, 1.2 * calmA)
		stamp(st, "sunShaft", shaftH * calmA)
		if t >= calmFrom and not st.calmed then
			st.calmed = true
			cue("Calm", st, center) -- the audio hook plays half a second of silence here
			sburst(st, "SunShaft", { at = CFrame.new(center + UP * 22), size = 48, loopFor = math.max(0.3, calmTo + 0.4 - t), color = TINT_GOLD })
		end
		return t < st.tailUntil
	end)

	-- The eyewall ring (part 2) and the calm around the eye.
	addLayer(st, function(t)
		local k = window(t, wall1At - 0.02, wall1At + wall1Dur)
		local grow = easeOut(window(t, wall1At - 0.1, wall1At + 0.15), 2)
		local leave = window(t, wall2At - 0.1, wall2At + 0.45)
		local alpha = grow * (1 - leave)
		local r = math.max(3, fieldR * k) -- the ring's front on the server sweep front (law 10)
		local best = 0
		for _, dr in ring do
			local radial = Vector3.new(math.cos(dr.az), 0, math.sin(dr.az))
			-- the eye stays open (r >= 10); the arc within 75 deg of the camera side is lowered to the scud line (r03: the
			-- side drums near the caster filled the frame and hid the shaft)
			local base = center + radial * math.max(10, r - 6)
			local camArc = radial:Dot(toCam) > math.cos(rad(75)) or nearCamera(base, 24)
			local scale = (0.45 + 0.55 * grow) * (1 - 0.6 * leave)
			dr.set(base, scale, alpha, camArc, spin * 2.5, -radial)
			if not camArc then
				best = math.max(best, Q_DRUM_TOP * scale * alpha)
			end
		end
		stamp(st, "eyewall", best)
		if t >= wall1At and not st.wall1 then
			st.wall1 = true
			cue("Eyewall", st, center)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(center + UP * 0.3), size = 24, lifetime = 0.7, color = TINT_FLOOR })
		end
		return t < wall2At + 0.6
	end)

	-- The far eyewall (parts 3-5): a straight wall of drums crossing back face-on, lightning inside it.
	addLayer(st, function(t)
		if t < wall2At - 0.25 then
			return true
		end
		local k = window(t, wall2At, wall2At + wall2Dur)
		local appear = smooth(window(t, wall2At - 0.25, wall2At + 0.1))
		local along = laneLen * k -- the front's distance from the lanes' origin (110 out) toward the caster
		local remaining = laneLen - along
		-- r01: drums that sank only to 15% at the caster's line drew pale bubbles round the camera; they now sink and
		-- dissolve completely between 50 and 26 studs from the caster's line (48-72 ahead of the camera); the floor
		-- scud carries the front on to the line
		local sink = 1 - clamp01((remaining - 26) / 24)
		local end_ = window(t, wall2At + wall2Dur, wall2At + wall2Dur + 0.35)
		local alpha = appear * (1 - end_) * (1 - sink)
		local frontAt = laneStart + laneDir * along
		local best = 0
		for _, wd in wall do
			local base = frontAt - laneDir * (8 + wd.lag) + across * wd.off
			local hidden = nearCamera(base, 16)
			local scale = (0.6 + 0.4 * appear) * (1 - 0.7 * sink)
			wd.set(base, scale, if hidden then 0 else alpha * 0.7, false, spin * 3)
			best = math.max(best, Q_DRUM_TOP * scale * alpha)
		end
		stamp(st, "farWall", best)
		-- the far wall's cloud body rides the front toward the caster's line (locked particles travel with it)
		if wallCloud and Flip and Flip.VolumeSet then
			local hgt = Q_DRUM_TOP * (0.6 + 0.4 * appear) * (1 - 0.7 * sink)
			local mid = frontAt - laneDir * 9 + UP * (hgt * 0.5)
			if not st.wallFilled and alpha > 0.05 then
				st.wallFilled = true
				pcall(Flip.VolumeSet, wallCloud, CFrame.lookAlong(mid, laneDir), Vector3.new(wallWidth * 0.92, hgt * 0.8, 8), if reduced then 30 else 60)
				pcall(Flip.VolumeEmit, wallCloud, if reduced then 14 else 30)
			end
			pcall(Flip.VolumeSet, wallCloud, CFrame.lookAlong(mid, laneDir), Vector3.new(wallWidth * 0.92, math.max(1, hgt * 0.8), 8))
			volumeAlpha(wallCloud, alpha * 0.6) -- w04: the far wall's full cloud out-covered the calm
			if k >= 1 and not st.wallEnded then
				st.wallEnded = true
				pcall(Flip.VolumeEnd, wallCloud)
			end
		end
		local scudA = appear * (1 - end_)
		for i, sc in scud do
			local off = ((i - 0.5) / #scud - 0.5) * wallWidth
			local pos = frontAt + across * off + UP * 0.6
			if scudA <= 0.003 or nearCamera(pos, 12) then
				sc.Transparency = 1
			else
				sc.Size = Vector3.new(wallWidth / #scud * 1.04, 0.4, 3.5)
				sc.CFrame = CFrame.lookAlong(pos - UP * 0.4, laneDir)
				sc.Transparency = 1 - 0.85 * scudA
				local field = st.softField
				if field and scudBody then
					st.scudTok = st.scudTok or {}
					local tok = st.scudTok[i] -- (sinks with the drums: never a bank in front of the camera)
					if not tok then
						tok = Soft.Lobe(field, Color3.fromRGB(150, 160, 172), false, scudBody)
						st.scudTok[i] = tok
					end
					Soft.Place(tok, pos + UP * 2, 2.2, scudA * (1 - sink))
				end
			end
		end
		-- lightning flickers inside the wall: forks between the drums, violet-white with the StormBolt bake
		local flick = 0
		for i = 1, nBolts do
			if not bolts[i] and t >= wall2At and t < wall2At + wall2Dur then
				bolts[i] = takeBolt(st, center.Y, 0)
			end
			local b = bolts[i]
			if b then
				local cyc = 0.22 + 0.07 * i
				local ph = ((t - wall2At) % cyc) / cyc
				local on = if t >= wall2At and t < wall2At + wall2Dur and ph < 0.35 then alpha else 0
				if on <= 0.003 then
					poseBolt(b, Vector3.zero, Vector3.zero, 0, t)
				else
					local epoch = math.floor((t - wall2At) / cyc)
					local off = (hash2(i, epoch) - 0.5) * wallWidth * 0.8
					local pos = frontAt - laneDir * 10 + across * off + UP * 2
					local lean = across * (hash2(epoch, i) - 0.5) * 8
					poseBolt(b, pos + UP * 34 + lean, pos, on, t, 1)
					flick = math.max(flick, on)
					if ph < 0.1 and (st.boltEpoch or {})[i] ~= epoch then
						st.boltEpoch = st.boltEpoch or {}
						st.boltEpoch[i] = epoch
						sburst(st, "StormBolt", { at = CFrame.new(pos + UP * 16), size = 30, lifetime = 0.35, color = TINT_BOLT })
					end
				end
			end
		end
		moveLight(boltLight, frontAt - laneDir * 10 + UP * 20, 5 * flick)
		stamp(st, "wallLightning", 34 * flick)
		if t >= wall2At and not st.wall2 then
			st.wall2 = true
			cue("FarEyewall", st, frontAt)
		end
		if k >= 1 and not st.wall2End then
			st.wall2End = true
			cue("EyewallPass", st, casterAt)
			haze(st, casterAt + dir * 30 + UP * 8, 36, 1.2) -- w03: 60 at 14 out filled the tail frame and took the picker
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(center + UP * 0.3), size = fieldR * 2, lifetime = 0.9, color = TINT_FLOOR })
		end
		return t < wall2At + wall2Dur + 0.5
	end)
	addLayer(st, floorRing(st, center, 6, fieldR * 0.95, calmTo + wall2Dur, calmTo + wall2Dur + 1.2))
end

-- ── Event handling ───────────────────────────────────────────────────────────────────────────────
local recent = {}
S54.Recent = recent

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
	st.layersHook = layersOf(st)
	local move = Moves[st.slot]
	if move then
		local ok, err = pcall(move, st)
		if not ok then
			noteError(err)
			warn("[S54] " .. tostring(err))
		end
	end
	-- Layers (hook op "layers"): the stamps held at acceptance, then this cast's pulses (stamps and lightning strikes).
	-- The newest S54 cast draws the glyphs.
	local ok, err = pcall(function()
		local hook = st.layersHook
		if hook and type(hook.enemies) == "table" then
			local now = serverNow()
			local stamps = {}
			for id, flags in hook.enemies do
				stamps[tostring(id)] = flags
			end
			noteStamps(stamps, now, hook.window)
		end
		glyphOwner = st
		glyphLayer(st)
		layersPulses(st)
	end)
	if not ok then
		noteError(err)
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
		S54.Stats.poseMicros += us
		S54.Stats.poseFrames += 1
		S54.Stats.poseMaxMicros = math.max(S54.Stats.poseMaxMicros, us)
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
		pcall(softFlush, st) -- soft volumes: leave each holder on its live emission points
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
	if not S54.frozen then
		local ok, err = pcall(stepSky, now)
		if not ok then
			noteError(err)
		end
	end
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function S54.Start()
	if started then
		return
	end
	started = true
	S54.connections = {}
	RunService:BindToRenderStep("S54SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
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
		if not remote or S54.stopped then
			return
		end
		S54.connections[#S54.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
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
			{ "Impact", "ShockRingGround" }, { "Impact", "DustSkirt" }, { "Impact", "ImpactFlash" } }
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

function S54.Debug()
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
	return { stats = stats, pose = S54.Stats, live = live, sky = ashSky ~= nil,
		species = Species ~= nil, speciesEffects = Species and (function()
			local out = {}
			for k in Species do
				table.insert(out, k)
			end
			return out
		end)() or nil }
end

-- Studio capture helper: wait for the next S54 cast of `slot` (optionally `kind` "avatar"/"pet"), then freeze the
-- Cast Director clock (which also holds these layers) at st[field] + offset. Returns the cast's clocks.
function S54.WaitFreeze(slot, field, offset, kind, timeout)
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
		S54.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

function S54.FreezeAt(castId, field, offset)
	local st = casts[castId]
	if not IS_STUDIO or not st then
		return { error = "no cast" }
	end
	if Director and Director.Thaw then
		Director.Thaw()
	end
	S54.frozen = false
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	local deadline = os.clock() + 10
	while clockOf(castId) < target and os.clock() < deadline do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		S54.frozen = true
	end
	return { castId = castId, frozenAt = clockOf(castId) - st.windupAt }
end

function S54.Thaw()
	S54.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy (bindings, listeners, live casts, the ash sky, hidden bodies) and require a fresh clone.
function S54.Stop()
	S54.stopped = true
	RunService:UnbindFromRenderStep("S54SpeciesLayers")
	for _, c in S54.connections or {} do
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

function S54.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	S54.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("S54StudioBridge")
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

function S54.LayerLog(castId)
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
function S54.Probe(effect, at, size)
	if not IS_STUDIO or not Flip then
		return nil
	end
	local ok, h = pcall(Flip.Burst, LIB, effect or "FireBurst", { at = CFrame.new(at or Vector3.new(10, 10, 340)), size = size or 40, castId = "l18probe",
		quality = "Full", speciesId = KIT_ID, color = TINT, loopFor = 3 })
	return { ok = ok, handle = ok and h ~= nil, err = (not ok) and tostring(h) or nil, budget = Flip.Budget and Flip.Budget("l18probe") }
end

-- Studio bench: re-pose cost of n S54 atlas bodies with a full cast pose (the re-pose is per S54 body only).
function S54.Bench(n, frames)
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

S54.Moves = Moves

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("S54StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "S54StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = S54[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

S54.Start()

return S54
