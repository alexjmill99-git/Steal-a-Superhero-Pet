--!nonstrict
-- P01 Quasar species hero layers (pet ability overhaul, Phase 4 batch 7, claude-ability-p01-1210). Loaded by
-- CastDirector's species loader. Template seam: S20 Rainlope (batch 5's accepted skinned module: S40/S13 seam, channel ->
-- bone map, J3 Reduced fix, K3 law 11 fix, SkySetPiece), built from the batch 7 plumbing parts with
-- tools/ability_gate/assemble.py. Decisions: D:\Roblox\SuperheroPets\ability\P01\PROGRESS.md ("Decisions").
--
-- Self-starting: listens to EchowingNet.CastFX itself and acts only while ReplicatedStorage.AbilityOverhaul is true
-- and only for casts whose abilityKit.kitId == "P01". The Cast Director draws the shared spectacle stack; this module
-- draws Quasar's singularity: the tiny star held between the paws (its size is the Mass hook), white-orange sparks that
-- swell into stars 9 across and pop (M1) and the clapped flare 15 tall (finisher), the star flattened into a spinning
-- accretion disc with twin jets down the lane and straight up into the sky (E), a star swung round a 22-stud orbit
-- trailing a violet arc wall 14 tall (F), a binary pair spiralling together over the pack and merging in a light pillar
-- (R), and the Q: the star thrown up 40 studs, collapsing to a violet-black sphere 20 across inside a white-orange photon
-- ring and accretion disc, the sky warped violet toward it, the field's debris spiralling up into it, a silent beat,
-- and the white-orange nova crossing the field. Every hero has a white-hot core, white-orange or violet body and a
-- violet-black dark (the sphere, alpha-blended Niagara haze and dust).
--
-- Roster 5 (no body yet): the pet performance is keyed by the card's planned sockets (paws pair with the star between
-- the palms, ringed tail, head) through BONE_MAP channels; the stand-in body is reached only through that map
-- (Decisions, "Channel map"). Nothing here names the stand-in species. The avatar's body belongs to the universal
-- avatar cast clip: P01 holds its star at the avatar's hand and never poses avatar joints.
--
-- Hook "Mass" (existing ops, lead approval 10 Dec): gain onHit + spend need=5 with a Pull verb. The client reads
-- abilityKit.hook.charge = { counter, before, need } (the star's size, five sizes) and abilityKit.hook.empowered (a
-- full star: the cast draws the gravity well through its wind-up).
--
-- Every element runs on CastDirector.Clock(castId) and the server's part times; casts end on the cast clock (G19).
-- Pool geometry is acquired under the castId and quality, so the Director's End frees it. Every species part fades
-- through GroundReaction's warning factor (law 11, per-part pass plus the probe plan, K3). The Q's sky goes through the
-- shared SkySetPiece arbiter. Stars and glows are AbilitySoftOrb; jets' streamers, the sky warp lines and tidal bridges
-- AbilitySoftLine; the orbit wall and nova front AbilitySoftPane; dust AbilitySoftVolume; no plain primitive hero.
--
-- Niagara: shared /Game/AbilityLib Energy and Impact effects plus four species systems from
-- /Game/AbilityLib/Species/P01 (NS_StarFlare, NS_JetStream, NS_GravityWell, NS_NovaBurst), registered by the generated
-- Vfx/P01QuasarNiagara module as library "Quasar" once baked.


local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")

local controllers = script.Parent.Parent
local CastDirector = require(controllers:WaitForChild("CastDirector"))
local Pool = require(controllers:WaitForChild("VfxMeshPool"))
local Flip = require(controllers:WaitForChild("AbilityFlipbookPlayer"))
local Ground = require(controllers:WaitForChild("GroundReaction"))
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Library = require(Shared:WaitForChild("Vfx"):WaitForChild("AbilityLibrary"))
local MeshKit = require(Shared:WaitForChild("Vfx"):WaitForChild("MeshKit"))
local BodyPlanPose = require(Shared:WaitForChild("Pets"):WaitForChild("BodyPlanPose"))
local SkySetPiece = require(controllers:WaitForChild("SkySetPiece"))

-- Optional modules (pcall-guarded): the shared soft helpers (retrofit F1/F2) and PetController.
local function optional(name)
	local module = controllers:FindFirstChild(name)
	if module then
		local ok, result = pcall(require, module)
		if ok then
			return result
		end
	end
	return nil
end
local Soft = optional("AbilitySoftVolume")
local Orb = optional("AbilitySoftOrb")
local Line = optional("AbilitySoftLine")
local Pane = optional("AbilitySoftPane")

-- The generated species library (absent until the first bake is uploaded; every species burst is pcall-guarded and
-- the shared layers carry the move meanwhile).
do
	local vfx = Shared:FindFirstChild("Vfx")
	local generated = vfx and vfx:FindFirstChild("P01QuasarNiagara")
	if generated then
		-- The generated module only returns its entries; register them as AbilityLibrary.Quasar (S05 pattern).
		local ok, entries = pcall(require, generated)
		if ok and type(entries) == "table" and next(entries) ~= nil then
			Library.Quasar = Library.Quasar or entries
		end
	end
end

local PetController = optional("PetController")

local KIT_ID = "P01"
-- Species art palette (Decisions): white-hot core, white-orange star light, violet body and arcs, deep violet shadow,
-- violet-black dark (the singularity, haze and dust: the palette dark, never pure black), cream (rims, the warped sky
-- lines); `lime` is the ROLE edge role (pale violet Neon), `grey` the violet-grey dust.
local ART = {
	core = Color3.fromRGB(255, 248, 236),
	hot = Color3.fromRGB(255, 206, 140),
	orange = Color3.fromRGB(255, 142, 46),
	saturated = Color3.fromRGB(140, 70, 232),
	deep = Color3.fromRGB(84, 36, 156),
	dark = Color3.fromRGB(44, 20, 68),
	hole = Color3.fromRGB(20, 8, 32),
	complement = Color3.fromRGB(246, 228, 196),
	lime = Color3.fromRGB(206, 170, 255),
	grey = Color3.fromRGB(96, 76, 120),
	floor = Color3.fromRGB(58, 34, 84),
	gold = Color3.fromRGB(255, 184, 72), -- star-gold edges (Rework 10 Dec: F bars, Q photon ring)
}
local SPECIES_LIB = "Quasar"
local UP = Vector3.yAxis
local rad = math.rad
local clamp = math.clamp
local localPlayer = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local ENEMY_TAG = "BatEnemy"

-- ── Channel map (roster 5: the card's planned sockets onto the stand-in's bones; Decisions "Channel map") ──────────
-- Channels (model space, the pet faces -Z): +X pitch lifts the front; legs: +X swings a leg forward. PawL/PawR are the
-- red panda's forepaws (the palms that hold the star), Head the head and ears, Tail the ringed tail, HindL/HindR the
-- braced hind legs it rears up on. When the red panda body lands, this map is the only edit (B6, H3). Bones a rig lacks
-- are skipped by boneRigFor.
local BONE_MAP = {
	Body = { { "Body", 1 } },
	Head = { { "Head", 1 } },
	PawL = { { "FrontL", 0.5 }, { "FrontLowerL", 0.3 }, { "FrontPawL", 0.2 } },
	PawR = { { "FrontR", 0.5 }, { "FrontLowerR", 0.3 }, { "FrontPawR", 0.2 } },
	HindL = { { "HindL", 0.6 }, { "HindLowerL", 0.25 }, { "HindPawL", 0.15 } },
	HindR = { { "HindR", 0.6 }, { "HindLowerR", 0.25 }, { "HindPawR", 0.15 } },
	Tail = { { "TailBase", 0.55 }, { "TailArc", 0.45 } }, -- FennechoRig has no TailTip (Studio 10 Dec)
}
-- Atlas / native fallback (a private build without the skinned stand-in): channel -> group name.
local GROUP_MAP = { Body = "Body", Head = "Head", PawL = "ForeL", PawR = "ForeR", HindL = "HindL", HindR = "HindR", Tail = "Tail" }
local GROUP_ORDER = { "Body", "Head", "ForeL", "ForeR", "HindL", "HindR", "Tail" }
-- ownPart's default colour when a call passes none (the kit's saturated role, never pure white).
local OWN_DEFAULT_COLOR = ART.saturated

local Species = {}

-- ── State ────────────────────────────────────────────────────────────────────────────────────────
local casts = {} -- castId -> cast
local cues = {} -- (no persistent cue: the Mass star is drawn inside each cast; Debug lists this table)
local folder
local partFree = {}
local stats = {
	casts = 0, active = 0, peakOwnParts = 0, ownParts = 0, poseMicros = 0, poseFrames = 0, poseMaxMicros = 0,
	law11Faded = 0, forms = 0, strikes = 0, hiddenFrames = 0, stars = 0, empowered = 0, lines = 0, panes = 0,
}
Species.Stats = stats

-- ── Helpers ──────────────────────────────────────────────────────────────────────────────────────
local function serverNow()
	return Workspace:GetServerTimeNow()
end

local function clockOf(cast)
	local ok, t = pcall(CastDirector.Clock, cast.id)
	return if ok and type(t) == "number" then t else serverNow()
end

local function qualityOf(cast)
	-- Batch 4 template defect (L08, 2 Dec): the Director answered "Full" at acceptance for a Reduced Effects player,
	-- so the local player's ReducedEffects attribute wins; the Director's answer is used otherwise.
	if localPlayer and localPlayer:GetAttribute("ReducedEffects") == true then
		cast.q = "Reduced"
		return "Reduced"
	end
	local ok, q = pcall(CastDirector.Quality, cast.id)
	if ok and (q == "Full" or q == "Reduced") then
		cast.q = q
	end
	return cast.q or "Full"
end

local function reduceFlashes()
	local ok, r = pcall(CastDirector.ReduceFlashes)
	return ok and r == true
end

local function smooth(x)
	local u = clamp(x, 0, 1)
	return u * u * (3 - 2 * u)
end

local function ramp(t, a, b)
	if b <= a then
		return if t >= b then 1 else 0
	end
	return smooth((t - a) / (b - a))
end

local function lin(t, a, b)
	if b <= a then
		return if t >= b then 1 else 0
	end
	return clamp((t - a) / (b - a), 0, 1)
end

local function outBack(x)
	local u = clamp(x, 0, 1)
	local c = 1.9
	return 1 + (c + 1) * (u - 1) ^ 3 + c * (u - 1) ^ 2
end

-- 0 -> 1 -> 0 spike at `at`: rises over `up`, falls over `down`.
local function spike(t, at, up, down)
	if t < at - up or t > at + down then
		return 0
	end
	if t <= at then
		return smooth(1 - (at - t) / up)
	end
	return 1 - smooth((t - at) / down)
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function unitFlat(v, fallback)
	local f = flat(v)
	if f.Magnitude > 1e-4 then
		return f.Unit
	end
	return fallback or -Vector3.zAxis
end

local function right(d)
	return Vector3.new(-d.Z, 0, d.X)
end

local function floorAt(cast, p)
	local ok, sample = pcall(Ground.Sample, p + UP * 3)
	if ok and type(sample) == "table" and type(sample.y) == "number" and math.abs(sample.y - p.Y) < 12 then
		return Vector3.new(p.X, sample.y, p.Z), sample.color
	end
	return Vector3.new(p.X, cast.floorY or p.Y, p.Z), nil
end

local function cameraPos()
	local cam = Workspace.CurrentCamera
	return cam and cam.CFrame.Position or Vector3.zero
end

-- A frame at `p` whose -Z faces the camera in plan, turned `turn` degrees off it (no flat camera cards: the
-- comic stars are crossed in pairs and turned off the view axis).
local function facingCamera(p, turn)
	local toCam = unitFlat(cameraPos() - p)
	local cf = CFrame.lookAt(p, p + toCam)
	return if turn then cf * CFrame.Angles(0, rad(turn), 0) else cf
end

-- ── Law 11 (warnings win): S13's per-part pass with the S30/S39 probe-plan test (G16) ───────────────
local LAW11_LOW = 4
local law11Own = setmetatable({}, { __mode = "k" }) -- own part -> { base, applied }
local liveWarnings = {}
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

local function warningOpacity(position, anyHeight)
	local ok, k = pcall(Ground.WarningFactor, position, anyHeight)
	return if ok and type(k) == "number" then k else 1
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
	-- law 11 template fix (L14, 2 Dec): test against the live warning floor when it is higher than the cast's own
	if liveWarningFloor and liveWarningFloor > floorY then
		floorY = liveWarningFloor
	end
	local f = 1
	if bottomOf(part) < floorY + LAW11_LOW then
		local cf, sz = part.CFrame, part.Size * 0.5
		f = law11Factor(part.Position, floorY)
		if f >= 1 then
			for _, c in { Vector3.new(sz.X, 0, sz.Z), Vector3.new(-sz.X, 0, sz.Z), Vector3.new(sz.X, 0, -sz.Z), Vector3.new(-sz.X, 0, -sz.Z),
				Vector3.new(0, sz.Y, 0), Vector3.new(0, -sz.Y, 0), Vector3.new(0, sz.Y * 0.5, 0), Vector3.new(0, -sz.Y * 0.5, 0) } do
				f = math.min(f, law11Factor(cf * c, floorY))
				if f < 1 then
					break
				end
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

local function law11Pass(cast)
	local floorY = cast.floorY or 0
	for _, h in cast.handles do
		law11Handle(h, floorY)
	end
	for _, part in cast.own do
		law11Part(part, floorY)
	end
