--!nonstrict
-- L15 Sunstreak species layers for the pet ability overhaul (Phase 4 batch 5, claude-ability-l15-1203).
--
-- Kit: Shared.Pets.AbilityKits.L15 (roster-1 "L15 Sunstreak": light-ribbon acrobat, caracal, Tier 2, Rapid). This module
-- draws what is specific to the species on top of the Cast Director's shared spectacle stack: ribbons of light. The
-- ribbon primitive is a chain of non-camera-facing Beams (a hot pink or saffron body, a white-hot core edge and a maroon
-- haze behind), posed every frame along a curve. M1 whips ribbon blades and an upright loop; E corkscrews a double helix
-- down the lane and ties it into a bow; F lights a stair of treads to 25 studs and bursts a star of ribbon arcs on the
-- landing; R lays a lane ribbon and runs a whip crest along it at each switch; Q draws a rollercoaster circuit 45+ high
-- over a maroon-brown field, runs it as a streak and pulls it tight into a net that slices down. The Ribbons hook (server
-- op "ribbon") lays ribbons that stay 5 s and cut as they fade: drawn here as a module-level layer on the server clock
-- from the op's CastPulse beats ("ribbon", "ribbonCut"); the owner's double speed on them (player attribute RibbonRun)
-- draws a saffron streak at the avatar's feet. Niagara layers play through AbilityFlipbookPlayer (shared Energy/Impact
-- bakes plus the species bakes in Shared.Vfx.L15SunstreakNiagara, registered as AbilityLibrary.Sunstreak).
-- The avatar's body belongs to the universal cast clip (AvatarCastAnimator); L15 draws only hand-side ribbon there.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "L15" (and CastPulse beats whose kitId is "L15"). It listens to
-- EchowingNet.CastFX itself; the Cast Director loads it from controllers/AbilitySpecies. Plumbing from the L08 template
-- (batch 4, S50 lineage) with S30's probe-plan law 11 (G16); beams are faded by hand through warningOpacity.
--
-- Clocks: every cast layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at, tailUntil) on
-- CastDirector.Clock(castId), so hit-stop pauses these layers with the rest of the cast; casts end on the cast clock.
-- The laid ribbons and the speed streak run on the server clock (they outlive their casts).
-- Ownership in motion: blades, loops and the E helix's source follow the caster's hand / CastOrigin every frame; the
-- released helix, treads, star, lane ribbon, circuit and net stay at their server positions.
--
-- Performance: keyed by anatomical channel through CHANNEL (channel -> atlas group), so a rebuilt rig is a map edit.
-- Studio entry: L15.Debug(), L15.WaitFreeze(...), L15.FreezeAt(...), L15.Thaw(), L15.LayerLog(), L15.Bench(n, frames),
-- L15.Stats (poseMicros / poseFrames / poseMaxMicros), L15.Laid() (live laid ribbons).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local L15 = {}

local KIT_ID = "L15"
local LIB = "Sunstreak" -- species Niagara library (L15SunstreakNiagara, registered at module start)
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
local Orb = optional(controllers, "AbilitySoftOrb") -- soft-hero retrofit G08: the Q head is an orb
local Flip = optional(controllers, "AbilityFlipbookPlayer")
local Ground = optional(controllers, "GroundReaction")
local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local Vfx = SharedFolder:FindFirstChild("Vfx")
local Species = nil -- the species bakes (L15SunstreakNiagara), registered as AbilityLibrary.Sunstreak
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("L15SunstreakNiagara")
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
local CORE = Color3.fromRGB(255, 246, 228) -- kit core: white-gold flame core
local FLAME = Color3.fromRGB(100, 12, 52) -- kit saturated: flame orange
local ASH = Color3.fromRGB(86, 24, 44) -- kit dark: charcoal ash (alpha haze); not near-black
local GOLD = Color3.fromRGB(255, 172, 28) -- kit complement: phoenix gold
local SCARLET = Color3.fromRGB(226, 34, 30) -- Q identity hue: flame scarlet feathers
local EMBER = Color3.fromRGB(255, 150, 60) -- ember glow (ash piles, the ember egg)
local ASH_LIGHT = Color3.fromRGB(112, 100, 96) -- ash pile grey
local BURN_DARK = Color3.fromRGB(96, 38, 26) -- Rework r1: scorch and burn lines on the floor (ember dark, never a bright disc)
local TINT = { emissive = FLAME, core = CORE, dark = ASH }
local TINT_GOLD = { emissive = GOLD, core = CORE, dark = ASH }
local TINT_SCARLET = { emissive = SCARLET, core = CORE, dark = ASH }
-- Studio phase (gate g1): floor rings in palette darks (no bright floor discs): a dim ember emissive, no white core.
local TINT_FLOOR = { emissive = Color3.fromRGB(120, 26, 62), core = Color3.fromRGB(98, 40, 52), dark = ASH }
local SPECIES_EFFECTS = { "RibbonSpark", "SunFlare", "TasselGust", "CircuitStreak", "NetSlice" } -- L15 Niagara systems (take t01)

local casts = {} -- castId -> state
local stats = { accepted = 0, ignored = 0, frames = 0, errors = 0, lastError = nil, meshDenied = 0, ownDenied = 0, recent = {},
	law11Faded = 0, rebirths = 0 }
L15.Stats = { poseMicros = 0, poseFrames = 0, poseMaxMicros = 0 }
local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end
local started = false
-- ── Audio envelope hooks (no sounds yet; L15/deliver/audio-cues.md lists the cues) ──────────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function L15.SetAudioHook(fn)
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

-- A species bake from the species library (L15SunstreakNiagara). No shared stand-in: a layer without its sheet is left out.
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
		beamHolder.Name = "L15BeamAnchors"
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
	fxFolder = Workspace:FindFirstChild("L15Fx")
	if not fxFolder then
		fxFolder = Instance.new("Folder")
		fxFolder.Name = "L15Fx"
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
	p:SetAttribute("L15Shape", shape)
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
	local list = ownFree[p:GetAttribute("L15Shape") or "Block"]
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
	-- batch 5 law 11 template fix (L14, 2 Dec 18:50): test against the live warning floor when it is higher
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

-- ── Cast performance: the AtlasPetRig caracal (recipe lynx) ─────────────────────────────────────────────────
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
L15.CHANNEL = CHANNEL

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


-- Channel map for the caracal (AtlasPetRig recipe lynx; the ear tassels ride EarL/EarR). The keep part's table is the
-- template's junglefowl map; a rebuilt rig only edits this table.
CHANNEL = table.freeze({
	spine = "Body", head = "Head", jaw = "FaceJaw", tail = "Tail", earL = "EarL", earR = "EarR",
	foreL = "ForeL", foreR = "ForeR", hindL = "HindL", hindR = "HindR",
	emitter = "Emitter", emitterL = "EmitterL", emitterR = "EmitterR",
})
L15.CHANNEL = CHANNEL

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

-- Ears with their tassels: both ears turn by pitch (negative lays them back) and spread by yaw (out to the sides).
local function ears(motion, pitch, yaw, w)
	pose(motion, "earL", rot(pitch, yaw, 0), w)
	pose(motion, "earR", rot(pitch, -yaw, 0), w)
end

-- A gallop cycle at `hz`: fore and hind pairs swing in opposition, `amp` degrees.
local function gallop(motion, t, hz, amp, w)
	if w <= 0.001 then
		return
	end
	local s = math.sin(t * hz * 2 * math.pi)
	local c = math.sin(t * hz * 2 * math.pi + 0.6)
	pose(motion, "foreL", rot(amp * s, 0, 0), w)
	pose(motion, "foreR", rot(amp * c, 0, 0), w)
	pose(motion, "hindL", rot(-amp * s, 0, 0), w)
	pose(motion, "hindR", rot(-amp * c, 0, 0), w)
	pose(motion, "spine", rot(4 * s, 0, 0), w)
end

