--!nonstrict
-- L01 Stormray species layers for the pet ability overhaul (Phase 4 batch 4, claude-ability-l01-1202).
--
-- Kit: Shared.Pets.AbilityKits.L01 (roster-3 "L01 Stormray": living lightning, Tier 5, Heavy). This module draws what
-- is specific to the species on top of the Cast Director's shared spectacle stack: the forked bolts thrown by the tail
-- lashes (M1), the sheet of gold lightning hanging from the banked wingtip down the lane (E), the trail whipping round
-- as a tilted ring of lightning (F), the chain of arches jumping through the fan and along the banked trail (R), the
-- Storm inversion set piece (the great loop laying a ring of thundercloud, the world inverting to a storm-blue lit floor
-- under a cleared slate sky, dozens of upward bolts lifting bricks, the 12-across trunk to the ray), and the Banked
-- charge hook (static knots and jagged links hovering in the wing wake, drawn from the server's plant and detonate
-- Marks with an echo id, outliving their cast) plus the Tier 5 idle fin-tip trails. Lightning is procedural (own Neon
-- segments, white-hot cores in gold sleeves with gunmetal haze behind) and pooled VfxMeshPool meshes (BoltFork crossed
-- pairs, BrickChunk); the Niagara layers play through AbilityFlipbookPlayer (shared Energy/Impact bakes plus the
-- species bakes in Shared.Vfx.L01StormrayNiagara, registered as AbilityLibrary.Stormray); the pet performance re-poses
-- the AtlasPetRig eagle ray. The avatar's body belongs to the universal cast clip (AvatarCastAnimator); L01 draws only
-- hand-side effects there (on a manual Q the owner's own L01 follower flies the loop when it is out).
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "L01" (and Static Marks of those casts). It listens to EchowingNet.CastFX
-- itself; the Cast Director loads it from controllers/AbilitySpecies. Plumbing copied from L08 (batch 4 test pet: L18
-- plumbing, S30's probe-plan law 11 (G16), the Reduced-at-acceptance quality fix); the trail drawing follows S57's
-- footfall discs; the idle trails follow L03.
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at, tailUntil) on
-- CastDirector.Clock(castId), so hit-stop pauses these layers with the rest of the cast; casts end on the cast clock.
-- The trail nodes live on the server clock for their 10 s.
-- Ownership in motion: the tail-tip / hand sources, the E wake bar under the banked wingtip and the Q loop follow the
-- caster every frame; thrown bolts, the sheet's after-images, the ring, arches, columns and the Q field stay at their
-- server positions.
--
-- Performance: keyed by anatomical channel through CHANNEL (channel -> atlas group), so a rebuilt rig is a map edit.
-- Studio entry: L01.Debug(), L01.WaitFreeze(...), L01.FreezeAt(...), L01.Thaw(), L01.LayerLog(), L01.Bench(n, frames),
-- L01.Stats (poseMicros / poseFrames / poseMaxMicros), L01.TestTrail(n) (client-only trail check).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local L01 = {}

local KIT_ID = "L01"
local LIB = "Stormray" -- species Niagara library (L01StormrayNiagara, registered at module start)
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
-- Retrofit G04 (9 Dec): hazes are GlassPane panes, Q clouds are smoke lobes, the Q head is an orb.
local Line = optional(controllers, "AbilitySoftLine") -- G04: was declared after finishState, so Line.End never ran
local Pane = optional(controllers, "AbilitySoftPane")
local Soft = optional(controllers, "AbilitySoftVolume")
local Orb = optional(controllers, "AbilitySoftOrb")
local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local Vfx = SharedFolder:FindFirstChild("Vfx")
local Species = nil -- the species bakes (L01StormrayNiagara), registered as AbilityLibrary.Stormray
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("L01StormrayNiagara")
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
local CORE = Color3.fromRGB(255, 251, 232) -- kit core: white-hot bolt core
local GOLD = Color3.fromRGB(255, 204, 72) -- kit saturated: lightning gold (bolt glow, the gilded sheet)
local GUN = Color3.fromRGB(46, 56, 74) -- kit dark: gunmetal (alpha haze, lifted bricks, cloud bodies); not near-black
local STORM = Color3.fromRGB(58, 112, 224) -- kit complement: storm blue (halos, cloud glow, the Q's lit floor)
local STORM_DEEP = Color3.fromRGB(30, 52, 110) -- floor prints, crackle webs and the sunk cloud: palette dark blue, never a bright disc
local SLATE = Color3.fromRGB(120, 134, 156) -- the cleared slate sky (Q grade)
local BRICK = Color3.fromRGB(70, 80, 98) -- lifted brick chunks: gunmetal a step lighter so the studs read
local TINT = { emissive = GOLD, core = CORE, dark = GUN }
local TINT_STORM = { emissive = STORM, core = CORE, dark = GUN }
-- Floor rings and webs in palette darks (no bright floor discs): a dim storm emissive, no white core.
local TINT_FLOOR = { emissive = STORM_DEEP, core = Color3.fromRGB(70, 96, 150), dark = GUN }
local SPECIES_EFFECTS = { "ForkBolt", "RiseBolt", "GoldSheet", "StaticTrail", "StormCloud" } -- L01 Niagara systems (take t01)

local casts = {} -- castId -> state
local stats = { accepted = 0, ignored = 0, frames = 0, errors = 0, lastError = nil, meshDenied = 0, ownDenied = 0, recent = {},
	law11Faded = 0, nodes = 0, planted = 0, discharges = 0, strikes = 0, idleTrails = 0 }
L01.Stats = { poseMicros = 0, poseFrames = 0, poseMaxMicros = 0 }
local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end
local started = false
-- ── Audio envelope hooks (no sounds yet; L01/deliver/audio-cues.md lists the cues) ──────────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function L01.SetAudioHook(fn)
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

-- A species bake from the species library (L01StormrayNiagara). No shared stand-in: a layer without its sheet is left out.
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
		beamHolder.Name = "L01BeamAnchors"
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

-- ── Own cast geometry (bolt segments, cloud bodies, knots, hazes): pooled plain parts ───────────────────────
local fxFolder
local function getFolder()
	if fxFolder and fxFolder.Parent then
		return fxFolder
	end
	fxFolder = Workspace:FindFirstChild("L01Fx")
	if not fxFolder then
		fxFolder = Instance.new("Folder")
		fxFolder.Name = "L01Fx"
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
	p:SetAttribute("L01Shape", shape)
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
	local list = ownFree[p:GetAttribute("L01Shape") or "Block"]
	if list and #list < 400 then
		table.insert(list, p)
	else
		p:Destroy()
	end
end

-- own(st, shape, color, material, size): a part for this cast, released at End.
local function own(st, shape, color, material, size)
	local cap = st.ownCap or OWN_CAP[st.quality] or OWN_CAP.Full
	if st.ownCount >= cap then
		stats.ownDenied += 1
		return nil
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

-- ── Cast performance: the AtlasPetRig eagle ray ───────────────────────────────────────────────────
-- PetController poses the anchored BlockArt with BulkMoveTo at RenderPriority.Character + 1. This step runs after it
-- (Character + 2) and adds the species performance on top: every articulation group turns about its own pivot, children
-- follow, and a root motion can bank, roll, lift or fly the whole body. Model axes: -Z forward, +X right. Positive pitch
-- raises the front of a group; positive yaw turns it left; positive roll lifts the right side (a right fin's tip;
-- negative lifts the left's). A root roll of -70 banks the ray onto its right wingtip.
-- Channel map (batch rule): performances are keyed by anatomical channel; a rebuilt rig only edits this table.
local CHANNEL = table.freeze({
	spine = "Body", head = "Head", jaw = "FaceJaw", tail = "Tail",
	wingL = "FinL", wingR = "FinR",
	emitter = "Emitter", emitterL = "EmitterL", emitterR = "EmitterR",
})
L01.CHANNEL = CHANNEL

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
		Line.End(st.lines) -- retrofit F2: the cast's Beam bolts
		st.lines = nil
	end
	if st.panes and Pane then
		Pane.End(st.panes) -- retrofit G04: haze panes
		st.panes = nil
	end
	if st.soft and Soft then
		Soft.End(st.soft) -- retrofit G04: Q cloud smoke
		st.soft = nil
	end
	if st.orbs and Orb then
		Orb.End(st.orbs) -- retrofit G04: Q head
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

-- ── Performance helpers (channel-keyed) ───────────────────────────────────────────────────────────
-- Root rotation in degrees scaled by w (angles scale, so a 180 deg roll never slerps the short way).
local function rootRot(motion, p, y, r, w)
	if w > 0.001 then
		motion.root = (motion.root or CFrame.identity) * rot(p * w, y * w, r * w)
	end
end

-- Both fins beat by `deg` (positive raises both tips), w = 0..1.
local function fins(motion, deg, w)
	pose(motion, "wingR", rot(0, 0, deg), w)
	pose(motion, "wingL", rot(0, 0, -deg), w)
end

-- The undulating fin wave of a swimming ray at phase `ph` (radians), `amp` degrees.
local function flap(motion, ph, amp, w)
	fins(motion, amp * math.sin(ph), w)
	pose(motion, "spine", rot(amp * 0.12 * math.sin(ph - 0.8), 0, 0), w)
	pose(motion, "tail", rot(amp * 0.3 * math.sin(ph - 1.6), amp * 0.2 * math.sin(ph * 0.5), 0), w)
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

local function towardCam3(from)
	local camera = Workspace.CurrentCamera
	if not camera then
		return Vector3.zAxis
	end
	local d = camera.CFrame.Position - from
	return if d.Magnitude > 1e-3 then d.Unit else Vector3.zAxis
end

-- True when a point near the floor sits in the cone between the follow camera and the caster (law 8: keep that line
-- clear) or within `near` studs of the caster.
local function inCameraCone(point, casterPos, near, coneDeg)
	if flat(point - casterPos).Magnitude < (near or 8) then
		return true
	end
	local toCam = towardCamera(casterPos)
	local d = flat(point - casterPos)
	if d.Magnitude < 1e-3 then
		return true
	end
	return d.Unit:Dot(toCam) > math.cos(rad(coneDeg or 32))
end

-- A segment part from a to b (Block, length along its Z).
local function poseSeg(p, a, b, width, transparency)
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
	local up = if math.abs(d.Y / len) > 0.98 then Vector3.xAxis else UP
	p.Size = Vector3.new(width, width, len + width * 0.6)
	p.CFrame = CFrame.lookAt((a + b) * 0.5, b, up)
	p.Transparency = transparency
end

local function parkPart(p)
	if type(p) == "table" and p.pane then
		Pane.Hide(p.pane)
		return
	end
	if p then
		p.Transparency = 1
		p.CFrame = PARK
	end
end

-- ── Procedural lightning: a jagged polyline of own Neon segments ─────────────────────────────────────────────
-- newBolt(st, segs, forks, fsegs, glow): a main line of `segs` segments plus `forks` branches of `fsegs` segments each.
-- Every segment is a white-hot core (Neon CORE, opaque) inside a gold glow sleeve (Neon GOLD, translucent, wider).
-- Bolt:Pose(a, b, o) re-forms the shape every o.hold seconds of cast time (lightning flickers between shapes):
--   o.t (cast time), o.alpha (0..1), o.width (core), o.glow (sleeve width), o.amp (jitter), o.bow (arch height above
--   the chord, for arcs), o.forkAt (fraction down the main line), o.forkLen (fraction of its length), o.spread (deg),
--   o.grow (0..1 of the main line drawn from a; forks appear once the head passes them), o.color (sleeve colour).
local Bolt = {}
Bolt.__index = Bolt

local function blockBolt(st, segs, forks, fsegs, glow)
	local b = setmetatable({ st = st, segs = segs, forks = forks or 0, fsegs = fsegs or 3, core = {}, glow = {},
		seed = hash(st.ownCount * 1.37 + (st.started or 0) * 0.01) * 1000, pts = {}, top = nil }, Bolt)
	local n = segs + b.forks * b.fsegs
	for i = 1, n do
		b.core[i] = own(st, "Block", CORE, Enum.Material.Neon)
		if glow ~= false then
			b.glow[i] = own(st, "Block", GOLD, Enum.Material.Neon)
		end
	end
	return b
end

function Bolt:Hide()
	for _, p in self.core do
		parkPart(p)
	end
	for _, p in self.glow do
		parkPart(p)
	end
end

local function jagLine(out, a, b, n, amp, seed, bow)
	local d = b - a
	local len = d.Magnitude
	local dir = if len > 1e-3 then d / len else UP
	local s1 = dir:Cross(UP)
	if s1.Magnitude < 1e-3 then
		s1 = dir:Cross(Vector3.xAxis)
	end
	s1 = s1.Unit
	local s2 = dir:Cross(s1).Unit
	for i = 0, n do
		local u = i / n
		local p = a + d * u
		if bow and bow ~= 0 then
			p += UP * bow * 4 * u * (1 - u)
		end
		if i > 0 and i < n then
			local k = amp * math.sin(u * math.pi) ^ 0.5
			p += s1 * (hash(seed + i * 1.7) - 0.5) * 2 * k + s2 * (hash(seed + i * 3.1 + 0.4) - 0.5) * 2 * k
		end
		out[i + 1] = p
	end
	for i = #out, n + 2, -1 do
		out[i] = nil
	end
	return out
end

function Bolt:Pose(a, b, o)
	local alpha = o.alpha or 1
	if alpha <= 0.001 then
		self:Hide()
		return
	end
	local slot = math.floor((o.t or 0) / (o.hold or 0.05))
	local seed = self.seed + slot * 13.7
	local len = (b - a).Magnitude
	local amp = o.amp or math.max(0.6, len * 0.07)
	local pts = jagLine(self.pts, a, b, self.segs, amp, seed, o.bow)
	self.top = pts[#pts]
	local grow = o.grow or 1
	local width = o.width or 0.45
	local glowW = o.glow or width * 3.2
	local coreT = 1 - alpha
	local glowT = 1 - alpha * (o.glowAlpha or 0.5)
	if o.color then
		for _, p in self.glow do
			p.Color = o.color
		end
	end
	for i = 1, self.segs do
		local u0, u1 = (i - 1) / self.segs, i / self.segs
		if u0 >= grow then
			parkPart(self.core[i])
			parkPart(self.glow[i])
		else
			local pa, pb = pts[i], pts[i + 1]
			if u1 > grow then
				pb = pa:Lerp(pb, (grow - u0) / (u1 - u0))
			end
			local taper = 0.55 + 0.45 * math.sin(math.min(1, (u0 + u1) * 0.5 + 0.15) * math.pi * 0.5)
			poseSeg(self.core[i], pa, pb, width * taper, coreT)
			poseSeg(self.glow[i], pa, pb, glowW * taper, glowT)
		end
	end
	-- Forks leave the main line part way along and run out at `spread` degrees to alternating sides.
	local fAt = o.forkAt or 0.45
	local fLen = (o.forkLen or 0.35) * len
	local spread = rad(o.spread or 38)
	local main = if len > 1e-3 then (b - a) / len else UP
	local side = main:Cross(UP)
	if side.Magnitude < 1e-3 then
		side = main:Cross(Vector3.xAxis)
	end
	side = side.Unit
	local fpts = self.fpts or {}
	self.fpts = fpts
	for f = 1, self.forks do
		local at = math.clamp(fAt + (f - 1) * 0.18 + (hash(seed + f * 7.7) - 0.5) * 0.12, 0.1, 0.9)
		local k = math.clamp(math.floor(at * self.segs) + 1, 1, self.segs)
		local start = pts[k]
		local sgn = if (f + slot) % 2 == 0 then 1 else -1
		local twist = CFrame.fromAxisAngle(main, (hash(seed + f * 2.3) - 0.5) * 1.6)
		local out = (main * math.cos(spread) + twist:VectorToWorldSpace(side) * sgn * math.sin(spread)).Unit
		local fb = start + out * fLen * (0.75 + 0.5 * hash(seed + f * 5.1))
		jagLine(fpts, start, fb, self.fsegs, amp * 0.6, seed + f * 31, nil)
		local shown = grow >= at + 0.05
		for j = 1, self.fsegs do
			local idx = self.segs + (f - 1) * self.fsegs + j
			if shown then
				local w = width * 0.6 * (1 - 0.5 * (j - 1) / self.fsegs)
				poseSeg(self.core[idx], fpts[j], fpts[j + 1], w, coreT)
				poseSeg(self.glow[idx], fpts[j], fpts[j + 1], w * 3, glowT)
			else
				parkPart(self.core[idx])
				parkPart(self.glow[idx])
			end
		end
	end
end

-- Retrofit F2 (8 Dec): M1's bolts are Beams on the shared lightning strip (controllers/AbilitySoftLine), not chains of
-- Neon blocks. softBolt has newBolt's Pose and Hide, so the move's choreography is unchanged; the other moves still
-- call newBolt until their group converts them. Without the shared module softBolt falls back to newBolt.
local SoftBolt = {}
SoftBolt.__index = SoftBolt

local function lineSet(st)
	if st.lines == nil then
		st.lines = false
		if Line and Line.Ready() then
			st.lines = Line.New({ castId = st.castId, quality = st.quality, speciesId = KIT_ID, floorY = st.floorY,
				colour = TINT, warning = warningOpacity, onError = noteError })
		end
	end
	return st.lines or nil
end

local function softBolt(st, segs, forks, fsegs, glow)
	local set = lineSet(st)
	if not set then
		return blockBolt(st, segs, forks, fsegs, glow)
	end
	-- every bolt has the solid body (the old core and glow sleeve); the strands and their dark edge play over it.
	-- A bolt built without a sleeve (glow false: E hangers, F drops) keeps a thin body the width of its old core.
	return setmetatable({ b = Line.Bolt(set, { forks = forks or 0, reducedForks = 1, body = 1 }), thin = glow == false }, SoftBolt)
end

function SoftBolt:Hide()
	Line.Hide(self.b)
end

-- The strip's width covers what the block bolt covered: its jitter to both sides plus the glow sleeve.
function SoftBolt:Pose(a, b, o)
	local len = (b - a).Magnitude
	local amp = o.amp or math.max(0.6, len * 0.07)
	local glow = if self.thin then (o.width or 0.45) * 2.4 else (o.glow or (o.width or 0.45) * 3.2)
	self.top = Line.Pose(self.b, a, b, { alpha = o.alpha, width = 1.6 * (2 * amp + glow), body = 1.15 * glow, amp = amp, kink = amp * 3, grow = o.grow, bow = o.bow, t = o.t, hold = o.hold,
		forkAt = o.forkAt, forkLen = o.forkLen, spread = o.spread })
end

-- Retrofit G04: every other move's bolts (E bar and hangers, F drops, R arcs, Q forest and trunk, hook strikes) take
-- the same Beam bolt; without the shared module they fall back to the block bolt.
local function newBolt(st, segs, forks, fsegs, glow)
	return softBolt(st, segs, forks, fsegs, glow)
end

-- Retrofit G04: a haze slab is a GlassPane (AbilitySoftPane, no rims) in the old plastic, colour and fade, faced to
-- the camera; S48's lesson: a half-clear dark haze is not smoke. Falls back to the Block.
local function paneSet(st)
	if st.panes == nil then
		st.panes = false
		if Pane and Pane.Ready() then
			st.panes = Pane.New({ castId = st.castId, quality = st.quality, speciesId = KIT_ID, colour = GUN, rim = false, edge = false,
				base = false, onError = noteError })
		end
	end
	return st.panes or nil
end

local function hazeSlab(st, colour)
	local set = paneSet(st)
	local pane = set and Pane.Add(set, { colour = colour, shell = 0, rimWidth = 0, rim = false, edge = false, base = false })
	if pane then
		pcall(function()
			pane.fill.Part.Material = Enum.Material.SmoothPlastic
			pane.fill.Part.Reflectance = 0
		end)
		st.softHandles = st.softHandles or {}
		table.insert(st.softHandles, pane.fill)
		return { pane = pane }
	end
	return own(st, "Block", colour, Enum.Material.SmoothPlastic)
end

-- A gunmetal haze slab behind a glowing hero (law 5: a deep palette haze, never a black stroke), facing the camera,
-- pushed `back` studs away from it.
local function poseHaze(p, a, b, width, transparency, back)
	if not p then
		return
	end
	if transparency >= 0.999 then
		parkPart(p)
		return
	end
	if type(p) == "table" and p.pane then
		local toCam = unitFlat(towardCam3((a + b) * 0.5), Vector3.zAxis)
		Pane.Place(p.pane, a - toCam * (back or 1.5), toCam, width, math.max(0.31, (b - a).Magnitude), 1 - transparency)
		return
	end
	local mid = (a + b) * 0.5
	local toCam = towardCam3(mid)
	local up = b - a
	local len = up.Magnitude
	p.Size = Vector3.new(width, math.max(0.2, len), 0.2)
	p.CFrame = alongFrame(mid - toCam * (back or 1.5), up, toCam)
	p.Transparency = transparency
end

-- A crossed pair of pooled BoltFork meshes standing from `foot` (white core + gold glow turned 90 deg): the cheap bolt
-- for crowds (the Q's upward forest, R's node columns).
local BOLTFORK = Vector3.new(0.60959, 1, 0.03)
local function boltPair(st)
	local a = mesh(st, "BoltFork", { material = Enum.Material.Neon, color = CORE, outline = false, transparency = 1, size = Vector3.one, cframe = PARK })
	local b = mesh(st, "BoltFork", { material = Enum.Material.Neon, color = GOLD, outline = false, transparency = 1, size = Vector3.one, cframe = PARK })
	return { a = a, b = b }
end

local function posePair(pair, foot, height, yaw, transparency, flipUp)
	if not pair then
		return
	end
	if transparency >= 0.999 or height < 0.2 then
		for _, h in { pair.a, pair.b } do
			if h then
				h:SetTransparency(1)
				h:PivotTo(PARK)
			end
		end
		return
	end
	local base = CFrame.new(foot) * CFrame.Angles(0, yaw, 0)
	if flipUp then
		base *= CFrame.Angles(0, 0, math.pi) * CFrame.new(0, -height, 0) -- forks open upward
	end
	if pair.a then
		pair.a:SetSize(BOLTFORK * height)
		pair.a:PivotTo(base)
		pair.a:SetTransparency(transparency)
	end
	if pair.b then
		pair.b:SetSize(Vector3.new(BOLTFORK.X * 1.25, 1, BOLTFORK.Z * 2) * height)
		pair.b:PivotTo(base * CFrame.Angles(0, math.pi / 2, 0))
		pair.b:SetTransparency(math.min(1, transparency + 0.25))
	end
end

local function freePair(st, pair)
	if pair then
		free(st, pair.a)
		free(st, pair.b)
	end
end

-- Niagara wrappers.
local function forkFx(st, foot, size, life, tint)
	return sburst(st, "ForkBolt", { at = cameraFacing(foot), size = size, lifetime = life or 0.5, color = tint or TINT })
end

local function riseFx(st, foot, size, life, tint)
	return sburst(st, "RiseBolt", { at = cameraFacing(foot), size = size, lifetime = life or 0.6, color = tint or TINT })
end

local function cloudFx(st, pos, size, life)
	return sburst(st, "StormCloud", { at = cameraFacing(pos), size = size, lifetime = life or 1.6, color = TINT_STORM })
end

local function sheetBeam(st, effect, top, bottom, width, duration, tint)
	local a0, a1 = attachment(st, top), attachment(st, bottom)
	local h = beam(st, LIB, effect, a0, a1, { width = width, color = tint or TINT, duration = duration })
	return h, a0, a1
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

-- A flat ring on the floor in palette darks (alpha-blended, no bright disc) that expands from r0 to r1 and fades.
local function darkRing(st, center, r0, r1, t0, t1)
	local h = mesh(st, "ShockDisc", { material = Enum.Material.SmoothPlastic, color = STORM_DEEP, outline = false, transparency = 1,
		size = Vector3.new(1, 0.065, 1) * 2 * r0, cframe = PARK })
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
		h:SetSize(Vector3.new(2 * r, 0.5, 2 * r))
		h:PivotTo(CFrame.new(center + UP * 0.15))
		h:SetTransparency(0.3 + 0.7 * k ^ 1.4)
		if k >= 1 then
			free(st, h)
			return false
		end
		return true
	end
end

-- A flat crackle web on the floor (CrackPlane laid flat) in storm-deep Neon at low opacity: the law 10 front of discs
-- and fans, never a bright disc.
local function floorWeb(st, center, size, yaw)
	local h = mesh(st, "CrackPlane", { material = Enum.Material.Neon, color = STORM_DEEP, outline = false, transparency = 1,
		size = Vector3.new(1, 0.96902, 0.01508) * size, cframe = PARK })
	if h then
		h:PivotTo(CFrame.new(center + UP * 0.12) * CFrame.Angles(0, yaw or 0, 0) * CFrame.Angles(-math.pi / 2, 0, 0))
	end
	return h
end

-- The tail tip (the spine that fires): pet = the rig's Tail group end, avatar = the casting hand.
local function tailTip(st)
	if st.kind == "pet" then
		local model = st.model or companionModel(st.userId)
		st.model = model
		local rig = model and rigOf(model)
		local g = rig and rig.byName[CHANNEL.tail]
		if g and g.pieces[1] then
			-- the farthest tail piece from the body centre
			local best, bestD = nil, -1
			local c = model.PrimaryPart.Position
			for _, piece in g.pieces do
				local d = (piece.Position - c).Magnitude
				if d > bestD then
					best, bestD = piece, d
				end
			end
			if best then
				return best.Position
			end
		end
		local root = casterRoot(st)
		return root and (root * CFrame.new(0, 0.6, 5.5)).Position or sourcePoint(st)
	end
	return sourcePoint(st)
end

-- The banked wingtip (E's sheet hangs from it): pet = CastOriginR, else the right fin's far piece; avatar = the hand.
local function wingtip(st)
	if st.kind == "pet" then
		local model = st.model or companionModel(st.userId)
		st.model = model
		local a = findAttachment(model, "CastOriginR")
		if a then
			return a.WorldPosition
		end
		local root = casterRoot(st)
		return root and (root * CFrame.new(5, 0, 0)).Position or sourcePoint(st)
	end
	return sourcePoint(st)
end

-- ── Hook: the banked trail (Static objects drawn from the server's plant Marks) ──────────────────────────────
-- Each Static node hovers in the wing wake as a static knot (a white-hot Neon core in a storm-blue halo) over a
-- storm-deep floor print, with a jagged gold link to the node laid before it by the same cast (rings close their loop):
-- together they read as the glowing trail. Nodes live on the server clock for their lifetime, outlive their cast, fade
-- through law 11 and discharge on the server's detonation Marks (R hops its chain along them; the Q trunk and any other
-- spender throws a rising bolt at each) and spark on keep strikes (the M1 finisher).
local nodes = {} -- echo id -> node
local NODE_H = 4.6 -- studs: the knot over the floor
local NODE_LINK = 3 -- jagged segments per link

local function ghostState(castId)
	local now = serverNow()
	local st = { castId = tostring(castId) .. "#ghost", kit = {}, slot = "ghost", ghost = true, kind = "pet", meshes = {}, own = {},
		ownCount = 0, flips = {}, layers = {}, quality = "Full", pulses = {}, hitCounts = {}, windupAt = now - 0.01, releaseAt = now,
		contactAt = now, tailUntil = now + 1.4, started = now, floorY = 0, serverClock = true }
	casts[st.castId] = st
	return st
end

local function nodePart(shape, color, material)
	local p = newOwn(shape)
	p.Name = "L01Node" .. shape
	p.Color = color
	p.Material = material
	p.Reflectance = 0
	p.Transparency = 1
	p.CFrame = PARK
	return p
end

local function removeNode(key)
	local n = nodes[key]
	if not n then
		return
	end
	nodes[key] = nil
	for _, p in n.parts do
		law11Own[p] = nil
		releaseOwn(p)
	end
	if n.beam then
		stopFlip(n.beam)
	end
	if n.orbs then
		Orb.End(n.orbs)
	end
	for _, a in n.attach or {} do
		a:Destroy()
	end
	stats.nodes -= 1
end

local function plantNode(key, pos, life, castKey, prevKey, quality)
	local now = serverNow()
	local n = nodes[key]
	if n then
		n.expires = math.max(n.expires, now + life)
		return n
	end
	local reduced = quality == "Reduced"
	n = { key = key, pos = pos, born = now, expires = now + life, seed = hash(stats.planted * 0.731 + now % 97), castKey = castKey,
		prev = prevKey, parts = {}, links = {} }
	-- Retrofit G04: the knot is an orb (storm-blue SphereShell halo with a white core, no glow sheet) on a set of its own
	-- that lives with the node; Neon balls only as the fallback.
	if Orb and Orb.Ready() then
		n.orbs = Orb.New({ castId = "L01#node:" .. tostring(key), quality = if reduced then "Reduced" else "Full", speciesId = KIT_ID,
			colour = STORM, core = CORE, onError = noteError })
		n.orb = Orb.Add(n.orbs, { size = 2.6, core = 0.3, coreOff = 0.1, shell = 0, glow = false, life = life + 1 })
	end
	if not n.orb then
		n.core = nodePart("Ball", CORE, Enum.Material.Neon)
		n.halo = nodePart("Ball", STORM, Enum.Material.Neon)
		table.insert(n.parts, n.core)
		table.insert(n.parts, n.halo)
	end
	n.print = nodePart("Cylinder", STORM_DEEP, Enum.Material.SmoothPlastic)
	table.insert(n.parts, n.print)
	for i = 1, (if reduced then 2 else NODE_LINK) do
		local p = nodePart("Block", GOLD, Enum.Material.Neon)
		n.links[i] = p
		table.insert(n.parts, p)
	end
	nodes[key] = n
	stats.nodes += 1
	stats.planted += 1
	return n
end

-- The link's Niagara layer (Full only): a StaticTrail beam from the previous knot to this one for the node's life.
local trailCtx = { castId = "L01#trail", quality = "Full", flips = {}, attachments = {} }
local function linkBeam(n, prev)
	if not Flip or not (Species and Species.StaticTrail) then
		return
	end
	local a0 = attachment(trailCtx, prev.pos + UP * NODE_H)
	local a1 = attachment(trailCtx, n.pos + UP * NODE_H)
	n.attach = { a0, a1 }
	local ok, h = pcall(Flip.Beam, LIB, "StaticTrail", a0, a1, { width = 5, color = TINT, castId = trailCtx.castId, quality = "Full",
		speciesId = KIT_ID, duration = math.max(0.2, n.expires - serverNow()) })
	n.beam = ok and h or nil
	-- the beam owns its own expiry; the attachments go with the node
	for i = #trailCtx.attachments, 1, -1 do
		if trailCtx.attachments[i] == a0 or trailCtx.attachments[i] == a1 then
			table.remove(trailCtx.attachments, i)
		end
	end
end

local function knotOf(n, now)
	return n.pos + UP * (NODE_H + 0.3 * math.sin(now * 3 + n.seed * 9))
end

local function drawNode(n, now)
	if n.st and not n.st.done and n.st.t and n.at and n.st.t < n.at then
		for _, p in n.parts do
			parkPart(p)
		end
		if n.orb then
			Orb.Hide(n.orb)
		end
		return
	end
	local appear = easeOut(window(now, n.born, n.born + 0.15), 2)
	local out = smooth(window(now, n.expires - 0.4, n.expires))
	local show = appear * (1 - out)
	local law = law11Factor(n.pos, n.pos.Y)
	local pulse = 0.5 + 0.5 * math.sin(now * 9 + n.seed * 6)
	local flash = if n.flashAt then 1 - window(now, n.flashAt, n.flashAt + 0.3) else 0
	local knot = knotOf(n, now)
	if n.orb then
		Orb.Place(n.orb, knot, 2.6 + 0.4 * pulse + 2 * flash, show * (0.35 + 0.3 * flash) * law, show * (0.8 + 0.2 * pulse) * law)
	else
		n.core.Size = Vector3.one * (0.7 + 0.25 * pulse + 0.9 * flash)
		n.core.CFrame = CFrame.new(knot)
		n.core.Transparency = 1 - show * (0.8 + 0.2 * pulse) * law
		n.halo.Size = Vector3.one * (2.6 + 0.4 * pulse + 2 * flash)
		n.halo.CFrame = CFrame.new(knot)
		n.halo.Transparency = 1 - show * (0.35 + 0.3 * flash) * law
	end
	n.print.Size = Vector3.new(0.1, 4.4, 4.4)
	n.print.CFrame = CFrame.new(n.pos + UP * 0.06) * CFrame.Angles(0, 0, math.pi / 2)
	n.print.Transparency = 1 - show * 0.5 * law
	local prev = n.prev and nodes[n.prev]
	if prev and now >= prev.born then
		local slot = math.floor(now / 0.08)
		local a, b = knotOf(prev, now), knot
		local pts = jagLine(n.linkPts or {}, a, b, #n.links, math.min(1.2, (b - a).Magnitude * 0.06), n.seed * 100 + slot * 7.3, nil)
		n.linkPts = pts
		local lawLink = math.min(law, law11Factor(prev.pos, prev.pos.Y))
		for i, p in n.links do
			local mid = (pts[i] + pts[i + 1]) * 0.5 -- a link can cross a warning between its nodes: fade per segment
			poseSeg(p, pts[i], pts[i + 1], 0.3, 1 - show * 0.9 * math.min(lawLink, law11Factor(mid, n.pos.Y)))
		end
		if not n.beam and not n.beamTried then
			n.beamTried = true
			if n.quality ~= "Reduced" then
				linkBeam(n, prev)
			end
		end
	else
		for _, p in n.links do
			parkPart(p)
		end
	end
end

local function stepNodes(now)
	for key, n in nodes do
		if now >= n.expires then
			removeNode(key)
		else
			drawNode(n, now)
		end
	end
end

local function nearestNode(pos, within)
	local best, bestD = nil, within
	for key, n in nodes do
		local d = flat(n.pos - pos).Magnitude
		if d <= bestD then
			best, bestD = key, d
		end
	end
	return best
end

-- A rising discharge at a node (Q trunk flash and any non-R spender): a crossed bolt pair from the floor up `height`
-- studs with the RiseBolt bake at its foot and a storm-deep ring of the node's radius.
local function nodeDischarge(host, pos, t0, height, radius)
	stats.discharges += 1
	local pair = boltPair(host)
	local yaw = hash(pos.X * 0.13 + pos.Z * 0.29) * math.pi
	local fired = false
	addLayer(host, darkRing(host, pos, 1.5, radius or 8, t0, t0 + 0.6))
	addLayer(host, function(t)
		if t < t0 then
			posePair(pair, pos, 0, yaw, 1)
			return true
		end
		local k = window(t, t0, t0 + 0.06)
		local fade = window(t, t0 + 0.12, t0 + 0.4)
		posePair(pair, pos, height * easeOut(k, 2), yaw + math.floor(t / 0.05) * 0.9, 0.05 + 0.95 * fade, true)
		stamp(host, "discharge", height * k * (1 - fade))
		if not fired then
			fired = true
			cue("StaticDischarge", host, pos)
			riseFx(host, pos, height * 1.6, 0.6)
		end
		if fade >= 1 then
			freePair(host, pair)
			return false
		end
		return true
	end)
end

-- A keep strike (M1 finisher): the knot flares and a short forked bolt cracks from it to the floor.
local function nodeStrike(host, n, pos, t0)
	stats.strikes += 1
	if n then
		n.flashAt = serverNow()
	end
	local b = newBolt(host, 4, 1, 2)
	local fired = false
	addLayer(host, function(t)
		if t < t0 then
			b:Hide()
			return true
		end
		local fade = window(t, t0 + 0.08, t0 + 0.3)
		local top = pos + UP * NODE_H
		b:Pose(top, pos + UP * 0.2, { t = t, alpha = 1 - fade, width = 0.35, glow = 1.1, amp = 0.9, forkAt = 0.5, forkLen = 0.5 })
		stamp(host, "nodeStrike", NODE_H * (1 - fade))
		if not fired then
			fired = true
			forkFx(host, pos, 10, 0.4)
		end
		if fade >= 1 then
			b:Hide()
			return false
		end
		return true
	end)
end

-- ── Hook verbs: plants, discharges and strikes (ground Mark CastVerbs with an echo id) ──────────────────────
local function onVerb(payload)
	if payload.verb ~= "Mark" then
		return
	end
	local st = casts[payload.castId] or (L01.Recent and L01.Recent[payload.castId])
	local plants, discharges, strikes = {}, {}, {}
	for _, target in payload.targets or {} do
		local pos = target.from or target.to
		if target.enemyId ~= nil or typeof(pos) ~= "Vector3" then
			continue
		end
		if target.phase == "strike" and target.rod ~= nil then
			table.insert(strikes, { key = target.rod, pos = pos })
		elseif target.ground and target.echo ~= nil then
			if target.phase == "detonate" then
				if target.skipped then
					removeNode(target.echo)
				else
					table.insert(discharges, { key = target.echo, pos = pos, radius = target.radius })
				end
			elseif target.phase == "apply" then
				table.insert(plants, { key = target.echo, pos = pos, life = (target.duration and target.duration > 0) and target.duration or 10 })
			end
		end
	end
	-- Plants: chain them in lay order (the trail); a ring (F, Q) closes its loop.
	local prevKey = nil
	local first = nil
	for _, p in plants do
		local n = plantNode(p.key, p.pos, p.life, payload.castId, prevKey, st and st.quality)
		n.quality = st and st.quality or "Full"
		if st and not st.done and type(payload.at) == "number" then
			-- shown once the planting cast's clock reaches the plant (freeze-safe); E's wake nodes appear as the sheet
			-- passes each one along the lane
			local at = payload.at
			if st.slot == "E" then
				local o, d = frameOf(st)
				local len = (st.footprint and st.footprint.length) or 85
				at += clamp01(flat(p.pos - o):Dot(d) / len) * sweepOf(st)
			end
			n.st, n.at = st, at
		end
		first = first or n
		prevKey = p.key
	end
	if first and #plants >= 6 and st and (st.slot == "F" or st.slot == "Q") then
		first.prev = prevKey
	end
	if #discharges == 0 and #strikes == 0 then
		return
	end
	local host = if st and not st.done then st else ghostState(payload.castId)
	local t0 = if type(payload.at) == "number" then payload.at else clockOf(host.castId)
	if host.ghost then
		t0 = math.min(t0, serverNow())
	end
	for _, s in strikes do
		local key = if nodes[s.key] then s.key else nearestNode(s.pos, 3)
		nodeStrike(host, key and nodes[key], if key then nodes[key].pos else s.pos, t0)
	end
	-- Discharges are listed oldest first (Hooks.Planted). R hops its chain along them; anything else rises at each.
	local n = #discharges
	for k, d in ipairs(discharges) do
		local key = if nodes[d.key] then d.key else nearestNode(d.pos, 4)
		local at = d.pos
		if key then
			at = nodes[key].pos
			removeNode(key)
		end
		if host.slot == "R" and host.relayQueue and not host.relayClosed then
			table.insert(host.relayQueue, at)
		else
			local span = math.min(0.3, 0.025 * (n - 1))
			nodeDischarge(host, at, t0 + (if n > 1 then (k - 1) / (n - 1) * span else 0),
				if host.slot == "Q" then 26 else 16, d.radius or 8)
		end
	end
end

-- Studio: draw `count` fake trail nodes in an arc in front of the local avatar (client-only visual check, no server).
function L01.TestTrail(count, life)
	if not IS_STUDIO then
		return false
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root then
		return false
	end
	local prev = nil
	for i = 1, count or 6 do
		local a = rad(-50 + 100 * (i - 1) / math.max(1, (count or 6) - 1))
		local p = root.Position + (root.CFrame.LookVector * math.cos(a) + root.CFrame.RightVector * math.sin(a)) * 18 - UP * 3
		local key = "test:" .. tostring(os.clock()) .. ":" .. i
		plantNode(key, p, life or 6, "test", prev, "Full")
		prev = key
	end
	return true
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

-- A crackle arc on the floor: own segments along a circular arc (centre, radius r, angles a0..a1 off `dir` toward
-- `right`), a thin storm-blue Neon line riding a storm-deep band (law 10 front in palette darks, never a bright disc).
local function newArc(st, n)
	local arc = { n = n, line = {}, pts = {} }
	for i = 1, n do
		arc.line[i] = own(st, "Block", STORM, Enum.Material.Neon)
	end
	return arc
end

local function poseArc(arc, centre, dir, right, r, a0, a1, h, amp, alpha, t, seed)
	if alpha <= 0.001 or r < 0.5 then
		for _, p in arc.line do
			parkPart(p)
		end
		return
	end
	local slot = math.floor(t / 0.05)
	local pts = arc.pts
	for i = 0, arc.n do
		local a = a0 + (a1 - a0) * i / arc.n
		local radial = dir * math.cos(a) + right * math.sin(a)
		local j = if i == 0 or i == arc.n then 0 else (hash(seed + i * 2.1 + slot * 5.3) - 0.5) * 2 * amp
		pts[i + 1] = centre + radial * (r + j) + UP * (h + math.abs(j) * 0.3)
	end
	for i = 1, arc.n do
		poseSeg(arc.line[i], pts[i], pts[i + 1], 0.28, 1 - alpha)
	end
end

-- M1 · Spine zap. Beats 1 and 2: the tail lashes (right, then left) and cracks like a whip; a forked bolt 14 tall is
-- thrown from the tail tip and rides the beat's front out across the fan on the lash side, over a storm crackle
-- crescent that reaches the fan edge as the damage lands (law 10). Finisher: the tail rears over the back and cracks
-- forward; a twin forked bolt 18 tall races down the short lane with the sweep front (every banked node sparks: hook).
local function beatBolt(st, side, height)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local radius = fp.radius or 26
	local half = rad((fp.angle or 120) / 2)
	local r0 = st.releaseAt
	local s0 = r0 - 0.1 -- the bolt and its front leave 0.1 s before release so the front covers the fan at release
	local reduced = st.quality == "Reduced"
	local bolt = softBolt(st, 7, 2, 3)
	local throw = softBolt(st, 5, 0, 0)
	local haze = hazeSlab(st, GUN)
	local band = mesh(st, "CrescentThin", { material = Enum.Material.SmoothPlastic, color = STORM_DEEP, outline = false, transparency = 1, size = Vector3.one, cframe = PARK })
	local crackle = newArc(st, if reduced then 6 else 10)
	local ang = rad(20) * side -- the bolt rides the lash side of the fan
	local radial = (dir * math.cos(ang) + right * math.sin(ang)).Unit
	local emitted = false
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, r0, 0.12, 0.25)
		-- Positive tail yaw swings the tail tip to the right (+X): coil to the far side, then whip across.
		pose(motion, "tail", rot(-12, -side * 45, 0), load)
		pose(motion, "tail", rot(6, side * 70, 0), strike)
		pose(motion, "spine", rot(0, -side * 12, side * 8), strike)
		fins(motion, 14, load)
		fins(motion, -22, strike)
		pose(motion, "head", rot(-6, -side * 8, 0), strike)
	end
	addLayer(st, function(t)
		if t < s0 then
			local src = tailTip(st)
			if src and not st.charged and t > s0 - 0.08 then
				st.charged = true
				burst(st, "Energy", "SparkShower", { at = CFrame.new(src), size = 6, lifetime = 0.3, color = TINT })
			end
			stamp(st, "tailCharge", window(t, st.windupAt, s0))
			bolt:Hide()
			throw:Hide()
			return true
		end
		local fade = window(t, r0 + 0.12, st.tailUntil)
		local reach = 4 + (radius * 0.72 - 4) * easeOut(window(t, s0, r0 + 0.1), 2)
		local foot = origin + radial * reach + UP * 0.2
		local h = height * (0.4 + 0.6 * easeOut(window(t, s0, s0 + 0.06), 2)) * (1 - 0.3 * fade)
		local top = foot + UP * h + radial * 1.5
		bolt:Pose(top, foot, { t = t, alpha = 1 - fade ^ 1.5, width = 1.15, glow = 2.9, glowAlpha = 0.68, amp = 1.3, forkAt = 0.18, forkLen = 0.32, spread = 30 })
		poseHaze(haze, foot, top, 6, 0.5 + 0.5 * fade, 1.8)
		stamp(st, "bolt", h * (1 - fade))
		-- The throw: a crack from the tail tip to the bolt's top, gone by release + 0.08.
		local src = tailTip(st)
		local thr = 1 - window(t, r0 + 0.02, r0 + 0.08)
		if src and thr > 0 then
			throw:Pose(src, top, { t = t, alpha = thr, width = 0.3, glow = 1.0, amp = 1.0, grow = easeOut(window(t, s0, s0 + 0.05), 2) })
		else
			throw:Hide()
		end
		-- The damage front: a storm-deep band and a crackle line across the fan, out to the fan edge at release + 0.02.
		local fk = window(t, s0, r0 + 0.02)
		local r = math.max(2, radius * easeOut(fk, 2))
		local frontFade = window(t, r0 + 0.1, r0 + 0.3)
		if band then
			local chord = 2 * r * math.sin(half)
			band:SetSize(Vector3.new(1, 0.03, 0.43) * math.max(chord, r * 1.1))
			band:PivotTo(CFrame.lookAlong(origin + UP * 0.4 - dir * r * 0.35, dir))
			band:SetTransparency(0.35 + 0.65 * frontFade)
		end
		poseArc(crackle, origin, dir, right, r * 0.96, -half, half, 0.5, 0.7, 1 - frontFade, t, 3.1 * side)
		stamp(st, "front", r * (1 - frontFade))
		if not emitted and t >= r0 then
			emitted = true
			cue("SpineZap", st, foot)
			forkFx(st, foot, height * 1.5, 0.45)
			burst(st, "Impact", "ImpactFlash", { at = cameraFacing(foot + UP * 2), size = 7, lifetime = 0.2, color = TINT })
		end
		if fade >= 1 then
			bolt:Hide()
			return false
		end
		return true
	end)
end

local function finisherBolts(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local length = fp.length or 50
	local width = fp.width or 16
	local at = partAt(st, 1)
	local dur = math.max(0.1, sweepOf(st))
	local height = 18
	local pair = { softBolt(st, 7, 2, 3), softBolt(st, 7, 2, 3) }
	local hazes = { hazeSlab(st, GUN), hazeSlab(st, GUN) }
	local throw = softBolt(st, 5, 0, 0)
	local band = mesh(st, "CrescentThick", { material = Enum.Material.SmoothPlastic, color = STORM_DEEP, outline = false, transparency = 1, size = Vector3.one, cframe = PARK })
	local crackle = newArc(st, 8)
	local light = castLight(st, STORM, 28)
	local launched, landed = false, false
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.15, 0.3)
		-- Negative tail pitch raises the tail tip over the back (the tail points +Z); positive cracks it down.
		pose(motion, "tail", rot(-80, 0, 0), load)
		pose(motion, "tail", rot(40, 0, 0), strike)
		rootRot(motion, 14, 0, 0, load) -- rears
		rootRot(motion, -10, 0, 0, strike)
		lift(motion, 2, load + strike)
		fins(motion, 30, load)
		fins(motion, -28, strike)
		pose(motion, "head", rot(-10, 0, 0), strike)
	end
	addLayer(st, function(t)
		if t < st.releaseAt - 0.06 then
			stamp(st, "rearCharge", window(t, st.windupAt, st.releaseAt))
			for _, b in pair do
				b:Hide()
			end
			return true
		end
		local k = window(t, at, at + dur)
		local fade = window(t, at + dur + 0.05, st.tailUntil)
		local along = 3 + (length - 3) * k
		local centre = origin + dir * along
		local rise = easeOut(window(t, st.releaseAt - 0.06, at), 2)
		local h = height * (0.35 + 0.65 * rise) * (1 - 0.3 * fade)
		for i, b in pair do
			local s = if i == 1 then 1 else -1
			local foot = centre + right * s * width * 0.28 + UP * 0.2
			local top = foot + UP * h + dir * 2.5 - right * s * 1.5
			b:Pose(top, foot, { t = t + i * 0.021, alpha = 1 - fade ^ 1.4, width = 0.9, glow = 2.6, amp = 1.5, forkAt = 0.2, forkLen = 0.34, spread = 32 })
			poseHaze(hazes[i], foot, top, 7, 0.5 + 0.5 * fade, 2)
		end
		stamp(st, "twinBolt", h * (1 - fade))
		local src = tailTip(st)
		local thr = 1 - window(t, at + 0.02, at + 0.1)
		if src and thr > 0 then
			throw:Pose(src, centre + UP * h, { t = t, alpha = thr, width = 0.35, glow = 1.2, amp = 1.2 })
		else
			throw:Hide()
		end
		if band then
			band:SetSize(Vector3.new(1, 0.07017, 0.4358) * width * 1.05)
			band:PivotTo(CFrame.lookAlong(centre + UP * 0.35 + dir * 2, dir))
			band:SetTransparency(if t < at then 1 else 0.35 + 0.65 * fade)
		end
		local fr = width * 0.55
		poseArc(crackle, centre - dir * fr * 0.6, dir, right, fr, -rad(60), rad(60), 0.45, 0.6, if t < at then 0 else 1 - fade, t, 7.7)
		stamp(st, "frontX", (1 - fade) * width)
		moveLight(light, centre + UP * 8, 2 * (1 - fade) * rise)
		if t >= at and not launched then
			launched = true
			cue("SpineCrack", st, centre)
			forkFx(st, centre, 26, 0.5)
			burst(st, "Impact", "SpeedCone", { at = CFrame.lookAlong(origin + UP * 5, dir), size = 20, lifetime = 0.35, direction = dir })
		end
		if k >= 1 and not landed then
			landed = true
			burst(st, "Impact", "ImpactFlash", { at = cameraFacing(centre + UP * 3), size = 10, lifetime = 0.22, color = TINT })
			riseFx(st, centre, 24, 0.6, TINT)
		end
		return fade < 1
	end)
end

function Moves.M1(st)
	if st.finisher or st.beat == 3 then
		finisherBolts(st)
	elseif st.beat == 2 then
		beatBolt(st, -1, 14)
	else
		beatBolt(st, 1, 14)
	end
end

-- E · Gilded tempest (DIVE, L-L). The caster banks onto its right wingtip and dives the lane at the server sweep front
-- (the movement runs exactly the sweep). A sheet of gold lightning 24 tall hangs from the wake bar under that wingtip to
-- the floor, built ACROSS the lane (the lane's width, facing the follow camera: never end-on, G4), travelling with the
-- front; every 12 studs it leaves an after-sheet hanging (the whole way, all behind the front) that fades. A storm-deep
-- scorch band lies along the lane behind it; white sparks splash where it meets the floor.
local E_H = 24.5 -- the sheet's top over the floor (slot minimum 24)
local E_GHOST = 12 -- studs between after-sheets

function Moves.E(st)
	-- Server clock (DIVE): the caster dives the lane from release to the move's end (contact - travel); the damage front
	-- then sweeps the lane from its start (contact .. contact + sweep). So the curtain rides the caster's wingtip the whole
	-- dive (full height at release), leaves an after-sheet hanging every E_GHOST studs of the route, and stays hanging at
	-- the stop while the server front runs up the lane behind it, discharging each after-sheet as it passes; when the
	-- front reaches the stop the curtain discharges and falls away. The scorch band is the drawn front (law 10).
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local length = fp.length or 85
	local width = fp.width or 23.4
	local at = partAt(st, 1)
	local dur = math.max(0.1, sweepOf(st))
	local r0 = st.releaseAt
	local moveEnd = math.max(r0 + 0.05, (st.contactAt or at) - 0.05)
	local reduced = st.quality == "Reduced"
	local nHang = if reduced then 4 else 9
	local hangers = {}
	for i = 1, nHang do
		hangers[i] = newBolt(st, 5, 0, 0, false)
	end
	local bar = newBolt(st, 8, 0, 0)
	local haze = hazeSlab(st, GUN)
	local scorch = own(st, "Block", STORM_DEEP, Enum.Material.SmoothPlastic)
	local light = castLight(st, STORM, 30)
	local sheet, a0, a1 = nil, nil, nil
	local ghosts = {}
	local fired, ended, charged = false, false, false
	local lastSpark = 0
	local unfurl0 = r0 - 0.08
	local stopAt = nil
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, r0))
		local hold = 1 - smooth(window(t, at + dur, at + dur + 0.35))
		-- Bank onto the right wingtip (negative root roll), nose down, the low fin reaching for the floor.
		rootRot(motion, -10, 0, -70, load * hold)
		pose(motion, "wingR", rot(0, 0, -22), load * hold)
		pose(motion, "wingL", rot(0, 0, -12), load * hold)
		flap(motion, t * 16, 14, (1 - load * 0.5) * hold)
		pose(motion, "tail", rot(-8, 0, 0), load * hold)
	end
	-- Where the curtain hangs at cast time t: under the caster (its live root, flattened to the lane floor) while it dives,
	-- then fixed where it stopped.
	local function curtainAt(t)
		if stopAt and t >= moveEnd then
			return stopAt
		end
		local root = casterRoot(st)
		local ride = length * smooth(window(t, r0, moveEnd))
		local p = origin + dir * ride
		if root then
			local rel = flat(root.Position - origin)
			local along = math.clamp(rel:Dot(dir), 0, length)
			p = origin + dir * along
		end
		p = Vector3.new(p.X, origin.Y, p.Z) + dir * 3
		if t >= moveEnd then
			stopAt = p
		end
		return p
	end
	addLayer(st, function(t)
		if t < unfurl0 then
			local tip = wingtip(st)
			if tip and not charged and t > st.windupAt + 0.12 then
				charged = true
				sburst(st, "StaticTrail", { at = cameraFacing(tip), size = 9, lifetime = 0.4, color = TINT })
				burst(st, "Energy", "SparkShower", { at = CFrame.new(tip), size = 6, lifetime = 0.35, color = TINT })
			end
			stamp(st, "wingCharge", window(t, st.windupAt, unfurl0))
			return true
		end
		local k = window(t, at, at + dur) -- the server front's share of the lane
		local fade = window(t, at + dur + 0.05, at + dur + 0.45)
		local fsrv = length * k
		local centre = curtainAt(t)
		local grow = easeOut(window(t, unfurl0, r0 - 0.02), 2)
		local vis = 1 - fade
		local topL = centre - right * width * 0.5 + UP * (E_H - 2.5)
		local topR = centre + right * width * 0.5 + UP * E_H
		-- the wake bar under the wingtip and the hanging bolts
		bar:Pose(topL, topR, { t = t, alpha = vis, width = 0.55, glow = 2.0, amp = 0.9, hold = 0.05 })
		for i, hb in hangers do
			local u = (i - 0.5) / nHang
			local top = topL:Lerp(topR, u)
			local foot = Vector3.new(top.X, origin.Y + 0.2, top.Z) - dir * (0.8 + 0.8 * hash(i * 3.7 + math.floor(t / 0.05)))
			hb:Pose(top, foot, { t = t + i * 0.013, alpha = vis * (0.75 + 0.25 * hash(i + math.floor(t / 0.04))), width = 0.45, glow = 2.4, amp = 1.1, grow = grow })
		end
		poseHaze(haze, centre + UP * 0.2 + dir * 1.5, centre + UP * E_H + dir * 1.5, width * 0.7, 0.5 + 0.5 * fade, 2.2)
		stamp(st, "sheet", E_H * grow * vis)
		stamp(st, "front", fsrv * vis)
		-- the sheet's Niagara body: a GoldSheet beam from the bar to the floor, moved with the curtain
		if not sheet and Species and Species.GoldSheet then
			sheet, a0, a1 = sheetBeam(st, "GoldSheet", centre + UP * E_H, centre + UP * 0.2, width * 1.4, nil, TINT)
		end
		if a0 and a1 then
			a0.WorldPosition = centre + UP * E_H
			a1.WorldPosition = centre + UP * 0.2
			if fade >= 0.6 and sheet then
				stopFlip(sheet)
				sheet = nil
			end
		end
		-- after-sheets laid behind the riding curtain every E_GHOST studs (Reduced: every second one), each hanging
		-- until the server front reaches it, then discharging
		local step = if reduced then E_GHOST * 2 else E_GHOST
		local laid = (centre - dir * 3 - origin):Dot(dir)
		while (#ghosts + 1) * step <= math.min(laid, length - 4) do
			local d = (#ghosts + 1) * step
			local gc = origin + dir * d
			local g = { d = d, pos = gc }
			g.h = sheetBeam(st, "GoldSheet", gc + UP * (E_H - 1), gc + UP * 0.2, width * 1.2, nil, TINT)
			table.insert(ghosts, g)
		end
		for _, g in ghosts do
			if not g.done and t >= at and fsrv >= g.d then
				g.done = true
				if g.h then
					stopFlip(g.h)
					g.h = nil
				end
				if not reduced then
					forkFx(st, g.pos, 22, 0.4)
				end
				burst(st, "Energy", "SparkShower", { at = CFrame.new(g.pos + UP * 0.5), size = 8, lifetime = 0.3, color = TINT })
			end
		end
		-- the scorch band along the lane behind the server front (palette dark)
		if scorch then
			if fsrv > 0.5 then
				scorch.Size = Vector3.new(width * 0.75, 0.12, fsrv)
				scorch.CFrame = CFrame.lookAlong(origin + dir * (fsrv * 0.5) + UP * 0.08, dir)
				scorch.Transparency = 0.5 + 0.5 * window(t, at + dur, st.tailUntil)
			else
				parkPart(scorch)
			end
		end
		moveLight(light, centre + UP * 12, 2.4 * vis * grow)
		if t >= r0 and not fired then
			fired = true
			cue("GildedTempest", st, centre)
			burst(st, "Impact", "ImpactFlash", { at = cameraFacing(centre + UP * 4), size = 14, lifetime = 0.25, color = TINT })
		end
		if t >= at and k < 1 and t - lastSpark > (if reduced then 0.12 else 0.06) then
			lastSpark = t
			local p = origin + dir * fsrv + right * (hash(t * 7.1) - 0.5) * width * 0.9
			burst(st, "Energy", "SparkShower", { at = CFrame.new(p + UP * 0.5), size = 7, lifetime = 0.3, color = TINT })
		end
		if k >= 1 and not ended then
			ended = true
			cue("TempestEnd", st, centre)
			forkFx(st, centre, 34, 0.5)
			riseFx(st, centre, 30, 0.6, TINT)
			addLayer(st, darkRing(st, centre, 3, 14, t, t + 0.7))
		end
		if fade >= 1 then
			bar:Hide()
			for _, hb in hangers do
				hb:Hide()
			end
			parkPart(haze)
			for _, g in ghosts do
				if g.h then
					stopFlip(g.h)
					g.h = nil
				end
			end
			return t < st.tailUntil and scorch ~= nil and scorch.Transparency < 0.99
		end
		return true
	end)
end

-- F · Bank reversal (SPIN, D-M at the caster). The ray flips its bank (a roll from the left bank through level to the
-- right bank, rising 3) and the trail behind it whips 360 degrees round it as a ring of lightning r18, tilted so its far
-- side stands 14 tall (an ellipse from the follow camera, never a flat disc); short bolts drop from the ring to the floor
-- as the whip passes. The near arc in the camera cone is culled (law 8). A storm-deep crackle web covers the disc at
-- release (the law 10 front); the server plants eight Static nodes on a ring r14 (hook).
local F_R = 18

function Moves.F(st)
	local fp = st.footprint or {}
	local centre = typeof(fp.origin) == "Vector3" and fp.origin or (st.origin or Vector3.zero)
	local dir = st.direction
	local right = rightOf(dir)
	local radius = fp.radius or 22
	local reduced = st.quality == "Reduced"
	-- Retrofit G04: the whip ring is 7 Beam bolts round the ring (4 at Reduced), each with 4 (3) jagged body legs, so
	-- it keeps the 28 (12) jagged legs of the old Neon block chain; the head draws each bolt with grow.
	local n = if reduced then 4 else 7
	local ring = {}
	for i = 1, n do
		ring[i] = newBolt(st, 4, 0, 0)
	end
	local nDrop = if reduced then 4 else 8
	local drops = {}
	for i = 1, nDrop do
		drops[i] = newBolt(st, 3, 0, 0, false)
	end
	local s0, s1 = st.releaseAt - 0.12, st.releaseAt + 0.03
	local far = -towardCamera(centre)
	local theta0 = math.pi -- the whip starts behind the ray (its tail side)
	local pts = {}
	local web = nil
	local light = castLight(st, STORM, 30)
	local fired = false
	local passed = {}
	local function ringPoint(a, t, i)
		local radial = dir * math.cos(a) + right * math.sin(a)
		local slot = math.floor(t / 0.05)
		local jr = (hash(i * 2.3 + slot * 1.9) - 0.5) * 1.6
		local jh = (hash(i * 4.1 + slot * 3.7) - 0.5) * 1.6
		local h = 7 + 7 * radial:Dot(far)
		return centre + radial * (F_R + jr) + UP * math.max(1.5, h + jh), radial
	end
	st.perform = function(t, motion)
		local w = 1 - smooth(window(t, s1 + 0.15, st.tailUntil))
		local load = smooth(window(t, st.windupAt, s0))
		local flip = smooth(window(t, s0, s1 + 0.04))
		-- Positive root roll lifts the right side (banked left); the flip rolls through level to the right bank.
		rootRot(motion, 0, 0, (60 * load * (1 - flip) - 60 * flip) * w, 1)
		lift(motion, -0.5 * load * (1 - flip) + 3 * flip * w, 1)
		pose(motion, "tail", rot(0, 140 * math.sin(flip * math.pi), 0), w)
		fins(motion, 25 * (1 - flip) - 20 * flip, w)
		pose(motion, "head", rot(-8 * flip, 0, 0), w)
	end
	addLayer(st, function(t)
		if t < s0 then
			stamp(st, "bankCharge", window(t, st.windupAt, s0))
			return true
		end
		local head = theta0 + 2 * math.pi * easeOut(window(t, s0, s1), 1.6)
		local fade = window(t, s1 + 0.12, st.tailUntil)
		local vis = 1 - fade
		for i = 0, n do
			pts[i + 1] = select(1, ringPoint(theta0 + 2 * math.pi * i / n, t, i % n))
		end
		local shown = 0
		for i = 1, n do
			local aStart = theta0 + 2 * math.pi * (i - 1) / n
			local aEnd = theta0 + 2 * math.pi * i / n
			local grow = clamp01((head - aStart) / (aEnd - aStart))
			local aMid = (aStart + aEnd) * 0.5
			local mid = centre + (dir * math.cos(aMid) + right * math.sin(aMid)) * F_R + UP * ((pts[i].Y + pts[i + 1].Y) * 0.5 - centre.Y)
			if grow <= 0.001 or inCameraCone(mid, centre, 10, 100) then
				ring[i]:Hide()
			else
				local nearHead = 1 - clamp01((head - aEnd) / 0.8)
				ring[i]:Pose(pts[i], pts[i + 1], { t = t + i * 0.013, alpha = vis, width = 0.55 + 0.5 * nearHead, glow = 2.0 + 1.2 * nearHead,
					amp = 0.8, grow = grow })
				shown += grow
			end
		end
		stamp(st, "whipRing", 14 * shown / n * vis)
		-- the drops: a short bolt from the ring to the floor as the whip head passes each
		for d = 1, nDrop do
			local a = theta0 + 2 * math.pi * (d - 0.5) / nDrop
			local top, radial = ringPoint(a, t, 100 + d)
			local foot = centre + radial * F_R + UP * 0.2
			local cull = inCameraCone(foot, centre, 10, 100)
			if head >= a and not cull then
				if not passed[d] then
					passed[d] = t
					if d % 2 == 0 then
						forkFx(st, foot, 18, 0.45)
					end
					sburst(st, "StaticTrail", { at = cameraFacing(top), size = 10, lifetime = 0.35, color = TINT })
				end
				local dv = 1 - window(t, passed[d] + 0.08, passed[d] + 0.3)
				drops[d]:Pose(top, foot, { t = t + d * 0.017, alpha = dv * vis, width = 0.35, amp = 0.9 })
			else
				drops[d]:Hide()
			end
		end
		if t >= st.releaseAt - 0.02 and not web then
			web = floorWeb(st, centre, radius * 1.5, hash(st.started or 0) * 6.28)
		end
		if web then
			web:SetTransparency(0.4 + 0.6 * window(t, st.releaseAt + 0.1, st.tailUntil))
			stamp(st, "web", radius * (1 - fade))
		end
		moveLight(light, centre + UP * 8, 2 * vis * window(t, s0, s1))
		if t >= st.releaseAt and not fired then
			fired = true
			cue("BankReversal", st, centre)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(centre + UP * 0.2), size = radius * 2, lifetime = 0.5, color = TINT_FLOOR })
			if not reduced then
				burst(st, "Impact", "DustSkirt", { at = CFrame.new(centre + UP * 0.5), size = 26, lifetime = 0.7, color = TINT_FLOOR })
			end
			addLayer(st, darkRing(st, centre, 4, radius, t, t + 0.55))
		end
		return fade < 1
	end)
end

-- R · Spine relay (CHAIN, F-M). The tail rears over the back and fires: an arch of lightning leaps from the tail tip
-- (peaking 20 over the floor) into the fan, then hops through five fan nodes 0.035 s apart, and on along every banked
-- Static node the server discharges (detonation Marks, oldest first). Each landing throws a node column 16 tall and a
-- 10-radius blast ring in palette dark. A storm-deep crackle web covers the fan at release (law 10).
local R_FAN = { { 0.45, -8 }, { 0.78, -46 }, { 0.95, -12 }, { 0.8, 28 }, { 0.6, 58 } } -- fraction of radius, deg off aim (+ = right)
local R_HOP = 0.035

function Moves.R(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local radius = fp.radius or 32
	local r0 = st.releaseAt
	local reduced = st.quality == "Reduced"
	local nArc = if reduced then 3 else 5
	local arcs = {}
	for i = 1, nArc do
		arcs[i] = newBolt(st, if reduced then 5 else 6, 0, 0)
	end
	local floorY = origin.Y
	local hops = {}
	local first = r0 - 0.07
	for i, node in R_FAN do
		local a = rad(node[2])
		local p = origin + (dir * math.cos(a) + right * math.sin(a)) * radius * node[1]
		hops[i] = { pos = Vector3.new(p.X, floorY, p.Z), at = first + (i - 1) * R_HOP }
	end
	st.relayQueue = {}
	local web = nil
	local light = castLight(st, STORM, 30)
	local lastAt = hops[#hops].at
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, r0, 0.2, 0.35)
		pose(motion, "tail", rot(-70, 0, 0), load) -- the tail spine rears over the back
		pose(motion, "tail", rot(30, 0, 0), strike) -- and fires
		pose(motion, "head", rot(-15, 0, 0), load)
		rootRot(motion, 6, 0, 0, strike)
		fins(motion, -10, load)
		fins(motion, 20, strike)
		pose(motion, "spine", rot(8, 0, 0), strike)
	end
	addLayer(st, function(t)
		-- queued trail discharges join the chain in arrival order
		while #st.relayQueue > 0 do
			local p = table.remove(st.relayQueue, 1)
			lastAt = math.max(lastAt + R_HOP, t)
			table.insert(hops, { pos = p, at = lastAt, trail = true })
		end
		if t > st.tailUntil - 0.3 then
			st.relayClosed = true
		end
		if t < first then
			local src = tailTip(st)
			if src and not st.charged and t > first - 0.12 then
				st.charged = true
				burst(st, "Energy", "SparkShower", { at = CFrame.new(src), size = 8, lifetime = 0.35, color = TINT })
			end
			stamp(st, "spineCharge", window(t, st.windupAt, first))
			return true
		end
		local live = false
		local used = {}
		for i, hop in hops do
			if t < hop.at then
				live = true
				continue
			end
			local prev = if i == 1 then (tailTip(st) or (origin + UP * 3)) else hops[i - 1].pos + UP * 0.5
			local arcEnd = hop.at + (if reduced then 0.1 else 0.16)
			if t < arcEnd then
				live = true
				local slot = (i - 1) % nArc + 1
				if not used[slot] then
					used[slot] = true
					local dist = (hop.pos - prev).Magnitude
					local peak = if i == 1 then 20 else math.min(20, 6 + 0.25 * dist)
					local bow = math.max(2, peak - (math.max(prev.Y, hop.pos.Y) - floorY))
					arcs[slot]:Pose(prev, hop.pos + UP * 0.3, { t = t + i * 0.011, alpha = 1 - window(t, hop.at + 0.07, arcEnd), width = 0.5,
						glow = 1.8, amp = math.min(2.2, 0.08 * dist), bow = bow, grow = easeOut(window(t, hop.at - 0.02, hop.at + 0.02), 2) })
					stamp(st, "chain", peak)
				end
			end
			-- the landing: a node column 16 tall, the fork bake and a 10-radius dark ring
			if not hop.fired then
				hop.fired = true
				hop.pair = boltPair(st)
				hop.yaw = hash(i * 1.9) * math.pi
				cue(if hop.trail then "RelayNode" else "RelayHop", st, hop.pos)
				forkFx(st, hop.pos, 24, 0.5)
				addLayer(st, darkRing(st, hop.pos, 2, 10, hop.at, hop.at + 0.5))
				if hop.trail and not reduced then
					riseFx(st, hop.pos, 22, 0.6)
				end
			end
			if hop.pair then
				local cf = window(t, hop.at + 0.1, hop.at + 0.32)
				posePair(hop.pair, hop.pos, 16 * easeOut(window(t, hop.at, hop.at + 0.04), 2), hop.yaw + math.floor(t / 0.05), 0.05 + 0.95 * cf)
				stamp(st, "column", 16 * (1 - cf))
				if cf >= 1 then
					freePair(st, hop.pair)
					hop.pair = nil
				else
					live = true
				end
			end
		end
		for slot = 1, nArc do
			if not used[slot] then
				arcs[slot]:Hide()
			end
		end
		if t >= first - 0.03 and not web then
			web = floorWeb(st, origin + dir * radius * 0.5, radius * (if st.quality == "Reduced" then 1.1 else 1.4), 0)
			cue("SpineRelay", st, origin)
		end
		if web then
			web:SetTransparency(0.4 + 0.6 * window(t, r0 + 0.15, st.tailUntil))
			stamp(st, "web", radius * (1 - window(t, r0 + 0.15, st.tailUntil)))
		end
		moveLight(light, origin + dir * radius * 0.5 + UP * 10, 2.4 * (1 - window(t, r0 + 0.1, r0 + 0.5)))
		return live or t < st.tailUntil - 0.2
	end)
end

-- ── Q set piece: storm, then the inverted world (one per client; a second cast extends it) ──────────────────────
-- Return 1 (lead, 2 Dec 11:35): the S52 night pattern. This client's Lighting runs to night under the gathering storm
-- (dense gunmetal haze, storm-slate grade, the lime world sinks dark); at the inversion the haze clears off a clean
-- slate-blue night sky while the world stays dim, so the storm-blue floor and the white-gold bolts are the light. The
-- grade is removed and the clock, brightness, ambients and Atmosphere are put back exactly at the end.
-- b4sky (2 Dec): the grade, the Lighting and the Atmosphere go through the shared SkySetPiece arbiter, which captures
-- the base once for every overlapping sky cast and restores it when the last one ends (S47 Q then L01 Q left the sky
-- stuck at S47's sunset when each cast saved and restored its own copy).
local SkySetPiece = optional(controllers, "SkySetPiece")
local stormSky = nil

local function acquireSky(st, center)
	if st.kind ~= "avatar" or not player or st.userId ~= player.UserId then
		return nil
	end
	if stormSky and not stormSky.done then
		if st.tailUntil > stormSky.untilAt then
			stormSky.untilAt = st.tailUntil
			stormSky.castId = st.castId
		end
		return stormSky
	end
	local sk = { castId = st.castId, center = center, startAt = st.windupAt + 0.15, fullAt = st.windupAt + 0.9, invertAt = st.releaseAt,
		untilAt = st.tailUntil, reduced = st.quality == "Reduced" }
	local piece = SkySetPiece.Push("L01")
	sk.piece = piece
	sk.saved = { clock = piece:Base("Lighting", "ClockTime"), brightness = piece:Base("Lighting", "Brightness"),
		ambient = piece:Base("Lighting", "Ambient"), outdoor = piece:Base("Lighting", "OutdoorAmbient") }
	if piece:Base("Atmosphere", "Color") ~= nil then
		local function base(key)
			return piece:Base("Atmosphere", key)
		end
		sk.atmo = { Color = base("Color"), Decay = base("Decay"), Haze = base("Haze"), Glare = base("Glare"), Density = base("Density") }
	end
	stormSky = sk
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
	if stormSky == sk then
		stormSky = nil
	end
end

local SKY_STORM = Color3.fromRGB(150, 164, 196) -- storm slate tint (phase 1)
local SKY_CLEAR = Color3.fromRGB(196, 212, 240) -- the cleared, inverted night sky (phases 2-3): cool slate blue

local function stepSky()
	local sk = stormSky
	if not sk then
		return
	end
	-- On the cast clock (a Director hold pauses it), never wall time: rework 1 found the wall-clock sky ending during
	-- the gate's holds, so the held frames showed the normal sky.
	local now = clockOf(sk.castId)
	if now > sk.untilAt + 0.05 then
		endSky(sk)
		return
	end
	local on = smooth(window(now, sk.startAt, sk.fullAt))
	local inv = smooth(window(now, sk.invertAt - 0.22, sk.invertAt - 0.02)) -- the haze clears as the ray rolls over (rework 1)
	local off = smooth(window(now, sk.untilAt - 0.9, sk.untilAt))
	local camera = Workspace.CurrentCamera
	local d = if camera then (camera.CFrame.Position - sk.center).Magnitude else 0
	local near = 1 - clamp01((d - 130) / 60)
	local storm = on * (1 - inv) * near
	local clear = inv * (1 - off) * near
	sk.amount = math.max(storm, clear)
	local props = {
		ColorCorrection = {
			Brightness = (if sk.reduced then -0.06 else -0.1) * storm,
			Saturation = -0.3 * storm + 0.08 * clear,
			Contrast = 0.1 * storm + 0.16 * clear,
			TintColor = Color3.new(1, 1, 1):Lerp(SKY_STORM, storm):Lerp(SKY_CLEAR, clear),
		},
	}
	local sv = sk.saved
	-- Phase 1 sinks to a dark slate storm (rework 1 clips: running the clock to midnight under the Director's
	-- Ultimate dim went black at gameplay speed); the cleared inverted world is half lit with blue ambients.
	props.Lighting = {
		ClockTime = (sv.clock + ((19.2 - sv.clock) % 24) * 0.5 * storm) % 24,
		Brightness = sv.brightness * (1 - 0.5 * storm - 0.6 * clear),
		Ambient = sv.ambient:Lerp(Color3.fromRGB(30, 36, 52), storm):Lerp(Color3.fromRGB(44, 64, 120), clear),
		OutdoorAmbient = sv.outdoor:Lerp(Color3.fromRGB(40, 46, 62), storm):Lerp(Color3.fromRGB(46, 64, 112), clear),
	}
	local a = sk.atmo
	if a then
		local amt = math.max(storm, clear)
		local isStorm = storm >= clear
		props.Atmosphere = {
			Color = a.Color:Lerp(if isStorm then Color3.fromRGB(96, 108, 132) else SLATE:Lerp(STORM, 0.3), amt),
			Decay = a.Decay:Lerp(if isStorm then GUN else Color3.fromRGB(70, 92, 140), amt),
			Haze = a.Haze + ((if isStorm then 2.6 else 0.6) - a.Haze) * amt,
			Glare = a.Glare + (0 - a.Glare) * amt,
			Density = a.Density + ((if isStorm then math.max(a.Density, 0.42) else 0.3) - a.Density) * amt,
		}
	end
	sk.piece:Set(props)
end

-- Q · Storm inversion (ERUPT, MULTI: three D-XL upward-strike pulses and the D-S trunk at the field centre, 60 ahead).
-- Phase 1 (wind-up 2.05 s): the ray lifts off and flies one great loop (r30, 27 up) round the field; thundercloud is laid
-- in its wake until a ring of storm hangs above (gunmetal cloud bodies with storm-blue lit rims, flashes inside), and
-- the sky darkens. Release: the ray rolls onto its back over the centre (46 up); the world inverts: the cloud ring drops
-- and flattens into a storm-blue lit floor (palette darks with blue veins, never a bright disc) and the sky clears.
-- Phase 2 (2 s): dozens of upward bolts (white cores, gold glow) leap 25-40 from the floor, in waves on the server's
-- pulses, each lifting gunmetal bricks with it. Phase 3: the trunk bolt 12 across rises from the centre to the ray, the
-- ring's banked nodes discharge upward (hook), the ray rights itself in the flash, then the storm drains away and the
-- ray glides back. On a manual cast the owner's own L01 follower flies the loop (a static head leads it either way).
local Q_RING_R = 30
local Q_RING_H = 27
local Q_RAY_H = 46 -- the ray over the centre: the trunk's height (slot minimum 45)
local Q_TRUNK = 12 -- trunk across (its gold sleeve); the white core is a quarter of it

function Moves.Q(st)
	local fp = st.footprint or {}
	local partsFp = fp.parts or {}
	local fieldFp = partsFp[1] or {}
	local centre = typeof(fieldFp.origin) == "Vector3" and fieldFp.origin or (st.origin or Vector3.zero)
	local fieldR = fieldFp.radius or 40
	local dir = st.direction
	local right = rightOf(dir)
	local reduced = st.quality == "Reduced"
	local w0, r0 = st.windupAt, st.releaseAt
	local c0 = partAt(st, 1)
	local pulses = { partAt(st, 1), partAt(st, 2), partAt(st, 3) }
	local T4 = partAt(st, 4)
	local loop0, loop1 = w0 + 0.25, r0 - 0.25
	local phi0 = math.pi -- the loop starts on the caster's side of the field
	local top = centre + UP * Q_RAY_H
	local casterStart = typeof(st.origin) == "Vector3" and st.origin or (centre - dir * 60)
	acquireSky(st, centre)
	if st.kind ~= "pet" then
		st.performOwnerPet = true -- the owner's own L01 follower flies the loop for the player's ultimate
	end

	local function ringAt(phi)
		return centre + (dir * math.cos(phi) + right * math.sin(phi)) * Q_RING_R + UP * Q_RING_H
	end
	local function phiAt(t)
		return phi0 + 2 * math.pi * smooth(window(t, loop0, loop1))
	end
	-- Where the ray is (world), and which way it faces, at cast time t.
	local function rayFrame(t, homePos)
		local home = homePos or casterStart + UP * 4
		if t < loop0 then
			local k = smooth(window(t, w0, loop0))
			local p = home:Lerp(ringAt(phi0), k)
			return CFrame.lookAlong(p, unitFlat(ringAt(phi0 + 0.3) - home, dir)), 0
		elseif t < loop1 then
			local phi = phiAt(t)
			local tangent = -dir * math.sin(phi) + right * math.cos(phi)
			return CFrame.lookAlong(ringAt(phi), tangent), 35
		elseif t < T4 + 1.0 then -- hovers while the trunk holds
			local k = smooth(window(t, loop1, r0))
			local p = ringAt(phi0 + 2 * math.pi):Lerp(top, k) + UP * 0.6 * math.sin(t * 2.2)
			local roll = 180 * smooth(window(t, r0 - 0.1, r0 + 0.2)) * (1 - smooth(window(t, T4, T4 + 0.25)))
			return CFrame.lookAlong(p, dir), roll
		end
		local k = smooth(window(t, T4 + 1.0, st.tailUntil - 0.2))
		return CFrame.lookAlong(top:Lerp(home, k), dir), 0
	end
	st.perform = function(t, motion)
		local model = st.model
		if not model or not model.PrimaryPart then
			return
		end
		local M = model.PrimaryPart.CFrame
		local frame, roll = rayFrame(t, M.Position)
		local w = 1 - smooth(window(t, st.tailUntil - 0.25, st.tailUntil))
		if w <= 0.001 then
			return
		end
		local desired = frame * rot(0, 0, roll)
		motion.root = CFrame.identity:Lerp(M:Inverse() * desired, w)
		flap(motion, t * 9, 26, w)
		if t >= T4 and t < T4 + 0.4 then
			fins(motion, 35, 1 - window(t, T4 + 0.15, T4 + 0.4)) -- fins flung wide in the flash
		end
	end

	-- 1. The static head that leads the loop (marks the ray even without a body), then crowns the ray.
	-- Retrofit G04: the head is an orb (storm-blue SphereShell halo, white core, glow sheet); balls only as the fallback.
	local headOrb = nil
	if Orb and Orb.Ready() then
		st.orbs = st.orbs or Orb.New({ castId = st.castId, quality = st.quality, speciesId = KIT_ID, colour = STORM, core = CORE,
			tint = TINT_STORM, onError = noteError })
		headOrb = Orb.Add(st.orbs, { size = 5, core = 1.8 / 5, coreOff = 0.15, shell = 0.55, glow = 3.4, hero = true,
			life = math.max(1, T4 + 1 - w0) })
	end
	local head = if headOrb then nil else own(st, "Ball", CORE, Enum.Material.Neon)
	local headHalo = if headOrb then nil else own(st, "Ball", STORM, Enum.Material.Neon)
	local lastTrail = 0
	addLayer(st, function(t)
		local frame = rayFrame(t)
		local pos = frame.Position
		local vis = window(t, w0, w0 + 0.15) * (1 - window(t, T4 + 0.4, T4 + 0.9))
		if headOrb then
			Orb.Place(headOrb, pos, 5 + math.sin(t * 20), vis, vis)
		end
		if head then
			head.Size = Vector3.one * 1.8
			head.CFrame = CFrame.new(pos)
			head.Transparency = 1 - vis
		end
		if headHalo then
			headHalo.Size = Vector3.one * (5 + math.sin(t * 20))
			headHalo.CFrame = CFrame.new(pos)
			headHalo.Transparency = 1 - vis * 0.45
		end
		if t >= loop0 and t < loop1 and t - lastTrail > (if reduced then 0.16 else 0.08) then
			lastTrail = t
			sburst(st, "StaticTrail", { at = cameraFacing(pos), size = 8, lifetime = 0.45, color = TINT_STORM })
		end
		stamp(st, "rayHead", vis * (pos.Y - centre.Y))
		return t < T4 + 1
	end)

	-- 2. The thundercloud ring laid in the loop's wake, then sunk into the floor at the inversion.
	local nCloud = if reduced then 10 else 24
	-- Retrofit G04: each clump is a smoke lobe in the gunmetal tone (one group per pair of clumps, so the ring stays a
	-- ring of separate clouds) and the Neon rim's flash is a hot lobe in storm blue; balls only as the fallback.
	local field = nil
	if Soft and Soft.Ready() then
		field = Soft.New({ castId = st.castId, quality = st.quality, speciesId = KIT_ID, floorY = st.floorY, hotTint = STORM,
			warning = warningOpacity, onError = noteError })
		st.soft = field
	end
	local CLOUD = { name = "cloud" }
	if field then
		Soft.Reserve(field, GUN, 4, CLOUD)
		Soft.Reserve(field, STORM, 4, nil, true)
	end
	local clumps = {}
	for i = 1, nCloud do
		local phi = phi0 + 2 * math.pi * (i - 0.5) / nCloud
		local jitter = (dir * (hash(i * 3.3) - 0.5) + right * (hash(i * 5.9) - 0.5)) * 5
		clumps[i] = {
			phi = phi,
			pos = ringAt(phi) + jitter + UP * (hash(i * 1.7) - 0.5) * 3,
			floor = Vector3.new(centre.X, centre.Y, centre.Z) + (dir * math.cos(phi) + right * math.sin(phi)) * (Q_RING_R * (0.35 + 0.75 * hash(i * 8.1))) + jitter,
			size = 8 + 4 * hash(i * 2.9),
			tok = if field then Soft.Lobe(field, GUN, false, nil, CLOUD, math.ceil(i / 2)) else nil,
			flash = if field then Soft.Lobe(field, STORM, true) else nil,
			body = if field then nil else own(st, "Ball", GUN, Enum.Material.SmoothPlastic),
			rim = if field then nil else own(st, "Ball", STORM, Enum.Material.Neon),
			lastFx = -1,
		}
	end
	local sinkAt0, sinkAt1 = r0 - 0.04, r0 + 0.1
	local lastFlash, flashI = 0, 0
	addLayer(st, function(t)
		local cur = phiAt(t)
		local sink = smooth(window(t, sinkAt0, sinkAt1))
		if t - lastFlash > 0.09 then
			lastFlash = t
			flashI = 1 + math.floor(hash(t * 3.7) * nCloud)
		end
		local shown = 0
		for i, c in clumps do
			if t < loop0 or cur < c.phi or sink >= 1 then
				parkPart(c.body)
				parkPart(c.rim)
				continue
			end
			local born = clamp01((cur - c.phi) / 0.5)
			local s = c.size * (0.4 + 0.6 * easeOut(born, 2))
			local pos = c.pos:Lerp(c.floor + UP * 0.5, sink) + UP * 0.6 * math.sin(t * 1.3 + i) * (1 - sink)
			local flat01 = sink
			local size = Vector3.new(s * (1 + 0.8 * flat01), s * (0.62 - 0.5 * flat01), s * (1 + 0.8 * flat01))
			if c.tok then
				-- a Ball part drew at its smallest axis: the lobe radius is half of it
				local r = 0.5 * math.min(size.X, size.Y)
				Soft.Place(c.tok, pos, r, 1 - (0.12 + 0.88 * flat01))
				if i == flashI and sink < 0.5 then
					Soft.Place(c.flash, pos + UP * size.Y * 0.22 * (1 - flat01), r * 0.8, 0.82 * (1 - flat01))
				end
			end
			if c.body then
				c.body.Size = size
				c.body.CFrame = CFrame.new(pos)
				c.body.Color = GUN:Lerp(STORM_DEEP, flat01)
				c.body.Transparency = 0.12 + 0.88 * flat01
			end
			if c.rim then
				local flash = if i == flashI and sink < 0.5 then 1 else 0
				c.rim.Size = size * Vector3.new(0.86, 0.7, 0.86)
				c.rim.CFrame = CFrame.new(pos + UP * size.Y * 0.22 * (1 - flat01))
				c.rim.Transparency = 1 - (0.22 + 0.6 * flash) * (1 - flat01)
			end
			shown += 1
			if not reduced and t - c.lastFx > 1.2 and i % 3 == 0 and sink < 0.5 then
				c.lastFx = t
				cloudFx(st, pos, c.size * 2.4, 1.6)
			end
		end
		stamp(st, "cloudRing", (shown / nCloud) * Q_RING_H * (1 - sink))
		return t < st.tailUntil
	end)

	-- 3. The lit floor of the inverted world (return 1): the whole D-XL footprint becomes a glowing storm-blue plane
	-- (Neon, saturated storm blue, flaring at the trunk) with white-gold crackle veins, from the inversion to the decay,
	-- so no lime floor shows inside the field. Exactly the footprint (law 10).
	local sheetFloor = own(st, "Cylinder", STORM, Enum.Material.Neon)
	local veins = {}
	local inverted = false
	local FLOOR_BLUE = STORM_DEEP:Lerp(STORM, 0.78)
	addLayer(st, function(t)
		local on = smooth(window(t, r0 - 0.15, r0 + 0.05))
		local gone = window(t, T4 + 1.2, st.tailUntil - 0.2)
		if sheetFloor then
			if on <= 0.001 or gone >= 1 then
				parkPart(sheetFloor)
			else
				local r = fieldR * (0.55 + 0.45 * on)
				sheetFloor.Size = Vector3.new(0.12, r * 2, r * 2)
				sheetFloor.CFrame = CFrame.new(centre + UP * 0.07) * CFrame.Angles(0, 0, math.pi / 2)
				local flare = if t >= T4 then 1 - window(t, T4, T4 + 1.2) else 0
				sheetFloor.Color = FLOOR_BLUE:Lerp(STORM, flare)
				sheetFloor.Transparency = 1 - (0.85 + 0.1 * flare) * on * (1 - gone)
			end
		end
		if on > 0 and not inverted then
			inverted = true
			cue("StormInversion", st, centre)
			veins[1] = { h = floorWeb(st, centre, fieldR * 2, 0.4), color = GOLD, a = 0.7 }
			veins[2] = { h = floorWeb(st, centre, fieldR * 1.3, 2.1), color = CORE, a = 0.6 }
			if not reduced then
				veins[3] = { h = floorWeb(st, centre + right * fieldR * 0.25, fieldR * 1.1, 4.0), color = GOLD, a = 0.55 }
			end
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(centre + UP * 0.3), size = fieldR * 2, lifetime = 0.6, color = TINT_FLOOR })
		end
		for k, v in veins do
			if v.h then
				local flick = 0.75 + 0.25 * math.sin(t * 13 + k * 2)
				v.h:SetColor(v.color)
				v.h:SetTransparency(1 - v.a * flick * on * (1 - gone))
			end
		end
		stamp(st, "litFloor", on * fieldR * (1 - gone))
		return t < st.tailUntil
	end)

	-- 4. Phase 2: the upward forest. Waves on the three server pulses plus scattered strikes over the 2 s.
	-- Lead ruling 2 Dec 10:55: the strikes fill the whole D-XL field, its near left and right sides included, so the
	-- forest spans the frame width; only the view axis between the caster and the trunk is kept clear.
	-- Return 1 (lead, 2 Dec 11:35): every upward strike is a thick jagged column (white-hot Neon core ~1-1.9 across inside
	-- a gold Neon edge sleeve 2.5-4.8 across, one fork opening upward near the top), drawn from a pool of own bolts that
	-- later strikes reuse, so the crescendo with the trunk is the strongest frame. Strikes before the crescendo stand
	-- ~0.5 s; the crescendo stands 0.9 s with the trunk.
	local nBolt = if reduced then 24 else 50
	local nCrest = if reduced then 10 else 18 -- the crescendo spread over the field with the trunk (the held peak)
	local nWave1 = if reduced then 6 else 10 -- wave 1 leaps at the inversion itself (release)
	local nWaves = if reduced then 14 else 26 -- then waves 2 and 3 on the server pulses
	local POOL = if reduced then 14 else 26
	local BOLT_W, BOLT_GLOW = 2.4, 4.8
	st.ownCap = if reduced then 215 else 400 -- the Tier 5 forest: own parts for the pooled thick strikes
	local pool = {}
	local function takeBolt()
		for _, pb in pool do
			if not pb.busy then
				pb.busy = true
				return pb
			end
		end
		if #pool >= POOL then
			return nil
		end
		local pb = newBolt(st, 4, 1, 2)
		pb.busy = true
		table.insert(pool, pb)
		return pb
	end
	local function giveBolt(pb)
		pb:Hide()
		pb.busy = false
	end
	local bolts = {}
	local casterFloor = Vector3.new(casterStart.X, centre.Y, casterStart.Z)
	local function clearOfView(p)
		local d = flat(p - casterFloor)
		if d.Magnitude < 14 then
			return false
		end
		-- keep the line of sight from the caster to the trunk open (a 10-degree wedge short of the centre)
		local toC = flat(centre - casterFloor)
		local along = d:Dot(toC.Unit)
		return not (along > 0 and along < toC.Magnitude - 6 and d.Unit:Dot(toC.Unit) > math.cos(rad(10)))
	end
	local function fieldSpot(seed, rMin)
		for tries = 0, 8 do
			local a = hash(seed * 7.31 + tries * 1.3) * 2 * math.pi
			local r = (fieldR - 2) * math.sqrt(rMin + (1 - rMin) * hash(seed * 3.17 + tries * 2.9))
			local p = centre + (dir * math.cos(a) + right * math.sin(a)) * r
			if clearOfView(p) then
				return p
			end
		end
		return centre + right * (fieldR * 0.6)
	end
	for i = 1, nBolt do
		local at, foot, h, crest = nil, nil, 20 + 14 * hash(i * 6.6), false
		if i > nBolt - nCrest then
			local j = i - (nBolt - nCrest)
			-- evenly round the field, outer two thirds, so the crescendo spans the frame width
			local a = (j - 0.5) / nCrest * 2 * math.pi + (hash(i * 2.9) - 0.5) * 0.35
			local r = (fieldR - 2) * (0.38 + 0.62 * hash(i * 5.3))
			foot = centre + (dir * math.cos(a) + right * math.sin(a)) * r
			if not clearOfView(foot) then
				foot = fieldSpot(i * 1.7, 0.2)
			end
			at = T4 + hash(i * 1.7) * 0.06
			h = 26 + 14 * hash(i * 6.6)
			crest = true
		elseif i <= nWave1 then
			at = r0 -- wave 1 leaps with the inversion (Reduced burst)
		elseif i <= nWaves then
			at = pulses[if i % 2 == 0 then 2 else 3] + hash(i * 1.1) * 0.1
		else
			at = r0 + 0.15 + hash(i * 4.4) * 1.3
		end
		bolts[i] = { at = at, foot = foot or fieldSpot(i, 0), h = h, crest = crest, bricks = {} }
	end
	local light = castLight(st, STORM, 45)
	addLayer(st, function(t)
		local live = false
		local tallest = 0
		for i, b in bolts do
			if t < b.at then
				live = true
				continue
			end
			local fade = if b.crest then window(t, b.at + 0.9, b.at + 1.25) else window(t, b.at + 0.45, b.at + 0.75)
			if not b.fired then
				b.fired = true
				b.bolt = takeBolt()
				if not b.bolt then
					b.pair = boltPair(st) -- pool spent: the thin crossed fork stands in
					b.yaw = hash(i * 2.2) * math.pi
				end
				if not reduced or i % 2 == 0 then
					riseFx(st, b.foot, b.h * 1.5, 0.6)
				end
				local nBrick = if reduced then (if b.crest then 1 else 0) else (if b.crest then 3 else 2)
				for k = 1, nBrick do
					local brick = mesh(st, "BrickChunk", { material = Enum.Material.SmoothPlastic, color = BRICK, transparency = 0,
						size = Vector3.one * (2.2 + 1.6 * hash(i * 9.1 + k)), cframe = PARK })
					if brick then
						table.insert(b.bricks, { h = brick, v = Vector3.new((hash(i + k * 3.3) - 0.5) * 10, 26 + 14 * hash(i * 1.9 + k), (hash(i * 2.7 + k) - 0.5) * 10),
							spin = hash(i + k) * 8 })
					end
				end
				if i == 1 or i == nWave1 + 1 or i == nWave1 + 2 then
					cue("UpStrikeWave", st, b.foot)
				end
			end
			local h = b.h * easeOut(window(t, b.at, b.at + 0.06), 2) * (1 - 0.25 * fade)
			if b.bolt then
				local top = b.foot + UP * math.max(h, 0.5)
				b.bolt:Pose(b.foot + UP * 0.1, top, { t = t + i * 0.017, alpha = 1 - fade, width = if b.crest then BOLT_W * 1.2 else BOLT_W, glow = if b.crest then BOLT_GLOW * 1.2 else BOLT_GLOW, glowAlpha = 0.42,
					amp = 2.8, forkAt = 0.62, forkLen = 0.32, spread = 30, hold = 0.06 })
				tallest = math.max(tallest, h * (1 - fade))
				if fade >= 1 then
					giveBolt(b.bolt)
					b.bolt = nil
				else
					live = true
				end
			elseif b.pair then
				posePair(b.pair, b.foot, h, b.yaw + math.floor(t / 0.05) * 1.1, 0.02 + 0.98 * fade, true)
				tallest = math.max(tallest, h * (1 - fade))
				if fade >= 1 then
					freePair(st, b.pair)
					b.pair = nil
				else
					live = true
				end
			end
			-- lifted bricks: ballistic from the foot (gravity 40), freed when they fall back
			for k = #b.bricks, 1, -1 do
				local br = b.bricks[k]
				local dt = t - b.at
				local p = b.foot + Vector3.new(br.v.X * dt, br.v.Y * dt - 20 * dt * dt + 0.8, br.v.Z * dt)
				if dt > 1.9 or (dt > 0.3 and p.Y < centre.Y + 0.5) then
					free(st, br.h)
					table.remove(b.bricks, k)
				else
					br.h:PivotTo(CFrame.new(p) * CFrame.Angles(dt * br.spin, dt * br.spin * 0.7, 0))
					live = true
				end
			end
		end
		stamp(st, "upBolts", tallest)
		local pulse = 0
		for _, p in pulses do
			pulse = math.max(pulse, 1 - window(t, p, p + 0.35))
		end
		moveLight(light, centre + UP * 16, (if t >= c0 and t < T4 + 0.9 then 1 + 1.5 * pulse else 0))
		return live or t < T4
	end)

	-- 5. Phase 3: the trunk bolt 12 across from the centre to the ray; the ray rights itself in the flash.
	local trunk = newBolt(st, if reduced then 6 else 8, if reduced then 1 else 2, if reduced then 2 else 3)
	local trunkHaze = hazeSlab(st, STORM_DEEP)
	local flashed = false
	addLayer(st, function(t)
		if t < T4 - 0.05 then
			trunk:Hide()
			parkPart(trunkHaze)
			return true
		end
		local grow = easeOut(window(t, T4 - 0.05, T4 + 0.06), 2)
		local fade = window(t, T4 + 0.8, T4 + 1.3) -- held with the crescendo (return 1)
		local vis = 1 - fade
		local tip = rayFrame(t).Position
		local foot = centre + UP * 0.2
		trunk:Pose(foot, tip, { t = t, alpha = vis, width = Q_TRUNK * 0.4, glow = Q_TRUNK, glowAlpha = 0.65, amp = 2.4, grow = grow,
			forkAt = 0.45, forkLen = 0.3, spread = 34, hold = 0.06 })
		poseHaze(trunkHaze, foot, tip, Q_TRUNK * 2.2, 0.35 + 0.65 * fade, 7) -- dark storm-blue haze behind: the third value
		stamp(st, "trunk", (tip.Y - centre.Y) * grow * vis)
		if t >= T4 and not flashed then
			flashed = true
			cue("StormInversionSting", st, centre)
			burst(st, "Impact", "ImpactFlash", { at = cameraFacing(centre + UP * 12), size = 30, lifetime = 0.25, color = TINT })
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(centre + UP * 0.3), size = 34, lifetime = 0.6, color = TINT_FLOOR })
			riseFx(st, centre, 64, 0.7)
			for _, hgt in { 10, 24, 38 } do
				forkFx(st, centre + UP * hgt, 30, 0.5)
			end
			if not reduced then
				burst(st, "Impact", "DustSkirt", { at = CFrame.new(centre + UP * 0.5), size = 34, lifetime = 0.8, color = TINT_FLOOR })
			end
			addLayer(st, darkRing(st, centre, 3, 12, t, t + 0.7))
		end
		if fade >= 1 then
			trunk:Hide()
			parkPart(trunkHaze)
			return false
		end
		return true
	end)
end

-- ── Idle body trails (Tier 5): static crackle off the fin tips of every Stormray between casts ─────────────────
local idleNext = setmetatable({}, { __mode = "k" })
local function stepIdle(now, busy)
	local folder = Workspace:FindFirstChild("EchowingCompanions")
	local camera = Workspace.CurrentCamera
	if not folder or not camera or not Flip or not (Species and Species.StaticTrail) then
		return
	end
	if player and player:GetAttribute("ReducedEffects") == true then
		return
	end
	for _, model in folder:GetChildren() do
		if not model:IsA("Model") or model:GetAttribute("SpeciesId") ~= KIT_ID or busy[model] then
			continue
		end
		if (idleNext[model] or 0) > now then
			continue
		end
		idleNext[model] = now + 0.34
		local pp = model.PrimaryPart
		if not pp or (pp.Position - camera.CFrame.Position).Magnitude > 90 then
			continue
		end
		local ctx = { castId = "L01#idle#" .. tostring(model:GetAttribute("OwnerUserId")), quality = "Full" }
		for _, name in { "CastOriginL", "CastOriginR" } do
			local a = findAttachment(model, name)
			if a then
				sburst(ctx, "StaticTrail", { at = cameraFacing(a.WorldPosition), size = 4, lifetime = 0.5, brightness = 0.8 })
				stats.idleTrails += 1
			end
		end
	end
end

-- ── Event handling ───────────────────────────────────────────────────────────────────────────────
local recent = {}
L01.Recent = recent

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
			warn("[L01] " .. tostring(err))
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
		onVerb(payload)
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
		if st.perform and (st.kind == "pet" or st.performOwnerPet) then
			local model = (st.kind == "pet" and st.model) or companionModel(st.userId)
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
		L01.Stats.poseMicros += us
		L01.Stats.poseFrames += 1
		L01.Stats.poseMaxMicros = math.max(L01.Stats.poseMaxMicros, us)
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
		if st.soft and Soft then
			local okSoft, errSoft = pcall(Soft.Flush, st.soft, st.t)
			if not okSoft then
				noteError(errSoft)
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
	if not L01.frozen then
		local ok, err = pcall(stepSky)
		if not ok then
			noteError(err)
		end
		ok, err = pcall(stepNodes, now)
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
function L01.Start()
	if started then
		return
	end
	started = true
	L01.connections = {}
	RunService:BindToRenderStep("L01SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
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
		if not remote or L01.stopped then
			return
		end
		L01.connections[#L01.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
			local ok, err = pcall(onEvent, kind, payload)
			if not ok then
				stats.errors += 1
				stats.lastError = tostring(err)
			end
		end)
	end)
	-- Warm the sheets this kit plays (sheets requested while the switch is off are warmed when it turns on, v236).
	if Flip and Flip.Preload then
		local list = { { "Energy", "SparkShower" }, { "Impact", "ImpactFlash" }, { "Impact", "SpeedCone" },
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

function L01.Debug()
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
	return { stats = stats, pose = L01.Stats, live = live, sky = stormSky ~= nil, nodes = stats.nodes,
		species = Species ~= nil, speciesEffects = Species and (function()
			local out = {}
			for k in Species do
				table.insert(out, k)
			end
			return out
		end)() or nil }
end

-- Studio capture helper: wait for the next L01 cast of `slot` (optionally `kind` "avatar"/"pet"), then freeze the
-- Cast Director clock (which also holds these layers) at st[field] + offset. Returns the cast's clocks.
function L01.WaitFreeze(slot, field, offset, kind, timeout)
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
		L01.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

function L01.FreezeAt(castId, field, offset)
	local st = casts[castId]
	if not IS_STUDIO or not st then
		return { error = "no cast" }
	end
	if Director and Director.Thaw then
		Director.Thaw()
	end
	L01.frozen = false
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	local deadline = os.clock() + 10
	while clockOf(castId) < target and os.clock() < deadline do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		L01.frozen = true
	end
	return { castId = castId, frozenAt = clockOf(castId) - st.windupAt }
end

function L01.Thaw()
	L01.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy (bindings, listeners, live casts, the storm sky, trail nodes) and require a fresh clone.
function L01.Stop()
	L01.stopped = true
	RunService:UnbindFromRenderStep("L01SpeciesLayers")
	for _, c in L01.connections or {} do
		c:Disconnect()
	end
	for _, st in casts do
		finishState(st)
	end
	if stormSky then
		endSky(stormSky)
	end
	for key in nodes do
		removeNode(key)
	end
end

function L01.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	L01.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("L01StudioBridge")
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

function L01.LayerLog(castId)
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
function L01.Probe(effect, at, size)
	if not IS_STUDIO or not Flip then
		return nil
	end
	local ok, h = pcall(Flip.Burst, LIB, effect or "ForkBolt", { at = CFrame.new(at or Vector3.new(10, 10, 340)), size = size or 40, castId = "l01probe",
		quality = "Full", speciesId = KIT_ID, color = TINT, loopFor = 3 })
	return { ok = ok, handle = ok and h ~= nil, err = (not ok) and tostring(h) or nil, budget = Flip.Budget and Flip.Budget("l01probe") }
end

-- Studio bench: re-pose cost of n L01 atlas bodies with a full cast pose (the re-pose is per L01 body only).
function L01.Bench(n, frames)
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
			rootRot(motion, -10, 0, -70, 1)
			flap(motion, f * 0.27, 26, 1)
			pose(motion, "tail", rot(-70, 30, 0), 1)
			pose(motion, "head", rot(-14, 0, 0), 1)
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

L01.Moves = Moves

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("L01StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "L01StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = L01[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

L01.Start()

return L01
