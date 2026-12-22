--!nonstrict
-- S58 Dronecrown species layers for the pet ability overhaul (Phase 4 batch 6, claude-ability-s58-1203).
--
-- Kit: Shared.Pets.AbilityKits.S58 (roster-4 "S58 Dronecrown": jet wing-suit and drones, Tier 4, Standard). This module
-- draws what is specific to the species on top of the Cast Director's shared spectacle stack: the six-drone flock
-- (hard-edged jet-blue deltas with gunmetal backs and red/white running lights) that orbits the kite on every cast and
-- hovers over the enemies the hook seated it on; the wing blades' standing steel arcs with jet-blue edges (M1) and the
-- crossing pair of the finisher; the missile run's twenty corkscrewing micro-missiles on gunmetal smoke trails and the
-- rolling line of russet fire columns 22 tall, closed by a converging blast 30 tall (E); the afterburner's jet-blue blur
-- with flame tongues 13 tall bursting from a russet burn trail (F); the drone net's hexagonal laser cage 18 tall that
-- contracts and closes (R); and the Air superiority set piece (Q): a dusk steel-grey sky, three chevron wedges of
-- jet-blue delta drones rising behind the kite with the far flock's running lights (DroneSwarm), three strafing runs of
-- laser carpets and missile bursts from three directions, and the fourth pass at ground level with every drone diving in
-- after it. Hook: abilityKit.hook.drones (server op "drones"): the seated drones hover over their enemies and each fires
-- its laser shot on the cast's first damaging part. Plain parts come from a small own pool, the Niagara layers play
-- through AbilityFlipbookPlayer (shared Energy/Impact bakes plus the species bakes in Shared.Vfx.S58DronecrownNiagara,
-- registered as AbilityLibrary.Dronecrown), and the pet performance re-poses the AtlasPetRig red kite.
-- The avatar's body belongs to the universal cast clip (AvatarCastAnimator); S58 draws only hand-side pods there.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "S58". It listens to EchowingNet.CastFX itself; the Cast Director loads it
-- from controllers/AbilitySpecies. Plumbing from F01 (batch 5, S50/L08 lineage, K3 law 11 fix).
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at, tailUntil) on
-- CastDirector.Clock(castId), so hit-stop pauses these layers with the rest of the cast; casts end on the cast clock.
-- Ownership in motion: the flock, the shoulder pods, the afterburner blur and the wing arcs follow the caster every
-- frame; released missiles, blasts, flame tongues, the laser cage, the formation, laser carpets and scorch stay at their
-- server positions.
--
-- Performance: keyed by anatomical channel through CHANNEL (channel -> atlas group), so a rebuilt rig is a map edit.
-- Studio entry: S58.Debug(), S58.WaitFreeze(...), S58.FreezeAt(...), S58.Thaw(), S58.LayerLog(), S58.Bench(n, frames),
-- S58.Stats (poseMicros / poseFrames / poseMaxMicros).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local S58 = {}

local KIT_ID = "S58"
local LIB = "Dronecrown" -- species Niagara library (S58DronecrownNiagara, registered at module start)
local player = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local UP = Vector3.yAxis
local rad = math.rad
local PARK = CFrame.new(0, -4096, 0)

-- ── Species data (batch 6 template: palette, tints, Niagara systems and the channel map are in the head part) ──
-- Studio r2: JET, FIRE and STEEL deepened (Neon rendered JET cyan and FIRE yellow; the steel read white).
-- Kit palette: core white-hot, saturated jet blue (dark on the floor, J8), dark gunmetal, complement russet. STEEL is
-- the wing edges and the drones' backs; JET the glowing jet blue of lasers, afterburners and drone bellies (Neon); FIRE
-- the missile blasts' hot russet-orange; LIGHT_RED / WHITE the running lights; SCORCH the burn trail (dark floor art).
local WHITE = Color3.fromRGB(246, 248, 255) -- kit core: white-hot
local JET_BLUE = Color3.fromRGB(30, 100, 230) -- kit saturated: jet blue
local GUNMETAL = Color3.fromRGB(52, 58, 72) -- kit dark: gunmetal haze, scorch and drone backs (alpha blended); not near-black
local RUSSET = Color3.fromRGB(168, 72, 36) -- kit complement: russet harness, missile fire, burn trail
local STEEL = Color3.fromRGB(74, 88, 116) -- steel wing edges and drone backs (lit metal)
local JET = Color3.fromRGB(25, 95, 255) -- glowing jet blue (Neon): lasers, afterburners, drone bellies, wing-arc edges
local FIRE = Color3.fromRGB(230, 72, 20) -- missile fire (Neon), the blast columns' body
local LIGHT_RED = Color3.fromRGB(255, 44, 44) -- running lights (port)
local SCORCH = Color3.fromRGB(70, 52, 46) -- burn trail and blast scorch on the floor (dark, never a bright disc)
local TRAIL_GREY = Color3.fromRGB(128, 132, 142) -- r1: missile smoke trails and Q contrails (thin grey, never white)
local STEEL_LIT = Color3.fromRGB(176, 186, 204) -- r1: lit steel leading edges (finisher blades, drone noses)
local FLAME = JET_BLUE -- own()'s default colour (keep part)
local TINT = { emissive = JET, core = WHITE, dark = GUNMETAL }
local TINT_FIRE = { emissive = FIRE, core = WHITE, dark = GUNMETAL }
local TINT_RUSSET = { emissive = RUSSET, core = WHITE, dark = GUNMETAL }
local TINT_LIGHTS = { emissive = LIGHT_RED, core = WHITE, dark = GUNMETAL }
local TINT_FLOOR = { emissive = Color3.fromRGB(40, 70, 130), core = Color3.fromRGB(120, 130, 150), dark = GUNMETAL }
local SPECIES_EFFECTS = { "MissileBlast", "SmokeTrail", "JetFlare", "LaserStrafe", "DroneSwarm", "NetSpark", "GunmetalHaze", "DiveImpact", "FireBank" } -- S58 takes t01-t03 (FireBank: t03, the soft fire volume)
-- own()'s default part colour is FLAME (the kit's saturated role, jet blue), set above.
-- ── Cast performance: the AtlasPetRig red kite ────────────────────────────────────────────────────────────────
-- Same axes as the template: -Z forward, +X right; positive pitch raises the front of a group (a leg swings forward),
-- positive yaw turns it left, positive roll lifts its right side (a right wing's tip; negative lifts the left's).
-- motion.root re-poses the whole body about rootPivot.
-- Channel map (batch rule): performances are keyed by anatomical channel; a rebuilt rig only edits this table.
local CHANNEL = table.freeze({
	spine = "Body", head = "Head", jaw = "FaceJaw", crest = "Crest", tail = "Tail",
	wingL = "WingL", wingR = "WingR", legL = "LegL", legR = "LegR",
	emitter = "Emitter", emitterL = "EmitterL", emitterR = "EmitterR",
})
S58.CHANNEL = CHANNEL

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
local Soft = optional(controllers, "AbilitySoftVolume") -- retrofit F2: the shared fire column (E); G02: Q's columns too
-- Soft-hero retrofit G02 (claude-retrofit-g02-1209, 9 Dec): drones are DeltaDrone kit meshes with the DeltaDroneGlow
-- inlay, lasers are Neon BeamCylinder meshes, the F jet glow is an orb, Q's dive columns are Soft.Column.
local Orb = optional(controllers, "AbilitySoftOrb")
local Ground = optional(controllers, "GroundReaction")
local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local Vfx = SharedFolder:FindFirstChild("Vfx")
local Species = nil -- the species bakes (S58DronecrownNiagara), registered as AbilityLibrary.Dronecrown
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("S58DronecrownNiagara")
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
S58.Stats = { poseMicros = 0, poseFrames = 0, poseMaxMicros = 0 }
local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end
local started = false
-- ── Audio envelope hooks (no sounds yet; S58/deliver/audio-cues.md lists the cues) ──────────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function S58.SetAudioHook(fn)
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

-- A species bake from the species library (S58DronecrownNiagara). No shared stand-in: a layer without its sheet is left out.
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
		beamHolder.Name = "S58BeamAnchors"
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
	fxFolder = Workspace:FindFirstChild("S58Fx")
	if not fxFolder then
		fxFolder = Instance.new("Folder")
		fxFolder.Name = "S58Fx"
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
	p:SetAttribute("S58Shape", shape)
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
	local list = ownFree[p:GetAttribute("S58Shape") or "Block"]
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
	-- S58 Studio (lead note 18:50, L14 fix): test against the live warning floor when it is higher than the cast's own
	if liveWarningFloor and liveWarningFloor > floorY then
		floorY = liveWarningFloor
	end
	if bottomOf(part) >= floorY + LAW11_LOW then
		return 1
	end
	local cf, sz = part.CFrame, part.Size * 0.5
	local f = law11Factor(part.Position, floorY)
	if f >= 1 then
		-- S58 Studio (lead note 18:50, L14 fix): the long-axis ends too (a tilted spike reaches a warning with its tip)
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
-- (CHANNEL and S58.CHANNEL are in the head part.)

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

-- ── Skinned plan rig (DronecrownRig: 19 Bones on DronecrownSkin, no Articulation; phase 2 rework, 10 Dec) ─────────
-- The keep part's rigOf needs Articulation + BlockArt and returns nil on DronecrownRig. This path (S13 Haildrum's bone
-- path, L06 canary method) drives the rig's Bones from the same motion table the performances write (keyed by CHANNEL's
-- group names), in the model-pivot basis PetController's setBone uses: model-space deltas (-Z forward, +X right,
-- + pitch raises the front) become bone-local as basis^-1 * delta * basis. Bones BodyPlanPose drives (profile.drives)
-- get the delta composed onto this frame's PetController pose; the others are written absolutely and reset when no cast
-- poses them. BONE_MAP: channel -> { { bone, weight } }. DronecrownRig: Root > Body > NeckMid > Head (> BeakTip,
-- PortraitAim), Wing{L,R} > Wrist{L,R} (> CastOrigin on WristR), Leg{L,R} > Foot{L,R}, TailFan. No Crest/Jaw bone: the
-- crown rides the head and neck, the jaw beat no-ops.
local BONE_MAP = {
	spine = { { "Body", 1 } },
	head = { { "Head", 0.75 }, { "NeckMid", 0.45 } }, -- profile turn.neck_share 0.45: the neck carries part of the head's beat
	crest = { { "Head", 0.4 }, { "NeckMid", 0.25 } }, -- the crown tilts with the head (no Crest bone on this rig)
	jaw = { { "Jaw", 1 } }, -- none on DronecrownRig (no-op)
	tail = { { "TailFan", 1 } },
	wingL = { { "WingL", 1 }, { "WristL", 0.5 } }, -- the wrist follows through, so the hand of the wing reads the beat
	wingR = { { "WingR", 1 }, { "WristR", 0.5 } },
	legL = { { "LegL", 1 }, { "FootL", 0.6 } }, -- talons curl with the leg (tuck, grab)
	legR = { { "LegR", 1 }, { "FootR", 0.6 } },
}
local ROOT_BONES = { "Root", "Body" } -- lift/shove/lunge: the first that exists
local BONE_GAIN = 1.5 -- angle gain on the skinned body: the atlas angles were tuned on blocks and read weakly on the
-- skinned body at follower distance (L06 canary, p2); tuned on S58's close frames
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
	local species = model:GetAttribute("SpeciesId") or "S58"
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
	S58.BoneRig = rig -- Studio check: S58.BoneRig.map / .swap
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

-- A bank: the whole body rolls (degrees; negative drops the right wing, a bank to the right).
local function bank(motion, roll, w)
	if w > 0.001 then
		motion.root = (motion.root or CFrame.identity) * CFrame.identity:Lerp(rot(0, 0, roll), math.min(w, 1.5))
	end
end

-- Wings: both tips raised `raise` degrees (negative = a downstroke) and swept back `sweep` degrees. w = 0..1.
local function wings(motion, raise, sweep, w)
	pose(motion, "wingR", rot(0, -sweep, raise), w)
	pose(motion, "wingL", rot(0, sweep, -raise), w)
end

-- Tuck: wings folded back along the body, legs drawn up, tail closed: the wing-suit's streamlined dive.
local function tuck(motion, w)
	wings(motion, 8, 55, w)
	pose(motion, "legL", rot(-50, 0, 0), w)
	pose(motion, "legR", rot(-50, 0, 0), w)
	pose(motion, "tail", rot(6, 0, 0), w)
	pose(motion, "head", rot(-6, 0, 0), w)
end

