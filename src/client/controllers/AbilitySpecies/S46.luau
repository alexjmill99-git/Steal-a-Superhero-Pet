--!nonstrict
-- S46 Mendgill species layers for the pet ability overhaul (Phase 4 batch 6, claude-ability-s46-1203).
--
-- Kit: Shared.Pets.AbilityKits.S46 (roster-4 "S46 Mendgill": regeneration and adaptation, Tier 3, Standard). This module
-- draws what is specific to the species on top of the Cast Director's shared spectacle stack: the tail lash's standing
-- salmon whip crescents and the shed tail flying as a spinning pink blade (a new tail regrows on the pet); the
-- overgrowth's branching salmon coral tree 28 tall over three rings of coral spears that crumble to petals; the shed
-- skin, a full salmon copy of the axolotl that runs the lane and bursts into a healing pink cloud 14 tall; the adapt
-- ripple (a colour band runs over its skin and out as a ring) with emerald shell plates spiralling up 18 tall and
-- clamping onto the body; and the Hydra set piece (eight, then sixteen salmon axolotl heads with emerald frills on thick
-- necks 40 long, rooted in staggered rows behind the field, striking one after another, splitting, striking together,
-- withering to pale-green petals over a bottle-green field). Hook: abilityKit.hook.regrow (server op "regrow"): every
-- cast heals the caster and nearby allies (heal motes rise from each healed body) and the Growth counter draws the pet's
-- limbs larger (client-side only, restored at End). Plain parts come from a small own pool, the Niagara layers play
-- through AbilityFlipbookPlayer (shared Energy/Impact bakes plus the species bakes in Shared.Vfx.S46MendgillNiagara,
-- registered as AbilityLibrary.Mendgill), and the pet performance re-poses the AtlasPetRig axolotl.
-- The avatar's body belongs to the universal cast clip (AvatarCastAnimator); S46 draws only hand-side buds there.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "S46". It listens to EchowingNet.CastFX itself; the Cast Director loads it
-- from controllers/AbilitySpecies. Plumbing from the F01 Razorlynx template (batch 5, S50/L08 lineage, K3 law 11 fix).
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at, tailUntil) on
-- CastDirector.Clock(castId), so hit-stop pauses these layers with the rest of the cast; casts end on the cast clock.
-- Ownership in motion: gill twigs, the hand bud, the regrowing tail, the shell plates and heal motes follow the caster
-- every frame; whip crescents, the flying blade, coral, the running copy and its cloud, the ring and the hydra stay at
-- their server positions.
--
-- Performance: keyed by anatomical channel through CHANNEL (channel -> atlas group), so a rebuilt rig is a map edit.
-- Studio entry: S46.Debug(), S46.WaitFreeze(...), S46.FreezeAt(...), S46.Thaw(), S46.LayerLog(), S46.Bench(n, frames),
-- S46.Stats (poseMicros / poseFrames / poseMaxMicros).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local S46 = {}

local KIT_ID = "S46"
local LIB = "Mendgill" -- species Niagara library (S46MendgillNiagara, registered at module start)
local player = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local UP = Vector3.yAxis
local rad = math.rad
local PARK = CFrame.new(0, -4096, 0)

-- ── Species data (batch 6 template: palette, tints, Niagara systems and the channel map are in the head part) ──
-- Kit palette: core warm white, saturated salmon-rose (dark on the floor, J8), dark bottle green, complement emerald.
-- SALMON is the lit flesh of every hero (hydra, coral, the copy, whips); EMERALD frills, gills, tips and shell plates
-- (Neon); LEAF the pale-green petals (Niagara only, never a hero); MOSS floor marks (dark, never a bright disc).
local WHITE = Color3.fromRGB(255, 238, 230) -- kit core: warm white (cores and tips only)
local ROSE = Color3.fromRGB(118, 36, 56) -- deep healing rose (module tints only; rework r1: the kit's saturated role is now dark moss 26,78,54, so the Director ring/mark reads dark) -- kit saturated: deep healing rose (r02: 196,72,86 read as a bright red floor sheet)
local BOTTLE = Color3.fromRGB(16, 66, 44) -- kit dark: bottle green (alpha-blended haze, floor tint, under-shells)
local EMERALD = Color3.fromRGB(38, 196, 112) -- kit complement: adaptive emerald
local SALMON = Color3.fromRGB(240, 128, 112) -- lit salmon flesh (hero bodies)
local DEEP_SALMON = Color3.fromRGB(206, 88, 84) -- shaded salmon (neck undersides, coral trunk)
local LEAF = Color3.fromRGB(170, 230, 170) -- petals (Niagara tint only)
local MOSS = Color3.fromRGB(20, 70, 44) -- floor marks and fronts (palette dark family)
local PINK = Color3.fromRGB(255, 150, 170) -- the healing cloud's lit pink
-- Pool energy meshes always render Neon (VfxMeshPool), which brightens a colour: flesh meshes take deeper inputs.
local MESH_SALMON = Color3.fromRGB(214, 92, 98) -- reads as lit salmon-pink flesh in Neon (w03: 200,82,70 read orange-red)
local MESH_DEEP = Color3.fromRGB(140, 46, 48) -- jaw, belly (shaded flesh in Neon)
local EYE = Color3.fromRGB(14, 26, 20) -- hydra and copy eyes, mouth slits (near-black bottle)
-- Template role names the keep parts read: FLAME = own()'s default colour (the kit's saturated role), TINT the default
-- flipbook tint.
local FLAME = ROSE
local TINT = { emissive = ROSE, core = WHITE, dark = BOTTLE }
local TINT_SALMON = { emissive = SALMON, core = WHITE, dark = BOTTLE }
local TINT_EMERALD = { emissive = EMERALD, core = WHITE, dark = BOTTLE }
local TINT_HEAL = { emissive = PINK, core = WHITE, dark = BOTTLE }
local TINT_PETAL = { emissive = LEAF, core = WHITE, dark = BOTTLE }
local TINT_FLOOR = { emissive = MOSS, core = Color3.fromRGB(70, 120, 90), dark = BOTTLE }
local SPECIES_EFFECTS = { "CoralPop", "PetalFall", "HealBloom", "BladeSpray", "StrikeBurst", "ShellFlake" } -- S46 take t01
-- own()'s default part colour is FLAME (the kit's saturated role), set above.
-- ── Cast performance: the AtlasPetRig axolotl (recipe form "newt (axolotl)") ────────────────────────────────────
-- Same axes as the template: -Z forward, +X right; positive pitch raises the front of a group (a leg swings forward),
-- positive yaw turns it left, positive roll lifts its right side. motion.root re-poses the whole body about rootPivot.
-- Channel map (batch rule): performances are keyed by anatomical channel; a rebuilt rig only edits this table.
-- emitterL/emitterR are the gills (aliases gillL/gillR).
local CHANNEL = table.freeze({
	spine = "Body", head = "Head", jaw = "FaceJaw", tail = "Tail",
	foreL = "ForeL", foreR = "ForeR", hindL = "HindL", hindR = "HindR",
	emitter = "Emitter", emitterL = "EmitterL", emitterR = "EmitterR", gillL = "EmitterL", gillR = "EmitterR",
})
S46.CHANNEL = CHANNEL
-- The limbs the Growth counter draws larger (Regrowth), by channel.
local GROWTH_CHANNELS = { "foreL", "foreR", "hindL", "hindR", "tail", "gillL", "gillR", "emitter" }
local GROWTH_STEP = 0.07 -- per Growth: 1 + 0.07 x Growth (max 6 -> 1.42)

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
local Soft = optional(controllers, "AbilitySoftVolume") -- shared soft-hero helper (retrofit F1/F2): the F cloud runs on it
local Rig = optional(controllers, "AbilityRigDouble") -- legacy-29: the F shed skin is a copy of the live companion
local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local Vfx = SharedFolder:FindFirstChild("Vfx")
local MeshKit = optional(Vfx, "MeshKit") -- legacy-29: anchors of the coral BranchTree
local Species = nil -- the species bakes (S46MendgillNiagara), registered as AbilityLibrary.Mendgill
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("S46MendgillNiagara")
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
S46.Stats = { poseMicros = 0, poseFrames = 0, poseMaxMicros = 0 }
local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end
local started = false
-- ── Audio envelope hooks (no sounds yet; S46/deliver/audio-cues.md lists the cues) ──────────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function S46.SetAudioHook(fn)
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

-- A species bake from the species library (S46MendgillNiagara). No shared stand-in: a layer without its sheet is left out.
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
		beamHolder.Name = "S46BeamAnchors"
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
	fxFolder = Workspace:FindFirstChild("S46Fx")
	if not fxFolder then
		fxFolder = Instance.new("Folder")
		fxFolder.Name = "S46Fx"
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
	p:SetAttribute("S46Shape", shape)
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
	local list = ownFree[p:GetAttribute("S46Shape") or "Block"]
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
	-- S46 Studio (lead note 18:50, L14 fix): test against the live warning floor when it is higher than the cast's own
	if liveWarningFloor and liveWarningFloor > floorY then
		floorY = liveWarningFloor
	end
	if bottomOf(part) >= floorY + LAW11_LOW then
		return 1
	end
	local cf, sz = part.CFrame, part.Size * 0.5
	local f = law11Factor(part.Position, floorY)
	if f >= 1 then
		-- S46 Studio (lead note 18:50, L14 fix): the long-axis ends too (a tilted spike reaches a warning with its tip)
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

-- ── Cast performance: the AtlasPetRig junglefowl ─────────────────────────────────────────────────
-- PetController poses the anchored BlockArt with BulkMoveTo at RenderPriority.Character + 1. This step runs after it
-- (Character + 2) and adds the species performance on top: every articulation group turns about its own pivot, children
-- follow, and a root motion can lift or rear the whole body. Model axes: -Z forward, +X right. Positive pitch raises the
-- front of a group (a leg swings forward); positive yaw turns it left; positive roll lifts a right wing's tip (negative
-- lifts the left's). motion.hidden = true hides the body for that frame (burned to ash, inside the Q firebird).
-- Channel map (batch rule): performances are keyed by anatomical channel; a rebuilt rig only edits this table.
-- (CHANNEL and S46.CHANNEL are in the head part.)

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