-- Reach: both forelegs open forward-outward (`yaw`) and lift (`raise`), w = 0..1 (the pounce and the drawing paws; the
-- template's Bench calls it as spread).
local function spread(motion, yaw, raise, w)
	pose(motion, "foreR", rot(raise, -yaw, 0), w)
	pose(motion, "foreL", rot(raise, yaw, 0), w)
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
	if st.orbs and Orb then
		pcall(Orb.End, st.orbs)
		st.orbs = nil
	end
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
local recent = {} -- castId -> finished state, kept 8 s for late pulses (onEvent)

-- Hero colours. The kit palette roles (TINT in the keep part) carry the Director's floor-safe deep pink; the Neon
-- ribbons use the bright hot pink and saffron (lead look: two warm ribbon colours, thick ribbons with lit edges).
local PINK = Color3.fromRGB(255, 46, 150)
local SAFFRON = Color3.fromRGB(255, 172, 28)
local WHITE = Color3.fromRGB(255, 246, 228)
local MAROON = Color3.fromRGB(86, 24, 44)
local MAROON_FLOOR = Color3.fromRGB(98, 40, 52) -- floor art: palette darks, never a bright disc
local T_PINK = { emissive = PINK, core = WHITE, dark = MAROON }
local T_SAFF = { emissive = SAFFRON, core = WHITE, dark = MAROON }
local T_FLOOR = { emissive = Color3.fromRGB(120, 26, 62), core = Color3.fromRGB(98, 40, 52), dark = MAROON }

-- The Ribbons hook as published at acceptance (abilityKit.hook.ribbon from the server op), or nil.
local function ribbonOf(st)
	local hook = st.kit and st.kit.hook
	local r = type(hook) == "table" and hook.ribbon or nil
	return if type(r) == "table" then r else nil
end

local function flare(st, pos, size, life, tint)
	return sburst(st, "SunFlare", { at = cameraFacing(pos), size = size, lifetime = life or 0.6, color = tint or T_SAFF })
end

local function sparks(st, pos, size, life, tint)
	return sburst(st, "RibbonSpark", { at = cameraFacing(pos), size = size, lifetime = life or 0.5, color = tint or T_PINK })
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

-- ── The ribbon primitive ─────────────────────────────────────────────────────────────────────────
-- A ribbon is `n` cubic spans of non-camera-facing Beams between n + 1 attachments: a body beam (the hue), a narrow
-- white-hot core (the lit edge: the brightest 5%) and a wider maroon haze behind (alpha blended, law 5). Each frame the
-- caller passes the n + 1 points; tangents come from the neighbours, the width direction faces the camera with an
-- optional twist. Attachment frame: X = tangent (the cubic's control points run along it), Y = the width direction.
-- BEAM_WIDTH_AXIS: Roblox lays a FaceCamera = false beam's width along the attachments' Y axis (assumed; if the ribbons
-- show edge-on in Play, set it to "Z").
local BEAM_WIDTH_AXIS = "Y"

local function newBeam(color, width, emission, z)
	local b = Instance.new("Beam")
	b.FaceCamera = false
	b.Segments = 12
	b.Width0, b.Width1 = width, width
	b.Color = ColorSequence.new(color)
	-- Studio r02: LightEmission 0.85 added the hue to the bright floor and read pastel; the body is now alpha blended
	-- at full saturation (emission 0.15) and only the white core adds light.
	b.LightEmission = emission
	b.LightInfluence = 0
	b.Brightness = if emission >= 1 then 2.4 else 1.15
	b.ZOffset = z
	b.Transparency = NumberSequence.new(1)
	return b
end

-- opts: width, hue (Color3, or a function(i) -> Color3 per span), core (bool or function(i)), haze (bool or function(i)),
-- holder (attachment factory: function(pos) -> Attachment), list (table the beams are recorded in for destruction).
local function newRibbonWith(n, opts, makeAttachment, list)
	local rb = { n = n, att = {}, spans = {}, width = opts.width or 2.4, alpha = {}, base = {} }
	for i = 0, n do
		rb.att[i] = makeAttachment(Vector3.zero)
	end
	local folder = getFolder()
	for i = 1, n do
		local hue = if type(opts.hue) == "function" then opts.hue(i) else (opts.hue or PINK)
		local span = { hue = hue }
		span.body = newBeam(hue, rb.width, 0.15, 0)
		local wantCore = if type(opts.core) == "function" then opts.core(i) else opts.core ~= false
		local wantHaze = if type(opts.haze) == "function" then opts.haze(i) else opts.haze == true
		if wantCore then
			span.core = newBeam(WHITE, rb.width * 0.3, 1, 0.15)
		end
		if wantHaze then
			span.haze = newBeam(MAROON, rb.width * 1.55, 0, -0.15)
		end
		for _, b in { span.body, span.core, span.haze } do
			b.Attachment0, b.Attachment1 = rb.att[i - 1], rb.att[i]
			b.Parent = folder
			table.insert(list, b)
		end
		rb.spans[i] = span
	end
	return rb
end

local function newRibbon(st, n, opts)
	st.extra = st.extra or {}
	st.beams = (st.beams or 0) + n
	return newRibbonWith(n, opts, function(pos)
		return attachment(st, pos)
	end, st.extra)
end

local function setTr(beam, cache, key, tr)
	tr = math.clamp(tr, 0, 1)
	if cache[key] ~= tr then
		cache[key] = tr
		beam.Transparency = NumberSequence.new(tr)
	end
end

-- Poses the ribbon through points P[0..n]. opts: alpha (0-1 or function(i) per span), twist (function(i) -> radians
-- about the tangent, or a number), normal (function(i, P, T) -> width direction; default: facing the camera), width
-- (studs, optional per-frame override), floorY (law 11 floor), color (function(i) -> Color3 per span, optional), hot
-- (function(i) -> 0-1 white-hot flare per span, optional), curve (0-1 multiplier on the cubic handles, default 1).
local function setRibbon(rb, P, opts)
	opts = opts or {}
	local n = rb.n
	local camera = Workspace.CurrentCamera
	local camPos = if camera then camera.CFrame.Position else P[0] + Vector3.new(0, 10, 30)
	local T = {}
	for i = 0, n do
		local a = P[math.max(0, i - 1)]
		local b = P[math.min(n, i + 1)]
		local d = b - a
		T[i] = if d.Magnitude > 1e-4 then d.Unit else (rb.lastT and rb.lastT[i]) or Vector3.xAxis
	end
	rb.lastT = T
	for i = 0, n do
		local t = T[i]
		local nrm
		if opts.normal then
			nrm = opts.normal(i, P[i], t)
		else
			local toCam = camPos - P[i]
			nrm = t:Cross(if toCam.Magnitude > 1e-3 then toCam.Unit else UP)
		end
		nrm = nrm - t * nrm:Dot(t)
		if nrm.Magnitude < 1e-3 then
			nrm = t:Cross(UP)
			if nrm.Magnitude < 1e-3 then
				nrm = t:Cross(Vector3.xAxis)
			end
		end
		nrm = nrm.Unit
		local tw = opts.twist
		local ang = if type(tw) == "function" then tw(i) elseif type(tw) == "number" then tw else 0
		if ang ~= 0 then
			nrm = nrm * math.cos(ang) + t:Cross(nrm) * math.sin(ang)
		end
		local y = if BEAM_WIDTH_AXIS == "Y" then nrm else nrm:Cross(t)
		rb.att[i].WorldCFrame = CFrame.fromMatrix(P[i], t, y)
	end
	local curve = opts.curve or 1
	local floorY = opts.floorY
	for i = 1, n do
		local span = rb.spans[i]
		local len = (P[i] - P[i - 1]).Magnitude
		local handle = len / 3 * curve
		local a = if type(opts.alpha) == "function" then opts.alpha(i) else (opts.alpha or 1)
		if floorY and a > 0 then
			-- Law 11 by hand (beams are not parts): a span reaching below floor + 4 keeps the warning opacity.
			local low = math.min(P[i].Y, P[i - 1].Y) - rb.width * 0.5
			if low < floorY + 4 then
				local mid = (P[i] + P[i - 1]) * 0.5
				local f = math.min(warningOpacity(Vector3.new(mid.X, floorY + 0.5, mid.Z), true),
					warningOpacity(Vector3.new(mid.X, floorY + 3, mid.Z), true))
				a *= f
			end
		end
		local w = opts.width or rb.width
		local m0, m1 = 1, 1
		if opts.taper then
			m0, m1 = opts.taper(i)
		end
		local hot = if opts.hot then opts.hot(i) else 0
		local color = if opts.color then opts.color(i) else span.hue
		if hot > 0 then
			color = color:Lerp(WHITE, math.clamp(hot, 0, 1))
		end
		if span.lastColor ~= color then
			span.lastColor = color
			span.body.Color = ColorSequence.new(color)
		end
		for _, b in { span.body, span.core, span.haze } do
			if b then
				b.CurveSize0, b.CurveSize1 = handle, handle
			end
		end
		span.body.Width0, span.body.Width1 = w * m0, w * m1
		setTr(span.body, span, "b", 1 - a)
		if span.core then
			local cw = w * (0.3 + 0.25 * hot)
			span.core.Width0, span.core.Width1 = cw * m0, cw * m1
			setTr(span.core, span, "c", 1 - a)
		end
		if span.haze then
			span.haze.Width0, span.haze.Width1 = w * 1.55 * m0, w * 1.55 * m1
			setTr(span.haze, span, "h", 1 - a * 0.62)
		end
	end
end

local function hideRibbon(rb)
	if not rb then
		return
	end
	for _, span in rb.spans do
		setTr(span.body, span, "b", 1)
		if span.core then
			setTr(span.core, span, "c", 1)
		end
		if span.haze then
			setTr(span.haze, span, "h", 1)
		end
	end
end

-- Samples a curve f(u) over [u0, u1] into the ribbon's n + 1 points.
local function along(rb, f, u0, u1)
	local P = {}
	for i = 0, rb.n do
		P[i] = f(u0 + (u1 - u0) * i / rb.n)
	end
	return P
end

-- ── Laid ribbons (the hook): module-level, on the server clock ──────────────────────────────────────────────────
-- Each CastPulse beat "ribbon" lays ribbons from the op (a, b floor points, height, width, plantedAt, expiresAt).
-- A laid ribbon hangs `height` over the floor with a slow half twist so its face reads from the follow camera, shimmers,
-- fades over its last 0.6 s and cuts at expiresAt (or the op's "ribbonCut" pulse): the core flares, a SunFlare at its
-- middle, then it is gone. They outlive their casts, so they are not cast state.
local laid = {} -- id -> entry
local laidHolder = nil
local laidStats = { laid = 0, cut = 0, live = 0, maxLive = 0 }

local function laidAttachment(pos)
	if not laidHolder or not laidHolder.Parent then
		laidHolder = Instance.new("Part")
		laidHolder.Name = "L15LaidAnchors"
		laidHolder.Anchored, laidHolder.CanCollide, laidHolder.CanQuery, laidHolder.CanTouch = true, false, false, false
		laidHolder.Transparency, laidHolder.CastShadow = 1, false
		laidHolder.Size = Vector3.one * 0.2
		laidHolder.CFrame = CFrame.identity
		laidHolder.Parent = Workspace
	end
	local a = Instance.new("Attachment")
	a.WorldPosition = pos
	a.Parent = laidHolder
	return a
end

local function dropLaid(id)
	local e = laid[id]
	if not e then
		return
	end
	laid[id] = nil
	for _, b in e.list do
		b:Destroy()
	end
	for _, a in e.rb.att do
		a:Destroy()
	end
	laidStats.live -= 1
end

local function clearLaid()
	for id in laid do
		dropLaid(id)
	end
end

local function cutLaid(e, now)
	if e.cutAt then
		return
	end
	e.cutAt = now
	laidStats.cut += 1
	local mid = (e.a + e.b) * 0.5 + UP * e.height
	local key = "l15laid" .. tostring(e.id)
	local fake = { castId = key, quality = e.quality, flips = {} }
	sburst(fake, "SunFlare", { at = cameraFacing(mid), size = math.clamp((e.b - e.a).Magnitude * 0.3, 8, 16), lifetime = 0.6, -- w14: at 40 a lane cut's flare filled the R frame
		color = if e.hue == SAFFRON then T_SAFF else T_PINK })
	if e.quality == "Full" then
		sburst(fake, "RibbonSpark", { at = cameraFacing(mid), size = 10, lifetime = 0.5, color = T_PINK })
	end
end

local function onRibbonPulse(payload)
	if payload.beat == "ribbon" and type(payload.ribbons) == "table" then
		local camera = Workspace.CurrentCamera
		for _, r in payload.ribbons do
			if laid[r.id] or typeof(r.a) ~= "Vector3" or typeof(r.b) ~= "Vector3" then
				continue
			end
			local near = camera and (camera.CFrame.Position - r.a).Magnitude < 90
			local quality = if near and payload.ownerId == (player and player.UserId) then "Full" else "Reduced"
			local hue = if (r.key or 1) % 2 == 0 then SAFFRON else PINK
			local list = {}
			local rb = newRibbonWith(2, { width = math.clamp((r.width or 6) * 0.34, 1.8, 3.2), hue = hue,
				core = true, haze = quality == "Full" }, laidAttachment, list)
			laid[r.id] = { id = r.id, a = r.a, b = r.b, height = r.height or 8, plantedAt = r.plantedAt or payload.impactAt,
				expiresAt = r.expiresAt or ((payload.impactAt or serverNow()) + 5), rb = rb, list = list, hue = hue,
				quality = quality, seed = hash(#r.id + (r.key or 1)) }
			laidStats.laid += 1
			laidStats.live += 1
			laidStats.maxLive = math.max(laidStats.maxLive, laidStats.live)
		end
	elseif payload.beat == "ribbonCut" and payload.ribbonId then
		local e = laid[payload.ribbonId]
		if e then
			cutLaid(e, serverNow())
		end
	end
end

local function stepLaid(now)
	for id, e in laid do
		if e.cutAt and now > e.cutAt + 0.22 then
			dropLaid(id)
			continue
		end
		if now >= e.expiresAt and not e.cutAt then
			cutLaid(e, now)
		end
		if now > e.expiresAt + 1 then
			dropLaid(id)
			continue
		end
		local grow = window(now, e.plantedAt, e.plantedAt + 0.12)
		local fade = window(now, e.expiresAt - 0.6, e.expiresAt)
		local snap = if e.cutAt then window(now, e.cutAt, e.cutAt + 0.22) else 0
		local a, b, h = e.a, e.b, e.height
		local span = b - a
		local P = {
			[0] = a + UP * h,
			[1] = a + span * 0.5 + UP * (h + 0.8 * math.sin(now * 3 + e.seed * 6)),
			[2] = a + span * grow + UP * h,
		}
		if grow < 1 then
			P[1] = a + span * (0.5 * grow) + UP * h
		end
		local alpha = (1 - fade * 0.55) * (1 - snap)
		setRibbon(e.rb, P, {
			alpha = alpha,
			twist = function(i)
				return (i - 1) * 0.6 + 0.25 * math.sin(now * 2 + e.seed * 9)
			end,
			hot = function()
				return if e.cutAt then 1 else 0.25 * fade
			end,
			width = e.rb.width * (1 + 0.8 * snap),
		})
	end
end

-- ── The double-speed streak (player attribute RibbonRun from the op) ──────────────────────────────────────────
local runners = {} -- userId -> { trail = { {t, pos} }, beam, a0, a1, loop }
local function stepRunners(now)
	for _, p in Players:GetPlayers() do
		local on = p:GetAttribute("RibbonRun") == true
		local r = runners[p.UserId]
		local character = p.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if on and root then
			if not r then
				r = { trail = {} }
				r.a0 = laidAttachment(root.Position)
				r.a1 = laidAttachment(root.Position)
				r.beam = Instance.new("Beam")
				r.beam.FaceCamera = true
				r.beam.Segments = 6
				r.beam.Width0, r.beam.Width1 = 0.4, 1.6
				r.beam.Color = ColorSequence.new(PINK, SAFFRON)
				r.beam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.1) })
				r.beam.LightEmission, r.beam.LightInfluence, r.beam.Brightness = 1, 0, 2
				r.beam.Attachment0, r.beam.Attachment1 = r.a0, r.a1
				r.beam.Parent = getFolder()
				local fake = { castId = "l15run" .. p.UserId, quality = if p == player then "Full" else "Reduced", flips = {} }
				r.loop = sburst(fake, "RibbonSpark", { at = function()
					local rr = character:FindFirstChild("HumanoidRootPart")
					return cameraFacing((rr and rr.Position or root.Position) - UP * 2.4)
				end, size = 8, loopFor = 30, color = T_SAFF })
				runners[p.UserId] = r
			end
			local feet = root.Position - UP * 2.6
			table.insert(r.trail, { now, feet })
			while #r.trail > 2 and now - r.trail[1][1] > 0.35 do
				table.remove(r.trail, 1)
			end
			r.a0.WorldPosition = r.trail[1][2]
			r.a1.WorldPosition = feet
		elseif r then
			r.beam:Destroy()
			r.a0:Destroy()
			r.a1:Destroy()
			stopFlip(r.loop)
			runners[p.UserId] = nil
		end
	end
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

-- ── Skinned plan rig (rebuilt L15: Bones on one MeshPart, no Articulation) ─────────────────────────
-- Same path as AbilitySpecies/L07 (S13 / L06 bone path): the motion table the performances write (keyed by CHANNEL's
-- group names) drives the rig's Bones in the model-pivot basis. A do-block keeps the module's top-level locals low.
do
local ROOT_BONES = { "Root", "Body" }
local BONE_MAP = {
	spine = { { "Body", 1 } },
	head = { { "Head", 1 } },
	tail = { { "TailBase", 0.7 }, { "TailArc", 0.5 } },
	-- Ears ride EarL/EarR from the root: the third value caps the bone's whole turn (deg; this cast layer composed onto the
	-- follower profile's own pose) to the tested 18-22 deg range, so a cast's -40..-60 deg lay-back reads as a lay-back
	-- without tearing the helmet at the ear base (b06-1210 S6 measured 44-56 deg uncapped).
	earL = { { "EarL", 1, 21 } },
	earR = { { "EarR", 1, 21 } },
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
	local species = model:GetAttribute("SpeciesId") or "L15"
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
	local rig = { map = {}, touched = {}, written = {}, base = {}, cap = {}, swap = swap, bones = bones }
	for channel, group in CHANNEL do
		if not rig.map[group] and BONE_MAP[channel] then
			local entries = {}
			for _, target in BONE_MAP[channel] do
				local bone = bones[named(target[1])]
				if bone then
					local basis = (pivotInv * restWorld(bone)).Rotation
					table.insert(entries, { bone = bone, weight = target[2], basis = basis, inv = basis:Inverse(), driven = driven[bone.Name] == true })
					if target[3] then
						rig.cap[bone] = math.rad(target[3])
					end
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
	L15.BoneRig = rig -- Studio check: L15.BoneRig.map / .swap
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
-- Clamp a bone transform's turn to `cap` radians about the same axis (keeps its translation).
local function capTurn(cf, cap)
	if not cap then
		return cf
	end
	local axis, angle = cf:ToAxisAngle()
	if math.abs(angle) <= cap then
		return cf
	end
	return CFrame.new(cf.Position) * CFrame.fromAxisAngle(axis, if angle < 0 then -cap else cap)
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
			local out = capTurn(cur * l, rig.cap[bone])
			bone.Transform = out
			rig.written[bone] = out
		else
			bone.Transform = capTurn(l, rig.cap[bone])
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
-- Every frame (after PetController and this module's cast poses): hold each capped bone (the ears) inside its cap,
-- whatever the follower profile's cast, travel and listen layers add on frames this module does not pose.
L15.CapBones = function()
	for _, rig in boneRigs do
		if rig then
			for bone, cap in rig.cap do
				bone.Transform = capTurn(bone.Transform, cap)
			end
		end
	end
end
-- b06-1210 g7diag (11 Dec): keep the feet on the floor under a cast pose. The performances drop and pitch the root
-- and spine (E's coil: spine -18 and lift -0.7; M1 and F crouches: lift -0.8/-0.9), and the legs hang rigidly from
-- Body, so FrontFootL/R went ~1.05 studs under the floor at E's wind-up peak (main v416 -1.013 on CampusFloor; private
-- -1.077). After the pose, a foot below the floor plane (the model pivot, which PetController holds on the ground)
-- folds its leg: the upper bone turns by a, the lower bone by -2a and the paw by +a (the paw stays level), with a
-- solved by bisection until the foot tip rests on the floor. Forelegs fold the elbow back; hind legs fold the stifle
-- forward and the hock back. Bones PetController skipped get their pre-fold Transform back before the next pose, so a
-- fold never compounds.
-- b06-1210 cloud 8 (11 Dec): the hind feet sank too (private v416, toe tip below the floor: R -1.25, F -0.60, M1 -0.28,
-- Q -0.29, E -0.12), so the hind legs fold the same way. HindPawL/R sit at the hock, so the hind toe tip is the
-- profile's rest offset foot.hind C -> F carried in the paw's rest frame (scaled by the rig's rest hock height).
local PLANT_LEGS = {
	{ "FrontL", "FrontLowerL", "FrontPawL", "FrontFootL" },
	{ "FrontR", "FrontLowerR", "FrontPawR", "FrontFootR" },
	{ "HindL", "HindLowerL", "HindPawL", hind = true },
	{ "HindR", "HindLowerR", "HindPawR", hind = true },
}
local PLANT_EPS, PLANT_MAX = 0.02, math.rad(70)
local HIND_C, HIND_F = Vector3.new(-1.04, 1.398, 2.2), Vector3.new(-1.04, 0.052, 1.807) -- L15 profile foot.hind (rest)
local function turnWorld(bone, axis, angle)
	local localAxis = bone.TransformedWorldCFrame:VectorToObjectSpace(axis)
	bone.Transform = bone.Transform * CFrame.fromAxisAngle(localAxis, angle)
end
local function unfold(rig)
	if not rig.folds then
		return
	end
	for bone, f in rig.folds do
		if sameFrame(bone.Transform, f.wrote) then
			bone.Transform = f.pre
		end
	end
	rig.folds = nil
end
-- the hind toe tip in each HindPaw bone's own frame (rest), once per rig
local function hindTips(model, rig)
	if rig.hindTip then
		return rig.hindTip
	end
	local hind = BodyPlanPose.Has(model:GetAttribute("SpeciesId") or "L15") and BodyPlanPose.Get(model:GetAttribute("SpeciesId") or "L15")
	hind = hind and hind.foot and hind.foot.hind
	local c = hind and hind.C and Vector3.new(hind.C[1], hind.C[2], hind.C[3]) or HIND_C
	local f = hind and hind.F and Vector3.new(hind.F[1], hind.F[2], hind.F[3]) or HIND_F
	local pivotInv = model:GetPivot():Inverse()
	rig.hindTip = {}
	for _, n in { "HindPawL", "HindPawR" } do
		local paw = rig.bones[n]
		if paw then
			local rest = pivotInv * restWorld(paw)
			local scale = if c.Y > 1e-3 then math.max(rest.Position.Y, 0) / c.Y else 1
			rig.hindTip[paw] = rest:VectorToObjectSpace((f - c) * scale)
		end
	end
	return rig.hindTip
end
local function plantFeet(model, rig)
	local bones = rig.bones
	local head, tail = bones.Head, bones.TailBase or bones.Body
	if not (head and tail) then
		return
	end
	local floorY = model:GetPivot().Position.Y
	local fwd = head.TransformedWorldCFrame.Position - tail.TransformedWorldCFrame.Position
	fwd = Vector3.new(fwd.X, 0, fwd.Z)
	if fwd.Magnitude < 1e-3 then
		return
	end
	fwd = fwd.Unit
	local axis = fwd:Cross(UP).Unit
	local tips = hindTips(model, rig)
	for _, names in PLANT_LEGS do
		local up, lo, paw = bones[names[1]], bones[names[2]], bones[names[3]]
		local tipOf
		if names.hind then
			local off = paw and tips[paw]
			tipOf = off and function()
				return paw.TransformedWorldCFrame:PointToWorldSpace(off).Y
			end
		else
			local foot = bones[names[4]]
			tipOf = foot and function()
				return foot.TransformedWorldCFrame.Position.Y
			end
		end
		if up and lo and paw and tipOf and tipOf() < floorY - PLANT_EPS then
			local pre = { [up] = up.Transform, [lo] = lo.Transform, [paw] = paw.Transform }
			local function set(a)
				up.Transform, lo.Transform, paw.Transform = pre[up], pre[lo], pre[paw]
				if a ~= 0 then
					turnWorld(up, axis, a)
					turnWorld(lo, axis, -2 * a)
					turnWorld(paw, axis, a)
				end
			end
			-- forelegs: the elbow (forearm origin) moves toward the tail; hind legs: the stifle moves toward the head
			local e0 = lo.TransformedWorldCFrame.Position
			set(0.2)
			local toHead = (lo.TransformedWorldCFrame.Position - e0):Dot(fwd) > 0
			local sign = if toHead == (names.hind == true) then 1 else -1
			local loA, hiA = 0, PLANT_MAX
			for _ = 1, 12 do
				local mid = (loA + hiA) / 2
				set(sign * mid)
				if tipOf() < floorY then
					loA = mid
				else
					hiA = mid
				end
			end
			set(sign * hiA)
			rig.folds = rig.folds or {}
			for bone, cf in pre do
				rig.folds[bone] = { pre = cf, wrote = bone.Transform }
			end
		end
	end
end
local poseBonesOnly = applyBonePose
applyBonePose = function(model, motion)
	local rig = boneRigOf(model)
	if rig then
		unfold(rig)
	end
	poseBonesOnly(model, motion)
	if rig then
		plantFeet(model, rig)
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


-- The low pass: a sprint extension through the strike, ears laid back, tail streaming.
local function passPose(st, side, r0)
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, r0, 0.12, 0.2)
		lift(motion, -0.6, load)
		pose(motion, "hindL", rot(30, 0, 0), load)
		pose(motion, "hindR", rot(30, 0, 0), load)
		pose(motion, "spine", rot(-14, side * 14, 0), load + strike)
		pose(motion, "foreL", rot(58, 0, 0), strike)
		pose(motion, "foreR", rot(58, 0, 0), strike)
		pose(motion, "hindL", rot(-52, 0, 0), strike)
		pose(motion, "hindR", rot(-52, 0, 0), strike)
		ears(motion, -55, 10, load + strike)
		pose(motion, "tail", rot(-22, -side * 18, 0), strike)
		pose(motion, "head", rot(-8, side * 12, 0), strike)
	end
end

-- A dark floor front at the footprint edge (law 10), palette dark, never a bright disc.
local function floorFront(st, origin, dir, radius, half, r0)
	-- full1/r11: a CrescentThin front overshot the fan's sides by up to 11.6 studs (law 10 drawn art FAIL); the front is
	-- now a flat maroon ribbon lying on the floor along the fan's arc, inside its edge
	local right = rightOf(dir)
	local front = newRibbon(st, 4, { width = 1.6, hue = MAROON_FLOOR, core = false, haze = false })
	return function(t)
		if t < r0 - 0.08 then
			hideRibbon(front)
			return true
		end
		local fk = window(t, r0 - 0.08, r0 + 0.02)
		local r = math.max(2, (radius - 1) * easeOut(fk, 2))
		setRibbon(front, along(front, function(u)
			local a = half * 0.97 * (2 * u - 1)
			return origin + (dir * math.cos(a) + right * math.sin(a)) * r + UP * 0.2
		end, 0, 1), { alpha = 0.75 * (1 - window(t, r0 + 0.1, r0 + 0.3)), normal = function(_, _, tg)
			return UP:Cross(tg)
		end })
		stamp(st, "front", r * (1 - fk))
		return t < r0 + 0.32
	end
end

-- M1 · Ankle cut, beats 1 and 3: a ribbon blade whipped from the source across the fan, rising `height` tall at its
-- middle, the white-hot edge leading; it falls away from its tail end over the tail (the laid ribbon stays: the hook).
local function beatBlade(st, side, hue, height)
	local origin = (st.footprint and st.footprint.origin) or st.origin or Vector3.zero
	local fp = st.footprint or {}
	local dir = unitFlat(fp.direction or st.direction, st.direction)
	local right = rightOf(dir)
	local radius = fp.radius or 24
	local half = rad((fp.angle or 120) / 2)
	local r0 = st.releaseAt
	local s0 = r0 - 0.09
	local reduced = st.quality == "Reduced"
	local rb = newRibbon(st, if reduced then 2 else 3, { width = 3.2, hue = hue, core = true, haze = not reduced })
	passPose(st, side, r0)
	local depth = radius * 0.58
	local function blade(u)
		local a = side * half * 0.9 * (1 - 2 * u)
		local radial = dir * math.cos(a) + right * math.sin(a)
		local rr = 3 + (depth - 3) * math.min(1, u * 3)
		return origin + radial * rr + UP * (1.2 + (height - 1.2) * math.sin(math.pi * u) ^ 0.8)
	end
	local fired = false
	addLayer(st, function(t)
		if t < s0 then
			stamp(st, "bladeCharge", window(t, st.windupAt, s0))
			return true
		end
		local head = smooth(window(t, s0, r0 + 0.04))
		local tailU = smooth(window(t, r0 + 0.1, st.tailUntil))
		local src = sourcePoint(st)
		local P = along(rb, blade, tailU, math.max(tailU + 0.02, head))
		if src and tailU < 0.05 then
			P[0] = src:Lerp(P[0], math.min(1, head * 1.5)) -- the ribbon leaves the hand / CastOrigin
		end
		setRibbon(rb, P, { alpha = 1 - tailU ^ 1.5, twist = function(i)
			return side * (0.5 - i / rb.n) * 0.9
		end, floorY = st.floorY, hot = function(i)
			return if i == rb.n then 0.5 * (1 - tailU) else 0
		end })
		stamp(st, "ribbonBlade", height * (1 - tailU) * head)
		if not fired and t >= r0 then
			fired = true
			cue("AnkleCut", st, blade(0.5))
			flare(st, blade(0.5), 10, 0.4, if hue == SAFFRON then T_SAFF else T_PINK)
			sparks(st, blade(0.9), 9, 0.45, if hue == SAFFRON then T_SAFF else T_PINK)
		end
		return t < st.tailUntil
	end)
	addLayer(st, floorFront(st, origin, dir, radius, half, r0))
end

-- M1 beat 2: the dash in. A streamer ribbon trails the caster down the short lane, cresting 10 tall behind it.
local function beatStreamer(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local length = fp.length or 40
	local r0 = st.releaseAt
	local s0 = r0 - 0.1
	local reduced = st.quality == "Reduced"
	local rb = newRibbon(st, if reduced then 2 else 3, { width = 3.2, hue = PINK, core = true, haze = not reduced })
	passPose(st, 0, r0)
	local function streamer(u)
		return origin + dir * (length * 0.9 * u) + right * math.sin(u * math.pi * 2) * 2.5
			+ UP * (1.5 + 8.5 * math.sin(math.pi * math.clamp(u * 1.1, 0, 1)) ^ 1.2)
	end
	local fired = false
	addLayer(st, function(t)
		if t < s0 then
			return true
		end
		local head = smooth(window(t, s0, r0 + 0.05))
		local tailU = smooth(window(t, r0 + 0.12, st.tailUntil))
		setRibbon(rb, along(rb, streamer, tailU, math.max(tailU + 0.02, head)), { alpha = 1 - tailU ^ 1.5,
			twist = function(i)
				return i * 0.5
			end, floorY = st.floorY, hot = function(i)
				return if i == rb.n then 0.6 * (1 - tailU) else 0
			end })
		stamp(st, "streamer", 10 * head * (1 - tailU))
		if not fired and t >= r0 then
			fired = true
			cue("AnkleDash", st, streamer(0.5))
			flare(st, streamer(0.9), 11, 0.4, T_PINK)
		end
		return t < st.tailUntil
	end)
	-- The lane front: a dark slash on the floor, the lane's width (law 10).
	local slash = own(st, "Block", MAROON_FLOOR, Enum.Material.SmoothPlastic, Vector3.one)
	addLayer(st, function(t)
		if not slash then
			return false
		end
		local k = window(t, r0 - 0.04, r0 + 0.04)
		if k <= 0 then
			slash.Transparency = 1
			return true
		end
		local width = fp.width or 13
		slash.Size = Vector3.new(width, 0.12, length * k)
		slash.CFrame = CFrame.lookAlong(origin + dir * (length * k * 0.5) + UP * 0.08, dir)
		slash.Transparency = 0.45 + 0.55 * window(t, r0 + 0.08, r0 + 0.3)
		return t < r0 + 0.32
	end)
end

-- M1 finisher: the backflip loop. An upright ribbon loop (radius 7, 15 tall) wraps round the caster, tilted to the
-- camera, then flicks open and tips down into the disc's edge at release.
local function finisherLoop(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local radius = fp.radius or 13
	local r0 = st.releaseAt
	local reduced = st.quality == "Reduced"
	local rb = newRibbon(st, if reduced then 3 else 4, { width = 3.6, hue = function(i)
		return if i % 2 == 0 then SAFFRON else PINK
	end, core = true, haze = not reduced })
	st.perform = function(t, motion)
		local load, strike, recover = swingWeights(t, st.windupAt, r0, 0.15, 0.25)
		pose(motion, "spine", rot(-16, 0, 0), load)
		lift(motion, -0.5, load)
		pose(motion, "spine", rot(62, 0, 0), strike)
		lift(motion, 2.2, strike)
		pose(motion, "hindL", rot(-70, 0, 0), strike)
		pose(motion, "hindR", rot(-70, 0, 0), strike)
		spread(motion, 15, 50, strike)
		ears(motion, -40, 15, load + strike)
		pose(motion, "tail", rot(45, 0, 0), strike)
		pose(motion, "head", rot(20, 0, 0), strike * (1 - recover))
	end
	local fired = false
	addLayer(st, function(t)
		local draw = smooth(window(t, st.windupAt + 0.02, r0 - 0.02))
		local open = easeOut(window(t, r0, r0 + 0.16), 2)
		local fade = window(t, r0 + 0.16, st.tailUntil)
		local tip = rad(25 + 65 * open) -- tilt from upright (facing the camera) to flat on the floor
		local rr = 7 + (radius - 7) * open
		local centre = origin + UP * (7.6 * (1 - open) + 1.2 * open)
		local axisA = right
		local axisB = (UP * math.cos(tip) + dir * math.sin(tip)).Unit
		local function loop(u)
			local a = -math.pi / 2 + 2 * math.pi * u * math.max(0.02, draw)
			return centre + axisA * math.cos(a) * rr + axisB * math.sin(a) * rr
		end
		local P = along(rb, loop, 0, 1)
		setRibbon(rb, P, { alpha = (1 - fade ^ 1.3) * math.min(1, draw * 4), floorY = st.floorY, normal = function(_, p)
			return (p - centre)
		end, hot = function()
			return 0.6 * (1 - open)
		end })
		stamp(st, "loop", (7.6 + 7) * draw * (1 - open) + 2.4 * open * (1 - fade))
		if not fired and t >= r0 then
			fired = true
			cue("AnkleLoop", st, centre)
			flare(st, centre + UP * 2, 18, 0.5, T_PINK)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(origin + UP * 0.3), size = radius * 2, lifetime = 0.5, color = T_FLOOR })
			sparks(st, centre + UP * 4, 14, 0.5, T_SAFF)
		end
		return t < st.tailUntil
	end)
end

function Moves.M1(st)
	if st.finisher or st.beat == 4 then
		finisherLoop(st)
	elseif st.beat == 2 then
		beatStreamer(st)
	elseif st.beat == 3 then
		beatBlade(st, -1, SAFFRON, 9.5)
	else
		beatBlade(st, 1, PINK, 9)
	end
end

-- E · Tassel gale (WAVE, L-L sweep). The ear tassels whip; two ribbons (pink and saffron) leave the ear tips, coil
-- round the caster's head, and at release corkscrew down the lane round each other as a double helix about an axis
-- 11-13 over the floor. The front 12 studs of the helix flare to radius 12 (top ~25: the E minimum 24) and ride the
-- server sweep front; behind a 40-stud window the helix settles into the two laid ribbons (the hook). Tier 2's second
-- set piece: at the lane end the two ribbons tie a bow, two upright loops 26 tall, which snap with a SunFlare.
function Moves.E(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local length = fp.length or 95
	local width = fp.width or 26
	local at = st.contactAt
	local dur = math.max(0.1, sweepOf(st))
	local endAt = at + dur
	local reduced = st.quality == "Reduced"
	local n = if reduced then 10 else 14
	-- Return 1 (lead, 2 Dec 23:05): the braid arced over the camera. The two thick ribbons now corkscrew round each
	-- other DOWN the lane (one turn per 22 studs, so their faces read across the twists), never nearer than E_NEAR to
	-- the caster, opening as they travel; Reduced keeps the white core (ribbons, not flat triangles).
	local ribbons = {
		newRibbon(st, n, { width = 7, hue = PINK, core = true, haze = not reduced }),
		newRibbon(st, n, { width = 7, hue = SAFFRON, core = true, haze = not reduced }),
	}
	local E_NEAR = 20
	local E_TAN, E_LOW, E_HIGH = math.tan(math.rad(35)), 8, 18
	local eHead = nil -- the rope's front end (the gust rides it)
	local light = castLight(st, PINK, 26)
	st.perform = function(t, motion)
		local whip = window(t, st.windupAt, st.releaseAt)
		local active = smooth(window(t, st.windupAt, st.windupAt + 0.1)) * (1 - smooth(window(t, st.releaseAt + 0.25, st.releaseAt + 0.55)))
		local w = math.sin((t - st.windupAt) * 12 * 2 * math.pi)
		ears(motion, -20 + 30 * w, 40 * w, active)
		pose(motion, "head", rot(-6, 16 * w * (1 - whip * 0.5), 6 * w), active)
		local coil = smooth(whip) * (1 - smooth(window(t, st.releaseAt, st.releaseAt + 0.1)))
		pose(motion, "spine", rot(-18, 14, 0), coil)
		lift(motion, -0.7, coil)
		local thrust = smooth(window(t, st.releaseAt - 0.05, st.releaseAt + 0.08)) * (1 - smooth(window(t, st.releaseAt + 0.3, st.tailUntil)))
		pose(motion, "spine", rot(-8, 0, 0), thrust)
		pose(motion, "head", rot(-18, 0, 0), thrust)
		spread(motion, 0, 50, thrust)
		pose(motion, "tail", rot(30, 25 * math.sin((t - st.windupAt) * 9), 0), active)
	end
	local released, ended, tied, snapped = false, false, false, false
	local gust = nil
	addLayer(st, function(t)
		local src = sourcePoint(st) or (origin + UP * 3)
		local wind = smooth(window(t, st.windupAt + 0.05, st.releaseAt))
		local k = window(t, at, endAt)
		local front = math.max(6 * wind, length * k)
		local spin = (t - st.windupAt) * 9
		local tieK = 0 -- return 2 (clip): the bow's two loops read as a face-on bullseye at the lane end; dropped (the rope snaps in place)
		local snapK = window(t, endAt + 0.42, endAt + 0.62)
		local fadeAll = window(t, endAt + 0.62, st.tailUntil)
		local camPos = Workspace.CurrentCamera and Workspace.CurrentCamera.CFrame.Position
		local eTop = 0
		-- x05: the rope unrolls across its 20-56 frame in 0.18 s after contact (ahead of the damage front) so the
		-- held frame shows the whole diagonal, not only its near-left start curling like a disc.
		local x1w = math.max(0.5, front)
		if t >= at then
			x1w = math.max(x1w, E_NEAR + 36 * smooth(window(t, at, at + 0.18)))
		end
		local x0w = if t < st.releaseAt then 0 else math.max(math.min(E_NEAR, x1w * 0.6), x1w - 36)
		x1w = math.max(x0w + 0.5, x1w)
		for r, rb in ribbons do
			local phase = if r == 1 then 0 else math.pi
			-- Studio r05: a round helix down the lane read end-on from the follow camera (a tunnel of rings). The coil is
			-- now a wide flat ellipse (13 across, 4 high) behind the front, so the two ribbons weave across the lane, and
			-- only the front crest stands up tall (radius 12 high: top ~26) as the read.
			local function helix(x)
				local pre = t < st.releaseAt
				local crest = smooth((x - (front - 10)) / 10)
				local open = smooth(math.clamp((x - E_NEAR * 0.5) / 26, 0, 1))
				local rx = 1.5 + 2 * wind
				local ry = 1.5 + 2 * wind
				-- one turn per 22 studs: the braid crosses three times in its 32-stud window
				local a = 2 * math.pi * x / 26 + phase + spin * 0.5 -- (wind-up coil at the ears)
				if pre then
					return src - UP * 1.5 + dir * x + right * math.cos(a) * rx + UP * math.sin(a) * ry
				end
				-- w01: a straight axis down the lane read end-on from the follow camera (a bullseye tunnel). The braid's
				-- axis snakes across the lane (+-9, one S per 44 studs, up to ~50 deg off the view), so its twists are
				-- seen from the side
				-- w02: still a tunnel near the camera. The braid is now a rope that RISES down the lane (axis 4 high at 16
				-- out, 22 high at 56 out) and snakes +-7, so from the follow camera it climbs across the frame and its
				-- twists are seen from the side; rope radius 3-5.5, the front crest +3
				-- w05/w06 (debug: lane +Z from the caster, camera behind): any helix round an axis down the lane reads
				-- end-on from the follow camera (a tunnel of arcs). The two ribbons now twist tightly round EACH OTHER
				-- (a two-strand rope, strand radius 2.6, one twist per 16 studs) and the rope itself corkscrews down the
				-- lane in one long turn (10 across x 7 up round an axis 11 high: 4..21, the 20-tall braid), so the rope
				-- runs obliquely across the view and its twists are seen from the side; the front crest lifts it to 24+
				-- Return 2 (lead, 3 Dec): the rope's own corkscrew round the lane read end-on (a pink spiral disc). The
				-- rope's axis is now a straight diagonal across the lane: E_TAN (30 deg) sideways from the window's back
				-- end (left, low) to its front (right, high), rising E_LOW -> E_HIGH (about 18 deg up), so it runs ~34 deg
				-- off the camera line and the two strands' twists are seen side-on. Front crest +4 (top ~26).
				local function axisAt(xx)
					-- x01: measured over the live window the early (short) rope stood near vertical; the diagonal is now a
					-- fixed 36-stud frame behind the front, and it grows out of the caster (o) so nothing rises near the camera.
					-- x03: still steep (the ramp and the short window). The frame is now held at 20-56 out until the front
					-- passes 56 (then it slides with the front), rising only E_LOW -> E_HIGH, so it lies across the view.
					local back = math.max(E_NEAR, x1w - 36)
					local u = math.clamp((xx - back) / 36, 0, 1)
					local o = smooth(math.clamp((xx - 4) / 16, 0, 1))
					local c = smooth((xx - (x1w - 10)) / 10)
					return origin + dir * xx + right * (u - 0.5) * 36 * E_TAN * o + UP * (4 + (E_LOW - 4 + (E_HIGH - E_LOW) * u + 4 * c) * o)
				end
				local A = axisAt(x)
				local tangent = axisAt(x + 0.5) - A
				tangent = if tangent.Magnitude > 1e-4 then tangent.Unit else dir
				local n1 = tangent:Cross(UP)
				n1 = if n1.Magnitude > 1e-3 then n1.Unit else right
				local n2 = n1:Cross(tangent).Unit
				local tw = 2 * math.pi * x / 16 + phase + spin * 0.4
				return A + n1 * math.cos(tw) * 3.8 + n2 * math.sin(tw) * 3.8
			end
			local P
			if t < endAt or tieK <= 0 then
				P = along(rb, helix, x0w, x1w)
				if r == 1 then
					eHead = P[rb.n]
				end
			else
				-- The bow: from the knot at the lane end each ribbon draws one upright loop out to its side (left pink,
				-- right saffron), radius 7, its top 26, facing the camera; the snap flicks the loops open and fades.
				-- Return 2: the knot sits where the diagonal rope ends (right of the lane), and the loops' plane turns 50 deg
				-- off the camera so they stand as ellipses, not face-on discs.
				local knot = origin + dir * length * 0.97 + right * 10 + UP * 13
				local s = if r == 1 then -1 else 1
				local view = if camPos then unitFlat(knot - camPos, dir) else dir
				local across0 = rightOf(view)
				local across = (across0 * math.cos(math.rad(50)) + view * math.sin(math.rad(50))).Unit
				local rr = 7 * (1 + 0.7 * snapK)
				local centre = knot + across * s * 6 + UP * 6
				local function bow(u)
					local a0 = math.atan2(-6, -s * 6) -- the knot's angle seen from the loop centre
					local a = a0 + s * 2 * math.pi * u * tieK
					return centre + across * math.cos(a) * rr + UP * math.sin(a) * rr
				end
				P = along(rb, bow, 0, 1)
			end
			setRibbon(rb, P, {
				alpha = function(i)
					-- the window's back end thins out (the near coil no longer fills the screen)
					local back = if t >= st.releaseAt and t < endAt then smooth(math.min(1, (i - 0.5) / (rb.n * 0.4))) else 1
					return math.min(1, wind * 3 + (if t >= st.releaseAt then 1 else 0)) * (1 - snapK ^ 0.8) * (1 - fadeAll) * back
				end,
				floorY = st.floorY,
				-- no twist: each span keeps its face to the camera, so the corkscrew reads across its turns
				width = if t < st.releaseAt then 3 + 2 * wind else 5.5,
				hot = function(i)
					return if i == rb.n and t < endAt then 0.7 else 0.2 * tieK * (1 - snapK)
				end,
			})
			for i = 0, rb.n do
				eTop = math.max(eTop, P[i].Y - (st.floorY or origin.Y))
			end
		end
		local height = if t < endAt or tieK <= 0 then eTop else 26 * tieK * (1 - snapK)
		stamp(st, "helix", height * (1 - fadeAll))
		moveLight(light, origin + dir * math.min(front, length) + UP * 12, 0.35 * math.min(1, wind + k) * (1 - fadeAll)) -- r09: no floor wash
		if not gust and t >= st.windupAt + 0.05 then
			gust = sburst(st, "TasselGust", { at = function()
				return cameraFacing((sourcePoint(st) or src) + UP * 1.5)
			end, size = 14, lifetime = 0.6, color = T_PINK })
			cue("TasselWhip", st, src)
		end
		if not released and t >= st.releaseAt then
			released = true
			cue("TasselGale", st, origin + dir * 6)
			sburst(st, "TasselGust", { at = function()
				-- w03: at size 60 this camera-facing gust read as a bullseye over the braid; it is now the braid's head.
				-- Return 2: 22 -> 10 and it rides the diagonal rope's front end (no end disc).
				local x = math.min(length * window(st.t or t, at, endAt), length)
				return cameraFacing(eHead or (origin + dir * x + UP * 12))
			end, size = 10, lifetime = math.max(0.4, endAt - t + 0.2), color = T_SAFF })
			burst(st, "Impact", "SpeedCone", { at = CFrame.lookAlong(origin + UP * 6, dir), size = 22, lifetime = 0.4, direction = dir })
		end
		if not ended and t >= endAt then
			ended = true
			cue("TasselBow", st, origin + dir * length)
		end
		if not tied and tieK >= 1 then
			tied = true
			sparks(st, origin + dir * length * 0.97 + right * 10 + UP * 19, 22, 0.5, T_SAFF)
		end
		if not snapped and snapK > 0 then
			snapped = true
			cue("TasselSnap", st, origin + dir * length)
			flare(st, origin + dir * length * 0.97 + right * 10 + UP * 16, 24, 0.7, T_PINK) -- return 2: 38 -> 24 (no end disc)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(origin + dir * length * 0.97 + UP * 0.3), size = width * 1.2, lifetime = 0.6, color = T_FLOOR })
		end
		return t < st.tailUntil
	end)
	-- The lane front: a dark band on the floor riding the server sweep (law 10), palette dark.
	local band = own(st, "Block", MAROON_FLOOR, Enum.Material.SmoothPlastic, Vector3.one)
	addLayer(st, function(t)
		if not band then
			return false
		end
		local k = window(t, at, endAt)
		if t < at or t > endAt + 0.25 then
			band.Transparency = 1
			return t < endAt + 0.25
		end
		band.Size = Vector3.new(width, 0.12, 3.5)
		band.CFrame = CFrame.lookAlong(origin + dir * (length * k) + UP * 0.08, dir)
		band.Transparency = 0.4 + 0.6 * window(t, endAt, endAt + 0.25)
		stamp(st, "laneFront", width)
		return true
	end)
end

-- F · Air tread (LEAP, D-S at the landing). The caracal runs up an invisible stair: each footfall lights a saffron tread
-- under its real position (sampled along the server arc) up to the 25-stud apex, then it pounces; a star of six ribbon
-- arcs (13 tall) bursts out from the landing to the disc edge and settles into the laid rays (the hook).
function Moves.F(st)
	local fp = st.footprint or {}
	local dest = typeof(fp.origin) == "Vector3" and fp.origin or (st.origin or Vector3.zero)
	local radius = fp.radius or 16
	local dir = st.direction
	local right = rightOf(dir)
	local reduced = st.quality == "Reduced"
	local r0 = st.releaseAt
	local land = st.contactAt
	local climbFrom = r0 - 0.1
	local nTreads = 6
	local treads = {}
	for i = 1, nTreads do
		treads[i] = { rb = newRibbon(st, 1, { width = 2.2, hue = SAFFRON, core = true, haze = false }), at = climbFrom + (i - 1) / nTreads * (land - climbFrom) * 0.82 }
	end
	local arms = {}
	for i = 1, (if reduced then 4 else 6) do
		arms[i] = newRibbon(st, 2, { width = 2.4, hue = if i % 2 == 0 then SAFFRON else PINK, core = not reduced, haze = false })
	end
	st.perform = function(t, motion)
		local crouch = smooth(window(t, st.windupAt, climbFrom)) * (1 - smooth(window(t, climbFrom, climbFrom + 0.08)))
		pose(motion, "spine", rot(-12, 0, 0), crouch)
		lift(motion, -0.8, crouch)
		ears(motion, 10, 20, crouch)
		local air = window(t, climbFrom, land)
		local running = smooth(window(t, climbFrom, climbFrom + 0.06)) * (1 - smooth(window(t, land - 0.2, land - 0.1)))
		gallop(motion, t, 7, 48, running)
		pose(motion, "spine", rot(22 * (1 - air), 0, 0), running)
		pose(motion, "tail", rot(25, 0, 0), running)
		local pounce = smooth(window(t, land - 0.2, land)) * (1 - smooth(window(t, land, land + 0.12)))
		spread(motion, 20, 70, pounce)
		pose(motion, "spine", rot(-10, 0, 0), pounce)
		pose(motion, "hindL", rot(-60, 0, 0), pounce)
		pose(motion, "hindR", rot(-60, 0, 0), pounce)
		ears(motion, 15, 0, pounce)
		local landing = smooth(window(t, land, land + 0.08)) * (1 - smooth(window(t, land + 0.2, st.tailUntil)))
		lift(motion, -1, landing)
		pose(motion, "spine", rot(-15, 0, 0), landing)
	end
	local landed = false
	local apex = 0
	addLayer(st, function(t)
		local root = casterRoot(st)
		local fade = window(t, land + 0.2, st.tailUntil)
		for i, tr in treads do
			if not tr.pos and t >= tr.at and root then
				tr.pos = root.Position - UP * (if st.kind == "pet" then 1.2 else 2.7)
				apex = math.max(apex, tr.pos.Y - (st.floorY or tr.pos.Y))
				if not reduced or i % 2 == 1 then
					sparks(st, tr.pos, 8, 0.4, T_SAFF)
				end
			end
			if tr.pos then
				local grow = easeOut(window(t, tr.at, tr.at + 0.08), 2)
				local half = right * 2.6 * grow
				setRibbon(tr.rb, { [0] = tr.pos - half, [1] = tr.pos + half }, {
					alpha = 1 - fade,
					normal = function()
						return (dir + UP * 0.6).Unit -- the tread's face tips toward the follow camera
					end,
					hot = function()
						return 0.5 * (1 - window(t, tr.at, tr.at + 0.2))
					end,
				})
			else
				hideRibbon(tr.rb)
			end
		end
		stamp(st, "stair", apex * (1 - fade))
		if t < land then
			return true
		end
		if not landed then
			landed = true
			cue("AirTreadLand", st, dest)
			flare(st, dest + UP * 4, 30, 0.6, T_SAFF)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(dest + UP * 0.3), size = radius * 2, lifetime = 0.55, color = T_FLOOR })
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(dest + UP * 0.3), size = radius * 1.4, lifetime = 0.7, color = T_FLOOR })
		end
		local out = easeOut(window(t, land, land + 0.18), 2)
		local settle = smooth(window(t, land + 0.25, land + 0.6))
		local gone = window(t, land + 0.45, st.tailUntil)
		for i, rb in arms do
			local a = (i - 1) / #arms * 2 * math.pi
			local ray = dir * math.cos(a) + right * math.sin(a)
			local reach = radius * 0.9
			local function arc(u)
				local hArc = 13 * math.sin(math.pi * u) ^ 0.7
				local hRest = 8
				local h = hArc * (1 - settle) + hRest * settle * math.min(1, u * 4)
				return dest + ray * (1.5 + (reach - 1.5) * u) + UP * (0.8 + h)
			end
			setRibbon(rb, along(rb, arc, 0, math.max(0.05, out)), { alpha = 1 - gone, floorY = st.floorY, twist = function(j)
				return j * 0.5
			end, hot = function(j)
				return if j == rb.n then 0.6 * (1 - settle) else 0
			end })
		end
		stamp(st, "star", 13.8 * out * (1 - settle) + 8.8 * settle * (1 - gone))
		return t < st.tailUntil
	end)
