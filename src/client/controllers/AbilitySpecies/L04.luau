--!nonstrict
-- L04 Ashbell species layers for the pet ability overhaul (Phase 4 batch 6, claude-ability-l04-1203).
--
-- Kit: Shared.Pets.AbilityKits.L04 (roster-4 "L04 Ashbell": magma, American toad, Tier 2, Heavy, ash grey and ember red).
-- This module draws what is specific to the species on top of the Cast Director's shared spectacle stack: lobbed balls
-- of foaming ash that burst into cauliflower billows with embers inside (M1, a mushroom billow for the finisher); a
-- pyroclastic bank 24 tall, dark soot lobes with ember folds, rolling down the lane on the server sweep and rearing into
-- a breaking crest at its end (E, Tier 2 second set piece), with a smouldering ash carpet behind it; an ash geyser that
-- carries the toad 25 up and a hot pumice raft that slams down under it (F); vents across the fan that throw up columns
-- of foam ash 18 tall in two waves (R); and the Caldera foam set piece (Q): the floor ahead cracks and sinks into a
-- glowing caldera, a giant warty ash toad swells in it to 15 across, bursts into a 70-tall pale pumice-foam eruption
-- column with a soot core and crimson lightning forks, pumice bombs crater the field, and grey foam floods out and sets.
-- Hook: abilityKit.hook.wind (S01's spend + scale, counter Pressure): the throat sac (a species part on the pet's throat,
-- or an ash pouch on the avatar's hand) swells with every move; a venting cast throws an eruption column from the
-- throat and draws every hero x scale. The sac exists only inside a cast and is freed at End (client only, no rig edit).
-- Plain parts come from a small own pool, the Niagara layers play through AbilityFlipbookPlayer (shared Energy/Impact
-- bakes plus the species bakes in Shared.Vfx.L04AshbellNiagara, registered as AbilityLibrary.Ashbell), and the pet
-- performance re-poses the AtlasPetRig toad. The avatar's body belongs to the universal cast clip (AvatarCastAnimator).
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "L04". It listens to EchowingNet.CastFX itself; the Cast Director loads it
-- from controllers/AbilitySpecies. Plumbing from the batch 5 atlas template (J3 Reduced fix, K3 law 11, SkySetPiece).
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at, tailUntil) on
-- CastDirector.Clock(castId), so hit-stop pauses these layers with the rest of the cast; casts end on the cast clock.
-- Ownership in motion: the sac/pouch, the vent column, the geyser top and the pumice raft follow the caster every frame;
-- lobbed balls, billows, the bank, the R columns, the caldera, the giant toad, the column, bombs and foam stay at their
-- server positions.
--
-- Performance: keyed by anatomical channel through CHANNEL (channel -> atlas group), so a rebuilt rig is a map edit.
-- Studio entry: L04.Debug(), L04.WaitFreeze(...), L04.FreezeAt(...), L04.Thaw(), L04.LayerLog(), L04.Bench(n, frames),
-- L04.Stats (poseMicros / poseFrames / poseMaxMicros).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local L04 = {}

local KIT_ID = "L04"
local LIB = "Ashbell" -- species Niagara library (L04AshbellNiagara, registered at module start)
local player = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local UP = Vector3.yAxis
local rad = math.rad
local PARK = CFrame.new(0, -4096, 0)

-- ── Species data (palette, tints, Niagara systems and the channel map) ─────────────────────────────────────────
-- Kit palette: core ember white-hot, saturated ember red (dark on the floor, J8), dark soot, complement ash grey.
-- FOAM is the Q's pale pumice foam (lead look), STONE the set foam and pumice, LAVA the Neon ember glow in folds,
-- cracks and vents, BOLT the Q's crimson lightning.
local WHITE = Color3.fromRGB(255, 232, 204) -- kit core: ember white-hot (cores, flashes)
-- Studio phase (3 Dec): saturated darkened from (190,42,28): the Director paints its hero floor disc (Neon) and its
-- sustained glow light in it, and the bright red read as a floor disc (J8) and tinted every grey lobe pink. The greys
-- are cooled a step for the same reason: under the Director's red glow they now read as neutral ash, not salmon.
local EMBERRED = Color3.fromRGB(112, 28, 22) -- kit saturated: ember red (deep, floor-safe)
local SOOT = Color3.fromRGB(50, 46, 50) -- kit dark: soot (alpha-blended smoke, the bank body, the column core)
local ASHGREY = Color3.fromRGB(134, 138, 142) -- kit complement: ash grey (billows, columns, pumice)
local ASHLIT = Color3.fromRGB(170, 174, 178) -- the lit tops of grey lobes
local CHAR = Color3.fromRGB(80, 80, 86) -- charcoal: the bank's mid lobes, lower billow lobes
-- Rework r1 (3 Dec): the foam read pink under the Director's ember glow; it is a cool pumice grey now (a blue lean that
-- the red light cancels to neutral), and R's columns use the same cool pale ash family (ASHFOAM / ASHFOAMMID).
local FOAM = Color3.fromRGB(188, 198, 206) -- Q pale pumice foam (lit lobes)
local FOAMSHADE = Color3.fromRGB(120, 130, 140) -- Q foam in shadow
local ASHFOAM = Color3.fromRGB(172, 182, 190) -- R foam column, lit upper rims
local ASHFOAMMID = Color3.fromRGB(128, 136, 144) -- R foam column, body
local TOADSKIN = Color3.fromRGB(112, 118, 86) -- the Q giant toad: warty olive-grey
local STONE = Color3.fromRGB(114, 112, 112) -- set foam, the pumice raft and bombs
local LAVA = Color3.fromRGB(255, 92, 36) -- Neon ember glow (folds, cracks, vents, embers)
local BOLT = Color3.fromRGB(232, 24, 46) -- Q crimson lightning (Neon)
local SCORCH = Color3.fromRGB(70, 40, 34) -- floor marks: scorched ash (palette dark family, never a bright disc)
local CORE, FLAME = WHITE, EMBERRED
local TINT = { emissive = EMBERRED, core = WHITE, dark = SOOT }
local TINT_HOT = { emissive = LAVA, core = WHITE, dark = SOOT }
local TINT_ASH = { emissive = LAVA, core = WHITE, dark = ASHGREY } -- grey ash smoke (alpha blended)
local TINT_FOAM = { emissive = Color3.fromRGB(96, 16, 26), core = WHITE, dark = FOAM } -- the Q's pale foam smoke (r1: deep crimson emissive; BOLT over foam read pink)
local TINT_FOAMBURST = { emissive = LAVA, core = WHITE, dark = FOAMSHADE } -- the giant toad bursting
local TINT_FLOOR = { emissive = Color3.fromRGB(120, 36, 24), core = Color3.fromRGB(140, 70, 50), dark = SOOT }
local SPECIES_EFFECTS = { "AshBurst", "AshGeyser", "PyroBank", "PumiceBurst", "EruptionPlume", "AshHaze" } -- L04 take t01
-- own()'s default part colour is FLAME (the kit's saturated role), set above.
-- ── Cast performance: the AtlasPetRig toad ─────────────────────────────────────────────────────────────────────
-- Same axes as the template: -Z forward, +X right; positive pitch raises the front of a group (a leg swings forward),
-- positive yaw turns it left, positive roll lifts its right side. motion.root re-poses the whole body about rootPivot.
-- Atlas recipe "toad (American toad)": Body, Head (Body), FaceJaw (Head), ForeL/R, HindL/R, Tail (Body), Emitter,
-- EmitterL/R (Head: the throat). Channel map (batch rule): a rebuilt rig only edits this table.
local CHANNEL = table.freeze({
	spine = "Body", head = "Head", jaw = "FaceJaw", tail = "Tail",
	foreL = "ForeL", foreR = "ForeR", hindL = "HindL", hindR = "HindR",
	throat = "Emitter", throatL = "EmitterL", throatR = "EmitterR",
})
L04.CHANNEL = CHANNEL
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
local Species = nil -- the species bakes (L04AshbellNiagara), registered as AbilityLibrary.Ashbell
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("L04AshbellNiagara")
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
L04.Stats = { poseMicros = 0, poseFrames = 0, poseMaxMicros = 0 }
local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end
local started = false
-- ── Audio envelope hooks (no sounds yet; L04/deliver/audio-cues.md lists the cues) ──────────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function L04.SetAudioHook(fn)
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

-- A species bake from the species library (L04AshbellNiagara). No shared stand-in: a layer without its sheet is left out.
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
		beamHolder.Name = "L04BeamAnchors"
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
	fxFolder = Workspace:FindFirstChild("L04Fx")
	if not fxFolder then
		fxFolder = Instance.new("Folder")
		fxFolder.Name = "L04Fx"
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
	p:SetAttribute("L04Shape", shape)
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
	local list = ownFree[p:GetAttribute("L04Shape") or "Block"]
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
	-- L04 Studio (lead note 18:50, L14 fix): test against the live warning floor when it is higher than the cast's own
	if liveWarningFloor and liveWarningFloor > floorY then
		floorY = liveWarningFloor
	end
	if bottomOf(part) >= floorY + LAW11_LOW then
		return 1
	end
	local cf, sz = part.CFrame, part.Size * 0.5
	local f = law11Factor(part.Position, floorY)
	if f >= 1 then
		-- L04 Studio (lead note 18:50, L14 fix): the long-axis ends too (a tilted spike reaches a warning with its tip)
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
-- (CHANNEL and L04.CHANNEL are in the head part.)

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