-- Hover: a slow wingbeat (the red kite's buoyant hang) with the forked tail twisting to steer. w = 0..1.
local function hover(motion, t, w, rate)
	local beat = math.sin(t * (rate or 7))
	wings(motion, 18 * beat, 6, w)
	pose(motion, "tail", rot(4, 0, 10 * math.sin(t * 2.3)), w)
	lift(motion, 0.35 * beat, w)
end

-- Spread: both wings opened wide and raised (`raise` degrees, `open` pulls the tips forward); the Bench pose uses it.
local function spread(motion, raise, open, w)
	wings(motion, raise, -open * 0.3, w)
	pose(motion, "tail", rot(8, 0, 0), w)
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
	if st.softField and Soft then
		Soft.End(st.softField) -- retrofit F2: an interrupted cast ends its shared volumes too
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
	if st.orbs and Orb then
		pcall(Orb.End, st.orbs)
		st.orbs = nil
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
-- Wing-suit and drones (abilityKit.hook.drones from the server op): drones = the seated drones { slot, enemyId, pos,
-- expiresAt }, shots = the laser shots this cast fires { slot, enemyId, pos, at }. Read once at acceptance.
local function dronesOf(st)
	local hook = st.kit and st.kit.hook
	local d = type(hook) == "table" and hook.drones or nil
	if type(d) ~= "table" then
		return nil
	end
	return d
end

local function v3(o)
	if typeof(o) == "Vector3" then
		return o
	elseif type(o) == "table" then
		return Vector3.new(o[1] or o.X or o.x or 0, o[2] or o.Y or o.y or 0, o[3] or o.Z or o.z or 0)
	end
	return nil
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

-- ── Delta drones: hard-edged deltas (two own Wedge parts, mirrored: each is half the delta in plan) ───────────────
-- Studio phase r2: the pooled SpikeSingle read as a flat oval and pooled meshes don't count as hero parts. Each drone is
-- two jet-blue Wedge halves (SmoothPlastic: the lit top reads jet blue, the underside seen from the low camera reads as
-- the dark value), an optional white-hot contrail behind it (Neon, the white core of the formation) and, at Full, a
-- blinking red running light on its port tip.
local SMOOTH = Enum.Material.SmoothPlastic
local SPIKE = Vector3.new(0.14128, 1, 0.16314)

local function newDrone(st, opts)
	opts = opts or {}
	local reduced = st.quality == "Reduced"
	local d = { span = opts.span or 1.6, alpha = 0 }
	d.body = mesh(st, "DeltaDrone", { material = SMOOTH, color = opts.top or JET_BLUE, outline = false, transparency = 1, size = Vector3.one, cframe = PARK })
	if d.body then
		-- the inlay carries the engine pods and nose light (the old afterburner ball and lit edges) where those were drawn
		if (opts.glow or opts.edges) and not reduced then
			d.inlay = mesh(st, "DeltaDroneGlow", { material = NEON, color = JET, outline = false, transparency = 1, size = Vector3.one, cframe = PARK })
		end
	else
		d.l = own(st, "Wedge", opts.top or JET_BLUE, SMOOTH, Vector3.one)
		d.r = own(st, "Wedge", opts.top or JET_BLUE, SMOOTH, Vector3.one)
	end
	if opts.trail then
		-- r1: thin grey contrails (SmoothPlastic), never white
		d.trail = own(st, "Block", TRAIL_GREY, SMOOTH, Vector3.one)
		d.trailLen = opts.trailLen or (d.span * 2.2)
	end
	if opts.edges and not reduced and not d.body then
		-- r1: lit steel leading edges, so each delta reads as an aircraft at 70-120 studs
		d.edgeL = own(st, "Block", STEEL_LIT, NEON, Vector3.one)
		d.edgeR = own(st, "Block", STEEL_LIT, NEON, Vector3.one)
	end
	if opts.white and not reduced then
		d.white = own(st, "Block", WHITE, NEON, Vector3.one * 0.3) -- starboard running light
	end
	if opts.glow and not reduced and not d.inlay then
		d.glow = own(st, "Ball", WHITE, NEON, Vector3.one) -- the white-hot afterburner at the tail
	end
	if opts.lights ~= false and not reduced then
		d.red = own(st, "Block", LIGHT_RED, NEON, Vector3.one * 0.3)
		d.phase = math.random() * 6
	end
	return d
end

local function parkDrone(d)
	if not d then
		return
	end
	for _, key in { "l", "r", "trail", "red", "glow", "edgeL", "edgeR", "white" } do
		local h = d[key]
		if h then
			h.Transparency = 1
			h.CFrame = PARK
		end
	end
	for _, h in { d.body, d.inlay } do
		h:SetTransparency(1)
		h:PivotTo(PARK)
	end
end

-- Places a drone at `pos` (its centre) flying along `fwd` (unit, may climb or dive), rolled `roll` degrees (positive
-- lifts its right wing). alpha 0..1; t drives the running-light blink.
local function setDrone(d, pos, fwd, roll, alpha, t, spanK)
	if not d then
		return
	end
	if alpha <= 0.003 or not pos then
		parkDrone(d)
		return
	end
	fwd = if fwd and fwd.Magnitude > 1e-3 then fwd.Unit else -Vector3.zAxis
	local right = fwd:Cross(UP)
	if right.Magnitude < 1e-3 then
		right = Vector3.xAxis
	end
	right = right.Unit
	local up = right:Cross(fwd).Unit
	local r = rad(roll or 0)
	right, up = (right * math.cos(r) + up * math.sin(r)).Unit, (up * math.cos(r) - right * math.sin(r)).Unit
	local span = d.span * (spanK or 1)
	local half = span * 0.5
	local len = span * 0.85
	local thick = math.max(0.15, span * 0.07)
	local size = Vector3.new(thick, half, len)
	local back = -fwd
	if d.body then
		-- DeltaDrone: span on X, nose toward -Z, pivot at the wing centre; the inlay shares the pivot (bodyScale 0.73)
		local cf = CFrame.fromMatrix(pos, right, up, back)
		d.body:SetSize(Vector3.new(1, 0.205, 0.84) * span)
		d.body:PivotTo(cf)
		d.body:SetTransparency(1 - alpha)
		if d.inlay then
			d.inlay:SetSize(Vector3.new(0.31507, 0.0912, 1) * (span * 0.73))
			d.inlay:PivotTo(cf)
			d.inlay:SetTransparency(1 - alpha)
		end
	end
	-- Wedge local frame: the triangle lies in YZ with its right angle at (-Y, +Z): -Y = the centreline, +Z = the back.
	if d.r then
		d.r.Size = size
		d.r.CFrame = CFrame.fromMatrix(pos + right * (half * 0.5), -up, right, back)
		d.r.Transparency = 1 - alpha
	end
	if d.l then
		d.l.Size = size
		d.l.CFrame = CFrame.fromMatrix(pos - right * (half * 0.5), up, -right, back)
		d.l.Transparency = 1 - alpha
	end
	if d.trail then
		local w = math.max(0.3, span * (if d.trailFrom then 0.2 else 0.1))
		local from = d.trailFrom
		if from and (pos - from).Magnitude > 0.5 then
			-- a climb contrail from the launch point on the floor up to the drone (Q's rising formation; r1: thin grey)
			local v = pos - from
			w = 0.5
			d.trail.Size = Vector3.new(w, w, v.Magnitude)
			d.trail.CFrame = CFrame.lookAlong(from + v * 0.5, v.Unit)
			d.trail.Transparency = 1 - alpha * (d.trailAlpha or 1)
		else
			local tl = d.trailLen * (spanK or 1)
			d.trail.Size = Vector3.new(w, w, tl)
			d.trail.CFrame = CFrame.lookAlong(pos + back * (len * 0.5 + tl * 0.5), fwd)
			d.trail.Transparency = 1 - alpha * 0.7
		end
	end
	if d.edgeL and d.edgeR then
		local nose = pos + fwd * (len * 0.5) + up * (thick * 0.6)
		local w = math.max(0.25, span * 0.08)
		for s, e in { [1] = d.edgeR, [-1] = d.edgeL } do
			local tip = pos + right * (s * half) - fwd * (len * 0.5) + up * (thick * 0.6)
			local v = nose - tip
			e.Size = Vector3.new(w, w * 0.6, v.Magnitude)
			e.CFrame = CFrame.lookAlong(tip + v * 0.5, v.Unit, up)
			e.Transparency = 1 - alpha
		end
	end
	if d.white then
		local blink = (t or 0) * 3.2 + (d.phase or 0) + 0.5
		d.white.CFrame = CFrame.new(pos + right * half * 0.92 + back * len * 0.45)
		d.white.Size = Vector3.one * math.max(0.3, span * 0.14)
		d.white.Transparency = if (blink % 1) < 0.6 then 1 - alpha else 1
	end
	if d.glow then
		d.glow.Size = Vector3.one * math.max(0.6, span * 0.5)
		d.glow.CFrame = CFrame.new(pos + back * len * 0.5)
		d.glow.Transparency = 1 - alpha
	end
	if d.red then
		local blink = (t or 0) * 3.2 + (d.phase or 0)
		d.red.CFrame = CFrame.new(pos - right * half * 0.92 + back * len * 0.45)
		d.red.Size = Vector3.one * math.max(0.3, span * 0.14)
		d.red.Transparency = if (blink % 1) < 0.6 then 1 - alpha else 1
	end
end

-- ── Lasers: jet-blue Neon lines with a white-hot core (own parts: pooled CutLine stops drawing past ~30 studs) ──────
-- G02: each line is a Neon BeamCylinder (a third wider: round shading reads narrower than a block face); the blocks are
-- the fallback when the pool refuses.
local function newLaser(st, withCore)
	local beamBody = mesh(st, "BeamCylinder", { material = NEON, color = JET, outline = false, transparency = 1, size = Vector3.one, cframe = PARK })
	local l = { beam = beamBody, body = if beamBody then nil else own(st, "Block", JET, NEON, Vector3.one) }
	if withCore ~= false and st.quality ~= "Reduced" then
		l.beamCore = mesh(st, "BeamCylinder", { material = NEON, color = WHITE, outline = false, transparency = 1, size = Vector3.one, cframe = PARK })
		l.core = if l.beamCore then nil else own(st, "Block", WHITE, NEON, Vector3.one)
	end
	return l
end

local function setBeam(h, a, b, w, len, transparency)
	if not h then
		return
	end
	if transparency >= 0.997 then
		h:SetTransparency(1)
		h:PivotTo(PARK)
		return
	end
	local d = b - a
	h:SetSize(Vector3.new(w, len, w))
	h:PivotTo(CFrame.lookAt(a, b, if math.abs(d.Unit.Y) > 0.98 then Vector3.xAxis else UP) * CFrame.Angles(-math.pi / 2, 0, 0))
	h:SetTransparency(transparency)
end

local function setLaser(l, a, b, width, alpha)
	if not l then
		return
	end
	local d = (b or Vector3.zero) - (a or Vector3.zero)
	if not a or not b or alpha <= 0.003 or d.Magnitude < 0.05 then
		if l.body then
			l.body.Transparency = 1
		end
		if l.core then
			l.core.Transparency = 1
		end
		setBeam(l.beam, Vector3.zero, Vector3.zAxis, 1, 1, 1)
		setBeam(l.beamCore, Vector3.zero, Vector3.zAxis, 1, 1, 1)
		return
	end
	setBeam(l.beam, a, b, width * 1.33, d.Magnitude, 1 - alpha)
	setBeam(l.beamCore, a + d * 0.01, b, width * 0.4 * 1.33, d.Magnitude * 0.98, 1 - alpha)
	local cf = CFrame.lookAlong((a + b) * 0.5, d.Unit)
	if l.body then
		l.body.Size = Vector3.new(width, width, d.Magnitude)
		l.body.CFrame = cf
		l.body.Transparency = 1 - alpha
	end
	if l.core then
		l.core.Size = Vector3.new(width * 0.4, width * 0.4, d.Magnitude * 0.98)
		l.core.CFrame = cf
		l.core.Transparency = 1 - alpha
	end
end

-- ── Soft fire-and-smoke columns (rework r1, owner rule 3 Dec: fire and smoke are soft heroes) ─────────────────
-- r1 return: the Neon cylinder + ball columns read as stacked orange balloons. A blast column is now a soft volume
-- (L04 Ashbell method): emission points up the column's height, each born into a FireBank smoke sprite every ~0.3 s
-- (the body, gunmetal-brown smoke, real alpha) and, in the first beat, into fire folds (the hot layer, russet fire,
-- emissive); a dark PillarColumn core (MeshKit, <= 55% of the volume) gives the mass a solid middle that holds at
-- Reduced. Both volumes are hero = true, so the gate reads the column's height from them. The white-orange flash and
-- sparks are the MissileBlast sheet at the strike. Volumes ride st.flips, so finishState stops them.
local SOFT_TINT = 1.5 -- the baked smoke is mid grey: lift the wanted colour so it lands on it on screen
local SMOKE = Color3.fromRGB(96, 86, 84) -- smoke body: gunmetal with a russet cast (dark value)
local function lifted(c, k)
	return Color3.new(math.min(1, c.R * k), math.min(1, c.G * k), math.min(1, c.B * k))
end

local function softVolume(st, effect, cell, life, color, pass, extra)
	if not (Flip and Flip.Volume and Flip.VolumePuff and Species and Species[effect]) then
		return nil
	end
	local reduced = st.quality == "Reduced"
	local opts = { at = PARK, box = Vector3.one, size = cell, rate = 0, reserve = if reduced then 16 else 40, lifetime = life,
		color = color, passes = { pass }, spin = 25, rise = cell * 0.07, hero = true, castId = st.castId, quality = st.quality,
		speciesId = KIT_ID }
	for k, v in extra or {} do
		opts[k] = v
	end
	local ok, h = pcall(Flip.Volume, LIB, effect, opts)
	if ok and h and #h.emitters > 0 then
		table.insert(st.flips, h)
		return h
	elseif not ok then
		noteError(h)
	end
	return nil
end

-- G02: the inline soft-fire path (newSoftFire, softColumn, softStep, softFlush, softEnd) was replaced by the shared
-- Soft.Column in E (F2) and Q (G02) and deleted; without the helper the columns are skipped.

local function clawSpark(st, pos, size, life, tint)
	return sburst(st, "NetSpark", { at = cameraFacing(pos), size = size, lifetime = life or 0.5, color = tint or TINT })
end

local function haze(st, pos, size, life)
	return sburst(st, "GunmetalHaze", { at = cameraFacing(pos), size = size, lifetime = life or 1.4, passes = { "dark" }, color = TINT })
end

local function blast(st, base, height, life, tint)
	-- MissileBlast: 70 studs = the cell, the column ~36 tall with its flash 17 below the centre at the authored scale.
	local size = 70 * height / 36
	return sburst(st, "MissileBlast", { at = cameraFacing(base + UP * (17 * size / 70)), size = size, lifetime = life or 1.0, color = tint or TINT_FIRE })
end

-- A point light parented to a pooled own part, destroyed with the cast.
local function castLight(st, color, range)
	local p = own(st, "Ball", color, SMOOTH, Vector3.one * 0.2)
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

-- A scorch on the floor: a dark slab with a glowing line in it (palette darks, no bright disc). Returns a setter
-- set(a, b, width, alpha, glow): from a to b (floor points), glow 0..1 widens and brightens the inner line.
local function newScorch(st, lineColor, lineScale)
	local slab = own(st, "Block", SCORCH, SMOOTH, Vector3.one)
	local line = if lineColor ~= false then own(st, "Block", lineColor or RUSSET, NEON, Vector3.one) else nil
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
			line.Size = Vector3.new(width * (0.18 + 0.25 * g) * (lineScale or 1), 0.2, len * 0.94)
			line.CFrame = cf * CFrame.new(0, 0.03, 0)
			line.Transparency = 1 - alpha * (0.45 + 0.55 * g)
		end
	end
end

-- ── Sockets on the atlas kite ──────────────────────────────────────────────────────────────────────────────────
local function groupFrame(st, channel)
	if st.kind ~= "pet" then
		return nil
	end
	local model = st.model or companionModel(st.userId)
	st.model = model
	local rig = model and rigOf(model)
	local g = rig and rig.byName[CHANNEL[channel] or ""]
	return g and g.pivot and g.pivot.CFrame or nil
end

-- A shoulder pod (side +1 right, -1 left): on the kite's back behind the wing roots; the avatar's hand otherwise.
local function podPoint(st, side)
	local body = groupFrame(st, "spine")
	if body then
		return (body * CFrame.new(side * 1.1, 1.3, 0.6)).Position
	end
	if st.kind == "pet" then
		local root = casterRoot(st)
		return root and (root * CFrame.new(side * 1.1, 1.6, 0.6)).Position or nil
	end
	local p = sourcePoint(st)
	return p and (p + UP * 0.6 + rightOf(st.direction) * side * 0.5) or nil
end

-- A wing's trailing tip (side +1 right): the posed wing group, ~4.2 studs out from its root.
local function wingTip(st, side)
	local g = groupFrame(st, if side > 0 then "wingR" else "wingL")
	if g then
		return (g * CFrame.new(side * 4.2, 0, 0.4)).Position
	end
	return sourcePoint(st)
end

-- The jet nozzles of the harness: behind the body at the tail root.
local function nozzlePoint(st)
	local body = groupFrame(st, "spine")
	if body then
		return (body * CFrame.new(0, 0.4, 2.2)).Position
	end
	local root = casterRoot(st)
	return root and (root * CFrame.new(0, 0.6, 1.6)).Position or sourcePoint(st)
end

-- ── The flock: six drones on every cast ─────────────────────────────────────────────────────────────────────────
-- Free drones orbit the caster; drones the hook seated hover over their enemies and fire their laser shot on the
-- cast's first damaging part. A move may take a drone over with st.flockPlace(i, t, default) -> pos, fwd, alpha, roll
-- (return nil to keep the default, false to hide it).
local FLOCK_STAGGER = 0.04

local function flockLayer(st)
	local hook = st.drones
	local seated, shots = {}, {}
	if hook then
		for _, d in hook.drones or {} do
			local p = v3(d.pos)
			if type(d.slot) == "number" and p then
				seated[d.slot] = p
			end
		end
		for k, s in hook.shots or {} do
			local p = v3(s.pos)
			if type(s.slot) == "number" and p then
				shots[s.slot] = { pos = p, at = partAt(st, 1) + FLOCK_STAGGER * (k - 1), fired = false,
					laser = newLaser(st, true) }
			end
		end
	end
	local items = {}
	for i = 1, 6 do
		local drawn = st.slot ~= "Q" or seated[i] ~= nil -- on Q the free flock joins the formation (own-part budget)
		items[i] = { drone = if drawn then newDrone(st, { span = 1.9 }) else nil, seat = seated[i], shot = shots[i], free = seated[i] == nil }
	end
	st.flockItems = items
	local freeList = {}
	for i, it in items do
		if it.free then
			table.insert(freeList, i)
		end
	end
	st.flockFree = freeList
	addLayer(st, function(t)
		local root = casterRoot(st)
		local centre = (root and root.Position or st.origin or Vector3.zero) + UP * (if st.kind == "pet" then 4.5 else 5.5)
		local fadeIn = smooth(window(t, st.windupAt, st.windupAt + 0.2))
		local fadeOut = 1 - window(t, st.tailUntil - 0.25, st.tailUntil)
		local shown = 0
		for i, it in items do
			local a = (t - st.windupAt) * 1.8 + (i - 1) * math.pi / 3
			local pos = centre + Vector3.new(math.cos(a), 0, math.sin(a)) * 4.2 + UP * 0.5 * math.sin(t * 3 + i)
			local fwd = Vector3.new(-math.sin(a), 0, math.cos(a))
			local alpha, roll = fadeIn * fadeOut, -25
			if it.seat then
				local b = (t - st.windupAt) * 2.4 + i
				pos = it.seat + UP * 7 + Vector3.new(math.cos(b), 0, math.sin(b)) * 1.2
				fwd = Vector3.new(-math.sin(b), -0.15, math.cos(b))
				roll = -20
			end
			if st.flockPlace then
				local p, f, al, ro = st.flockPlace(i, t, pos)
				if p == false then
					alpha = 0
				elseif p then
					pos, fwd, alpha, roll = p, f or fwd, (al or 1) * fadeOut, ro or 0
				end
			end
			setDrone(it.drone, pos, fwd, roll, alpha, t)
			if alpha > 0.05 then
				shown += 1
			end
			local s = it.shot
			if s then
				local k = window(t, s.at - 0.03, s.at)
				local off = window(t, s.at + 0.06, s.at + 0.2)
				setLaser(s.laser, pos, s.pos + UP * 0.3, 0.55, k * (1 - off) * fadeOut)
				if t >= s.at and not s.fired then
					s.fired = true
					cue("DroneShot", st, s.pos)
					sburst(st, "LaserStrafe", { at = CFrame.lookAlong(s.pos + UP * 0.25, unitFlat(s.pos - pos, st.direction)),
						size = 24, lifetime = 0.5, color = TINT })
					clawSpark(st, s.pos + UP * 1.5, 12, 0.4)
				end
				stamp(st, "droneShot", 7 * k * (1 - off))
			end
		end
		stamp(st, "flock", shown)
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

-- A low floor front across a fan (thin gunmetal segments): it covers the fan at the first damaging frame (law 10) and
-- reads as the wing's pressure wave on the ground, never as a bright disc.
local function fanFront(st, origin, dir, radius, half, from, to)
	local n = if st.quality == "Reduced" then 5 else 9
	local segs = {}
	for i = 1, n do
		segs[i] = own(st, "Block", SCORCH, SMOOTH, Vector3.one)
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

-- ── Wing arc: a standing crescent cut by a steel wing edge (VfxMeshPool CrescentThick, turned to face the camera) ──
-- Back to front: a jet-blue Neon edge (a little larger), the steel body (lit SmoothPlastic, the palette's metal) and a
-- white-hot core along the leading curve (CrescentThin). The dark value is the gunmetal haze behind it.
local CRESCENT = Vector3.new(1, 0.07017, 0.4358)
local CRESCENT_THIN = Vector3.new(1, 0.01915, 0.43152)

local function newArc(st)
	return {
		edge = mesh(st, "CrescentThick", { material = NEON, color = JET, outline = false, size = CRESCENT, cframe = PARK }),
		body = mesh(st, "CrescentThick", { material = SMOOTH, color = STEEL, outline = false, size = CRESCENT, cframe = PARK }),
		core = mesh(st, "CrescentThin", { material = NEON, color = WHITE, outline = false, size = CRESCENT_THIN, cframe = PARK }),
	}
end

-- centre = the arc's box centre; face = unit toward the viewer; roll (degrees) tilts the arc like a banked wing;
-- chord = studs across. The crescent bulges toward the rolled "up" (its leading curve).
local function setArc(a, centre, face, roll, chord, alpha, edgeAlpha)
	if not a then
		return
	end
	local function place(h, k, depth, pivotZ, thick, back, transparency)
		if not h then
			return
		end
		if transparency >= 0.997 or chord < 0.2 then
			h:SetTransparency(1)
			h:PivotTo(PARK)
			return
		end
		local cf = CFrame.lookAlong(centre, face) * CFrame.Angles(0, 0, rad(roll)) * CFrame.Angles(math.pi / 2, 0, 0)
		local c = chord * k
		-- the pivot is the curvature centre, pivotZ x chord behind the box centre (away from the bulge)
		h:SetSize(Vector3.new(c, thick, c * depth))
		h:PivotTo(cf * CFrame.new(0, 0, c * pivotZ) * CFrame.new(0, back, 0))
		h:SetTransparency(transparency)
	end
	local ea = edgeAlpha or alpha
	-- Studio r2: the core sat in front at 0.96 and hid the steel; now front to back: steel body, a white-hot rim just
	-- outside its convex edge, the jet-blue Neon edge outside that (scaled about the curvature centre, so only the
	-- outer rims peek out).
	place(a.body, 1.0, 0.4358, 0.48237, 0.6, 0, 1 - alpha)
	place(a.core, 1.045, 0.43152, 0.34973, 0.3, 0.2, 1 - alpha)
	place(a.edge, 1.11, 0.4358, 0.48237, 0.5, 0.4, 1 - ea)
end

-- M1 · Wing blades. Beats 1 and 2: the kite banks (right, then left) and the banked wing's steel edge cuts a standing
-- arc 12 tall across the fan, sweeping from one side to the other; two free drones peel off and peck the fan with short
-- lasers. Beat 3 (finisher): a straight pass with both wings swept: two crossing steel arcs 16 tall fly down the lane.
local function peck(st, targets, t0)
	-- Two free flock drones dart out to the fan and fire a short laser at the floor; return to the orbit after.
	local free = st.flockFree or {}
	local pecks = {}
	for k = 1, math.min(2, #free) do
		pecks[free[k]] = { target = targets[k], laser = newLaser(st, false), fired = false }
	end
	st.flockPlace = function(i, t, default)
		local p = pecks[i]
		if not p or not p.target then
			return nil
		end
		local out = smooth(window(t, t0 - 0.14, t0 - 0.02))
		local back = smooth(window(t, t0 + 0.12, t0 + 0.35))
		local w = out * (1 - back)
		if w <= 0.001 then
			return nil
		end
		local hoverAt = p.target + UP * 5
		local pos = default:Lerp(hoverAt, w)
		local fwd = (p.target - pos)
		local k = window(t, t0 - 0.01, t0 + 0.01) * (1 - window(t, t0 + 0.06, t0 + 0.14))
		setLaser(p.laser, pos, p.target + UP * 0.2, 0.32, k)
		if t >= t0 and not p.fired then
			p.fired = true
			clawSpark(st, p.target + UP * 1, 8, 0.35)
		end
		return pos, if fwd.Magnitude > 0.1 then fwd.Unit else nil, 1, 0
	end
end

local function beatArc(st, side)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local radius = fp.radius or 28
	local half = rad((fp.angle or 140) / 2)
	local r0 = st.releaseAt
	local s0 = r0 - 0.07 -- the cut starts before release so the front covers the fan at release (law 10)
	local arc = newArc(st)
	local front = fanFront(st, origin, dir, radius, half, s0, r0 + 0.02)
	local chord = 18
	local height = 12.5
	local roll = side * -38 -- banked: beat 1 drops the right side, beat 2 the left
	local fired = false
	peck(st, {
		origin + dir * radius * 0.55 + right * side * radius * 0.25,
		origin + dir * radius * 0.7 - right * side * radius * 0.15,
	}, r0 + 0.02)
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, r0, 0.1, 0.2)
		local wing = if side > 0 then "wingR" else "wingL"
		bank(motion, -side * 18, load)
		bank(motion, -side * 38, strike)
		pose(motion, wing, rot(0, side * 10, side * 45), load) -- the cutting wing raised
		pose(motion, wing, rot(0, -side * 25, -side * 35), strike) -- and swept down through the cut
		pose(motion, "spine", rot(-4, side * 12, 0), strike)
		pose(motion, "head", rot(-6, side * 14, 0), load + strike)
		pose(motion, "tail", rot(6, -side * 10, side * 18), strike)
		hover(motion, t, 0.4, 9)
		lift(motion, 0.8, load + strike)
	end
	addLayer(st, function(t)
		front(t)
		if t < s0 then
			stamp(st, "wingLoad", window(t, st.windupAt, s0))
			return true
		end
		local k = easeOut(window(t, s0, r0 + 0.04), 2)
		local fade = window(t, r0 + 0.1, st.tailUntil)
		-- the arc sweeps across the fan from the cutting wing's side to the other
		local a = (side * 0.75 - side * 1.5 * k) * half
		local radial = (dir * math.cos(a) + right * math.sin(a)).Unit
		local centre = origin + radial * (radius * 0.45) + UP * (height * 0.5 + 0.6)
		local face = (toCamera(centre, -dir) * 0.85 - radial * 0.15).Unit
		setArc(arc, centre, face, roll + side * 10 * (1 - k), chord * (0.55 + 0.45 * k), 1 - fade ^ 1.3, 1 - fade)
		stamp(st, "wingArc", height * k * (1 - fade))
		if not fired and t >= r0 then
			fired = true
			cue("WingBlade", st, centre)
			clawSpark(st, centre + UP * 2, 18, 0.45)
			haze(st, centre - face * 2, 20, 0.8)
			burst(st, "Impact", "ImpactFlash", { at = cameraFacing(centre), size = 6, lifetime = 0.2, color = TINT })
		end
		return t < st.tailUntil
	end)
end

-- r1 (lead return): the finisher's pair read as one solid blue tent / whale-tail arch over the caster. Now two thin
-- blades (the crescent flattened to 0.55 of its depth): a jet-blue Neon body, a lit steel leading edge peeking out on the
-- convex side (scaled 1.07 about the curvature centre, behind) and a gunmetal underside on the concave side (scaled
-- 0.9, behind), rolled +-58 so they cross as an X at their middles, already crossed when they appear 10 ahead of the
-- caster, and flying down the lane three-quarter to the camera.
local BLADE_DEPTH = 0.55
local function newBlade(st)
	return {
		body = mesh(st, "CrescentThin", { material = NEON, color = JET, outline = false, size = CRESCENT_THIN, cframe = PARK }),
		edge = mesh(st, "CrescentThin", { material = SMOOTH, color = STEEL_LIT, outline = false, size = CRESCENT_THIN, cframe = PARK }),
		under = mesh(st, "CrescentThin", { material = SMOOTH, color = GUNMETAL, outline = false, size = CRESCENT_THIN, cframe = PARK }),
	}
end

local function setBlade(a, centre, face, roll, chord, alpha)
	if not a then
		return
	end
	local cf = CFrame.lookAlong(centre, face) * CFrame.Angles(0, 0, rad(roll)) * CFrame.Angles(math.pi / 2, 0, 0)
	local function place(h, k, thick, back)
		if not h then
			return
		end
		if alpha <= 0.003 or chord < 0.2 then
			h:SetTransparency(1)
			h:PivotTo(PARK)
			return
		end
		local c = chord * k
		h:SetSize(Vector3.new(c, thick, c * 0.43152 * BLADE_DEPTH))
		h:PivotTo(cf * CFrame.new(0, 0, chord * 0.34973 * BLADE_DEPTH) * CFrame.new(0, back, 0))
		h:SetTransparency(1 - alpha)
	end
	place(a.body, 1.0, 0.5, 0)
	place(a.edge, 1.07, 0.4, 0.25)
	place(a.under, 0.9, 0.4, 0.25)
end

local function finisherCross(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local length = fp.length or 47
	local width = fp.width or 15
	local p1 = st.parts[1]
	local at = (type(p1) == "table" and p1.at) or st.contactAt
	local dur = math.max(0.1, sweepOf(st))
	local chord = 22
	local height = 17
	local pair = { newBlade(st), newBlade(st) }
	local ground = newScorch(st, JET)
	local light = castLight(st, JET, 20)
	local landed = false
	peck(st, { origin + dir * length * 0.45 + right * width * 0.3, origin + dir * length * 0.6 - right * width * 0.3 }, at + 0.04)
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.15, 0.3)
		-- a climb with both wings high, then a straight dive pass with the wings swept into the cross
		turnBody(motion, 16, 0, load)
		lift(motion, 1.4, load + strike * 0.6)
		wings(motion, 55, -10, load)
		wings(motion, -20, 40, strike)
		turnBody(motion, -14, 0, strike)
		pose(motion, "tail", rot(10, 0, 0), load + strike)
		pose(motion, "legL", rot(-40, 0, 0), strike)
		pose(motion, "legR", rot(-40, 0, 0), strike)
		pose(motion, "head", rot(-10, 0, 0), strike)
	end
	addLayer(st, function(t)
		if t < st.releaseAt - 0.05 then
			stamp(st, "climb", window(t, st.windupAt, st.releaseAt))
			return true
		end
		local crossK = smooth(window(t, st.releaseAt - 0.05, at))
		local k = window(t, at, at + dur)
		local fade = window(t, at + dur, st.tailUntil)
		local along = 10 + (length * 0.75 - 10) * k ^ 1.4
		local centre = origin + dir * along + UP * (height * 0.5 + 0.6)
		-- three-quarter: turned 28 degrees off the lane axis toward the camera side, so the X reads as two blades
		local face = (toCamera(centre, -dir) * 0.55 - dir * 0.3 + right * 0.35).Unit
		for i, a in pair do
			local s = if i == 1 then 1 else -1
			setBlade(a, centre + right * s * 0.4, face, s * 58, chord * (0.55 + 0.45 * crossK), 1 - fade ^ 1.3)
		end
		stamp(st, "crossArcs", height * crossK * (1 - fade))
		-- the pass's ground wake covers the lane behind the front (law 10)
		ground(origin, origin + dir * math.max(1, length * k), width * 0.9, if t < at then 0 else 1 - fade, 0.4 * (1 - fade))
		stamp(st, "laneWake", length * k * (1 - fade))
		moveLight(light, centre, 1.6 * crossK * (1 - fade))
		if t >= at and not st.launched then
			st.launched = true
			cue("WingCross", st, centre)
			clawSpark(st, centre, 30, 0.55)
			sburst(st, "JetFlare", { at = cameraFacing(origin + UP * 4), size = 26, lifetime = 0.5, color = TINT })
			burst(st, "Impact", "SpeedCone", { at = CFrame.lookAlong(origin + UP * 5, dir), size = 20, lifetime = 0.4, direction = dir })
		end
		if k >= 1 and not landed then
			landed = true
			haze(st, centre, 24, 1.0)
		end
		return t < st.tailUntil
	end)
end

function Moves.M1(st)
	if st.finisher or st.beat == 3 then
		finisherCross(st)
	elseif st.beat == 2 then
		beatArc(st, -1)
	else
		beatArc(st, 1)
	end
end

-- E · Missile run (BARRAGE, L-L, rolling sweep 0.6). The kite rears with its wings high and the two russet shoulder
-- pods hinge open (jet-blue glow inside). At release twenty micro-missiles (steel bodies, russet-orange exhaust)
-- leave the pods, climb, corkscrew down the lane on gunmetal smoke trails and land in a rolling line of blasts: six
-- waves of three across the lane (the front of the server sweep), each a russet fire column 22 tall with a white-hot
-- core and a gunmetal smoke cap; the last two converge at the far end in a blast 30 tall (the E 24+ hero).
local E_BLAST = 22
local E_FINAL = 30

function Moves.E(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local length = fp.length or 95
	local width = fp.width or 26
	local reduced = st.quality == "Reduced"
	local r0 = st.releaseAt
	local at = (type(st.parts[1]) == "table" and st.parts[1].at) or st.contactAt
	local dur = math.max(0.1, sweepOf(st))
	local waves = 6
	local missiles = {}
	local n = 0
	for w = 1, waves do
		local along = (0.2 + 0.72 * (w - 1) / (waves - 1)) * length -- r2: the first wave 19 ahead, off the camera
		for j = -1, 1 do
			n += 1
			if not reduced or j == 0 or (w % 2 == 0 and j == 1) or (w % 2 == 1 and j == -1) then
				table.insert(missiles, { wave = w, j = j, land = origin + dir * along + right * j * width * 0.3,
					landAt = at + dur * (along / length), launch = r0 + 0.018 * n, side = if n % 2 == 0 then 1 else -1 })
			end
		end
	end
	for j = -1, 1, 2 do
		table.insert(missiles, { wave = waves + 1, j = j, final = true, land = origin + dir * length * 0.96 + right * j * 1.5,
			landAt = at + dur, launch = r0 + 0.018 * (n + 1), side = j })
	end
	-- r1: the trails are one grey smoke volume (SmokeTrail, puff-fed along every missile's path), not dozens of bursts
	local trailV = softVolume(st, "SmokeTrail", 12, 1.2, { dark = lifted(TRAIL_GREY, SOFT_TINT) }, "dark",
		{ hero = false, reserve = if reduced then 40 else 140, rise = 0.6, spin = 30 })
	-- retrofit F2: the blast columns are the shared fire column (AbilitySoftVolume.Column) on this pet's FireBank bake
	local soft = Soft and Soft.New({ castId = st.castId, quality = st.quality, speciesId = KIT_ID, floorY = st.floorY, library = LIB,
		smoke = if Species and Species.FireBank then "FireBank" else "GunmetalHaze", hot = if Species and Species.FireBank then "FireBank" else "MissileBlast",
		hotTint = FIRE, warning = warningOpacity, onError = noteError })
	st.softField = soft
	local function fireColumn(base, height, w, seed)
		if not soft then
			return nil
		end
		return Soft.Column(soft, { base = base, height = height, width = w, seed = seed, smoke = SMOKE, fire = FIRE, cell = 38, flameCell = 26,
			core = mesh(st, "PillarColumn", { material = SMOOTH, color = GUNMETAL, outline = false, size = Vector3.one, cframe = PARK }) })
	end
	local function columnStep(col, t, grow, alpha, hot, coreK)
		if not (soft and col) then
			return 0
		end
		return Soft.ColumnStep(col, grow, alpha, hot, coreK)
	end
	for _, m in missiles do
		m.body = mesh(st, "SpikeSingle", { material = SMOOTH, color = STEEL, outline = false, size = SPIKE, cframe = PARK })
		m.flame = mesh(st, "SpikeSingle", { material = NEON, color = FIRE, outline = false, size = SPIKE, cframe = PARK })
		m.spin = 2 + hash(m.wave * 3.1 + m.j) * 2
		m.lastPuff = 0
	end
	-- one fire column per wave on the lane's centreline (the side blasts are Niagara); the final column
	local columns = {}
	for w = 1, waves do
		local f = 0.2 + 0.72 * (w - 1) / (waves - 1)
		-- r2: the columns zigzag across the lane so the rolling line never stacks end-on down the camera axis
		local base = origin + dir * (f * length) + right * ((if w % 2 == 1 then -1 else 1) * width * 0.22)
		columns[w] = { col = fireColumn(base, E_BLAST, 10, w), at = at + dur * f, base = base }
	end
	local finalBase = origin + dir * length * 0.96
	local final = { col = fireColumn(finalBase, E_FINAL, 13, 9), at = at + dur, base = finalBase }
	local scorch = {}
	local nScorch = if reduced then 3 else 6
	for i = 1, nScorch do
		scorch[i] = newScorch(st, if reduced then false else RUSSET)
	end
	-- the shoulder pods: a russet case, a steel lid that hinges open, a jet-blue glow inside
	local pods = {}
	for s = -1, 1, 2 do
		pods[s] = {
			case = own(st, "Block", RUSSET, SMOOTH, Vector3.new(1.1, 0.8, 1.6)),
			lid = own(st, "Block", STEEL, SMOOTH, Vector3.new(1.15, 0.18, 1.65)),
			glow = own(st, "Block", JET, NEON, Vector3.new(0.8, 0.2, 1.2)),
		}
	end
	local light = castLight(st, FIRE, 40)
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, r0 - 0.05))
		local recoil = smooth(window(t, r0 - 0.04, r0 + 0.08)) * (1 - smooth(window(t, r0 + 0.3, st.tailUntil - 0.3)))
		turnBody(motion, 18, 0, load * (1 - recoil))
		wings(motion, 48, -12, load * (1 - recoil))
		wings(motion, -25, 15, recoil)
		turnBody(motion, 10, 0, recoil)
		pose(motion, "tail", rot(12, 0, 0), load + recoil)
		pose(motion, "head", rot(12, 0, 0), load)
		pose(motion, "legL", rot(-30, 0, 0), load + recoil)
		pose(motion, "legR", rot(-30, 0, 0), load + recoil)
		lift(motion, 1.6, load + recoil)
		hover(motion, t, 0.5 * recoil, 8)
	end
	addLayer(st, function(t)
		local open = smooth(window(t, st.windupAt + 0.2, r0 - 0.1)) * (1 - smooth(window(t, at + dur, st.tailUntil - 0.2)))
		for s, pod in pods do
			local p = podPoint(st, s)
			if p and open > 0.003 then
				local base = CFrame.lookAlong(p, dir)
				if pod.case then
					pod.case.CFrame = base
					pod.case.Transparency = 0
				end
				if pod.lid then
					pod.lid.CFrame = base * CFrame.new(0, 0.4, 0.8) * CFrame.Angles(rad(75 * open), 0, 0) * CFrame.new(0, 0.09, -0.82)
					pod.lid.Transparency = 0
				end
				if pod.glow then
					pod.glow.CFrame = base * CFrame.new(0, 0.32, 0)
					pod.glow.Transparency = 1 - open
				end
			else
				for _, part in { pod.case, pod.lid, pod.glow } do
					if part then
						part.Transparency = 1
					end
				end
			end
		end
		stamp(st, "pods", open)
		if t < r0 - 0.02 then
			return true
		end
		if not st.launched then
			st.launched = true
			cue("MissileLaunch", st, origin)
			for s = -1, 1, 2 do
				local p = podPoint(st, s)
				if p then
					sburst(st, "JetFlare", { at = cameraFacing(p + UP * 2), size = 16, lifetime = 0.45, color = TINT_FIRE })
				end
			end
		end
		-- missiles: launch from the pod, climb, corkscrew down the lane, land on the sweep front
		local airborne = 0
		for _, m in missiles do
			if t >= m.launch and t < m.landAt then
				if not m.from then
					m.from = podPoint(st, m.side) or (origin + UP * 4)
				end
				local u = clamp01((t - m.launch) / math.max(0.12, m.landAt - m.launch))
				local p0, p3 = m.from, m.land
				local p1 = p0 + UP * 14 + dir * 4 + right * m.side * 5
				local p2 = p3 + UP * 18 - dir * 6
				local a, b = 1 - u, u
				local pos = p0 * a ^ 3 + p1 * 3 * a * a * b + p2 * 3 * a * b * b + p3 * b ^ 3
				local tan = (p1 - p0) * 3 * a * a + (p2 - p1) * 6 * a * b + (p3 - p2) * 3 * b * b
				tan = if tan.Magnitude > 1e-3 then tan.Unit else dir
				local side = tan:Cross(UP)
				side = if side.Magnitude > 1e-3 then side.Unit else right
				local up2 = side:Cross(tan)
				local ang = u * m.spin * 2 * math.pi
				local r = 1.4 * math.sin(math.pi * u)
				pos += (side * math.cos(ang) + up2 * math.sin(ang)) * r
				if m.body then
					m.body:SetSize(Vector3.new(0.9, 3.2, 0.9)) -- r1: big enough to read at the lane end
					m.body:PivotTo(CFrame.fromMatrix(pos - tan * 1.6, side, tan))
					m.body:SetTransparency(0)
				end
				if m.flame then
					m.flame:SetSize(Vector3.new(0.9, 2.0 + 0.7 * math.sin(t * 60 + m.wave), 0.9))
					m.flame:PivotTo(CFrame.fromMatrix(pos - tan * 1.5, side, -tan))
					m.flame:SetTransparency(0.05)
				end
				local puffEvery = if reduced then 0.1 else 0.05
				if trailV and t - m.lastPuff > puffEvery and not nearCamera(pos, 10) then
					m.lastPuff = t
					Flip.VolumePuff(trailV, pos - tan * 3.4, 0.3, 1)
				end
				airborne += 1
				m.top = math.max(m.top or 0, pos.Y - origin.Y)
			else
				hide(m.body)
				hide(m.flame)
			end
			if t >= m.landAt and not m.blasted then
				m.blasted = true
				if m.j ~= 0 and not reduced then
					blast(st, m.land, E_BLAST * 0.85, 0.9)
				end
			end
		end
		stamp(st, "missiles", airborne)
		-- the rolling line of blasts (one column per wave, Niagara blasts across) and the converging final blast
		local best = 0
		for w, c in columns do
			local k = easeOut(window(t, c.at - 0.02, c.at + 0.16), 2)
			local fade = window(t, c.at + 0.55, c.at + 1.0)
			local alpha = if t < c.at - 0.02 then 0 else 1 - fade
			local top = columnStep(c.col, t, k, alpha, 1 - window(t, c.at + 0.2, c.at + 0.6),
				smooth(window(t, c.at + 0.12, c.at + 0.3)) * (1 - fade))
			best = math.max(best, top)
			if t >= c.at and not c.fired then
				c.fired = true
				cue("MissileBlast", st, c.base)
				blast(st, c.base, E_BLAST * 1.2, 0.7) -- the white-orange flash and debris; the soft column is the body
				if w % 2 == 1 or not reduced then
					burst(st, "Impact", "DustSkirt", { at = CFrame.new(c.base + UP * 0.3), size = 12, lifetime = 0.6, color = TINT_RUSSET })
				end
			end
			local si = math.ceil(w * nScorch / waves)
			local sc = scorch[si]
			if sc and w == math.ceil(si * waves / nScorch) and t >= c.at then
				local mid = c.base - right * right:Dot(c.base - origin) -- r10: the scorch stays centred in the lane (law 10)
				local a0 = mid - right * width * 0.4
				sc(a0, mid + right * width * 0.4, 5, 1 - window(t, st.tailUntil - 0.5, st.tailUntil), 0.6 * (1 - window(t, c.at, c.at + 0.9)))
			end
		end
		do
			local k = easeOut(window(t, final.at - 0.02, final.at + 0.18), 2)
			local fade = window(t, final.at + 0.6, st.tailUntil - 0.1)
			local alpha = if t < final.at - 0.02 then 0 else 1 - fade
			local top = columnStep(final.col, t, k, alpha, 1 - window(t, final.at + 0.12, final.at + 0.5),
				smooth(window(t, final.at + 0.12, final.at + 0.3)) * (1 - fade))
			best = math.max(best, top)
			if t >= final.at and not final.fired then
				final.fired = true
				cue("MissileFinal", st, final.base)
				blast(st, final.base, E_FINAL * 1.1, 1.0)
				haze(st, final.base + UP * 12, 46, 1.6)
				burst(st, "Impact", "ShockRingGround", { at = CFrame.new(final.base + UP * 0.3), size = width * 1.6, lifetime = 0.7, color = TINT_FLOOR })
			end
		end
		stamp(st, "blasts", best)
		if soft then
			Soft.Flush(soft, t)
			if t >= st.tailUntil - 0.3 then
				Soft.End(soft)
			end
		end
		local front = origin + dir * (length * window(t, at, at + dur))
		moveLight(light, front + UP * 8, 2.2 * window(t, at - 0.05, at + 0.05) * (1 - window(t, at + dur + 0.2, st.tailUntil)))
		if t >= at and not st.hazed then
			st.hazed = true
			haze(st, origin + dir * length * 0.4 + UP * 10, 50, 1.6)
		end
		return t < st.tailUntil
	end)
end

-- F · Afterburner (RUSH, L-M, dash 70). The kite crouches, folds into the wing-suit tuck and the harness jets flare blue;
-- it crosses the lane in a blink (the server dash) as a jet-blue blur with a white-hot core. Its two wingtip jets burn a
-- pair of russet trails into the floor across the lane (the burn trail; residue, no hits), and behind the blur jet-blue
-- flame tongues 13 tall burst from the trails (white-hot cores), leaning back along the path, and burn down.
local F_TONGUE = 14.5

function Moves.F(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local length = fp.length or 70
	local width = fp.width or 20
	local reduced = st.quality == "Reduced"
	local r0 = st.releaseAt
	local at = (type(st.parts[1]) == "table" and st.parts[1].at) or st.contactAt
	local dur = math.max(0.1, sweepOf(st))
	local lateral = width * 0.3
	local trails = {}
	for s = -1, 1, 2 do
		trails[s] = newScorch(st, RUSSET)
	end
	local tongues = {}
	local per = if reduced then 3 else 5
	for s = -1, 1, 2 do
		for j = 1, per do
			table.insert(tongues, { side = s, along = (j - 0.5 + (if s > 0 then 0.25 else -0.1)) / per * length,
				body = mesh(st, "SpikeSingle", { material = NEON, color = JET, outline = false, size = SPIKE, cframe = PARK }),
				core = mesh(st, "SpikeSingle", { material = NEON, color = WHITE, outline = false, size = SPIKE, cframe = PARK }),
				h = F_TONGUE * (0.85 + 0.3 * hash(j * 2.7 + s)), fired = false })
		end
	end
	local blur = mesh(st, "StreakSheaf", { material = NEON, color = JET, outline = false, size = Vector3.one, cframe = PARK })
	local blurCore = mesh(st, "StreakSheaf", { material = NEON, color = WHITE, outline = false, size = Vector3.one, cframe = PARK })
	-- G02: the jet glow at the nozzle is an orb (jet-blue SphereShell, white core, ChargeOrb glow); the ball is the fallback
	local glowOrb = nil
	if Orb and Orb.Ready() then
		st.orbs = st.orbs or Orb.New({ castId = st.castId, quality = st.quality, speciesId = KIT_ID, colour = JET, core = WHITE, tint = TINT, onError = noteError })
		local ok, o = pcall(Orb.Add, st.orbs, { size = 2.2, core = 0.5, coreOff = 0.15, glow = 3.4, hero = true, life = math.max(0.5, st.tailUntil - st.windupAt + 0.2) })
		glowOrb = ok and o or nil
	end
	local glow = if glowOrb then nil else own(st, "Ball", JET, NEON, Vector3.one)
	local light = castLight(st, JET, 30)
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, r0 - 0.04))
		local dash = smooth(window(t, r0 - 0.05, r0 + 0.02)) * (1 - smooth(window(t, at + dur, at + dur + 0.25)))
		local brake = smooth(window(t, at + dur, at + dur + 0.12)) * (1 - smooth(window(t, at + dur + 0.3, st.tailUntil)))
		pose(motion, "legL", rot(-25, 0, 0), load)
		pose(motion, "legR", rot(-25, 0, 0), load)
		pose(motion, "spine", rot(-8, 0, 0), load)
		wings(motion, 20, 30, load * (1 - dash))
		lift(motion, -0.5, load * (1 - dash))
		tuck(motion, dash)
		turnBody(motion, -10, 0, dash)
		lift(motion, 1.0, dash)
		wings(motion, 50, -15, brake) -- flare to brake
		turnBody(motion, 22, 0, brake)
		pose(motion, "tail", rot(25, 0, 0), brake)
	end
	addLayer(st, function(t)
		local root = casterRoot(st)
		local casterPos = (root and root.Position) or origin
		local nozzle = nozzlePoint(st) or casterPos
		local charge = smooth(window(t, st.windupAt + 0.05, r0))
		if glowOrb then
			local on = charge * (1 - window(t, at + dur, at + dur + 0.2))
			if on > 0.02 then
				Orb.Place(glowOrb, nozzle, 0.8 + 1.4 * on, math.min(1, on * 1.2))
			else
				Orb.Hide(glowOrb)
			end
		end
		if glow then
			local on = charge * (1 - window(t, at + dur, at + dur + 0.2))
			glow.Size = Vector3.one * (0.8 + 1.4 * on)
			glow.CFrame = CFrame.new(nozzle)
			glow.Transparency = 1 - on
		end
		if t < r0 - 0.05 then
			if t >= st.windupAt + 0.12 and not st.flared then
				st.flared = true
				cue("JetsFlare", st, nozzle)
				sburst(st, "JetFlare", { at = cameraFacing(nozzle + dir * 1.5 + UP * 0.5), size = 18, lifetime = 0.5, color = TINT })
			end
			stamp(st, "jetCharge", charge)
			return true
		end
		if not st.launched then
			st.launched = true
			cue("Afterburner", st, origin)
			haze(st, origin + UP * 3, 22, 1.0)
			sburst(st, "JetFlare", { at = cameraFacing(origin + UP * 2), size = 30, lifetime = 0.55, color = TINT })
			burst(st, "Impact", "SpeedCone", { at = CFrame.lookAlong(origin + UP * 3, dir), size = 22, lifetime = 0.4, direction = dir })
		end
		local k = window(t, at - 0.02, at + dur)
		local frontAlong = math.max(1, length * k)
		local fade = window(t, at + dur + 0.25, st.tailUntil)
		for s, set in trails do
			local a = origin + right * s * lateral
			set(a, a + dir * frontAlong, 2.2, 1 - fade, 1 - window(t, at + dur, at + dur + 0.6))
		end
		stamp(st, "burnTrail", frontAlong * (1 - fade))
		local dashing = t < at + dur + 0.05
		if blur then
			if dashing then
				blur:SetSize(Vector3.new(8, 3.6, 24))
				blur:PivotTo(CFrame.lookAlong(casterPos - dir * 9 + UP * 1.2, dir))
				blur:SetTransparency(0.15)
			else
				hide(blur)
			end
		end
		if blurCore then
			if dashing then
				blurCore:SetSize(Vector3.new(3, 1.4, 16))
				blurCore:PivotTo(CFrame.lookAlong(casterPos - dir * 6 + UP * 1.2, dir))
				blurCore:SetTransparency(0.05)
			else
				hide(blurCore)
			end
		end
		local best = 0
		for _, tg in tongues do
			local base = origin + dir * tg.along + right * tg.side * lateral
			local passAt = at + dur * (tg.along / length) + 0.03
			if t < passAt or nearCamera(base, 18) then
				hide(tg.body)
				hide(tg.core)
			else
				local rise = easeOut(window(t, passAt, passAt + 0.1), 2)
				local burn = window(t, passAt + 0.25, passAt + 0.7)
				local h = tg.h * rise * (1 - 0.75 * burn) * (0.92 + 0.08 * math.sin(t * 40 + tg.along))
				local lean = (UP * 0.96 - dir * 0.28).Unit
				local side = lean:Cross(dir)
				side = if side.Magnitude > 1e-3 then side.Unit else right
				local alpha = (1 - burn * 0.6) * (1 - fade)
				if tg.body then
					tg.body:SetSize(Vector3.new(2.6, h, 1.6))
					tg.body:PivotTo(CFrame.fromMatrix(base, side, lean))
					tg.body:SetTransparency(1 - alpha)
				end
				if tg.core then
					tg.core:SetSize(Vector3.new(1.0, h * 0.6, 0.7))
					tg.core:PivotTo(CFrame.fromMatrix(base + UP * 0.1, side, lean))
					tg.core:SetTransparency(1 - alpha)
				end
				best = math.max(best, h * alpha)
				if not tg.fired then
					tg.fired = true
					if not reduced or tg.side > 0 then
						sburst(st, "JetFlare", { at = cameraFacing(base + UP * (tg.h * 0.5)), size = 22, lifetime = 0.5, color = TINT })
					end
				end
			end
		end
		stamp(st, "flameTongues", best)
		moveLight(light, (if dashing then casterPos else origin + dir * length) + UP * 4, 2.0 * (1 - fade) * charge)
		if t >= at + dur and not st.ended then
			st.ended = true
			cue("AfterburnerEnd", st, origin + dir * length)
			clawSpark(st, origin + dir * length + UP * 4, 22, 0.5)
			haze(st, origin + dir * length + UP * 4, 26, 1.1)
		end
		return t < st.tailUntil
	end)
end

-- R · Drone net (CAGE, MULTI: D-M then D-S, 25 ahead). The six drones leave the orbit and take position at the corners
-- of a hexagon round the disc, 18 up; laser lines link them (a top ring with white-hot cores, a middle and a bottom
-- ring, posts to the floor and one diagonal per face: a laser net 18 tall). On part 1 the net drags inward (Pull); it
-- contracts to the D-S edge by part 2 and closes (Stun): every node flashes, the net crushes in to 9 and burns out.
-- A gunmetal circle on the floor draws the disc edge (law 10). The camera and the caster stay outside the cage.
local R_HEIGHT = 18

function Moves.R(st)
	local origin, dir = frameOf(st)
	local fp = st.footprint or {}
	local parts = fp.parts or {}
	local R1 = (parts[1] and parts[1].radius) or 22
	local R2 = (parts[2] and parts[2].radius) or 16
	local center = typeof(parts[1] and parts[1].origin) == "Vector3" and parts[1].origin or (origin + dir * 25)
	local reduced = st.quality == "Reduced"
	local r0 = st.releaseAt
	local a1, a2 = partAt(st, 1), partAt(st, 2)
	local yaw0 = math.atan2(dir.X, dir.Z) + math.pi / 6 -- a flat side faces the caster
	local function radiusAt(t)
		local r = R1 * 1.07
		r += (R2 * 1.07 - r) * smooth(window(t, a1, a2))
		r += (9 - r) * smooth(window(t, a2, a2 + 0.25))
		return r
	end
	local function vertex(i, r, h)
		local a = yaw0 + (i - 1) * math.pi / 3
		return center + Vector3.new(math.sin(a), 0, math.cos(a)) * r + UP * h
	end
	local levels = if reduced then { R_HEIGHT, 1.2 } else { R_HEIGHT, R_HEIGHT * 0.5, 1.2 }
	local rings = {}
	for li, h in levels do
		rings[li] = { h = h, lines = {} }
		for i = 1, 6 do
			rings[li].lines[i] = newLaser(st, li == 1)
		end
	end
	local posts, diags = {}, {}
	for i = 1, 6 do
		posts[i] = newLaser(st, false)
		if not reduced then
			diags[i] = newLaser(st, false)
		end
	end
	local nFloor = if reduced then 8 else 12
	local floorSegs = {}
	for i = 1, nFloor do
		floorSegs[i] = own(st, "Block", SCORCH, SMOOTH, Vector3.one)
	end
	local light = castLight(st, JET, 36)
	local linkAt = a1 - 0.08
	st.flockPlace = function(i, t, default)
		local out = smooth(window(t, st.windupAt + 0.08, linkAt - 0.02))
		local back = smooth(window(t, st.tailUntil - 0.55, st.tailUntil - 0.15))
		local w = out * (1 - back)
		if w <= 0.001 then
			return nil
		end
		local target = vertex(i, radiusAt(t), R_HEIGHT + 0.6 + 0.3 * math.sin(t * 5 + i))
		local pos = default:Lerp(target, w)
		local a = yaw0 + (i - 1) * math.pi / 3
		local fwd = Vector3.new(math.cos(a), 0, -math.sin(a)) -- the tangent
		return pos, fwd, 1, 15
	end
	st.perform = function(t, motion)
		local rise = smooth(window(t, st.windupAt, r0)) * (1 - smooth(window(t, st.tailUntil - 0.5, st.tailUntil)))
		local clap = smooth(window(t, a2 - 0.12, a2)) * (1 - smooth(window(t, a2 + 0.3, a2 + 0.7)))
		lift(motion, 1.6, rise)
		hover(motion, t, rise * (1 - clap), 7)
		wings(motion, 40, -5, rise * (1 - clap))
		pose(motion, "head", rot(-14, 0, 0), rise)
		pose(motion, "tail", rot(10, 0, 0), rise)
		pose(motion, "legL", rot(25, 0, 0), rise)
		pose(motion, "legR", rot(25, 0, 0), rise)
		wings(motion, 30, -35, clap) -- the wings sweep forward and close: the net shuts
		turnBody(motion, -8, 0, clap)
	end
	addLayer(st, function(t)
		local link = easeOut(window(t, linkAt, a1 + 0.02), 2)
		local off = window(t, a2 + 0.45, st.tailUntil - 0.5)
		local flicker = if off > 0 then (if math.sin(t * 70) > 0 then 1 else 0.4) else 1
		local alpha = link * (1 - off) * flicker
		local r = radiusAt(t)
		for li, ring in rings do
			for i, l in ring.lines do
				local a = vertex(i, r, ring.h)
				local b = vertex(i % 6 + 1, r, ring.h)
				setLaser(l, a, a:Lerp(b, link), if li == 1 then 0.7 else 0.5, alpha)
			end
		end
		for i, l in posts do
			local top = vertex(i, r, R_HEIGHT)
			setLaser(l, top, top:Lerp(vertex(i, r, 0.2), link), 0.55, alpha)
		end
		for i, l in diags do
			local a = vertex(i, r, R_HEIGHT)
			setLaser(l, a, a:Lerp(vertex(i % 6 + 1, r, 1.2), link), 0.4, alpha * 0.85)
		end
		stamp(st, "laserNet", R_HEIGHT * alpha)
		-- the disc edge on the floor: a gunmetal circle at the footprint radius (R1 to R2 with the parts)
		local fr = if t < a2 then R1 else R2
		local ffade = if t < linkAt then 0 else 1 - window(t, a2 + 0.4, st.tailUntil)
		local chord = 2 * fr * math.sin(math.pi / nFloor) * 1.04
		for i, seg in floorSegs do
			if seg then
				if ffade <= 0.003 then
					seg.Transparency = 1
				else
					local a = (i - 0.5) / nFloor * 2 * math.pi
					local radial = Vector3.new(math.sin(a), 0, math.cos(a))
					seg.Size = Vector3.new(1.2, 0.08, chord)
					seg.CFrame = CFrame.lookAlong(center + radial * (fr - 0.6) + UP * 0.12, radial:Cross(UP))
					seg.Transparency = 1 - 0.85 * ffade
				end
			end
		end
		moveLight(light, center + UP * 10, 0.9 * alpha) -- r2: 2.0 lit the whole floor (cover 0.59)
		if t >= a1 and not st.linked then
			st.linked = true
			cue("NetLink", st, center)
			for i = 1, 6, if reduced then 2 else 1 do
				clawSpark(st, vertex(i, r, R_HEIGHT), 14, 0.45)
			end
			haze(st, center + UP * 8, 30, 1.4)
		end
		if t >= a2 and not st.closed then
			st.closed = true
			cue("NetClose", st, center)
			for i = 1, 6 do
				clawSpark(st, vertex(i, R2 * 1.07, R_HEIGHT * 0.5), 20, 0.5)
			end
			sburst(st, "LaserStrafe", { at = CFrame.new(center + UP * 0.3), size = 40, lifetime = 0.6, color = TINT })
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(center + UP * 0.3), size = R2 * 2, lifetime = 0.6, color = TINT_FLOOR })
		end
		return t < st.tailUntil
	end)
end

-- ── Q set piece: a dusk steel-grey sky, one per client ───────────────────────────────────────────────────────
-- Through the shared SkySetPiece arbiter (b4sky, 2 Dec): it captures the base once for every overlapping sky cast and
-- restores it when the last one ends.
local SkySetPiece = optional(controllers, "SkySetPiece")
local ashSky = nil
local function acquireSky(st, center)
	if ashSky and not ashSky.done then
		if st.tailUntil > ashSky.untilAt then
			ashSky.untilAt = st.tailUntil
		end
		return ashSky
	end
	local sk = { center = center, startAt = st.windupAt + 0.15, fullAt = st.releaseAt - 0.15, untilAt = st.tailUntil,
		reduced = st.quality == "Reduced" }
	local piece = SkySetPiece and SkySetPiece.Push("S58") or nil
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
	sk.lightB = piece:Base("Lighting", "Brightness")
	sk.outdoor = piece:Base("Lighting", "OutdoorAmbient")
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
	local near = 1 - clamp01((d - 130) / 60)
	local amount = math.min(on, 1 - off) * near
	sk.amount = amount
	-- Dusk steel-grey: the scene a step darker and cooler, colour pulled toward steel blue-grey, a dusky mauve-grey
	-- horizon in the Atmosphere. The jet-blue formation and its red/white running lights carry the colour (lead look);
	-- darkened through Lighting (Brightness, OutdoorAmbient), never a heavy Atmosphere: r3's density 0.28 fogged the far
	-- formation to beige, so the Atmosphere only tints (density <= 0.1) and the grade stays light.
	local a = sk.atmo
	sk.piece:Set({
		Lighting = {
			Brightness = if type(sk.lightB) == "number" then sk.lightB * (1 - (if sk.reduced then 0.25 else 0.45) * amount) else nil,
			OutdoorAmbient = if typeof(sk.outdoor) == "Color3" then sk.outdoor:Lerp(Color3.fromRGB(96, 104, 124), amount) else nil,
		},
		ColorCorrection = { Saturation = -0.15 * amount, Brightness = (if sk.reduced then -0.02 else -0.04) * amount,
			Contrast = 0.15 * amount, TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(240, 244, 252), amount) }, -- r11: a deeper tint greyed the white-hot cores
		Atmosphere = a and {
			Color = a.Color:Lerp(Color3.fromRGB(128, 136, 152), amount),
			Decay = a.Decay:Lerp(Color3.fromRGB(92, 84, 104), amount),
			Haze = a.Haze + (math.min(a.Haze, 0.5) - a.Haze) * amount,
			Glare = a.Glare + (0 - a.Glare) * amount,
			Density = a.Density + (math.min(a.Density, 0.1) - a.Density) * amount,
		} or nil,
	})