-- Gills flared: both gill fans roll outward and lift (the axolotl's display), the head tips up a little. w = 0..1.
local function gillFlare(motion, amount, w)
	pose(motion, "gillR", rot(-10, 0, -amount), w)
	pose(motion, "gillL", rot(-10, 0, amount), w)
	pose(motion, "head", rot(8, 0, 0), w)
end

-- Splay: the four short legs plant wide (roll outward), the belly drops `dy` studs (an axolotl braces low, not a crouch).
local function splay(motion, w, dy)
	pose(motion, "foreR", rot(10, 0, -28), w)
	pose(motion, "foreL", rot(10, 0, 28), w)
	pose(motion, "hindR", rot(-8, 0, -24), w)
	pose(motion, "hindL", rot(-8, 0, 24), w)
	lift(motion, -(dy or 0.35), w)
end

-- A side-to-side body wave (the swimming S-curve): spine, head and tail counter-yaw, `deg` at phase `ph` (radians).
local function bodyWave(motion, deg, ph, w)
	local s = math.sin(ph)
	pose(motion, "spine", rot(0, deg * s * 0.4, 0), w)
	pose(motion, "head", rot(0, -deg * s * 0.6, 0), w)
	pose(motion, "tail", rot(0, -deg * math.sin(ph - 1.2), 0), w)
end

-- Legs reach: the forelegs reach forward (pitch) and splay outward (roll), the hind legs brace. w = 0..1 (Bench pose).
local function spread(motion, reach, splayDeg, w)
	pose(motion, "foreR", rot(reach, 0, -splayDeg * 0.5), w)
	pose(motion, "foreL", rot(reach, 0, splayDeg * 0.5), w)
	pose(motion, "hindR", rot(-reach * 0.5, 0, -splayDeg * 0.3), w)
	pose(motion, "hindL", rot(-reach * 0.5, 0, splayDeg * 0.3), w)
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
-- Regrowth (abilityKit.hook.regrow from the server op): heal, radius, growth (the Growth counter at acceptance) and the
-- bodies the acceptance heal reached (healed.avatar, healed.pets[id]). Read once at acceptance.
local function regrowOf(st)
	local hook = st.kit and st.kit.hook
	local r = type(hook) == "table" and hook.regrow or nil
	if type(r) ~= "table" then
		return nil
	end
	return r
end

local function growthOf(st)
	local r = st.regrow
	local g = r and tonumber(r.growth) or 0
	return math.clamp(g, 0, 6)
end

-- Limb growth: the pet's limb pieces drawn larger about their own centres (client-side only). The original sizes are
-- kept per part; restoreGrowth puts them back (End of every S46 cast; a removed model takes its parts with it).
local grownSize = setmetatable({}, { __mode = "k" }) -- part -> original Size
local function scaleChannel(model, channel, k)
	local rig = model and rigOf(model)
	local g = rig and rig.byName[CHANNEL[channel] or ""]
	if not g then
		return
	end
	for _, piece in g.pieces do
		local base = grownSize[piece]
		if not base then
			base = piece.Size
			grownSize[piece] = base
		end
		local target = base * k
		if (piece.Size - target).Magnitude > 1e-3 then
			piece.Size = target
		end
	end
end

local function restoreGrowth(model)
	for part, size in grownSize do
		if part.Parent and (not model or part:IsDescendantOf(model)) then
			part.Size = size
		end
		grownSize[part] = nil
	end
end

-- Registers the limb growth for this cast: every frame the limbs are drawn at 1 + GROWTH_STEP x Growth (the tail can be
-- overridden through st.tailScale while it regrows), restored when the cast ends (st.extra entries are destroyed at End).
local function applyGrowth(st)
	if st.kind ~= "pet" then
		return
	end
	st.extra = st.extra or {}
	table.insert(st.extra, {
		Destroy = function()
			local model = st.model
			-- another live S46 cast on the same body keeps drawing it; it re-applies next frame
			restoreGrowth(model)
		end,
	})
	st.growK = 1 + GROWTH_STEP * growthOf(st)
end

local function stepGrowth(st)
	if st.kind ~= "pet" or not st.growK then
		return
	end
	local model = st.model or companionModel(st.userId)
	st.model = model
	if not model then
		return
	end
	for _, channel in GROWTH_CHANNELS do
		local k = st.growK
		if channel == "tail" and st.tailScale then
			k = st.tailScale
		end
		scaleChannel(model, channel, k)
	end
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

-- A standing crescent (CrescentThick): the whip's arc and the flying blade. Layers back to front: a bottle-green haze
-- (Glass, alpha blended), an emerald Neon edge, the salmon Neon body and a warm-white core sliver. Native mesh axes (as the
-- template's floor crescent): X across the arc, Y thin, Z the bulge.
local CRESCENT = Vector3.new(1, 0.06, 0.45)
local WHIP = Color3.fromRGB(232, 112, 102) -- the whip body (Neon salmon, a step deeper so it reads pink, not pale)

local function newCrescent(st, opts)
	opts = opts or {}
	local reduced = st.quality == "Reduced"
	local c = {}
	if not reduced and opts.haze ~= false then
		c.haze = mesh(st, "CrescentThick", { material = Enum.Material.Glass, color = BOTTLE, outline = false, transparency = 0.45, size = CRESCENT, cframe = PARK })
	end
	c.edge = mesh(st, "CrescentThick", { material = NEON, color = opts.edge or EMERALD, outline = false, size = CRESCENT, cframe = PARK })
	c.body = mesh(st, "CrescentThick", { material = NEON, color = opts.body or WHIP, outline = false, size = CRESCENT, cframe = PARK })
	if opts.core ~= false then
		c.core = mesh(st, "CrescentThick", { material = NEON, color = WHITE, outline = false, size = CRESCENT, cframe = PARK })
	end
	return c
end

local function parkCrescent(c)
	for _, key in { "haze", "edge", "body", "core" } do
		local h = c and c[key]
		if h then
			h:SetTransparency(1)
			h:PivotTo(PARK)
		end
	end
end

-- Places a crescent at `pos`, `span` studs across, its thin axis toward `face` (unit), rolled `roll` degrees about the face.
-- alpha 0..1; edgeAlpha lets the emerald edge outlive the body.
local function setCrescent(c, pos, face, roll, span, alpha, edgeAlpha)
	if not c then
		return
	end
	if (alpha <= 0.003 and (edgeAlpha or 0) <= 0.003) or span < 0.1 then
		parkCrescent(c)
		return
	end
	local across = face:Cross(UP)
	if across.Magnitude < 1e-3 then
		across = Vector3.xAxis
	end
	across = across.Unit
	local cf = CFrame.fromMatrix(pos, across, face) * CFrame.Angles(0, rad(roll), 0)
	local size = CRESCENT * span
	local function place(h, k, back, transparency, thick)
		if h then
			h:SetSize(Vector3.new(size.X * k, math.max(0.2, size.Y * thick), size.Z * k))
			h:PivotTo(cf * CFrame.new(0, -back, 0))
			h:SetTransparency(transparency)
		end
	end
	local ea = edgeAlpha or alpha
	place(c.haze, 1.22, 0.4, 1 - 0.55 * math.max(alpha, ea), 1)
	place(c.edge, 1.08, 0.14, 1 - ea, 1)
	place(c.body, 1.0, 0, 1 - alpha, 1)
	place(c.core, 0.8, -0.12, 1 - alpha, 0.6)
end

local function haze(st, pos, size, life)
	return sburst(st, "HealBloom", { at = cameraFacing(pos), size = size, lifetime = life or 1.4, passes = { "dark" }, color = TINT })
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

-- A flat bottle-green ring on the floor (RingTorus, alpha blended): no bright floor disc.
local function floorRing(st, center, r0, r1, t0, t1, material)
	local h = mesh(st, "RingTorus", { material = material or Enum.Material.SmoothPlastic, color = MOSS, outline = false, transparency = 0.35,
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

-- The rig group's posed pivot (this frame's pose), or nil.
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

-- A gill (side +1 right, -1 left) on the atlas axolotl; on the avatar, the hand.
local function gillPoint(st, side)
	local cf = groupFrame(st, if side > 0 then "gillR" else "gillL")
	if cf then
		return (cf * CFrame.new(side * 0.5, 0.4, 0)).Position
	end
	local root = casterRoot(st)
	if st.kind == "pet" and root then
		return (root * CFrame.new(side * 1.2, 1.9, -2.2)).Position
	end
	return sourcePoint(st)
end

-- Heal motes: emerald-white sparks rise from every body the acceptance heal reached (hook.regrow.healed), the caster
-- included, at release. The avatar from its root; a pet from its PetFrame attribute (or its companion model).
local function healMotes(st)
	local r = st.regrow
	local healed = r and r.healed
	if type(healed) ~= "table" then
		return
	end
	local owner = Players:GetPlayerByUserId(st.userId or 0)
	local points = {}
	if healed.avatar and healed.avatar > 0 then
		local _, _, root = avatarParts(st.userId)
		if root then
			table.insert(points, root.Position)
		end
	end
	for id, amount in healed.pets or {} do
		local frame = owner and owner:GetAttribute("PetFrame" .. tostring(id))
		if typeof(frame) == "CFrame" and amount and amount > 0 then
			table.insert(points, frame.Position)
		elseif id == KIT_ID then
			local root = casterRoot(st)
			if root then
				table.insert(points, root.Position)
			end
		end
	end
	if #points == 0 then
		return
	end
	local fired = false
	addLayer(st, function(t)
		if not fired and t >= st.releaseAt then
			fired = true
			for _, p in points do
				sburst(st, "HealBloom", { at = cameraFacing(p + UP * 3.5), size = 4, lifetime = 0.9, color = TINT_EMERALD, velocity = UP * 3 }) -- full3: 7 read as a white blob over the avatar
			end
			stamp(st, "healMotes", #points)
		end
		return not fired
	end)
end

-- The hand bud (avatar casts): a small salmon bud with emerald fronds on the hand for the wind-up, the avatar-side source.
local function handBud(st, untilAt)
	if st.kind == "pet" then
		return
	end
	local bud = own(st, "Ball", SALMON, Enum.Material.SmoothPlastic, Vector3.one)
	local tips = {}
	for i = 1, 3 do -- legacy-29: emerald fronds are Neon BeamCylinder lines (base pivot), not Neon cylinders
		tips[i] = mesh(st, "BeamCylinder", { material = NEON, color = EMERALD, outline = false, size = Vector3.one, cframe = PARK })
	end
	addLayer(st, function(t)
		local p = sourcePoint(st)
		local on = smooth(window(t, st.windupAt, st.windupAt + 0.15)) * (1 - window(t, untilAt, untilAt + 0.2))
		local s = (0.7 + 0.5 * smooth(window(t, st.windupAt, st.releaseAt))) * (1 + GROWTH_STEP * growthOf(st))
		if bud then
			bud.Size = Vector3.one * s
			bud.CFrame = CFrame.new(p or Vector3.zero)
			bud.Transparency = if p then 1 - on else 1
		end
		for i, tip in tips do
			if tip then
				local a = (i - 1) / 3 * 2 * math.pi + (t - st.windupAt) * 3
				local d = (Vector3.new(math.cos(a), 1.4, math.sin(a))).Unit
				local len = 1.4 * s
				tip:SetSize(Vector3.new(0.3 * s, len, 0.3 * s))
				tip:PivotTo(CFrame.lookAlong((p or Vector3.zero) + d * (s * 0.4), d) * CFrame.Angles(-math.pi / 2, 0, 0))
				tip:SetTransparency(if p then 1 - on else 1)
			end
		end
		stamp(st, "handBud", s * on)
		return t < untilAt + 0.2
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

-- A low floor front across a fan (thin moss segments drawn inside the fan: 0.92 x r, 0.9 x the half angle): it covers the
-- fan at the first damaging frame (law 10) and reads as the tail's scrape, never as a bright disc.
local function fanFront(st, origin, dir, radius, half, from, to)
	local n = if st.quality == "Reduced" then 5 else 9
	local segs = {}
	for i = 1, n do
		segs[i] = own(st, "Block", MOSS, Enum.Material.SmoothPlastic, Vector3.one)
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

-- A dark moss strip on the floor from `a` growing along `dir` to the sweep front (law 10 on lanes: it covers the lane
-- behind the moving head at lane width x 0.9). set(len, alpha).
local function laneStrip(st, a, dir, width)
	local p = own(st, "Block", MOSS, Enum.Material.SmoothPlastic, Vector3.one)
	return function(len, alpha)
		if not p then
			return
		end
		if alpha <= 0.003 or len < 0.2 then
			p.Transparency = 1
			return
		end
		p.Size = Vector3.new(width, 0.06, len)
		p.CFrame = CFrame.lookAlong(a + dir * (len * 0.5) + UP * 0.12, dir)
		p.Transparency = 1 - 0.7 * alpha
	end
end

-- The tail's tip (pet: the posed Tail group, 2 studs behind its pivot), or the avatar's hand.
local function tailPoint(st)
	local cf = groupFrame(st, "tail")
	if cf then
		return (cf * CFrame.new(0, 0.2, 2.2)).Position
	end
	return sourcePoint(st)
end

-- M1 · Tail lash, beats 1 and 2. The tail whips across the fan; its arc stands as a salmon crescent (emerald edge, white
-- core, bottle-green haze) that slides along its own diagonal as it is drawn. Beat 1 right-high to left-low; beat 2 back,
-- lower and wider.
local function whipBeat(st, side, span, roll)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local radius = fp.radius or 24
	local half = rad((fp.angle or 120) / 2)
	local r0 = st.releaseAt
	local s0 = r0 - 0.07 -- the arc starts before release so the front covers the fan at release (law 10)
	local cres = newCrescent(st)
	local front = fanFront(st, origin, dir, radius, half, s0, r0 + 0.02)
	local height = span * 0.75
	local centre = origin + dir * (radius * 0.42) + UP * (height * 0.5 + 0.6)
	local fired = false
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, r0, 0.1, 0.2)
		-- the tail starts it: cocked to one side over the load, whipped across through release; the body follows in an S
		pose(motion, "tail", rot(10, side * 55, 0), load)
		pose(motion, "tail", rot(-5, -side * 70, 0), strike)
		pose(motion, "spine", rot(0, -side * 10, 0), load)
		pose(motion, "spine", rot(0, side * 16, side * 6), strike)
		pose(motion, "head", rot(4, side * 10, 0), load)
		pose(motion, "head", rot(-4, -side * 14, 0), strike)
		pose(motion, "hindL", rot(-12, 0, 10), strike)
		pose(motion, "hindR", rot(-12, 0, -10), strike)
		gillFlare(motion, 25, strike)
	end
	addLayer(st, function(t)
		front(t)
		if t < s0 then
			stamp(st, "tailLoad", window(t, st.windupAt, s0))
			return true
		end
		local k = easeOut(window(t, s0, r0 + 0.03), 2)
		local fade = window(t, r0 + 0.1, st.tailUntil)
		local slide = right * side * (3 - 6 * k) + UP * (1.2 - 2.4 * k) * 0.5
		local pos = centre + slide
		local face = (toCamera(pos, -dir) * 0.85 - right * side * 0.15).Unit
		setCrescent(cres, pos, face, roll, span * (0.5 + 0.5 * k), 1 - fade ^ 1.3, 1 - fade)
		stamp(st, "whipArc", height * k * (1 - fade))
		if not fired and t >= r0 then
			fired = true
			cue("TailWhip", st, pos)
			sburst(st, "BladeSpray", { at = cameraFacing(pos), size = span * 1.4, lifetime = 0.45, color = TINT_SALMON })
			burst(st, "Impact", "ImpactFlash", { at = cameraFacing(pos), size = 6, lifetime = 0.2, color = TINT })
		end
		return t < st.tailUntil
	end)
end

-- M1 finisher: the tail detaches, flies down the short lane as a spinning salmon blade 12 across (two crescents back to
-- back, emerald edges, white cores, tilted toward the camera) on the server sweep front, and a new tail grows in on the
-- pet before the blade lands.
local BLADE = 12

local function tailBlade(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local length = fp.length or 45
	local width = fp.width or 14
	local p1 = st.parts[1]
	local at = (type(p1) == "table" and p1.at) or st.contactAt
	local dur = math.max(0.1, sweepOf(st))
	local r0 = st.releaseAt
	local halves = { newCrescent(st), newCrescent(st, { haze = false }) }
	local strip = laneStrip(st, origin, dir, width * 0.9)
	local light = castLight(st, SALMON, 18)
	local spin = 0
	local lastT = st.windupAt
	local start = nil
	local landed = false
	st.perform = function(t, motion)
		local load, strike, recover = swingWeights(t, st.windupAt, r0, 0.12, 0.3)
		-- rear the front, cock the tail high, snap it over and forward; the tail itself flies off at release
		turnBody(motion, 16, 0, load + strike * 0.6)
		lift(motion, 0.5, load + strike * 0.5)
		pose(motion, "tail", rot(55, 0, 0), load)
		pose(motion, "tail", rot(-35, 0, 0), strike)
		pose(motion, "foreR", rot(30, 0, -10), load)
		pose(motion, "foreL", rot(30, 0, 10), load)
		pose(motion, "head", rot(-12, 0, 0), strike)
		pose(motion, "jaw", rot(-15, 0, 0), strike)
		gillFlare(motion, 40, load + strike)
		pose(motion, "spine", rot(-4, 0, 0), recover)
	end
	addLayer(st, function(t)
		local dt = math.max(0, t - lastT)
		lastT = t
		-- the tail detaches at release and regrows (larger with Growth) before the blade lands
		if st.kind == "pet" and st.growK then
			if t >= r0 then
				st.tailScale = 0.12 + (st.growK * 1.05 - 0.12) * smooth(window(t, r0 + 0.05, at + dur - 0.04))
			end
		end
		stepGrowth(st)
		if t < r0 then
			stamp(st, "tailCock", window(t, st.windupAt, r0))
			start = tailPoint(st)
			return true
		end
		start = start or tailPoint(st) or origin + UP * 2
		spin += rad(1100) * dt
		local k = window(t, at, at + dur)
		local launch = smooth(window(t, r0, at))
		local fade = window(t, at + dur, at + dur + 0.2)
		local lanePos = origin + dir * (4 + (length * 0.85 - 4) * easeOut(k, 1.6)) + UP * (BLADE * 0.5)
		local pos = start:Lerp(lanePos, launch) - UP * (2.5 * fade)
		local face = (toCamera(pos, -dir) * 0.6 + UP * 0.25 - dir * 0.15).Unit
		for i, h in halves do
			setCrescent(h, pos, face, math.deg(spin) + (i - 1) * 180, BLADE * (0.55 + 0.45 * launch) * (1 - 0.4 * fade), 1 - fade, 1 - fade)
		end
		stamp(st, "tailBlade", (BLADE * 0.5 + pos.Y - (st.floorY or 0)) * (1 - fade))
		strip(math.max(0.5, length * 0.9 * k), 1 - window(t, at + dur + 0.1, st.tailUntil))
		moveLight(light, pos, 1.4 * launch * (1 - fade))
		if not st.thrown and t >= r0 then
			st.thrown = true
			cue("TailShed", st, start)
			sburst(st, "BladeSpray", { at = cameraFacing(start), size = 10, lifetime = 0.4, color = TINT_EMERALD })
			burst(st, "Impact", "SpeedCone", { at = CFrame.lookAlong(origin + UP * 5, dir), size = 16, lifetime = 0.35, direction = dir })
		end
		if not st.sprayAt or t - st.sprayAt > (if st.quality == "Reduced" then 0.12 else 0.06) then
			if t < at + dur then
				st.sprayAt = t
				sburst(st, "BladeSpray", { at = cameraFacing(pos), size = BLADE * 1.3, lifetime = 0.4, color = TINT_SALMON, velocity = -dir * 6 })
			end
		end
		if k >= 1 and not landed then
			landed = true
			cue("BladeLand", st, pos)
			burst(st, "Impact", "ImpactFlash", { at = cameraFacing(pos), size = 9, lifetime = 0.22, color = TINT })
			sburst(st, "CoralPop", { at = cameraFacing(pos), size = 16, lifetime = 0.6, color = TINT_SALMON })
		end
		return t < st.tailUntil
	end)
end

function Moves.M1(st)
	if st.finisher or st.beat == 3 then
		tailBlade(st)
	elseif st.beat == 2 then
		whipBeat(st, -1, 16, 30)
	else
		whipBeat(st, 1, 14, -50)
	end
end

-- E · Overgrowth (ERUPT, three D-M discs at forward 14, centre outward). The gills branch through the wind-up; at release
-- a salmon coral tree 28 tall spears up through the disc (forward 18, a little left of the caster line) and keeps
-- branching to emerald tips; twelve coral spears pop in three rings at the part times; it crumbles to petals.
local E_TRUNK, E_L1, E_L2, E_L3 = 9, 11, 9, 7 -- Studio r03: a short trunk and a wide crown spread at 12-25 up, inside the frame

local function buildTree(seed, lean)
	-- branches: { parent, level, dir, len, radius }; directions spread sideways and back, never toward the camera side
	local branches = { { parent = 0, level = 0, dir = (UP + lean * 0.12).Unit, len = E_TRUNK, radius = 2.8 } }
	local function add(parentIdx, level, count, len, radius, cone)
		local p = branches[parentIdx]
		for i = 1, count do
			local az = (i - 1) / count * 2 * math.pi + hash(seed + parentIdx * 3.1 + i) * 1.2 + level * 0.7
			local out = Vector3.new(math.cos(az), 0, math.sin(az))
			local d = (p.dir * math.cos(rad(cone)) + out * math.sin(rad(cone))).Unit
			if d.Y < 0.35 then
				d = (d + UP * 0.5).Unit
			end
			table.insert(branches, { parent = parentIdx, level = level, dir = d, len = len * (0.85 + 0.3 * hash(seed + i * 7.7 + parentIdx)), radius = radius })
		end
	end
	add(1, 1, 4, E_L1, 1.85, 55)
	local l1 = #branches
	for i = 2, l1 do
		add(i, 2, 2, E_L2, 1.25, 30)
	end
	local l2 = #branches
	for i = l1 + 1, l2 do
		add(i, 3, 2, E_L3, 0.85, 26)
	end
	return branches
end

function Moves.E(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local parts = fp.parts or {}
	local p3 = parts[3] or parts[1] or fp
	local center = typeof(p3.origin) == "Vector3" and p3.origin or origin + dir * 14
	local radius = p3.radius or 22
	local reduced = st.quality == "Reduced"
	local r0 = st.releaseAt
	local at1, at2, at3 = partAt(st, 1), partAt(st, 2), partAt(st, 3)
	local toCam = towardCamera(center)
	local rootPos = center + dir * 10 - right * 3 -- Studio r02: further ahead so more of the crown is in frame
	local branches = buildTree(17, -toCam)
	-- level windows: trunk spears up through the disc at release, each level branches on from its parent's tip
	-- Studio r04: the whole tree is up by release + 0.1 (stage law: the release peaks within 0.1 s)
	local winFrom = { [0] = r0 - 0.08, r0 - 0.03, r0 + 0.01, r0 + 0.04 }
	local winTo = { [0] = r0 + 0.02, r0 + 0.05, r0 + 0.08, r0 + 0.1 }
	-- legacy-29 (11 Dec): the coral tree is one kit BranchTree (salmon, bottle outline) spearing up through the disc and
	-- spreading its crown over the same window the cylinder levels used; emerald SphereShell orbs and white-hot cores sit
	-- on its six tip anchors. The branch table still sizes and times it. Fallback: the cylinder levels.
	-- r1: at 30 x 28 x 27, salmon with a bottle outline, it read as a pale bare tree; coral is chunky, deeper and unlined
	local CORAL = Color3.fromRGB(224, 104, 92)
	local tree = mesh(st, "BranchTree", { material = Enum.Material.SmoothPlastic, color = CORAL, outline = false, size = Vector3.one, cframe = PARK })
	local TIP_ANCHORS = { "tip00", "tip01", "tip10", "tip11", "tip20", "tip21" }
	local treeTips, cores = {}, {}
	if tree and MeshKit then
		for i, name in TIP_ANCHORS do
			table.insert(treeTips, { anchor = name, h = mesh(st, "SphereShell", { material = NEON, color = EMERALD, outline = false, size = Vector3.one, cframe = PARK }) })
			-- white-hot cores at both qualities (a SphereShell costs no plain part; Reduced lost its only bright value)
			table.insert(cores, { anchor = name, h = mesh(st, "SphereShell", { material = NEON, color = WHITE, outline = false, size = Vector3.one, cframe = PARK }) })
		end
	else
		for bi, b in branches do
			b.part = own(st, "Cylinder", if b.level == 0 then DEEP_SALMON else SALMON, Enum.Material.SmoothPlastic, Vector3.one)
			if b.level == 3 and (not reduced or bi % 2 == 0) then
				b.tip = own(st, "Ball", EMERALD, NEON, Vector3.one)
			end
		end
	end
	-- spears: three rings at the three part times, the camera's arc skipped
	local spears = {}
	local rings = { { r = 0.25, n = 3, at = at1 }, { r = 0.52, n = 4, at = at2 }, { r = 0.82, n = 5, at = at3 } }
	for ri, ring in rings do
		for i = 1, ring.n do
			local az = (i - 0.5) / ring.n * 2 * math.pi + ri * 0.6
			local radial = Vector3.new(math.cos(az), 0, math.sin(az))
			local pos = center + radial * radius * ring.r
			if radial:Dot(toCam) < math.cos(rad(75)) and not nearCamera(pos, 14) and not (reduced and i % 2 == 0) then
				table.insert(spears, {
					pos = pos, at = ring.at, radial = radial, len = 10 + 7 * hash(ri * 3.3 + i),
					body = mesh(st, "SpikeSingle", { material = Enum.Material.SmoothPlastic, color = DEEP_SALMON, outline = false, size = Vector3.one, cframe = PARK }),
					tip = mesh(st, "SpikeSingle", { material = NEON, color = EMERALD, outline = false, size = Vector3.one, cframe = PARK }),
				})
			end
		end
	end
	-- gill twigs: three emerald twigs fork from each gill through the wind-up
	local twigs = {}
	if st.kind == "pet" then
		for s = -1, 1, 2 do
			for j = 1, 3 do
				table.insert(twigs, { side = s, j = j, h = mesh(st, "BeamCylinder", { material = NEON, color = EMERALD, outline = false, size = Vector3.one, cframe = PARK }) })
			end
		end
	else
		handBud(st, r0)
	end
	local light = castLight(st, SALMON, 34)
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, r0 - 0.05))
		local thrust = smooth(window(t, r0 - 0.06, r0 + 0.08)) * (1 - smooth(window(t, r0 + 0.5, st.tailUntil - 0.3)))
		gillFlare(motion, 55, load + thrust * 0.5)
		splay(motion, load * (1 - thrust), 0.4)
		pose(motion, "head", rot(10, 0, 0), load)
		pose(motion, "tail", rot(20, 0, 0), load)
		-- release: the whole body thrusts up, head thrown back, tail curled high
		lift(motion, 0.9, thrust)
		turnBody(motion, 14, 0, thrust)
		pose(motion, "head", rot(22, 0, 0), thrust)
		pose(motion, "jaw", rot(-20, 0, 0), thrust)
		pose(motion, "tail", rot(35, 0, 0), thrust)
		pose(motion, "foreR", rot(25, 0, -15), thrust)
		pose(motion, "foreL", rot(25, 0, 15), thrust)
	end
	-- Wind-up: the gill twigs branch.
	addLayer(st, function(t)
		local grow = smooth(window(t, st.windupAt + 0.05, r0 - 0.05))
		local gone = window(t, r0 + 0.1, r0 + 0.35)
		for _, tw in twigs do
			local base = gillPoint(st, tw.side)
			if tw.h and base then
				local fork = if tw.j == 1 then 0 else (if tw.j == 2 then 1 else -1)
				local d = (UP * 1.2 + right * tw.side * 0.8 + dir * (-0.4 + 0.5 * fork)).Unit
				local len = (1.4 + 0.9 * (tw.j - 1)) * grow * (1 + GROWTH_STEP * growthOf(st))
				local from = base + (if tw.j == 1 then Vector3.zero else UP * 0.8 * grow)
				tw.h:SetSize(Vector3.new(0.37, math.max(0.05, len), 0.37)) -- a third wider than the 0.28 cylinder (round shading)
				tw.h:PivotTo(CFrame.lookAlong(from, d) * CFrame.Angles(-math.pi / 2, 0, 0)) -- base pivot, Y along d
				tw.h:SetTransparency(if len > 0.1 then gone else 1)
			elseif tw.h then
				tw.h:SetTransparency(1)
			end
		end
		stamp(st, "gillTwigs", grow * (1 - gone))
		return t < r0 + 0.4
	end)
	-- The tree.
	addLayer(st, function(t)
		local crumble = window(t, st.tailUntil - 0.95, st.tailUntil - 0.15)
		local top = 0
		local ends = {}
		for i, b in branches do
			local base = if b.parent == 0 then rootPos else ends[b.parent]
			local k = easeOut(window(t, winFrom[b.level], winTo[b.level]), 2)
			-- crumble from the tips inward: level 3 first
			local c = clamp01((crumble - (3 - b.level) * 0.18) / 0.46)
			local len = b.len * k * (1 - c)
			local tipPos = base + b.dir * len
			ends[i] = tipPos
			if b.part then
				if len < 0.05 or t < winFrom[b.level] then
					b.part.Transparency = 1
				else
					local r = b.radius * (0.6 + 0.4 * k) * (1 - 0.5 * c)
					b.part.Size = Vector3.new(len + r * 0.6, 2 * r, 2 * r)
					b.part.CFrame = CFrame.lookAlong(base + b.dir * (len * 0.5), b.dir) * CFrame.Angles(0, math.pi / 2, 0)
					b.part.Color = (if b.level == 0 then DEEP_SALMON else SALMON):Lerp(BOTTLE, 0.7 * c)
					b.part.Transparency = 0
				end
			end
			if b.tip then
				local on = smooth(window(t, winTo[3] - 0.05, winTo[3] + 0.05)) * (1 - c)
				b.tip.Size = Vector3.one * (2.2 * on + 0.05)
				b.tip.CFrame = CFrame.new(tipPos)
				b.tip.Transparency = if on > 0.02 then 0 else 1
			end
			top = math.max(top, tipPos.Y - rootPos.Y)
		end
		if tree then
			-- the BranchTree: height from the trunk window, crown spread from the branch windows, crumbling from the top
			-- (shorter, bottle green, thinning) over the tail; 28 tall x 30 across x 27 deep at full growth
			local kh = easeOut(window(t, winFrom[0], winTo[2]), 2)
			local kx = easeOut(window(t, winFrom[1], winTo[3]), 2)
			local h = 28 * kh * (1 - 0.55 * crumble)
			if h < 0.3 then
				hide(tree)
			else
				local size = Vector3.new(40 * (0.3 + 0.7 * kx), h, 36 * (0.3 + 0.7 * kx)) * (1 - 0.25 * crumble)
				local face = unitFlat(-toCam, dir)
				local tcf = CFrame.lookAlong(rootPos - UP * 0.4, face) * CFrame.Angles(rad(-6), 0, 0) -- the crown leans off the camera
				tree:SetSize(size)
				tree:PivotTo(tcf)
				tree:SetColor(CORAL:Lerp(BOTTLE, 0.7 * crumble))
				tree:SetTransparency(crumble ^ 2)
				top = math.max(top, h)
				local pivotL = MeshKit and MeshKit.PivotLocal("BranchTree", size)
				local on = smooth(window(t, winTo[3] - 0.05, winTo[3] + 0.05)) * (1 - crumble)
				for _, tp in treeTips do
					local a = MeshKit.Anchor("BranchTree", tp.anchor, size)
					if tp.h and a then
						if on > 0.02 then
							tp.h:SetSize(Vector3.one * (3.0 * on + 0.05))
							tp.h:PivotTo(CFrame.new(tcf * (a - pivotL)))
							tp.h:SetTransparency(0)
						else
							tp.h:SetTransparency(1)
						end
					end
				end
				local con = smooth(window(t, winTo[3] - 0.02, winTo[3] + 0.08)) * (1 - window(t, winTo[3] + 1.0, winTo[3] + 1.5))
				for _, cdat in cores do
					local a = MeshKit.Anchor("BranchTree", cdat.anchor, size)
					if cdat.h and a then
						if con > 0.05 then
							cdat.h:SetSize(Vector3.one * 2.2)
							cdat.h:PivotTo(CFrame.new(tcf * (a - pivotL) + toCam * 2.4 - UP * 0.6)) -- in front of the emerald orb
							cdat.h:SetTransparency(1 - con)
						else
							cdat.h:SetTransparency(1)
						end
					end
				end
			end
		end
		stamp(st, "coralTree", top)
		moveLight(light, rootPos + UP * 12, 2.2 * smooth(window(t, r0, r0 + 0.3)) * (1 - crumble))
		if t >= r0 and not st.speared then
			st.speared = true
			cue("CoralSpear", st, rootPos)
			sburst(st, "CoralPop", { at = cameraFacing(rootPos + UP * 2), size = 22, lifetime = 0.6, color = TINT_SALMON })
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(center + UP * 0.3), size = 18, lifetime = 0.6, color = TINT_FLOOR })
			haze(st, rootPos + UP * 8, 30, 1.6)
		end
		if t >= winTo[3] and not st.bloomed then
			st.bloomed = true
			sburst(st, "CoralPop", { at = cameraFacing(rootPos + UP * 22), size = 30, lifetime = 0.6, color = TINT_EMERALD })
		end
		if crumble > 0 and not st.crumbled then
			st.crumbled = true
			cue("Crumble", st, rootPos)
			for j = 1, (if reduced then 1 else 3) do
				sburst(st, "PetalFall", { at = cameraFacing(rootPos + UP * (8 + 6 * j) + right * (j - 2) * 5), size = 26, lifetime = 1.4, color = TINT_PETAL })
			end
		end
		return t < st.tailUntil
	end)
	-- The spears and the rings.
	addLayer(st, function(t)
		local best = 0
		local crumble = window(t, st.tailUntil - 0.8, st.tailUntil - 0.1)
		for i, sp in spears do
			local k = easeOut(window(t, sp.at - 0.05, sp.at + 0.05), 2.5)
			local over = 1 + 0.12 * math.sin(math.pi * window(t, sp.at, sp.at + 0.2))
			local len = sp.len * k * over * (1 - crumble)
			if len < 0.1 then
				hide(sp.body)
				hide(sp.tip)
			else
				local d = (UP + sp.radial * 0.22).Unit
				local x = d:Cross(sp.radial)
				x = if x.Magnitude > 1e-3 then x.Unit else Vector3.xAxis
				local z = x:Cross(d)
				local cf = CFrame.fromMatrix(sp.pos - UP * 0.4, x, d, z)
				if sp.body then
					sp.body:SetSize(Vector3.new(3.4, len, 3.4))
					sp.body:PivotTo(cf)
					sp.body:SetColor(DEEP_SALMON:Lerp(BOTTLE, 0.6 * crumble))
					sp.body:SetTransparency(0)
				end
				if sp.tip then
					sp.tip:SetSize(Vector3.new(1.4, len * 0.35, 1.4))
					sp.tip:PivotTo(cf * CFrame.new(0, len * 0.66, 0))
					sp.tip:SetTransparency(0)
				end
				best = math.max(best, len)
			end
			if t >= sp.at and not sp.fired then
				sp.fired = true
				if not reduced or i % 2 == 1 then
					sburst(st, "CoralPop", { at = cameraFacing(sp.pos + UP * 3), size = 14, lifetime = 0.55, color = TINT_SALMON })
				end
			end
		end
		stamp(st, "coralSpears", best)
		if t >= at3 and not st.ringed then
			st.ringed = true
			cue("Overgrowth", st, center)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(center + UP * 0.3), size = radius * 2, lifetime = 0.7, color = TINT_FLOOR })
		end
		return t < st.tailUntil
	end)
	addLayer(st, floorRing(st, center, 4, radius * 0.95, at1, at3 + 0.7))
	healMotes(st)