-- ── Skinned plan rig (AshbellRig: 14 Bones on AshbellSkin, no Articulation; phase 2 rework, 10 Dec) ──────────
-- rigOf (above) needs Articulation + BlockArt and returns nil on AshbellRig, so applyPose did nothing. This path (the
-- canary L06's, from S13 Haildrum's bone path) drives the rig's Bones from the same motion table the performances
-- write (keyed by CHANNEL's group names), in the model-pivot basis PetController's setBone uses: model-space deltas
-- (-Z forward, +X right, + pitch raises the front) become bone-local as basis^-1 * delta * basis. Bones BodyPlanPose
-- drives (profile.drives) get the delta composed onto this frame's PetController pose; the others are written
-- absolutely and reset when no cast poses them.
-- BONE_MAP: channel -> { { bone, weight } }. Paired names are the toad's own side; if the rig's "L" bones sit at +X the
-- names are swapped at build (rig.swap), so the toad's left leg always takes foreL (AshbellRig: L at -X, no swap).
local BONE_MAP = {
	spine = { { "Body", 1 } },
	head = { { "Head", 0.6 } }, -- p2 pose r4: the stacked croaks threw the head 100-145 deg at x1 (into the back)
	-- AshbellRig (14 Bones: Body > Head, Front/Hind{L,R} > Lower > Paw) has no Jaw, throat or tail bones: the croak's
	-- jaw drop and throat push carry onto the head as an extra upward throw (a toad croaks with its whole head).
	jaw = { { "Head", -0.1 } },
	throat = { { "Head", -0.2 } },
	foreL = { { "FrontL", 1 }, { "FrontLowerL", -0.35 } },
	foreR = { { "FrontR", 1 }, { "FrontLowerR", -0.35 } },
	hindL = { { "HindL", 1 }, { "HindLowerL", -0.5 }, { "HindPawL", 0.3 } },
	hindR = { { "HindR", 1 }, { "HindLowerR", -0.5 }, { "HindPawR", 0.3 } },
}
local ROOT_BONES = { "Root", "Body" } -- lift/turnBody: the first that exists
local BONE_GAIN = 1.5 -- angle gain on the skinned body: the atlas angles were tuned on blocks (L06 canary: x1 too subtle)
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
	local species = model:GetAttribute("SpeciesId") or "L04"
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
	boneRigs[model] = rig
	L04.BoneRig = rig -- Studio check: L04.BoneRig.map / .swap
	return rig
end

-- PetController (Character + 1) rewrites driven bones every frame; if it skipped one (culled, frozen, mid-leap), its
-- Transform still holds what this wrote last frame, so the delta composes onto last frame's base instead of
-- accumulating. Bone.Transform reads back in single precision, so "still holds" is a tolerance test, never == (p2 r1:
-- an exact test let the hind legs wind up to 149 deg while a gate hold froze the pet).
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

-- Toad squat: the hind legs fold under, the forelegs brace, the body sinks `dy` studs and tips nose-up a little.
local function squat(motion, w, dy)
	pose(motion, "hindL", rot(-35, 10, 0), w)
	pose(motion, "hindR", rot(-35, -10, 0), w)
	pose(motion, "foreL", rot(12, 0, 10), w)
	pose(motion, "foreR", rot(12, 0, -10), w)
	pose(motion, "spine", rot(6, 0, 0), w)
	lift(motion, -(dy or 0.5), w)
end

-- A belch or croak: the head throws up, the jaw drops, the throat pushes out. w = 0..1.
local function croak(motion, up, jaw, w)
	pose(motion, "head", rot(up, 0, 0), w)
	pose(motion, "jaw", rot(-jaw, 0, 0), w)
	pose(motion, "throat", rot(-10, 0, 0), w)
end

-- Splay: all four legs thrown out flat (airborne spread or a belly landing). w = 0..1.
local function splay(motion, w)
	pose(motion, "foreL", rot(30, 0, 35), w)
	pose(motion, "foreR", rot(30, 0, -35), w)
	pose(motion, "hindL", rot(-50, 25, 20), w)
	pose(motion, "hindR", rot(-50, -25, -20), w)
end

-- Kick: the hind legs shoot straight back (the hop's push-off). w = 0..1.
local function kick(motion, w)
	pose(motion, "hindL", rot(55, 0, 0), w)
	pose(motion, "hindR", rot(55, 0, 0), w)
	pose(motion, "spine", rot(-8, 0, 0), w)
end

-- Forelegs out: both forelegs reach forward (pitch) and splay outward (roll). Also the bench pose (L04.Bench).
local function spread(motion, reach, splayDeg, w)
	pose(motion, "foreR", rot(reach, 0, -splayDeg), w)
	pose(motion, "foreL", rot(reach, 0, splayDeg), w)
	pose(motion, "head", rot(10, 0, 0), w)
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

local softEndRef -- set below, where the soft ash is defined
local function finishState(st)
	if st.done then
		return
	end
	st.done = true
	if softEndRef then
		softEndRef(st)
	end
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
-- Pressure (abilityKit.hook.wind, S01's spend + scale): before = the sac before this cast, count = after it (the cast's
-- swell), spent = this cast vents, scale = its footprint scale. Read once at acceptance.
local function pressureOf(st)
	local hook = st.kit and st.kit.hook
	local w = type(hook) == "table" and hook.wind or nil
	if type(w) ~= "table" then
		return { before = 0, count = 0, need = 5, spent = false, scale = 1 }
	end
	return { before = tonumber(w.before) or 0, count = tonumber(w.count) or 0, need = tonumber(w.need) or 5,
		spent = w.spent == true, scale = tonumber(w.scale) or 1 }
end

-- Hero scale on a venting cast (every hero x scale, as the footprint).
local function heroScale(st)
	return if st.pressure and st.pressure.spent then st.pressure.scale else 1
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

-- ── Soft ash (3 Dec, owner rule: smoke is Niagara, not parts; design "Hard and soft heroes") ─────────────────────
-- The ash was clusters of Ball parts, then ellipsoid lobes, and read as balloons both times. A lobe is now an emission
-- point: wherever a move's choreography places one, a churning AshHaze smoke sprite is born there every half second,
-- so the bank, the columns and the billows keep their shape, size and motion and their body is Niagara smoke. Ember
-- lobes emit the PyroBank glow folds. Each move adds a dark core mesh inside the smoke for its solid middle.
-- One volume handle per colour and size class (the player draws one size and tint per emitter), puff-fed.
local SOFT_CELLS = { Full = { 16, 28, 48, 84 }, Reduced = { 24, 60 } }
local SOFT_LIFE = 1.15 -- seconds per smoke sprite (the 0.9 s PyroBank roll played a little slower)
local SOFT_GAP = 0.3 -- seconds between births at one lobe: two to three sprites overlap there
local SOFT_FILL = 8 -- cell width per lobe radius: one sprite is a churning cluster of puffs about half its cell wide
local SOFT_TINT = 1.55 -- the baked smoke is mid grey, so a lobe colour is lifted to land on that colour on screen
local HOT_LIFE = 0.7

local function softField(st)
	local soft = st.soft
	if not soft then
		soft = { handles = {}, tokens = {}, frame = 0 }
		st.soft = soft
	end
	return soft
end

local function softVolume(st, key, effect, cell, life, tint, pass, extra)
	local soft = softField(st)
	local slot = soft.handles[key]
	if slot == nil then
		slot = false
		if Flip and Flip.Volume and Flip.VolumePuff and Species and Species[effect] then
			local reduced = st.quality == "Reduced"
			local opts = { at = PARK, box = Vector3.one, size = cell, rate = 0, reserve = if reduced then 16 else 36, lifetime = life,
				color = tint, passes = { pass }, spin = 25, rise = cell * 0.07, hero = pass == "dark",
				castId = st.castId, quality = st.quality, speciesId = KIT_ID }
			for k, v in extra or {} do
				opts[k] = v
			end
			local ok, h = pcall(Flip.Volume, LIB, effect, opts)
			if ok and h and #h.emitters > 0 then
				slot = { h = h, cell = cell }
			elseif not ok then
				noteError(h)
			end
		end
		soft.handles[key] = slot
	end
	return slot or nil
end

local function softSmoke(st, colour, r)
	local want = r * SOFT_FILL
	local cells = SOFT_CELLS[st.quality] or SOFT_CELLS.Full
	local cell = cells[1]
	for _, c in cells do
		if math.abs(math.log(c / want)) < math.abs(math.log(cell / want)) then
			cell = c
		end
	end
	local tint = Color3.new(math.min(1, colour.R * SOFT_TINT), math.min(1, colour.G * SOFT_TINT), math.min(1, colour.B * SOFT_TINT))
	-- Reduced has 8 emitters per cast: one smoke volume per size class, in the first colour asked for
	local key = if st.quality == "Reduced" then tostring(cell) else cell .. ":" .. colour:ToHex()
	return softVolume(st, key, "PyroBank", cell, SOFT_LIFE, { dark = tint }, "dark")
end

local function softHot(st, r)
	local soft = softField(st)
	soft.hotCell = soft.hotCell or math.clamp(r * 5, 8, 36)
	return softVolume(st, "hot", "PyroBank", soft.hotCell, HOT_LIFE, { emissive = LAVA }, "emissive", { brightness = 2.4, rise = 0 })
end

-- A travelling body (the E bank moves 95 studs in 0.9 s): smoke born at fixed points is left behind as a smear, so
-- its lobes only measure the body. Per colour, one locked volume fills the lobes' bounds in the body's own frame and
-- its smoke rides with it. body = { look = forward unit vector }.
local function softRide(st, body, tok, r)
	body.parts = body.parts or {}
	local key = if tok.hot then "hot" else tok.colour:ToHex()
	local part = body.parts[key]
	if part == nil then
		local slot
		if tok.hot then
			slot = softVolume(st, "ride:hot", "PyroBank", math.clamp(r * 4, 8, 36), HOT_LIFE, { emissive = LAVA }, "emissive",
				{ brightness = 2.4, rise = 0, locked = true, reserve = 30 })
		else
			local c = tok.colour
			local tint = Color3.new(math.min(1, c.R * SOFT_TINT), math.min(1, c.G * SOFT_TINT), math.min(1, c.B * SOFT_TINT))
			local cell = math.clamp(r * 9, 18, 60)
			slot = softVolume(st, "ride:" .. key, "PyroBank", cell, SOFT_LIFE, { dark = tint }, "dark", { locked = true, reserve = 60, rise = cell * 0.04 })
		end
		part = if slot then { slot = slot, n = 0 } else false
		body.parts[key] = part
		if slot then
			slot.ride = true
		end
	end
	return part or nil
end

-- A lobe token. The moves keep treating it as their part (they set .Transparency = 1 to hide it).
local function softLobe(st, colour, hot, body)
	local soft = softField(st)
	local tok = { st = st, colour = colour, hot = hot == true, body = body, next = -math.huge, n = #soft.tokens + 1, Transparency = 1 }
	table.insert(soft.tokens, tok)
	if body then
		soft.bodies = soft.bodies or {}
		soft.bodies[body] = true
	end
	return tok
end

local function softPlace(tok, pos, r, alpha)
	if tok and alpha > 0.003 then
		tok.pos, tok.r, tok.alpha, tok.fresh = pos, r, alpha, true
	end
end

-- Once per frame, after the layers have placed their lobes: births that are due, then each volume's holder is left on
-- the bounds of its live lobe centres (the gate reads that box as the soft hero's extent). Law 11: a lobe low inside
-- a live enemy warning takes the warning opacity, which is under the birth threshold, so no smoke is born there.
local function softFlush(st)
	local soft = st.soft
	if not soft or not Flip then
		return
	end
	soft.frame += 1
	local t = st.t
	for _, tok in soft.tokens do
		if tok.fresh then
			tok.fresh = false
			local pos, r, alpha = tok.pos, tok.r, tok.alpha
			if pos.Y - r < st.floorY + 4 then
				alpha *= warningOpacity(pos)
			end
			if tok.body then
				local body = tok.body
				local part = if alpha > 0.45 and r > 0.3 then softRide(st, body, tok, r) else nil
				if part then
					body.inv = body.inv or CFrame.lookAlong(Vector3.zero, body.look):Inverse()
					local lp = body.inv * pos
					local half = Vector3.one * (r * 0.45)
					if part.stamp ~= soft.frame then
						part.stamp, part.lo, part.hi, part.n = soft.frame, lp - half, lp + half, 1
					else
						part.lo, part.hi, part.n = part.lo:Min(lp - half), part.hi:Max(lp + half), part.n + 1
					end
				end
			elseif alpha > 0.45 and r > 0.3 then
				local slot = if tok.hot then softHot(st, r) else softSmoke(st, tok.colour, r)
				if slot then
					if t >= tok.next then
						local gap = if tok.hot then 0.36 else SOFT_GAP
						tok.next = t + gap * (0.75 + 0.5 * hash2(tok.n, math.floor(t * 7)))
						Flip.VolumePuff(slot.h, pos, r * 0.3, if tok.born or tok.hot then 1 else 3)
						tok.born = true
						stats.softPuffs = (stats.softPuffs or 0) + 1
					end
					if slot.stamp ~= soft.frame then
						slot.stamp, slot.lo, slot.hi = soft.frame, pos, pos
					else
						slot.lo, slot.hi = slot.lo:Min(pos), slot.hi:Max(pos)
					end
				end
			end
		end
	end
	for _, slot in soft.handles do
		if slot and not slot.ride then
			if slot.stamp == soft.frame then
				Flip.VolumeSet(slot.h, (slot.lo + slot.hi) / 2, slot.hi - slot.lo)
			else
				Flip.VolumeSet(slot.h, PARK, Vector3.one)
			end
		end
	end
	for tok in soft.bodies or {} do
		local body = tok
		for key, part in body.parts or {} do
			if part then
				if part.stamp == soft.frame then
					local mid = body.inv:Inverse() * ((part.lo + part.hi) / 2)
					local life = if key == "hot" then HOT_LIFE else SOFT_LIFE
					local alive = part.n * (if key == "hot" then 1.6 else 2.2)
					Flip.VolumeSet(part.slot.h, CFrame.lookAlong(mid, body.look), part.hi - part.lo, alive / life)
					if not part.filled then
						part.filled = true
						Flip.VolumeEmit(part.slot.h, math.ceil(alive * 0.8)) -- instant out: the body appears whole at release
					end
				else
					Flip.VolumeSet(part.slot.h, nil, nil, 0) -- the body is gone: its smoke plays out where it stands
				end
			end
		end
	end
end

local function softEnd(st)
	local soft = st.soft
	if soft and Flip and Flip.VolumeEnd then
		for _, slot in soft.handles do
			if slot then
				if not slot.ride then
					pcall(Flip.VolumeSet, slot.h, PARK, Vector3.one)
				end
				pcall(Flip.VolumeEnd, slot.h)
			end
		end
	end
	st.soft = nil
end

softEndRef = softEnd

local function ownLobe(st, color)
	return softLobe(st, color or FLAME)
end

-- Place a lobe: centre and half-extents (across, up, along). The frame and tilt belonged to the ellipsoid part.
local function placeLobe(p, pos, _along, rx, ry, rz, _tilt, alpha)
	if p and ry >= 0.05 then
		softPlace(p, pos, (rx + ry + rz) / 3 * 1.1, alpha)
	end
end

-- ── Ash billows: the species' hero material ──────────────────────────────────────────────────────────────────
-- A billow is a cauliflower of smoke lobes (soft ash emission points): lit grey tops over darker lower lobes, ember
-- glow born between them, round a dark core mesh (a scalloped dome, or a pillar for a stem or column). Lobe offsets
-- are in units of the billow's height, so one table draws a 9-stud puff or a 70-stud column. kind:
--   "puff"     cauliflower, wide base, domed top (M1 beats)
--   "mushroom" a stem and a wide cap (M1 finisher)
--   "column"   a tall narrow stack with a wider crown (R columns, the vent column)
-- colours = { top, mid, low, ember }; every lobe fades through the law 11 pass like any own part.
local function newBillow(st, kind, nLobes, nEmbers, seed, colours)
	local reduced = st.quality == "Reduced"
	if reduced then
		nLobes = math.max(4, math.ceil(nLobes * 0.6))
		nEmbers = math.max(1, math.floor(nEmbers * 0.5))
	end
	colours = colours or {}
	local b = { lobes = {}, embers = {}, kind = kind }
	for i = 1, nLobes do
		local u = (i - 0.5) / nLobes
		local a = seed * 1.7 + i * 2.39996
		local h1, h2 = hash2(seed + i, 11), hash2(seed + i, 12)
		local y, spread, r
		if kind == "mushroom" then
			if u < 0.4 then -- stem
				y, spread, r = 0.12 + 0.95 * u, 0.06 + 0.04 * h1, 0.12 + 0.03 * h2
			elseif i == nLobes then -- crown
				y, spread, r = 0.84, 0, 0.2
			else -- cap ring
				y, spread, r = 0.66 + 0.08 * h1, 0.26 + 0.06 * h2, 0.16 + 0.04 * h1
			end
		elseif kind == "column" then
			if i == nLobes then
				y, spread, r = 0.9, 0, 0.13
			elseif u > 0.75 then -- crown
				y, spread, r = 0.78 + 0.06 * h1, 0.12 + 0.04 * h2, 0.11 + 0.03 * h1
			else
				y, spread, r = 0.06 + 0.9 * u, 0.04 + 0.03 * h1, 0.08 + 0.025 * h2
			end
		else -- puff
			if i == nLobes then
				y, spread, r = 0.76, 0, 0.24
			else
				y, spread, r = 0.14 + 0.62 * u, (0.34 - 0.14 * u) * (0.75 + 0.25 * h1), 0.21 + 0.08 * h2
			end
		end
		local colour = if y > 0.6 then (colours.top or ASHLIT) elseif y > 0.32 then (colours.mid or ASHGREY) else (colours.low or CHAR)
		local p = softLobe(st, colour)
		if p then
			table.insert(b.lobes, { part = p, a = a, y = y, spread = spread, r = r })
		end
	end
	for i = 1, nEmbers do
		local p = softLobe(st, colours.ember or LAVA, true)
		if p then
			local y = if kind == "mushroom" then 0.2 + 0.5 * hash2(seed + i, 21) else 0.16 + 0.5 * hash2(seed + i, 21)
			local er = if kind == "column" then 0.035 + 0.015 * hash2(seed + i, 23) else 0.06 + 0.03 * hash2(seed + i, 23)
			table.insert(b.embers, { part = p, a = seed * 0.9 + i * 2.1 + hash2(seed + i, 22), y = y, r = er })
		end
	end
	local dark = { material = Enum.Material.SmoothPlastic, color = colours.low or CHAR, outline = false, size = Vector3.one, cframe = PARK }
	if kind ~= "column" then
		b.dome = mesh(st, "DomeScallop", dark)
	end
	if kind ~= "puff" then
		b.stem = mesh(st, "PillarColumn", table.clone(dark))
	end
	return b
end

-- Where a lobe's centre sits across the billow (its spread) at height fraction y, for the ember placement.
local function billowSpread(kind, y)
	if kind == "mushroom" then
		return if y < 0.5 then 0.12 else 0.3
	elseif kind == "column" then
		return if y > 0.75 then 0.18 else 0.1
	end
	return 0.3 - 0.14 * y
end

-- Pose a billow: base = floor point under it, height in studs, grow 0..1 (lobes swell and rise from a knot), alpha 0..1
-- (1 = opaque), glow 0..1 (ember size), spin radians (the lobes churn about the vertical), lean = horizontal Vector3
-- per stud of height (a column leaning toward the camera reads three-quarter).
local function setBillow(b, base, height, grow, alpha, glow, spin, lean)
	if not b then
		return
	end
	local show = alpha > 0.003 and height > 0.1
	local g = 0.3 + 0.7 * grow
	lean = lean or Vector3.zero
	-- the dark core inside the smoke: about half the billow's width, under its top, hidden near the camera
	local rise = 0.45 + 0.55 * grow
	local coreShow = show and not nearCamera(base + UP * (height * 0.4), 4 + height * 0.3, b.cone)
	if b.dome then
		if coreShow then
			local w = (if b.kind == "mushroom" then 0.4 else 0.42) * height * g
			local y0 = if b.kind == "mushroom" then 0.56 * rise else 0.04
			local h = (if b.kind == "mushroom" then 0.2 else 0.42 * rise) * height
			b.dome:SetSize(Vector3.new(w, math.max(0.2, h), w))
			b.dome:PivotTo(CFrame.new(base + lean * (y0 * height) + UP * (y0 * height)) * CFrame.Angles(0, spin or 0, 0))
			b.dome:SetTransparency(1 - alpha)
		else
			hide(b.dome)
		end
	end
	if b.stem then
		if coreShow then
			local w = (if b.kind == "mushroom" then 0.13 else 0.11) * height * g
			local h = (if b.kind == "mushroom" then 0.55 else 0.55) * rise * height
			b.stem:SetSize(Vector3.new(w, math.max(0.2, h), w))
			b.stem:PivotTo(CFrame.new(base))
			b.stem:SetTransparency(1 - alpha)
		else
			hide(b.stem)
		end
	end
	if not show then
		return
	end
	for _, l in b.lobes do
		local a = l.a + (spin or 0) * (0.6 + 0.4 * l.r * 4)
		local yy = l.y * rise
		local off = Vector3.new(math.cos(a), 0, math.sin(a)) * l.spread * height * g + lean * (yy * height)
		local r = math.max(0.1, l.r * height * g)
		local pos = base + off + UP * (yy * height)
		-- never between the camera's eye and the frame: lobes near the camera are skipped (checklist item 2)
		if not nearCamera(pos, 3 + r * 1.2, b.cone) then
			softPlace(l.part, pos, r, alpha)
		end
	end
	if glow > 0.02 then
		for _, e in b.embers do
			local yy = e.y * rise
			local reach = (billowSpread(b.kind, e.y) + 0.06) * height * g
			local a = e.a + (spin or 0) * 0.8
			softPlace(e.part, base + Vector3.new(math.cos(a), 0, math.sin(a)) * reach + lean * (yy * height) + UP * (yy * height),
				math.max(1, 0.2 * height * g), alpha * glow)
		end
	end
end

-- A dark ash haze (AshHaze, dark pass only, soot): the value layer behind every burst.
local function haze(st, pos, size, life, tint)
	return sburst(st, "AshHaze", { at = cameraFacing(pos), size = size, lifetime = life or 1.4, passes = { "dark" }, color = tint or TINT })
end

-- The billow burst flipbook (AshBurst): white-hot flash, ember sparks, grey ash smoke.
local function ashBurst(st, pos, size, life, tint)
	return sburst(st, "AshBurst", { at = cameraFacing(pos), size = size, lifetime = life or 0.8, color = tint or TINT_ASH })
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

-- Studio phase: the ember lights tinted every grey lobe salmon at full brightness, so they are a faint warm kiss now.
local LIGHT_K = 0.3
local function moveLight(l, pos, brightness)
	if l then
		l.part.CFrame = CFrame.new(pos)
		l.light.Brightness = brightness * LIGHT_K
	end
end

-- Rework r1: the Director's sustained glow (a PointLight in palette `saturated`, range 34, brightness 1.8, at the
-- impact centre + 4 for the whole cast) turned the pale foam pink. A cyan fill light at the same spot adds the green
-- and blue that light lacks, so the sum on the foam is a neutral warm white (Q's column, R's columns).
local COUNTER = Color3.fromRGB(0, 235, 255)
local function counterGlow(st, pos, k)
	k = k or 1
	local l = castLight(st, COUNTER, 34)
	return function(t)
		local b = 0.62 * k * smooth(window(t, 0, 0.2)) * (1 - smooth(window(t, st.tailUntil - 0.45, st.tailUntil)))
		moveLight(l, pos, b / LIGHT_K)
	end
end

-- A crack in the floor: a scorched slab with a Neon ember line in it (palette darks, no bright disc). Returns a setter
-- set(a, b, width, alpha, glow): from a to b (floor points), glow 0..1 widens and brightens the ember line.
local function newCrack(st, withLine)
	local slab = own(st, "Block", SCORCH, Enum.Material.SmoothPlastic, Vector3.one)
	local line = if withLine ~= false then own(st, "Block", LAVA, NEON, Vector3.one) else nil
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
			line.Size = Vector3.new(width * (0.18 + 0.25 * g), 0.2, len * 0.92)
			line.CFrame = cf * CFrame.new(0, 0.03, 0)
			line.Transparency = 1 - alpha * (0.5 + 0.5 * g)
		end
	end
end

-- A flat soot ring on the floor (RingTorus, alpha blended): the shock edge, never a bright disc.
local function floorRing(st, center, r0, r1, t0, t1, material)
	local h = mesh(st, "RingTorus", { material = material or Enum.Material.SmoothPlastic, color = SOOT, outline = false, transparency = 0.35,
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

-- The throat (pet: the CastOrigin socket on the posed throat, pushed down and forward to the sac) or the avatar's hand.
local function sacPoint(st)
	if st.kind == "pet" then
		local model = st.model or companionModel(st.userId)
		st.model = model
		local socket = model and findAttachment(model, "CastOrigin")
		local root = model and model.PrimaryPart and model.PrimaryPart.CFrame
		if socket and root then
			return socket.WorldPosition + root.LookVector * 0.35 - UP * 0.55
		end
		if root then
			return (root * CFrame.new(0, 0.6, -2.2)).Position
		end
		return nil
	end
	return sourcePoint(st)
end

-- A ball of foaming ash in flight: a grey ball with ember studs and a short soot trail. set(pos, alpha).
local function newAshBall(st, size)
	local reduced = st.quality == "Reduced"
	local ball = own(st, "Ball", ASHGREY, Enum.Material.SmoothPlastic, Vector3.one)
	local studs = {}
	for i = 1, (if reduced then 1 else 2) do
		studs[i] = own(st, "Ball", LAVA, NEON, Vector3.one)
	end
	local trail = {}
	for i = 1, (if reduced then 1 else 3) do
		trail[i] = own(st, "Ball", CHAR, Enum.Material.SmoothPlastic, Vector3.one)
	end
	local history = {}
	return function(pos, alpha)
		if not pos or alpha <= 0.003 then
			for _, p in { ball, table.unpack(studs) } do
				if p then
					p.Transparency = 1
				end
			end
			for _, p in trail do
				if p then
					p.Transparency = 1
				end
			end
			history = {}
			return
		end
		table.insert(history, 1, pos)
		if #history > 8 then
			table.remove(history)
		end
		if ball then
			ball.Size = Vector3.one * size
			ball.CFrame = CFrame.new(pos)
			ball.Transparency = 1 - alpha
		end
		local face = toCamera(pos, UP)
		for i, p in studs do
			if p then
				local a = i * 2.2
				local off = (face + Vector3.new(math.cos(a), 0.5, math.sin(a)) * 0.5).Unit * size * 0.42
				p.Size = Vector3.one * size * 0.36
				p.CFrame = CFrame.new(pos + off)
				p.Transparency = 1 - alpha
			end
		end
		for i, p in trail do
			local h = history[math.min(#history, i * 2 + 1)]
			if p and h then
				p.Size = Vector3.one * size * (0.8 - 0.18 * i)
				p.CFrame = CFrame.new(h)
				p.Transparency = 1 - alpha * (0.85 - 0.2 * i)
			end
		end
	end
end

-- ── Pressure: the throat sac and the vent ──────────────────────────────────────────────────────────────────────
-- The sac (pet: an ash-grey ball under the jaw; avatar: an ash pouch on the hand) swells over the wind-up from the
-- count before this cast to the count after it, belches smaller at release and settles back. On a venting cast it
-- swells past full over the wind-up, then collapses at release and the eruption column goes up from the caster.
-- Client only: the parts are this cast's own parts, freed at End (leave, death and unequip end the cast too).
local function sacLayer(st)
	local pr = st.pressure
	if not pr then
		return
	end
	local isPet = st.kind == "pet"
	local base, per = (if isPet then 0.45 else 0.3), (if isPet then 0.22 else 0.13)
	local function radius(n)
		return base + per * math.clamp(n, 0, pr.need)
	end
	local r0, r1 = radius(pr.before), radius(if pr.spent then pr.need + 1.5 else pr.count)
	local rEnd = if pr.spent then radius(0) else r1
	local sac = own(st, "Ball", ASHGREY, Enum.Material.SmoothPlastic, Vector3.one)
	local cracks = {}
	for i = 1, (if st.quality == "Reduced" then 1 else 3) do
		cracks[i] = own(st, "Ball", LAVA, NEON, Vector3.one)
	end
	local rel = st.releaseAt
	addLayer(st, function(t)
		local p = sacPoint(st)
		local grow = smooth(window(t, st.windupAt, rel - 0.04))
		local r = r0 + (r1 - r0) * grow
		if t >= rel then
			if pr.spent then
				r = r1 + (rEnd - r1) * easeOut(window(t, rel, rel + 0.25), 2)
			else
				local belch = math.sin(math.pi * window(t, rel, rel + 0.25))
				r = r1 * (1 - 0.18 * belch)
			end
		end
		local fade = window(t, st.tailUntil - 0.25, st.tailUntil)
		local glow = clamp01((r - base) / (per * pr.need + 0.001))
		if sac and p and not st.sacHidden then
			sac.Size = Vector3.one * 2 * r
			sac.CFrame = CFrame.new(p)
			sac.Transparency = fade
			local face = toCamera(p, UP)
			for i, c in cracks do
				if c then
					local a = i * 2.1 + t * 0.7
					local off = (face + Vector3.new(math.cos(a), 0.3 * i - 0.4, math.sin(a)) * 0.6).Unit * r * 0.8
					c.Size = Vector3.one * r * (0.3 + 0.25 * glow)
					c.CFrame = CFrame.new(p + off)
					c.Transparency = if glow > 0.05 then fade + (1 - fade) * (1 - glow) * 0.6 else 1
				end
			end
		else
			if sac then
				sac.Transparency = 1
			end
			for _, c in cracks do
				if c then
					c.Transparency = 1
				end
			end
		end
		stamp(st, "throatSac", 2 * r * (1 - fade))
		return t < st.tailUntil
	end)
end

-- The vent (a spending cast): an eruption column 20 tall (x scale) goes up from the caster at release, follows it for
-- a moment, then hangs and drifts up as it fades. The free eruption of the roster line, drawn over the x1.35 footprint.
local function ventLayer(st)
	local pr = st.pressure
	if not pr or not pr.spent then
		return
	end
	local h = 20 * pr.scale
	local col = newBillow(st, "column", 8, 4, 77, { top = ASHLIT, mid = ASHGREY, low = CHAR })
	local rel = st.releaseAt
	local anchor = nil
	local light = castLight(st, LAVA, 26)
	addLayer(st, function(t)
		if t < rel then
			return true
		end
		local root = casterRoot(st)
		if not anchor or t < rel + 0.3 then
			local o = (root and root.Position) or st.origin or Vector3.zero
			anchor = Vector3.new(o.X, st.floorY or o.Y, o.Z)
		end
		local grow = easeOut(window(t, rel, rel + 0.35), 2)
		local fade = window(t, rel + 0.9, rel + 1.6)
		setBillow(col, anchor + UP * (6 * fade), h * (0.4 + 0.6 * grow), grow, 1 - fade, 1 - window(t, rel + 0.4, rel + 1.2), (t - rel) * 1.5)
		stamp(st, "ventColumn", h * grow * (1 - fade))
		moveLight(light, anchor + UP * 6, 3 * (1 - window(t, rel, rel + 0.8)))
		if not st.vented then
			st.vented = true
			cue("Vent", st, anchor)
			sburst(st, "AshGeyser", { at = cameraFacing(anchor + UP * (h * 0.45)), size = h * 1.4, lifetime = 1.0, color = TINT_ASH })
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(anchor + UP * 0.3), size = 16, lifetime = 0.7, color = TINT })
			haze(st, anchor + UP * (h * 0.4), h, 1.4)
		end
		return t < rel + 1.6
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

-- A low ash front across a fan (soot segments on the floor): it covers the fan at the first damaging frame (law 10)
-- and reads as the ash spreading out, never as a bright disc. Segments sit inside the fan (0.92 x r, 0.9 x the half
-- angle), as L04's front did after its law 10 fix.
local function fanFront(st, origin, dir, radius, half, from, to)
	local n = if st.quality == "Reduced" then 5 else 9
	local segs = {}
	for i = 1, n do
		segs[i] = own(st, "Block", SOOT, Enum.Material.SmoothPlastic, Vector3.one)
	end
	local yaw0 = math.atan2(dir.X, dir.Z)
	return function(t)
		local fk = if t < from then 0 else window(t, from, to)
		local alpha = if t < from then 0 else 1 - window(t, to + 0.15, to + 0.45)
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
					seg.Size = Vector3.new(1.4, 0.08, chord)
					seg.CFrame = CFrame.lookAlong(origin + radial * (r - 0.7) + UP * 0.12, radial:Cross(UP))
					seg.Transparency = 1 - 0.85 * alpha
				end
			end
		end
		stamp(st, "front", r * (1 - fk) * alpha)
	end
end

local function yawed(dir, a)
	return CFrame.Angles(0, a, 0):VectorToWorldSpace(dir)
end

-- M1 · Ash pouch (BARRAGE). Beats 1 and 2: the head jerks to one side and the toad belches n balls of foaming ash that
-- lob across the fan and burst in grey cauliflower billows with embers inside (9 and 10 tall). Beat 3 (finisher,
-- METEOR D-S 14 ahead): the sac swells, one big ball arcs high and drops into a mushroom billow 14 tall with an ember
-- core, and ember cracks run out across the disc.
local function lobBeat(st, n, height, side)
	local origin, dir = frameOf(st)
	local fp = st.footprint or {}
	local s = heroScale(st)
	local radius = fp.radius or 24
	local half = rad((fp.angle or 120) / 2)
	local r0, c0 = st.releaseAt, math.max(st.contactAt, st.releaseAt + 0.05)
	local items = {}
	for i = 1, n do
		local a = ((i - 0.5) / n - 0.5) * half * 1.3
		local land = origin + yawed(dir, a) * radius * (0.42 + 0.1 * ((i + (if side > 0 then 0 else 1)) % 2))
		items[i] = { land = land, ball = newAshBall(st, 1.7 * s), billow = newBillow(st, "puff", 9, 4, i * 13 + (side > 0 and 0 or 5)),
			h = height * s * (0.92 + 0.08 * ((i % 2) * 2 - 1) * side), fired = false }
	end
	local front = fanFront(st, origin, dir, radius, half, c0 - 0.06, c0 + 0.03)
	local src = nil
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, r0, 0.26, 0.24) -- p2: the croak holds through the gate peak
		squat(motion, load, 0.35)
		pose(motion, "head", rot(-10, side * 10, 0), load)
		croak(motion, 28, 34, strike)
		pose(motion, "head", rot(0, side * 22, 0), strike)
		pose(motion, "spine", rot(10, side * 8, 0), strike)
		lift(motion, 0.35, strike)
	end
	addLayer(st, function(t)
		front(t)
		if t < r0 then
			stamp(st, "belchLoad", window(t, st.windupAt, r0))
			return true
		end
		src = src or sacPoint(st) or (origin + UP * 2)
		local alive = false
		for i, it in items do
			local k = window(t, r0, c0)
			if t < c0 then
				local apex = 3 + (it.land - src).Magnitude * 0.12
				local pos = src:Lerp(it.land + UP * 0.8, k) + UP * (4 * apex * k * (1 - k))
				it.ball(pos, 1)
			else
				it.ball(nil, 0)
			end
			if t >= c0 and not it.fired then
				it.fired = true
				cue("AshPop", st, it.land)
				ashBurst(st, it.land + UP * (it.h * 0.45), it.h * 1.6, 0.8)
				if i == 1 then
					burst(st, "Impact", "ImpactFlash", { at = cameraFacing(it.land + UP * 3), size = 6, lifetime = 0.2, color = TINT_HOT })
				end
			end
			local grow = easeOut(window(t, c0, c0 + 0.16), 2)
			local fade = window(t, c0 + 0.25, st.tailUntil)
			local glow = 1 - window(t, c0 + 0.1, st.tailUntil - 0.05)
			if t >= c0 then
				-- Studio phase: billows thin by shrinking and rising, opaque until the last quarter (no translucent hero)
				setBillow(it.billow, it.land + UP * (2 * fade), it.h * (1 + 0.15 * fade), grow * (1 - 0.6 * fade), 1 - clamp01((fade - 0.75) / 0.25), glow, (t - c0) * 1.2)
				stamp(st, "billow", it.h * grow * (1 - fade))
			end
			if t < st.tailUntil then
				alive = true
			end
		end
		return alive
	end)
end

local function finisherBomb(st)
	local origin, dir = frameOf(st)
	local fp = st.footprint or {}
	local s = heroScale(st)
	local center = typeof(fp.origin) == "Vector3" and fp.origin or (origin + dir * 14)
	local radius = fp.radius or 16
	local r0, c0 = st.releaseAt, math.max(st.contactAt, st.releaseAt + 0.05)
	local H = 16 * s -- Studio phase: 14 -> 16 (finisher cover 0.12 against 0.2)
	local ball = newAshBall(st, 2.8 * s)
	local cap = newBillow(st, "mushroom", 12, 5, 41, { top = ASHLIT, mid = ASHGREY, low = CHAR })
	local nSpoke = if st.quality == "Reduced" then 5 else 8
	local spokes = {}
	for i = 1, nSpoke do
		local a = (i - 0.5) / nSpoke * 2 * math.pi + 0.3
		spokes[i] = { set = newCrack(st), radial = Vector3.new(math.sin(a), 0, math.cos(a)) }
	end
	local light = castLight(st, LAVA, 26)
	local src = nil
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, r0, 0.32, 0.3) -- p2: the rear holds through the gate peak
		squat(motion, load, 0.55)
		turnBody(motion, -8, 0, load)
		croak(motion, 40, 42, strike)
		kick(motion, strike * 0.6)
		turnBody(motion, 16, 0, strike)
		lift(motion, 0.9, strike)
	end
	addLayer(st, function(t)
		if t < r0 then
			stamp(st, "swell", window(t, st.windupAt, r0))
			return true
		end
		src = src or sacPoint(st) or (origin + UP * 2)
		local k = window(t, r0, c0)
		if t < c0 then
			local apex = 7 + (center - src).Magnitude * 0.2
			ball(src:Lerp(center + UP * 1.2, k) + UP * (4 * apex * k * (1 - k)), 1)
		else
			ball(nil, 0)
		end
		local spread = easeOut(window(t, c0 - 0.04, c0 + 0.03), 2)
		local fade = window(t, c0 + 0.3, st.tailUntil)
		for _, sp in spokes do
			sp.set(center + sp.radial * 1.5, center + sp.radial * (1.5 + (radius * 0.93 - 1.5) * spread), 1.6, if t >= c0 - 0.04 then 1 - fade else 0,
				1 - window(t, c0 + 0.1, st.tailUntil))
		end
		stamp(st, "emberSpokes", radius * spread * (1 - fade))
		if t >= c0 then
			local grow = easeOut(window(t, c0, c0 + 0.2), 2)
			setBillow(cap, center + UP * (2.5 * fade), H * (1 + 0.12 * fade), grow * (1 - 0.6 * fade), 1 - clamp01((fade - 0.75) / 0.25), 1 - window(t, c0 + 0.15, st.tailUntil), (t - c0) * 1.0)
			stamp(st, "mushroom", H * grow * (1 - fade))
			moveLight(light, center + UP * 5, 2.6 * (1 - window(t, c0, c0 + 0.5)))
			if not st.popped then
				st.popped = true
				cue("AshBomb", st, center)
				ashBurst(st, center + UP * (H * 0.45), H * 1.9, 0.9, TINT_HOT)
				haze(st, center + UP * 6, 22, 1.0)
				burst(st, "Impact", "ShockRingGround", { at = CFrame.new(center + UP * 0.3), size = radius * 2, lifetime = 0.5, color = TINT_FLOOR })
			end
		end
		return t < st.tailUntil
	end)
end

function Moves.M1(st)
	if st.finisher or st.beat == 3 then
		finisherBomb(st)
	elseif st.beat == 2 then
		lobBeat(st, 3, 12, -1)
	else
		lobBeat(st, 2, 11, 1)
	end
end

-- E · Bellows bank (WALL, L-L, sweep 0.9). The toad inflates to twice its size (a warty ash balloon on the pet; on a
-- manual cast an ash bellows-pouch on the avatar's hand) and exhales: a pyroclastic bank 24 tall bursts out at the lane
-- start and rolls down the lane on the server sweep front. Behind it the lane smoulders (scorched slabs with ember
-- cracks, Burn). Tier 2 second set piece: at the lane's end the bank rears into a breaking crest 32 tall and collapses
-- forward in a burst of embers.
-- Rework r1 (3 Dec, lead return 2): a heap of dark balls with one orange ball. The bank is now a long low-front wall,
-- wider (1.25 x the lane) than tall, built of flattened
-- ellipsoid lobes of very different sizes (a low soot front, a charcoal body, a dark back slope facing the camera, a
-- crest that overhangs forward with lit upper rims), churning forward; red glow lines (thin Neon slits) in the folds
-- between the rows instead of glowing balls. The wall is turned 18 deg off the lane so the follow camera sees it
-- three-quarter (its end and curl profile), not square-on.
local E_HEIGHT = 24
local E_CREST = 32
local E_YAW = rad(18)
-- rows in units of H: y up, z along (+ forward of the bank centre), r radius range, colour; crest rows curl forward
local E_ROWS = {
	{ n = 6, y = 0.13, z = 0.34, r = { 0.08, 0.17 }, colour = SOOT },
	{ n = 6, y = 0.36, z = 0.06, r = { 0.12, 0.22 }, colour = CHAR },
	{ n = 6, y = 0.28, z = -0.24, r = { 0.1, 0.24 }, colour = SOOT },
	{ n = 5, y = 0.54, z = -0.08, r = { 0.1, 0.2 }, colour = CHAR },
	{ n = 5, y = 0.72, z = 0.14, r = { 0.1, 0.2 }, colour = Color3.fromRGB(92, 92, 98), crest = true },
}
local E_ROWS_REDUCED = {
	{ n = 3, y = 0.14, z = 0.32, r = { 0.14, 0.22 }, colour = SOOT },
	{ n = 3, y = 0.36, z = 0.0, r = { 0.2, 0.3 }, colour = CHAR },
	{ n = 2, y = 0.56, z = -0.1, r = { 0.18, 0.26 }, colour = CHAR },
	{ n = 2, y = 0.7, z = 0.12, r = { 0.16, 0.24 }, colour = Color3.fromRGB(92, 92, 98), crest = true },
}
-- glow slits: x across (-0.5..0.5), y, z (units of H), length (fraction of the width)
local E_SLITS = {
	{ -0.28, 0.24, 0.2, 0.22 }, { 0.12, 0.25, 0.22, 0.26 }, { -0.05, 0.5, -0.12, 0.3 }, { 0.32, 0.48, -0.1, 0.2 },
	{ -0.36, 0.52, -0.08, 0.16 }, { 0.2, 0.62, 0.02, 0.2 }, { -0.18, 0.18, -0.36, 0.22 }, { 0.38, 0.16, -0.34, 0.16 },
}

function Moves.E(st)
	local origin, dir = frameOf(st)
	local fp = st.footprint or {}
	local length = fp.length or 95
	local width = fp.width or 26
	local reduced = st.quality == "Reduced"
	local s = heroScale(st)
	local H = E_HEIGHT * s
	local W = width * 1.25
	local r0 = st.releaseAt
	local at = (type(st.parts[1]) == "table" and st.parts[1].at) or st.contactAt
	local dur = math.max(0.1, sweepOf(st))
	local fwdW = yawed(dir, E_YAW) -- the wall's own forward (three-quarter to the camera); it still rides the lane
	local acrossW = fwdW:Cross(UP).Unit
	local lobes = {}
	local ride = { look = fwdW } -- the bank travels: its smoke rides with it (soft ash)
	local rows = if reduced then E_ROWS_REDUCED else E_ROWS
	for ri, row in rows do
		for j = 1, row.n do
			local h1, h2 = hash2(ri * 7 + j, 41), hash2(ri * 7 + j, 42)
			local x = ((j - 0.5) / row.n - 0.5) * 0.9 + (h1 - 0.5) * 0.08
			local p = softLobe(st, row.colour, false, ride)
			if p then
				table.insert(lobes, { part = p, x = x, y = row.y + (h2 - 0.5) * 0.08, z = row.z, r = row.r[1] + (row.r[2] - row.r[1]) * h2,
					phase = hash2(j, ri + 7) * 6.28, crest = row.crest == true, front = ri == 1 })
			end
		end
	end
	local slits = {}
	for i = 1, (if reduced then 4 else #E_SLITS) do
		local p = softLobe(st, LAVA, true, if i % 2 == 0 then ride else nil) -- half ride in the folds, half are left as wake embers
		if p then
			table.insert(slits, { part = p, d = E_SLITS[i], phase = hash2(i, 32) * 6.28 })
		end
	end
	-- the bank's dark middle: a scalloped soot dome well inside the smoke (a full-size curl body read as a tarp, rw02)
	local bankCore = mesh(st, "DomeScallop", { material = Enum.Material.SmoothPlastic, color = CHAR, outline = false, size = Vector3.one, cframe = PARK })
	local nCarpet = if reduced then 3 else 6
	local carpet = {}
	for i = 1, nCarpet do
		carpet[i] = newCrack(st)
	end
	-- the inflated balloon (pet) or the bellows pouch (avatar)
	local balloon = own(st, "Ball", ASHGREY, Enum.Material.SmoothPlastic, Vector3.one)
	local warts = {}
	for i = 1, (if reduced then 2 else 5) do
		warts[i] = own(st, "Ball", if i % 2 == 0 then LAVA else CHAR, if i % 2 == 0 then NEON else Enum.Material.SmoothPlastic, Vector3.one)
	end
	local light = castLight(st, LAVA, 30)
	local lastPuff = -1
	local isPet = st.kind == "pet"
	st.perform = function(t, motion)
		local inflate = smooth(window(t, st.windupAt, r0 - 0.05))
		local exhale = smooth(window(t, r0 - 0.05, r0 + 0.12)) * (1 - smooth(window(t, at + dur, st.tailUntil)))
		lift(motion, 1.2, inflate * (1 - exhale))
		pose(motion, "head", rot(18, 0, 0), inflate * (1 - exhale))
		pose(motion, "foreL", rot(0, 0, 25), inflate)
		pose(motion, "foreR", rot(0, 0, -25), inflate)
		pose(motion, "hindL", rot(-10, 0, 25), inflate)
		pose(motion, "hindR", rot(-10, 0, -25), inflate)
		-- the exhale: the head drives forward and down, the jaw wide, the body pitches into it, the hind legs brace
		croak(motion, -18, 45, exhale)
		turnBody(motion, -10, 0, exhale)
		kick(motion, exhale * 0.5)
	end
	addLayer(st, function(t)
		local root = casterRoot(st)
		-- The balloon: swells to twice the toad over the wind-up, empties through the exhale.
		local inflate = easeOut(window(t, st.windupAt, r0 - 0.05), 1.6)
		local empty = smooth(window(t, r0, at + dur * 0.6))
		local size = (if isPet then 7.0 else 3.4) * s * inflate * (1 - 0.85 * empty)
		local ctr = nil
		if isPet and root then
			ctr = (root * CFrame.new(0, 1.4 + 1.0 * inflate * (1 - empty), 1.0)).Position
		else
			ctr = sacPoint(st)
		end
		if balloon then
			if ctr and size > 0.3 then
				balloon.Size = Vector3.one * size
				balloon.CFrame = CFrame.new(ctr)
				balloon.Transparency = 0
			else
				balloon.Transparency = 1
			end
		end
		for i, w in warts do
			if w then
				if ctr and size > 0.3 then
					local face = toCamera(ctr, UP)
					local a = i * 1.9
					local off = (face + Vector3.new(math.cos(a), 0.5 * math.sin(a * 1.7), math.sin(a)) * 0.75).Unit * size * 0.47
					w.Size = Vector3.one * size * (if i % 2 == 0 then 0.16 else 0.2)
					w.CFrame = CFrame.new(ctr + off)
					w.Transparency = 0
				else
					w.Transparency = 1
				end
			end
		end
		stamp(st, "inflate", size)
		if t < r0 then
			stamp(st, "bellowsLoad", window(t, st.windupAt, r0))
			return true
		end
		if not st.exhaled then
			st.exhaled = true
			cue("Bellows", st, origin)
			haze(st, origin + dir * 6 + UP * 8, 30, 1.2)
			burst(st, "Impact", "SpeedCone", { at = CFrame.lookAlong(origin + UP * 4, dir), size = 22, lifetime = 0.4, direction = dir })
		end
		-- The bank: bursts out at the lane start over the release, then its front rides the server sweep.
		local born = easeOut(window(t, r0, r0 + 0.14), 2)
		local k = window(t, at, at + dur)
		local frontAlong = 4 + (length - 4) * k
		local crestK = smooth(window(t, at + dur - 0.05, at + dur + 0.3))
		local collapse = window(t, at + dur + 0.3, at + dur + 0.75)
		local fade = window(t, at + dur + 0.5, st.tailUntil)
		local front = origin + dir * frontAlong
		local centre = front - dir * (H * 0.24)
		local roll = (t - r0) * 5.5 -- the lobes churn forward (radians)
		local alpha = 1 - fade
		local hb = H * (0.35 + 0.65 * born)
		for _, l in lobes do
			local p = l.part
			if p then
				if alpha > 0.003 then
					local a = l.phase + roll
					-- churn: each lobe circles forward over the top and under, in the wall's vertical plane
					local churn = fwdW * (math.sin(a) * 0.06 * H) + UP * (math.cos(a) * 0.04 * H)
					local yy = l.y * hb
					local crestUp = if l.crest then crestK * (E_CREST / E_HEIGHT - 1) * l.y * H else 0
					local crestFwd = if l.crest then fwdW * (H * 0.3 * crestK + H * 0.4 * collapse) else Vector3.zero
					local drop = if l.crest then UP * (-H * 0.55 * collapse) else Vector3.zero
					local pos = centre + acrossW * (l.x * W) + fwdW * (l.z * H) + UP * (yy + crestUp) + churn * born + crestFwd + drop
					local rr = l.r * H * (0.45 + 0.55 * born) * (1 + 0.25 * collapse)
					-- flattened and stretched across the wall, the crest pitched forward (sheared along the travel)
					local tilt = if l.crest then -0.5 - 0.6 * crestK else (if l.front then -0.25 else 0.1)
					if nearCamera(pos, 3 + rr) then
						p.Transparency = 1
					else
						placeLobe(p, pos, fwdW, rr * 1.15, rr * 0.85, rr * 1.0, tilt + 0.15 * math.sin(a), alpha)
					end
				else
					p.Transparency = 1
				end
			end
		end
		-- ember glow born in the folds between the rows
		if alpha > 0.003 and born > 0.05 then
			for _, sl in slits do
				local d = sl.d
				softPlace(sl.part, centre + acrossW * (d[1] * W) + fwdW * (d[3] * H + math.sin(roll + sl.phase) * 0.03 * H) + UP * (d[2] * hb),
					0.14 * H, alpha * (1 - 0.6 * collapse))
			end
		end
		if bankCore then
			local coreAt = centre - fwdW * (H * 0.08)
			if alpha > 0.003 and t > r0 + 0.12 and not nearCamera(coreAt + UP * (H * 0.25), 6 + H * 0.4) then
				bankCore:SetSize(Vector3.new(W * 0.46, hb * 0.34 * (1 - 0.5 * collapse), H * 0.4))
				bankCore:PivotTo(CFrame.lookAlong(coreAt, fwdW))
				bankCore:SetTransparency(1 - alpha)
			else
				hide(bankCore)
			end
		end
		local top = (H + crestK * (E_CREST * s - H)) * (1 - 0.5 * collapse)
		stamp(st, "pyroBank", top * born * alpha)
		-- The wake: pyroclastic puffs left behind the front as it rolls (PyroBank bakes), and the smouldering carpet.
		if k > 0 and k < 1 and t - lastPuff > (if reduced then 0.22 else 0.12) then
			lastPuff = t
			sburst(st, "PyroBank", { at = cameraFacing(centre + UP * (H * 0.45)), size = H * 1.5, lifetime = 0.9, color = TINT })
		end
		local carpetFade = window(t, st.tailUntil - 0.5, st.tailUntil)
		local reach = math.max(0, frontAlong - H * 0.5)
		for i, set in carpet do
			local a0 = (i - 1) / nCarpet * reach
			local a1 = i / nCarpet * reach
			set(origin + dir * a0, origin + dir * a1, width * 0.86, (1 - carpetFade) * (if reach > 1 then 1 else 0), 0.4 + 0.4 * math.sin(t * 9 + i))
		end
		stamp(st, "ashCarpet", reach * (1 - carpetFade))
		moveLight(light, centre + UP * (H * 0.2), 2.4 * born * alpha)
		-- The crest breaks at the lane's end (second set piece).
		if t >= at + dur + 0.3 and not st.crested then
			st.crested = true
			cue("BankCrest", st, front)
			ashBurst(st, front + UP * (E_CREST * s * 0.6), E_CREST * s * 1.6, 1.0, TINT_HOT)
			haze(st, front + UP * 10, 44, 1.6)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(front + UP * 0.3), size = width * 1.4, lifetime = 0.7, color = TINT_FLOOR })
		end
		return t < st.tailUntil
	end)
end

-- F · Cinder raft (LEAP 24, D-S at the landing). It crouches; an ash geyser 25 tall erupts under it and throws it up
-- (the server leap); a slab of hot pumice (studded brick, ember-lit underneath) gathers under it at the top of the arc
-- and it rides the slab down; the slab slams into the landing with ember cracks running to the disc edge.
local F_GEYSER = 25

function Moves.F(st)
	local origin, dir = frameOf(st)
	local fp = st.footprint or {}
	local center = typeof(fp.origin) == "Vector3" and fp.origin or (typeof(st.origin) == "Vector3" and st.origin or origin)
	local start = typeof(st.origin) == "Vector3" and st.origin or center
	local radius = fp.radius or 16
	local s = heroScale(st)
	local r0 = st.releaseAt
	local takeoff = r0 - 0.6
	local floorY = st.floorY or center.Y
	local geyser = newBillow(st, "column", 10, 4, 61, { top = ASHLIT, mid = ASHGREY, low = CHAR })
	-- Studio phase: the pet often starts between the camera and the avatar, so geyser lobes inside the camera's 30 deg
	-- cone within 13 studs are culled (G17: a pale lobe filled the bottom of the identity frame)
	geyser.cone = 13
	local raft = mesh(st, "BrickStudSlab", { material = Enum.Material.SmoothPlastic, color = STONE, outline = true, size = Vector3.one, cframe = PARK })
	local underglow = own(st, "Block", LAVA, NEON, Vector3.one)
	local nSpoke = if st.quality == "Reduced" then 5 else 9
	local spokes = {}
	for i = 1, nSpoke do
		local a = (i - 0.5) / nSpoke * 2 * math.pi
		spokes[i] = { set = newCrack(st), radial = Vector3.new(math.sin(a), 0, math.cos(a)) }
	end
	local light = castLight(st, LAVA, 26)
	local base = Vector3.new(start.X, floorY, start.Z)
	local landed = false
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, takeoff))
		local launch = smooth(window(t, takeoff - 0.05, takeoff + 0.12)) * (1 - smooth(window(t, takeoff + 0.25, takeoff + 0.4)))
		local ride = smooth(window(t, takeoff + 0.25, takeoff + 0.4)) * (1 - smooth(window(t, r0 - 0.05, r0)))
		local land = smooth(window(t, r0 - 0.05, r0 + 0.06)) * (1 - smooth(window(t, r0 + 0.35, st.tailUntil - 0.2)))
		squat(motion, load * (1 - launch), 0.7)
		kick(motion, launch)
		croak(motion, 20, 20, launch)
		-- riding the raft: crouched low with the legs splayed for balance, head up
		splay(motion, ride * 0.7)
		squat(motion, ride * 0.6, 0.2)
		pose(motion, "head", rot(12, 0, 0), ride)
		-- the slam: belly down, legs flung out, head driven down
		splay(motion, land)
		lift(motion, -0.45, land)
		pose(motion, "head", rot(-14, 0, 0), land)
		pose(motion, "jaw", rot(-20, 0, 0), land)
	end
	addLayer(st, function(t)
		local root = casterRoot(st)
		local bodyPos = (root and root.Position) or start
		-- Studio phase: the geyser rides under the caster (its foot follows the body until the landing), so it stays in
		-- front of the follow camera; left at the start it sat under the camera as the caster flew forward.
		if t < r0 then
			base = Vector3.new(bodyPos.X, floorY, bodyPos.Z)
		end
		-- The geyser: bursts up under the body at take-off and carries it, then collapses.
		if t >= takeoff - 0.08 then
			local rise = easeOut(window(t, takeoff - 0.08, takeoff + 0.22), 2)
			-- Studio phase: the geyser collapses by shrinking and sinking, opaque (translucent falling lobes washed the frame)
			local fall = window(t, takeoff + 0.4, r0 + 0.15)
			local h = F_GEYSER * s * rise
			if t < r0 then -- the jet ends under the raft, so the rider stays in view on top of it
				h = math.min(h, math.max(4, bodyPos.Y - floorY - 1.4))
			end
			setBillow(geyser, base - UP * (h * 0.5 * fall), h * (1 - 0.85 * fall), rise * (1 - fall), if fall > 0.97 then 0 else 1,
				1 - window(t, takeoff + 0.3, r0 + 0.3), (t - takeoff) * 2.0)
			stamp(st, "geyser", h * (1 - fall))
			if not st.erupted then
				st.erupted = true
				cue("Geyser", st, base)
				sburst(st, "AshGeyser", { at = cameraFacing(base + UP * (F_GEYSER * s * 0.45)), size = F_GEYSER * s * 1.5, lifetime = 0.9, color = TINT_ASH })
				burst(st, "Impact", "DustSkirt", { at = CFrame.new(base + UP * 0.3), size = 14, lifetime = 0.6, color = TINT })
			end
		else
			stamp(st, "raftLoad", window(t, st.windupAt, takeoff))
			return true
		end
		-- The raft: gathers under the body near the top of the arc, rides it down, lands, cools over the tail.
		local gather = smooth(window(t, takeoff + 0.2, takeoff + 0.4))
		local cool = window(t, r0 + 0.2, st.tailUntil)
		local slabW = 8.5 * s
		-- Studio phase: the slab stays under the toad through the landing (the atlas body lands where PetController
		-- puts it, which can sit off the footprint centre); it locks where the body touched down.
		if t >= r0 and not st.raftAt then
			st.raftAt = Vector3.new(bodyPos.X, floorY + 0.6, bodyPos.Z)
		end
		local slabPos = if t < r0 then bodyPos - UP * 1.6 else st.raftAt
		if raft then
			if gather > 0.01 then
				raft:SetSize(Vector3.new(slabW, 1.7 * s, slabW) * (0.4 + 0.6 * gather))
				raft:PivotTo(CFrame.lookAlong(slabPos, dir))
				raft:SetTransparency(if t < r0 then 1 - gather else cool ^ 1.5)
			else
				hide(raft)
			end
			stamp(st, "pumiceRaft", slabW * gather * (1 - cool))
		end
		if underglow then
			if gather > 0.01 and t < r0 + 0.5 then
				underglow.Size = Vector3.new(slabW * 0.9, 0.3, slabW * 0.9) * (0.4 + 0.6 * gather)
				underglow.CFrame = CFrame.lookAlong(slabPos - UP * (0.75 * s), dir)
				underglow.Transparency = 0.1 + 0.9 * window(t, r0 + 0.05, r0 + 0.5)
			else
				underglow.Transparency = 1
			end
		end
		-- The slam: ember cracks run from the raft to the disc edge by the first damaging frame (law 10).
		local spread = easeOut(window(t, r0 - 0.04, math.max(st.contactAt or r0, r0) + 0.02), 2)
		local fade = window(t, st.tailUntil - 0.5, st.tailUntil)
		for _, sp in spokes do
			sp.set(center + sp.radial * (slabW * 0.4), center + sp.radial * (slabW * 0.4 + (radius * 0.93 - slabW * 0.4) * spread),
				1.8, if t >= r0 - 0.04 then 1 - fade else 0, 1 - window(t, r0 + 0.1, st.tailUntil - 0.3))
		end
		stamp(st, "slamCracks", radius * spread * (1 - fade))
		moveLight(light, (if t < r0 then slabPos else center) + UP * 3, if t < r0 then 1.2 * gather else 2.6 * (1 - window(t, r0, r0 + 0.6)))
		if t >= r0 and not landed then
			landed = true
			cue("RaftSlam", st, center)
			sburst(st, "PumiceBurst", { at = CFrame.new(center + UP * 0.2), size = radius * 2 * 1.6, lifetime = 0.9, color = TINT_ASH })
			ashBurst(st, center + UP * 5, 24, 0.8, TINT_HOT)
			haze(st, center + UP * 5, 30, 1.2)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(center + UP * 0.3), size = radius * 2, lifetime = 0.6, color = TINT_FLOOR })
		end
		return t < st.tailUntil
	end)
	addLayer(st, floorRing(st, center, 3, radius * 0.95, r0, r0 + 0.7))