end

-- ── Folder and own parts (beast-form segments, crescents, cue rings) ─────────────────────────────────
local function getFolder()
	if folder and folder.Parent then
		return folder
	end
	folder = Workspace:FindFirstChild("QuasarRedPandaFx")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "QuasarRedPandaFx"
		folder.Parent = Workspace
	end
	return folder
end

local PARK = CFrame.new(0, -4096, 0)
local SHAPES = { disc = Enum.PartType.Cylinder, cyl = Enum.PartType.Cylinder, ball = Enum.PartType.Ball, block = Enum.PartType.Block, wedge = Enum.PartType.Wedge }

local function ownPart(cast, shape, material, color, extra)
	-- Own parts per cast (beast-form segments are own parts; one form alive at a time): 90 Full, 60 Reduced.
	local cap = (if qualityOf(cast) == "Reduced" then 60 else 90) + (extra or 0)
	if cast.ownCount >= cap then
		return nil
	end
	local list = partFree[shape]
	local part = list and table.remove(list)
	if not part then
		part = Instance.new("Part")
		part.Shape = SHAPES[shape] or Enum.PartType.Block
		part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
		part.Parent = getFolder()
	end
	part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	part:SetAttribute("Shape", shape)
	part.Material = material or Enum.Material.Neon
	part.Color = color or OWN_DEFAULT_COLOR
	part.Transparency = 0
	part.LocalTransparencyModifier = 0 -- a recycled form part may carry the near-camera fade
	part.CFrame = PARK
	part.Size = Vector3.new(1, 1, 1)
	part.Reflectance = 0
	cast.ownCount += 1
	stats.ownParts += 1
	stats.peakOwnParts = math.max(stats.peakOwnParts, stats.ownParts)
	table.insert(cast.own, part)
	return part
end

local function freeOwn(cast)
	for _, part in cast.own do
		law11Own[part] = nil
		if part:GetAttribute("Shape") == "silhouette" then
			part:Destroy()
		else
			part.CFrame = PARK
			if part.Parent ~= folder then
				part.Parent = getFolder()
			end
			local shape = part:GetAttribute("Shape") or "block"
			partFree[shape] = partFree[shape] or {}
			table.insert(partFree[shape], part)
		end
		stats.ownParts -= 1
	end
	table.clear(cast.own)
	cast.ownCount = 0
end

-- ── Pool and flipbook wrappers ───────────────────────────────────────────────────────────────────
local function acquire(cast, name, opts)
	opts.castId = cast.id
	opts.quality = qualityOf(cast)
	opts.lifetime = 120 -- leak guard only; endCast on the cast clock releases everything (G19)
	opts.cframe = opts.cframe or PARK
	local ok, h = pcall(Pool.Acquire, name, opts)
	if ok and h then
		table.insert(cast.handles, h)
		return h
	end
	return nil
end

local function burst(cast, library, effect, opts)
	opts.castId = cast.id
	opts.quality = qualityOf(cast)
	opts.speciesId = KIT_ID
	local ok, h = pcall(Flip.Burst, library, effect, opts)
	return if ok then h else nil
end

-- A species burst with a shared stand-in drawn alongside until the species sheet exists (never instead of it).
local function speciesBurst(cast, effect, opts, fallback)
	local lib = Library[SPECIES_LIB]
	if lib and lib[effect] then
		return burst(cast, SPECIES_LIB, effect, opts)
	end
	if fallback then
		local f = table.clone(opts)
		return burst(cast, fallback[1], fallback[2], f)
	end
	return nil
end

local function stopFlip(h)
	if h then
		pcall(Flip.Stop, h)
	end
end

-- ── Scheduler ────────────────────────────────────────────────────────────────────────────────────
local function at(cast, time, fn)
	table.insert(cast.events, { at = time, fn = fn })
end

local function element(cast, update)
	table.insert(cast.elements, update)
end

local function rngFor(cast, salt)
	local seed = 0
	for i = 1, #tostring(cast.id) do
		seed = (seed * 31 + string.byte(tostring(cast.id), i)) % 2147483647
	end
	return Random.new(seed + (salt or 0))
end

-- ── Enemy lookup (same tag and attribute as EnemyReaction) ────────────────────────────────────────
local enemyById = {}
local function findEnemy(enemyId)
	local model = enemyById[enemyId]
	if model and model.Parent and model:GetAttribute("EnemyId") == enemyId then
		return model
	end
	for _, m in CollectionService:GetTagged(ENEMY_TAG) do
		local id = m:GetAttribute("EnemyId")
		if type(id) == "string" then
			enemyById[id] = m
		end
	end
	model = enemyById[enemyId]
	return if model and model.Parent then model else nil
end

local extentsCache = setmetatable({}, { __mode = "k" })
local function enemyTop(model)
	local ext = extentsCache[model]
	if not ext then
		local ok, size = pcall(model.GetExtentsSize, model)
		ext = if ok then size else Vector3.new(4, 5, 4)
		extentsCache[model] = ext
	end
	local ok, pivot = pcall(model.GetPivot, model)
	local p = if ok then pivot.Position else Vector3.zero
	return p, ext
end


-- (BONE_MAP, GROUP_MAP and GROUP_ORDER are in the head part.)

local function pitch(deg)
	return CFrame.Angles(rad(deg), 0, 0)
end

local function ang(x, y, z)
	return CFrame.Angles(rad(x or 0), rad(y or 0), rad(z or 0))
end

-- Pet performance on the rig: deltas per channel at cast time t (channels: Decisions "Channel map"). The red panda
-- performs every move itself. Joints that start each move (Decisions): M1 the tapping paw (PawR on beat 1, PawL on beat
-- 2; it rears a little to free the paws), the finisher both paws (a rear and a clap); E both paws cupped at the chest
-- with a full rear and the head thrown back at the sky jet; F the ringed tail (it sweeps round and the body pirouettes
-- after it); R the paws spread wide (setting the two stars) and pulled together; Q a full rear, both paws lifted over
-- the head to let the star go, then braced low against the pull with the head up, and a flinch at the nova.
local function performPet(cast, t)
	local info = cast.info
	local W, R, C, E = info.windupAt, info.releaseAt, info.contactAt, info.tailUntil
	local out = {}
	if t < W or t > E + 0.4 then
		return out
	end
	local slot = cast.slot
	local settle = 1 - ramp(t, E - 0.25, E + 0.35) -- everything eases back to rest over the tail's end
	if slot == "M1" then
		local beat = cast.beat or 1
		local load = ramp(t, W, R) * (1 - ramp(t, R, C + 0.02))
		local tap = ramp(t, R - 0.03, C + 0.02) * settle
		local rear = math.sin(math.pi * math.clamp((t - W) / math.max(0.1, C + 0.2 - W), 0, 1))
		if beat == 1 then
			out.Body = CFrame.new(0, 0.5 * rear, 0) * pitch(14 * rear)
			out.PawR = pitch(30 * load + 75 * tap) * ang(0, 0, -15 * tap)
			out.PawL = pitch(25 * rear)
			out.Head = pitch(-8 * rear) * ang(0, -12 * tap, 0)
			out.Tail = ang(-10 * load + 12 * tap, 15 * tap, 0)
		elseif beat == 2 then
			out.Body = CFrame.new(0, 0.5 * rear, 0) * pitch(14 * rear)
			out.PawL = pitch(30 * load + 75 * tap) * ang(0, 0, 15 * tap)
			out.PawR = pitch(25 * rear)
			out.Head = pitch(-8 * rear) * ang(0, 12 * tap, 0)
			out.Tail = ang(-10 * load + 12 * tap, -15 * tap, 0)
		else
			-- the clap: paws spread wide through the wind-up, slammed together at the release, held up as the star flares
			local spread = ramp(t, W, R - 0.04) * (1 - ramp(t, R - 0.04, R + 0.02))
			local clap = ramp(t, R - 0.04, R + 0.02) * settle
			out.Body = CFrame.new(0, 1.0 * rear, 0) * pitch(32 * rear)
			out.PawL = pitch(60 * rear + 20 * clap) * ang(0, 0, 35 * spread - 12 * clap)
			out.PawR = pitch(60 * rear + 20 * clap) * ang(0, 0, -35 * spread + 12 * clap)
			out.HindL, out.HindR = pitch(-18 * rear), pitch(-18 * rear)
			out.Head = pitch(-14 * rear + 10 * clap)
			out.Tail = ang(-25 * spread + 35 * clap, 0, 0)
		end
	elseif slot == "E" then
		local rear = ramp(t, W, R - 0.15) * settle
		local cup = ramp(t, W + 0.1, R - 0.1) * (1 - ramp(t, C + 1.0, E - 0.2))
		local recoil = spike(t, R, 0.03, 0.3)
		local buzz = math.sin((t - R) * 40) * ramp(t, R, R + 0.05) * (1 - ramp(t, C + 0.75, C + 0.95))
		out.Body = CFrame.new(0, 1.1 * rear, 0.6 * recoil) * pitch(38 * rear - 8 * recoil + 1.5 * buzz)
		out.PawL = pitch(70 * cup) * ang(0, 0, -14 * cup)
		out.PawR = pitch(70 * cup) * ang(0, 0, 14 * cup)
		out.HindL, out.HindR = pitch(-22 * rear), pitch(-22 * rear)
		out.Head = pitch(-26 * ramp(t, R - 0.05, R + 0.15) * (1 - ramp(t, C + 0.9, E - 0.2)) + 6 * recoil)
		out.Tail = ang(-20 * rear + 10 * recoil, 6 * buzz, 0)
	elseif slot == "F" then
		-- the ringed tail leads: it cocks, sweeps round once, and the body pirouettes after it (the star follows)
		local cock = ramp(t, W, R - 0.3) * (1 - ramp(t, R - 0.3, R - 0.2))
		local sweep = smooth(ramp(t, R - 0.3, C + 0.05))
		local home = ramp(t, C + 0.1, C + 0.45)
		out.Body = CFrame.new(0, 0.4 * math.sin(math.pi * sweep), 0) * ang(0, 360 * sweep * (1 - 0 * home), 0) * pitch(6 * cock)
		out.Tail = ang(25 * cock - 10 * sweep, -70 * cock + 90 * math.sin(math.pi * sweep), 0)
		out.PawL = pitch(30 * cock + 40 * home * settle)
		out.PawR = pitch(30 * cock + 40 * home * settle)
		out.HindL, out.HindR = pitch(10 * cock), pitch(-10 * cock)
		out.Head = ang(0, 20 * cock - 20 * math.sin(math.pi * sweep), 0)
	elseif slot == "R" then
		local spread = ramp(t, W, R - 0.05) * (1 - ramp(t, C + 0.3, C + 0.55))
		local pull = ramp(t, C + 0.3, C + 0.55) * settle
		local lean = ramp(t, R - 0.1, R + 0.05) * settle
		out.Body = CFrame.new(0, 0.7 * spread, -0.4 * lean) * pitch(24 * spread - 10 * lean)
		out.PawL = pitch(55 * spread + 30 * pull) * ang(0, 0, 45 * spread - 10 * pull)
		out.PawR = pitch(55 * spread + 30 * pull) * ang(0, 0, -45 * spread + 10 * pull)
		out.HindL, out.HindR = pitch(-12 * spread), pitch(-12 * spread)
		out.Head = pitch(-12 * spread + 8 * pull)
		out.Tail = ang(-20 * spread + 25 * pull, 0, 0)
	elseif slot == "Q" then
		local lift = ramp(t, W, W + 0.45) * (1 - ramp(t, R - 0.5, R - 0.2))
		local throw = spike(t, W + 0.5, 0.05, 0.35)
		local brace = ramp(t, R - 0.3, C + 0.1) * (1 - ramp(t, C + 1.45, C + 1.6))
		local flinch = spike(t, C + 1.5, 0.03, 0.4)
		local hush = ramp(t, C + 0.9, C + 1.0) * (1 - ramp(t, C + 1.45, C + 1.5))
		local shake = math.sin(t * 34) * brace * (1 - hush)
		out.Body = CFrame.new(0, 1.4 * lift - 0.5 * brace, 0.4 * brace + 0.8 * flinch) * pitch(50 * lift - 12 * brace + 2 * shake - 14 * flinch)
		out.PawL = pitch(150 * lift + 25 * throw + 30 * brace) * ang(0, 0, -10 * lift + 25 * brace)
		out.PawR = pitch(150 * lift + 25 * throw + 30 * brace) * ang(0, 0, 10 * lift - 25 * brace)
		out.HindL, out.HindR = pitch(-30 * lift + 20 * brace), pitch(-30 * lift + 20 * brace)
		out.Head = pitch(-30 * lift - 22 * brace + 18 * flinch)
		out.Tail = ang(-30 * lift + 40 * brace, 10 * shake, 0)
	end
	return out
end

local function restWorld(bone)
	local parent = bone.Parent
	if parent and parent:IsA("Bone") then
		return restWorld(parent) * bone.CFrame
	end
	return (if parent and parent:IsA("BasePart") then parent.CFrame else CFrame.identity) * bone.CFrame
end