end

-- F · Shed skin (CLONES: the L-M sweep, then a D-S burst at the lane's end). It shudders and sheds a full salmon copy of
-- itself that runs the lane on the server sweep front, then bursts into a soft healing pink cloud 14 tall with petals.
-- Rework r1 (lead 3 Dec): the copy is a sculpted axolotl (rounded body and broad flat head from domes, dark eyes, mouth
-- line, three emerald gill stalks a side, a tail fin, four stepping legs), not the blocky atlas clone; the cloud is a
-- soft hero (Niagara HealBloom billows of varied size and PetalFall petals over scalloped deep-rose core tiers), not a
-- cluster of balls.
local F_COPY = 1.4 -- the copy's scale (w01: 1.0 read 7 tall and hid behind the avatar; now ~20 long, ~10 tall with its gills)
local F_CLOUD = 14
local F_CLOUD_H = 16.5 -- the volume's height (lobe-centre top + half a lobe ~ 14-17)
local CLOUD_DEEP = Color3.fromRGB(110, 36, 62) -- the cloud's deep rose (lower lobes)
local CLOUD_LIT = Color3.fromRGB(214, 104, 128) -- the cloud's lit pink (upper lobes)
local CLOUD_CORE = Color3.fromRGB(58, 16, 34) -- the dark rose core mesh inside the volume

-- Soft cloud (r3, owner rule "hard and soft heroes" 3 Dec; from L04's soft-ash block): the cloud's lobes are emission
-- points. Wherever the choreography places a lobe, a HealBloom smoke sprite (dark pass tinted rose, lit pink higher up)
-- is born there every ~0.3 s; "hot" lobes near the top emit PetalFall's pale-green petals (the lit layer). One dark rose
-- DomeScallop core sits inside, about half the volume. Reduced: one smoke volume per size class, one tone, half births.
local SOFT_LIFE = 1.15
local SOFT_GAP = 0.22
local SOFT_FILL = 14 -- cell width per lobe radius (a sprite is a churning cluster about half its cell wide)
local SOFT_TINT = 1.55 -- the baked smoke is mid grey: lift the lobe colour to land on it on screen

-- Retrofit (8 Dec, G01): the r3 inline volume block is now a thin wrapper over the shared helper (AbilitySoftVolume),
-- with the same numbers as one style: HealBloom on the species bake, cells 28/48/84 (48 at Reduced), 14 x the lobe
-- radius, life 1.15, a birth every 0.22 s, spin 25, rise 0.07 cells/s. Hot (petal) lobes stay silent as in r4: the
-- burst's PetalFall one-shots carry the petals.
local function softField(st)
	if st.soft == nil and not st.softClosed then
		st.soft = false
		if Soft and Soft.Ready and Soft.Ready() and Species and Species.HealBloom then
			local reduced = st.quality == "Reduced"
			st.soft = Soft.New({
				castId = st.castId, quality = st.quality, speciesId = KIT_ID, floorY = st.floorY, library = LIB,
				smoke = "HealBloom",
				warning = function(pos)
					return warningOpacity(pos)
				end,
				onError = noteError,
			})
			st.softStyle = { name = "cloud", sheet = "HealBloom", library = LIB, pass = "dark",
				cells = if reduced then { 48 } else { 28, 48, 84 }, fill = SOFT_FILL, life = SOFT_LIFE, gap = SOFT_GAP,
				tint = SOFT_TINT, spin = 25, rise = 0.07, reserve = if reduced then 30 else 40 }
		end
	end
	return st.soft or nil
end

-- At set-up: claim the volume for this tone and size before the path's spray bursts use up the cast budget.
local function softSmoke(st, colour, r)
	local field = softField(st)
	if field then
		Soft.Reserve(field, colour, r, st.softStyle)
	end
end

local function softHot(_st, _r)
	return nil
end

local function softLobe(st, colour, hot)
	local field = softField(st)
	if not field or hot then
		return nil
	end
	return Soft.Lobe(field, colour, false, nil, st.softStyle)
end

local function softPlace(tok, pos, r, alpha)
	if tok then
		Soft.Place(tok, pos, r, alpha)
	end
end

local function softFlush(st)
	if st.soft then
		Soft.Flush(st.soft, st.t or 0)
	end
end

local function softEnd(st)
	if st.soft and Soft then
		pcall(Soft.End, st.soft)
	end
	st.soft = nil
	st.softClosed = true -- r4: no volume is taken after the cast's cleanup
end

-- The cloud's lobes in units of its height (side, up, along, radius; hot = petal emitter): a cauliflower with a wide
-- base, a rounded mid and a domed top, varied lobe sizes so the edge billows.
local CLOUD_LOBES = {
	{ 0, 0.17, 0, 0.26 }, { -0.42, 0.15, 0.06, 0.21 }, { 0.43, 0.16, -0.06, 0.22 }, { -0.2, 0.13, -0.3, 0.19 },
	{ 0.24, 0.13, 0.3, 0.19 }, { 0, 0.48, 0.02, 0.25 }, { -0.33, 0.45, 0.05, 0.2 }, { 0.32, 0.5, -0.04, 0.2 },
	{ -0.11, 0.76, 0.03, 0.2 }, { 0.18, 0.73, -0.03, 0.17 }, { 0.02, 1.0, 0, 0.16 },
	{ -0.15, 0.9, -0.1, 0.12, true }, { 0.2, 0.84, 0.1, 0.12, true }, { 0, 0.62, -0.25, 0.12, true },
}

-- The copy's pieces in its own frame (floor at y = 0, snout toward -Z): { key, mesh, colour, material, size, cframe }.
local COPY_PIECES = {
	{ "back", "DomeSmooth", "SALMON", false, Vector3.new(4.6, 2.4, 10), CFrame.new(0, 2.3, 0.6) },
	{ "belly", "DomeSmooth", "DEEP_SALMON", false, Vector3.new(4.3, 1.3, 9.6), CFrame.new(0, 2.3, 0.6) * CFrame.Angles(math.pi, 0, 0) },
	{ "skull", "DomeSmooth", "SALMON", false, Vector3.new(6.0, 2.1, 4.6), CFrame.new(0, 2.7, -6.2) },
	{ "jaw", "DomeSmooth", "DEEP_SALMON", false, Vector3.new(5.4, 1.0, 4.2), CFrame.new(0, 2.6, -6.2) * CFrame.Angles(math.pi, 0, 0) },
	{ "eyeL", "DomeSmooth", "EYE", false, Vector3.new(0.9, 0.6, 0.9), CFrame.new(-1.8, 3.95, -7.0) },
	{ "eyeR", "DomeSmooth", "EYE", false, Vector3.new(0.9, 0.6, 0.9), CFrame.new(1.8, 3.95, -7.0) },
	{ "tail", "FeatherBlade", "SALMON", false, Vector3.new(2.2, 5.8, 0.4), CFrame.new(0, 2.5, 4.6) }, -- w03: 7.6 hid the copy from behind
}
local GILL_FAN = { -32, 0, 32 } -- three stalks a side, fanned up-and-back

-- legacy-29 (11 Dec): a frozen copy of the caster's own S46 companion (AbilityRigDouble), shed in the pose it holds at
-- the shed, scaled to the sculpted copy's ~20-stud length, its own texture tinted pale salmon (a shed skin), run on the
-- same frame with a body wiggle. nil when no companion with a body is in the workspace: the sculpted copy stands in.
local SHED_TINT = Color3.fromRGB(255, 196, 190)
local function shedDouble(st)
	if not Rig then
		return nil
	end
	local model = st.model
	if not model or not model.Parent then
		model = companionModel(st.userId)
	end
	if not model then
		return nil
	end
	local ok, d = pcall(Rig.FromCompanion, model, { name = "MendgillShed", parent = getFolder() })
	if not ok or not d then
		return nil
	end
	for _, e in d.parts do
		local sa = e.part:FindFirstChildWhichIsA("SurfaceAppearance")
		if sa then
			pcall(function()
				(sa :: any).Color = SHED_TINT
			end)
		end
		if d.kind == "block" then
			e.part.Color = e.part.Color:Lerp(SALMON, 0.5)
		end
	end
	-- facing: the companion's nose in its root frame (a rig not built facing -Z turns the copy sideways, G07 S41)
	local fix = CFrame.identity
	local root = model.PrimaryPart
	local head, tail
	for _, b in model:GetDescendants() do
		if b:IsA("Bone") or b:IsA("Attachment") then
			local n = string.lower(b.Name)
			if not head and n == "head" then
				head = b
			elseif not tail and string.find(n, "tail") then
				tail = b
			end
		end
	end
	if root and head and tail then
		local v = root.CFrame.Rotation:VectorToObjectSpace(head.WorldPosition - tail.WorldPosition)
		v = Vector3.new(v.X, 0, v.Z)
		if v.Magnitude > 0.05 then
			fix = CFrame.lookAlong(Vector3.zero, v.Unit):Inverse()
		end
	end
	st.extra = st.extra or {}
	table.insert(st.extra, d.model)
	return { d = d, fix = fix, k = 20 / math.max(0.5, d.across) }
end

local function sculptCopy(st)
	local double = shedDouble(st)
	if double then
		return { double = double, pieces = {}, gills = {}, legs = {} }
	end
	local reduced = st.quality == "Reduced"
	local colours = { SALMON = MESH_SALMON, DEEP_SALMON = MESH_DEEP, EYE = EYE } -- pool meshes render Neon
	local copy = { pieces = {}, gills = {}, legs = {} }
	for _, d in COPY_PIECES do
		local h = mesh(st, d[2], { material = NEON, color = colours[d[3]], outline = false, size = Vector3.one, cframe = PARK })
		table.insert(copy.pieces, { key = d[1], h = h, size = d[5], cf = d[6] })
	end
	for s = -1, 1, 2 do
		for j, a in GILL_FAN do
			if not reduced or j ~= 2 then
				table.insert(copy.gills, { side = s, a = a, h = mesh(st, "FeatherBlade", { material = NEON, color = EMERALD, outline = false, size = Vector3.one, cframe = PARK }) })
			end
		end
	end
	for i, off in { Vector3.new(-2.3, 0, -3.2), Vector3.new(2.3, 0, -3.2), Vector3.new(-2.3, 0, 3.4), Vector3.new(2.3, 0, 3.4) } do
		copy.legs[i] = { off = off, phase = if i == 1 or i == 4 then 0 else math.pi, part = own(st, "Cylinder", DEEP_SALMON, Enum.Material.SmoothPlastic, Vector3.one) }
	end
	copy.mouth = own(st, "Block", EYE, Enum.Material.SmoothPlastic, Vector3.one)
	return copy
end

-- Poses the sculpted copy at `cf` (its floor frame) with alpha `a`; `run` is the gait phase, `w` the gait weight.
local function placeCopy(copy, cf, a, run, w)
	local hidden = a <= 0.02
	local sway = math.sin(run) * w
	local db = copy.double
	if db then
		if hidden then
			db.d.model:PivotTo(PARK)
			return
		end
		Rig.Place(db.d, cf * CFrame.Angles(0, rad(9) * sway, 0) * db.fix, db.k)
		local floorY = cf.Position.Y
		for _, e in db.d.parts do
			local base = 1 - (1 - e.alpha) * a
			local f = if base < 1 then partFactor(e.part, floorY) else 1 -- law 11 on the drawn mesh
			if f < 1 then
				stats.law11Faded += 1
			end
			e.part.Transparency = 1 - (1 - base) * f
		end
		return
	end
	for _, p in copy.pieces do
		local h = p.h
		if h then
			if hidden then
				hide(h)
			else
				local pcf = p.cf
				if p.key == "tail" then
					-- the tail fin: a vertical vane trailing back (+Z), swaying with the gait
					pcf = CFrame.new(p.cf.Position) * CFrame.Angles(0, rad(22) * sway, 0) * CFrame.fromMatrix(Vector3.zero, Vector3.yAxis, Vector3.zAxis, Vector3.xAxis)
				end
				h:SetSize(p.size * F_COPY)
				h:PivotTo(cf * CFrame.new(pcf.Position * F_COPY) * pcf.Rotation)
				h:SetTransparency(1 - a)
			end
		end
	end
	for _, g in copy.gills do
		if g.h then
			if hidden then
				hide(g.h)
			else
				local base = cf * (Vector3.new(g.side * 2.6, 3.4, -5.0) * F_COPY)
				local d = (cf.RightVector * g.side * 0.55 + cf.UpVector * 0.75 + cf.LookVector * -0.45).Unit
				local tilt = CFrame.fromAxisAngle(cf.LookVector, rad(g.a) * g.side)
				d = tilt:VectorToWorldSpace(d)
				local x = d:Cross(cf.LookVector)
				x = if x.Magnitude > 1e-3 then x.Unit else cf.RightVector
				g.h:SetSize(Vector3.new(1.3, 3.6 + 0.3 * math.sin(run * 1.3 + g.a), 0.35) * F_COPY)
				g.h:PivotTo(CFrame.fromMatrix(base, x, d, x:Cross(d)))
				g.h:SetTransparency(1 - a)
			end
		end
	end
	for _, l in copy.legs do
		local p = l.part
		if p then
			if hidden then
				p.Transparency = 1
			else
				local swing = math.sin(run + l.phase) * 0.9 * w
				local hip = cf * ((l.off + Vector3.new(0, 1.9, 0)) * F_COPY)
				local foot = cf * ((l.off + Vector3.new(math.sign(l.off.X) * 0.6, 0.15, -swing * 1.4)) * F_COPY)
				local d = foot - hip
				p.Size = Vector3.new(d.Magnitude, 0.95, 0.95) * Vector3.new(1, F_COPY, F_COPY)
				p.CFrame = CFrame.lookAlong((hip + foot) * 0.5, d.Unit) * CFrame.Angles(0, math.pi / 2, 0)
				p.Transparency = 1 - a
			end
		end
	end
	if copy.mouth then
		copy.mouth.Size = Vector3.new(3.9, 0.22, 0.3) * F_COPY
		copy.mouth.CFrame = cf * CFrame.new(Vector3.new(0, 2.65, -8.35) * F_COPY)
		copy.mouth.Transparency = if hidden then 1 else 1 - a
	end
end

function Moves.F(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local parts = fp.parts or {}
	local lane = parts[1] or fp
	local burstFp = parts[2] or {}
	local length = lane.length or 70
	local width = lane.width or 20
	local cloudAt = typeof(burstFp.origin) == "Vector3" and burstFp.origin or origin + dir * 60
	local reduced = st.quality == "Reduced"
	local r0 = st.releaseAt
	local at = partAt(st, 1)
	local burstT = partAt(st, 2)
	local dur = math.max(0.1, sweepOf(st))
	local copy = sculptCopy(st)
	local strip = laneStrip(st, origin, dir, width * 0.9)
	-- the cloud (r3): a soft volume (lobes = emission points, deep rose low to lit pink high, petal lobes near the top)
	-- over one dark rose scalloped core mesh about half its size
	local lobes = {}
	for i, l in CLOUD_LOBES do
		-- three tones (deep rose low, mid, lit pink high): one volume per tone and size class keeps the emitter count low
		local c = CLOUD_DEEP:Lerp(CLOUD_LIT, if l[2] < 0.3 then 0 elseif l[2] < 0.6 then 0.5 else 1)
		lobes[i] = { l = l, tok = softLobe(st, c, l[5]), colour = c }
	end
	-- take the volumes' emitters now, before the path's spray bursts use up the cast budget (r3a: Reduced drew no smoke)
	for _, lb in lobes do
		local r = lb.l[4] * F_CLOUD_H
		if lb.l[5] then
			softHot(st, r)
		else
			softSmoke(st, lb.colour, r)
		end
	end
	local core = mesh(st, "DomeScallop", { material = NEON, color = CLOUD_CORE, outline = false, size = Vector3.one, cframe = PARK })
	st.extra = st.extra or {}
	table.insert(st.extra, { Destroy = function()
		softEnd(st)
	end })
	local light = castLight(st, PINK, 30)
	if st.kind ~= "pet" then
		handBud(st, r0)
	end
	st.perform = function(t, motion)
		local shudder = smooth(window(t, st.windupAt, r0 - 0.05)) * (1 - smooth(window(t, r0, r0 + 0.1)))
		local shake = smooth(window(t, r0 - 0.02, r0 + 0.05)) * (1 - smooth(window(t, r0 + 0.35, r0 + 0.6)))
		-- the skin lifts: a trembling arch (spine starts it), gills pinned back, then a wet-dog shake as the copy runs off
		pose(motion, "spine", rot(-8, 0, 7 * math.sin((t - st.windupAt) * 55)), shudder)
		pose(motion, "head", rot(14, 0, 0), shudder)
		gillFlare(motion, -20, shudder)
		lift(motion, 0.3, shudder)
		bodyWave(motion, 26, (t - r0) * 38, shake)
		splay(motion, shake, 0.2)
	end
	addLayer(st, function(t)
		if t < r0 - 0.15 then
			stamp(st, "shedLoad", window(t, st.windupAt, r0))
			return true
		end
		-- where the copy is: peeling off the caster, then on the sweep front, then gone into the cloud
		local root = casterRoot(st)
		local startPos = (root and root.Position) or origin
		local peel = smooth(window(t, r0 - 0.15, at))
		local k = window(t, at, at + dur)
		local along = 2 + (length * 0.86 - 2) * k
		local runPos = origin + dir * along
		local pos = startPos:Lerp(runPos + right * 4.5, peel) + dir * (3 * peel) -- off the camera-caster line (w01)
		local run = (t - r0) * 22
		local bob = math.abs(math.sin(run)) * 0.45 * peel
		local gone = window(t, burstT - 0.04, burstT + 0.1)
		local floorY = st.floorY or origin.Y
		-- w03: seen from behind it was all tail; it runs turned 32 deg so its flank, head, gills and legs read
		local yaw = math.atan2(-dir.X, -dir.Z) + rad(-32 + 10 * math.sin(run)) * peel
		local cf = CFrame.new(pos.X, floorY + bob, pos.Z) * CFrame.Angles(0, yaw, 0)
		local a = smooth(window(t, r0 - 0.15, r0 + 0.05)) * (1 - gone)
		placeCopy(copy, cf, a, run, peel)
		stamp(st, "shedCopy", 7.2 * F_COPY * a)
		-- path: the slough streak and the floor strip behind the copy
		strip(math.max(0.5, along * peel), 1 - window(t, burstT + 0.2, st.tailUntil))
		if t >= at and t < burstT and (not st.flakeAt or t - st.flakeAt > (if reduced then 0.12 else 0.06)) then
			st.flakeAt = t
			sburst(st, "BladeSpray", { at = cameraFacing(pos + UP * 2.5), size = 9, lifetime = 0.45, color = TINT_HEAL, velocity = -dir * 4 })
		end
		if t >= r0 and not st.shed then
			st.shed = true
			cue("ShedSkin", st, startPos)
			sburst(st, "BladeSpray", { at = cameraFacing(startPos + UP * 2.5), size = 10, lifetime = 0.45, color = TINT_HEAL })
		end
		-- the cloud: lobes swell out of the burst (wide base first, then the rising crown) and slowly settle; the soft
		-- volume is born at them; the core shows 0.12 s after the smoke
		local grow = easeOut(window(t, burstT - 0.02, burstT + 0.2), 2.2)
		local over = 1 + 0.06 * math.sin(math.pi * window(t, burstT + 0.1, burstT + 0.5))
		local sink = window(t, st.tailUntil - 0.6, st.tailUntil)
		local H = F_CLOUD_H * over
		local floorPos = Vector3.new(cloudAt.X, floorY, cloudAt.Z)
		local top = 0
		for i, lb in lobes do
			local l = lb.l
			local rise = math.clamp(grow * 1.25 - l[2] * 0.25, 0, 1)
			local drift = 0.04 * math.sin((t - burstT) * 1.7 + i * 1.3)
			local pos = floorPos + right * ((l[1] + drift) * H * (0.6 + 0.4 * rise)) + dir * (l[3] * H) + UP * (l[2] * H * rise - 1.5 * sink)
			local r = l[4] * H * (0.4 + 0.6 * rise)
			softPlace(lb.tok, pos, r, if rise > 0.02 then 1 - sink else 0)
			if rise > 0.02 and not l[5] then
				top = math.max(top, pos.Y - floorY + r * 0.5)
			end
		end
		softFlush(st)
		if core then
			-- opaque only (r3b: a half-transparent dark core over the lime floor read as a green dome)
			local on = window(t, burstT + 0.16, burstT + 0.32) * (1 - window(t, st.tailUntil - 0.5, st.tailUntil - 0.2))
			if on <= 0.01 then
				hide(core)
			else
				core:SetSize(Vector3.new(0.44 * H, 0.38 * H, 0.42 * H) * (0.6 + 0.4 * on))
				core:PivotTo(CFrame.new(floorPos + UP * (0.05 * H)) * CFrame.Angles(0, 0.4 + 0.15 * math.sin((t - burstT) * 1.2), 0))
				core:SetTransparency(0)
			end
		end
		stamp(st, "healCloud", top)
		moveLight(light, cloudAt + UP * 7, 2.0 * grow * (1 - sink))
		if t >= burstT and not st.burst then
			st.burst = true
			cue("HealCloud", st, cloudAt)
			-- billows of varied size, a little staggered and spread, over the core tiers
			local billows = {
				{ 0, 0, 7, 30 }, { -6, 1, 4, 18 }, { 6, -1, 5, 20 }, { -2, 0, 11, 16 }, { 3, 1, 13, 12 },
			}
			for j, b in billows do
				if not reduced or j % 2 == 1 then
					sburst(st, "HealBloom", { at = cameraFacing(cloudAt + right * b[1] + dir * b[2] + UP * b[3]), size = b[4], lifetime = 1.1 + 0.1 * j, color = TINT_HEAL })
				end
			end
			for j = 1, (if reduced then 1 else 2) do
				sburst(st, "PetalFall", { at = cameraFacing(cloudAt + UP * (10 + 2 * j) + right * (j - 1.5) * 6), size = 22, lifetime = 1.4, color = TINT_PETAL })
			end
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(cloudAt + UP * 0.3), size = 20, lifetime = 0.6, color = TINT_FLOOR })
		end
		return t < st.tailUntil
	end)
	addLayer(st, floorRing(st, cloudAt, 3, 9.5, burstT, burstT + 0.7))
	healMotes(st)
end

-- R · Adapt (NOVA, D-S; Push + Guard 3 s). Rework r1 (lead ruling 3 Dec, option a). Wind-up: a band of colour runs over
-- its skin nose to tail (the pet's own parts recoloured client-side, restored at End). Release: the ripple runs out along
-- the floor as a low dark bottle-green band with a thin emerald crest (no fill) to the disc edge, and one arched ridge of
-- overlapping glossy emerald plates (salmon rims, bottle-green backing) erupts from the caster's back, standing side-on
-- in a vertical plane across the view just behind the caster (apex ~18, the caster visible beneath), then rolls down and
-- locks over the body as the hard green shell (pet: plates over its back and head; avatar: a plated gauntlet on the hand)
-- through the tail, and flakes off.
local R_APEX = 18
local R_SPAN = 8.5 -- half-width of the arch at the floor
local R_SHELL = Color3.fromRGB(10, 96, 54) -- emerald plate (pool meshes render Neon: full5 22,132,76 read mint)
local R_RIM = Color3.fromRGB(200, 82, 70) -- thin salmon rim

local function skinRipple(st)
	if st.kind ~= "pet" then
		return nil
	end
	local model = st.model or companionModel(st.userId)
	st.model = model
	local rig = model and rigOf(model)
	if not rig or not model.PrimaryPart then
		return nil
	end
	local items = {}
	local zMin, zMax = math.huge, -math.huge
	local inv = model.PrimaryPart.CFrame:Inverse()
	for _, g in rig.groups do
		for _, piece in g.pieces do
			if piece.Transparency < 0.99 then
				local z = (inv * piece.Position).Z
				zMin, zMax = math.min(zMin, z), math.max(zMax, z)
				table.insert(items, { part = piece, color = piece.Color, z = z })
			end
		end
	end
	st.extra = st.extra or {}
	table.insert(st.extra, {
		Destroy = function()
			for _, it in items do
				if it.part.Parent then
					it.part.Color = it.color
				end
			end
		end,
	})
	return { items = items, zMin = zMin, zMax = zMax }
end

function Moves.R(st)
	local origin, dir = frameOf(st)
	local fp = st.footprint or {}
	local radius = fp.radius or 16
	local center = typeof(fp.origin) == "Vector3" and fp.origin or origin
	local reduced = st.quality == "Reduced"
	local r0 = st.releaseAt
	local ripple = skinRipple(st)
	-- the floor ripple: a low dark band with a thin emerald crest on its outer edge
	local band = {}
	local nBand = if reduced then 14 else 26
	for i = 1, nBand do
		band[i] = {
			az = (i - 0.5) / nBand * 2 * math.pi,
			dark = own(st, "Block", BOTTLE, Enum.Material.SmoothPlastic, Vector3.one),
			crest = own(st, "Block", EMERALD, NEON, Vector3.one),
		}
	end
	-- the ridge: overlapping plates, each a shallow curved cap (emerald body, thin salmon rim, bottle-green backing)
	local nPlates = if reduced then 10 else 15
	local plates = {}
	for i = 1, nPlates do
		plates[i] = {
			i = i,
			body = mesh(st, "DomeSmooth", { material = NEON, color = R_SHELL, outline = false, size = Vector3.one, cframe = PARK }),
			rim = mesh(st, "DomeSmooth", { material = NEON, color = R_RIM, outline = false, size = Vector3.one, cframe = PARK }),
			back = if reduced then nil else mesh(st, "DomeSmooth", { material = NEON, color = BOTTLE, outline = false, size = Vector3.one, cframe = PARK }),
		}
	end
	-- the shell anchors on the body (pet: Body/Head group frames); each plate's Y is its outward normal
	local anchors = {
		{ "spine", CFrame.new(0, 1.1, -1.0) * CFrame.Angles(rad(-12), 0, 0) }, { "spine", CFrame.new(0, 1.25, 0.3) },
		{ "spine", CFrame.new(0, 1.0, 1.5) * CFrame.Angles(rad(14), 0, 0) }, { "spine", CFrame.new(1.2, 0.6, -0.3) * CFrame.Angles(0, 0, rad(-55)) },
		{ "spine", CFrame.new(-1.2, 0.6, -0.3) * CFrame.Angles(0, 0, rad(55)) }, { "spine", CFrame.new(1.1, 0.6, 1.1) * CFrame.Angles(0, 0, rad(-55)) },
		{ "spine", CFrame.new(-1.1, 0.6, 1.1) * CFrame.Angles(0, 0, rad(55)) }, { "head", CFrame.new(0, 0.85, 0) * CFrame.Angles(rad(-10), 0, 0) },
		{ "tail", CFrame.new(0, 0.5, 0.8) * CFrame.Angles(rad(10), 0, 0) }, { "spine", CFrame.new(0, 0.95, 2.4) * CFrame.Angles(rad(24), 0, 0) },
	}
	local light = castLight(st, EMERALD, 26)
	if st.kind ~= "pet" then
		handBud(st, r0)
	end
	st.perform = function(t, motion)
		local wave = smooth(window(t, st.windupAt, r0 - 0.1)) * (1 - smooth(window(t, r0 - 0.1, r0 + 0.05)))
		local tuck = smooth(window(t, r0 - 0.08, r0 + 0.12)) * (1 - smooth(window(t, st.tailUntil - 0.5, st.tailUntil)))
		-- the ripple rides a slow body wave nose to tail (head starts it), gills flare with the colour
		bodyWave(motion, 14, (t - st.windupAt) * 9, wave)
		gillFlare(motion, 45, wave)
		-- release: it hunkers under the shell, head down, tail wrapped round its flank
		splay(motion, tuck, 0.55)
		pose(motion, "head", rot(-14, 0, 0), tuck)
		pose(motion, "tail", rot(0, 60, 0), tuck)
		pose(motion, "spine", rot(6, 0, 0), tuck)
		gillFlare(motion, -25, tuck)
	end
	addLayer(st, function(t)
		-- the colour band nose (-Z) to tail (+Z) over the wind-up, then the whole skin flushes emerald and returns
		if ripple then
			local k = window(t, st.windupAt, r0 - 0.05)
			local bandZ = ripple.zMin + (ripple.zMax - ripple.zMin + 2) * k - 1
			local flush = smooth(window(t, r0 - 0.08, r0)) * (1 - smooth(window(t, r0 + 0.2, r0 + 0.8)))
			for _, it in ripple.items do
				local d = it.z - bandZ
				local bnd = math.max(0, 1 - math.abs(d) / 1.1)
				local passed = if d < 0 and k > 0 then 0.35 else 0
				local w = math.max(bnd * 0.9, passed, flush * 0.8)
				local target = if bnd > 0.5 then PINK:Lerp(EMERALD, (d + 1.1) / 2.2) else EMERALD
				it.part.Color = it.color:Lerp(target, clamp01(w))
			end
			stamp(st, "skinRipple", math.max(k * (1 - flush), flush))
		end
		if t < r0 - 0.05 then
			return true
		end
		local root = casterRoot(st)
		local base = (root and root.Position) or center
		local floorY = st.floorY or center.Y
		local alive = 1 - window(t, st.tailUntil - 0.35, st.tailUntil)
		-- the floor ripple out to the disc edge: low, dark, a thin lit crest; never a filled disc
		local rk = easeOut(window(t, r0 - 0.03, r0 + 0.35), 2)
		local rFade = window(t, r0 + 0.45, r0 + 0.9)
		local rr = math.max(1.5, radius * 0.97 * rk)
		local chord = 2 * rr * math.sin(math.pi / nBand) * 1.06
		for _, b in band do
			local radial = Vector3.new(math.cos(b.az), 0, math.sin(b.az))
			local ground = Vector3.new(center.X, floorY, center.Z)
			local swell = 0.5 + 0.35 * math.sin(b.az * 3 + (t - r0) * 14)
			if rFade >= 1 then
				if b.dark then
					b.dark.Transparency = 1
				end
				if b.crest then
					b.crest.Transparency = 1
				end
			else
				if b.dark then
					b.dark.Size = Vector3.new(chord, 0.3 + 0.2 * swell, 1.9)
					b.dark.CFrame = CFrame.lookAlong(ground + radial * (rr - 1.0) + UP * 0.15, radial)
					b.dark.Transparency = 0.15 + 0.85 * rFade
				end
				if b.crest then
					b.crest.Size = Vector3.new(chord, 0.22, 0.25)
					b.crest.CFrame = CFrame.lookAlong(ground + radial * (rr - 0.1) + UP * (0.3 + 0.35 * swell), radial)
					b.crest.Transparency = rFade
				end
			end
		end
		stamp(st, "rippleBand", rr * (1 - rFade))
		-- the ridge: erupts from the caster's back up into an arch across the view (behind the caster), holds, then
		-- rolls down and locks over the body
		local toCam = towardCamera(base)
		local across = toCam:Cross(UP)
		across = if across.Magnitude > 1e-3 then across.Unit else Vector3.xAxis
		local archC = Vector3.new(base.X, floorY, base.Z) - toCam * 2.6
		local clamp = smooth(window(t, r0 + 0.75, r0 + 1.1)) -- the full ridge holds ~0.5 s
		local best = 0
		for _, pl in plates do
			local f = (pl.i - 0.5) / nPlates
			-- out from the back in order (the near-side root first), so the curl reads as one ridge growing
			local shown = smooth(window(t, r0 - 0.04 + f * 0.16, r0 + 0.06 + f * 0.16))
			local th = math.pi * (0.06 + 0.88 * f)
			local outward = (-across * math.cos(th) + UP * math.sin(th) * (R_APEX / R_SPAN)).Unit
			local apos = archC - across * (R_SPAN * math.cos(th)) + UP * (R_APEX * 0.94 * math.sin(th))
			local from = base + UP * 2 - toCam * 1.0
			local pos = from:Lerp(apos, shown)
			-- w01: plates edge-on to the camera read as stripes; turn their faces part-way toward it like scales seen from the side
			outward = (outward * 0.62 + toCam * 0.78).Unit
			local tangent = outward:Cross(toCam)
			tangent = if tangent.Magnitude > 1e-3 then tangent.Unit else UP
			-- each plate tipped 14 deg along the ridge so the plates overlap like scales
			local acf = CFrame.fromMatrix(pos, tangent, outward, tangent:Cross(outward)) * CFrame.Angles(0, 0, rad(14))
			local size = Vector3.new(4.2, 1.3, 4.4)
			local cf = acf
			if clamp > 0 then
				local anchor = anchors[(pl.i - 1) % #anchors + 1]
				local gcf = groupFrame(st, anchor[1])
				local scf = nil
				if gcf then
					scf = gcf * anchor[2]
				elseif st.kind ~= "pet" then
					-- the avatar: a plated gauntlet round the hand
					local hp = sourcePoint(st) or base
					local a2 = (pl.i - 1) / nPlates * 2 * math.pi
					local radial = Vector3.new(math.cos(a2), 0.35 * math.sin(a2 * 2), math.sin(a2)).Unit
					scf = CFrame.fromMatrix(hp + radial * 0.55, radial:Cross(UP).Magnitude > 1e-3 and radial:Cross(UP).Unit or Vector3.xAxis, radial)
				end
				if scf then
					cf = acf:Lerp(scf, clamp)
					size = size:Lerp(if st.kind == "pet" then Vector3.new(2.5, 0.8, 2.3) else Vector3.new(0.9, 0.35, 0.9), clamp)
				end
			end
			local a = shown * alive
			if a <= 0.02 then
				hide(pl.body)
				hide(pl.rim)
				hide(pl.back)
			else
				if pl.body then
					pl.body:SetSize(size)
					pl.body:PivotTo(cf)
					pl.body:SetTransparency(1 - a)
				end
				if pl.rim then
					pl.rim:SetSize(size * Vector3.new(1.07, 0.9, 1.07))
					pl.rim:PivotTo(cf * CFrame.new(0, -0.1, 0))
					pl.rim:SetTransparency(1 - a)
				end
				if pl.back then
					pl.back:SetSize(size * Vector3.new(1.16, 0.8, 1.16))
					pl.back:PivotTo(cf * CFrame.new(0, -0.28, 0))
					pl.back:SetTransparency(1 - a)
				end
				if clamp < 0.5 then
					best = math.max(best, (pos.Y - floorY + 1.3) * shown)
				end
			end
		end
		stamp(st, "shellRidge", best)
		stamp(st, "greenShell", clamp * alive)
		moveLight(light, base + UP * 10, 1.2 * smooth(window(t, r0, r0 + 0.2)) * (1 - clamp * 0.6) * alive)
		if t >= r0 and not st.rippled then
			st.rippled = true
			cue("Adapt", st, base)
			sburst(st, "ShellFlake", { at = cameraFacing(base + UP * 3), size = 9, lifetime = 0.7, color = TINT_EMERALD })
			haze(st, archC + UP * 9, 26, 1.2)
		end
		if t >= st.tailUntil - 0.35 and not st.flaked then
			st.flaked = true
			cue("ShellFlake", st, base)
			sburst(st, "ShellFlake", { at = cameraFacing(base + UP * 2), size = 12, lifetime = 0.9, color = TINT_EMERALD })
		end
		return t < st.tailUntil
	end)
	healMotes(st) -- w01: no floorRing here (a torus at r16 read as a filled disc); the ripple band is the floor art
end

-- ── Q set piece: a bottle-green grade, one per client ───────────────────────────────────────────────────────
-- Through the shared SkySetPiece arbiter: it captures the base once for every overlapping sky cast and restores it when
-- the last one ends. The salmon and emerald live in the hydra; the sky only dims and leans green.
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
	local piece = SkySetPiece and SkySetPiece.Push("S46") or nil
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
	-- Hydra grade: a step darker, a little desaturated, leaning bottle green; the green atmosphere closes in lightly
	-- (thick Atmosphere hides far lines past ~25 studs, brief). Deepest when the sixteen heads strike together.
	local a = sk.atmo
	sk.piece:Set({
		ColorCorrection = { Saturation = -0.2 * amount, Brightness = (if sk.reduced then -0.06 else -0.12) * amount,
			Contrast = 0.12 * amount, TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(226, 242, 230), amount) },
		Atmosphere = a and {
			Color = a.Color:Lerp(Color3.fromRGB(44, 82, 62), amount),
			Decay = a.Decay:Lerp(Color3.fromRGB(16, 50, 34), amount),
			Haze = a.Haze + (1.0 - a.Haze) * amount,
			Glare = a.Glare + (0 - a.Glare) * amount,
			Density = a.Density + (math.max(a.Density, 0.28) - a.Density) * amount,
		} or nil,
	})
end

-- Q · Hydra (STAMP; MULTI: eight D-S strikes one after another, then the D-XL field). Timeline and framing in the
-- PROGRESS Decisions. Wind-up: it rears and a second head buds beside its own; hydra necks erupt behind the field, two,
-- four, eight, in two staggered rows, reared 40 long. Parts 1-8: neck k lunges its head down onto its strike point,
-- recoils and splits (a second head sprouts from its middle and rises beside it). Part 9: all sixteen strike together
-- across the field (the identity frame: arches inside the frame, white-hot strike cores, the deepest grade), then wither
-- to bottle green and sink while pale-green petals fall over the field.
local Q_NECK = 40 -- studs: each neck (roster)
-- The head's front on the atlas axolotl, from the Head group's posed pivot; the avatar's head; falls back to the root.
local function headPoint(st)
	if st.kind ~= "pet" then
		local character = avatarParts(st.userId)
		local head = character and character:FindFirstChild("Head")
		return head and head.CFrame or nil
	end
	local cf = groupFrame(st, "head")
	if cf then
		return cf * CFrame.new(0, 0.2, -0.9)
	end
	local root = casterRoot(st)
	return root and root * CFrame.new(0, 1.2, -2.6) or nil
end

-- True when a point sits in the corridor between the camera and the caster (it would cover the caster).
local function blocksView(pos, center)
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

-- Cubic Bezier.
local function bez(p0, p1, p2, p3, u)
	local v = 1 - u
	return p0 * (v * v * v) + p1 * (3 * v * v * u) + p2 * (3 * v * u * u) + p3 * (u * u * u)
end

-- Hydra necks (from the caster: forward, side): two staggered rows behind the field, each paired with its strike.
-- Studio r02: two straight rows read as a palisade; the roots now wrap the field in depth (flanks nearer, back farther).
local Q_ROOTS = { { 72, -12 }, { 64, 22 }, { 52, -34 }, { 82, 6 }, { 46, 38 }, { 66, -26 }, { 58, 10 }, { 84, -4 } }
local Q_REAR = Q_NECK + 4 -- reared head height (head top ~47 with the gills: the Q slot is 45+)
local Q_BORN = { 0.45, 0.45, 0.75, 0.75, 1.05, 1.05, 1.05, 1.05 } -- seconds after windupAt: two, then four, then eight

function Moves.Q(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local partsFp = fp.parts or {}
	local reduced = st.quality == "Reduced"
	local w0, r0 = st.windupAt, st.releaseAt
	local p9 = partsFp[9] or {}
	local center = typeof(p9.origin) == "Vector3" and p9.origin or origin + dir * 24
	local fieldR = p9.radius or 40
	local floorY = st.floorY or center.Y
	local at = {}
	for i = 1, 9 do
		at[i] = partAt(st, i)
	end
	local finalAt = at[9]
	local sky = acquireSky(st, center)
	if sky then
		sky.startAt = math.max(sky.startAt, w0 + 0.3)
		if sky.fullAt < finalAt then
			sky.fullAt = finalAt -- deepest when the sixteen strike together (the identity frame wins, J7)
		end
	end
	local toCam = towardCamera(center)
	local function floorAt(v)
		return Vector3.new(v.X, floorY, v.Z)
	end
	local function strikePoint(k)
		local p = partsFp[k]
		if p and typeof(p.origin) == "Vector3" then
			return floorAt(p.origin)
		end
		return floorAt(origin + dir * (50 - 5 * k) + right * (if k % 2 == 0 then 16 else -16))
	end
	local function safeTarget(p)
		-- keep heads out of the camera-caster corridor and off the camera's near ground
		local rel = p - origin
		if rel:Dot(dir) < 8 then
			p += dir * (8 - rel:Dot(dir))
		end
		if blocksView(p, origin) then
			local s = if (p - origin):Dot(right) >= 0 then 1 else -1
			p += right * s * 8
		end
		return p
	end

	-- Necks: 1-8 strike in sequence; 9-16 split from them. Each: root, segments, head, crest, gills.
	local necks = {}
	local nNecks = if reduced then 8 else 16
	for n = 1, nNecks do
		local k = if n > 8 then n - 8 else n
		local split = n > 8
		local rt = Q_ROOTS[k]
		local sideOff = if split then (if rt[2] >= 0 then 5 else -5) else 0
		local root = floorAt(origin + dir * (rt[1] + (if split then 3 else 0)) + right * (rt[2] + sideOff))
		local S = strikePoint(k)
		local final = if split then safeTarget(floorAt(center + (S - center) * 0.45 + right * (if sideOff >= 0 then 6 else -6)))
			else safeTarget(S - dir * 4)
		local nSeg = if split or reduced then 3 else 4 -- own-part budget (Full 100, Reduced 45)
		-- Rework r1 (lead 3 Dec): each head reads as an axolotl head: a broad flat salmon skull (a flattened dome wider
		-- than the neck), a jaw under it, two small dark eyes, a wide mouth line that glows white-hot on the strike, an
		-- emerald gill tuft sweeping back on each side; a frill crest along the neck. Mesh budget Full 120 / Reduced 50.
		local hasJaw = not reduced and not split
		local neck = {
			k = k, split = split, root = root, strike = safeTarget(S), final = final,
			born = if split then at[k] + 0.12 else w0 + Q_BORN[k],
			segs = {}, rBase = if split then 2.6 else 3.3, rTip = if split then 1.3 else 1.55,
			skull = mesh(st, "DomeSmooth", { material = NEON, color = MESH_SALMON, outline = false, size = Vector3.one, cframe = PARK }),
			jaw = if hasJaw then mesh(st, "DomeSmooth", { material = NEON, color = MESH_DEEP, outline = false, size = Vector3.one, cframe = PARK }) else nil,
			-- the mouth line: a dark slit, white-hot Neon while the head strikes (main heads). legacy-29: a Neon
			-- BeamCylinder line across the snout (falls back to the block when the pool refuses it)
			mouthLine = mesh(st, "BeamCylinder", { material = NEON, color = EYE, outline = false, size = Vector3.one, cframe = PARK }),
			hot = not split,
			eyes = {}, crest = {}, gills = {}, sway = hash2(n, 3) * 6.28,
		}
		for i = 1, 2 do
			-- legacy-29: eyes are small dark own balls (about 1 stud, under the plain-part line) so the pool keeps room
			-- for the necks (Full 120 / Reduced 50 meshes)
			neck.eyes[i] = own(st, "Ball", EYE, Enum.Material.SmoothPlastic, Vector3.one)
			neck.gills[i] = mesh(st, "SpikeCluster", { material = NEON, color = EMERALD, outline = false, size = Vector3.one, cframe = PARK })
		end
		for i = 1, (if split or reduced then 1 else 2) do
			neck.crest[i] = mesh(st, "FeatherBlade", { material = NEON, color = EMERALD, outline = false, size = Vector3.one, cframe = PARK })
		end
		-- legacy-29 (11 Dec): the neck is one kit Tentacle (ringed S-curve, salmon Neon like the heads) from the root to the
		-- head, re-aimed and stretched each frame; the cylinder chain stays only as the fallback when the pool refuses it.
		neck.tent = mesh(st, "Tentacle", { material = NEON, color = MESH_SALMON, outline = false, size = Vector3.one, cframe = PARK })
		if not neck.tent then
			for i = 1, nSeg do
				neck.segs[i] = own(st, "Cylinder", if i == 1 then DEEP_SALMON else SALMON, Enum.Material.SmoothPlastic, Vector3.one)
			end
		end
		if not neck.mouthLine then
			neck.mouth = own(st, "Block", EYE, Enum.Material.SmoothPlastic, Vector3.one)
		end
		necks[n] = neck
	end

	-- The floor: a bottle-green tint in two rings of tiles (warnings win per tile) and a salmon-rose edge band.
	local tiles = {}
	for _, ring in { { n = if reduced then 3 else 4, r0 = 0, r1 = fieldR * 0.5 }, { n = if reduced then 3 else 8, r0 = fieldR * 0.5, r1 = fieldR * 0.97 } } do
		for i = 1, ring.n do
			local a = (i - 0.5) / ring.n * 2 * math.pi
			local radial = Vector3.new(math.cos(a), 0, math.sin(a))
			local depth = ring.r1 - ring.r0
			local width = 2 * ring.r1 * math.sin(math.pi / ring.n) * 1.02
			local mid = center + radial * ((ring.r0 + ring.r1) * 0.5)
			local part = own(st, "Block", Color3.fromRGB(12, 46, 30), Enum.Material.SmoothPlastic, Vector3.one)
			if part then
				table.insert(tiles, { part = part, mid = mid, reach = math.sqrt((depth * 0.5) ^ 2 + (width * 0.5) ^ 2),
					size = Vector3.new(width, 0.05, depth), cf = CFrame.lookAlong(floorAt(mid) + UP * 0.05, radial) })
			end
		end
	end
	local band = nil -- Studio r02: a Neon torus at the field edge sheeted the lower screen red; the tiles draw the edge

	-- The second head budding beside its own (pet) or the hand bud (avatar).
	local bud = nil
	if st.kind == "pet" then
		-- legacy-29: the budding head is a salmon SphereShell (own ball fallback)
		bud = { shell = mesh(st, "SphereShell", { material = NEON, color = MESH_SALMON, outline = false, size = Vector3.one, cframe = PARK }) }
		if not bud.shell then
			bud.head = own(st, "Ball", SALMON, Enum.Material.SmoothPlastic, Vector3.one)
		end
	else
		handBud(st, r0)
	end
	local light = castLight(st, SALMON, 60)

	st.perform = function(t, motion)
		local rear = smooth(window(t, w0, w0 + 0.45)) * (1 - smooth(window(t, finalAt - 0.1, finalAt + 0.05)))
		local slam = smooth(window(t, finalAt - 0.12, finalAt)) * (1 - smooth(window(t, finalAt + 0.5, st.tailUntil - 0.2)))
		-- rears on its hind legs, head high and jaw open, gills wide (the spine and head start it); the head nods each strike
		turnBody(motion, 26, 0, rear)
		lift(motion, 0.8, rear)
		pose(motion, "head", rot(28, 0, 0), rear)
		pose(motion, "jaw", rot(-24, 0, 0), rear)
		gillFlare(motion, 60, rear + slam)
		pose(motion, "foreR", rot(40, 0, -20), rear)
		pose(motion, "foreL", rot(40, 0, 20), rear)
		pose(motion, "tail", rot(-25, 0, 0), rear)
		local nod = 0
		for k = 1, 8 do
			nod = math.max(nod, 1 - math.abs(t - at[k]) / 0.12)
		end
		pose(motion, "head", rot(-22, 0, 0), math.max(0, nod) * rear)
		-- all sixteen strike: it slams down with them
		turnBody(motion, -10, 0, slam)
		splay(motion, slam, 0.5)
		pose(motion, "head", rot(-25, 0, 0), slam)
		pose(motion, "tail", rot(30, 0, 0), slam)
	end

	-- Wind-up: the second head, the field tint and the edge.
	addLayer(st, function(t)
		if bud and (bud.head or bud.shell) then
			local hp = headPoint(st)
			local grow = smooth(window(t, w0 + 0.15, w0 + 0.45)) * (1 - window(t, st.tailUntil - 0.6, st.tailUntil))
			local on = hp and grow > 0.02
			local size = Vector3.one * (1.9 * grow * (1 + GROWTH_STEP * growthOf(st)))
			if bud.shell then
				if on then
					bud.shell:SetSize(size)
					bud.shell:PivotTo(hp * CFrame.new(1.5, 0.5, 0.4))
					bud.shell:SetTransparency(0)
				else
					bud.shell:SetTransparency(1)
				end
			elseif on then
				bud.head.Size = size
				bud.head.CFrame = hp * CFrame.new(1.5, 0.5, 0.4)
				bud.head.Transparency = 0
			else
				bud.head.Transparency = 1
			end
			stamp(st, "secondHead", grow)
		end
		local edgeOn = smooth(window(t, w0 + 0.3, w0 + 0.9))
		local edgeOff = window(t, st.tailUntil - 0.7, st.tailUntil)
		local deep = 0.2 + 0.72 * smooth(window(t, r0, finalAt))
		local tintA = deep * edgeOn * (1 - edgeOff)
		for _, tile in tiles do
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
			tile.part.Transparency = if clear then 1 - 0.85 * tintA else 1
		end
		stamp(st, "fieldTint", fieldR * tintA)
		if band then
			band:SetSize(Vector3.new(2 * fieldR, 0.9, 2 * fieldR))
			band:PivotTo(CFrame.new(floorAt(center) + UP * 0.2))
			band:SetTransparency(1 - 0.8 * edgeOn * (1 - edgeOff))
		end
		if t >= w0 + 0.2 and not st.reared then
			st.reared = true
			local hp = headPoint(st)
			local p = (hp and hp.Position) or origin + UP * 3
			cue("HydraRear", st, p)
			burst(st, "Energy", "RingPulse", { at = cameraFacing(p + UP * 1.5), size = 14, lifetime = 0.5, color = TINT_SALMON })
		end
		return t < st.tailUntil
	end)

	-- The hydra.
	addLayer(st, function(t)
		local wither = window(t, finalAt + 0.45, st.tailUntil - 0.25)
		local best = 0
		local live = 0
		for n, nk in necks do
			local e = easeOut(window(t, nk.born, nk.born + 0.38), 2)
			if e <= 0.01 then
				for _, s in nk.segs do
					if s then
						s.Transparency = 1
					end
				end
				if nk.mouth then
					nk.mouth.Transparency = 1
				end
				for _, e in nk.eyes do
					e.Transparency = 1
				end
				hide(nk.tent)
				hide(nk.mouthLine)
				hide(nk.skull)
				hide(nk.jaw)
				for _, list in { nk.crest, nk.gills } do
					for _, h in list do
						hide(h)
					end
				end
				continue
			end
			live += 1
			local toField = unitFlat(center - nk.root, -dir)
			-- reared: tall, leaning toward the field, swaying
			local sway = math.sin((t - w0) * 2.2 + nk.sway)
			-- an S-curved swan neck: back from the root, up, then the head out over the field looking down
			local rearHead = nk.root + UP * Q_REAR * e + toField * (9 + 1.5 * sway) * e + right * (1.2 * sway)
			-- strike weight: its own strike (main necks), then all sixteen together
			local s, target = 0, nk.final
			if not nk.split and t < at[9] - 0.2 then
				local a = at[nk.k]
				s = smooth(window(t, a - 0.14, a)) * (1 - smooth(window(t, a + 0.12, a + 0.42)))
				target = nk.strike
			end
			local sAll = smooth(window(t, finalAt - 0.42, finalAt - 0.22)) -- full1/full3: mid-descent frames held tall columns; the heads are down and coiled 0.2 s before the sixteen strike
			if sAll > s then
				s, target = sAll, nk.final
			end
			local swell = smooth(window(t, finalAt - 0.06, finalAt + 0.04)) * (1 - window(t, finalAt + 0.35, finalAt + 0.7))
			local headPos = rearHead:Lerp(target + UP * 2.4, s) + UP * (5 * math.sin(math.pi * s) * (1 - s))
			headPos -= UP * (6 * wither)
			local p0 = nk.root - UP * 1.5
			local p1Rear = nk.root + UP * (0.42 * Q_REAR * e) - toField * (7 * e)
			local p1Strike = nk.root + UP * 20 + toField * 3
			local p1 = p1Rear:Lerp(p1Strike, s)
			local p2Rear = nk.root + UP * (1.02 * Q_REAR * e) + toField * (1.5 * e)
			local p2Strike = target + UP * 18 + (nk.root - target) * 0.3
			local p2 = p2Rear:Lerp(p2Strike, s) - UP * (6 * wither)
			local color = SALMON:Lerp(BOTTLE, 0.75 * wither)
			local nSeg = #nk.segs
			local prev = bez(p0, p1, p2, headPos, 0)
			for i, seg in nk.segs do
				local u = i / nSeg
				local pt = bez(p0, p1, p2, headPos, u)
				local d = pt - prev
				local len = d.Magnitude
				if seg then
					if len < 0.05 then
						seg.Transparency = 1
					else
						local r = (nk.rBase + (nk.rTip - nk.rBase) * u) * (1 - 0.35 * wither) * (1 + 0.12 * swell)
						seg.Size = Vector3.new(len + r * 0.9, 2 * r, 2 * r)
						seg.CFrame = CFrame.lookAlong((prev + pt) * 0.5, d.Unit) * CFrame.Angles(0, math.pi / 2, 0)
						seg.Color = (if i == 1 then DEEP_SALMON else SALMON):Lerp(BOTTLE, 0.75 * wither)
						seg.Transparency = 0
					end
				end
				prev = pt
				best = math.max(best, pt.Y - floorY)
			end
			if nk.tent then
				-- base pivot at the root, +Y aimed at the head (the kit's tip anchor sits 0.957 of its height above the
				-- base), the S-curve's +X curl toward the field; thick at the root (the cylinder chain's 2 x rBase)
				local span = headPos - p0
				local len = math.max(1, span.Magnitude)
				local y = span / len
				local x = toField - y * toField:Dot(y)
				x = if x.Magnitude > 1e-3 then x.Unit else right
				local thick = (2 * nk.rBase + 1.2) * (1 - 0.35 * wither) * (1 + 0.12 * swell)
				nk.tent:SetSize(Vector3.new(thick * 1.25, len / 0.957, thick))
				nk.tent:PivotTo(CFrame.fromMatrix(p0, x, y))
				nk.tent:SetColor(MESH_SALMON:Lerp(BOTTLE, 0.75 * wither))
				nk.tent:SetTransparency(0)
				best = math.max(best, headPos.Y - floorY)
			end
			-- the head (rework r1): a broad flat axolotl head facing along the neck's end, pitched at most ~40 deg down so
			-- the camera reads its face and top (eyes, mouth, gills) on the strike
			local neckDir = (headPos - bez(p0, p1, p2, headPos, 0.9))
			neckDir = if neckDir.Magnitude > 1e-3 then neckDir.Unit else toField
			local fwd = (unitFlat(neckDir, toField) + UP * math.clamp(neckDir.Y, -0.8, 0.5)).Unit
			local across = fwd:Cross(UP)
			across = if across.Magnitude > 1e-3 then across.Unit else right
			local hup = across:Cross(fwd).Unit
			local hr = (if nk.split then 2.1 else 2.6) * (1 - 0.3 * wither) * (1 + 0.12 * swell)
			local W, L, H = 2.9 * hr, 2.3 * hr, 1.0 * hr -- broad and flat: about twice the neck tip's width
			local hcf = CFrame.fromMatrix(headPos, across, hup, -fwd) -- X across, Y the skull's top, -Z the snout
			local open = 0.25 + 0.9 * clamp01((s - 0.35) / 0.3) * (1 - wither)
			local hot = if nk.hot then clamp01((s - 0.35) / 0.3) * (1 - wither) else 0
			if nk.skull then
				nk.skull:SetSize(Vector3.new(W, H, L))
				nk.skull:PivotTo(hcf)
				nk.skull:SetColor(MESH_SALMON:Lerp(BOTTLE, 0.75 * wither))
				nk.skull:SetTransparency(0)
			end
			if nk.jaw then
				nk.jaw:SetSize(Vector3.new(W * 0.9, H * 0.5, L * 0.92))
				nk.jaw:PivotTo(hcf * CFrame.new(0, -open, 0) * CFrame.Angles(math.pi, 0, 0))
				nk.jaw:SetColor(MESH_DEEP:Lerp(BOTTLE, 0.75 * wither))
				nk.jaw:SetTransparency(0)
			end
			if nk.mouthLine then
				local mlen = W * 0.74
				local th = (math.max(0.4, open * 0.9 + 0.12) + 0.7 * hot) * 1.33 -- the white-hot strike core swells
				local mpos = hcf * Vector3.new(0, -open * 0.5, -(L * 0.5 - 0.35 - 0.45 * hot))
				nk.mouthLine:SetSize(Vector3.new(th, mlen, th))
				nk.mouthLine:PivotTo(CFrame.fromMatrix(mpos - across * (mlen * 0.5), hup, across)) -- base pivot, Y across the snout
				nk.mouthLine:SetColor(if hot > 0.15 then WHITE else EYE)
				nk.mouthLine:SetTransparency(0)
			end
			if nk.mouth then
				-- the wide mouth line across the snout: a dark slit, white-hot inside while striking
				nk.mouth.Size = Vector3.new(W * 0.74, math.max(0.3, open * 0.9 + 0.12), 0.5 + 0.9 * hot)
				nk.mouth.CFrame = hcf * CFrame.new(0, -open * 0.5, -(L * 0.5 - 0.35 - 0.45 * hot))
				nk.mouth.Color = if hot > 0.15 then WHITE else EYE
				nk.mouth.Material = if hot > 0.15 then NEON else Enum.Material.SmoothPlastic
				nk.mouth.Transparency = 0
			end
			for i, h in nk.eyes do
				if h then
					local side = if i == 1 then -1 else 1
					local es = (if nk.split then 0.85 else 1.05) * (1 - 0.3 * wither)
					h.Size = Vector3.one * es
					h.CFrame = hcf * CFrame.new(side * W * 0.3, H * 0.6, -L * 0.2)
					h.Transparency = 0
				end
			end
			best = math.max(best, headPos.Y + H - floorY)
			-- gill tufts: emerald stalks (a spike cluster fanned in its own plane) sweeping back from each side
			for i, h in nk.gills do
				if h then
					local side = if i == 1 then -1 else 1
					local base = hcf * Vector3.new(side * W * 0.42, H * 0.25, L * 0.18)
					local gd = (across * side * 0.75 - fwd * 0.6 + hup * 0.45).Unit
					local fan = gd:Cross(fwd)
					fan = if fan.Magnitude > 1e-3 then fan.Unit else hup
					local gl = hr * 1.9 * (1 - 0.4 * wither) * (1 + 0.15 * math.sin((t - w0) * 7 + nk.sway))
					h:SetSize(Vector3.new(hr * 1.7, gl, hr * 0.5))
					h:PivotTo(CFrame.fromMatrix(base, fan, gd, fan:Cross(gd)))
					h:SetColor(EMERALD:Lerp(BOTTLE, 0.7 * wither))
					h:SetTransparency(0)
				end
			end
			-- the frill crest: emerald feather vanes along the neck's top, swept back toward the root
			for i, h in nk.crest do
				if h then
					local u = if #nk.crest == 1 then 0.6 else 0.45 + 0.3 * (i - 1)
					local pt = if nk.tent then p0:Lerp(headPos, u) else bez(p0, p1, p2, headPos, u)
					local tangent = if nk.tent then (headPos - p0) else (bez(p0, p1, p2, headPos, math.min(1, u + 0.05)) - pt)
					tangent = if tangent.Magnitude > 1e-3 then tangent.Unit else UP
					local side = tangent:Cross(UP)
					side = if side.Magnitude > 1e-3 then side.Unit else right
					local up = side:Cross(tangent).Unit
					if up.Y < 0 then
						up = -up
					end
					local r = nk.rBase + (nk.rTip - nk.rBase) * u
					local fin = (up * 0.85 - tangent * 0.45).Unit
					h:SetSize(Vector3.new(2.6, 5.2 * (1 - 0.5 * wither), 0.5))
					local fx = (-tangent - fin * fin:Dot(-tangent)).Unit
					h:PivotTo(CFrame.fromMatrix(pt + up * r * 0.7, fx, fin, fx:Cross(fin)))
					h:SetColor(EMERALD:Lerp(BOTTLE, 0.7 * wither))
					h:SetTransparency(0)
				end
			end
			if not nk.split and not nk.fired and t >= at[nk.k] and t < at[9] then
				nk.fired = true
				cue("HydraStrike", st, nk.strike)
				sburst(st, "StrikeBurst", { at = cameraFacing(nk.strike + UP * 2), size = 22, lifetime = 0.7, color = TINT_SALMON })
				burst(st, "Impact", "DustSkirt", { at = CFrame.new(nk.strike + UP * 0.3), size = 14, lifetime = 0.6, color = TINT_FLOOR })
			end
			if t >= finalAt and not nk.finalFired then
				nk.finalFired = true
				if not reduced or n % 2 == 1 then
					sburst(st, "StrikeBurst", { at = cameraFacing(nk.final + UP * 2), size = 24, lifetime = 0.7, color = TINT_SALMON })
				end
			end
			if t >= finalAt + 0.6 and not nk.petals and (n % (if reduced then 4 else 3) == 0) then
				nk.petals = true
				sburst(st, "PetalFall", { at = cameraFacing(headPos + UP * 12), size = 28, lifetime = 1.6, color = TINT_PETAL })
			end
		end
		stamp(st, "hydraNecks", best * (1 - wither))
		stamp(st, "hydraHeads", live)
		moveLight(light, center + UP * 14, 3 * smooth(window(t, finalAt - 0.05, finalAt + 0.05)) * (1 - window(t, finalAt + 0.2, finalAt + 1.0)) + 0.8 * smooth(window(t, r0, r0 + 0.3)) * (1 - wither))
		if t >= finalAt and not st.together then
			st.together = true
			cue("HydraSixteen", st, center)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(floorAt(center) + UP * 0.3), size = fieldR * 2, lifetime = 0.9, color = TINT_FLOOR })
			haze(st, center + UP * 6, 70, 1.8)
		end
		return t < st.tailUntil
	end)
	addLayer(st, floorRing(st, floorAt(center), 6, fieldR * 0.95, finalAt, finalAt + 1.2))
	healMotes(st)