end

-- R · Ribbon switch (BLINK, MULTI 3 x L-M). It lays a ribbon down the lane 8 high in the wind-up; at each switch (the
-- three server parts) a whip crest 18 tall runs along the ribbon from the end the caster appears at toward the other
-- end, the ribbon's face flipping as it passes (the cut). The server blinks the caster once, to the far end; the return
-- to the near end and the last switch are a light double: a 16-tall pink streak pillar and a SunFlare at that end
-- (built differently, lead 2 Dec 17:50, recorded for the owner). A dark band marks the lane on each cut (law 10).
function Moves.R(st)
	local fp = st.footprint or {}
	local parts = fp.parts or {}
	local lane = parts[1] or fp
	local origin = typeof(lane.origin) == "Vector3" and lane.origin or (st.origin or Vector3.zero)
	local dir = unitFlat(lane.direction or st.direction, st.direction)
	local right = rightOf(dir)
	local length = lane.length or 70
	local width = lane.width or 20
	local reduced = st.quality == "Reduced"
	local r0 = st.releaseAt
	-- Return 1 (lead, 2 Dec 23:05): the lane ribbon read end-on beside a washed release frame. It is now one taut
	-- saffron ribbon, its width across the lane (a lit road 9 high, read from the follow camera), dim until the first
	-- switch so the Director's release light frame does not out-cover the switches; each switch flashes the cut along
	-- it and the lynx's light-double (a Neon copy of the posed pet, 3.2x) stands at the lane end far from the camera.
	local n = if reduced then 5 else 8
	local rb = newRibbon(st, n, { width = 4.5, hue = SAFFRON, core = true, haze = not reduced })
	local ghost = nil -- built on the first switch from the posed rig
	local GHOST_SCALE = 3.2
	local function makeGhost()
		local model = st.model or companionModel(st.userId)
		local rig = model and model.PrimaryPart and rigOf(model)
		if not rig then
			return nil
		end
		local baseCF = model.PrimaryPart.CFrame
		local g = { parts = {}, rootH = baseCF.Position.Y - (st.floorY or origin.Y) }
		local count = 0
		for _, part in rig.parts do
			if count >= (if reduced then 60 else 140) then
				break
			end
			if part:IsA("BasePart") and part.Transparency < 0.9 and part.Size.Magnitude > 0.5 then
				local c = part:Clone()
				if not c then
					continue
				end
				c:ClearAllChildren()
				c.Anchored, c.CanCollide, c.CanQuery, c.CanTouch, c.CastShadow = true, false, false, false, false
				c.Material = Enum.Material.Neon
				c.Transparency = 1
				c.Size = part.Size * GHOST_SCALE
				c.LocalTransparencyModifier = 0
				c.Parent = getFolder()
				st.extra = st.extra or {}
				table.insert(st.extra, c)
				table.insert(g.parts, { part = c, rel = baseCF:ToObjectSpace(part.CFrame) })
				count += 1
			end
		end
		return g
	end
	local function poseGhost(g, endPos, facing, color, k)
		local root = CFrame.lookAlong(endPos + UP * (g.rootH * GHOST_SCALE), facing)
		local base = 0.12 + 0.88 * k
		for _, e in g.parts do
			local rel = e.rel
			e.part.CFrame = root * CFrame.new(rel.Position * GHOST_SCALE) * rel.Rotation
			if e.part.Color ~= color then
				e.part.Color = color
			end
			e.part.Transparency = 1 - (1 - base) * partFactor(e.part, st.floorY or endPos.Y) -- law 11 per part
		end
	end
	local function hideGhost(g)
		for _, e in g.parts do
			e.part.Transparency = 1
		end
	end
	local switches = {}
	for k = 1, 3 do
		switches[k] = { at = partAt(st, k), fromFar = (k % 2 == 1) } -- 1: appears far, 2: near, 3: far
	end
	local pillar = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = PINK, outline = false, size = Vector3.one, cframe = PARK })
	local band = own(st, "Block", MAROON_FLOOR, Enum.Material.SmoothPlastic, Vector3.one)
	st.perform = function(t, motion)
		local crouch = smooth(window(t, st.windupAt, r0)) * (1 - smooth(window(t, r0, r0 + 0.05)))
		pose(motion, "spine", rot(-14, 0, 0), crouch)
		lift(motion, -0.9, crouch)
		ears(motion, -60, 5, crouch)
		pose(motion, "tail", rot(-25, 0, 0), crouch)
		for _, s in switches do
			if t > s.at - 0.04 and t < s.at + 0.03 then
				motion.hidden = true
			end
			local rear = smooth(window(t, s.at + 0.03, s.at + 0.1)) * (1 - smooth(window(t, s.at + 0.18, s.at + 0.28)))
			pose(motion, "spine", rot(30, 0, 0), rear)
			spread(motion, 10, 55, rear)
			ears(motion, 15, 10, rear)
		end
	end
	local fired = {}
	addLayer(st, function(t)
		local lay = smooth(window(t, r0 - 0.25, r0))
		local fade = window(t, switches[3].at + 0.3, st.tailUntil)
		local crestX, crestK, flip = nil, 0, 0
		for k, s in switches do
			local run = window(t, s.at - 0.02, s.at + 0.16)
			if run > 0 and run < 1 then
				crestX = if s.fromFar then length * (1 - run) else length * run
				crestK = math.sin(math.pi * run) ^ 0.6
			end
			if t >= s.at then
				flip += 1
			end
			if t >= s.at and not fired[k] then
				fired[k] = true
				-- w13: after the server blink the camera stands at an end; the switch flare there filled the frame. The
				-- flare, pillar and double mark the end far from the camera (where the caster's light reappears)
				local endPos = origin + dir * (if s.fromFar then length else 0)
				local camF = Workspace.CurrentCamera
				if camF then
					local a0, a1 = origin + dir * 10, origin + dir * (length - 10)
					endPos = if (camF.CFrame.Position - a0).Magnitude > (camF.CFrame.Position - a1).Magnitude then a0 else a1
				end
				cue("RibbonSwitch" .. k, st, endPos)
				flare(st, endPos + UP * 8, 22, 0.5, if k == 2 then T_SAFF else T_PINK)
				s.endPos = endPos
			end
		end
		local function laneRibbon(u)
			local x = length * u
			local bump = if crestX then 9 * crestK * math.exp(-((x - crestX) / 9) ^ 2) else 0
			return origin + dir * x + UP * (9 + bump) -- taut: no wobble
		end
		-- the cut flash: the whole ribbon flares white for 0.12 s at each switch
		local cutFlash = 0
		for _, s in switches do
			cutFlash = math.max(cutFlash, envelope(t, s.at - 0.01, s.at + 0.16, 0.01, 0.12))
		end
		local armed = smooth(window(t, switches[1].at - 0.03, switches[1].at + 0.03))
		local camNow = Workspace.CurrentCamera
		local camAt = if camNow then camNow.CFrame.Position else nil
		local laneAlpha = math.min(1, lay * 3) * (0.2 + 0.8 * armed) * (1 - fade)
		setRibbon(rb, along(rb, laneRibbon, 0, math.max(0.02, lay)), {
			-- full4: after the server blink the camera rides over the lane, and the crest passing beside it filled the
			-- frame; spans within 22 studs of the camera fade out
			alpha = function(i)
				if not camAt then
					return laneAlpha
				end
				local mid = laneRibbon((i - 0.5) / n * math.max(0.02, lay))
				return laneAlpha * smooth(math.clamp(((mid - camAt).Magnitude - 14) / 10, 0, 1))
			end,
			floorY = st.floorY,
			width = 4.5 * (1 + 0.35 * cutFlash),
			hot = function(i)
				local x = length * i / n
				local crest = if crestX then crestK * math.exp(-((x - crestX) / 12) ^ 2) else 0
				return math.max(crest, 0.55 * cutFlash)
			end,
		})
		stamp(st, "laneRibbon", (9 + 9 * crestK) * (1 - fade) * lay)
		-- the light-double: the posed lynx in Neon at the end the caster appears at, 0.35 s per switch
		local gShown = false
		for k, s in switches do
			local gk = window(t, s.at, s.at + 0.35)
			-- w01/w03: a double near the camera filled the frame (the server blink moves the caster, and the camera with
			-- it); the double stands at the lane end FAR from the camera at each switch, facing the camera
			if s.endPos and gk > 0 and gk < 1 then
				ghost = ghost or makeGhost() or false
				local cam = Workspace.CurrentCamera
				local camP = if cam then cam.CFrame.Position else origin - dir * 15
				-- full3: a double centred on the lane end drew past the footprint (law 10 drawn art p95 0.77): inset 10
				local nearEnd, farEnd = origin + dir * 10, origin + dir * (length - 10)
				if (camP - nearEnd).Magnitude > (camP - farEnd).Magnitude then
					nearEnd, farEnd = farEnd, nearEnd
				end
				if ghost and (camP - farEnd).Magnitude > 35 then
					gShown = true
					local facing = unitFlat(camP - farEnd, -dir)
					poseGhost(ghost, farEnd, facing, if k == 2 then SAFFRON else PINK, smooth(window(gk, 0.55, 1)))
					stamp(st, "double", ghost.rootH * GHOST_SCALE * 2 * (1 - gk))
				end
			end
		end
		if ghost and not gShown then
			hideGhost(ghost)
		end
		-- The light double: a pink streak pillar at the end the caster appears at, for 0.25 s per switch.
		local shown = false
		for _, s in switches do
			local pk = window(t, s.at, s.at + 0.25)
			if s.endPos and pk > 0 and pk < 1 and pillar then
				shown = true
				pillar:SetSize(Vector3.new(1.8 * (1 - pk), 16 * easeOut(math.min(1, pk * 4), 2), 1.8 * (1 - pk)))
				pillar:PivotTo(CFrame.new(s.endPos))
				pillar:SetTransparency(0.1 + 0.9 * pk)
				stamp(st, "double", 16 * (1 - pk))
			end
		end
		if not shown and pillar then
			pillar:SetTransparency(1)
		end
		-- The cut band: the lane's width, palette dark, flashing on each cut.
		if band then
			local bk = 0
			for _, s in switches do
				bk = math.max(bk, envelope(t, s.at - 0.02, s.at + 0.3, 0.02, 0.25))
			end
			if bk > 0 then
				band.Size = Vector3.new(width, 0.12, length)
				band.CFrame = CFrame.lookAlong(origin + dir * (length * 0.5) + UP * 0.08, dir)
				band.Transparency = 1 - 0.55 * bk
				stamp(st, "cutBand", width * bk)
			else
				band.Transparency = 1
			end
		end
		if crestX and not reduced and (st.lastSpark or 0) < t - 0.06 then
			st.lastSpark = t
			sparks(st, origin + dir * crestX + UP * 16, 12, 0.4, T_PINK)
		end
		return t < st.tailUntil
	end)
end

-- ── Q set piece: the field dims to maroon-brown under the circuit, one per client ──────────────────────────────────
-- Through the shared SkySetPiece arbiter (batch 4 b4sky), which captures the base once for every overlapping sky cast
-- and restores it when the last one ends.
local SkySetPiece = optional(controllers, "SkySetPiece")
local ashSky = nil -- the live sky grade (name kept from the template: the keep parts read it)
local function acquireSky(st, center)
	if ashSky and not ashSky.done then
		if st.tailUntil > ashSky.untilAt then
			ashSky.untilAt = st.tailUntil
		end
		return ashSky
	end
	local sk = { center = center, startAt = st.windupAt + 0.3, fullAt = st.windupAt + 1.0, untilAt = st.tailUntil,
		reduced = st.quality == "Reduced" }
	local piece = SkySetPiece and SkySetPiece.Push("L15")
	sk.piece = piece
	if piece and piece:Base("Atmosphere", "Color") ~= nil then
		local function base(key)
			return piece:Base("Atmosphere", key)
		end
		sk.atmo = { Color = base("Color"), Decay = base("Decay"), Haze = base("Haze"), Glare = base("Glare"),
			Density = base("Density") }
	end
	if piece then
		-- r08: the field dims through the world's lighting (the ribbons are LightInfluence 0, so their hue and white
		-- core stay full); the ColorCorrection grade only adds contrast
		sk.light = { Brightness = piece:Base("Lighting", "Brightness"), Ambient = piece:Base("Lighting", "Ambient"),
			OutdoorAmbient = piece:Base("Lighting", "OutdoorAmbient"), ColorShift_Top = piece:Base("Lighting", "ColorShift_Top") }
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
	if not sk.piece then
		return
	end
	local on = smooth(window(now, sk.startAt, sk.fullAt))
	local off = smooth(window(now, sk.untilAt - 0.8, sk.untilAt))
	local camera = Workspace.CurrentCamera
	local d = if camera then (camera.CFrame.Position - sk.center).Magnitude else 0
	local near = 1 - clamp01((d - 110) / 60)
	local amount = math.min(on, 1 - off) * near
	sk.amount = amount
	-- Maroon-brown field: the world darkens and warms toward maroon-brown; the Neon ribbons keep their pink and saffron.
	local a = sk.atmo
	sk.piece:Set({
		-- Studio r02: no desaturation (it paled the ribbons). r08: a ColorCorrection tint also dimmed the white core
		-- (the Q lost its bright value); the dim is now in Lighting, which the LightInfluence-0 ribbons ignore.
		ColorCorrection = { Saturation = 0.08 * amount, Contrast = 0.12 * amount },
		Lighting = sk.light and {
			Brightness = sk.light.Brightness * (1 - 0.75 * amount), -- full1: Reduced keeps the full dim (it costs nothing)
			Ambient = sk.light.Ambient:Lerp(Color3.fromRGB(58, 22, 30), amount),
			OutdoorAmbient = sk.light.OutdoorAmbient:Lerp(Color3.fromRGB(96, 44, 48), amount),
			ColorShift_Top = sk.light.ColorShift_Top:Lerp(Color3.fromRGB(150, 60, 70), amount),
		} or nil,
		Atmosphere = a and {
			Color = a.Color:Lerp(Color3.fromRGB(122, 72, 64), amount),
			Decay = a.Decay:Lerp(Color3.fromRGB(72, 30, 38), amount),
			Haze = a.Haze + (1.8 - a.Haze) * amount,
			Glare = a.Glare + (0 - a.Glare) * amount,
			Density = a.Density + (math.max(a.Density, 0.32) - a.Density) * amount,
		} or nil,
	})
