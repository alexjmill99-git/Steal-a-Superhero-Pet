--!nonstrict
-- F01 Razorlynx species layers for the pet ability overhaul (Phase 4 batch 5, claude-ability-f01-1203).
--
-- Kit: Shared.Pets.AbilityKits.F01 (roster-1 "F01 Razorlynx": feral claws and fast healing, Tier 4, Rapid). This module
-- draws what is specific to the species on top of the Cast Director's shared spectacle stack: claw triplets (three
-- parallel silver cuts with a crimson edge, ClawCut3 from VfxMeshPool) for the flurry and its X finisher; the pounce's
-- crown of twelve silver talons over a star of twelve oxblood claw trenches; the lunge's two cut lines that stand up as
-- slash curtains; the tilted red-silver buzz saw of the whirl; and the Berserker barrage set piece (red eyes and a howl,
-- a crimson field edge built in world space, dozens of slashes a second across the field at enemy height, four giant
-- crossing rakes 48 tall, the lynx landing crouched at the centre, every mark opening). Hook: abilityKit.hook.berserk
-- (server op "berserk"): below half health the claws glow crimson and the extra slashes the server appended are drawn
-- as new hot-crimson triplets over the move's footprint. Plain parts come from a small own pool, the Niagara layers play
-- through AbilityFlipbookPlayer (shared Energy/Impact bakes plus the species bakes in Shared.Vfx.F01RazorlynxNiagara,
-- registered as AbilityLibrary.Razorlynx), and the pet performance re-poses the AtlasPetRig lynx.
-- The avatar's body belongs to the universal cast clip (AvatarCastAnimator); F01 draws only hand-side claws there.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "F01". It listens to EchowingNet.CastFX itself; the Cast Director loads it
-- from controllers/AbilitySpecies. Plumbing from L08 (batch 4, S50 lineage) with S30's probe-plan law 11 (G16).
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at, tailUntil) on
-- CastDirector.Clock(castId), so hit-stop pauses these layers with the rest of the cast; casts end on the cast clock.
-- Ownership in motion: the paw/hand claw glow, the leap trail, the lunge streak and the buzz saw follow the caster every
-- frame; released slashes, trenches, talons, curtains, field slashes, rakes and gouges stay at their server positions.
--
-- Performance: keyed by anatomical channel through CHANNEL (channel -> atlas group), so a rebuilt rig is a map edit.
-- Studio entry: F01.Debug(), F01.WaitFreeze(...), F01.FreezeAt(...), F01.Thaw(), F01.LayerLog(), F01.Bench(n, frames),
-- F01.Stats (poseMicros / poseFrames / poseMaxMicros).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local F01 = {}

local KIT_ID = "F01"
local LIB = "Razorlynx" -- species Niagara library (F01RazorlynxNiagara, registered at module start)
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
local MeshKit = optional(Vfx, "MeshKit") -- soft-hero retrofit G08: kit meshes fitted to the old blocks
local Species = nil -- the species bakes (F01RazorlynxNiagara), registered as AbilityLibrary.Razorlynx
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("F01RazorlynxNiagara")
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
local SPECIES_EFFECTS = { "FlameLick", "AshSmoke", "FireBurst", "EggCrack" } -- F01 Niagara systems (take t01)

local casts = {} -- castId -> state
local stats = { accepted = 0, ignored = 0, frames = 0, errors = 0, lastError = nil, meshDenied = 0, ownDenied = 0, recent = {},
	law11Faded = 0, rebirths = 0 }
F01.Stats = { poseMicros = 0, poseFrames = 0, poseMaxMicros = 0 }
local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end
local started = false
-- ── Audio envelope hooks (no sounds yet; F01/deliver/audio-cues.md lists the cues) ──────────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function F01.SetAudioHook(fn)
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

-- Soft-hero retrofit (G08): fit a pooled kit mesh to the box an old Block filled (centre frame, size), so every
-- placement keeps its choreography. The mesh pivot is put where it sits in that box.
local function kitBox(h, name, cf, size, transparency)
	if not h then
		return
	end
	h:SetSize(size)
	local off = if MeshKit then MeshKit.PivotLocal(name, size) else Vector3.zero
	h:PivotTo(cf * CFrame.new(off))
	h:SetTransparency(transparency)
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

-- A species bake from the species library (F01RazorlynxNiagara). No shared stand-in: a layer without its sheet is left out.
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
		beamHolder.Name = "F01BeamAnchors"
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
	fxFolder = Workspace:FindFirstChild("F01Fx")
	if not fxFolder then
		fxFolder = Instance.new("Folder")
		fxFolder.Name = "F01Fx"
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
	p:SetAttribute("F01Shape", shape)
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
	local list = ownFree[p:GetAttribute("F01Shape") or "Block"]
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
	-- F01 Studio (lead note 18:50, L14 fix): test against the live warning floor when it is higher than the cast's own
	if liveWarningFloor and liveWarningFloor > floorY then
		floorY = liveWarningFloor
	end
	if bottomOf(part) >= floorY + LAW11_LOW then
		return 1
	end
	local cf, sz = part.CFrame, part.Size * 0.5
	local f = law11Factor(part.Position, floorY)
	if f >= 1 then
		-- F01 Studio (lead note 18:50, L14 fix): the long-axis ends too (a tilted spike reaches a warning with its tip)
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
F01.CHANNEL = CHANNEL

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