-- Bones of a plan rig with the same model-pivot basis PetController's setBone uses, so the deltas (model space)
-- compose onto whatever BodyPlanPose wrote this frame. Driven bones multiply; the rest are written absolutely and
-- reset when no cast poses them.
local function boneRigFor(model, species)
	local bones = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Bone") then
			bones[d.Name] = d
		end
	end
	if not bones.Body then
		return nil
	end
	local pivotInv = model:GetPivot():Inverse()
	local profile = BodyPlanPose.Has(species) and BodyPlanPose.Get(species) or nil
	local driven = {}
	for _, name in (profile and profile.drives) or {} do
		driven[name] = true
	end
	local rig = { kind = "bones", map = {}, scale = (profile and profile.Scale) or 1, touched = {}, bones = bones }
	for channel, targets in BONE_MAP do
		for _, target in targets do
			local bone = bones[target[1]]
			if bone then
				local basis = (pivotInv * restWorld(bone)).Rotation
				rig.map[channel] = rig.map[channel] or {}
				table.insert(rig.map[channel], { bone = bone, weight = target[2], basis = basis, inv = basis:Inverse(), driven = driven[target[1]] == true })
			end
		end
	end
	rig.socket = bones.CastOrigin or bones.Head
	rig.tail = { bones.TailBase, bones.TailArc, bones.TailTip }
	return rig
end

local function reposeBones(rig, deltas)
	local seen = {}
	for channel, d in deltas do
		for _, entry in rig.map[channel] or {} do
			local delta = if entry.weight == 1 then d else CFrame.identity:Lerp(d, entry.weight)
			if delta.Position.Magnitude > 0 then
				delta = CFrame.new(delta.Position * rig.scale) * delta.Rotation
			end
			local local_ = entry.inv * delta * entry.basis
			if entry.driven then
				entry.bone.Transform = entry.bone.Transform * local_
			else
				entry.bone.Transform = local_
				rig.touched[entry.bone] = true
				seen[entry.bone] = true
			end
		end
	end
	for bone in rig.touched do
		if not seen[bone] then
			bone.Transform = CFrame.identity
			rig.touched[bone] = nil
		end
	end
end

local rigCache = setmetatable({}, { __mode = "k" })

local function rigFor(model)
	local cached = rigCache[model]
	if cached ~= nil then
		return cached or nil
	end
	local articulation = model:FindFirstChild("Articulation")
	local art = model:FindFirstChild("BlockArt")
	if not articulation and model:FindFirstChildWhichIsA("Bone", true) then
		local boneRig = boneRigFor(model, model:GetAttribute("SpeciesId") or KIT_ID)
		rigCache[model] = boneRig or false
		return boneRig
	end
	if not articulation or not art or not model.PrimaryPart then
		rigCache[model] = false
		return nil
	end
	local groups = {}
	for _, pivot in articulation:GetChildren() do
		local motor = pivot:IsA("BasePart") and pivot:FindFirstChildWhichIsA("Motor6D")
		if motor and motor.Part1 == pivot then
			local pieces = {}
			local f = art:FindFirstChild(pivot.Name)
			for _, part in f and f:GetChildren() or {} do
				if part:IsA("BasePart") then
					table.insert(pieces, part)
				end
			end
			groups[pivot.Name] = { name = pivot.Name, pivot = pivot, parentPivot = motor.Part0, pieces = pieces }
		end
	end
	local rig = { kind = "groups", groups = groups, root = model.PrimaryPart }
	rigCache[model] = rig
	return rig
end

local function orderedGroups(rig)
	if rig.ordered then
		return rig.ordered
	end
	local ordered, seen = {}, {}
	local function visit(g)
		if seen[g] then
			return
		end
		for _, other in rig.groups do
			if other.pivot == g.parentPivot then
				visit(other)
			end
		end
		seen[g] = true
		local own = { g.pivot }
		for _, part in g.pieces do
			table.insert(own, part)
		end
		g.own = own
		table.insert(ordered, g)
	end
	for _, name in GROUP_ORDER do
		if rig.groups[name] then
			visit(rig.groups[name])
		end
	end
	for _, g in rig.groups do
		visit(g)
	end
	rig.ordered = ordered
	for _, g in ordered do
		for _, other in ordered do
			if other.pivot == g.parentPivot then
				g.parent = other
			end
		end
	end
	return ordered
end

local scratchParts, scratchFrames = {}, {}
local function repose(model, deltas)
	local rig = rigFor(model)
	if not rig then
		return
	end
	if rig.kind == "bones" then
		reposeBones(rig, deltas)
		return
	end
	-- Atlas fallback: channel deltas by group name, hierarchical, one BulkMoveTo.
	local byGroup = {}
	for channel, d in deltas do
		byGroup[GROUP_MAP[channel] or channel] = d
	end
	local ordered = orderedGroups(rig)
	local rootRot = rig.root.CFrame.Rotation
	local rootInv = rootRot:Inverse()
	local transforms = {}
	local n = 0
	for _, g in ordered do
		local parentT = g.parent and transforms[g.parent]
		local d = byGroup[g.name]
		local T = parentT
		if d then
			local pivot = g.pivot.Position
			local local_ = CFrame.new(pivot) * (rootRot * d * rootInv) * CFrame.new(-pivot)
			T = if parentT then parentT * local_ else local_
		end
		if T then
			transforms[g] = T
			for _, part in g.own do
				n += 1
				scratchParts[n] = part
				scratchFrames[n] = T * part.CFrame
			end
		end
	end
	if n == 0 then
		return
	end
	for i = #scratchParts, n + 1, -1 do
		scratchParts[i] = nil
		scratchFrames[i] = nil
	end
	Workspace:BulkMoveTo(scratchParts, scratchFrames, Enum.BulkMoveMode.FireCFrameChanged)
end

local function companion(userId, species)
	local companions = Workspace:FindFirstChild("EchowingCompanions")
	if not companions then
		return nil
	end
	for _, model in companions:GetChildren() do
		if model:IsA("Model") and model:GetAttribute("OwnerUserId") == userId and model:GetAttribute("SpeciesId") == species then
			return model
		end
	end
	return nil
end

-- Hiding the pet while a beast form stands in for it: LocalTransparencyModifier on the client only, never a rig edit.
-- PetController writes its body's modifier every frame (arrival fade), so a hidden pet is hidden again each frame
-- after it (S04/S07 pattern), and restored once when no cast hides it.
local hiddenModels = setmetatable({}, { __mode = "k" }) -- model -> parts list
local function setModelHidden(model, hidden)
	local parts = hiddenModels[model]
	if hidden then
		if not parts then
			parts = {}
			for _, d in model:GetDescendants() do
				if d:IsA("BasePart") then
					table.insert(parts, d)
				end
			end
			hiddenModels[model] = parts
		end
		for _, p in parts do
			p.LocalTransparencyModifier = 1
		end
	elseif parts then
		for _, p in parts do
			if p.Parent then
				p.LocalTransparencyModifier = 0
			end
		end
		hiddenModels[model] = nil
	end
end

local function performPets()
	local started = os.clock()
	local owner = {}
	local hide = {}
	for _, cast in casts do
		if cast.casterKind == "pet" and not cast.ended then
			local model = cast.model
			if not model or not model.Parent then
				model = companion(cast.userId, cast.speciesId)
				cast.model = model
			end
			if model then
				local current = owner[model]
				if not current or cast.k.windupAt > current.k.windupAt then
					owner[model] = cast
				end
				local t = clockOf(cast)
				if cast.hideFrom and t >= cast.hideFrom and t < (cast.hideTo or 0) then
					hide[model] = true
				end
			end
		end
	end
	local any = false
	for model, cast in owner do
		local deltas = performPet(cast, clockOf(cast))
		if next(deltas) then
			any = true
			repose(model, deltas)
		end
	end
	for model in hide do
		setModelHidden(model, true)
		stats.hiddenFrames += 1
	end
	for model in hiddenModels do
		if not hide[model] then
			setModelHidden(model, false)
		end
	end
	if any then
		local micros = (os.clock() - started) * 1e6
		stats.poseMicros += micros
		stats.poseFrames += 1
		stats.poseMaxMicros = math.max(stats.poseMaxMicros, micros)
	end
end

-- The cast socket: the pet's CastOrigin bone or the avatar's hand.
local function socketOf(cast)
	if cast.casterKind == "pet" then
		local model = cast.model or companion(cast.userId, cast.speciesId)
		cast.model = model
		if model then
			local rig = rigFor(model)
			local bone = rig and rig.kind == "bones" and rig.socket
			if bone then
				return bone.TransformedWorldCFrame.Position
			end
			local att = model:FindFirstChild("CastOrigin", true)
			if att and att:IsA("Attachment") then
				return att.WorldPosition
			end
			local ok, pivot = pcall(model.GetPivot, model)
			if ok then
				return pivot.Position + UP * 1.5
			end
		end
	else
		if PetController and PetController.GetSocket then
			local ok, s = pcall(PetController.GetSocket, cast.userId, "Hand", cast.speciesId)
			if ok and s then
				if typeof(s) == "Vector3" then
					return s
				elseif typeof(s) == "CFrame" then
					return s.Position
				elseif typeof(s) == "Instance" then
					if s:IsA("Attachment") then
						return s.WorldPosition
					elseif s:IsA("BasePart") then
						return s.Position
					elseif s:IsA("Bone") then
						return s.TransformedWorldCFrame.Position
					end
				end
			end
		end
		local owner = Players:GetPlayerByUserId(cast.userId)
		local hand = owner and owner.Character and (owner.Character:FindFirstChild("RightHand") or owner.Character:FindFirstChild("Right Arm"))
		if hand then
			return hand.Position
		end
	end
	return cast.casterFloor + UP * 2.5
end