end

-- Q · Air superiority (DIVE, MULTI: three L-L lanes through the field centre at turns 90, -30 and 210, then the D-XL
-- dive-in). Timeline and framing in the PROGRESS Decisions.
-- Wind-up: the sky turns dusk steel-grey; the drones launch from beside and beyond the caster (never between it and
-- the camera) and climb into three chevron wedges of jet-blue deltas, stacked in depth over the far side of the field
-- (tips 22, 32 and 44 up, 6 / 28 / 58 past the field centre), heading across the view three-quarter, with the far
-- flock's running lights (DroneSwarm) behind them; the kite (or, on a manual cast, a russet lead craft) at the point of
-- the first wedge. Identity beat: the formation complete over the field, release -0.15 .. contact -0.25.
-- Runs 1-3 (parts 1-3, sweep 0.4 each): the formation swoops in, the kite leading, and strafes the lane at 14 up, each
-- wedge trailing the last; lasers from the drones stitch a carpet down the lane (LaserStrafe at the front, missile
-- bursts, a scorch with a jet line growing along the lane = the drawn edge), then it pulls up and turns onto the next
-- lane. Fourth pass (part 4): the kite drops to ground level through the middle (the server dive) and every drone dives
-- in after it, converging on the field centre: a white star, jet-blue radial streaks, three fire columns 26 tall and a
-- ring of missile blasts; the tail burns out under gunmetal haze and the sky returns.
local Q_WEDGE = 4 -- hero drones per wedge (Full); Reduced 3 (rework r1: each drone is 7 own parts at Full, cap 100)
local Q_RUN_ALT = 18 -- strafing altitude (r2: the runs cross ~22 ahead of the camera after the dive)
local Q_COLUMN = 26