end

-- R · Ash lift (ERUPT, F-M x2). The toad rears and slams both forefeet: vents split open across the fan (soot crater
-- rims with an ember throat glowing at each foot) and columns of pale foam ash 18 tall burst out of them, the inner vents
-- on part 1, the outer vents on part 2 with a croak. Launch.
-- Rework r1 (3 Dec, lead return 3): the lobed columns read as mauve mushroom trees. Each column is now a tapered stack of
-- flattened ellipsoid foam lobes of very different sizes in cool pale ash (lit upper rims, charcoal at the foot), with
-- foam slumping and spilling down its sides (no cap wider than the body); a hot jet and a wide ember throat show at its
-- foot; up to three vents snap under enemies standing in the fan, and those columns open a gap on the camera side so the
-- launched enemy reads inside the foam.
local R_HEIGHT = 18

local function newFoamColumn(st, seed, n)
	local col = { lobes = {} }
	for i = 1, n do
		local u = (i - 0.5) / n
		local h1, h2, h3 = hash2(seed + i, 11), hash2(seed + i, 12), hash2(seed + i, 13)
		-- the first two lobes are foam slumping down the sides (flattened, tilted outward and down, away from the
		-- axis); the rest stack up the body from a quarter of the height, so the hot jet shows at the foot
		local spill = i <= 2
		local y = if spill then 0.36 + 0.14 * h3 else 0.26 + 0.7 * (i - 2.5) / math.max(1, n - 2)
		local r = if spill then 0.1 + 0.03 * h1 else (0.1 + 0.06 * h1) * (0.8 + 0.4 * u)
		local spread = if spill then 0.13 + 0.04 * h2 else (0.035 + 0.04 * h2)
		local colour = if y > 0.62 then ASHFOAM else ASHFOAMMID
		local p = ownLobe(st, colour)
		if p then
			table.insert(col.lobes, { part = p, y = y, r = r, spread = spread, a = seed * 1.3 + i * 2.39996 + (if i == 2 then 1.4 else 0), tilt = (h3 - 0.5) * 1.1, spill = spill })
		end
	end
	return col