-- ── F01 palette and channel map (re-bound here: the keep part above declares the template's names) ────────────────
-- Kit palette: core cold claw white, saturated feral crimson (dark on the floor, J8), dark oxblood-black, complement
-- claw silver. HOT is the glowing crimson edge of every cut (Neon); BLOOD the gouge floor art (palette dark family).
local WHITE = Color3.fromRGB(244, 247, 255) -- kit core: cold claw white (white-hot cut cores)
local CRIMSON = Color3.fromRGB(168, 16, 36) -- kit saturated: feral crimson
local OXBLOOD = Color3.fromRGB(62, 12, 20) -- kit dark: oxblood-black haze and gouges (alpha blended); not near-black
local SILVER = Color3.fromRGB(192, 200, 214) -- kit complement: claw silver (the cut blades)
local HOT = Color3.fromRGB(255, 40, 60) -- the crimson edge of every cut, the red eyes, the berserk glow (Neon)
local BLOOD = Color3.fromRGB(96, 20, 30) -- gouges and trenches on the floor (dark, never a bright disc)
CORE, FLAME, ASH, GOLD, SCARLET, EMBER, ASH_LIGHT, BURN_DARK = WHITE, CRIMSON, OXBLOOD, SILVER, HOT, HOT, BLOOD, BLOOD
TINT = { emissive = CRIMSON, core = WHITE, dark = OXBLOOD }
TINT_GOLD = { emissive = SILVER, core = WHITE, dark = OXBLOOD }
TINT_SCARLET = { emissive = HOT, core = WHITE, dark = OXBLOOD }
TINT_FLOOR = { emissive = Color3.fromRGB(120, 22, 34), core = Color3.fromRGB(110, 40, 48), dark = OXBLOOD }
local TINT_HOT = TINT_SCARLET
SPECIES_EFFECTS = { "ClawSpark", "PounceBurst", "SawSpray", "FeralHaze", "HowlRoar", "MarkOpen" } -- F01 take t01

-- ── Cast performance: the AtlasPetRig lynx ─────────────────────────────────────────────────────────────────────
-- Same axes as the template: -Z forward, +X right; positive pitch raises the front of a group (a leg swings forward),
-- positive yaw turns it left, positive roll lifts its right side. motion.root re-poses the whole body about rootPivot.
-- Channel map (batch rule): performances are keyed by anatomical channel; a rebuilt rig only edits this table.
CHANNEL = table.freeze({
	spine = "Body", head = "Head", jaw = "FaceJaw", earL = "EarL", earR = "EarR", tail = "Tail",
	foreL = "ForeL", foreR = "ForeR", hindL = "HindL", hindR = "HindR",
	emitter = "Emitter", emitterL = "EmitterL", emitterR = "EmitterR",
})
F01.CHANNEL = CHANNEL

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

-- A whole-body turn (yaw, degrees, about the model's vertical through its pivot) or rear (pitch, degrees).
local function turnBody(motion, pitch, yaw, w)
	if w > 0.001 then
		motion.root = (motion.root or CFrame.identity) * CFrame.identity:Lerp(rot(pitch, yaw, 0), math.min(w, 1.5))
	end
end

-- Claws out: both forelegs reach forward (pitch) and splay outward (roll), ears pinned back. w = 0..1.
local function spread(motion, reach, splay, w)
	pose(motion, "foreR", rot(reach, 0, -splay), w)
	pose(motion, "foreL", rot(reach, 0, splay), w)
	pose(motion, "earR", rot(-30, 0, -20), w)
	pose(motion, "earL", rot(-30, 0, 20), w)
end

-- Crouch: the hind legs load, the spine dips, the tail drops; the body sinks `dy` studs.
local function crouch(motion, w, dy)
	pose(motion, "hindL", rot(-30, 0, 0), w)
	pose(motion, "hindR", rot(-30, 0, 0), w)
	pose(motion, "spine", rot(-10, 0, 0), w)
	pose(motion, "tail", rot(-15, 0, 0), w)
	lift(motion, -(dy or 0.9), w)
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
-- Berserker (abilityKit.hook.berserk from the server op): active below half health; slashes = the extra parts' times.
-- Read once at acceptance.
local function berserkOf(st)
	local hook = st.kit and st.kit.hook
	local b = type(hook) == "table" and hook.berserk or nil
	if type(b) ~= "table" or not b.active then
		return nil
	end
	return b
end

-- The cut colour: silver, pushed toward the hot crimson while berserk.
local function cutColor(st)
	return if st.berserk then SILVER:Lerp(HOT, 0.35) else SILVER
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

local function newTriplet(st, opts)
	opts = opts or {}
	local reduced = st.quality == "Reduced"
	local t = { scale = opts.scale or 1 }
	if not reduced and opts.haze ~= false then
		t.haze = mesh(st, "ClawCut3", { material = Enum.Material.Glass, color = OXBLOOD, outline = false, transparency = 0.45, size = CLAW, cframe = PARK })
	end
	t.edge = mesh(st, "ClawCut3", { material = NEON, color = opts.edge or HOT, outline = false, size = CLAW, cframe = PARK })
	t.body = mesh(st, "ClawCut3", { material = NEON, color = opts.body or cutColor(st), outline = false, size = CLAW, cframe = PARK })
	if opts.core ~= false and not (reduced and opts.coreReduced == false) then
		t.core = mesh(st, "ClawCut3", { material = NEON, color = opts.coreColor or WHITE, outline = false, size = CLAW, cframe = PARK })
	end
	return t
end

local function parkTriplet(t)
	for _, key in { "haze", "edge", "body", "core" } do
		local h = t and t[key]
		if h then
			h:SetTransparency(1)
			h:PivotTo(PARK)
		end
	end
end

-- Places a triplet at `pos` (its centre), `height` studs along the cuts, its face toward `face` (unit), rolled `roll`
-- degrees about the face. alpha 0..1 (1 = shown); edgeAlpha lets the crimson edge outlive the body.
local function setTriplet(t, pos, face, roll, height, alpha, edgeAlpha)
	if not t then
		return
	end
	if alpha <= 0.003 and (edgeAlpha or 0) <= 0.003 or height < 0.1 then
		parkTriplet(t)
		return
	end
	local cf = CFrame.lookAlong(pos, face) * CFrame.Angles(0, 0, rad(roll))
	local size = CLAW * height
	size = Vector3.new(size.X * (t.narrow or 1), size.Y, math.max(0.18, size.Z)) -- narrow: tall thin streaks (E)
	local function place(h, k, back, transparency)
		if h then
			h:SetSize(Vector3.new(size.X * k, size.Y * k, size.Z))
			h:PivotTo(cf * CFrame.new(0, 0, back))
			h:SetTransparency(transparency)
		end
	end
	local ea = edgeAlpha or alpha
	place(t.haze, 1.22, 0.35, 1 - 0.55 * math.max(alpha, ea))
	place(t.edge, 1.08, 0.12, 1 - ea)
	place(t.body, 1.0, 0, 1 - alpha)
	place(t.core, 0.84, -0.1, 1 - alpha)
end

local function clawSpark(st, pos, size, life, tint)
	return sburst(st, "ClawSpark", { at = cameraFacing(pos), size = size * 1.5, lifetime = life or 0.5, color = tint or TINT })
end

local function haze(st, pos, size, life)
	return sburst(st, "FeralHaze", { at = cameraFacing(pos), size = size, lifetime = life or 1.4, passes = { "dark" }, color = TINT })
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

-- A gouge on the floor: an oxblood slab with a hot crimson line in it (palette darks, no bright disc). Returns a setter
-- set(a, b, width, alpha, glow): from a to b (floor points), glow 0..1 widens and brightens the inner line.
local function newGouge(st, withLine)
	local slab = own(st, "Block", BLOOD, Enum.Material.SmoothPlastic, Vector3.one)
	local line = if withLine ~= false then own(st, "Block", HOT, NEON, Vector3.one) else nil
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
			slab.Transparency = 1 - 0.92 * alpha
		end
		if line then
			local g = glow or 0
			line.Size = Vector3.new(width * (0.22 + 0.3 * g), 0.2, len * 0.92)
			line.CFrame = cf * CFrame.new(0, 0.03, 0)
			line.Transparency = 1 - alpha * (0.55 + 0.45 * g)
		end
	end
end

-- A flat oxblood ring on the floor (RingTorus, alpha blended): no bright floor disc.
local function floorRing(st, center, r0, r1, t0, t1, material)
	local h = mesh(st, "RingTorus", { material = material or Enum.Material.Glass, color = OXBLOOD, outline = false, transparency = 0.35,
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
		h:PivotTo(CFrame.new(center + UP * 0.25))
		h:SetTransparency(0.35 + 0.65 * k ^ 1.4)
		if k >= 1 then
			free(st, h)
			return false
		end
		return true
	end
end

-- A paw (or the avatar's hand) socket: CastOriginR/L on the atlas lynx when present, else offsets on the body.
local function pawPoint(st, side)
	if st.kind == "pet" then
		local model = st.model or companionModel(st.userId)
		st.model = model
		-- The posed paw itself: the foreleg pivot carries the gait and the cast pose (Play check 2 Dec: CastOriginL/R sit
		-- on the root at the shoulder height, 1.4 studs above the paw, and do not follow the leg).
		local rig = model and rigOf(model)
		local g = rig and rig.byName[if side > 0 then CHANNEL.foreR else CHANNEL.foreL]
		if g and g.pivot then
			return (g.pivot.CFrame * CFrame.new(side * 0.39, -1.9, -1.55)).Position
		end
		local socket = model and findAttachment(model, if side > 0 then "CastOriginR" else "CastOriginL")
		if socket then
			return socket.WorldPosition
		end
		local root = model and model.PrimaryPart and model.PrimaryPart.CFrame
		if root then
			return (root * CFrame.new(side * 1.1, -0.9, -2.4)).Position
		end
		return nil
	end
	return sourcePoint(st)
end

-- The berserk claw glow: a hot crimson ball on each paw (or the hand) for the whole cast.
local function clawGlow(st)
	if not st.berserk then
		return
	end
	local balls = {}
	for i = 1, (if st.kind == "pet" then 2 else 1) do
		balls[i] = own(st, "Ball", HOT, NEON, Vector3.one)
	end
	addLayer(st, function(t)
		local pulse = 0.5 + 0.5 * math.sin((t - st.windupAt) * 20)
		local fade = window(t, st.tailUntil - 0.3, st.tailUntil)
		for i, b in balls do
			local p = pawPoint(st, if i == 1 then 1 else -1)
			if b and p and not st.pawsHidden then
				b.Size = Vector3.one * (1.0 + 0.35 * pulse)
				b.CFrame = CFrame.new(p)
				b.Transparency = 0.15 + 0.85 * fade
			elseif b then
				b.Transparency = 1
			end
		end
		stamp(st, "berserkGlow", 1 - fade)
		return t < st.tailUntil
	end)
end

-- The extra slashes the server appended (op "berserk"): each a new hot-crimson triplet with silver edges over the
-- move's last footprint at its server time, rolled across the move's own cuts (not a replay of the move's hero).
local function berserkSlashes(st)
	local b = st.berserk
	if not b or type(b.slashes) ~= "table" or #b.slashes == 0 then
		return
	end
	local fps = b.footprints or {}
	local items = {}
	for i, s in b.slashes do
		local fp = fps[i] or {}
		local o = fp.origin or fp.center or fp.centre
		if typeof(o) ~= "Vector3" and type(o) == "table" then
			o = Vector3.new(o[1] or o.X or 0, o[2] or o.Y or 0, o[3] or o.Z or 0)
		end
		local origin = if typeof(o) == "Vector3" then o else (typeof(st.origin) == "Vector3" and st.origin or Vector3.zero)
		local d = st.direction
		local reach = 0
		if type(fp.length) == "number" then
			reach = fp.length * 0.5
		elseif type(fp.radius) == "number" and (fp.kind == "fan" or fp.angle) then
			reach = fp.radius * 0.45
		end
		local size = math.clamp((fp.radius or (fp.width or 16)) * 0.55, 10, 22)
		items[i] = { at = s.at, pos = origin + d * reach + UP * (size * 0.5 + 0.5), size = size,
			trip = newTriplet(st, { body = HOT, edge = SILVER, coreColor = WHITE, haze = false, coreReduced = false }),
			roll = (if i % 2 == 0 then 1 else -1) * (55 + 20 * hash(i * 3.3)), fired = false }
	end
	addLayer(st, function(t)
		local alive = false
		for i, it in items do
			local k = window(t, it.at - 0.04, it.at + 0.02)
			local fade = window(t, it.at + 0.12, it.at + 0.45)
			local shown = k * (1 - fade)
			local face = toCamera(it.pos, -st.direction)
			setTriplet(it.trip, it.pos, face, it.roll, it.size * (0.6 + 0.4 * k), shown, math.min(1, shown * 1.2))
			stamp(st, "berserkSlash", it.size * shown)
			if t >= it.at and not it.fired then
				it.fired = true
				clawSpark(st, it.pos, it.size * 1.6, 0.45, TINT_HOT)
				cue("BerserkSlash", st, it.pos)
			end
			if t < it.at + 0.5 then
				alive = true
			end
		end
		return alive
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

-- ── Skinned plan rig (rebuilt F01: Bones on one MeshPart, no Articulation) ─────────────────────────
-- Same path as AbilitySpecies/L07 (S13 / L06 bone path): the motion table the performances write (keyed by CHANNEL's
-- group names) drives the rig's Bones in the model-pivot basis. A do-block keeps the module's top-level locals low.
do
local ROOT_BONES = { "Root", "Body" }
local BONE_MAP = {
	spine = { { "Body", 1 } },
	head = { { "Head", 1 } },
	earL = { { "EarL", 0.8 } },
	earR = { { "EarR", 0.8 } },
	tail = { { "TailBase", 1 } },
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
	local species = model:GetAttribute("SpeciesId") or "F01"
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
	F01.BoneRig = rig -- Studio check: F01.BoneRig.map / .swap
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


-- A low floor front across a fan (CrescentThin in palette darks): it covers the fan at the first damaging frame
-- (law 10) and reads as the paw's scrape, never as a bright disc.
local function fanFront(st, origin, dir, radius, half, from, to)
	-- full1/edge2/edge3 law 10: a CrescentThin overshot the fan by 6.7-11.6 studs wherever it was placed, so the front is
	-- an arc of thin oxblood segments drawn inside the fan (radius 0.92 x r, 0.9 x the half angle).
	local n = if st.quality == "Reduced" then 5 else 9
	local segs = {}
	for i = 1, n do
		segs[i] = own(st, "Block", BLOOD, Enum.Material.SmoothPlastic, Vector3.one)
	end
	local yaw0 = math.atan2(dir.X, dir.Z)
	return function(t)
		local fk = if t < from then 0 else window(t, from, to)
		local alpha = if t < from then 0 else 1 - window(t, to + 0.1, to + 0.3)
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
					seg.Size = Vector3.new(1.1, 0.06, chord)
					seg.CFrame = CFrame.lookAlong(origin + radial * (r - 0.55) + UP * 0.12, radial:Cross(UP))
					seg.Transparency = 1 - 0.85 * alpha
				end
			end
		end
		stamp(st, "front", r * (1 - fk) * alpha)
	end
end

-- M1 · Claw flurry. Beats 1 and 2: one paw rakes a triplet 12 tall diagonally across the fan (right paw down-left,
-- left paw down-right). Beat 3: both paws, two flat triplets crossing low then high. Beat 4 (finisher): the lynx rears
-- and crosses both paws: an X of two triplets 16 tall with a white-hot cross flies down the short lane.
local function beatSlash(st, side, height)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local radius = fp.radius or 24
	local half = rad((fp.angle or 120) / 2)
	local r0 = st.releaseAt
	local s0 = r0 - 0.07 -- the cut starts before release so the front covers the fan at release (law 10)
	local trip = newTriplet(st)
	local front = fanFront(st, origin, dir, radius, half, s0, r0 + 0.02)
	local centre = origin + dir * (radius * 0.4) + UP * (height * 0.5 + 0.4)
	local roll = if side > 0 then 0 else 78 -- mirrored diagonal for the left paw
	local fired = false
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, r0, 0.1, 0.2)
		local paw = if side > 0 then "foreR" else "foreL"
		pose(motion, paw, rot(55, 0, side * -25), load)
		pose(motion, paw, rot(-25, side * 30, side * 15), strike)
		pose(motion, "spine", rot(-6, side * 14, 0), strike)
		pose(motion, "spine", rot(4, -side * 8, 0), load)
		pose(motion, "head", rot(-6, side * 12, 0), load + strike)
		pose(motion, "tail", rot(10, -side * 18, 0), strike)
		pose(motion, "earL", rot(-25, 0, 15), load + strike)
		pose(motion, "earR", rot(-25, 0, -15), load + strike)
	end
	addLayer(st, function(t)
		front(t)
		if t < s0 then
			stamp(st, "pawLoad", window(t, st.windupAt, s0))
			return true
		end
		local k = easeOut(window(t, s0, r0 + 0.03), 2)
		local fade = window(t, r0 + 0.1, st.tailUntil)
		-- The rake: the cut slides along its own diagonal as it is drawn (right paw: down and to the left).
		local slide = right * side * (2.5 - 5 * k) + UP * (1.5 - 3 * k) * 0.5
		local pos = centre + slide
		local face = (toCamera(pos, -dir) * 0.8 - right * side * 0.2).Unit
		setTriplet(trip, pos, face, roll, height * (0.45 + 0.55 * k), 1 - fade ^ 1.3, 1 - fade)
		stamp(st, "triplet", height * k * (1 - fade))
		if not fired and t >= r0 then
			fired = true
			cue("ClawSlash", st, pos)
			clawSpark(st, pos, height * 1.7, 0.45)
			burst(st, "Impact", "ImpactFlash", { at = cameraFacing(pos), size = 6, lifetime = 0.2, color = TINT })
		end
		return t < st.tailUntil
	end)
end

local function doubleSlash(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local parts = fp.parts or {}
	local items = {}
	for i = 1, 2 do
		local pfp = parts[i] or fp
		local at = partAt(st, i)
		local pd = (typeof(pfp.direction) == "Vector3" and unitFlat(pfp.direction, dir)) or dir
		local po = typeof(pfp.origin) == "Vector3" and pfp.origin or origin
		local radius = pfp.radius or 20
		items[i] = {
			at = at, trip = newTriplet(st),
			front = fanFront(st, po, pd, radius, rad((pfp.angle or 120) / 2), at - 0.08, at + 0.01),
			pos = po + pd * (radius * 0.4) + UP * (if i == 1 then 4.6 else 8.4),
			side = if i == 1 then 1 else -1, fired = false,
		}
	end
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, items[1].at - 0.05))
		local s1 = smooth(window(t, items[1].at - 0.06, items[1].at + 0.05)) * (1 - smooth(window(t, items[2].at, items[2].at + 0.1)))
		local s2 = smooth(window(t, items[2].at - 0.06, items[2].at + 0.05)) * (1 - smooth(window(t, items[2].at + 0.15, st.tailUntil)))
		crouch(motion, load * (1 - s2), 0.6)
		pose(motion, "foreR", rot(40, 0, -30), load * (1 - s1))
		pose(motion, "foreR", rot(10, 45, 10), s1)
		pose(motion, "foreL", rot(45, 0, 30), s1)
		pose(motion, "foreL", rot(10, -45, -10), s2)
		pose(motion, "spine", rot(0, 14, 0), s1)
		pose(motion, "spine", rot(0, -14, 0), s2)
		pose(motion, "head", rot(-8, 0, 0), load)
	end
	addLayer(st, function(t)
		local alive = false
		for i, it in items do
			it.front(t)
			local k = easeOut(window(t, it.at - 0.07, it.at + 0.03), 2)
			local fade = window(t, it.at + 0.12, st.tailUntil)
			local pos = it.pos + right * it.side * (3 - 6 * k)
			local face = toCamera(pos, -dir)
			-- flat triplets: the cuts run across the frame (roll near 90), the second crossing the first
			setTriplet(it.trip, pos, face, 90 + it.side * 18, 12 * (0.45 + 0.55 * k), if k > 0 then 1 - fade ^ 1.3 else 0, if k > 0 then 1 - fade else 0)
			stamp(st, "triplet" .. i, 12 * k * (1 - fade))
			if not it.fired and t >= it.at then
				it.fired = true
				cue("ClawSlash", st, pos)
				clawSpark(st, pos, 20, 0.45)
			end
			if t < st.tailUntil then
				alive = true
			end
		end
		return alive
	end)
end

local function finisherX(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local length = fp.length or 45
	local width = fp.width or 14
	local p1 = st.parts[1]
	local at = (type(p1) == "table" and p1.at) or st.contactAt
	local dur = math.max(0.1, sweepOf(st))
	local height = 27
	local pair = { newTriplet(st), newTriplet(st) }
	local cross = mesh(st, "CutX", { material = NEON, color = WHITE, outline = false, size = Vector3.one, cframe = PARK })
	local ground = mesh(st, "CrescentThick", { material = Enum.Material.SmoothPlastic, color = BLOOD, outline = false, size = Vector3.one, cframe = PARK })
	local light = castLight(st, HOT, 18)
	local landed = false
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.15, 0.3)
		-- rear up on the hind legs, both paws high, then cross them down through the X
		turnBody(motion, 22, 0, load + strike * 0.6)
		lift(motion, 1.2, load + strike * 0.5)
		pose(motion, "foreR", rot(80, 0, -20), load)
		pose(motion, "foreL", rot(80, 0, 20), load)
		pose(motion, "foreR", rot(-20, 35, 25), strike)
		pose(motion, "foreL", rot(-20, -35, -25), strike)
		pose(motion, "head", rot(-15, 0, 0), strike)
		pose(motion, "tail", rot(25, 0, 0), load + strike)
		pose(motion, "jaw", rot(-20, 0, 0), strike)
	end
	addLayer(st, function(t)
		if t < st.releaseAt - 0.05 then
			stamp(st, "rearUp", window(t, st.windupAt, st.releaseAt))
			return true
		end
		local crossK = smooth(window(t, st.releaseAt - 0.05, at))
		local k = window(t, at, at + dur)
		local fade = window(t, at + dur, st.tailUntil)
		local along = 6 + (length * 0.7 - 6) * k ^ 1.8
		local centre = origin + dir * along + UP * (height * 0.5 + 0.3)
		local face = (-dir * 0.75 + toCamera(centre, -dir) * 0.25).Unit
		for i, tr in pair do
			local s = if i == 1 then 1 else -1
			local pos = centre + right * s * (width * 0.25) * (1 - crossK)
			setTriplet(tr, pos, face, s * 40, height * (0.6 + 0.4 * crossK), 1 - fade ^ 1.3, 1 - fade)
		end
		if cross then
			local cs = height * 0.55 * crossK * (1 - 0.5 * fade)
			cross:SetSize(Vector3.new(cs, cs, 0.3))
			cross:PivotTo(CFrame.lookAlong(centre - face * 0.3, face))
			cross:SetTransparency(if crossK < 0.6 then 1 else math.min(1, fade * 1.6))
		end
		stamp(st, "clawX", height * crossK * (1 - fade))
		if ground then
			ground:SetSize(Vector3.new(1, 0.04, 0.45) * width * 1.05)
			ground:PivotTo(CFrame.lookAlong(origin + dir * along + UP * 0.4, dir))
			ground:SetTransparency(if t < at then 1 else 0.1 + 0.9 * fade)
			stamp(st, "frontX", (1 - fade) * width)
		end
		moveLight(light, centre, 1.5 * crossK * (1 - fade))
		if t >= at and not st.launched then
			st.launched = true
			cue("ClawX", st, centre)
			clawSpark(st, centre, 30, 0.55, TINT_HOT)
			burst(st, "Impact", "SpeedCone", { at = CFrame.lookAlong(origin + UP * 5, dir), size = 20, lifetime = 0.4, direction = dir })
		end
		if k >= 1 and not landed then
			landed = true
			haze(st, centre, 22, 1.0)
		end
		return t < st.tailUntil
	end)
end

function Moves.M1(st)
	if st.finisher or st.beat == 4 then
		finisherX(st)
	elseif st.beat == 3 then
		doubleSlash(st)
	elseif st.beat == 2 then
		beatSlash(st, -1, 15)
	else
		beatSlash(st, 1, 15)
	end
end

-- E · Feral pounce (LEAP 25, D-M at the landing). Return 1 (lead, 2 Dec 20:15): the kit's picture is a STAR of twelve
-- claw trenches radiating from the landing, lying on the floor (dark oxblood gouges with silver-lit lips raised 2-4
-- studs), and the height comes from the pounce itself: the lynx comes down claws first and three crimson claw streaks
-- 30 long (white-hot cores, silver edges) follow it down from the top of the leap and drive into the landing. Nothing
-- stands in the camera's arc: trenches pointing at the camera keep their floor gouge but lose their lips.
local E_STREAK = 30
local E_STREAK_ROLL = 12 -- ClawCut3 stands near vertical at roll 0 (L13's vertical rake); a slight lean (rw1: 39 lay too flat)

function Moves.E(st)
	local fp = st.footprint or {}
	local _, dir = frameOf(st)
	local center = typeof(fp.origin) == "Vector3" and fp.origin or (st.origin or Vector3.zero)
	local start = typeof(st.origin) == "Vector3" and st.origin or center
	local radius = fp.radius or 22
	local reduced = st.quality == "Reduced"
	local r0 = st.releaseAt
	local takeoff = r0 - 0.45
	local n = 12
	local toCam0 = towardCamera(center)
	local trenches = {}
	for i = 1, n do
		local az = (i - 1) / n * 2 * math.pi + math.atan2(dir.X, dir.Z) + math.pi / n
		local radial = Vector3.new(math.sin(az), 0, math.cos(az))
		local lipped = radial:Dot(toCam0) < math.cos(rad(48)) and (not reduced or i % 2 == 1)
		local tr = { set = newGouge(st, not reduced or i % 2 == 0), radial = radial, h = 2 + 2 * hash(i * 5.7), lips = {} }
		if lipped then
			for s = -1, 1, 2 do
				tr.lips[s] = {
					body = mesh(st, "SlabTorn", { material = Enum.Material.SmoothPlastic, color = BLOOD, outline = false, size = Vector3.one, cframe = PARK }),
					strip = if not reduced then mesh(st, "BeamCylinder", { material = NEON, color = SILVER, outline = false, size = Vector3.one, cframe = PARK }) else nil,
				}
			end
		end
		trenches[i] = tr
	end
	local streak = newTriplet(st, { body = CRIMSON, edge = SILVER, coreColor = WHITE, coreReduced = false })
	streak.narrow = 0.45 -- rw2: full width at 30 tall filled the top of the frame
	local trail = mesh(st, "StreakSheaf", { material = NEON, color = CRIMSON, outline = false, size = Vector3.one, cframe = PARK })
	local light = castLight(st, HOT, 14)
	local landed = false
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, takeoff))
		local air = smooth(window(t, takeoff, takeoff + 0.12)) * (1 - smooth(window(t, r0 - 0.08, r0)))
		local land = smooth(window(t, r0 - 0.08, r0 + 0.05)) * (1 - smooth(window(t, r0 + 0.35, st.tailUntil - 0.3)))
		crouch(motion, load * (1 - air), 1.1)
		pose(motion, "earL", rot(-35, 0, 20), load)
		pose(motion, "earR", rot(-35, 0, -20), load)
		-- airborne: claws first, forelegs reaching down and forward, hind legs trailing, nose down
		spread(motion, 75, 25, air)
		pose(motion, "hindL", rot(-55, 0, 0), air)
		pose(motion, "hindR", rot(-55, 0, 0), air)
		turnBody(motion, -14, 0, air)
		pose(motion, "tail", rot(25, 0, 0), air)
		-- landing claws first: forelegs drive down and out, spine arches, tail up, head down
		pose(motion, "foreR", rot(-25, 0, -35), land)
		pose(motion, "foreL", rot(-25, 0, 35), land)
		pose(motion, "spine", rot(-14, 0, 0), land)
		pose(motion, "tail", rot(35, 0, 0), land)
		pose(motion, "head", rot(-18, 0, 0), land)
		pose(motion, "jaw", rot(-25, 0, 0), land)
		lift(motion, -0.7, land)
	end
	addLayer(st, function(t)
		local root = casterRoot(st)
		-- The leap trail: a crimson streak sheaf behind the airborne body.
		if trail then
			if root and t >= takeoff and t < r0 + 0.05 then
				local k = window(t, takeoff, r0)
				local pos = root.Position - dir * 5 + UP * 0.6
				trail:SetSize(Vector3.new(4.5, 2.2, 13) * (0.6 + 0.4 * math.sin(math.pi * k)))
				trail:PivotTo(CFrame.lookAlong(pos, dir))
				trail:SetTransparency(0.15 + 0.85 * window(t, r0 - 0.05, r0 + 0.05))
				stamp(st, "leapTrail", 13)
			else
				hide(trail)
			end
		end
		if t >= takeoff and not st.sprung then
			st.sprung = true
			cue("PounceSpring", st, start)
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(start + UP * 0.3), size = 14, lifetime = 0.6, color = TINT })
		end
		-- The three claw streaks: above the body through the leap, following it down, then driven into the landing,
		-- standing a little past the lynx (away from the camera) so they never cover it.
		local toCam = towardCamera(center)
		if t >= takeoff then
			local rise = easeOut(window(t, takeoff, takeoff + 0.2), 2)
			local drive = smooth(window(t, r0 - 0.1, r0 + 0.02))
			local sink = window(t, r0 + 0.4, r0 + 1.0)
			local h = E_STREAK * (0.4 + 0.6 * rise) * (1 - 0.7 * sink)
			local bodyPos = (root and root.Position) or center
			local followPos = Vector3.new(bodyPos.X, bodyPos.Y, bodyPos.Z) + UP * (h * 0.5 + 0.8) - toCam * 1.5
			local landPos = center - toCam * 7 + UP * (h * 0.5 - 0.6 - 6 * sink)
			local pos = followPos:Lerp(landPos, drive)
			local alpha = rise * (1 - window(t, r0 + 0.7, r0 + 1.0))
			setTriplet(streak, pos, toCamera(pos, -dir), E_STREAK_ROLL, h, alpha, math.min(1, alpha * 1.2))
			stamp(st, "clawStreaks", h * alpha)
		end
		if t < r0 - 0.06 then
			stamp(st, "pounceLoad", window(t, st.windupAt, r0))
			return true
		end
		-- Trenches run out from the landing to the disc edge by the first damaging frame (law 10); their lips rise
		-- 2-4 studs beside each gouge, silver-lit along the top.
		local grow = easeOut(window(t, r0 - 0.06, math.max(st.contactAt or r0, r0) + 0.01), 2)
		local fade = window(t, st.tailUntil - 0.6, st.tailUntil)
		local glow = 1 - window(t, r0 + 0.2, r0 + 0.9)
		local width = 3.0
		for _, tr in trenches do
			local a = center + tr.radial * 2.2
			local b = center + tr.radial * (2.2 + (radius - 2.6) * grow)
			tr.set(a, b, width, 1 - fade, glow)
			local camSide = flat(toCam):Dot(tr.radial) > math.cos(rad(48))
			local len = (b - a).Magnitude
			local side = tr.radial:Cross(UP)
			for s, lip in tr.lips do
				local hh = tr.h * easeOut(window(t, r0 - 0.04, r0 + 0.12), 2) * (1 - 0.6 * fade)
				local mid = (a + b) * 0.5 + side * s * (width * 0.5 + 0.35)
				if camSide or len < 0.5 or hh < 0.05 or nearCamera(mid, 8) then
					hide(lip.body)
					hide(lip.strip)
				else
					-- The torn slab stands on edge along the gouge, its flat (-Z) face toward the camera; length x1.15 and
					-- height x1.06 cover its torn ends and notched crest (the S32 lip fit).
					local centre = mid + UP * (hh * 0.5)
					local along = if (side * s):Dot(toCam) > 0 then -tr.radial else tr.radial
					local scf = CFrame.fromMatrix(centre, along, UP)
					kitBox(lip.body, "SlabTorn", scf, Vector3.new(len * 1.15, hh * 1.06, 0.84), 0.05 + 0.95 * fade)
					kitBox(lip.strip, "BeamCylinder", CFrame.fromMatrix(centre + UP * (hh * 0.5 + 0.06), side, tr.radial),
						Vector3.new(0.53, len * 0.96, 0.53), 0.1 + 0.9 * fade)
				end
			end
		end
		stamp(st, "trenches", radius * grow * (1 - fade))
		moveLight(light, center + UP * 6, 1.0 * (1 - window(t, r0 + 0.2, r0 + 0.9)))
		if t >= r0 and not landed then
			landed = true
			cue("PounceLand", st, center)
			sburst(st, "PounceBurst", { at = CFrame.new(center + UP * 0.2), size = radius * 2 * 80 / 48, lifetime = 0.9, color = TINT })
			clawSpark(st, center + UP * 4, 34, 0.55, TINT_HOT)
			haze(st, center + UP * 6, 44, 1.6)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(center + UP * 0.3), size = radius * 2, lifetime = 0.6, color = TINT_FLOOR })
		end
		return t < st.tailUntil
	end)
	addLayer(st, floorRing(st, center, 4, radius * 0.95, r0, r0 + 0.8))
end

-- F · Lunge (RUSH, L-L, dash 90). A crouch, then a straight crimson blur down the lane with both claws out; two
-- parallel cut lines (silver with a hot edge) run beside it the whole way at claw height, and behind the blur each line
-- stands up as a row of slash curtains 14 tall that split open crimson over the tail. Curtains near the camera are culled.
function Moves.F(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local length = fp.length or 95
	local width = fp.width or 26
	local reduced = st.quality == "Reduced"
	local r0 = st.releaseAt
	local at = (type(st.parts[1]) == "table" and st.parts[1].at) or st.contactAt
	local dur = math.max(0.1, sweepOf(st))
	local lateral = width * 0.32
	local lines = {}
	for s = -1, 1, 2 do
		lines[s] = {
			body = mesh(st, "CutLine", { material = NEON, color = SILVER, outline = false, size = Vector3.one, cframe = PARK }),
			edge = mesh(st, "CutLine", { material = NEON, color = HOT, outline = false, size = Vector3.one, cframe = PARK }),
			mark = newGouge(st, false),
		}
	end
	local curtains = {}
	local per = if reduced then 3 else 5
	for s = -1, 1, 2 do
		for j = 1, per do
			table.insert(curtains, { side = s, along = (j - 0.4) / per * length, trip = newTriplet(st, { haze = false, coreReduced = false }),
				roll = s * (12 + 10 * hash(j * 2.3)), fired = false })
		end
	end
	local blur = mesh(st, "StreakSheaf", { material = NEON, color = CRIMSON, outline = false, size = Vector3.one, cframe = PARK })
	local claws = { newTriplet(st, { body = HOT, edge = SILVER, haze = false, core = false }), newTriplet(st, { body = HOT, edge = SILVER, haze = false, core = false }) }
	local lastSpark = 0
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, r0 - 0.04))
		local dash = smooth(window(t, r0 - 0.05, r0 + 0.02)) * (1 - smooth(window(t, at + dur, at + dur + 0.25)))
		crouch(motion, load * (1 - dash), 1.2)
		pose(motion, "foreR", rot(-20, 0, 0), load * (1 - dash))
		pose(motion, "foreL", rot(-20, 0, 0), load * (1 - dash))
		spread(motion, 80, 28, dash)
		pose(motion, "hindL", rot(-65, 0, 0), dash)
		pose(motion, "hindR", rot(-65, 0, 0), dash)
		pose(motion, "spine", rot(-4, 0, 0), dash)
		pose(motion, "tail", rot(12, 0, 0), dash)
		pose(motion, "head", rot(-8, 0, 0), dash)
		lift(motion, 0.6, dash)
	end
	addLayer(st, function(t)
		local root = casterRoot(st)
		local casterPos = (root and root.Position) or origin
		if t < r0 - 0.05 then
			stamp(st, "lungeLoad", window(t, st.windupAt, r0))
			return true
		end
		if not st.launched then
			st.launched = true
			cue("Lunge", st, origin)
			haze(st, origin + UP * 4, 24, 1.0)
			burst(st, "Impact", "SpeedCone", { at = CFrame.lookAlong(origin + UP * 3, dir), size = 22, lifetime = 0.4, direction = dir })
		end
		local k = window(t, at - 0.02, at + dur)
		local frontAlong = math.max(1, length * k)
		local fade = window(t, at + dur + 0.25, st.tailUntil)
		-- the two cut lines at claw height, from the lane start to the server sweep front
		for s, l in lines do
			local a = origin + right * s * lateral + UP * 1.3
			local mid = a + dir * (frontAlong * 0.5)
			local cf = CFrame.lookAlong(mid, dir) * CFrame.Angles(0, math.pi / 2, 0) -- CutLine runs along X
			if l.body then
				l.body:SetSize(Vector3.new(frontAlong, 0.9, 0.9))
				l.body:PivotTo(cf)
				l.body:SetTransparency(fade ^ 1.2)
			end
			if l.edge then
				l.edge:SetSize(Vector3.new(frontAlong * 1.01, 1.7, 1.7))
				l.edge:PivotTo(cf * CFrame.new(0, -0.15, 0))
				l.edge:SetTransparency(0.1 + 0.9 * fade)
			end
			l.mark(origin + right * s * lateral, origin + right * s * lateral + dir * frontAlong, 1.8, 1 - fade, 0)
		end
		stamp(st, "cutLines", frontAlong * (1 - fade))
		-- the blur and the claws out in front of the moving body
		local dashing = t < at + dur + 0.05
		if blur then
			if dashing then
				blur:SetSize(Vector3.new(7, 3.4, 22))
				blur:PivotTo(CFrame.lookAlong(casterPos - dir * 8 + UP * 0.8, dir))
				blur:SetTransparency(0.2)
			else
				hide(blur)
			end
		end
		for i, c in claws do
			local s = if i == 1 then 1 else -1
			local p = casterPos + dir * 2.5 + right * s * 1.6 + UP * 0.6
			setTriplet(c, p, toCamera(p, -dir), s * 30, 5.5, if dashing then 1 else 0)
		end
		if dashing and t - lastSpark > (if reduced then 0.1 else 0.05) then
			lastSpark = t
			clawSpark(st, casterPos + dir * 3 + UP * 2, 14, 0.35)
		end
		-- the curtains stand up behind the front and split open crimson
		local shown = 0
		for _, c in curtains do
			local base = origin + dir * c.along + right * c.side * lateral
			local passAt = at + dur * (c.along / length) + 0.04
			if t < passAt or nearCamera(base, 12) then
				parkTriplet(c.trip)
			else
				local rise = easeOut(window(t, passAt, passAt + 0.1), 2)
				local open = window(t, passAt + 0.15, passAt + 0.45)
				local h = 14 * rise
				local pos = base + UP * (h * 0.5 + 0.3)
				local face = toCamera(pos, -dir)
				setTriplet(c.trip, pos, face, c.roll, h * (1 + 0.1 * open), (1 - open * 0.75) * (1 - fade), 1 - fade ^ 1.5)
				shown += 1
				if not c.fired then
					c.fired = true
					if not reduced or c.side > 0 then
						clawSpark(st, pos, 22, 0.45)
					end
				end
			end
		end
		stamp(st, "curtains", if shown > 0 then 14 * (1 - fade) else 0)
		if t >= at + dur and not st.ended then
			st.ended = true
			cue("LungeEnd", st, origin + dir * length)
			clawSpark(st, origin + dir * length + UP * 5, 26, 0.55, TINT_HOT)
			haze(st, origin + dir * length + UP * 4, 26, 1.1)
		end
		return t < st.tailUntil
	end)