end
-- Q · Sun circuit (CAGE, D-L at the target). Timeline in the PROGRESS Decisions: from wind-up + 0.1 to + 1.6 a white-hot
-- head draws a rollercoaster ribbon over the target, in a frame facing the follow camera: an entry rise from the
-- caster's source, a vertical loop (radius 15, top 46) facing the camera, a corkscrew along an axis across the view, a
-- figure eight tilted back, and a dive to the centre. From + 1.5 to release the streak runs the whole circuit, each
-- span flaring white as it passes (the held peak: the whole circuit with the streak on it). At release the net pulls
-- tight: every span straightens into a chord across the disc at 28 (a star-net), then slices down to the floor in the
-- travel; NetSlice and a floor flash at contact. The field dims to maroon-brown (SkySetPiece) from + 0.3.
local Q_LOOP_R = 15 -- the loop's radius (centre 31: top 46, the Q minimum 45)
-- Return 1 (lead, 2 Dec 23:05): only one pink loop showed above the frame. The circuit is now a rollercoaster that
-- recedes over the field, each element as far out as its top needs to sit under the follow camera's frame top (solved
-- from the camera's pitch and field of view at acceptance): the corkscrew across the view nearest (top 21), the figure
-- eight behind it (top 37), the big vertical loop furthest (top 46), every element standing upright and facing the
-- camera so its loops read across. Thick ribbons (the far ones wider) with white cores and maroon haze.
local Q_WIDTH = 9.5 -- w01: 7 held cover 0.50 against the contact frame's 0.57
local Q_HEADROOM = 0.8 -- the share of the upper half-frame a top may use (the HUD health bar sits above)