end

-- base = floor point, h = column height, grow 0..1, alpha, spin (radians), gap = optional fn(horiz, yFrac) -> hide
local function setFoamColumn(col, base, h, grow, alpha, spin, gap)
	local g = 0.35 + 0.65 * grow
	for _, l in col.lobes do
		local p = l.part
		if p then
			if alpha > 0.003 and h > 0.1 then
				local a = l.a + spin * (0.4 + 2.5 * l.r)
				local horiz = Vector3.new(math.cos(a), 0, math.sin(a))
				local rr = l.r * h * g
				local yy = l.y * (0.4 + 0.6 * grow)
				-- foam slumps outward and down the sides as the column stands
				local slump = if l.spill then 0.05 * h * grow else 0
				local pos = base + horiz * (l.spread * h * g + slump) + UP * (yy * h - slump * 0.6)
				if nearCamera(pos, 3 + rr * 1.2) or (gap and gap(horiz, l.y)) then
					p.Transparency = 1
				else
					placeLobe(p, pos, horiz, rr * (if l.spill then 1.4 else 1.15), rr * (if l.spill then 0.55 else 0.9), rr, if l.spill then -0.6 else l.tilt, alpha)
				end
			else
				p.Transparency = 1
			end
		end
	end
end

local function enemiesInFan(center, dir, radius, half)
	local out = {}
	for _, m in CollectionService:GetTagged("BatEnemy") do
		local root = m:IsA("Model") and (m.PrimaryPart or m:FindFirstChild("HumanoidRootPart"))
		if root and root:IsA("BasePart") then
			local d = flat(root.Position - center)
			if d.Magnitude > 4 and d.Magnitude < radius * 0.9 and d.Unit:Dot(dir) > math.cos(half * 0.88) then
				table.insert(out, Vector3.new(root.Position.X, center.Y, root.Position.Z))
			end
		end
	end
	return out