function Moves.Q(st)
	local fp = st.footprint or {}
	local partsFp = fp.parts or {}
	local p4 = partsFp[4] or {}
	local center = typeof(p4.origin) == "Vector3" and p4.origin or (typeof(fp.origin) == "Vector3" and fp.origin) or (st.origin or Vector3.zero)
	local fieldR = p4.radius or 40
	local reduced = st.quality == "Reduced"
	local w0, r0 = st.windupAt, st.releaseAt
	local origin, dir = frameOf(st)
	local at = {}
	for i = 1, 4 do
		at[i] = partAt(st, i)
	end
	local runs = {}
	for k = 1, 3 do
		local lf = partsFp[k] or {}
		local d = (typeof(lf.direction) == "Vector3" and unitFlat(lf.direction, dir)) or dir
		local L = lf.length or 80
		local o = typeof(lf.origin) == "Vector3" and lf.origin or (center - d * L * 0.5)
		runs[k] = { d = d, o = o, L = L, w = lf.width or 22, at = at[k], dur = 0.4, right = rightOf(d),
			scorch = newScorch(st, if reduced then false else JET_BLUE, 0.3), lastBurst = -1, blasts = {} }
	end
	local sky = acquireSky(st, center)
	if sky then
		sky.fullAt = math.max(sky.startAt + 0.2, r0 - 0.15)
	end
	local toCam = towardCamera(center)
	local far = -toCam
	local across = Vector3.new(-toCam.Z, 0, toCam.X)
	local floorY = center.Y
	local hID = (across * 0.82 + far * 0.57).Unit

	-- The wedges (identity layout): tips stacked in depth and height over the far side of the field.
	local nPer = if reduced then 3 else Q_WEDGE
	-- Rework r1 (lead ruling 3 Dec 21:xx): the wedges came down into the upper middle of the frame and closer, with
	-- big deltas: tips 16 / 22 / 28 up at ~70 / 95 / 120 from the gate camera (the field centre is ~58 from it), the
	-- arms climbing steeply so the rear wedge's top passes 45 (it may clip the frame top: never shrink), standing on
	-- thin grey contrails rooted to the floor (the floor-supported top, r1 ruling).
	local tipsID = {
		center + far * 12 - across * 16 + UP * 16,
		center + far * 37 + across * 18 + UP * 22,
		center + far * 62 - across * 4 + UP * 28,
	}
	-- r7: the caster dives to the centre at release +1.6, and the follow camera with it (22 behind the centre), so the
	-- formation stands far enough beyond the centre to stay in frame from both camera spots (visible top ~13 + 0.25 D).
	-- r4: the rear wedge pushed to ~150 from the camera so its 46+ tip stays in frame (the visible top at distance D is
	-- ~13 + 0.25 D); spans grow with depth so the far wedge still reads as deltas (4.2 / 5.6 / 9.0)
	local wedgeSpan = { 10.0, 11.0, 12.0 } -- r1: each delta several studs, an aircraft at 70-120 studs
	local function slotOffset(j, h, wdg)
		-- j = 0 the tip; then alternating arms trailing back, each arm climbing a little and spreading (a chevron that
		-- faces the camera when the heading runs across the view).
		if j == 0 then
			return Vector3.zero
		end
		local row = math.ceil(j / 2)
		local s = if j % 2 == 1 then 1 else -1
		local r = h:Cross(UP)
		r = if r.Magnitude > 1e-3 then r.Unit else across
		local sc = wedgeSpan[wdg or 1] / 3.1
		-- r1: both arms trail back, spread and climb (the chevron stands up toward the camera; the rear wedge tops 45+)
		return (-h * (row * 3.0) + r * (s * row * 2.4) + UP * (row * (if wdg == 3 then 2.3 else 1.7))) * sc
	end
	local drones = {}
	for wdg = 1, 3 do
		for j = 0, nPer - 1 do
			local i = #drones + 1
			drones[i] = {
				wedge = wdg, j = j,
				d = newDrone(st, { span = wedgeSpan[wdg] * (if j == 0 then 1.15 else 1), lights = true, white = true, edges = true, trail = true }),
				launch = center - far * 30 + far * (3 + (i % 3) * 2) + across * ((if i % 2 == 0 then 1 else -1) * (4 + (i % 5) * 2.2)),
				riseAt = w0 + 0.12 + 0.55 * ((i - 1) / (3 * nPer)),
				arrive = at[4] - 0.14 + 0.16 * hash(i * 1.7),
				phase = hash(i * 3.3),
			}
		end
	end
	-- launch points (r2): each drone lifts off from the floor under and behind its slot and climbs on a white contrail
	-- that stays rooted to the floor until the formation swoops into run 1: the formation visibly rises from the field
	-- (parallel climbing trails, never a fan from the caster) and stands on its trails.
	for _, dr in drones do
		local slot = tipsID[dr.wedge] + slotOffset(dr.j, hID, dr.wedge)
		local foot = slot - hID * 26 -- rw1: slanted climb trails (straight-up trails read as poles under umbrellas)
		dr.launch = Vector3.new(foot.X, floorY + 0.3, foot.Z)
	end
	local craft = nil
	if st.kind ~= "pet" then
		craft = newDrone(st, { span = 6, top = RUSSET, lights = false })
	end

	local function wedgeTips(h, lead)
		-- run layout: wedge B trails A by 10 and climbs 5, C trails by 20 and climbs 10, offset to either side
		local r = h:Cross(UP)
		r = if r.Magnitude > 1e-3 then r.Unit else across
		return { lead, lead - h * 10 + UP * 5 + r * 8, lead - h * 20 + UP * 10 - r * 8 }
	end
	local function runPose(k, t)
		local run = runs[k]
		local u = clamp01((t - run.at) / run.dur)
		local lead = run.o + run.d * (run.L * (u * 1.25 - 0.08)) + UP * (Q_RUN_ALT + (floorY - center.Y))
		return wedgeTips(run.d, Vector3.new(lead.X, floorY + Q_RUN_ALT, lead.Z)), run.d
	end
	local function layoutPos(dr, tips, h)
		return tips[dr.wedge] + slotOffset(dr.j, h, dr.wedge)
	end
	-- the pose of a drone at time t: identity (with the rise), runs, swoops between them, then the dive-in.
	local function dronePose(dr, t)
		local idPos = layoutPos(dr, tipsID, hID)
		local function arcBlend(a, b, u)
			u = smooth(u)
			return a:Lerp(b, u) + UP * (10 * math.sin(math.pi * u))
		end
		if t < at[1] - 0.06 then
			if t < dr.riseAt then
				return nil
			end
			local u = clamp01((t - dr.riseAt) / 0.7)
			local e = easeOut(u, 2)
			local p0, p3 = dr.launch, idPos
			local p1 = p0 + UP * 16
			local a, b = 1 - e, e
			local pos = p0 * (a * a) + p1 * (2 * a * b) + p3 * (b * b)
			local tan = (p1 - p0) * (2 * a) + (p3 - p1) * (2 * b)
			-- rw1: banked toward the camera so the lit top and the steel leading edges face it (flat deltas seen from
			-- below read as umbrellas)
			local f = if u < 1 and tan.Magnitude > 0.1 then tan.Unit:Lerp(hID, e) else hID
			local rgt = f:Cross(UP)
			local side = if rgt.Magnitude > 1e-3 and rgt.Unit:Dot(toCam) > 0 then 1 else -1
			return pos, f, math.min(1, u * 4), -side * 50
		end
		local schedule = {
			{ from = at[1] - 0.06, to = at[1] + 0.02, prev = function()
				return idPos, hID
			end, k = 1 },
			{ from = at[1] + 0.42, to = at[2] - 0.02, k = 2 },
			{ from = at[2] + 0.42, to = at[3] - 0.02, k = 3 },
		}
		for idx, s in schedule do
			if t < s.to then
				local aPos, aH
				if s.prev then
					aPos, aH = s.prev()
				else
					local tips, h = runPose(s.k - 1, s.from)
					aPos, aH = layoutPos(dr, tips, h), h
				end
				local tips, h = runPose(s.k, s.to)
				local bPos = layoutPos(dr, tips, h)
				local u = window(t, s.from, s.to)
				local pos = arcBlend(aPos, bPos, u)
				return pos, aH:Lerp(h, smooth(u)), 1, (if idx > 1 then 35 else 0) * math.sin(math.pi * u)
			end
			local k = s.k
			if t < runs[k].at + 0.42 and (idx == 3 or t < schedule[idx + 1].from) then
				local tips, h = runPose(k, t)
				return layoutPos(dr, tips, h), h, 1, 0
			end
		end
		-- the dive-in: from the end of run 3, up and over, then down onto the field centre
		local tips, h = runPose(3, at[3] + 0.42)
		local p0 = layoutPos(dr, tips, h)
		local start = at[3] + 0.42
		if t >= dr.arrive then
			return nil
		end
		local u = clamp01((t - start) / math.max(0.1, dr.arrive - start))
		local target = center + UP * 0.6 + across * ((dr.phase - 0.5) * 8)
		local p1 = p0 + UP * 10 + h * 8
		local a, b = 1 - u, u
		local pos = p0 * (a * a) + p1 * (2 * a * b) + target * (b * b)
		local tan = (p1 - p0) * (2 * a) + (target - p1) * (2 * b)
		return pos, (if tan.Magnitude > 0.1 then tan.Unit else h), 1, 0
	end
	local function kitePose(t)
		-- the lead: ahead of wedge A's tip, the formation's heading; drops to the field centre on the fourth pass
		local pos, h = nil, hID
		if t < at[1] - 0.06 then
			local rise = smooth(window(t, w0 + 0.25, r0 - 0.15))
			local root = casterRoot(st)
			local cp = (root and root.Position) or st.origin or center
			pos = cp:Lerp(tipsID[1] + hID * 5, rise)
			return pos, hID, rise
		end
		local lead = drones[1]
		if t < at[3] + 0.42 then
			local p, f = dronePose(lead, t)
			if p then
				return p + (f or hID) * 5, f or hID, 1
			end
		end
		local tips, hh = runPose(3, at[3] + 0.42)
		local u = window(t, at[3] + 0.42, at[4])
		pos = (tips[1] + hh * 5):Lerp(center + UP * 1.5, smooth(u))
		return pos, (center - (tips[1] + hh * 5)).Unit, 1 - window(t, at[4] - 0.1, at[4] + 0.05)
	end

	-- lasers (a pool assigned to the leading drones of each wedge)
	local nLaser = if reduced then 6 else 7
	local lasers = {}
	for i = 1, nLaser do
		lasers[i] = { l = newLaser(st, false), drone = nil, phase = hash(i * 5.1) }
	end
	do
		local n = 0
		for _, dr in drones do
			if dr.j <= (if reduced then 1 else 4) and n < nLaser then
				n += 1
				lasers[n].drone = dr
			end
		end
	end
	-- r1: the dive's fire columns are soft (FireBank smoke body + fire folds over a dark PillarColumn core)
	-- G02: the shared fire column (as E since F2), same cells as the old inline path (34 smoke, 20 flame)
	local soft = Soft and Soft.New({ castId = st.castId, quality = st.quality, speciesId = KIT_ID, floorY = st.floorY, library = LIB,
		smoke = if Species and Species.FireBank then "FireBank" else "GunmetalHaze", hot = if Species and Species.FireBank then "FireBank" else "MissileBlast",
		hotTint = FIRE, warning = warningOpacity, onError = noteError })
	local columns = {}
	for i = 1, (if reduced then 1 else 3) do
		-- r3: beyond the landing point, away from the camera (which follows the dive to ~22 behind the centre)
		local spot = center + far * (16 + 6 * (i - 1)) + across * ((i - 2) * 12)
		local h = Q_COLUMN * (if i == 2 or reduced then 1 else 0.8)
		local col = soft and Soft.Column(soft, { base = spot, height = h, width = if i == 2 then 9 else 8, seed = 20 + i, smoke = SMOKE, fire = FIRE,
			cell = 34, flameCell = 20, core = mesh(st, "PillarColumn", { material = SMOOTH, color = GUNMETAL, outline = false, size = Vector3.one, cframe = PARK }) })
		columns[i] = { col = col, base = spot }
	end
	local light = castLight(st, JET, 60)

	-- The formation, the kite or lead craft, and the sky flock.
	st.flockPlace = function(i, t, default)
		local it = st.flockItems and st.flockItems[i]
		if it and it.seat then
			return nil -- seated drones stay over their enemies and fire their shot
		end
		return false -- the free flock joins the formation
	end
	st.perform = function(t, motion)
		local model = st.model or companionModel(st.userId)
		st.model = model
		if not model or not model.PrimaryPart then
			return
		end
		local pos, h, w = kitePose(t)
		local fly = (w or 0) * (1 - smooth(window(t, at[4] - 0.2, at[4])))
		if pos and fly > 0.001 then
			local mf = model.PrimaryPart.CFrame
			local localPos = mf:PointToObjectSpace(pos)
			local ld = mf:VectorToObjectSpace(h)
			local yaw = math.atan2(-ld.X, -ld.Z)
			local pitch = math.asin(math.clamp(ld.Y, -1, 1))
			local turn = CFrame.new(localPos * fly) * CFrame.identity:Lerp(CFrame.Angles(pitch, yaw, 0), fly)
			motion.root = if motion.root then turn * motion.root else turn
		end
		local climb = smooth(window(t, w0, w0 + 0.4)) * (1 - smooth(window(t, at[1] - 0.3, at[1] - 0.1)))
		wings(motion, 45 * math.sin(t * 9), 0, climb)
		pose(motion, "head", rot(14, 0, 0), climb)
		pose(motion, "tail", rot(10, 0, 0), climb)
		local strafe = smooth(window(t, at[1] - 0.25, at[1])) * (1 - smooth(window(t, at[4] - 0.05, at[4] + 0.1)))
		tuck(motion, strafe)
		local landed = smooth(window(t, at[4], at[4] + 0.2)) * (1 - smooth(window(t, st.tailUntil - 0.6, st.tailUntil)))
		wings(motion, 60, -20, landed) -- mantles over the impact
		pose(motion, "head", rot(-10, 0, 0), landed)
		pose(motion, "legL", rot(20, 0, 0), landed)
		pose(motion, "legR", rot(20, 0, 0), landed)
	end

	addLayer(st, function(t)
		local top = 0
		local shown = 0
		for _, dr in drones do
			local pos, fwd, alpha, roll = dronePose(dr, t)
			if pos and (nearCamera(pos, 24) or (alpha or 0) <= 0.003) then
				pos = nil
			end
			if dr.d then
				local climb = t < at[1] - 0.06 -- r7: the identity holds to contact -0.06
				dr.d.trailFrom = if climb then dr.launch else nil
				dr.d.trailAlpha = 1 - 0.6 * window(t, at[1] - 0.3, at[1] - 0.06)
			end
			setDrone(dr.d, pos, fwd, roll or 0, if pos then (alpha or 1) else 0, t)
			dr.pos = pos
			if pos then
				shown += 1
				top = math.max(top, pos.Y - floorY)
			end
			if not pos and t >= dr.arrive and not dr.landed then
				dr.landed = true
				if dr.j % 3 == 0 then
					clawSpark(st, center + UP * 1.5 + across * ((dr.phase - 0.5) * 8), 14, 0.4)
				end
			end
		end
		stamp(st, "formation", top)
		stamp(st, "drones", shown)
		-- the lead: the kite itself on a pet cast (its performance), a russet lead craft on a manual cast
		if craft then
			local pos, h, w = kitePose(t)
			setDrone(craft, pos, h, 0, (w or 0) * (1 - window(t, at[4] - 0.05, at[4] + 0.05)), t)
		end
		-- the far flock's running lights behind the wedges
		if t >= w0 + 0.45 and not st.swarm then
			st.swarm = true
			local spots = if reduced then { tipsID[2] + far * 12 } else { tipsID[1] + far * 18 + UP * 6, tipsID[2] + far * 16 + UP * 4, tipsID[3] + far * 14 }
			for _, p in spots do
				sburst(st, "DroneSwarm", { at = cameraFacing(p), size = 64, loopFor = math.max(0.5, at[3] + 0.4 - t), color = TINT_LIGHTS })
			end
		end
		if t >= w0 + 0.12 and not st.climbCue then
			st.climbCue = true
			cue("FormationRise", st, center)
		end
		return t < st.tailUntil
	end)

	-- The runs: laser carpets, strafe sheets, missile bursts and the scorch along each lane.
	addLayer(st, function(t)
		local firing = 0
		for k, run in runs do
			local u = window(t, run.at, run.at + run.dur)
			local live = t >= run.at - 0.02 and t < run.at + run.dur + 0.04
			local front = run.o + run.d * (run.L * u)
			local fade = window(t, st.tailUntil - 0.8, st.tailUntil)
			run.scorch(run.o, run.o + run.d * math.max(0.5, run.L * u), run.w * 0.88, if t < run.at then 0 else 1 - fade,
				0.5 * (1 - window(t, run.at + run.dur, run.at + run.dur + 0.8)))
			stamp(st, "laneScorch" .. k, run.L * u * (1 - fade))
			if live then
				if t - run.lastBurst > (if reduced then 0.14 else 0.08) then
					run.lastBurst = t
					sburst(st, "LaserStrafe", { at = CFrame.lookAlong(Vector3.new(front.X, floorY + 0.25, front.Z), run.d), size = 48, lifetime = 0.55, color = TINT })
				end
				for b = 1, (if reduced then 2 else 3) do
					local bu = b / 3.5
					if u >= bu and not run.blasts[b] then
						run.blasts[b] = true
						local p = run.o + run.d * (run.L * bu) + run.right * ((if b % 2 == 0 then 1 else -1) * run.w * 0.25)
						blast(st, Vector3.new(p.X, floorY, p.Z), 14, 0.9)
					end
				end
			end
			if t >= run.at and not run.cued then
				run.cued = true
				cue("StrafeRun" .. k, st, front)
			end
		end
		-- lasers from the leading drones down to the lane under them, kept inside the lane (law 10)
		local active = nil
		for k, run in runs do
			if t >= run.at - 0.02 and t < run.at + run.dur + 0.04 then
				active = run
			end
		end
		for _, lz in lasers do
			local dr = lz.drone
			local on = active and dr and dr.pos and ((t * 11 + lz.phase * 7) % 1) < 0.7
			if on then
				local rel = dr.pos - active.o
				local along = math.clamp(rel:Dot(active.d) + 3, 0, active.L)
				local lat = math.clamp(rel:Dot(active.right), -active.w * 0.42, active.w * 0.42)
				local hit = active.o + active.d * along + active.right * lat
				setLaser(lz.l, dr.pos, Vector3.new(hit.X, floorY + 0.2, hit.Z), 0.45, 1)
				firing += 1
			else
				setLaser(lz.l, nil, nil, 0, 0)
			end
		end
		stamp(st, "laserCarpet", firing)
		local runLight = if active then 2.4 else 0
		local lp = if active then active.o + active.d * (active.L * window(t, active.at, active.at + active.dur)) + UP * 10 else center + UP * 10
		moveLight(light, lp, runLight + 3.0 * window(t, at[4] - 0.03, at[4]) * (1 - window(t, at[4] + 0.2, at[4] + 1.0)))
		return t < st.tailUntil
	end)

	-- The fourth pass: every drone dives in; the impact, columns and the tail.
	addLayer(st, function(t)
		local best = 0
		for i, c in ipairs(columns) do
			local c0 = at[4] + 0.02 * i
			local k = easeOut(window(t, c0, c0 + 0.2), 2)
			local fade = window(t, at[4] + 0.9, st.tailUntil - 0.4)
			local alpha = if t < at[4] then 0 else 1 - fade
			local top = if c.col then Soft.ColumnStep(c.col, k, alpha, 1 - window(t, c0 + 0.12, c0 + 0.5),
				smooth(window(t, c0 + 0.12, c0 + 0.3)) * (1 - fade)) else 0
			best = math.max(best, top)
		end
		stamp(st, "diveColumns", best)
		if soft then
			Soft.Flush(soft, t)
			if t >= st.tailUntil - 0.3 then
				Soft.End(soft)
			end
		end
		if t >= at[4] and not st.impact then
			st.impact = true
			cue("DiveImpact", st, center)
			sburst(st, "DiveImpact", { at = CFrame.new(center + UP * 0.25), size = fieldR * 2 * 100 / 60, lifetime = 1.0, color = TINT })
			local n = if reduced then 3 else 6
			for i = 1, n do
				local a = (i - 0.5) / n * 2 * math.pi
				blast(st, center + Vector3.new(math.cos(a), 0, math.sin(a)) * fieldR * 0.6, 18, 1.0)
			end
			haze(st, center + UP * 10, 80, 2.0)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(center + UP * 0.3), size = fieldR * 2, lifetime = 0.9, color = TINT_FLOOR })
		end
		return t < st.tailUntil
	end)