end

-- ── Event handling ───────────────────────────────────────────────────────────────────────────────
local recent = {}
S46.Recent = recent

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
	st.regrow = regrowOf(st)
	applyGrowth(st)
	local move = Moves[st.slot]
	if move then
		local ok, err = pcall(move, st)
		if not ok then
			noteError(err)
			warn("[S46] " .. tostring(err))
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
		S46.Stats.poseMicros += us
		S46.Stats.poseFrames += 1
		S46.Stats.poseMaxMicros = math.max(S46.Stats.poseMaxMicros, us)
	end
	for id, st in casts do
		qualityOf(st)
		if st.kind == "pet" and st.growK then
			local okG, errG = pcall(stepGrowth, st) -- Regrowth: the limbs drawn at this cast's Growth (restored at End)
			if not okG then
				noteError(errG)
			end
		end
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
	if not S46.frozen then
		local ok, err = pcall(stepSky, now)
		if not ok then
			noteError(err)
		end
	end
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function S46.Start()
	if started then
		return
	end
	started = true
	S46.connections = {}
	RunService:BindToRenderStep("S46SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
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
		if not remote or S46.stopped then
			return
		end
		S46.connections[#S46.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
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

function S46.Debug()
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
	return { stats = stats, pose = S46.Stats, live = live, sky = ashSky ~= nil,
		species = Species ~= nil, speciesEffects = Species and (function()
			local out = {}
			for k in Species do
				table.insert(out, k)
			end
			return out
		end)() or nil }
end

-- Studio capture helper: wait for the next S46 cast of `slot` (optionally `kind` "avatar"/"pet"), then freeze the
-- Cast Director clock (which also holds these layers) at st[field] + offset. Returns the cast's clocks.
function S46.WaitFreeze(slot, field, offset, kind, timeout)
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
		S46.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

function S46.FreezeAt(castId, field, offset)
	local st = casts[castId]
	if not IS_STUDIO or not st then
		return { error = "no cast" }
	end
	if Director and Director.Thaw then
		Director.Thaw()
	end
	S46.frozen = false
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	local deadline = os.clock() + 10
	while clockOf(castId) < target and os.clock() < deadline do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		S46.frozen = true
	end
	return { castId = castId, frozenAt = clockOf(castId) - st.windupAt }
end

function S46.Thaw()
	S46.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy (bindings, listeners, live casts, the ash sky, hidden bodies) and require a fresh clone.
function S46.Stop()
	S46.stopped = true
	RunService:UnbindFromRenderStep("S46SpeciesLayers")
	for _, c in S46.connections or {} do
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

function S46.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	S46.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("S46StudioBridge")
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

function S46.LayerLog(castId)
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
function S46.Probe(effect, at, size)
	if not IS_STUDIO or not Flip then
		return nil
	end
	local ok, h = pcall(Flip.Burst, LIB, effect or "FireBurst", { at = CFrame.new(at or Vector3.new(10, 10, 340)), size = size or 40, castId = "l18probe",
		quality = "Full", speciesId = KIT_ID, color = TINT, loopFor = 3 })
	return { ok = ok, handle = ok and h ~= nil, err = (not ok) and tostring(h) or nil, budget = Flip.Budget and Flip.Budget("l18probe") }
end

-- Studio bench: re-pose cost of n S46 atlas bodies with a full cast pose (the re-pose is per S46 body only).
function S46.Bench(n, frames)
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

S46.Moves = Moves

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("S46StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "S46StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = S46[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

S46.Start()

return S46