-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Beast forms
-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- A form is a chain of rigid segments (own Parts) posed from the cast clock. Authored in studs at scale 1 in the form's
-- frame: origin on the floor under the body, facing -Z, +Y up, +X right. seg = { name, parent, joint = CFrame (in the
-- parent's joint frame; rest rotation included), centre = Vector3 (part centre from its own joint), size, shape,
-- role }. Roles colour the part: body jungle green studded brick, deep (belly and limbs), stripe rust, edge lime Neon
-- (lit edges), hot white-hot Neon (claws, horn, fangs, knuckles), tail rust and tail2 grey (the mongoose's own tail,
-- kept by every form), eye white-hot, horn ivory, mon/mon2 (the true mongoose's own grizzled grey and rust).
-- Each form's Model carries one Highlight with a dark moss outline (the brick world's dark outline shell, law 5).
local ROLE = {
	body = { ART.saturated, Enum.Material.Plastic, true },
	deep = { ART.deep, Enum.Material.Plastic, false },
	stripe = { ART.complement, Enum.Material.Plastic, false },
	edge = { ART.lime, Enum.Material.Neon, false },
	hot = { ART.core, Enum.Material.Neon, false },
	eye = { ART.core, Enum.Material.Neon, false },
	tail = { ART.complement, Enum.Material.Plastic, false },
	tail2 = { ART.grey, Enum.Material.Plastic, false },
	horn = { Color3.fromRGB(226, 196, 150), Enum.Material.SmoothPlastic, false },
	mon = { Color3.fromRGB(132, 124, 112), Enum.Material.Plastic, true },
	mon2 = { ART.complement, Enum.Material.Plastic, false },
}

local FORMS = {}

-- P01: no multi-part creature form (S20's gazelle construct). Avatar casts hold the star at the avatar's hand; the pet
-- performs on its own body. FORMS stays empty (Debug lists it).

-- Size in and out: 0 before `inAt`, outBack to 1 over `dur`, back down to 0 after `outAt`.
local function shiftScale(t, inAt, outAt, dur)
	if t < inAt then
		return 0
	end
	local up = outBack(lin(t, inAt, inAt + (dur or 0.12)))
	if outAt and t > outAt then
		up *= 1 - smooth(lin(t, outAt, outAt + (dur or 0.12)))
	end
	return math.max(0, up)
end

-- ── Soft helper sets (retrofit F1/F2), one per cast, created lazily and ended in endCast ─────────────────────────────
-- The cast's soft field (violet-black dust on the shared helper, neutral sheets tinted), or nil when the helper is
-- missing. Call it before the move adds any element: elements run last-added first, so its flush runs after every layer.
local function softField(cast)
	if cast.soft == nil then
		cast.soft = false
		if Soft and Soft.Ready and Soft.Ready() then
			local floorY = cast.floorY
			cast.soft = Soft.New({
				castId = cast.id,
				quality = qualityOf(cast),
				speciesId = KIT_ID,
				floorY = floorY,
				warning = function(pos)
					return law11Factor(pos, floorY)
				end,
				onError = function(err)
					warn("[P01] soft: " .. tostring(err))
				end,
			})
			table.insert(cast.elements, function(t)
				Soft.Flush(cast.soft, t)
				return t < cast.k.tailUntil + 0.1
			end)
		end
	end
	return cast.soft or nil
end

-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Shared pieces
-- ════════════════════════════════════════════════════════════════════════════════════════════════
local function look(pos, facing)
	return CFrame.lookAt(pos, pos + unitFlat(facing))
end

-- Turn a flat direction by `deg` toward its right (FootprintTokens.Turn convention).
local function turnFlat(d, deg)
	local a = rad(deg)
	return (d * math.cos(a) + right(d) * math.sin(a)).Unit
end

-- A pooled mesh in the species palette with the slate outline shell.
local function mesh(cast, name, color, material, size)
	return acquire(cast, name, { material = material or Enum.Material.Neon, color = color, transparency = 0, outline = true, outlineColor = ART.dark, size = size })
end

-- A pooled translucent haze (no outline): the deep palette haze behind a glowing water hero (law 5).
local function haze(cast, name, size)
	return acquire(cast, name, { material = Enum.Material.SmoothPlastic, color = ART.dark, transparency = 0.45, outline = false, size = size })
end

local function hide(h)
	if h and not h.released then
		h:PivotTo(PARK)
	end
end

local function partTimes(cast)
	local list = {}
	-- Studio (2 Dec): the payload's parts carry only `token`; each part's placed footprint is the kit footprint's
	-- `parts[index]` (MULTI) or the kit footprint itself (single shape), so attach it here.
	local kfp = cast.fp
	for _, p in cast.parts do
		if type(p.at) == "number" then
			if p.footprint == nil and type(kfp) == "table" then
				p.footprint = if kfp.kind == "multi" and kfp.parts then kfp.parts[p.index] else kfp
			end
			table.insert(list, p)
		end
	end
	table.sort(list, function(a, b)
		return a.at < b.at
	end)
	return list
end

-- An upright crescent arch across `facing` at `pos` (CrescentThick/Thin sized chord x thickness x height).
local function archFrame(pos, facing)
	return look(pos, facing) * CFrame.Angles(rad(90), 0, 0)
end

-- The avatar caster's live floor point (its root). nil for pet casts or a missing root.
local function liveCasterFloor(cast)
	if cast.casterKind == "pet" then
		return nil
	end
	local owner = Players:GetPlayerByUserId(cast.userId)
	local root = owner and owner.Character and owner.Character:FindFirstChild("HumanoidRootPart")
	if not root then
		return nil
	end
	return Vector3.new(root.Position.X, cast.floorY, root.Position.Z)
end

-- The caster's current floor point (pet: its model pivot; avatar: its root), or the acceptance floor.
local function casterNow(cast)
	local live = liveCasterFloor(cast)
	if live then
		return live
	end
	local model = cast.model
	if model and model.Parent then
		local ok, pivot = pcall(model.GetPivot, model)
		if ok then
			return Vector3.new(pivot.Position.X, cast.floorY, pivot.Position.Z)
		end
	end
	return cast.casterFloor
end

-- ── P01 helpers (after part 05: they use mesh and hide) ─────────────────────────────────────────────────────────────
-- Orbs (AbilitySoftOrb): the stars. One set per cast, white-orange body, white-hot core, the shared ChargeOrb glow
-- tinted white-orange (a species StarFlare glow once baked is a burst, not the orb's loop).
local function orbSet(cast)
	if cast.orbSet == nil then
		cast.orbSet = false
		if Orb and Orb.Ready and Orb.Ready() then
			local ok, set = pcall(Orb.New, {
				castId = cast.id, quality = qualityOf(cast), speciesId = KIT_ID, colour = ART.hot, core = ART.core,
				tint = { emissive = ART.orange, core = ART.core, dark = ART.dark },
				onError = function(err)
					warn("[P01] orb: " .. tostring(err))
				end,
			})
			if ok and set then
				cast.orbSet = set
			end
		end
	end
	return cast.orbSet or nil
end

-- Light lines (AbilitySoftLine on Energy/BeamStrip, straight, amp 0: L02's long light lines). Sets by colour key.
local LINE_COLOURS = {
	violet = { emissive = ART.saturated, core = ART.lime, dark = ART.dark },
	hot = { emissive = ART.orange, core = ART.core, dark = ART.deep },
	cream = { emissive = ART.complement, core = ART.core, dark = ART.deep },
}
local function lineSet(cast, key)
	cast.lineSets = cast.lineSets or {}
	local set = cast.lineSets[key]
	if set == nil then
		set = false
		if Line and Line.New then
			local floorY = cast.floorY
			local ok, s = pcall(Line.New, {
				castId = cast.id, quality = qualityOf(cast), speciesId = KIT_ID, floorY = floorY,
				library = "Energy", strip = "BeamStrip", colour = LINE_COLOURS[key] or LINE_COLOURS.hot,
				warning = function(pos)
					return law11Factor(pos, floorY)
				end,
				onError = function(err)
					warn("[P01] line: " .. tostring(err))
				end,
			})
			if ok and s then
				set = s
			end
		end
		cast.lineSets[key] = set
	end
	return set or nil
end

-- A straight light line (one body leg, no forks). Returns nil when the helper is missing.
local function lightLine(cast, key, width, body)
	local set = lineSet(cast, key)
	if not set then
		return nil
	end
	local ok, bolt = pcall(Line.Bolt, set, { width = width, body = body or width, forks = 0, reducedForks = 0, bodyLegs = 1 })
	if ok and bolt then
		stats.lines += 1
		return bolt
	end
	return nil
end

local function poseLine(bolt, a, b, alpha, width, body, extra)
	if not bolt then
		return
	end
	if alpha <= 0.01 or (b - a).Magnitude < 0.05 then
		pcall(Line.Hide, bolt)
		return
	end
	local o = { alpha = alpha, width = width, body = body or width, amp = 0, kink = 0, grow = 1, bow = 0 }
	if extra then
		for key, v in extra do
			o[key] = v
		end
	end
	pcall(Line.Pose, bolt, a, b, o)
end

-- Light panes (AbilitySoftPane): the F orbit wall and the Q nova front. Each fill joins the cast's handles so the
-- module's law 11 pass fades it (S26 pattern).
local function paneSet(cast)
	if cast.paneSet == nil then
		cast.paneSet = false
		if Pane and Pane.Ready and Pane.Ready() then
			local ok, set = pcall(Pane.New, {
				castId = cast.id, quality = qualityOf(cast), speciesId = KIT_ID, colour = ART.saturated, rim = ART.hot,
				edge = ART.lime, base = false,
				onError = function(err)
					warn("[P01] pane: " .. tostring(err))
				end,
			})
			if ok and set then
				cast.paneSet = set
			end
		end
	end
	return cast.paneSet or nil
end

local function lightPane(cast, colour, rim, shell, rimWidth)
	local set = paneSet(cast)
	if not set then
		return nil
	end
	local ok, pane = pcall(Pane.Add, set, { colour = colour, rim = rim, edge = false, base = false, shell = shell or 0.35, rimWidth = rimWidth or 1.1 })
	if ok and pane then
		stats.panes += 1
		if pane.fill then
			table.insert(cast.handles, pane.fill)
		end
		return pane
	end
	return nil
end

local function placePane(pane, base, normal, width, height, alpha)
	if not pane then
		return
	end
	if alpha <= 0.01 or height <= 0.05 then
		pcall(Pane.Hide, pane)
		return
	end
	pcall(Pane.Place, pane, base, normal, width, height, alpha, alpha, 0, 0)
end

-- ── The star (Decisions "Hook" and every move): an orb (white-orange body, white-hot core, glow) inside a spiked
-- StarBurst corona that faces the camera and turns, so it reads as a star, not a ball. ─────────────────────────────
local function newStar(cast, size, opts)
	opts = opts or {}
	local s = { size = size }
	local set = orbSet(cast)
	if set then
		local ok, orb = pcall(Orb.Add, set, { size = size, core = opts.core or 0.55, coreOff = 0.15, shell = opts.shell or 0,
			glow = if opts.glow == false then false else (opts.glow or 3.2), hero = opts.hero })
		if ok then
			s.orb = orb
		end
	end
	if opts.corona ~= false then
		s.corona = mesh(cast, "StarBurst", opts.coronaColour or ART.orange, Enum.Material.Neon, Vector3.new(1, 0.93, 0.12))
		-- the dark layer (Studio 10 Dec): a deep-violet corona behind, its spikes between the lit ones (not an outline)
		if opts.back ~= false then
			s.back = mesh(cast, "StarBurst", ART.deep, Enum.Material.Glass, Vector3.new(1, 0.93, 0.12))
		end
	end
	s.spin = (opts.spin or 1) * (if (stats.stars % 2) == 0 then 1 else -1)
	stats.stars += 1
	return s
end

-- Place a star: centre `pos`, diameter `d` (corona `ck` x d across), opacity `alpha` (law 11 applied here).
local function placeStar(cast, s, pos, d, alpha, t, ck)
	if not s then
		return
	end
	local a = alpha * law11Factor(pos - UP * (d * 0.5), cast.floorY)
	if a <= 0.01 or d <= 0.02 then
		if s.orb then
			pcall(Orb.Hide, s.orb)
		end
		hide(s.corona)
		hide(s.back)
		return
	end
	if s.orb then
		pcall(Orb.Place, s.orb, pos, d * 0.72, a, a)
	end
	if s.corona then
		local cam = cameraPos()
		local k = (ck or 1.7) * d
		s.corona:SetSize(Vector3.new(k, k * 0.93, math.max(0.1, k * 0.12)))
		s.corona:PivotTo(CFrame.lookAt(pos + (cam - pos).Unit * (d * 0.1), cam) * CFrame.Angles(0, 0, (t or 0) * 2.2 * s.spin))
		s.corona:SetTransparency(1 - a * 0.92)
		if s.back then
			local kb = k * 1.32
			s.back:SetSize(Vector3.new(kb, kb * 0.93, math.max(0.1, kb * 0.1)))
			s.back:PivotTo(CFrame.lookAt(pos - (cam - pos).Unit * (d * 0.25), cam) * CFrame.Angles(0, 0, math.pi / 8 - (t or 0) * 1.4 * s.spin))
			s.back:SetTransparency(1 - a * 0.8)
		end
	end
end

local function hideStar(s)
	if not s then
		return
	end
	if s.orb then
		pcall(Orb.Hide, s.orb)
	end
	hide(s.corona)
	hide(s.back)
end

-- ── Mass (the hook) ─────────────────────────────────────────────────────────────────────────────────────────────────
-- hook.charge.before is the star's mass at acceptance (0..5); the five sizes run 1.6 to 3.6 studs across. A full star
-- (hook.empowered) is spent by this cast: it draws the gravity well round the held star through the wind-up.
local function massOf(cast)
	local c = cast.charge
	local m = (type(c) == "table" and tonumber(c.before)) or 0
	if cast.empowered then
		m = 5
	end
	return math.clamp(m, 0, 5)
end

local function heldSize(cast)
	return 1.6 + 0.4 * massOf(cast)
end

-- The star held between the palms (pet: its socket; avatar: the hand) from the wind-up until `untilT`, with the
-- empowered gravity well. `grow` (optional) maps t -> extra diameter factor. Returns the star.
local function heldStar(cast, untilT, grow)
	local s = newStar(cast, 4, { glow = 3.0 })
	local base = heldSize(cast)
	local W = cast.k.windupAt
	element(cast, function(t)
		if t < W or t >= untilT then
			hideStar(s)
			return t < untilT
		end
		local src = socketOf(cast) + UP * 0.6 + cast.dir * 0.8
		local d = base * (0.6 + 0.4 * lin(t, W, W + 0.08)) * (if grow then grow(t) else 1)
		placeStar(cast, s, src, d, 1, t, 1.9)
		return true
	end)
	if cast.empowered then
		stats.empowered += 1
		-- the full star pulls before it hits: a gravity well loops round it through the wind-up, and four violet infall
		-- lines draw inward to it (the server Pull rides every damaging part of this cast)
		at(cast, W, function()
			speciesBurst(cast, "GravityWell", { at = function()
				return CFrame.new(socketOf(cast) + UP * 0.6)
			end, size = 24, loopFor = math.max(0.3, cast.k.contactAt - W), color = { emissive = ART.saturated, core = ART.core, dark = ART.dark } },
				{ "Energy", "ChargeOrb" })
		end)
		local fall = {}
		for i = 1, (if qualityOf(cast) == "Reduced" then 2 else 4) do
			fall[i] = lightLine(cast, "violet", 1.2, 0.7)
		end
		element(cast, function(t)
			local C = cast.k.contactAt
			local on = lin(t, W, W + 0.1) * (1 - lin(t, C - 0.05, C + 0.1))
			local src = socketOf(cast) + UP * 0.6
			for i, b in fall do
				local a = rad(i * 90 + t * 160)
				local r = 9 - 5 * ((t * 2.2 + i * 0.25) % 1)
				local p = src + Vector3.new(math.cos(a), 0.35 * math.sin(a * 2), math.sin(a)) * r
				poseLine(b, p, src + (p - src) * 0.25, on, 1.2, 0.7)
			end
			return t < C + 0.15
		end)
	end
	return s
end

-- A pool BeamCylinder (pivot at the base, length along +Y) from a to b, `w` wide (BeamCylinder draws about 1/1.33 of
-- its box width, so the box is w x 1.33).
local function lineCF(a, b)
	if (b - a).Magnitude < 1e-3 then
		return CFrame.new(a)
	end
	return CFrame.lookAt(a, b) * CFrame.Angles(-math.pi / 2, 0, 0)
end

local function placeRod(h, a, b, w, alpha)
	if not h then
		return
	end
	if alpha <= 0.01 or (b - a).Magnitude < 0.05 or w <= 0.02 then
		hide(h)
		return
	end
	h:SetSize(Vector3.new(w * 1.33, (b - a).Magnitude, w * 1.33))
	h:PivotTo(lineCF(a, b))
	h:SetTransparency(1 - alpha)
end

local function bezier(a, b, c, u)
	local v = 1 - u
	return a * (v * v) + b * (2 * v * u) + c * (u * u)
end

-- Camera guard (checklist 2): a hero near the follow camera fades to 0.15 instead of crossing it.
local function camClear(c, r)
	local cam = workspace.CurrentCamera
	if not cam then
		return 1
	end
	local d = (cam.CFrame.Position - c).Magnitude
	return 0.15 + 0.85 * math.clamp((d - r) / 6, 0, 1)
end

-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Moves (Decisions "Per move"). Every hero follows the cast clock and the server's part times.
-- ════════════════════════════════════════════════════════════════════════════════════════════════
local M = {}

local function flare(cast, pos, size)
	return speciesBurst(cast, "StarFlare", { at = pos, size = size, color = { emissive = ART.orange, core = ART.core, dark = ART.dark } },
		{ "Energy", "Starburst" })
end

local function nova(cast, pos, size)
	return speciesBurst(cast, "NovaBurst", { at = pos, size = size, color = { emissive = ART.orange, core = ART.core, dark = ART.dark } },
		{ "Impact", "ImpactFlash" })
end

local function groundRing(cast, pos, size)
	-- floor art in palette darks only (checklist 8, Studio 10 Dec): every caller's ring is the deep violet
	burst(cast, "Impact", "ShockRingGround", { at = pos, size = size, color = { emissive = ART.deep, dark = ART.dark } })
end

-- ── M1 Palm spark: three palm taps; sparks swell into stars 9 across and pop; the finisher's clapped flare 15 tall ──
M.M1 = function(cast)
	local k = cast.k
	local beat = cast.beat or 1
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local rgt = right(dir)
	local o = cast.casterFloor
	local reduced = qualityOf(cast) == "Reduced"
	local p1 = partTimes(cast)[1] or { at = C, endsAt = C }
	if beat == 1 or beat == 2 then
		heldStar(cast, R - 0.06)
		-- Beat 1 (right paw): a fan of sparks across the 120-degree fan, two ranks (12 and 18 out). Beat 2 (left paw): a
		-- line of sparks down the short lane, timed on the server sweep, with a white-orange trail line behind the front.
		local n = if beat == 1 then (if reduced then 3 else 5) else (if reduced then 3 else 4)
		local laneLen = (p1.footprint and p1.footprint.length) or 45
		local sparks = {}
		for i = 1, n do
			local target, land
			if beat == 1 then
				local a = -42 + 84 * (i - 0.5) / n
				target = o + turnFlat(dir, a) * (if i % 2 == 0 then 18 else 12) + UP * 5
				land = C - 0.04 + 0.012 * (i - 1)
			else
				local f = (i - 0.6) / n
				target = o + dir * (6 + (laneLen - 9) * f) + rgt * (if i % 2 == 0 then 2.5 else -2.5) + UP * 5
				land = C - 0.04 + ((p1.endsAt or C) - C) * f
			end
			sparks[i] = { star = newStar(cast, 9, { glow = if i <= 2 then 3.0 else false, hero = i == 1 }), target = target,
				land = land, pop = land + 0.14 + 0.02 * i }
		end
		element(cast, function(t)
			local src = socketOf(cast) + UP * 0.6
			for _, s in sparks do
				if t < R - 0.08 or t > s.pop + 0.08 then
					hideStar(s.star)
				else
					local u = smooth(lin(t, R - 0.08, s.land))
					local p = bezier(src, (src + s.target) * 0.5 + UP * 3, s.target, u)
					-- a spark in flight (1.4), swelling to 9 across on landing, then the pop: a flash up and gone
					local swell = outBack(lin(t, s.land, s.land + 0.1))
					local d = 1.4 + 7.6 * swell
					local pop = lin(t, s.pop, s.pop + 0.08)
					placeStar(cast, s.star, p, d * (1 + 0.35 * pop), 1 - pop, t, 1.85)
				end
			end
			return t < E
		end)
		if beat == 2 then
			local trail = lightLine(cast, "hot", 2.2, 1.4)
			element(cast, function(t)
				local u = lin(t, R - 0.06, (p1.endsAt or C) + 0.02)
				local fade = 1 - lin(t, C + 0.1, C + 0.3)
				local src = socketOf(cast) + UP * 0.6
				local tip = o + dir * (6 + (laneLen - 9) * u) + UP * 5
				poseLine(trail, src:Lerp(tip, 0.35 * lin(t, C, C + 0.3)), tip, (if t >= R - 0.06 then 0.9 else 0) * fade, 2.2, 1.4)
				return t < E
			end)
		end
		for i, s in sparks do
			at(cast, s.pop, function()
				if not reduced or i <= 2 then
					flare(cast, s.target, 16)
				end
			end)
		end
		return
	end
	-- Finisher (NOVA, F-S swept): the paws clap and the star between them flares to 15 tall (a star 8.8 across inside a
	-- corona 15 tall, centre 8 up and 4 ahead); a fan front of violet light panes with white-orange rims races out across
	-- the 120-degree fan on the server sweep, and the star pops.
	heldStar(cast, R - 0.03)
	local big = newStar(cast, 10.5, { glow = 3.4, hero = true })
	local F0 = o + dir * 4 + UP * 8
	element(cast, function(t)
		if t < R - 0.03 or t > C + 0.42 then
			hideStar(big)
			return t < E
		end
		local d = heldSize(cast) + (10.5 - heldSize(cast)) * outBack(lin(t, R - 0.03, R + 0.07))
		local pop = lin(t, C + 0.3, C + 0.42)
		local src = socketOf(cast) + UP * 0.6
		placeStar(cast, big, src:Lerp(F0, smooth(lin(t, R - 0.03, R + 0.05))), d * (1 + 0.3 * pop), 1 - pop, t, 1.72)
		return true
	end)
	local radius = (p1.footprint and p1.footprint.radius) or 25.2
	local np = if reduced then 3 else 5
	local panes = {}
	for i = 1, np do
		panes[i] = lightPane(cast, ART.saturated, ART.hot, 0.4, 1.2)
	end
	element(cast, function(t)
		local u = lin(t, p1.at - 0.03, (p1.endsAt or (p1.at + 0.2)) + 0.02)
		local fade = 1 - lin(t, E - 0.25, E)
		local on = if t >= p1.at - 0.03 then 1 else 0
		local r = 3 + (radius * 0.97 - 3) * smooth(u)
		local h = 6.5 - 3 * u
		for i, pane in panes do
			local a = -50 + 100 * (i - 0.5) / np
			local d = turnFlat(dir, a)
			placePane(pane, o + d * r, d, 2 * r * math.sin(rad(50 / np)) * 1.08, h, on * fade * 0.95)
		end
		return t < E
	end)
	at(cast, R, function()
		flare(cast, F0, 22)
	end)
	at(cast, C + 0.3, function()
		flare(cast, F0, 26)
		groundRing(cast, o + dir * 6, radius * 1.2)
	end)
end

-- ── E Quasar Core: the star cupped, flattened into a spinning disc; twin jets down the lane and up into the sky ────────
M.E = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local rgt = right(dir)
	local o = cast.casterFloor
	local reduced = qualityOf(cast) == "Reduced"
	local parts = partTimes(cast)
	local p1 = parts[1] or { at = C, endsAt = C + 0.2, footprint = cast.fp }
	local p2 = parts[2] or { at = C + 0.7 }
	local fp1 = p1.footprint or {}
	local laneLen = fp1.length or 80.75
	local laneO = fp1.origin and Vector3.new(fp1.origin.X, cast.floorY, fp1.origin.Z) or o
	-- the disc: right of the caster and low (Studio 10 Dec: at 10 up on the centre line the lane jet hid behind it)
	local D0 = o + dir * 8 + rgt * 12 + UP * 8
	local laneDir = if typeof(fp1.direction) == "Vector3" then unitFlat(fp1.direction) else dir
	local FAR = laneO + laneDir * laneLen + UP * 2.5
	local die0, die1 = p2.at + 0.05, p2.at + 0.25 -- jets die; the disc spins on for a second
	local spinEnd = die1 + 1.0
	-- the star: cupped at the paws, carried up to the disc point, brightening to white, then flattened into the disc
	heldStar(cast, W + 0.12)
	local core = newStar(cast, 6, { glow = 3.4, hero = true, coronaColour = ART.core })
	element(cast, function(t)
		if t < W + 0.12 or t > E then
			hideStar(core)
			return t < E
		end
		local src = socketOf(cast) + UP * 0.6
		local u = smooth(lin(t, W + 0.12, R - 0.2))
		local d = (heldSize(cast) + (6 - heldSize(cast)) * u) * (1 - 0.3 * lin(t, R - 0.2, R)) * (1 + 0.12 * math.sin(t * 30) * lin(t, C, C + 0.1))
		local fade = 1 - lin(t, spinEnd, E)
		placeStar(cast, core, src:Lerp(D0, u), d, fade, t, 1.4)
		return true
	end)
	-- the accretion disc: two counter-spinning SpiralDiscs (white-orange inner, orange outer) tilted 45 deg between the
	-- two jets' axes, so the follow camera sees an open ellipse
	local n = ((FAR - D0).Unit + UP).Unit
	local xv = (rgt - n * rgt:Dot(n)).Unit
	local discFrame = CFrame.fromMatrix(D0, xv, n)
	local inner = mesh(cast, "SpiralDisc", ART.hot, Enum.Material.Neon, Vector3.new(14, 0.6, 14))
	local outer = mesh(cast, "SpiralDisc", ART.orange, Enum.Material.Neon, Vector3.new(18, 0.6, 18))
	element(cast, function(t)
		local grow = outBack(lin(t, R - 0.2, R + 0.02))
		local fade = 1 - lin(t, spinEnd, E - 0.05)
		if grow <= 0.02 or fade <= 0.01 then
			hide(inner)
			hide(outer)
			return t < E
		end
		local spin = (t - R) * (if t < die1 then 9 else 9 - 4 * lin(t, die1, spinEnd))
		for i, h in { inner, outer } do
			if h then
				local d = (if i == 1 then 14 else 19) * grow
				h:SetSize(Vector3.new(d, d * 0.045, d))
				h:PivotTo(discFrame * CFrame.Angles(0, if i == 1 then spin else -0.6 * spin, 0))
				h:SetTransparency(1 - fade * (if i == 1 then 1 else 0.85))
			end
		end
		return true
	end)
	-- the jets: a white-hot core, a white-orange body 14 wide and a violet sheath 22 wide down the lane (the lane is
	-- 22.1 wide: the sheath is the drawn edge); the sky jet 75 tall. Each grows from the disc on the server sweep and dies
	-- from the source outward.
	local jets = {}
	local spec = {
		{ to = FAR, w = { 4.5, 14, 22 } },
		{ to = D0 + (UP * math.cos(rad(25)) + rgt * math.sin(rad(25))) * 75, w = { 3.5, 8, 15 } },
	}
	local cols = { ART.core, ART.orange, ART.saturated }
	local alphas = { 1, 0.6, 0.5 } -- the body lets the white-hot core read through it
	for j, s in spec do
		jets[j] = {}
		for l = 1, 3 do
			jets[j][l] = mesh(cast, "BeamCylinder", cols[l], Enum.Material.Neon, Vector3.new(1, 1, 1))
		end
	end
	element(cast, function(t)
		local wobble = 1 + 0.07 * math.sin(t * 55)
		for j, s in spec do
			local from = D0 + (s.to - D0).Unit * 2.5
			local grow = if j == 1 then smooth(lin(t, p1.at - 0.03, (p1.endsAt or (p1.at + 0.2)) + 0.01)) else smooth(lin(t, p1.at - 0.03, p1.at + 0.1))
			local cut = smooth(lin(t, die0, die1))
			local a = from:Lerp(s.to, cut)
			local b = from:Lerp(s.to, grow)
			for l, h in jets[j] do
				local on = (if t >= p1.at - 0.03 then 1 else 0) * (1 - lin(t, die1 - 0.05, die1 + 0.05))
				-- the lane jet's violet sheath (the drawn lane edge) starts where the jet has entered the lane (drawn-edge law)
				local a2 = if j == 1 and l == 3 then a:Lerp(s.to, math.max(0, 0.3 - cut)) else a
				placeRod(h, a2, b, s.w[l] * wobble * (1 - 0.5 * cut), on * alphas[l])
			end
		end
		return t < E
	end)
	-- Niagara: the disc ignition flare (source), the jet streams riding both jets (path), the lane-end flare and ring
	-- (contact), the push nova at the lane end (part 2) and dust down the lane (decay).
	at(cast, R - 0.18, function()
		flare(cast, D0, 26)
	end)
	at(cast, p1.at, function()
		local pts = if reduced then { 0.45 } else { 0.25, 0.55, 0.85 }
		for _, f in pts do
			speciesBurst(cast, "JetStream", { at = D0:Lerp(FAR, f), size = 30, loopFor = math.max(0.3, die1 - p1.at),
				color = { emissive = ART.orange, core = ART.core, dark = ART.dark } }, { "Energy", "Starburst" })
		end
		if not reduced then
			for _, h in { 22, 46 } do
				speciesBurst(cast, "JetStream", { at = D0 + (UP * math.cos(rad(25)) + rgt * math.sin(rad(25))) * h, size = 26, loopFor = math.max(0.3, die1 - p1.at),
					color = { emissive = ART.saturated, core = ART.core, dark = ART.dark } }, { "Energy", "Starburst" })
			end
		end
	end)
	at(cast, (p1.endsAt or (p1.at + 0.2)), function()
		flare(cast, FAR, 32)
		groundRing(cast, FAR - UP * 3, 30)
		burst(cast, "Impact", "ImpactFlash", { at = FAR, size = 20, color = { emissive = ART.core } })
	end)
	at(cast, p2.at, function()
		nova(cast, FAR, 40)
		burst(cast, "Impact", "DustSkirt", { at = laneO + dir * (laneLen * 0.6), size = 46, color = { dark = ART.dark, emissive = ART.grey } })
	end)
end

-- ── F Tail orbit: the ringed tail sweeps; a star swings round a 22-stud orbit trailing a violet arc 14 tall ─────────
M.F = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local o = cast.casterFloor
	local reduced = qualityOf(cast) == "Reduced"
	local centre = (cast.fp and cast.fp.origin) or (o + dir * 4)
	centre = Vector3.new(centre.X, cast.floorY, centre.Z)
	local radius = (cast.fp and cast.fp.radius) or 22
	local H = 14
	local a0, a1 = R - 0.32, C -- one revolution, clockwise from the front, complete at the first damaging frame
	local back = C + 0.38
	heldStar(cast, a0)
	local star = newStar(cast, 4.5, { glow = 3.4, hero = true })
	local function angleAt(t)
		return 360 * smooth(lin(t, a0, a1))
	end
	local function orbitPos(deg)
		return centre + turnFlat(dir, deg) * radius + UP * (H * 0.5)
	end
	element(cast, function(t)
		if t < a0 or t > back then
			hideStar(star)
			return t < E
		end
		local src = socketOf(cast) + UP * 0.6
		local p
		if t < a0 + 0.06 then
			p = src:Lerp(orbitPos(0), smooth(lin(t, a0, a0 + 0.06)))
		elseif t < a1 then
			p = orbitPos(angleAt(t))
		else
			p = bezier(orbitPos(360), (orbitPos(360) + src) * 0.5 + UP * 4, src, smooth(lin(t, a1, back)))
		end
		placeStar(cast, star, p, 4.5 * (1 - 0.6 * lin(t, back - 0.12, back)), 1, t, 1.8)
		return true
	end)
	-- The arc (Rework 10 Dec, lead return 1: the cream posts read as a white picket fence): N dark cosmic-violet light
	-- panes with star-gold top rims rise behind the star to 14 tall, and at each seam a hexagonal crystal bar (SpikeSingle):
	-- a deep-violet Neon body with a star-gold edge (the pool's inverted-hull outline) and a thin white-orange lit core
	-- on its camera face. The near arc (75 deg either side of the camera side) stays a low curb, so nothing 14 tall
	-- stands between the camera and the caster; anything near the camera fades (camClear).
	local N = if reduced then 8 else 16
	local panes, bars, cores = {}, {}, {}
	for i = 1, N do
		panes[i] = lightPane(cast, ART.dark, ART.gold, 0.35, 1.3)
		bars[i] = acquire(cast, "SpikeSingle", { material = Enum.Material.Neon, color = ART.deep, transparency = 0, outline = true,
			outlineColor = ART.gold, size = Vector3.new(1.8, 14, 2) })
		cores[i] = mesh(cast, "BeamCylinder", ART.hot, Enum.Material.Neon, Vector3.new(0.4, 1, 0.4))
	end
	local chord = 2 * radius * math.sin(math.pi / N) * 1.06
	local function nearCam(d, toCam)
		return d:Dot(toCam) > math.cos(rad(75))
	end
	element(cast, function(t)
		local cam = cameraPos()
		local toCam = unitFlat(cam - centre)
		local sink = smooth(lin(t, C + 0.4, E - 0.15))
		local fade = 1 - lin(t, E - 0.3, E)
		local lead = angleAt(t)
		for i = 1, N do
			local deg = (i - 0.5) * 360 / N
			local d = turnFlat(dir, deg)
			local rise = outBack(lin(t, a0 + (a1 - a0) * (deg / 360) - 0.02, a0 + (a1 - a0) * (deg / 360) + 0.08))
			if lead < deg - 2 and t < a1 then
				rise = 0
			end
			local near = nearCam(d, toCam)
			local h = (if near then 3.5 else H) * rise * (1 - 0.8 * sink)
			local base = centre + d * radius
			local a = fade * camClear(base + UP * (h * 0.5), 7) * (if near then 0.55 else 1)
			-- Studio 3 (11 Dec): the near arc keeps only its short bars; its panes filled the frame's lower corners pale gold
			placePane(panes[i], base, d, chord, h, if near then 0 else a * 0.75)
			local sd = turnFlat(dir, i * 360 / N)
			local seam = centre + sd * radius
			local bh = h * 1.06
			if bars[i] then
				if a <= 0.01 or bh <= 0.1 then
					hide(bars[i])
				else
					bars[i]:SetSize(Vector3.new(1.8, bh, 2))
					bars[i]:PivotTo(CFrame.lookAt(seam, seam - sd) * CFrame.Angles(0, rad(30), 0))
					bars[i]:SetTransparency(1 - a)
				end
			end
			-- the lit core: a thin white-orange seam on the bar's camera face, from 10% to 80% of its height
			local face = seam + unitFlat(cam - seam) * 0.75
			placeRod(cores[i], face + UP * (bh * 0.1), face + UP * (bh * 0.8), 0.35, a * 0.95)
		end
		return t < E
	end)
	-- Cosmic gravity carries the hold: violet and white-orange infall lines stream from the far wall's top down toward the
	-- star's orbit centre, and small star sparks spiral inward inside the wall and are swallowed (far side only: nothing
	-- crosses between the camera and the caster).
	local nIn = if reduced then 4 else 8
	local infall = {}
	for i = 1, nIn do
		infall[i] = lightLine(cast, if i % 2 == 0 then "hot" else "violet", 1.4, 0.9)
	end
	local nSp = if reduced then 3 else 6
	local sparks = {}
	for i = 1, nSp do
		sparks[i] = newStar(cast, 1.8, { glow = if i == 1 then 2.4 else false, back = false })
	end
	element(cast, function(t)
		local cam = cameraPos()
		local away = -unitFlat(cam - centre)
		local on = lin(t, C - 0.12, C) * (1 - lin(t, E - 0.45, E - 0.15))
		local pull = centre + UP * 5
		for i, b in infall do
			local deg = -70 + 140 * (i - 0.5) / nIn
			local d = turnFlat(away, deg)
			local f = (t * 1.6 + i * 0.31) % 1
			local top = centre + d * (radius * 0.95) + UP * (H * 0.95)
			local head = top:Lerp(pull, 0.25 + 0.6 * f)
			poseLine(b, top:Lerp(pull, 0.6 * f), head, on * (1 - f) * 0.9, 1.4, 0.9, { bow = if i % 2 == 0 then 0.1 else -0.1 })
		end
		for i, s in sparks do
			local u = (t * 0.9 + i / nSp) % 1
			local ang = -80 + 160 * ((i - 0.5) / nSp) + 140 * u
			local r = radius * 0.85 * (1 - u)
			local p = centre + turnFlat(away, ang) * r + UP * (2 + 8 * (i % 3) / 2 + 3 * u)
			if on <= 0.01 then
				hideStar(s)
			else
				placeStar(cast, s, p, 1.8 * (1 - 0.6 * u), on * camClear(p, 5), t, 2.0)
			end
		end
		return t < E
	end)
	-- Niagara: the star's launch flare (source), the flare at the closing of the orbit (contact), the ground ring round
	-- the orbit, the return flare at the paws (decay).
	at(cast, a0 + 0.06, function()
		flare(cast, orbitPos(0), 14)
	end)
	at(cast, C, function()
		flare(cast, orbitPos(360), 20)
		-- (Studio 10 Dec: no ground ring here; the flipbook ring read as a bright magenta floor disc inside the wall)
	end)
	at(cast, back - 0.05, function()
		flare(cast, socketOf(cast) + UP * 0.6, 10)
	end)
end

-- ── R Binary crossing: two stars set either side of the pack spiral together (Pull) and merge in a light pillar ──────
M.R = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local rgt = right(dir)
	local reduced = qualityOf(cast) == "Reduced"
	local parts = partTimes(cast)
	local p1 = parts[1] or { at = C, footprint = cast.fp }
	local p2 = parts[2] or { at = C + 0.55 }
	local T = (p1.footprint and p1.footprint.origin) or (cast.casterFloor + dir * 30)
	T = Vector3.new(T.X, cast.floorY, T.Z)
	local radius = (p1.footprint and p1.footprint.radius) or 16
	local MRG = p2.at
	local set0 = R - 0.12
	heldStar(cast, W + 0.1)
	local stars = { newStar(cast, 9, { glow = 3.4, hero = true }), newStar(cast, 9, { glow = 3.4, hero = true }) }
	-- binary state at t: positions of both stars (side-on to the camera when set: either side of the pack)
	local function pairAt(t, i)
		local sgn = if i == 1 then 1 else -1
		if t < set0 then
			local src = socketOf(cast) + UP * 0.6
			local u = smooth(lin(t, W + 0.1, set0))
			local spot = T + rgt * (16 * sgn) + UP * 16
			return bezier(src, (src + spot) * 0.5 + UP * 8 + rgt * (6 * sgn), spot, u), 2 + 7 * u
		end
		local u = lin(t, set0, MRG)
		local sep = 16 * (1 - u * u)
		local phi = rad(540 * u ^ 1.6)
		local axis = rgt * math.cos(phi) + dir * math.sin(phi)
		return T + UP * (16 - 6 * u) + axis * (sep * sgn), 9 - 2 * u
	end
	element(cast, function(t)
		for i, s in stars do
			if t < W + 0.1 or t >= MRG then
				hideStar(s)
			else
				local p, d = pairAt(t, i)
				placeStar(cast, s, p, d, 1, t, 1.7)
			end
		end
		return t < E
	end)
	-- the tidal bridge (white-orange) between the two stars, and each star's violet trail
	local bridge = lightLine(cast, "hot", 2.4, 1.6)
	local trails = { lightLine(cast, "violet", 2.0, 1.4), lightLine(cast, "violet", 2.0, 1.4) }
	element(cast, function(t)
		local on = (if t >= set0 and t < MRG then 1 else 0)
		local a, b = pairAt(math.max(t, set0), 1), pairAt(math.max(t, set0), 2)
		poseLine(bridge, a, b, on * 0.9, 2.4, 1.6, { bow = 0.12 })
		for i, tr in trails do
			local p = pairAt(math.max(t, set0), i)
			local q = pairAt(math.max(set0, t - 0.14), i)
			poseLine(tr, q, p, on * 0.85, 2.0, 1.4)
		end
		return t < E
	end)
	-- the pull: inward violet streaks along the floor toward the centre while the pair falls together
	local streaks = {}
	for i = 1, (if reduced then 3 else 6) do
		streaks[i] = lightLine(cast, "violet", 1.4, 0.9)
	end
	element(cast, function(t)
		local on = lin(t, p1.at - 0.05, p1.at + 0.05) * (1 - lin(t, MRG - 0.1, MRG))
		for i, b in streaks do
			local d = turnFlat(dir, i * 360 / #streaks + 20)
			local f = (t * 1.8 + i * 0.37) % 1
			local r0 = radius * (1 - 0.7 * f)
			poseLine(b, T + d * r0 + UP * 0.6, T + d * (r0 * 0.55) + UP * 0.6, on * (1 - f) * 0.9, 1.4, 0.9)
		end
		return t < E
	end)
	-- the merge: one star flares and a light pillar 26 tall shoots up through it (core, white-orange body, violet sheath)
	local merged = newStar(cast, 12, { glow = 3.6, hero = true })
	local pillar = {
		mesh(cast, "BeamCylinder", ART.core, Enum.Material.Neon, Vector3.new(1, 1, 1)),
		mesh(cast, "BeamCylinder", ART.hot, Enum.Material.Neon, Vector3.new(1, 1, 1)),
		mesh(cast, "BeamCylinder", ART.saturated, Enum.Material.Neon, Vector3.new(1, 1, 1)),
	}
	local widths, alphas = { 3, 7, 12 }, { 1, 0.6, 0.4 }
	element(cast, function(t)
		local m = T + UP * 10
		if t >= MRG - 0.02 and t < E then
			local d = 12 * (outBack(lin(t, MRG - 0.02, MRG + 0.08))) * (1 - lin(t, MRG + 0.35, MRG + 0.6))
			placeStar(cast, merged, m, d, 1, t, 1.9)
		else
			hideStar(merged)
		end
		local rise = smooth(lin(t, MRG - 0.02, MRG + 0.08))
		local thin = lin(t, MRG + 0.3, MRG + 0.75)
		for l, h in pillar do
			placeRod(h, T, T + UP * (26 * rise + 4 * thin), widths[l] * (1 - 0.7 * thin), (if t >= MRG - 0.02 then 1 else 0) * alphas[l] * (1 - thin))
		end
		return t < E
	end)
	at(cast, set0, function()
		for i = 1, 2 do
			flare(cast, (pairAt(set0, i)), 16)
		end
	end)
	at(cast, p1.at, function()
		speciesBurst(cast, "GravityWell", { at = T + UP * 12, size = 40, loopFor = math.max(0.3, MRG - p1.at),
			color = { emissive = ART.saturated, core = ART.core, dark = ART.dark } }, { "Impact", "DustSkirt" })
	end)
	at(cast, MRG, function()
		nova(cast, T + UP * 10, 44)
		flare(cast, T + UP * 10, 34)
		groundRing(cast, T, radius * 2.3)
		burst(cast, "Impact", "ImpactFlash", { at = T + UP * 4, size = 22, color = { emissive = ART.core } })
	end)
end

-- ── Q Event horizon: the star thrown up 40 studs collapses to a violet-black sphere 20 across in a white-orange photon
-- ring and accretion disc; the sky warps violet toward it; the field spirals up into it; a silent beat; the nova ──────
-- Colossus framing (Decisions): the singularity stands over the footprint centre, 60 ahead (the D-XL centre), its
-- centre 20 up (sphere 10 to 30, photon ring 27 across, top 33.5): at the gate camera (82.7 studs back horizontally,
-- 13 up) the whole sphere, ring and disc sit inside the default frame (top at about 13.6 deg, frame top 14.4). The
-- climb's apex (40 up, 24 ahead) leaves the frame top for a moment (G17). Identity beat for the picker: the black
-- sphere inside the bright ring and disc with the debris spiralling up into it (C to C+0.9).
M.Q = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local rgt = right(dir)
	local o = cast.casterFloor
	local reduced = qualityOf(cast) == "Reduced"
	local parts = partTimes(cast)
	local lock = parts[1] or { at = C, footprint = cast.fp }
	local pull2 = parts[2] or { at = C + 0.6 }
	local burstP = parts[3] or { at = C + 1.5, endsAt = C + 1.85 }
	local Cq = (lock.footprint and lock.footprint.origin) or (o + dir * 40)
	Cq = Vector3.new(Cq.X, cast.floorY, Cq.Z)
	local fieldR = (lock.footprint and lock.footprint.radius) or 40
	-- Rework 10 Dec (lead return 2): the station stands on the damage footprint centre (the kit's D-XL centre moved
	-- from 60 to 40 ahead), 14 up; the sphere is born 26 across and swells to 30 as it swallows the field, inside a
	-- gold-orange photon ring 2.3x and a wide accretion disc, so the hole fills the Q slot at the follow camera.
	local S = Cq + UP * 10 -- Studio 3 (11 Dec): 14 -> 10 so the photon ring top sits in the frame
	local APEX = o + dir * 20 + rgt * 3 + UP * 40
	local N0 = burstP.at
	local hush0 = pull2.at + 0.3
	local throwAt, arrive = W + 0.5, R - 0.4
	local soft = softField(cast)

	-- Sky (Tier 4): violet warp over this client through the climb and the hold, darkest in the silent beat, a warm
	-- flash at the nova, restored by the end (SkySetPiece, one per client).
	local piece
	pcall(function()
		piece = SkySetPiece.Push(KIT_ID)
	end)
	cast.sky = piece
	element(cast, function(t)
		if not piece then
			return false
		end
		local w = smooth(lin(t, W + 0.4, R)) * (1 - smooth(lin(t, N0 + 0.1, E - 0.2)))
		local hush = smooth(lin(t, hush0, hush0 + 0.1)) * (1 - lin(t, N0 - 0.02, N0))
		local warm = spike(t, N0, 0.04, 0.5)
		local baseB = piece:Base("Lighting", "Brightness") or 2
		local tint = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(236, 226, 255), w * (1 + 0.15 * hush)):Lerp(Color3.fromRGB(255, 228, 196), warm)
		local props = {
			Lighting = { Brightness = baseB * (1 - 0.32 * w - 0.12 * hush + 0.2 * warm) },
			ColorCorrection = { Contrast = 0.12 * w, Saturation = -0.15 * w * (1 - warm), TintColor = tint },
		}
		local hazeB = piece:Base("Atmosphere", "Haze")
		if hazeB then
			props.Atmosphere = { Haze = hazeB + 0.6 * w, Color = Color3.fromRGB(150, 120, 190):Lerp(Color3.fromRGB(92, 52, 150), w),
				Decay = Color3.fromRGB(60, 30, 100) }
		end
		piece:Set(props)
		if t >= E then
			piece:Pop()
			return false
		end
		return true
	end)

	-- The star: lifted over the head in the paws, let go at throwAt, rising 40 studs (apex 24 ahead) and swelling as it
	-- falls in toward its station, white-hot by the collapse, then it implodes into the sphere.
	heldStar(cast, throwAt, function(t)
		return 1 + 1.2 * lin(t, W, throwAt)
	end)
	local star = newStar(cast, 18, { glow = 3.4, hero = true })
	local function starAt(t)
		local src = socketOf(cast) + UP * 0.6
		local u = smooth(lin(t, throwAt, arrive))
		return bezier(src + UP * 2, APEX, S, u)
	end
	element(cast, function(t)
		if t < throwAt or t > R then
			hideStar(star)
			return t < E
		end
		local d = 3.6 + 14.4 * lin(t, throwAt, arrive)
		d *= 1 - 0.85 * smooth(lin(t, R - 0.12, R))
		placeStar(cast, star, starAt(t), d, 1, t, 1.6)
		return true
	end)
	local riseTrail = lightLine(cast, "hot", 2.6, 1.6)
	element(cast, function(t)
		local on = (if t >= throwAt and t < arrive + 0.15 then 1 else 0) * (1 - lin(t, arrive, arrive + 0.15))
		poseLine(riseTrail, starAt(math.max(throwAt, t - 0.18)), starAt(t), on * 0.85, 2.6, 1.6)
		return t < E
	end)

	-- The singularity: a violet-black sphere 20 across (the palette's darkest value, opaque) that breathes in during the
	-- silent beat, inside a white-orange photon ring (LensRing facing the camera, 27 across) with a white-hot inner ring
	-- hugging the edge, and the accretion disc (two counter-spinning SpiralDiscs, 46 and 34 across) tilted 20 deg toward
	-- the camera so it reads as a band crossing the sphere.
	-- Rework 10 Dec: the photon ring is gold-orange; white-hot only as the thin hug edge just outside the sphere.
	local sphere = mesh(cast, "SphereShell", ART.hole, Enum.Material.Neon, Vector3.new(26, 26, 26))
	local ring = mesh(cast, "LensRing", ART.gold, Enum.Material.Neon, Vector3.new(60, 60, 7))
	local hug = mesh(cast, "LensRing", ART.core, Enum.Material.Neon, Vector3.new(28, 28, 3))
	local discOut = mesh(cast, "SpiralDisc", ART.orange, Enum.Material.Neon, Vector3.new(130, 2, 60))
	local discIn = mesh(cast, "SpiralDisc", ART.gold, Enum.Material.Neon, Vector3.new(90, 1.5, 44))
	local born = R - 0.06
	element(cast, function(t)
		local grow = outBack(lin(t, born, born + 0.16))
		local hush = smooth(lin(t, hush0, hush0 + 0.15)) * (1 - lin(t, N0 - 0.04, N0))
		local blast = lin(t, N0, N0 + 0.35) -- Studio 10 Dec: the rings and discs go quickly; the nova star and front carry the burst
		local sd = 26 + 4 * smooth(lin(t, C, hush0)) -- the sphere swells as it swallows (26 at its birth, 30 by the hush)
		local cam = cameraPos()
		local toCam = (cam - S).Unit
		if t < born or t > E then
			for _, h in { sphere, ring, hug, discOut, discIn } do
				hide(h)
			end
			return t < E
		end
		-- the sphere: gone at the nova (the white star takes its place)
		if sphere then
			if t >= N0 then
				hide(sphere)
			else
				local d = sd * grow * (1 - 0.12 * hush)
				sphere:SetSize(Vector3.new(d, d, d))
				sphere:PivotTo(CFrame.new(S))
				sphere:SetTransparency(0)
			end
		end
		-- the rings: bright through the hold, dimmed in the silence, flung out and fading at the nova
		local ringA = (1 - 0.4 * hush) * (1 - blast)
		for i, h in { ring, hug } do
			if h then
				local d = sd * (if i == 1 then 2.3 else 1.09) * grow * (1 - 0.1 * hush) * (1 + (if i == 1 then 0.5 else 0.3) * smooth(blast))
				h:SetSize(Vector3.new(d, d, d * 0.12))
				local fw = S - toCam * (if i == 1 then 3 else 1) -- behind the sphere's centre: the lens shows as a ring round it
				h:PivotTo(CFrame.lookAt(fw, fw + toCam) * CFrame.Angles(0, 0, t * (if i == 1 then 0.5 else -0.8)))
				h:SetTransparency(1 - ringA * (if i == 1 then 1 else 0.9))
			end
		end
		local nrm = (UP * math.cos(rad(12)) - dir * math.sin(rad(12))).Unit -- Studio 3: 12 deg (station 10 up), near edge about 2 up
		local frame = CFrame.fromMatrix(S, rgt, nrm)
		-- Studio 3 (11 Dec): the oval no longer turns through a full spin (its long axis swung toward the camera and the
		-- held frame caught it skewed); it rocks +-10 deg so the long axis stays across the frame
		local spin = rad(10) * math.sin((t - born) * (if t < hush0 then 1.7 else 0.6))
		for i, h in { discOut, discIn } do
			if h then
				-- an oval disc: wide across the frame (6.6x / 4.6x the sphere), shallow toward the camera (2.6x / 2.0x) so its
				-- near edge stays ahead of the caster; it widens only 15% at the nova
				local g = grow * (1 + 0.15 * smooth(blast))
				local dx, dz = sd * (if i == 1 then 6.6 else 4.6) * g, sd * (if i == 1 then 2.6 else 2.0) * g
				h:SetSize(Vector3.new(dx, 1.2, dz))
				h:PivotTo(frame * CFrame.Angles(0, if i == 1 then spin else -1.4 * spin, 0))
				h:SetTransparency(1 - (1 - 0.35 * hush) * (1 - blast) * (if i == 1 then 0.9 else 1))
			end
		end
		return true
	end)

	-- The sky warps toward it: light lines streaming in from the sky round the singularity (cream and violet, bowed so
	-- they swirl), converging on the photon ring through the climb and hold; at the nova they shoot back out.
	local nw = if reduced then 4 else 10
	local warps = {}
	local rng = rngFor(cast, 51)
	for i = 1, nw do
		local phi = rad(-25 + 230 * (i - 0.5) / nw + rng:NextNumber(-6, 6))
		local w = rgt * math.cos(phi) + UP * math.sin(phi)
		warps[i] = { line = lightLine(cast, if i % 2 == 0 then "violet" else "cream", 2.2, 1.4), w = w,
			L = rng:NextNumber(70, 105), bow = (if i % 2 == 0 then 0.14 else -0.14), lag = rng:NextNumber(0, 0.25) }
	end
	element(cast, function(t)
		for _, wp in warps do
			local outer = S + wp.w * wp.L + dir * 8
			local inner = S + wp.w * 30
			if t < N0 then
				local g = smooth(lin(t, R - 0.35 + wp.lag, R + 0.3 + wp.lag))
				local hush = lin(t, hush0, hush0 + 0.15)
				local a = 0.85 * lin(t, R - 0.35 + wp.lag, R - 0.2 + wp.lag) * (1 - 0.45 * hush)
				local head = outer:Lerp(inner, g)
				poseLine(wp.line, outer:Lerp(head, 0.15 * g), head, a, 2.2, 1.4, { bow = wp.bow })
			else
				local g = smooth(lin(t, N0, N0 + 0.4))
				local a = 0.95 * (1 - lin(t, N0 + 0.3, N0 + 0.8))
				poseLine(wp.line, inner:Lerp(outer, 0.5 * g), inner:Lerp(outer * 1 + wp.w * 25, g), a, 3.0, 2.0)
			end
		end
		return t < E
	end)

	-- Everything on the field stretches and spirals up into it: faceted rubble (palette darks, no studs) torn from the
	-- floor ring and drawn up a tightening spiral, stretched along its path, swallowed at the sphere; violet-grey dust
	-- spirals with it (soft volume).
	local nd = if reduced then 6 else 18
	local debris = {}
	for i = 1, nd do
		local col = if i % 3 == 0 then ART.deep elseif i % 3 == 1 then ART.grey else ART.floor
		local s0 = C - 0.12 + (0.8 * (i - 1) / nd)
		debris[i] = {
			h = mesh(cast, "BoulderAngular", col, Enum.Material.SmoothPlastic, Vector3.new(2, 2, 2)),
			a0 = rad(i * 137.5), r0 = fieldR * rng:NextNumber(0.55, 1.02), s0 = s0, s1 = s0 + rng:NextNumber(0.55, 0.8),
			size = rng:NextNumber(1.6, 3.2), turns = rng:NextNumber(1.1, 1.6),
		}
	end
	local function spiral(d, u)
		local r = d.r0 * (1 - u) ^ 1.3
		local a = d.a0 + 2 * math.pi * d.turns * u ^ 1.4
		return Cq:Lerp(Vector3.new(S.X, Cq.Y, S.Z), u ^ 1.2) + Vector3.new(math.cos(a), 0, math.sin(a)) * r + UP * (1 + (S.Y - Cq.Y - 1) * u ^ 1.6)
	end
	element(cast, function(t)
		for _, d in debris do
			if d.h then
				if t < d.s0 or t >= d.s1 then
					hide(d.h)
				else
					local u = lin(t, d.s0, d.s1)
					local p = spiral(d, u)
					local q = spiral(d, math.min(1, u + 0.03))
					local s = d.size * (1 - 0.75 * u)
					d.h:SetSize(Vector3.new(s, s, s * (1 + 2.6 * u)))
					d.h:PivotTo(CFrame.lookAt(p, if (q - p).Magnitude > 1e-3 then q else p + dir))
					d.h:SetTransparency(1 - camClear(p, 4))
				end
			end
		end
		return t < E
	end)
	if soft then
		local lobes = {}
		for i = 1, (if reduced then 3 else 6) do
			lobes[i] = { tok = Soft.Lobe(soft, ART.grey), a0 = rad(i * 60), r0 = fieldR * 0.85 }
		end
		element(cast, function(t)
			local alpha = 0.75 * lin(t, C - 0.1, C + 0.1) * (1 - lin(t, hush0 - 0.2, hush0))
			for _, l in lobes do
				local u = (t * 0.9 + l.a0) % 1
				local r = l.r0 * (1 - u)
				local a = l.a0 + 3 * u
				Soft.Place(l.tok, Cq + Vector3.new(math.cos(a), 0, math.sin(a)) * r + UP * (2 + 12 * u), 3.2 - 1.4 * u, alpha * (1 - u * 0.5))
			end
			return t < E
		end)
	end

	-- The nova: the singularity bursts back out as a white star (36 across) and a front of light panes (white-orange
	-- rims, orange fill) races across the field on the server sweep to the footprint edge; the near arc fades at the
	-- camera.
	local novaStar = newStar(cast, 30, { glow = 3.6, hero = true, coronaColour = ART.core })
	element(cast, function(t)
		if t < N0 - 0.02 or t > N0 + 0.8 then
			hideStar(novaStar)
			return t < E
		end
		local d = 36 * outBack(lin(t, N0 - 0.02, N0 + 0.1)) * (1 - 0.6 * lin(t, N0 + 0.2, N0 + 0.8))
		placeStar(cast, novaStar, S, d, 1 - lin(t, N0 + 0.35, N0 + 0.8), t, 1.5)
		return true
	end)
	local nf = if reduced then 8 else 16
	local front = {}
	for i = 1, nf do
		front[i] = lightPane(cast, ART.orange, ART.core, 0.3, 1.6)
	end
	element(cast, function(t)
		local u = lin(t, N0 - 0.02, (burstP.endsAt or (N0 + 0.35)) + 0.02)
		local fade = 1 - lin(t, N0 + 0.4, N0 + 1.0)
		local on = if t >= N0 - 0.02 then 1 else 0
		local r = 6 + (fieldR * 1.06 - 6) * smooth(u)
		local h = 12 - 7 * u
		local toCam = unitFlat(cameraPos() - Cq)
		for i, pane in front do
			local d = turnFlat(dir, (i - 0.5) * 360 / nf)
			local base = Cq + d * r
			-- Rework 10 Dec: the centre is 40 ahead, so the near arc crosses the caster; it stays a low curb there
			local hh = if d:Dot(toCam) > math.cos(rad(70)) then math.min(h, 3) else h
			placePane(pane, base, d, 2 * r * math.sin(math.pi / nf) * 1.06, hh, on * fade * 0.95 * camClear(base + UP * (hh * 0.5), 8))
		end
		return t < E
	end)

	-- Niagara: the gravity well at the singularity through the pull (path), the collapse flare (source), the nova burst
	-- and flare (contact), the ground ring and dust skirt across the field (decay).
	at(cast, arrive, function()
		flare(cast, S, 40)
	end)
	at(cast, R - 0.1, function()
		speciesBurst(cast, "GravityWell", { at = S, size = 70, loopFor = math.max(0.3, hush0 - (R - 0.1)), hero = true,
			color = { emissive = ART.saturated, core = ART.core, dark = ART.dark } }, { "Impact", "DustSkirt" })
	end)
	at(cast, N0, function()
		nova(cast, S, 96)
		if not reduced then
			flare(cast, S, 64)
		end
		groundRing(cast, Cq, fieldR * 2.6)
		burst(cast, "Impact", "DustSkirt", { at = Cq, size = fieldR * 2.2, color = { dark = ART.dark, emissive = ART.grey } })
	end)
end

-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Cast lifecycle (on the cast clock; casts end on it, never on a real-time net, G19)
-- ════════════════════════════════════════════════════════════════════════════════════════════════
local function endCast(cast)
	if cast.ended then
		return
	end
	cast.ended = true
	for _, h in cast.handles do
		pcall(function()
			h:Release()
		end)
	end
	table.clear(cast.handles)
	if cast.soft then
		pcall(Soft.End, cast.soft)
		cast.soft = nil
	end
	if cast.orbSet then
		pcall(Orb.End, cast.orbSet)
		cast.orbSet = nil
	end
	for _, set in cast.lineSets or {} do
		if set then
			pcall(Line.End, set)
		end
	end
	cast.lineSets = nil
	if cast.paneSet then
		pcall(Pane.End, cast.paneSet)
		cast.paneSet = nil
	end
	freeOwn(cast) -- parks the form parts back in the folder first, so destroying a form's Model keeps them
	for _, form in cast.forms do
		form.dead = true
		if form.model then
			form.model:Destroy()
			form.model = nil
		end
	end
	table.clear(cast.forms)
	for _, model in cast.models or {} do
		model:Destroy()
	end
	if cast.sky then
		pcall(function()
			cast.sky:Pop() -- idempotent: the Q's sky element pops it at the tail; a canceled cast pops it here
		end)
		cast.sky = nil
	end
	stats.active -= 1
	task.delay(0.1, function()
		casts[cast.id] = nil
	end)
end

local function directionOf(k, fp, origin)
	local d = typeof(fp.direction) == "Vector3" and fp.direction
		or (fp.parts and fp.parts[1] and typeof(fp.parts[1].direction) == "Vector3" and fp.parts[1].direction)
		or (typeof(k.direction) == "Vector3" and k.direction)
		or nil
	if not d and type(k.movement) == "table" and typeof(k.movement.from) == "Vector3" and typeof(k.movement.to) == "Vector3" then
		d = k.movement.to - k.movement.from
	end
	if not d and fp.origin and origin then
		d = fp.origin - origin
	end
	return unitFlat(d or -Vector3.zAxis)
end

local function begin(payload)
	local k = payload.abilityKit
	if casts[payload.castId] then
		return
	end
	local caster = type(k.caster) == "table" and k.caster or {}
	local fp = k.footprint or {}
	local partsInfo = k.parts or {}
	local hook = type(k.hook) == "table" and k.hook or {}
	-- Mass (gain onHit + spend need=5 verb Pull): charge = { counter, before, need } on every cast; empowered only on the
	-- cast that spends a full star.
	local charge = type(hook.charge) == "table" and hook.charge or nil
	local empowered = type(hook.empowered) == "table" and hook.empowered or nil
	local cast = {
		id = payload.castId,
		k = k,
		payload = payload,
		slot = k.slot,
		beat = k.beat,
		finisher = k.finisher,
		fp = fp,
		parts = partsInfo,
		charge = charge,
		empowered = empowered,
		palette = ART,
		casterKind = caster.kind or (if payload.actor == "Player" then "avatar" else "pet"),
		userId = caster.userId or payload.ownerId,
		speciesId = k.speciesId,
		info = { windupAt = k.windupAt, releaseAt = k.releaseAt, contactAt = k.contactAt, tailUntil = k.tailUntil, parts = partsInfo },
		events = {},
		elements = {},
		handles = {},
		own = {},
		forms = {},
		ownCount = 0,
	}
	local origin = typeof(payload.origin) == "Vector3" and payload.origin or (fp.origin or Vector3.zero)
	cast.floorY = (fp.origin and fp.origin.Y) or (fp.parts and fp.parts[1] and fp.parts[1].origin.Y) or (origin.Y - 3)
	cast.casterFloor = floorAt(cast, Vector3.new(origin.X, cast.floorY, origin.Z))
	cast.dir = directionOf(k, fp, origin)
	if cast.casterKind == "pet" then
		cast.model = companion(cast.userId, cast.speciesId)
	end
	qualityOf(cast) -- pin the quality at acceptance (the local player's Reduced Effects wins)
	casts[cast.id] = cast
	stats.casts += 1
	stats.active += 1
	local script_ = M[cast.slot]
	if script_ then
		local ok, err = pcall(script_, cast)
		if not ok then
			warn("[P01] " .. tostring(cast.slot) .. ": " .. tostring(err))
		end
	end
	table.sort(cast.events, function(a, b)
		return a.at < b.at
	end)
end

local function step()
	refreshWarnings()
	for _, cast in casts do
		if not cast.ended then
			local t = clockOf(cast)
			while cast.events[1] and t >= cast.events[1].at do
				local ev = table.remove(cast.events, 1)
				local ok, err = pcall(ev.fn)
				if not ok then
					warn("[P01] event: " .. tostring(err))
				end
			end
			for i = #cast.elements, 1, -1 do
				local ok, alive = pcall(cast.elements[i], t)
				if not ok then
					warn("[P01] element: " .. tostring(alive))
					table.remove(cast.elements, i)
				elseif not alive then
					table.remove(cast.elements, i)
				end
			end
		end
	end
	for _, cast in casts do
		if not cast.ended then
			law11Pass(cast)
			if clockOf(cast) > cast.k.tailUntil + 0.15 then
				endCast(cast)
			end
		end
	end
end

local function onEvent(kind, payload)
	if type(payload) ~= "table" then
		return
	end
	if kind == "CastAccepted" then
		local k = payload.abilityKit
		if type(k) == "table" and k.kitId == KIT_ID and not payload.replay then
			begin(payload)
		end
		return
	end
	local cast = payload.castId and casts[payload.castId]
	if not cast then
		return
	end
	if (kind == "CastResolved" and payload.outcome == "canceled") or kind == "CastRejected" then
		endCast(cast)
	end
end

local MESHES = { "SphereShell", "StarBurst", "SpiralDisc", "LensRing", "BeamCylinder", "GlassPane", "BoulderAngular" }

local started = false
function Species.Start()
	if started then
		return
	end
	started = true
	local net = ReplicatedStorage:WaitForChild("EchowingNet")
	local remote = net:WaitForChild("CastFX")
	remote.OnClientEvent:Connect(onEvent)
	-- The pet performance is written just before render, after PetController's pose and BodyPlanPose. The avatar's
	-- body belongs to the universal avatar cast clip: P01 writes no avatar joints; its star is held at the hand.
	RunService:BindToRenderStep("QuasarCastPose", Enum.RenderPriority.Character.Value + 2, function()
		if next(casts) or next(hiddenModels) then
			performPets()
		end
	end)
	RunService.Heartbeat:Connect(function()
		if next(casts) then
			step()
		end
	end)
	local function warm()
		task.spawn(function()
			pcall(Pool.Prewarm, MESHES, 2)
		end)
		pcall(Flip.Preload, {
			{ SPECIES_LIB, "StarFlare" }, { SPECIES_LIB, "JetStream" }, { SPECIES_LIB, "GravityWell" }, { SPECIES_LIB, "NovaBurst" },
			{ "Energy", "Starburst" }, { "Energy", "ChargeOrb" }, { "Energy", "BeamStrip" }, { "Impact", "ImpactFlash" },
			{ "Impact", "DustSkirt" }, { "Impact", "ShockRingGround" },
		})
	end
	warm()
end

-- Studio probes.
function Species.Debug()
	local out = { stats = table.clone(stats), casts = {}, cues = {} }
	for id, cast in casts do
		table.insert(out.casts, {
			id = id, slot = cast.slot, beat = cast.beat, kind = cast.casterKind, events = #cast.events, elements = #cast.elements,
			handles = #cast.handles, own = cast.ownCount, forms = #cast.forms, quality = cast.q, hideFrom = cast.hideFrom,
			hideTo = cast.hideTo, strike = cast.strike and cast.strike.index or nil, seq = cast.seq,
		})
	end
	for key, cue in cues do
		out.cues[key] = { forms = cue.forms, armed = cue.armed, untilAt = cue.untilAt }
	end
	return out
end

local studioOwner = IS_STUDIO and localPlayer and localPlayer:FindFirstChild("QuasarRedPandaStudioBridge")
if not studioOwner then
	Species.Start()
	if IS_STUDIO and localPlayer then
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "QuasarRedPandaStudioBridge"
		bridge.OnInvoke = function(command, args)
			if command == "debug" then
				return Species.Debug()
			elseif command == "bench" then
				-- Cost of one pet re-pose (the E paw before the shift), averaged over `n` calls on a live P01 pet.
				local model = companion(localPlayer.UserId, KIT_ID)
				if not model then
					return { error = "no P01 companion" }
				end
				local fake = { slot = "E", info = { windupAt = 0, releaseAt = 0.75, contactAt = 1.4, tailUntil = 2.6 }, hideFrom = 0.3, hideTo = 2.2, k = {} }
				local n = (args and args.n) or 200
				local deltas = performPet(fake, 0.2)
				local t0 = os.clock()
				for _ = 1, n do
					repose(model, deltas)
				end
				local each = (os.clock() - t0) / n * 1e6
				local rig = rigFor(model)
				return { microsPerPet = each, fivePets = each * 5, rig = rig and rig.kind or "none" }
			elseif command == "rig" then
				local model = companion(localPlayer.UserId, KIT_ID)
				local rig = model and rigFor(model)
				local mapped = {}
				for channel, entries in (rig and rig.map) or {} do
					local names = {}
					for _, e in entries do
						table.insert(names, e.bone.Name .. (if e.driven then "*" else ""))
					end
					mapped[channel] = table.concat(names, ",")
				end
				return { model = model and model:GetFullName(), kind = rig and rig.kind, mapped = mapped }
			elseif command == "forms" then
				-- Part counts per form (budget check without a cast).
				local out = {}
				for name, def in FORMS do
					out[name] = { segments = #def.segs, height = def.height }
				end
				return out
			elseif command == "resetStats" then
				stats.poseMicros, stats.poseFrames, stats.poseMaxMicros, stats.peakOwnParts = 0, 0, 0, stats.ownParts
				stats.law11Faded, stats.forms, stats.strikes, stats.hiddenFrames = 0, 0, 0, 0
				return true
			end
			return nil
		end
		bridge.Parent = localPlayer
	end
end

return Species