end

-- R · Whirling claws (SPIN, D-S, three bites). The lynx spins on the spot, claws out; around it a red-silver buzz saw
-- 32 across: a hot crimson rim with sixteen silver teeth (white-hot tips) raked forward, over an oxblood glass blade,
-- tilted 40 degrees toward the camera (its face reads; the near rim runs low at the floor), so it stands 20 tall. A
-- flat oxblood ring on the floor draws the disc edge. It spins up over the wind-up, bites three times and winds down.
local R_TILT = 30

function Moves.R(st)
	local origin, dir = frameOf(st)
	local fp = st.footprint or {}
	local parts = fp.parts or {}
	local radius = (parts[1] and parts[1].radius) or fp.radius or 16
	local center = typeof(parts[1] and parts[1].origin) == "Vector3" and parts[1].origin or origin
	local reduced = st.quality == "Reduced"
	local r0 = st.releaseAt
	local firstAt = partAt(st, 1)
	local lastAt = partAt(st, 3)
	local nTeeth = if reduced then 8 else 16
	local teeth = {}
	for i = 1, nTeeth do
		teeth[i] = {
			body = mesh(st, "SpikeSingle", { material = NEON, color = SILVER, outline = false, size = Vector3.one, cframe = PARK }),
			tip = if not reduced or i % 2 == 0 then mesh(st, "SpikeSingle", { material = NEON, color = WHITE, outline = false, size = Vector3.one, cframe = PARK }) else nil,
		}
	end
	-- The rim: thin hot segments (a RingTorus's fixed tube read as a fat donut at follow distance, gate3 cover 0.55).
	local nRim = if reduced then 16 else 28
	local rim = {}
	for i = 1, nRim do
		rim[i] = mesh(st, "BeamCylinder", { material = NEON, color = HOT, outline = false, size = Vector3.one, cframe = PARK })
	end
	-- No blade face: a glass disc 32 across at follow distance filled the frame (gate1/gate2, cover 0.65-0.73). The dark
	-- value is a small oxblood hub and the floor ring; the saw reads by its hot rim and silver teeth.
	local blade = mesh(st, "SpiralDisc", { material = Enum.Material.SmoothPlastic, color = OXBLOOD, outline = false, size = Vector3.one, cframe = PARK })
	local floor = mesh(st, "RingTorus", { material = Enum.Material.SmoothPlastic, color = BLOOD, outline = false, size = Vector3.one, cframe = PARK })
	local light = castLight(st, HOT, 22)
	local spray = nil
	local angle = 0
	local lastT = st.windupAt
	local bites = {}
	st.perform = function(t, motion)
		local spin = smooth(window(t, st.windupAt, r0)) * (1 - smooth(window(t, lastAt + 0.2, st.tailUntil - 0.2)))
		local rate = 720 * spin + 360 * smooth(window(t, r0, r0 + 0.1)) * (1 - smooth(window(t, lastAt, lastAt + 0.3)))
		st.rSpin = (st.rSpin or 0) + rate * math.max(0, t - (st.rLast or t))
		st.rLast = t
		turnBody(motion, 0, st.rSpin % 360, if spin > 0.01 then 1 else 0)
		spread(motion, 30, 70, spin)
		pose(motion, "tail", rot(5, 0, 0), spin)
		pose(motion, "head", rot(-12, 0, 0), spin)
		crouch(motion, spin * 0.6, 0.5)
	end
	addLayer(st, function(t)
		local dt = math.max(0, t - lastT)
		lastT = t
		local grow = easeOut(window(t, st.windupAt + 0.05, r0), 2)
		local wind = window(t, lastAt + 0.2, st.tailUntil - 0.15)
		local spinRate = (6 + 22 * grow) * (1 - 0.8 * wind) -- radians per second
		angle += spinRate * dt
		local r = math.max(2, radius * (0.25 + 0.75 * grow))
		local toCam = towardCamera(center)
		local n = (UP * math.cos(rad(R_TILT)) + toCam * math.sin(rad(R_TILT))).Unit
		local c = center + UP * (r * math.sin(rad(R_TILT)) + 0.8)
		local u0 = toCam:Cross(UP).Unit -- an in-plane axis (horizontal, across the view)
		local v0 = n:Cross(u0).Unit
		local alpha = 1 - window(t, st.tailUntil - 0.4, st.tailUntil)
		local planeCF = CFrame.fromMatrix(c, u0, n, -v0)
		local chord = 2 * r * math.sin(math.pi / nRim) * 1.08
		for i, seg in rim do
			if seg then
				local a = (i - 0.5) / nRim * 2 * math.pi + angle * 0.25
				local radial = u0 * math.cos(a) + v0 * math.sin(a)
				local tangent = n:Cross(radial).Unit
				kitBox(seg, "BeamCylinder", CFrame.fromMatrix(c + radial * (r - 0.5), radial, tangent), Vector3.new(1.2, chord, 0.73), 1 - alpha)
			end
		end
		if blade then
			blade:SetSize(Vector3.new(0.98314, 0.04433, 1) * 2 * r * 0.3)
			blade:PivotTo(planeCF * CFrame.Angles(0, angle, 0))
			blade:SetTransparency(1 - alpha)
		end
		for i, tooth in teeth do
			local a = angle + (i - 1) / nTeeth * 2 * math.pi
			local radial = (u0 * math.cos(a) + v0 * math.sin(a)).Unit
			local tangent = n:Cross(radial).Unit
			local dirT = (radial * 0.55 + tangent * 0.83).Unit -- raked forward along the spin
			local len = 6.2 * (0.4 + 0.6 * grow)
			local root = c + radial * (r - 0.6 - 0.62 * len) -- full1 law 10: tips end at the rim, not past it
			if tooth.body then
				tooth.body:SetSize(Vector3.new(0.14128 * 14, len, 0.16314 * 7))
				tooth.body:PivotTo(CFrame.fromMatrix(root, n:Cross(dirT), dirT, n))
				tooth.body:SetTransparency(1 - alpha)
			end
			if tooth.tip then
				tooth.tip:SetSize(Vector3.new(0.14128 * 8, len * 0.45, 0.16314 * 5))
				tooth.tip:PivotTo(CFrame.fromMatrix(root + dirT * len * 0.62, n:Cross(dirT), dirT, n))
				tooth.tip:SetTransparency(1 - alpha)
			end
		end
		stamp(st, "buzzSaw", 2 * r * math.sin(rad(R_TILT)) * alpha)
		if floor then
			local fr = radius * window(t, firstAt - 0.12, firstAt)
			if fr > 0.5 then
				floor:SetSize(Vector3.new(2 * fr, 0.3, 2 * fr))
				floor:PivotTo(CFrame.new(center + UP * 0.15))
				floor:SetTransparency(0.2 + 0.8 * window(t, lastAt + 0.3, st.tailUntil))
			else
				hide(floor)
			end
		end
		moveLight(light, c, 1.6 * grow * alpha)
		if not spray and t >= r0 - 0.1 then
			spray = sburst(st, "SawSpray", { at = CFrame.new(center + UP * 0.4), size = 2 * radius * 60 / 32, loopFor = math.max(0.3, lastAt + 0.3 - t), color = TINT })
		end
		for i = 1, 3 do
			local bAt = partAt(st, i)
			if t >= bAt and not bites[i] then
				bites[i] = true
				local p = c + u0 * radius * (if i == 2 then -0.7 else 0.7) + v0 * radius * 0.3
				cue("SawBite", st, p)
				clawSpark(st, p, 20, 0.4, if i == 3 then TINT_HOT else TINT)
				if i == 1 then
					burst(st, "Impact", "DustSkirt", { at = CFrame.new(center + UP * 0.3), size = radius * 2, lifetime = 0.7, color = TINT })
				end
				if i == 3 then
					haze(st, center + UP * 6, 40, 1.3)
				end
			end
		end
		return t < st.tailUntil
	end)
	addLayer(st, floorRing(st, center, 5, radius * 1.0, lastAt, lastAt + 0.8))
end

-- ── Q set piece: a crimson grade, one per client ─────────────────────────────────────────────────────────────
-- Through the shared SkySetPiece arbiter (b4sky, 2 Dec): it captures the base once for every overlapping sky cast and
-- restores it when the last one ends. Crimson lives in the slashes and the field edge (lead look), so the sky change is
-- a grade: a little darker, more contrast, a faint crimson tint and an oxblood atmosphere.
local SkySetPiece = optional(controllers, "SkySetPiece")
local ashSky = nil

local function acquireSky(st, center)
	if ashSky and not ashSky.done then
		if st.tailUntil > ashSky.untilAt then
			ashSky.untilAt = st.tailUntil
		end
		return ashSky
	end
	local sk = { center = center, startAt = st.windupAt + 0.25, fullAt = st.windupAt + 0.8, untilAt = st.tailUntil,
		reduced = st.quality == "Reduced" }
	local piece = SkySetPiece and SkySetPiece.Push("F01") or nil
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
	local near = 1 - clamp01((d - 110) / 60)
	local amount = math.min(on, 1 - off) * near
	sk.amount = amount
	-- Feral grade: a step darker with more contrast and a faint crimson tint; the oxblood atmosphere closes in. The
	-- crimson identity stays in the slashes and the field edge (lead look), so the sky never turns red.
	local a = sk.atmo
	sk.piece:Set({
		-- Return 1 (lead, 2 Dec 20:15): the field read yellow-orange (a red grade and red haze over the lime floor). The
		-- grade now only dims and desaturates; the oxblood dark is the world-space field tint in Moves.Q.
		ColorCorrection = { Saturation = -0.35 * amount, Brightness = (if sk.reduced then -0.06 else -0.12) * amount,
			Contrast = 0.1 * amount, TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(240, 236, 240), amount) },
		Atmosphere = a and {
			Color = a.Color:Lerp(Color3.fromRGB(70, 40, 46), amount),
			Decay = a.Decay:Lerp(Color3.fromRGB(40, 10, 16), amount),
			Haze = a.Haze + (1.2 - a.Haze) * amount,
			Glare = a.Glare + (0 - a.Glare) * amount,
			Density = a.Density + (math.max(a.Density, 0.3) - a.Density) * amount,
		} or nil,
	})