end

function Moves.R(st)
	local origin, dir = frameOf(st)
	local fp = st.footprint or {}
	local parts = fp.parts or {}
	local p1 = parts[1] or fp
	local radius = p1.radius or 32
	local half = rad((p1.angle or 140) / 2)
	local center = typeof(p1.origin) == "Vector3" and p1.origin or origin
	local reduced = st.quality == "Reduced"
	local s = heroScale(st)
	local H = R_HEIGHT * s
	local at1, at2 = partAt(st, 1), partAt(st, 2)
	local rings = { { n = if reduced then 2 else 3, frac = 0.42, at = at1 }, { n = if reduced then 3 else 5, frac = 0.8, at = at2 } }
	local nLobe = if reduced then 5 else 7
	local vents = {}
	for ri, ring in rings do
		for j = 1, ring.n do
			local a = ((j - 0.5) / ring.n - 0.5) * 2 * half * 0.86
			local pos = center + yawed(dir, a) * radius * ring.frac
			table.insert(vents, {
				pos = pos, at = ring.at, h = H * (0.9 + 0.2 * hash2(ri, j)),
				col = newFoamColumn(st, ri * 10 + j, nLobe),
				trunk = mesh(st, "PillarColumn", { material = Enum.Material.SmoothPlastic, color = ASHFOAMMID, outline = false, size = Vector3.one, cframe = PARK }),
				jet = own(st, "Block", WHITE, NEON, Vector3.one),
				rim = mesh(st, "CraterRim", { material = Enum.Material.SmoothPlastic, color = SOOT, outline = false, size = Vector3.one, cframe = PARK }),
				throat = mesh(st, "RingTorus", { material = NEON, color = LAVA, outline = false, size = Vector3.one, cframe = PARK }),
				fired = false, ring = ri,
			})
		end
	end
	-- up to three vents open under enemies standing in the fan (the nearest free vent moves to each), so an enemy is
	-- launched inside a column
	local snapped = 0
	for _, e in enemiesInFan(center, dir, radius, half) do
		if snapped >= 3 then
			break
		end
		local best, bestD = nil, math.huge
		for _, v in vents do
			local d = flat(v.pos - e).Magnitude
			if not v.enemy and d < bestD then
				best, bestD = v, d
			end
		end
		if best and bestD < radius * 0.45 then
			best.pos, best.enemy = e, true
			snapped += 1
		end
	end
	local front = fanFront(st, center, dir, radius, half, at1 - 0.06, at1 + 0.03)
	local light = castLight(st, LAVA, 24)
	local counter = counterGlow(st, center + UP * 4, 0.45) -- R's Director glow sits lower in the tier: a lighter counter
	st.perform = function(t, motion)
		local rear = smooth(window(t, st.windupAt, at1 - 0.08)) * (1 - smooth(window(t, at1 - 0.08, at1)))
		local slam1 = smooth(window(t, at1 - 0.08, at1)) * (1 - smooth(window(t, at1 + 0.1, at2 - 0.06)))
		local slam2 = smooth(window(t, at2 - 0.06, at2)) * (1 - smooth(window(t, at2 + 0.8, st.tailUntil - 0.2))) -- p2: held to the peak
		turnBody(motion, 24, 0, rear)
		lift(motion, 0.8, rear)
		pose(motion, "foreL", rot(60, 0, 15), rear)
		pose(motion, "foreR", rot(60, 0, -15), rear)
		squat(motion, rear * 0.8, 0.2)
		-- slam: the forefeet drive down and out, the head ducks
		pose(motion, "foreL", rot(-25, 0, 30), slam1 + slam2)
		pose(motion, "foreR", rot(-25, 0, -30), slam1 + slam2)
		turnBody(motion, -8, 0, slam1 + slam2)
		pose(motion, "head", rot(-12, 0, 0), slam1)
		croak(motion, 34, 40, slam2)
		lift(motion, -0.3, slam1 + slam2)
	end
	addLayer(st, function(t)
		front(t)
		if t < at1 - 0.3 then
			stamp(st, "liftLoad", window(t, st.windupAt, at1))
			return true
		end
		counter(t)
		local toCam = towardCamera(center)
		local tallest = 0
		for i, v in vents do
			local open = window(t, v.at - 0.3, v.at - 0.02) -- the vent splits open before its column
			local rise = easeOut(window(t, v.at - 0.03, v.at + 0.1), 2)
			local fade = window(t, at2 + 0.55, st.tailUntil)
			if v.rim then
				v.rim:SetSize(Vector3.new(1, 0.22951, 0.96825) * 7 * s * (0.4 + 0.6 * open))
				v.rim:PivotTo(CFrame.new(v.pos + UP * 0.1))
				v.rim:SetTransparency(if open > 0.01 then 0.05 + 0.95 * fade else 1)
			end
			if v.throat then
				-- the ember throat ring at the column's foot, wider than the foam so it reads around it
				v.throat:SetSize(Vector3.new(5.6, 0.45, 5.6) * s * (0.4 + 0.6 * open))
				v.throat:PivotTo(CFrame.new(v.pos + UP * 0.35))
				v.throat:SetTransparency(if open > 0.01 then 0.05 + 0.75 * window(t, v.at + 0.4, st.tailUntil) + 0.2 * fade else 1)
				v.throat:SetColor(WHITE:Lerp(LAVA, window(t, v.at, v.at + 0.35)))
			end
			local h = v.h * (0.3 + 0.7 * rise)
			local drift = UP * (4 * fade)
			if v.jet then
				-- the hot jet in the column's foot (white-hot at the eruption, ember after): the value-three core
				if rise > 0.01 and fade < 0.98 then
					v.jet.Size = Vector3.new(2 * s, h * 0.34, 2 * s)
					v.jet.CFrame = CFrame.new(v.pos + UP * (h * 0.17))
					v.jet.Color = WHITE:Lerp(LAVA, window(t, v.at, v.at + 0.15))
					v.jet.Transparency = 0.05 + 0.95 * fade
				else
					v.jet.Transparency = 1
				end
			end
			if v.trunk then
				-- a slim foam trunk through the lobes: the column reads as one upright body, not a pile
				if rise > 0.01 and fade < 0.98 then
					local w = 3.2 * s * (1 - 0.3 * fade)
					v.trunk:SetSize(Vector3.new(w * 0.7, h * 0.5, w * 0.7)) -- a core inside the foam smoke, under its top
					v.trunk:PivotTo(CFrame.new(v.pos + drift * 0.5))
					v.trunk:SetTransparency(if v.enemy then 1 else fade)
				else
					hide(v.trunk)
				end
			end
			if rise > 0.01 then
				local gap = nil
				if v.enemy then
					gap = function(horiz, y)
						return y > 0.22 and y < 0.78 and horiz:Dot(toCam) > 0.35
					end
				end
				setFoamColumn(v.col, v.pos + drift, h, rise, 1 - fade, (t - v.at) * 1.4, gap)
				tallest = math.max(tallest, h * (1 - fade))
			else
				setFoamColumn(v.col, v.pos, 0, 0, 0, 0)
			end
			if t >= v.at and not v.fired then
				v.fired = true
				if not reduced or i % 2 == 1 then
					sburst(st, "AshGeyser", { at = cameraFacing(v.pos + UP * (v.h * 0.45)), size = v.h * 1.4, lifetime = 0.8, color = TINT_ASH })
				end
				if i == 1 or v.ring == 2 and not st.secondWave then
					if v.ring == 2 then
						st.secondWave = true
					end
					cue("AshLift", st, v.pos)
					burst(st, "Impact", "DustSkirt", { at = CFrame.new(center + dir * (radius * 0.45) + UP * 0.3), size = radius * 0.9, lifetime = 0.7, color = TINT_ASH })
				end
			end
		end
		stamp(st, "ashColumns", tallest)
		-- low light: it warms the vents and the feet of the columns, not the foam tops (r1: it pinked them)
		moveLight(light, center + dir * (radius * 0.5) + UP * 2, 2.2 * window(t, at1 - 0.03, at1 + 0.05) * (1 - window(t, at2 + 0.3, st.tailUntil)))
		if t >= at2 + 0.05 and not st.hazed then
			st.hazed = true
			haze(st, center + dir * (radius * 0.55) + UP * 9, 40, 1.4)
		end
		return t < st.tailUntil
	end)