end

-- ── Event handling ───────────────────────────────────────────────────────────────────────────────
local recent = {}
S58.Recent = recent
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
	st.drones = dronesOf(st)
	-- Wing-suit and drones: the six-drone flock on every cast; seated drones fire their shots (hook op "drones").
	do
		local ok, err = pcall(flockLayer, st)
		if not ok then
			noteError(err)
		end
	end
	local move = Moves[st.slot]
	if move then
		local ok, err = pcall(move, st)
		if not ok then
			noteError(err)
			warn("[S58] " .. tostring(err))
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
		S58.Stats.poseMicros += us
		S58.Stats.poseFrames += 1
		S58.Stats.poseMaxMicros = math.max(S58.Stats.poseMaxMicros, us)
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
	if not S58.frozen then
		local ok, err = pcall(stepSky, now)
		if not ok then
			noteError(err)
		end
	end
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function S58.Start()
	if started then
		return
	end
	started = true
	S58.connections = {}
	RunService:BindToRenderStep("S58SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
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
		if not remote or S58.stopped then
			return
		end
		S58.connections[#S58.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
			local ok, err = pcall(onEvent, kind, payload)
			if not ok then
				stats.errors += 1
				stats.lastError = tostring(err)
			end
		end)
	end)
	-- Warm the sheets this kit plays (sheets requested while the switch is off are warmed when it turns on, v236).
	if Flip and Flip.Preload then
		local list = { { "Impact", "ImpactFlash" }, { "Impact", "SpeedCone" }, { "Impact", "ShockRingGround" },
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

function S58.Debug()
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
	return { stats = stats, pose = S58.Stats, live = live, sky = ashSky ~= nil,
		species = Species ~= nil, speciesEffects = Species and (function()
			local out = {}
			for k in Species do
				table.insert(out, k)
			end
			return out
		end)() or nil }
end

-- Studio capture helper: wait for the next S58 cast of `slot` (optionally `kind` "avatar"/"pet"), then freeze the
-- Cast Director clock (which also holds these layers) at st[field] + offset. Returns the cast's clocks.
function S58.WaitFreeze(slot, field, offset, kind, timeout)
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
		S58.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

function S58.FreezeAt(castId, field, offset)
	local st = casts[castId]
	if not IS_STUDIO or not st then
		return { error = "no cast" }
	end
	if Director and Director.Thaw then
		Director.Thaw()
	end
	S58.frozen = false
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	local deadline = os.clock() + 10
	while clockOf(castId) < target and os.clock() < deadline do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		S58.frozen = true
	end
	return { castId = castId, frozenAt = clockOf(castId) - st.windupAt }
end

function S58.Thaw()
	S58.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy (bindings, listeners, live casts, the ash sky, hidden bodies) and require a fresh clone.
function S58.Stop()
	S58.stopped = true
	RunService:UnbindFromRenderStep("S58SpeciesLayers")
	for _, c in S58.connections or {} do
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

function S58.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	S58.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("S58StudioBridge")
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

function S58.LayerLog(castId)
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
function S58.Probe(effect, at, size)
	if not IS_STUDIO or not Flip then
		return nil
	end
	local ok, h = pcall(Flip.Burst, LIB, effect or "FireBurst", { at = CFrame.new(at or Vector3.new(10, 10, 340)), size = size or 40, castId = "l18probe",
		quality = "Full", speciesId = KIT_ID, color = TINT, loopFor = 3 })
	return { ok = ok, handle = ok and h ~= nil, err = (not ok) and tostring(h) or nil, budget = Flip.Budget and Flip.Budget("l18probe") }
end

-- Studio bench: re-pose cost of n S58 atlas bodies with a full cast pose (the re-pose is per S58 body only).
function S58.Bench(n, frames)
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

S58.Moves = Moves

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("S58StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "S58StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = S58[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

S58.Start()

return S58