local function bez(a, b, c, d, v)
	local u = 1 - v
	return a * (u * u * u) + b * (3 * u * u * v) + c * (3 * u * v * v) + d * (v * v * v)
end

function Moves.Q(st)
	local fp = st.footprint or {}
	local C = typeof(fp.origin) == "Vector3" and fp.origin or (st.origin or Vector3.zero)
	local radius = fp.radius or 30
	local reduced = st.quality == "Reduced"
	local w0 = st.windupAt
	local r0 = st.releaseAt
	local c0 = st.contactAt
	local camera = Workspace.CurrentCamera
	local camCF = camera and camera.CFrame
	local look = if camCF then unitFlat(C - camCF.Position, st.direction) else st.direction
	local side = rightOf(look)
	local camPos = if camCF then camCF.Position else C - look * 30 + UP * 12
	local zK, zE, zL = 0, 8, 16
	local function W(x, y, z)
		return C + side * x + UP * y + look * z
	end
	local S = sourcePoint(st) or (C - look * 30 + UP * 3)
	local function cork(v) -- the corkscrew: 1.5 turns about an axis across the view, 14 high, radius 7
		local phi = -math.pi / 2 + 3 * math.pi * v
		return W(-24 + 22 * v, 14 + 7 * math.sin(phi), zK + 7 * math.cos(phi))
	end
	local function eight(v) -- the figure eight, upright, facing the camera, centre 28, lobes 14 wide x 9 tall
		local q = v
		return W(10 + 14 * math.sin(2 * math.pi * q), 28 + 9 * math.sin(4 * math.pi * q), zE)
	end
	local loopC = W(-6, 16 + Q_LOOP_R, zL)
	-- full3/w10: the follow camera at acceptance is not yet the camera of the release (it settles), so the depths are
	-- solved again every frame until release from the live camera (pitch, field of view, position)
	local function solve()
		local cam = Workspace.CurrentCamera
		local cf = cam and cam.CFrame
		local cp = if cf then cf.Position else camPos
		local pitch = if cf then math.asin(math.clamp(cf.LookVector.Y, -1, 1)) else rad(-15)
		local halfV = rad((if cam then cam.FieldOfView else 70) / 2)
		local tanTop = math.tan(math.max(rad(8), pitch + math.atan(math.tan(halfV) * Q_HEADROOM)))
		local dC = (Vector3.new(C.X - cp.X, 0, C.Z - cp.Z)):Dot(look)
		-- how far beyond C an element must stand for a point `top` over the floor to sit under the frame top
		local function depthFor(top)
			return math.clamp((C.Y + top - cp.Y) / tanTop - dC, -6, 75)
		end
		zK = depthFor(23)
		zE = math.max(zK + 8, depthFor(39))
		zL = math.max(zE + 8, depthFor(48))
		loopC = W(-6, 16 + Q_LOOP_R, zL)
	end
	solve()
	local function loop(v) -- the big vertical loop, facing the camera, top 46
		local a = -math.pi / 2 + 2 * math.pi * v
		return loopC + side * math.cos(a) * Q_LOOP_R + UP * math.sin(a) * Q_LOOP_R
	end
	local function link(f0, f1)
		return function(v)
			local p0, p1 = f0(1), f1(0)
			local d0 = (f0(1) - f0(0.97)).Unit
			local d1 = (f1(0.03) - f1(0)).Unit
			local len = (p1 - p0).Magnitude
			return bez(p0, p0 + d0 * len * 0.4, p1 - d1 * len * 0.4, p1, v)
		end
	end
	local entry = function(v)
		local p1 = cork(0)
		return bez(S, S + UP * 12, p1 - side * 10 - look * 4, p1, v)
	end
	local exit = function(v)
		local p0 = loop(1)
		return bez(p0, p0 + side * 14, W(8, 6, zL * 0.4), W(0, 2, 0), v)
	end
	local pieces = {
		{ n = 1, hue = SAFFRON, core = false, fn = entry, width = 0.3 },
		{ n = if reduced then 4 else 6, hue = SAFFRON, core = true, fn = cork, width = 1.15 },
		{ n = 1, hue = SAFFRON, core = false, fn = link(cork, eight), width = 1 },
		{ n = if reduced then 4 else 6, hue = nil, core = true, haze = true, fn = eight, width = 1.15 },
		{ n = 1, hue = PINK, core = false, fn = link(eight, loop), width = 1.2 },
		{ n = if reduced then 4 else 6, hue = PINK, core = true, haze = true, fn = loop, width = 1.3 },
		{ n = 1, hue = PINK, core = false, fn = exit, width = 1.2 },
	}
	local spans = {}
	for _, piece in pieces do
		for k = 1, piece.n do
			table.insert(spans, { fn = piece.fn, v0 = (k - 1) / piece.n, v1 = k / piece.n, piece = piece })
		end
	end
	local total = 0
	local function measure()
		total = 0
		for _, s in spans do
			local len, prev = 0, s.fn(s.v0)
			for q = 1, 8 do
				local p = s.fn(s.v0 + (s.v1 - s.v0) * q / 8)
				len += (p - prev).Magnitude
				prev = p
			end
			s.s0, s.len = total, len
			total += len
		end
	end
	measure()
	local n = #spans
	local hazeCount = 0
	local rb = newRibbon(st, n, {
		width = Q_WIDTH,
		hue = function(i)
			local s = spans[i]
			return s.piece.hue or (if i % 2 == 0 then SAFFRON else PINK)
		end,
		core = function(i)
			return spans[i].piece.core -- Reduced keeps the lit edges (return 1: the circuit must read at Reduced)
		end,
		haze = function(i)
			if reduced or not spans[i].piece.haze then
				return false
			end
			hazeCount += 1
			return hazeCount <= 8
		end,
	})
	-- Where the circuit is at arc length s.
	local function pointAt(s)
		s = math.clamp(s, 0, total)
		for _, sp in spans do
			if s <= sp.s0 + sp.len + 1e-4 then
				local f = if sp.len > 1e-4 then (s - sp.s0) / sp.len else 1
				return sp.fn(sp.v0 + (sp.v1 - sp.v0) * f)
			end
		end
		local last = spans[n]
		return last.fn(last.v1)
	end
	acquireSky(st, C + UP * 20)
	-- Soft-hero retrofit (G08): the white-hot head is an orb (SphereShell body and core, a pink charge glow that follows
	-- it); the Neon ball stays as the fallback when the helper or pool is missing.
	local headOrb = nil
	if Orb and Orb.Ready and Orb.Ready() then
		local ok, res = pcall(function()
			st.orbs = st.orbs or Orb.New({ castId = st.castId, quality = st.quality, speciesId = KIT_ID, colour = WHITE, core = WHITE,
				tint = T_PINK, onError = noteError })
			return Orb.Add(st.orbs, { size = 4.2, core = 0.6, coreOff = 0.15, glow = 3.4, life = 6, hero = true })
		end)
		headOrb = if ok then res else nil
	end
	local headBall = if headOrb then nil else own(st, "Ball", WHITE, Enum.Material.Neon, Vector3.one * 3)
	local light = castLight(st, PINK, 50)
	-- return 1: the circuit is whole by + 1.35 and the net waits until release + 0.04, so the held frame at release
	-- shows the whole circuit with the streak on it
	local drawFrom, drawTo = w0 + 0.1, w0 + 1.35
	local streakFrom = w0 + 1.35
	local streakTo = r0 + 0.04
	local hideFrom = w0 + 1.35
	st.perform = function(t, motion)
		local sit = smooth(window(t, w0, w0 + 0.25)) * (1 - smooth(window(t, hideFrom - 0.1, hideFrom)))
		pose(motion, "spine", rot(38, 0, 0), sit)
		lift(motion, 0.8, sit)
		pose(motion, "hindL", rot(-30, 0, 0), sit)
		pose(motion, "hindR", rot(-30, 0, 0), sit)
		local draw = math.sin((t - w0) * 6)
		pose(motion, "foreR", rot(60 + 25 * draw, -15, 0), sit)
		pose(motion, "foreL", rot(45 - 25 * draw, 15, 0), sit)
		ears(motion, 18, 8 * draw, sit)
		pose(motion, "head", rot(22, 18 * draw, 0), sit)
		pose(motion, "tail", rot(35, 20 * draw, 0), sit)
		local spring = smooth(window(t, hideFrom - 0.12, hideFrom))
		pose(motion, "spine", rot(-20, 0, 0), spring)
		spread(motion, 10, 70, spring)
		motion.hidden = motion.hidden or (t > hideFrom and t < r0 + 0.2)
		local landK = smooth(window(t, r0 + 0.2, r0 + 0.3)) * (1 - smooth(window(t, r0 + 0.5, st.tailUntil)))
		lift(motion, -1, landK)
		pose(motion, "spine", rot(-14, 0, 0), landK)
	end
	local loops, released, contacted = {}, false, false
	addLayer(st, function(t)
		if t < r0 then
			solve()
			measure()
		end
		local sDraw = total * smooth(window(t, drawFrom, drawTo))
		local sStreak = if t >= streakFrom then total * window(t, streakFrom, streakTo) else -1
		local netK = smooth(window(t, r0 + 0.04, r0 + 0.11))
		local drop = smooth(window(t, r0 + 0.1, c0 + 0.02))
		local fade = window(t, c0, c0 + 0.45) -- w02: the contact frame out-covered the whole circuit
		local P = {}
		local peak = 0
		for i = 0, n do
			local s = if i == 0 then 0 else spans[i].s0 + spans[i].len
			local p = pointAt(math.min(s, sDraw))
			if netK > 0 then
				-- Studio r03: the full star-net over C put the camera inside the net; its chords now span the far arc
				-- and the sides only (+-105 deg from the look direction), 20 high
				local a = rad(-75 + 150 * ((i * 0.618) % 1)) -- w11: +-105 brought pale chords beside the camera
				local q = C + (look * math.cos(a) + side * math.sin(a)) * radius + UP * (20 * (1 - drop) + 0.4 * drop)
				p = p:Lerp(q, netK)
			end
			P[i] = p
			peak = math.max(peak, p.Y - C.Y)
		end
		setRibbon(rb, P, {
			alpha = function(i)
				local sp = spans[i]
				local drawn = if sDraw >= sp.s0 then 1 else 0
				return drawn * (1 - fade)
			end,
			curve = 1 - netK,
			floorY = st.floorY,
			twist = function(i)
				return math.sin(i * 0.9 + t * 1.5) * 0.5
			end,
			hot = function(i)
				local sp = spans[i]
				local mid = sp.s0 + sp.len * 0.5
				local streakHot = if sStreak >= 0 then math.exp(-((mid - sStreak) / 28) ^ 2) + (if mid < sStreak then 0.18 else 0) else 0
				return math.min(1, streakHot + 0.85 * netK * (1 - drop) + 0.25 * drop * (1 - fade))
			end,
			width = Q_WIDTH * (1 - 0.7 * netK) * (1 - 0.5 * drop), -- w03/w11: pulled tight the ribbons thin to cords (the net); wide pale chords out-covered the circuit
			taper = function(i)
				local wk = spans[i].piece.width
				if i == 1 and netK <= 0 then
					return 0.12, 0.3 -- full3: the entry rise passed the camera as a wide pink band; it stays a thin thread
				end
				return wk, wk
			end,
		})
		stamp(st, "circuit", peak * (if sDraw > 0 then 1 else 0) * (1 - fade))
		-- The head: drawing, then the streak; gone when the net closes.
		local headPos = if sStreak >= 0 then pointAt(sStreak) else pointAt(sDraw)
		if headOrb then
			if t >= drawFrom and t < streakTo then
				Orb.Place(headOrb, headPos, if sStreak >= 0 then 4.2 else 3, 1)
			else
				Orb.Hide(headOrb)
			end
		end
		if headBall then
			local on = (t >= drawFrom and t < streakTo)
			headBall.Size = Vector3.one * (if sStreak >= 0 then 4.2 else 3)
			headBall.CFrame = CFrame.new(headPos)
			headBall.Transparency = if on then 0 else 1
		end
		if t >= drawFrom and #loops == 0 then
			local h = sburst(st, "CircuitStreak", { at = function()
				local sn = if (st.t or t) >= streakFrom then total * window(st.t or t, streakFrom, streakTo) else total * smooth(window(st.t or t, drawFrom, drawTo))
				return cameraFacing(pointAt(sn))
			end, size = 16, loopFor = math.max(0.3, r0 - t), color = T_PINK })
			if h then
				table.insert(loops, h)
			end
			cue("SunCircuitDraw", st, headPos)
		end
		if not reduced and t >= drawFrom and t < r0 and (st.lastSpark or 0) < t - 0.12 then
			st.lastSpark = t
			sparks(st, headPos, 14, 0.5, if sStreak >= 0 then T_SAFF else T_PINK)
		end
		-- r09: a 50-stud pink light on the olive field lit an orange floor disc (a bright floor wash); the circuit is
		-- self-lit (LightInfluence 0), so the light stays off
		moveLight(light, C + UP * 30, 0)
		if not released and t >= r0 then
			released = true
			cue("SunCircuitNet", st, C + UP * 28)
			flare(st, C + UP * 28, 40, 0.5, T_PINK)
		end
		if not contacted and t >= c0 then
			contacted = true
			cue("SunCircuitSlice", st, C)
			-- t02 bake: the slashes end and the splash sits 0.19 of the cell under its centre, so the anchor rides
			-- 0.19 x 2 x size above the floor and the splash lands on it
			sburst(st, "NetSlice", { at = cameraFacing(C + UP * 15.5), size = 40, lifetime = 1.0, color = T_PINK })
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(C + UP * 0.3), size = radius * 1.6, lifetime = 0.8, color = T_FLOOR })
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(C + UP * 0.3), size = radius * 1.2, lifetime = 0.9, color = T_FLOOR })
		end
		return t < st.tailUntil
	end)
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
	st.ribbon = ribbonOf(st)
	local move = Moves[st.slot]
	if move then
		local ok, err = pcall(move, st)
		if not ok then
			noteError(err)
			warn("[L15] " .. tostring(err))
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
		if next(laid) then
			clearLaid()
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
		L15.Stats.poseMicros += us
		L15.Stats.poseFrames += 1
		L15.Stats.poseMaxMicros = math.max(L15.Stats.poseMaxMicros, us)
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
	if not L15.frozen then
		local ok, err = pcall(stepSky, now)
		if not ok then
			noteError(err)
		end
		-- The laid ribbons and the speed streak run on the server clock (a gate freeze holds them too).
		ok, err = pcall(stepLaid, now)
		if not ok then
			noteError(err)
		end
		ok, err = pcall(stepRunners, now)
		if not ok then
			noteError(err)
		end
	end