end

-- ── Q set piece: an ash grade, one per client ───────────────────────────────────────────────────────────────
-- Through the shared SkySetPiece arbiter: it captures the base once for every overlapping sky cast and restores it when
-- the last one ends. The grade dims and greys the scene a step (ash fall) so the pale foam column and its crimson
-- lightning read; the red identity stays in the lightning and the caldera cracks, never in the sky.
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
	local piece = SkySetPiece and SkySetPiece.Push("L04") or nil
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
	-- Ash grade: a step darker and greyer with a warm ash atmosphere closing in (ash fall), so the pale foam column and
	-- the crimson lightning read against it. The red stays in the lightning and the caldera cracks, never in the sky.
	local a = sk.atmo
	sk.piece:Set({
		ColorCorrection = { Saturation = -0.3 * amount, Brightness = (if sk.reduced then -0.06 else -0.12) * amount,
			Contrast = 0.12 * amount, TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(234, 240, 248), amount) }, -- r1: cool ash (the warm tint pinked the foam)
		Atmosphere = a and {
			Color = a.Color:Lerp(Color3.fromRGB(88, 92, 100), amount),
			Decay = a.Decay:Lerp(Color3.fromRGB(54, 56, 64), amount),
			Haze = a.Haze + (1.2 - a.Haze) * amount,
			Glare = a.Glare + (0 - a.Glare) * amount,
			Density = a.Density + (math.max(a.Density, 0.3) - a.Density) * amount,
		} or nil,
	})
end

-- Q · Caldera foam (PILLAR, five D-L parts 30 ahead). Timeline and framing in the PROGRESS Decisions.
-- Wind-up: the floor ahead cracks (ember lines run out from the centre) and sinks into a caldera (a soot pit inside a
-- raised soot rim, ember pockets in the cracks); a giant warty ash toad rises in it and swells to 15 across, quivering,
-- its warts glowing hotter, its throat sac ballooning, turned three-quarter to the camera; the grade dims to ash.
-- Release (part 1, Launch): the toad bursts, its body flung out in lobes, and the eruption column goes up through it,
-- 70 tall: pale pumice-foam lobes (lit FOAM over shaded foam, soot at the foot) round a soot core that shows between
-- them, leaning a little toward the camera so its crown reads; crimson lightning forks crackle inside it.
-- Parts 2-4: pumice bombs arc out of the column and crater the field (a soot rim with an ember throat, PumiceBurst).
-- Part 5 (sweep 0.6, Slow): grey foam floods out from the caldera to the disc edge as a ring of lobes and sets to
-- stone; the column drifts up and thins over the tail.
local Q_COLUMN = 70 -- studs: the eruption column (Q 45+)
local Q_TOAD = 18 -- studs: the giant toad's body scale (Studio phase: 14 hid behind the gate's enemies; 18 = 15+ across)
-- Rework r1: the lean is now slightly AWAY from the camera (toward the camera lifted the crown out of the frame)
local Q_LEAN = 0 -- studs toward the camera per stud of column height (r1: upright; toward the camera lifted the crown out)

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
	return along > 0 and along < len - 34 and lateral < 5 + 0.15 * along