end

-- Q · Berserker barrage (BLINK 36, MULTI: four D-XL slash waves + the D-XL opening at the blink's end). Timeline in the
-- PROGRESS Decisions. Wind-up: the eyes go red (two hot crimson eyes on the head), it rears and howls (HowlRoar at the
-- jaw), the grade darkens and the field edge stands up crimson in world space (a hot crimson floor band at the D-XL
-- edge with oxblood haze curtains over it; the camera's arc culled). Release: it vanishes into the pack. Slash phase
-- (parts 1-4): silver claw triplets with crimson edges appear everywhere in the field at enemy height, dozens a second,
-- crossing and recrossing; each leaves an oxblood gouge with a crimson line; on every part a giant crimson rake 48 tall
-- (silver edges, white-hot core) tears diagonally across the far half of the field, alternating, so two cross at any
-- held frame. It lands in the centre on all fours, breathing hard. Part 5: every mark opens (gouges flare, the rakes
-- reopen as tall crimson rifts, MarkOpen bakes), then everything bleeds out over the tail.
local Q_RAKE = 48 -- studs: the giant rakes (Q 45+)
local Q_FAR = 24 -- studs: the rakes stand on the floor this far past the field centre (away from the camera, behind the pack)

-- The head's front on the atlas lynx (its eyes and jaw), from the Head group's posed pivot; falls back to the root.
local function headPoint(st)
	if st.kind ~= "pet" then
		local character = avatarParts(st.userId)
		local head = character and character:FindFirstChild("Head")
		return head and head.CFrame or nil
	end
	local model = st.model or companionModel(st.userId)
	st.model = model
	if not model or not model.PrimaryPart then
		return nil
	end
	local rig = rigOf(model)
	if rig then
		for _, g in rig.groups do
			if g.name == CHANNEL.head then
				return g.pivot.CFrame * CFrame.new(0, 0.3, -0.72)
			end
		end
	end
	return model.PrimaryPart.CFrame * CFrame.new(0, 1.4, -2.8)
end

-- Return 1 (lead, 2 Dec 20:15): the field read yellow-orange with no oxblood dark, and a few huge white-pink blades
-- above the pack carried the frame. Now: a dark oxblood field tint lies on the floor in world space (it dims the floor,
-- never brightens it; it steps aside while any enemy warning is in the field), crimson-edged silver claw triplets open
-- everywhere at once at 2-12 studs, in crossing pairs, and the held frame is "every mark opens": every gouge stands up
-- as a triplet at once with the lynx crouched at the centre. The 45+ comes from four silver rakes with crimson edges
-- that stand on the floor behind the pack (one per wave, briefly) and reopen with the marks.
local function blocksView(pos, center)
	-- True when a point sits in the corridor between the camera and the field centre (it would cover the caster).
	local camera = Workspace.CurrentCamera
	if not camera then
		return false
	end
	local c = camera.CFrame.Position
	local seg = flat(center - c)
	local len = seg.Magnitude
	if len < 1e-3 then
		return false
	end
	local d = flat(pos - c)
	local along = d:Dot(seg.Unit)
	local lateral = (d - seg.Unit * along).Magnitude
	return along > 0 and along < len + 3 and lateral < 5 + 0.15 * along
end

function Moves.Q(st)
	local fp = st.footprint or {}
	local partsFp = fp.parts or {}
	local p1 = partsFp[1] or {}
	local center = typeof(p1.origin) == "Vector3" and p1.origin or (typeof(fp.origin) == "Vector3" and fp.origin) or (st.origin or Vector3.zero)
	local fieldR = p1.radius or 40
	local reduced = st.quality == "Reduced"
	local w0, r0 = st.windupAt, st.releaseAt
	local at = {}
	for i = 1, 5 do
		at[i] = partAt(st, i)
	end
	local openAt = at[5]
	local landAt = at[4] + 0.22
	local slashFrom, slashTo = at[1] - 0.06, openAt - 0.04
	local sky = acquireSky(st, center)
	if sky and sky.fullAt < openAt then
		-- rw1: the grade (with the Director's release dim) made the early frames the darkest, so the held frame fell on
		-- the release; the grade now deepens over the whole slash phase and is deepest when every mark opens.
		sky.fullAt = openAt
		sky.startAt = math.max(sky.startAt, slashFrom) -- full4: the release frames still won; the grade starts with the slashes
	end
	local toCam = towardCamera(center)
	local across = Vector3.new(-toCam.Z, 0, toCam.X)

	-- Red eyes (pet) and the howl.
	local eyes = {}
	if st.kind == "pet" then
		for i = 1, 2 do
			eyes[i] = own(st, "Ball", HOT, NEON, Vector3.one)
		end
	end

	-- The field: an oxblood tint on the floor (alpha blended, dims the floor), a crimson band at the D-XL edge (the
	-- vignette) and oxblood haze curtains over it; the camera's arc stays open.
	-- The tint is tiled in two rings of sectors so a warning hides only the tiles it reaches (rw4: one disc vanished
	-- whole whenever any warning touched the field).
	local tiles = {}
	local split = fieldR * 0.5
	local outerR = fieldR * 0.97
	for _, ring in { { n = if reduced then 6 else 8, r0 = 0, r1 = split }, { n = if reduced then 10 else 14, r0 = split, r1 = outerR } } do
		for i = 1, ring.n do
			local a = (i - 0.5) / ring.n * 2 * math.pi
			local radial = Vector3.new(math.cos(a), 0, math.sin(a))
			local depth = ring.r1 - ring.r0
			local width = 2 * ring.r1 * math.sin(math.pi / ring.n) * 1.02
			local mid = center + radial * ((ring.r0 + ring.r1) * 0.5)
			local part = own(st, "Block", Color3.fromRGB(40, 8, 14), Enum.Material.SmoothPlastic, Vector3.one)
			if part then
				table.insert(tiles, { part = part, mid = mid, reach = math.sqrt((depth * 0.5) ^ 2 + (width * 0.5) ^ 2),
					size = Vector3.new(width, 0.05, depth), cf = CFrame.lookAlong(mid + UP * 0.05, radial) })
			end
		end
	end
	local band = mesh(st, "RingTorus", { material = NEON, color = CRIMSON, outline = false, size = Vector3.one, cframe = PARK })
	local curtains = {}
	local nCurtain = if reduced then 5 else 10
	for i = 1, nCurtain do
		local az = (i - 0.5) / nCurtain * 2 * math.pi
		local radial = Vector3.new(math.cos(az), 0, math.sin(az))
		if radial:Dot(toCam) < math.cos(rad(42)) then
			table.insert(curtains, radial)
		end
	end

	-- Field slashes: a pool of triplets reused round-robin; each leaves a gouge. Pairs cross (the second of a pair
	-- opens on the first, mirrored, 0.04 s later).
	local nSlash = if reduced then 20 else 30
	local rate = if reduced then 40 else 60 -- slashes per second ("dozens a second")
	local life = 0.5
	local pool = {}
	for i = 1, nSlash do
		pool[i] = newTriplet(st, { haze = false, coreReduced = false })
	end
	local nGouge = if reduced then 10 else 22
	local gouges = {}
	for i = 1, nGouge do
		gouges[i] = { set = newGouge(st), a = nil, b = nil, w = 1.6, born = 0, roll = 0, size = 8 }
	end
	local slashes = {}
	local count = math.floor((slashTo - slashFrom) * rate)
	for i = 1, count do
		local pair = math.floor((i - 1) / 2) + 1
		local second = i % 2 == 0
		local rr = fieldR * 0.9 * math.sqrt(0.04 + 0.96 * hash2(pair, 1))
		local az = hash2(pair, 2) * 2 * math.pi
		local pos = center + Vector3.new(math.cos(az), 0, math.sin(az)) * rr
		local size = 6 + 3 * hash2(pair, 3)
		local roll = 20 + 40 * hash2(pair, 5)
		slashes[i] = {
			t0 = slashFrom + (i - 1) / rate,
			pos = pos + UP * (2 + 1.5 * hash2(pair, 4) + size * 0.5) + (if second then across * 0.6 else Vector3.zero),
			floor = pos,
			size = size,
			roll = if second then 78 - roll else roll,
			yaw = (hash2(pair, 6) - 0.5) * 40,
			slot = (i - 1) % nSlash + 1,
			gouge = (pair - 1) % nGouge + 1,
			marked = second,
		}
	end

	-- The rakes: silver with crimson edges, standing on the floor behind the pack, one per wave, crossing.
	local rakes = {}
	for k = 1, 4 do
		local s = if k % 2 == 1 then -1 else 1
		rakes[k] = {
			at = at[k],
			trip = newTriplet(st, { body = SILVER, edge = HOT, core = false }),
			pos = center - toCam * Q_FAR + across * s * (8 + 4 * k) + UP * (Q_RAKE * 0.5 + 0.2),
			roll = s * (10 + 4 * k),
		}
	end
	if reduced then
		rakes[3].trip, rakes[4].trip = rakes[1].trip, rakes[2].trip
	end

	st.perform = function(t, motion)
		local rear = smooth(window(t, w0, w0 + 0.35)) * (1 - smooth(window(t, r0 - 0.1, r0)))
		local howl = smooth(window(t, w0 + 0.3, w0 + 0.5)) * (1 - smooth(window(t, r0 - 0.15, r0)))
		turnBody(motion, 14, 0, rear)
		lift(motion, 0.6, rear)
		pose(motion, "head", rot(38, 0, 0), howl)
		pose(motion, "jaw", rot(-38, 0, 0), howl)
		pose(motion, "earL", rot(-40, 0, 25), rear)
		pose(motion, "earR", rot(-40, 0, -25), rear)
		pose(motion, "foreR", rot(-10, 0, -12), rear)
		pose(motion, "foreL", rot(-10, 0, 12), rear)
		pose(motion, "tail", rot(30, 0, 0), rear)
		pose(motion, "spine", rot(8 * math.sin((t - w0) * 30), 0, 0), howl * 0.4) -- the howl shakes the body
		motion.hidden = motion.hidden or (t > r0 - 0.02 and t < landAt)
		if t >= landAt then
			-- landed in the centre on all fours, breathing hard
			local settle = smooth(window(t, landAt, landAt + 0.15))
			local breathe = math.sin((t - landAt) * 9)
			crouch(motion, settle, 1.0)
			spread(motion, -10, 25, settle)
			pose(motion, "spine", rot(4 * breathe, 0, 0), settle)
			pose(motion, "head", rot(-14 + 5 * breathe, 0, 0), settle)
			pose(motion, "jaw", rot(-18 - 8 * math.max(0, breathe), 0, 0), settle)
			lift(motion, 0.25 * breathe, settle)
		end
	end

	-- Wind-up: red eyes, the howl, the field tint and edge.
	addLayer(st, function(t)
		local head = headPoint(st)
		local eyeOn = smooth(window(t, w0 + 0.05, w0 + 0.25)) * (1 - window(t, r0 - 0.03, r0))
		for i, e in eyes do
			if e and head then
				local s = if i == 1 then 1 else -1
				e.Size = Vector3.one * (0.55 + 0.15 * math.sin((t - w0) * 24))
				e.CFrame = head * CFrame.new(s * 0.42, 0.05, -0.1)
				e.Transparency = 1 - eyeOn
			elseif e then
				e.Transparency = 1
			end
		end
		stamp(st, "redEyes", eyeOn)
		if t >= w0 + 0.3 and not st.howled then
			st.howled = true
			local p = (head and head.Position) or (casterRoot(st) or CFrame.new(st.origin or center)).Position
			cue("Howl", st, p)
			sburst(st, "HowlRoar", { at = cameraFacing(p + UP * 1.5), size = 46, lifetime = 1.0, color = TINT_HOT })
			burst(st, "Energy", "RingPulse", { at = cameraFacing(p + UP * 2), size = 18, lifetime = 0.5, color = TINT_HOT })
		end
		local edgeOn = smooth(window(t, w0 + 0.35, w0 + 0.9))
		local edgeOff = window(t, st.tailUntil - 0.7, st.tailUntil)
		-- light through the wind-up and release, deepest when every mark opens (the identity frame wins, J7)
		local deep = 0.1 + 0.82 * smooth(window(t, slashFrom + 0.2, openAt))
		local tintA = deep * edgeOn * (1 - edgeOff)
		for _, tile in tiles do
			-- Warnings win: a tile steps aside while a live warning reaches it.
			local clear = true
			if tintA > 0.003 then
				for _, w in liveWarnings do
					local o = w.Parent and w:GetAttribute("WarningOrigin")
					if typeof(o) == "Vector3" then
						local reach = (w:GetAttribute("WarningRadius") or 0) + (w:GetAttribute("WarningLength") or 0)
						if flat(o - tile.mid).Magnitude < tile.reach + reach + 1 then
							clear = false
							break
						end
					end
				end
			end
			tile.part.Size = tile.size
			tile.part.CFrame = tile.cf
			tile.part.Transparency = if clear then 1 - tintA else 1
		end
		stamp(st, "fieldTint", fieldR * tintA)
		if band then
			band:SetSize(Vector3.new(2 * fieldR, 1.2, 2 * fieldR))
			band:PivotTo(CFrame.new(center + UP * 0.2))
			band:SetTransparency(1 - 0.85 * edgeOn * (1 - edgeOff))
		end
		stamp(st, "fieldEdge", fieldR * edgeOn * (1 - edgeOff))
		if edgeOn > 0.05 and not st.curtained then
			st.curtained = true
			for _, radial in curtains do
				sburst(st, "FeralHaze", { at = cameraFacing(center + radial * fieldR + UP * 11), size = 34,
					loopFor = math.max(0.5, st.tailUntil - 0.6 - t), passes = { "dark" }, color = TINT })
			end
		end
		if t >= r0 and not st.vanished then
			st.vanished = true
			local p = (casterRoot(st) or CFrame.new(st.origin or center)).Position
			cue("Vanish", st, p)
			clawSpark(st, p + UP * 2, 18, 0.4, TINT_HOT)
			haze(st, p + UP * 3, 20, 0.9)
		end
		return t < st.tailUntil
	end)

	-- The slash field: dozens of crossing claw triplets a second at enemy height, each pair leaving a gouge; then
	-- every mark opens at once.
	addLayer(st, function(t)
		if t < slashFrom then
			return true
		end
		local open = smooth(window(t, openAt - 0.04, openAt + 0.06))
		local live = 0
		if t < openAt - 0.03 then
			for i, sl in slashes do
				local trip = pool[sl.slot]
				local age = t - sl.t0
				if age >= 0 and age < life then
					local nextT = slashes[i + nSlash] and slashes[i + nSlash].t0 or math.huge
					if t < nextT then
						local k = easeOut(clamp01(age / 0.05), 2)
						local fade = window(age, 0.3, life)
						if nearCamera(sl.pos, 12) or blocksView(sl.pos, center) then
							parkTriplet(trip)
						else
							local face = CFrame.Angles(0, rad(sl.yaw), 0):VectorToWorldSpace(toCamera(sl.pos, toCam))
							setTriplet(trip, sl.pos, face, sl.roll, sl.size * (0.5 + 0.5 * k), 1 - fade ^ 1.2, 1 - fade)
							live += 1
						end
						if not sl.sparked and age >= 0.03 and i % (if reduced then 6 else 4) == 0 then
							sl.sparked = true
							clawSpark(st, sl.pos, sl.size * 1.6, 0.4)
						end
					end
				end
				if age >= 0.12 and not sl.marked then
					sl.marked = true
					local g = gouges[sl.gouge]
					local yaw = rad(sl.roll * 2 + sl.yaw)
					local d = Vector3.new(math.cos(yaw), 0, math.sin(yaw))
					g.a = sl.floor - d * sl.size * 0.55
					g.b = sl.floor + d * sl.size * 0.55
					g.w = 1.2 + 0.8 * hash2(i, 7)
					g.born = t
					g.roll, g.size = sl.roll, sl.size
				end
			end
		else
			-- Every mark opens: each gouge stands up as a triplet over itself, the spare pool slots cross them.
			local hold = 1 - window(t, openAt + 0.55, openAt + 0.95)
			for j, trip in pool do
				local g = gouges[(j - 1) % nGouge + 1]
				local mirrored = j > nGouge
				if g and g.a and hold > 0.003 then
					local mid = (g.a + g.b) * 0.5
					local size = math.clamp(g.size * 1.5, 9, 13) * (0.6 + 0.4 * open)
					local pos = mid + UP * (2 + size * 0.5) + (if mirrored then across * 0.6 else Vector3.zero)
					if nearCamera(pos, 12) or blocksView(pos, center) then
						parkTriplet(trip)
					else
						setTriplet(trip, pos, toCamera(pos, toCam), if mirrored then 78 - g.roll else g.roll, size, open * hold, math.min(1, open * hold * 1.2))
						live += 1
					end
				else
					parkTriplet(trip)
				end
			end
		end
		stamp(st, "fieldSlashes", live)
		-- Gouges: open as marks, flare when every mark opens, bleed out over the tail.
		local bleed = window(t, openAt + 0.6, st.tailUntil)
		for _, g in gouges do
			if g.a then
				local born = clamp01((t - g.born) / 0.08)
				local a = born * (1 - bleed)
				local glow = 0.15 + 0.85 * open * (1 - window(t, openAt + 0.3, openAt + 1.1))
				g.set(g.a, g.a + (g.b - g.a) * (1 + 0.2 * open), g.w * (1 + 0.8 * open), a, glow)
			end
		end
		return t < st.tailUntil
	end)

	-- The rakes (one per wave, brief) and the opening.
	addLayer(st, function(t)
		local best = 0
		for k, rk in rakes do
			local owner = true
			if reduced then
				owner = if k <= 2 then t < rakes[k + 2].at - 0.06 else t >= rk.at - 0.06
			end
			if owner then
				local draw = easeOut(window(t, rk.at - 0.06, rk.at + 0.04), 2)
				local hold = 1 - window(t, rk.at + 0.25, rk.at + 0.45)
				local reopen = smooth(window(t, openAt - 0.03, openAt + 0.08)) * (1 - window(t, openAt + 0.6, st.tailUntil))
				local alpha = math.max(0.7 * draw * hold, reopen)
				if t < rk.at - 0.06 then
					alpha = 0
				end
				if nearCamera(rk.pos, 16) or blocksView(rk.pos, center) then
					alpha = 0
				end
				local face = toCamera(rk.pos, toCam)
				-- rw5: on the waves a rake stands 60% tall (the release frames outweighed the opening); full 48 when it reopens
				local h = Q_RAKE * math.max(0.6 * draw, 0.55 + 0.45 * reopen)
				local pos = rk.pos - UP * (Q_RAKE - h) * 0.5 -- stands on the floor while it grows
				setTriplet(rk.trip, pos, face, rk.roll, h, alpha, math.min(1, alpha * 1.15))
				best = math.max(best, h * alpha)
			end
			if t >= rk.at and not rk.fired then
				rk.fired = true
				cue("GiantRake", st, rk.pos)
				clawSpark(st, rk.pos, 50, 0.45, TINT)
			end
		end
		stamp(st, "giantRakes", best)
		-- Landing at the centre.
		if t >= landAt and not st.landed then
			st.landed = true
			cue("Land", st, center)
			-- rw1: no PounceBurst here (it read as a bright red floor disc); a spark and the oxblood haze
			clawSpark(st, center + UP * 2.5, 16, 0.4, TINT_HOT)
			haze(st, center + UP * 4, 26, 1.2)
		end
		-- Every mark opens.
		if t >= openAt and not st.opened then
			st.opened = true
			cue("MarksOpen", st, center)
			for k, rk in rakes do
				if not reduced or k <= 2 then
					sburst(st, "MarkOpen", { at = cameraFacing(rk.pos), size = 60, lifetime = 0.9, color = TINT_HOT })
				end
			end
			local n = 0
			for i, g in ipairs(gouges) do
				if g.a and n < (if reduced then 2 else 6) and i % 3 == 0 then
					n += 1
					sburst(st, "MarkOpen", { at = cameraFacing((g.a + g.b) * 0.5 + UP * 5), size = 22, lifetime = 0.8, color = TINT_HOT })
				end
			end
			haze(st, center + UP * 8, 70, 1.8)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(center + UP * 0.3), size = fieldR * 2, lifetime = 0.9, color = TINT_FLOOR })
		end
		return t < st.tailUntil
	end)
	-- rw7: SmoothPlastic, the Glass ring read pale grey on the tinted floor
	addLayer(st, floorRing(st, center, 6, fieldR * 0.95, openAt, openAt + 1.2, Enum.Material.SmoothPlastic))
end

-- ── Event handling ───────────────────────────────────────────────────────────────────────────────
local recent = {}
F01.Recent = recent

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
	st.berserk = berserkOf(st)
	local move = Moves[st.slot]
	if move then
		local ok, err = pcall(move, st)
		if not ok then
			noteError(err)
			warn("[F01] " .. tostring(err))
		end
	end
	-- Berserker: the crimson claw glow and the server's extra slashes (hook op "berserk").
	if st.berserk then
		local ok, err = pcall(function()
			clawGlow(st)
			berserkSlashes(st)
		end)
		if not ok then
			noteError(err)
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
		F01.Stats.poseMicros += us
		F01.Stats.poseFrames += 1
		F01.Stats.poseMaxMicros = math.max(F01.Stats.poseMaxMicros, us)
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
	if not F01.frozen then
		local ok, err = pcall(stepSky, now)
		if not ok then
			noteError(err)
		end
	end
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function F01.Start()
	if started then
		return
	end
	started = true
	F01.connections = {}
	RunService:BindToRenderStep("F01SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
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
		if not remote or F01.stopped then
			return
		end
		F01.connections[#F01.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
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

function F01.Debug()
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
	return { stats = stats, pose = F01.Stats, live = live, sky = ashSky ~= nil,
		species = Species ~= nil, speciesEffects = Species and (function()
			local out = {}
			for k in Species do
				table.insert(out, k)
			end
			return out
		end)() or nil }
end

-- Studio capture helper: wait for the next F01 cast of `slot` (optionally `kind` "avatar"/"pet"), then freeze the
-- Cast Director clock (which also holds these layers) at st[field] + offset. Returns the cast's clocks.
function F01.WaitFreeze(slot, field, offset, kind, timeout)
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
		F01.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

function F01.FreezeAt(castId, field, offset)
	local st = casts[castId]
	if not IS_STUDIO or not st then
		return { error = "no cast" }
	end
	if Director and Director.Thaw then
		Director.Thaw()
	end
	F01.frozen = false
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	local deadline = os.clock() + 10
	while clockOf(castId) < target and os.clock() < deadline do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		F01.frozen = true
	end
	return { castId = castId, frozenAt = clockOf(castId) - st.windupAt }
end

function F01.Thaw()
	F01.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy (bindings, listeners, live casts, the ash sky, hidden bodies) and require a fresh clone.
function F01.Stop()
	F01.stopped = true
	RunService:UnbindFromRenderStep("F01SpeciesLayers")
	for _, c in F01.connections or {} do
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

function F01.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	F01.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("F01StudioBridge")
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

function F01.LayerLog(castId)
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
function F01.Probe(effect, at, size)
	if not IS_STUDIO or not Flip then
		return nil
	end
	local ok, h = pcall(Flip.Burst, LIB, effect or "FireBurst", { at = CFrame.new(at or Vector3.new(10, 10, 340)), size = size or 40, castId = "l18probe",
		quality = "Full", speciesId = KIT_ID, color = TINT, loopFor = 3 })
	return { ok = ok, handle = ok and h ~= nil, err = (not ok) and tostring(h) or nil, budget = Flip.Budget and Flip.Budget("l18probe") }
end

-- Studio bench: re-pose cost of n F01 atlas bodies with a full cast pose (the re-pose is per F01 body only).
function F01.Bench(n, frames)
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

F01.Moves = Moves

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("F01StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "F01StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = F01[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

F01.Start()

return F01