end

-- Studio: the live laid ribbons (id, plantedAt, expiresAt, cut).
function L15.Laid()
	local out = {}
	for id, e in laid do
		table.insert(out, { id = id, plantedAt = e.plantedAt, expiresAt = e.expiresAt, cutAt = e.cutAt, quality = e.quality })
	end
	return { live = out, stats = laidStats }
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function L15.Start()
	if started then
		return
	end
	started = true
	L15.connections = {}
	RunService:BindToRenderStep("L15SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
		local t0 = os.clock()
		local ok, err = pcall(step)
		if L15.CapBones then
			pcall(L15.CapBones)
		end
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
		if not remote or L15.stopped then
			return
		end
		L15.connections[#L15.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
			-- The Ribbons hook's own beats (laid ribbons and their cuts) outlive their casts.
			if kind == "CastPulse" and type(payload) == "table" and payload.kitId == KIT_ID
				and (payload.beat == "ribbon" or payload.beat == "ribbonCut") then
				local okPulse, errPulse = pcall(onRibbonPulse, payload)
				if not okPulse then
					noteError(errPulse)
				end
			end
			local ok, err = pcall(onEvent, kind, payload)
			if not ok then
				stats.errors += 1
				stats.lastError = tostring(err)
			end
		end)
	end)
	-- Stop (Studio hot reload) disconnects every connection: this one also clears the laid ribbons and streaks.
	table.insert(L15.connections, {
		Disconnect = function()
			clearLaid()
			for _, p in Players:GetPlayers() do
				local r = runners[p.UserId]
				if r then
					r.beam:Destroy()
					r.a0:Destroy()
					r.a1:Destroy()
					stopFlip(r.loop)
					runners[p.UserId] = nil
				end
			end
		end,
	})
	-- Warm the sheets this kit plays (sheets requested while the switch is off are warmed when it turns on, v236).
	if Flip and Flip.Preload then
		local list = { { "Energy", "SparkShower" }, { "Impact", "SpeedCone" }, { "Impact", "ShockRingGround" },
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
function L15.Debug()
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
	return { stats = stats, pose = L15.Stats, live = live, sky = ashSky ~= nil,
		species = Species ~= nil, speciesEffects = Species and (function()
			local out = {}
			for k in Species do
				table.insert(out, k)
			end
			return out
		end)() or nil }
end

-- Studio capture helper: wait for the next L15 cast of `slot` (optionally `kind` "avatar"/"pet"), then freeze the
-- Cast Director clock (which also holds these layers) at st[field] + offset. Returns the cast's clocks.
function L15.WaitFreeze(slot, field, offset, kind, timeout)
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
		L15.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

function L15.FreezeAt(castId, field, offset)
	local st = casts[castId]
	if not IS_STUDIO or not st then
		return { error = "no cast" }
	end
	if Director and Director.Thaw then
		Director.Thaw()
	end
	L15.frozen = false
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	local deadline = os.clock() + 10
	while clockOf(castId) < target and os.clock() < deadline do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		L15.frozen = true
	end
	return { castId = castId, frozenAt = clockOf(castId) - st.windupAt }
end

function L15.Thaw()
	L15.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy (bindings, listeners, live casts, the ash sky, hidden bodies) and require a fresh clone.
function L15.Stop()
	L15.stopped = true
	RunService:UnbindFromRenderStep("L15SpeciesLayers")
	for _, c in L15.connections or {} do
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

function L15.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	L15.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("L15StudioBridge")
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

function L15.LayerLog(castId)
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
function L15.Probe(effect, at, size)
	if not IS_STUDIO or not Flip then
		return nil
	end
	local ok, h = pcall(Flip.Burst, LIB, effect or "SunFlare", { at = CFrame.new(at or Vector3.new(10, 10, 340)), size = size or 40, castId = "l15probe",
		quality = "Full", speciesId = KIT_ID, color = TINT, loopFor = 3 })
	return { ok = ok, handle = ok and h ~= nil, err = (not ok) and tostring(h) or nil, budget = Flip.Budget and Flip.Budget("l15probe") }
end

-- Studio bench: re-pose cost of n L15 atlas bodies with a full cast pose (the re-pose is per L15 body only).
function L15.Bench(n, frames)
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
			pose(motion, "foreR", rot(70, 10, 0), 1)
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

L15.Moves = Moves

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("L15StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "L15StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = L15[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

L15.Start()

return L15