end

function Moves.Q(st)
	local fp = st.footprint or {}
	local partsFp = fp.parts or {}
	local p1 = partsFp[1] or {}
	local origin0, dir = frameOf(st)
	local center = typeof(p1.origin) == "Vector3" and p1.origin or (origin0 + dir * 30)
	local fieldR = p1.radius or 30
	local reduced = st.quality == "Reduced"
	local s = heroScale(st)
	local w0, r0 = st.windupAt, st.releaseAt
	local at = {}
	for i = 1, 5 do
		at[i] = partAt(st, i)
	end
	local burstAt = r0
	local floodAt = at[5]
	local floodDur = 0.6
	local Hc = Q_COLUMN * s
	local D = Q_TOAD * s
	local sky = acquireSky(st, center)
	if sky then
		sky.startAt = math.max(sky.startAt, w0 + 0.3)
		sky.fullAt = math.max(sky.fullAt, burstAt + 0.3)
	end
	local toCam = towardCamera(center)
	local across = Vector3.new(-toCam.Z, 0, toCam.X)
	local face = CFrame.Angles(0, rad(35), 0):VectorToWorldSpace(toCam) -- the toad turned three-quarter
	local side = Vector3.new(-face.Z, 0, face.X)
	local lean = toCam * Q_LEAN

	-- The caldera: cracks, the pit and its rim.
	local nCrack = if reduced then 4 else 8
	local cracks = {}
	for i = 1, nCrack do
		local a = (i - 0.5) / nCrack * 2 * math.pi + 0.2
		cracks[i] = { set = newCrack(st), radial = Vector3.new(math.sin(a), 0, math.cos(a)), reach = 0.78 + 0.14 * hash2(i, 51) }
	end
	-- r1 (lead return 5): a crack running toward the camera stops 14 studs short of it (a vented Q's 1.35x cracks
	-- reached the foreground at the close default Play camera)
	local function capToCamera(radial, len)
		local cam = Workspace.CurrentCamera
		if not cam then
			return len
		end
		local d = flat(cam.CFrame.Position - center)
		local along = d:Dot(radial)
		if along > 0 and (d - radial * along).Magnitude < 12 then
			return math.min(len, math.max(3, along - 14))
		end
		return len
	end
	local pit = mesh(st, "ShockDisc", { material = Enum.Material.SmoothPlastic, color = SOOT, outline = false, size = Vector3.one, cframe = PARK })
	local rim = mesh(st, "CraterRim", { material = Enum.Material.SmoothPlastic, color = SCORCH, outline = false, size = Vector3.one, cframe = PARK })

	-- The giant toad.
	local toadColour = TOADSKIN -- r1: warty olive-grey (grey merged into the column)
	local function ball(colour, material)
		return own(st, "Ball", colour, material or Enum.Material.SmoothPlastic, Vector3.one)
	end
	local toad = {
		body = ball(toadColour), head = ball(toadColour), sac = ball(ASHLIT),
		-- Studio phase: bulging ember-gold eyes (Neon) with a soot pupil read as a creature at 50 studs; soot eyes did not
		eyeL = ball(Color3.fromRGB(255, 150, 40), NEON), eyeR = ball(Color3.fromRGB(255, 150, 40), NEON), pupilL = ball(SOOT), pupilR = ball(SOOT),
		footL = ball(CHAR), footR = ball(CHAR),
		hipL = if reduced then nil else ball(toadColour), hipR = if reduced then nil else ball(toadColour),
		warts = {},
	}
	for i = 1, (if reduced then 1 else 7) do
		toad.warts[i] = ball(LAVA, NEON)
	end

	-- The column: lobes round a soot core, with crimson lightning inside.
	-- Rework r1 (lead return 1): flattened ellipsoid foam lobes of very different sizes (balloons before), set wider
	-- apart round a wider soot core so the core shows between them; the column flares from a third of its height into
	-- a wide umbrella of foam at the top; lower lobes charcoal, upper rims lit FOAM.
	local core = mesh(st, "PillarColumn", { material = Enum.Material.SmoothPlastic, color = SOOT, outline = false, size = Vector3.one, cframe = PARK })
	local nCol = if reduced then 12 else 24
	local lobes = {}
	for i = 1, nCol do
		-- a fifth under the toad, half in the band the follow camera sees above it (0.2-0.58), the rest the crown
		local u = (i - 0.5) / nCol
		local y = if u < 0.2 then u else (if u < 0.7 then 0.2 + 0.38 * (u - 0.2) / 0.5 else 0.58 + 0.42 * (u - 0.7) / 0.3)
		local h1, h2, h3 = hash2(i, 61), hash2(i, 62), hash2(i, 63)
		local colour = if y < 0.14 then CHAR elseif h1 > (if y > 0.5 then 0.25 else 0.55) then FOAM else FOAMSHADE
		local p = ownLobe(st, colour)
		if p then
			local spread = if y < 0.3 then 10.5 + 3 * y else 11.4 + 21 * ((y - 0.3) / 0.7) ^ 1.6
			-- a small lit cap lobe on the upper rim of each big lobe (Full): cauliflower outline, lit edges up top only
			local cap = if not reduced and h2 > 0.5 then ownLobe(st, FOAM) else nil
			table.insert(lobes, { part = p, cap = cap, y = y, a = i * 2.39996, spread = spread, r = (4 + 4 * h2) * (1 + 0.25 * y),
				tilt = (h3 - 0.5) * 0.5, flat = if y > 0.7 then 0.58 else 0.75 })
		end
	end
	-- fewer, longer crimson forks running up inside the column (r1: six short forks read as a scribble on top)
	local nBolt = if reduced then 2 else 3
	local bolts = {}
	for i = 1, nBolt do
		bolts[i] = {
			red = mesh(st, "BoltFork", { material = NEON, color = BOLT, outline = false, size = Vector3.one, cframe = PARK }),
			white = if not reduced and i == 1 then mesh(st, "BoltFork", { material = NEON, color = WHITE, outline = false, size = Vector3.one, cframe = PARK }) else nil,
			slot = -1,
		}
	end

	-- Pumice bombs (parts 2-4) and their craters.
	local bombs = {}
	local perPart = if reduced then 3 else 5
	for k = 2, 4 do
		for j = 1, perPart do
			local n = k * 10 + j
			local rr = fieldR * 0.82 * math.sqrt(0.12 + 0.88 * hash2(n, 71))
			local az = hash2(n, 72) * 2 * math.pi
			local land = center + Vector3.new(math.cos(az), 0, math.sin(az)) * rr
			if blocksView(land, center) then
				land = land + across * 12
			end
			table.insert(bombs, {
				landAt = at[k], launchAt = at[k] - 0.6 - 0.1 * hash2(n, 73), land = land,
				from = center + lean * (Hc * 0.55) + UP * (Hc * 0.55) + Vector3.new(math.cos(az), 0, math.sin(az)) * 6,
				chunk = mesh(st, "BrickChunk", { material = Enum.Material.SmoothPlastic, color = STONE, outline = true, size = Vector3.one, cframe = PARK }),
				crater = mesh(st, "CraterRim", { material = Enum.Material.SmoothPlastic, color = SOOT, outline = false, size = Vector3.one, cframe = PARK }),
				glow = if not reduced then mesh(st, "RingTorus", { material = NEON, color = LAVA, outline = false, size = Vector3.one, cframe = PARK }) else nil,
				spin = hash2(n, 74) * 6, fired = false, n = n,
			})
		end
	end

	-- The foam flood (part 5): a ring of foam lobes running out to the disc edge, the foam sheet setting behind it.
	local nFlood = if reduced then 8 else 12
	local flood = {}
	for i = 1, nFlood do
		local p = ball(FOAMSHADE)
		if p then
			table.insert(flood, { part = p, a = (i - 0.5) / nFlood * 2 * math.pi, r = 2.6 + 1.2 * hash2(i, 81) })
		end
	end
	local sheet = mesh(st, "ShockDisc", { material = Enum.Material.SmoothPlastic, color = FOAMSHADE, outline = false, size = Vector3.one, cframe = PARK })
	local light = castLight(st, LAVA, 30)
	local counter = counterGlow(st, center + UP * 4)

	st.perform = function(t, motion)
		local swell = smooth(window(t, w0, r0 - 0.1))
		local shake = swell * (1 - window(t, r0, r0 + 0.1))
		local pop = smooth(window(t, r0 - 0.1, r0 + 0.05)) * (1 - smooth(window(t, r0 + 0.3, r0 + 0.7)))
		local watch = smooth(window(t, r0 + 0.5, r0 + 0.9)) * (1 - smooth(window(t, st.tailUntil - 0.5, st.tailUntil)))
		squat(motion, swell * (1 - pop), 0.6)
		croak(motion, 22 * swell, 18 * swell, 1)
		pose(motion, "spine", rot(3 * math.sin((t - w0) * 38), 0, 2 * math.sin((t - w0) * 31)), shake)
		-- the call: a jump and a full croak as the column goes up
		kick(motion, pop)
		croak(motion, 30, 45, pop)
		lift(motion, 1.4, pop)
		-- then it sits up and watches the eruption, throat pulsing
		pose(motion, "head", rot(14 + 4 * math.sin((t - r0) * 6), 0, 0), watch)
		pose(motion, "throat", rot(-6 * math.max(0, math.sin((t - r0) * 6)), 0, 0), watch)
	end

	-- The caldera and the toad.
	addLayer(st, function(t)
		counter(t)
		local crackK = easeOut(window(t, w0 + 0.1, w0 + 0.9), 2)
		local endFade = window(t, st.tailUntil - 0.6, st.tailUntil)
		local glow = 0.4 + 0.6 * smooth(window(t, w0 + 0.3, r0)) * (1 - window(t, floodAt, floodAt + floodDur))
		for _, c in cracks do
			c.set(center + c.radial * 3, center + c.radial * capToCamera(c.radial, 3 + (fieldR * c.reach - 3) * crackK), 2.4 * s,
				if t >= w0 + 0.1 then 1 - endFade else 0, glow)
		end
		stamp(st, "calderaCracks", fieldR * crackK * (1 - endFade))
		local sink = smooth(window(t, w0 + 0.3, w0 + 1.1))
		local pitR = fieldR * 0.5 * sink
		if pit then
			if pitR > 0.5 then
				pit:SetSize(Vector3.new(2 * pitR, 0.2, 2 * pitR))
				pit:PivotTo(CFrame.new(center + UP * 0.06))
				pit:SetTransparency(0.15 + 0.85 * endFade)
			else
				hide(pit)
			end
		end
		if rim then
			if pitR > 0.5 then
				rim:SetSize(Vector3.new(1, 0.22951 * 0.6, 0.96825) * 2.3 * pitR)
				rim:PivotTo(CFrame.new(center))
				rim:SetTransparency(endFade)
			else
				hide(rim)
			end
		end
		stamp(st, "caldera", pitR * (1 - endFade))
		-- The toad: rises over the early wind-up, swells to 15 across by the release, bursts outward over 0.35 s.
		local rise = smooth(window(t, w0 + 0.25, w0 + 0.75))
		local swell = 0.35 + 0.65 * easeOut(window(t, w0 + 0.4, r0 - 0.05), 1.4)
		-- Studio phase: the toad holds whole for 0.12 s with the column punching up through it (the identity frame), then
		-- flies apart opaque, shrinking (no translucent lobes).
		local burstK = window(t, burstAt + 0.15, burstAt + 0.55)
		local quiver = 0.25 * D * 0.02 * math.sin((t - w0) * 40) * smooth(window(t, w0 + 0.8, r0))
		local d = D * swell * (1 + 0.15 * burstK) + quiver
		local alpha = if t < w0 + 0.25 or burstK > 0.97 then 0 else 1
		local bodyC = center + UP * (d * 0.56 - (1 - rise) * d * 0.8) -- sits up out of the caldera, above the enemies (r1: 0.46 -> 0.56)
		local function place(p, pos, size, a, outward)
			if not p then
				return
			end
			if a <= 0.003 or size < 0.1 then
				p.Transparency = 1
				return
			end
			local fly = Vector3.zero
			if outward and burstK > 0 then
				local away = pos - bodyC
				fly = (if away.Magnitude > 0.1 then away.Unit else UP) * (10 * burstK) + UP * (8 * burstK)
			end
			local sz = size * (1 - 0.7 * burstK)
			-- r1 (lead return 5): pieces flying toward the camera vanish before they reach its cone
			if nearCamera(pos + fly, 5 + sz * 0.6, 22) then
				p.Transparency = 1
				return
			end
			p.Size = Vector3.one * sz
			p.CFrame = CFrame.new(pos + fly)
			p.Transparency = 1 - a
		end
		place(toad.body, bodyC, d * 0.78, alpha, true)
		place(toad.hipL, bodyC + side * d * 0.28 - face * d * 0.15 - UP * d * 0.12, d * 0.5, alpha, true)
		place(toad.hipR, bodyC - side * d * 0.28 - face * d * 0.15 - UP * d * 0.12, d * 0.5, alpha, true)
		local headC = bodyC + face * d * 0.38 + UP * d * 0.06
		place(toad.head, headC, d * 0.5, alpha, true)
		for k, sgn in { L = 1, R = -1 } do
			local eye = headC + face * d * 0.1 + side * sgn * d * 0.14 + UP * d * 0.19
			place(toad["eye" .. k], eye, d * 0.17, alpha, true)
			place(toad["pupil" .. k], eye + face * d * 0.075 + UP * d * 0.01, d * 0.07, alpha, true)
			place(toad["foot" .. k], bodyC + face * d * 0.36 + side * sgn * d * 0.3 - UP * d * 0.33, d * 0.2, alpha, true)
		end
		local sacSize = d * (0.22 + 0.2 * smooth(window(t, w0 + 0.6, r0)))
		place(toad.sac, headC + face * d * 0.13 - UP * d * 0.2, sacSize, alpha, true)
		local hot = smooth(window(t, w0 + 0.6, r0))
		local camSide = (toCam - face * 0.2).Unit
		for i, w in toad.warts do
			local a = i * 0.9 + 0.4
			local dirW = (camSide + Vector3.new(math.cos(a), 0.8 * math.sin(a * 1.3) + 0.35, math.sin(a)) * 0.8).Unit
			place(w, bodyC + dirW * d * 0.38, d * (0.06 + 0.04 * hot), alpha * (0.3 + 0.7 * hot), true)
		end
		stamp(st, "giantToad", d * 1.06 * alpha)
		if t >= w0 + 0.3 and not st.sank then
			st.sank = true
			cue("CalderaCrack", st, center)
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(center + UP * 0.3), size = fieldR * 1.3, lifetime = 0.9, color = TINT })
		end
		return t < st.tailUntil
	end)

	-- The eruption column, its lightning, the bombs and the flood.
	addLayer(st, function(t)
		if t < burstAt - 0.02 then
			return true
		end
		-- r1: the column reaches 70 by release + 0.14, so the held frame (release + 0.1) shows it nearly whole
		local up = easeOut(window(t, burstAt - 0.02, burstAt + 0.14), 1.6)
		local thin = window(t, floodAt + 0.2, st.tailUntil)
		local hv = Hc * up
		local drift = UP * (12 * thin)
		local base = Vector3.new(center.X, st.floorY or center.Y, center.Z)
		if core then
			if hv > 1 then
				local w = 10 * s * (1 - 0.4 * thin)
				core:SetSize(Vector3.new(w * 0.6, hv * 0.55, w * 0.6)) -- a core inside the foam smoke, under its top
				core:PivotTo(CFrame.lookAt(base + drift * 0.5, base + drift * 0.5 + (UP + lean).Unit) * CFrame.Angles(-math.pi / 2, 0, 0)) -- +Y along the lean
				core:SetTransparency(thin ^ 0.8)
			else
				hide(core)
			end
		end
		local live = 0
		-- The column punches up out of the toad's back: lobes under the toad's top stay hidden until it flies apart, so
		-- the held frame shows the whole toad with the column standing out of it (identity frame).
		local hideBelow = Q_TOAD * s * 0.9 * (1 - window(t, burstAt + 0.15, burstAt + 0.45))
		-- r1: until the toad flies apart, lobes on the camera side stay above its head (Q_TOAD * 1.2) so the swollen toad
		-- reads whole in front of the column; lobes behind and beside it may start lower
		local hideNear = Q_TOAD * s * 1.2 * (1 - window(t, burstAt + 0.15, burstAt + 0.45))
		for _, l in lobes do
			local yy = l.y * Hc
			local p = l.part
			local la = l.a + (t - burstAt) * (0.35 + 0.2 * l.y)
			local nearSide = Vector3.new(math.cos(la), 0, math.sin(la)):Dot(toCam) > 0.2
			if yy <= hv + 2 and thin < 0.999 and yy >= hideBelow and not (nearSide and yy < hideNear) then
				local a = l.a + (t - burstAt) * (0.35 + 0.2 * l.y)
				local spread = l.spread * s * (0.6 + 0.4 * up) * (1 + 0.25 * thin)
				local horiz = Vector3.new(math.cos(a), 0, math.sin(a))
				local pos = base + horiz * spread + lean * yy + UP * yy + drift * (0.4 + l.y)
				local grow = clamp01((hv - yy) / 6 + 0.3)
				local rr = l.r * s * grow * (1 + 0.3 * thin)
				placeLobe(p, pos, horiz, rr * 1.25, rr * l.flat, rr, l.tilt, 1 - thin ^ 1.2)
				if l.cap then
					placeLobe(l.cap, pos + horiz * (rr * 0.45) + UP * (rr * l.flat * 0.62), horiz, rr * 0.62, rr * 0.4, rr * 0.55, l.tilt - 0.3, 1 - thin ^ 1.2)
				end
				live += 1
			else
				p.Transparency = 1
				if l.cap then
					l.cap.Transparency = 1
				end
			end
		end
		stamp(st, "eruptionColumn", hv * (1 - thin))
		-- Lightning: crimson forks (white cores on half) re-strike inside the column every 0.09 s until the flood.
		local boltOn = t >= burstAt + 0.04 and t < floodAt + 0.25
		local slot = math.floor((t - burstAt) / 0.14)
		local shown = 0
		for i, b in bolts do
			local lit = boltOn and hash2(slot * 7 + i, 91) > 0.2
			if lit then
				if b.slot ~= slot then
					b.slot = slot
					-- a long fork running up the column inside the foam (lobes overlap its edges), from above the toad
					local len = (22 + 10 * hash2(slot * 7 + i, 94)) * s
					-- BoltFork's pivot is at its foot: the fork starts just above the toad's back and runs up 22-32
					local y0 = (0.15 + 0.08 * hash2(slot * 7 + i, 92)) * Hc
					local ang = (hash2(slot * 7 + i, 93) - 0.5) * 1.6
					local off = CFrame.Angles(0, ang, 0):VectorToWorldSpace(toCam) * 17 * s -- in the near face: lobes overlap its edges
					local roll = (hash2(slot * 7 + i, 95) - 0.5) * 0.5
					b.cf = CFrame.lookAlong(base + lean * y0 + UP * y0 + off, toCam) * CFrame.Angles(0, 0, roll) -- planar: faces the camera
					b.size = Vector3.new(len * 0.42, len, 0.5)
				end
				if b.red then
					b.red:SetSize(b.size)
					b.red:PivotTo(b.cf)
					b.red:SetTransparency(0)
				end
				if b.white then
					b.white:SetSize(b.size * Vector3.new(0.45, 0.9, 1))
					b.white:PivotTo(b.cf * CFrame.new(0, 0, -0.2))
					b.white:SetTransparency(0)
				end
				shown += 1
			else
				hide(b.red)
				hide(b.white)
			end
		end
		stamp(st, "lightning", shown)
		-- r1: a low light on the caldera and the column's foot (at 14 up it pinked the foam)
		moveLight(light, base + UP * 3 + toCam * 6, (1.2 + 1.8 * (if shown > 0 then 1 else 0)) * (1 - thin) * up)
		if t >= burstAt + 0.15 and not st.toadBurst then
			st.toadBurst = true -- the toad's burst flipbook fires as it flies apart (r1: at the release it veiled the toad)
			ashBurst(st, base + UP * (D * 0.5), D * 2.2, 0.9, TINT_FOAMBURST)
		end
		if not st.erupted then
			st.erupted = true
			cue("Eruption", st, base)
			-- r1: the plume sheet stands just behind the column axis, so the lobes stay in front and it fills between them
			sburst(st, "EruptionPlume", { at = cameraFacing(base - toCam * 6 + UP * (Hc * 0.4)), size = Hc * 1.1, lifetime = 1.6, color = TINT_FOAM })
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(base + UP * 0.3), size = fieldR * 2, lifetime = 0.8, color = TINT_FLOOR })

			haze(st, base + UP * 14, 60, 2.0)
		end
		-- Bombs.
		local falling = 0
		for i, bm in bombs do
			local k = window(t, bm.launchAt, bm.landAt)
			if bm.chunk then
				if t >= bm.launchAt and t < bm.landAt then
					local apex = 10
					local pos = bm.from:Lerp(bm.land + UP * 1.2, k) + UP * (4 * apex * k * (1 - k))
					bm.chunk:SetSize(Vector3.new(1, 0.62667, 0.65587) * 3.4 * s)
					bm.chunk:PivotTo(CFrame.new(pos) * CFrame.Angles(bm.spin * k, bm.spin * 0.7 * k, 0))
					bm.chunk:SetTransparency(0)
					falling += 1
				else
					hide(bm.chunk)
				end
			end
			local craterK = easeOut(window(t, bm.landAt, bm.landAt + 0.12), 2)
			local cfade = window(t, st.tailUntil - 0.7, st.tailUntil)
			if bm.crater then
				if t >= bm.landAt then
					bm.crater:SetSize(Vector3.new(1, 0.22951, 0.96825) * 6 * s * (0.5 + 0.5 * craterK))
					bm.crater:PivotTo(CFrame.new(bm.land))
					bm.crater:SetTransparency(cfade)
				else
					hide(bm.crater)
				end
			end
			if bm.glow then
				if t >= bm.landAt then
					bm.glow:SetSize(Vector3.new(2.4, 0.3, 2.4) * s)
					bm.glow:PivotTo(CFrame.new(bm.land + UP * 0.35))
					bm.glow:SetTransparency(0.1 + 0.9 * window(t, bm.landAt + 0.2, bm.landAt + 1.2))
				else
					hide(bm.glow)
				end
			end
			if t >= bm.landAt and not bm.fired then
				bm.fired = true
				if not reduced or i % 2 == 1 then
					sburst(st, "PumiceBurst", { at = CFrame.new(bm.land + UP * 0.2), size = 16 * s, lifetime = 0.7, color = TINT_ASH })
				end
				if i % perPart == 1 then
					cue("PumiceBomb", st, bm.land)
				end
			end
		end
		stamp(st, "pumiceBombs", falling)
		-- The flood: the front rides the server sweep out to the disc edge, the sheet sets to stone behind it.
		local fk = window(t, floodAt, floodAt + floodDur)
		local setK = window(t, floodAt + floodDur, floodAt + floodDur + 0.8)
		local ffade = window(t, st.tailUntil - 0.5, st.tailUntil)
		local fr = 3 + (fieldR * 0.95 - 3) * fk
		local frontOn = t >= floodAt - 0.02
		for _, f in flood do
			local p = f.part
			local pos = base + Vector3.new(math.cos(f.a), 0, math.sin(f.a)) * (fr - f.r * 0.4)
			if frontOn and ffade < 0.999 and not nearCamera(pos, 10) then
				local r = f.r * s * (1 - 0.45 * setK)
				p.Size = Vector3.one * 2 * r
				p.CFrame = CFrame.new(pos + UP * (r * (0.6 - 0.5 * setK)))
				p.Color = FOAMSHADE:Lerp(STONE, setK)
				p.Transparency = ffade
			else
				p.Transparency = 1
			end
		end
		if sheet then
			if frontOn and fr > 3.5 then
				sheet:SetSize(Vector3.new(2 * fr * 0.97, 0.5, 2 * fr * 0.97))
				sheet:PivotTo(CFrame.new(base + UP * 0.12))
				sheet:SetColor(FOAMSHADE:Lerp(STONE, setK))
				sheet:SetTransparency(0.2 + 0.8 * ffade)
			else
				hide(sheet)
			end
		end
		stamp(st, "foamFlood", if frontOn then fr * (1 - ffade) else 0)
		if t >= floodAt and not st.flooded then
			st.flooded = true
			cue("FoamFlood", st, base)
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(base + UP * 0.3), size = fieldR * 2, lifetime = 0.9, color = TINT_ASH })
		end
		return t < st.tailUntil
	end)
	addLayer(st, floorRing(st, center, 6, fieldR * 0.95, burstAt, burstAt + 1.0))
end

-- ── Event handling ───────────────────────────────────────────────────────────────────────────────
local recent = {}
L04.Recent = recent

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
	st.pressure = pressureOf(st)
	local move = Moves[st.slot]
	if move then
		local ok, err = pcall(move, st)
		if not ok then
			noteError(err)
			warn("[L04] " .. tostring(err))
		end
	end
	-- Pressure: the throat sac every cast, the vent column on a spending cast (hook.wind, S01's spend + scale).
	local ok, err = pcall(function()
		sacLayer(st)
		ventLayer(st)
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
		L04.Stats.poseMicros += us
		L04.Stats.poseFrames += 1
		L04.Stats.poseMaxMicros = math.max(L04.Stats.poseMaxMicros, us)
	end
	-- Skinned rig (p2, AshbellRig): a cast that ended mid-pose releases its bones (applyBonePose resets what it no
	-- longer poses).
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
		ok, err = pcall(softFlush, st)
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
	if not L04.frozen then
		local ok, err = pcall(stepSky, now)
		if not ok then
			noteError(err)
		end
	end
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function L04.Start()
	if started then
		return
	end
	started = true
	L04.connections = {}
	RunService:BindToRenderStep("L04SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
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
		if not remote or L04.stopped then
			return
		end
		L04.connections[#L04.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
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

function L04.Debug()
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
	return { stats = stats, pose = L04.Stats, live = live, sky = ashSky ~= nil,
		species = Species ~= nil, speciesEffects = Species and (function()
			local out = {}
			for k in Species do
				table.insert(out, k)
			end
			return out
		end)() or nil }
end

-- Studio capture helper: wait for the next L04 cast of `slot` (optionally `kind` "avatar"/"pet"), then freeze the
-- Cast Director clock (which also holds these layers) at st[field] + offset. Returns the cast's clocks.
function L04.WaitFreeze(slot, field, offset, kind, timeout)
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
		L04.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

function L04.FreezeAt(castId, field, offset)
	local st = casts[castId]
	if not IS_STUDIO or not st then
		return { error = "no cast" }
	end
	if Director and Director.Thaw then
		Director.Thaw()
	end
	L04.frozen = false
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	local deadline = os.clock() + 10
	while clockOf(castId) < target and os.clock() < deadline do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		L04.frozen = true
	end
	return { castId = castId, frozenAt = clockOf(castId) - st.windupAt }
end

function L04.Thaw()
	L04.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy (bindings, listeners, live casts, the ash sky, hidden bodies) and require a fresh clone.
function L04.Stop()
	L04.stopped = true
	RunService:UnbindFromRenderStep("L04SpeciesLayers")
	for _, c in L04.connections or {} do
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

function L04.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	L04.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("L04StudioBridge")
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

function L04.LayerLog(castId)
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
function L04.Probe(effect, at, size)
	if not IS_STUDIO or not Flip then
		return nil
	end
	local ok, h = pcall(Flip.Burst, LIB, effect or "FireBurst", { at = CFrame.new(at or Vector3.new(10, 10, 340)), size = size or 40, castId = "l18probe",
		quality = "Full", speciesId = KIT_ID, color = TINT, loopFor = 3 })
	return { ok = ok, handle = ok and h ~= nil, err = (not ok) and tostring(h) or nil, budget = Flip.Budget and Flip.Budget("l18probe") }
end

-- Studio bench: re-pose cost of n L04 atlas bodies with a full cast pose (the re-pose is per L04 body only).
function L04.Bench(n, frames)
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

L04.Moves = Moves

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("L04StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "L04StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = L04[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

L04.Start()

return L04
