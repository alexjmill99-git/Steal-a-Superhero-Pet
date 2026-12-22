--!nonstrict
-- E04 Fracture Hound species hero layers (pet ability overhaul, Phase 4 batch 7, claude-ability-e04-1210). Loaded by
-- CastDirector's species loader. Template seam: S20 Rainlope (batch 5's accepted skinned module: S40/S13 seam, channel ->
-- bone map, J3 Reduced fix, K3 law 11 fix, SkySetPiece), built from the batch 7 plumbing parts with
-- tools/ability_gate/assemble.py. Decisions: D:\Roblox\SuperheroPets\ability\E04\PROGRESS.md ("Decisions").
--
-- Self-starting: listens to EchowingNet.CastFX itself and acts only while ReplicatedStorage.AbilityOverhaul is true
-- and only for casts whose abilityKit.kitId == "E04". The Cast Director draws the shared spectacle stack; this module
-- draws Fracture's own breakage: the cursed arm (black glass claws and spikes with crimson seams, gold rims) on the paw
-- or the avatar's hand; red cracks that hang in the air like broken glass (M1, and every planted crack of the hook); a
-- red fracture tearing down the lane through floor and air 24 tall and shedding black shards (E); a circular crack
-- whose disc drops and bursts up as a ring of black floor plates (F); an X of cracks 20 tall carved in the air over two
-- cracked lanes (R); and the Q: the arm swollen to three times its size, a black glass window 84 wide and 48 tall
-- standing across the view, red lines spreading from the paw to its every edge and to every hanging crack, the pieces
-- sliding out of place and falling away under a frozen, drained sky.
-- Every hero has a golden white-hot core (crack cores, seams at the strike), crimson body (crack webs, seams) and an
-- oxblood-charcoal dark (black glass plates with gold hull rims, glass dust, haze); no black outline on energy.
--
-- Roster 5 (no body yet): the pet performance is keyed by the card's planned sockets (the cursed foreleg on one side,
-- the happy face, the tail) through BONE_MAP channels; the stand-in body is reached only through that map and
-- SOCKET_MAP (Decisions, "Channel map"). Nothing here names the stand-in species. The avatar's body belongs to the
-- universal avatar cast clip: E04 draws the cursed arm on the avatar's hand and never poses avatar joints.
--
-- Hook "Cracks" (baseline ops `plant at="hits"/"lane"` + `detonate planted`): ground Mark CastVerbs plant (apply) and
-- shatter (detonate) cracks by id. Planted cracks outlive their cast in a module registry (cues) drawn on server time,
-- each on its own pool carrier, law 11 every frame.
--
-- Every element runs on CastDirector.Clock(castId) and the server's part times; casts end on the cast clock (G19).
-- Pool geometry is acquired under the castId and quality, so the Director's End frees it. Every species part fades
-- through GroundReaction's warning factor (law 11, per-part pass plus the probe plan, K3). The Q's sky goes through the
-- shared SkySetPiece arbiter. Soft matter (glass dust) is the shared AbilitySoftVolume over dark cores; plates, claws
-- and shards are MeshKit meshes (GlassPane, CrackPlane, ClawHook, Shard, SlabTorn, BoulderAngular); no plain parts.
--
-- Niagara: shared /Game/AbilityLib Energy and Impact effects plus four species systems from
-- /Game/AbilityLib/Species/E04 (NS_CrackFlash, NS_ShardFall, NS_SeamEmbers, NS_FaultDust), registered by the generated
-- Vfx/E04FractureHoundNiagara module as library "FractureHound" once baked.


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

-- Optional modules (pcall-guarded): the shared soft helpers (glass dust is Niagara smoke over dark cores) and
-- PetController.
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

-- The generated species library (absent until the first bake is uploaded; every species burst is pcall-guarded and
-- the shared layers carry the move meanwhile).
do
	local vfx = Shared:FindFirstChild("Vfx")
	local generated = vfx and vfx:FindFirstChild("E04FractureHoundNiagara")
	if generated then
		-- The generated module only returns its entries; register them as AbilityLibrary.FractureHound (S05 pattern).
		local ok, entries = pcall(require, generated)
		if ok and type(entries) == "table" and next(entries) ~= nil then
			Library.FractureHound = Library.FractureHound or entries
		end
	end
end

local PetController = optional("PetController")

local KIT_ID = "E04"
-- Species art palette (Decisions): golden white-hot core, crimson seams, deep crimson, oxblood-charcoal dark (haze, dust,
-- never near-black), golden yellow rims and glints; `plate` is the cursed limb's black glass (the card's "black plate",
-- a solid object's colour, lit by its gold hull rim), `glass` the grey-oxblood dust.
local ART = {
	core = Color3.fromRGB(255, 206, 120),
	saturated = Color3.fromRGB(214, 28, 48),
	deep = Color3.fromRGB(150, 16, 34),
	dark = Color3.fromRGB(74, 30, 36),
	complement = Color3.fromRGB(255, 186, 36),
	gold = Color3.fromRGB(255, 200, 70),
	plate = Color3.fromRGB(38, 32, 38),
	plateLit = Color3.fromRGB(62, 50, 58),
	glass = Color3.fromRGB(120, 92, 96),
}
local SPECIES_LIB = "FractureHound"
local UP = Vector3.yAxis
local rad = math.rad
local clamp = math.clamp
local localPlayer = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local ENEMY_TAG = "BatEnemy"

-- ── Channel map (roster 5: the card's planned sockets onto the stand-in's bones; Decisions "Channel map") ──────────
-- Channels (model space, the pet faces -Z): +X pitch lifts the front; legs: +X swings a leg forward. Cursed is the black
-- foreleg (right side), Friendly the other foreleg (it never strikes), Face the head with the happy face (held level in
-- the Q), Ears the ears, Tail the tail, HindL/HindR the braced hind legs.
-- When the hound body lands, BONE_MAP, GROUP_MAP and SOCKET_MAP are the only edits (B6, H3). Bones a rig lacks are
-- skipped by boneRigFor.
local BONE_MAP = {
	Body = { { "Body", 1 } },
	Face = { { "Head", 1 } },
	Ears = {}, -- the real hound has no ear bones (FractureHoundRig, 11 Dec): the ears ride the Head channel
	Cursed = { { "FrontL", 0.5 }, { "FrontLowerL", 0.3 }, { "FrontPawL", 0.2 } }, -- the real hound's cursed foreleg is its LEFT
	Friendly = { { "FrontR", 0.5 }, { "FrontLowerR", 0.3 }, { "FrontPawR", 0.2 } },
	HindL = { { "HindL", 0.6 }, { "HindLowerL", 0.25 }, { "HindPawL", 0.15 } },
	HindR = { { "HindR", 0.6 }, { "HindLowerR", 0.25 }, { "HindPawR", 0.15 } },
	Tail = { { "TailBase", 0.55 }, { "TailArc", 0.45 } }, -- two tail bones on the real body
}
-- The cursed paw's bone: the cursed arm construct rides it on pet casts (the avatar's hand on manual casts).
-- side = -1: the cursed leg is on the body's left, so performPet mirrors its side-dependent yaw, roll and lateral moves.
local SOCKET_MAP = { cursedPaw = "FrontPawL", side = -1 }
-- Atlas / native fallback (a private build without the skinned stand-in): channel -> group name.
local GROUP_MAP = { Body = "Body", Face = "Head", Cursed = "FrontL", Friendly = "FrontR", HindL = "HindL", HindR = "HindR", Tail = "Tail" }
local GROUP_ORDER = { "Body", "Head", "FrontL", "FrontR", "HindL", "HindR", "Tail" }
-- ownPart's default colour when a call passes none (the kit's saturated role, never pure white).
local OWN_DEFAULT_COLOR = ART.saturated

local Species = {}

-- ── State ────────────────────────────────────────────────────────────────────────────────────────
local casts = {} -- castId -> cast
local cues = {} -- planted cracks (module registry, outlive their cast): crack id -> entry
local folder
local partFree = {}
local stats = {
	casts = 0, active = 0, peakOwnParts = 0, ownParts = 0, poseMicros = 0, poseFrames = 0, poseMaxMicros = 0,
	law11Faded = 0, forms = 0, strikes = 0, hiddenFrames = 0, cracks = 0, shattered = 0, plates = 0,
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
	folder = Workspace:FindFirstChild("FractureHoundFx")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "FractureHoundFx"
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

-- Pet performance on the rig: deltas per channel at cast time t. The hound performs every move itself (never hidden).
-- Joints that start each move (Decisions): the cursed foreleg carries every strike (the friendly foreleg never strikes:
-- it plants and braces); the shoulder (Body roll and the Cursed channel's lift) loads each wind-up; the tail counters the
-- strike; the face stays happy and level (in the Q it is counter-rotated against the body so its expression never
-- changes while the arm swells and hammers). M1 three cursed-paw jabs (alternating high, straight, and a lunging
-- finisher); E the shoulder pulled back and the claw stroke across; F a rear and a knuckle stamp; R two crossing swipes
-- (out to the right, back to the left); Q a rear with the swollen arm raised high, the hammer, the hold, the brace.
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
		local jab = ramp(t, R - 0.03, C + 0.02) * settle
		local recoil = ramp(t, C + 0.05, E - 0.05)
		local reach = jab * (1 - 0.6 * recoil)
		if beat == 1 then
			-- a high jab: the cursed paw cocks back and drives up-forward; the shoulder rolls into it
			out.Cursed = pitch(-40 * load + 95 * reach) * ang(0, 0, -12 * reach)
			out.Body = CFrame.new(0, 0.25 * load, -0.3 * reach) * pitch(5 * load + 4 * reach) * ang(0, 6 * reach, -6 * reach)
		elseif beat == 2 then
			-- a straight jab down the lane, low and level
			out.Cursed = pitch(-30 * load + 80 * reach)
			out.Body = CFrame.new(0, -0.15 * reach, -0.5 * reach) * pitch(-4 * reach) * ang(0, -4 * reach, 4 * reach)
		else
			-- the finisher: a lunge, the whole body behind the cursed paw, hinds driving
			local lunge = smooth(ramp(t, R - 0.05, C + 0.06)) * settle
			out.Cursed = pitch(-55 * load + 110 * reach) * ang(0, 0, -16 * reach)
			out.Body = CFrame.new(0, 0.4 * load - 0.2 * lunge, 0.4 * load - 1.6 * lunge) * pitch(8 * load - 8 * lunge) * ang(0, 10 * lunge, -8 * lunge)
			out.HindL, out.HindR = pitch(-30 * lunge), pitch(-24 * lunge)
		end
		out.Friendly = pitch(-8 * reach) -- planted, bracing
		out.Face = pitch(-4 * load + 3 * reach)
		out.Ears = ang(-15 * reach, 0, 0)
		out.Tail = ang(18 * load - 22 * reach, 12 * reach, 0)
	elseif slot == "E" then
		-- the black shoulder pulls back (plates open on the arm construct), then one claw stroke across and down
		local pull = ramp(t, W, R - 0.08) * (1 - ramp(t, R - 0.06, R + 0.04))
		local stroke = ramp(t, R - 0.06, R + 0.08) * settle
		local follow = ramp(t, C + 0.1, C + 0.5) * settle
		out.Body = CFrame.new(0, 0.3 * pull - 0.2 * stroke, 0.6 * pull - 0.8 * stroke) * pitch(6 * pull - 8 * stroke) * ang(0, 18 * pull - 22 * stroke, 10 * pull - 8 * stroke)
		out.Cursed = pitch(-50 * pull + 120 * stroke - 30 * follow) * ang(0, 30 * pull - 45 * stroke, -20 * pull + 15 * stroke)
		out.Friendly = pitch(10 * pull - 12 * stroke)
		out.Face = ang(0, -10 * pull + 8 * stroke, 0)
		out.Ears = ang(-25 * pull, 0, 0)
		out.HindL, out.HindR = pitch(-15 * pull + 10 * stroke), pitch(-20 * pull + 12 * stroke)
		out.Tail = ang(25 * pull - 15 * stroke, -25 * pull + 30 * stroke, 0)
	elseif slot == "F" then
		-- a rear onto the hind legs, then the cursed knuckle stamps the floor; the body bounces as the disc bursts
		local rear = ramp(t, W, R - 0.06) * (1 - ramp(t, R - 0.05, R + 0.03))
		local stamp = ramp(t, R - 0.05, R + 0.03) * settle
		local bounce = math.sin(math.pi * clamp((t - C) / 0.35, 0, 1)) * settle
		out.Body = CFrame.new(0, 1.0 * rear - 0.3 * stamp + 0.5 * bounce, 0.3 * rear) * pitch(30 * rear - 12 * stamp)
		out.Cursed = pitch(110 * rear - 40 * stamp)
		out.Friendly = pitch(40 * rear - 10 * stamp)
		out.HindL, out.HindR = pitch(-30 * rear + 8 * stamp), pitch(-30 * rear + 8 * stamp)
		out.Face = pitch(-20 * rear + 18 * stamp)
		out.Ears = ang(20 * rear - 20 * stamp, 0, 0)
		out.Tail = ang(-30 * rear + 25 * stamp, 0, 0)
	elseif slot == "R" then
		-- two crossing swipes of the cursed paw: out to the right at the first stroke, back across to the left at the second
		local p2 = C + 0.22
		local load = ramp(t, W, R)
		local s1 = ramp(t, R - 0.05, C + 0.06) * (1 - ramp(t, p2 - 0.12, p2 - 0.04))
		local s2 = ramp(t, p2 - 0.08, p2 + 0.06) * settle
		out.Cursed = pitch(-30 * load + 70 * s1 + 70 * s2) * ang(0, 40 * s1 - 45 * s2, -20 * s1 + 25 * s2)
		out.Body = CFrame.new(0, 0.2 * load, -0.3 * (s1 + s2)) * pitch(4 * load) * ang(0, 14 * s1 - 16 * s2, -8 * s1 + 8 * s2)
		out.Friendly = pitch(-6 * (s1 + s2))
		out.Face = ang(0, 10 * s1 - 10 * s2, 0)
		out.Ears = ang(-12 * (s1 + s2), 0, 0)
		out.Tail = ang(10 * load, -25 * s1 + 25 * s2, 0)
		out.HindL, out.HindR = pitch(-10 * load), pitch(-10 * load)
	elseif slot == "Q" then
		-- a slow rear with the swollen arm raised high (the arm construct grows 1x -> 3x through it), the hammer at the
		-- release, the hold while the window cracks and slides, the brace as the pieces fall. The face never changes: Face
		-- carries the inverse of the body's pitch so the head stays level and smiling.
		local rear = smooth(ramp(t, W + (R - W) * 0.15, R - 0.12))
		local hammer = ramp(t, R - 0.1, R + 0.02) * settle
		local held = rear * (1 - hammer)
		local fall = ramp(t, C + 0.95, C + 1.15) * settle
		local shudder = math.sin((t - C) * 34) * ramp(t, C, C + 0.04) * (1 - ramp(t, C + 0.2, C + 0.6))
		local bodyPitch = 34 * held - 14 * hammer + 6 * fall
		out.Body = CFrame.new(0, 1.2 * held - 0.35 * hammer, 0.5 * held - 0.6 * hammer) * pitch(bodyPitch) * ang(0, 0, 3 * shudder)
		out.Cursed = pitch(150 * held - 30 * hammer + 15 * fall)
		out.Friendly = pitch(30 * held - 8 * hammer)
		out.HindL, out.HindR = pitch(-35 * held + 12 * hammer), pitch(-35 * held + 12 * hammer)
		out.Face = pitch(-bodyPitch) -- the happy face does not change (kit line): level, eyes forward
		out.Ears = ang(-6 * held, 0, 0)
		out.Tail = ang(-40 * held + 30 * hammer, 20 * shudder, 0)
	end
	-- Cursed leg on the body's left (SOCKET_MAP.side = -1): mirror every channel across the body's midplane (x, yaw and
	-- roll negated; pitch kept) and swap the hinds, so the performance reads the same with the cursed paw on either side.
	if (SOCKET_MAP.side or 1) < 0 then
		for k, cf in out do
			if typeof(cf) == "CFrame" then
				local rx, ry, rz = cf:ToEulerAnglesXYZ()
				local p = cf.Position
				out[k] = CFrame.new(-p.X, p.Y, p.Z) * CFrame.fromEulerAnglesXYZ(rx, -ry, -rz)
			end
		end
		out.HindL, out.HindR = out.HindR, out.HindL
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

-- E04: no multi-part creature form (S20's gazelle construct). Avatar casts carry the cursed arm on the avatar's hand; the
-- pet performs on its own body and wears the same construct on its cursed paw. FORMS stays empty (Debug lists it).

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

-- The cast's soft field (glass dust on the shared helper, neutral sheets tinted oxblood grey), or nil when the helper is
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
					warn("[E04] soft: " .. tostring(err))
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

-- ── E04 shared pieces ───────────────────────────────────────────────────────────────────────────────
-- A right-handed frame with X along `x` and Y as close to `y` as stays orthogonal.
local function frameXY(c, x, y)
	x = if x.Magnitude > 1e-4 then x.Unit else Vector3.xAxis
	local z = x:Cross(y)
	if z.Magnitude < 1e-4 then
		z = x:Cross(if math.abs(x.Y) < 0.9 then UP else Vector3.zAxis)
	end
	z = z.Unit
	return CFrame.fromMatrix(c, x, z:Cross(x), z)
end

-- A pool mesh line from a to b (BeamCylinder: pivot at the base, length along +Y).
local function lineCF(a, b)
	if (b - a).Magnitude < 1e-3 then
		return CFrame.new(a)
	end
	return CFrame.lookAt(a, b) * CFrame.Angles(-math.pi / 2, 0, 0)
end

-- Camera guard (checklist 2): a piece near the follow camera fades to 0.2 instead of enclosing or crossing it (orbiting
-- and strafing casts swing the camera round planted cracks and pet casts).
local function camClear(c, r)
	local cam = workspace.CurrentCamera
	if not cam then
		return 1
	end
	local d = (cam.CFrame.Position - c).Magnitude
	return 0.2 + 0.8 * math.clamp((d - r) / 6, 0, 1)
end

local function bezier(a, b, c, u)
	local v = 1 - u
	return a * (v * v) + b * (2 * v * u) + c * (u * u)
end

-- Flat unit direction from p toward the camera (the side a hanging crack or a pane faces).
local function towardCamera(p)
	local cam = cameraPos()
	return unitFlat((cam or (p + Vector3.zAxis)) - p)
end

-- Energy mesh without an outline (crack webs, seams, backing glow): no dark stroke on energy (law 5).
local function glow(cast, name, color, size)
	return acquire(cast, name, { material = Enum.Material.Neon, color = color, transparency = 0, outline = false, size = size })
end

-- Black glass solid (the card's black plate) with a golden-yellow hull rim: claws, spikes, shards, window plates.
local function glassPlate(cast, name, size, color)
	stats.plates += 1
	return acquire(cast, name, { material = Enum.Material.Glass, color = color or ART.plate, transparency = 0, outline = true, outlineColor = ART.gold, size = size })
end

-- Floor plate (brick kind mesh, SmoothPlastic) in plate black with the gold rim where the mesh has a hull.
local function stonePlate(cast, name, size)
	stats.plates += 1
	return acquire(cast, name, { material = Enum.Material.SmoothPlastic, color = ART.plate, transparency = 0, outline = true, outlineColor = ART.gold, size = size })
end

local function setPlace(h, cf, size, alpha)
	if not h then
		return
	end
	if alpha <= 0.01 then
		hide(h)
		return
	end
	h:SetSize(size)
	h:PivotTo(cf)
	h:SetTransparency(1 - alpha * camClear(cf.Position, size.Magnitude * 0.5))
end

local function setLine(h, a, b, w, alpha)
	if not h then
		return
	end
	local len = (b - a).Magnitude
	if alpha <= 0.01 or len < 0.05 then
		hide(h)
		return
	end
	h:SetSize(Vector3.new(w, len, w))
	h:PivotTo(lineCF(a, b))
	h:SetTransparency(1 - alpha)
end

-- Crack seeding: a deterministic roll and jitter per key.
local function hash01(key, salt)
	local s = tostring(key) .. ":" .. tostring(salt)
	local h = 0
	for i = 1, #s do
		h = (h * 31 + string.byte(s, i)) % 1000003
	end
	return (h % 10007) / 10007
end

-- The cursed paw: the pet's cursed paw bone (SOCKET_MAP) or the avatar's hand.
local function pawPos(cast)
	if cast.casterKind == "pet" then
		local model = cast.model or companion(cast.userId, cast.speciesId)
		cast.model = model
		if model then
			local bone = cast.pawBone
			if bone == nil then
				bone = model:FindFirstChild(SOCKET_MAP.cursedPaw, true) or false
				cast.pawBone = bone
			end
			if bone and bone.Parent and bone:IsA("Bone") then
				return bone.TransformedWorldCFrame.Position
			end
		end
	end
	return socketOf(cast)
end

-- ── The cursed arm: three black glass claws fanned at the paw, spikes up the forearm, two crimson seams (white-hot when
-- the arm strikes or swells). On the avatar's hand for manual casts, on the cursed paw for pet casts. ─────────────────
local function cursedArm(cast, reduced)
	local arm = { claws = {}, spikes = {}, seams = {}, k = if cast.casterKind == "pet" then 0.8 else 0.9 }
	for i = 1, 3 do
		arm.claws[i] = glassPlate(cast, "ClawHook", Vector3.new(0.9, 2.4, 0.35))
	end
	for i = 1, (if reduced then 1 else 2) do
		arm.spikes[i] = glassPlate(cast, "Shard", Vector3.new(0.5, 2.2, 0.5))
	end
	for i = 1, 2 do
		arm.seams[i] = glow(cast, "BeamCylinder", ART.saturated, Vector3.new(0.3, 1, 0.3))
	end
	return arm
end

local function hideArm(arm)
	for _, list in { arm.claws, arm.spikes, arm.seams } do
		for _, h in list do
			hide(h)
		end
	end
end

-- Pose the arm: wrist point w, aim a (unit), scale s (x the arm's base k), open 0..1 (the plates splay), alpha, heat
-- 0..1 (the seams run crimson -> white-hot).
local function poseArm(arm, w, a, s, open, alpha, heat)
	if alpha <= 0.01 then
		hideArm(arm)
		return
	end
	a = if a.Magnitude > 1e-3 then a.Unit else -Vector3.zAxis
	local side = a:Cross(UP)
	side = if side.Magnitude > 1e-3 then side.Unit else Vector3.xAxis
	local up = side:Cross(a).Unit
	local k = arm.k * s
	for i, h in arm.claws do
		local spread = (i - 2) * (0.32 + 0.45 * open)
		local d = (a * math.cos(spread) + side * math.sin(spread) - up * 0.25).Unit
		setPlace(h, frameXY(w + side * ((i - 2) * 0.4 * k), side, d), Vector3.new(0.9 * k, 2.4 * k, 0.35 * k), alpha)
	end
	for i, h in arm.spikes do
		local sgn = if i == 1 then 1 else -1
		local d = (up * 0.7 - a * 0.7 + side * (0.25 * sgn * (1 + open))).Unit
		setPlace(h, frameXY(w - a * (0.9 * k * i) + up * (0.35 * k), side, d), Vector3.new(0.5 * k, 2.2 * k * (1 + 0.6 * open), 0.5 * k), alpha)
	end
	for i, h in arm.seams do
		if h then
			local off = side * ((i - 1.5) * 0.5 * k) + up * (0.25 * k)
			h:SetColor(ART.saturated:Lerp(ART.core, heat))
			setLine(h, w - a * (2.4 * k) + off, w + a * (0.3 * k) + off, (0.22 + 0.3 * heat) * k, alpha)
		end
	end
end

-- ── A hanging crack: black glass pane behind, crimson web, golden white-hot core web (rolled so the two webs differ) ─
local function crackParts(acq, h)
	return {
		pane = acq("GlassPane", Vector3.new(h * 0.9, h, 0.4), true),
		web = acq("CrackPlane", Vector3.new(h, h * 0.97, 0.3), false, ART.saturated),
		core = acq("CrackPlane", Vector3.new(h * 0.5, h * 0.5, 0.3), false, ART.core),
	}
end

-- Draw a crack standing on floor point `base`, height h at scale s; roll (radians); alpha; heat 0..1 (core).
local function poseCrack(c, base, h, s, roll, alpha, heat, normalOverride)
	local n = normalOverride or towardCamera(base)
	local cf = CFrame.lookAt(base + UP * 0.6, base + UP * 0.6 + n) -- -Z (LookVector) toward the camera
	local hs = h * math.max(0.05, s)
	setPlace(c.pane, cf * CFrame.Angles(0, 0, roll), Vector3.new(hs * 0.9, hs, 0.4), 0.82 * alpha)
	local mid = cf * CFrame.new(0, hs * 0.5, 0) * CFrame.Angles(0, 0, roll)
	setPlace(c.web, mid * CFrame.new(0, 0, -0.35), Vector3.new(hs, hs * 0.97, 0.3), alpha)
	setPlace(c.core, mid * CFrame.Angles(0, 0, 2.4) * CFrame.new(0, 0, -0.5), Vector3.new(hs * 0.52, hs * 0.5, 0.3), alpha * (0.3 + 0.7 * heat))
end

local function hideCrack(c)
	hide(c.pane)
	hide(c.web)
	hide(c.core)
end

local function flash(cast, pos, size, emissive)
	return speciesBurst(cast, "CrackFlash", { at = pos, size = size, color = { emissive = emissive or ART.saturated, dark = ART.dark } },
		{ "Energy", "Starburst" })
end

local function shardFall(cast, pos, size)
	return speciesBurst(cast, "ShardFall", { at = pos, size = size, color = { emissive = ART.complement, dark = ART.dark } },
		{ "Impact", "RubbleSpray" })
end

local function faultDust(cast, pos, size)
	return speciesBurst(cast, "FaultDust", { at = pos, size = size, color = { emissive = ART.saturated, dark = ART.dark } },
		{ "Impact", "DustSkirt" })
end

-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Crack registry: planted cracks (hook) hang 6 studs over the floor for the server's 5 s and shatter when Q detonates
-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Entries come from ground Mark CastVerbs (plant at="hits"/"lane": apply with echo = crack id; detonate planted: detonate
-- with the same id). Each entry owns its meshes on its own pool carrier ("E04crack:<id>", Reduced caps) and passes law 11
-- every frame. Birth and expiry run on server time; a shatter runs on the detonating cast's clock while it lives.
local CRACK_H = 10
local CRACK_LIFE = 5

local function carrierAcquire(e, name, size, rim, color)
	local ok, h = pcall(Pool.Acquire, name, {
		castId = e.carrier.id, quality = "Reduced", lifetime = CRACK_LIFE + 4, cframe = PARK,
		material = if rim then Enum.Material.Glass else Enum.Material.Neon,
		color = color or (if rim then ART.plate else ART.saturated), transparency = 0,
		outline = rim and true or false, outlineColor = ART.gold, size = size,
	})
	if ok and h then
		table.insert(e.carrier.handles, h)
		return h
	end
	return nil
end

local function dropCrack(id)
	local e = cues[id]
	if not e then
		return
	end
	cues[id] = nil
	pcall(Pool.ReleaseCast, e.carrier.id)
	table.clear(e.carrier.handles)
end

local function casterKeyOf(cast)
	return tostring(cast.userId) .. ":" .. tostring(cast.casterKind) .. ":" .. tostring(cast.speciesId)
end

local function plantCrack(id, floor, at, lifetime, host)
	if cues[id] then
		dropCrack(id)
	end
	local e = {
		id = id, floor = floor, born = at, untilAt = at + (lifetime or CRACK_LIFE), key = host and casterKeyOf(host),
		roll = rad(-18 + 36 * hash01(id, 1)), carrier = { id = "E04crack:" .. tostring(id), handles = {}, own = {}, ownCount = 0, floorY = floor.Y },
	}
	e.parts = crackParts(function(name, size, rim, color)
		return carrierAcquire(e, name, size, rim, color)
	end, CRACK_H)
	cues[id] = e
	stats.cracks += 1
	if host and not host.ended then
		flash(host, floor + UP * (CRACK_H * 0.5 + 0.6), 16)
	end
	return e
end

-- Q's detonate: the crack shatters on the detonating cast's clock at its part time `tc`.
local function shatterCrack(id, host, tc)
	local e = cues[id]
	if not e or e.shatterHost then
		return
	end
	e.shatterHost = host
	e.shatterTc = tc
	e.srvOff = serverNow() - clockOf(host)
	stats.shattered += 1
end

local function liveCracks(key)
	local list = {}
	local now = serverNow()
	for _, e in cues do
		if e.key == key and now < e.untilAt and not e.shatterHost then
			table.insert(list, e)
		end
	end
	return list
end

local function stepCracks()
	if next(cues) == nil then
		return
	end
	local now = serverNow()
	for id, e in cues do
		local c = e.parts
		local alpha, s, heat = 1, 1, 0
		if e.shatterHost then
			local h = e.shatterHost
			local ts = if h.ended then (now - e.srvOff) else clockOf(h)
			local u = ts - e.shatterTc
			if u > 0.5 then
				dropCrack(id)
				continue
			end
			if u >= 0 and not e.burst then
				e.burst = true
				if not h.ended then
					local mid = e.floor + UP * (CRACK_H * 0.5 + 0.6)
					flash(h, mid, 24, ART.core)
					shardFall(h, mid, 22)
				end
			end
			-- the strike: the core flares white-hot, the web swells, then everything breaks apart and fades
			heat = if u < 0 then 0.6 else 1
			s = if u < 0 then 1 else 1 + 0.5 * smooth(lin(u, 0, 0.3))
			alpha = if u < 0 then 1 else 1 - lin(u, 0.12, 0.45)
		else
			if now > e.untilAt + 0.05 then
				dropCrack(id)
				continue
			end
			s = outBack(lin(now, e.born - 0.02, e.born + 0.14))
			heat = spike(now, e.born + 0.02, 0.03, 0.4)
			alpha = (1 - lin(now, e.untilAt - 0.5, e.untilAt)) * (0.85 + 0.15 * math.sin((now - e.born) * 7))
		end
		poseCrack(c, e.floor, CRACK_H, s, e.roll, alpha, heat)
		law11Pass(e.carrier)
	end
end

-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Moves
-- ════════════════════════════════════════════════════════════════════════════════════════════════
local M = {}

-- ── M1 Shard jab: three cursed-paw jabs; each breaks the air ahead into a hanging red crack (10 tall, finisher 14) and
-- sends a front of black glass flakes across the footprint (WAVE) ──────────────────────────────────────────────────────
M.M1 = function(cast)
	local k = cast.k
	local beat = cast.beat or 1
	local fin = beat >= 3
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local rgt = right(dir)
	local o = cast.casterFloor
	local reduced = qualityOf(cast) == "Reduced"
	local aim = if beat == 1 then turnFlat(dir, -14) else dir
	local dist = if beat == 1 then 10 elseif beat == 2 then 11 else 12
	local H = if fin then 16 else 12
	local P = o + aim * dist
	local roll = rad(if beat == 1 then 12 elseif beat == 2 then -8 else 0)

	-- The cursed arm drives the jab: cocked in the wind-up, thrust 3.5 studs at the release, recoiling in the tail.
	local arm = cursedArm(cast, reduced)
	element(cast, function(t)
		if t < W or t > E then
			hideArm(arm)
			return t < E
		end
		local w = pawPos(cast)
		local load = ramp(t, W, R) * (1 - ramp(t, R, C))
		local jab = ramp(t, R - 0.03, C + 0.02) * (1 - 0.6 * ramp(t, C + 0.08, E - 0.05))
		local lift = if beat == 1 then 0.45 elseif beat == 2 then 0.05 else 0.2
		local a = aim + UP * (lift * jab - 0.2 * load)
		poseArm(arm, w + aim * (3.5 * jab - 0.8 * load) + UP * (1.2 * lift * jab), a, (if fin then 1.25 else 1) + 0.15 * jab,
			0.4 * load, 1 - lin(t, E - 0.12, E), jab)
		return true
	end)

	-- The hanging crack at the jab's tip (the beat's own break in the air; every hit also plants a 5 s crack, registry).
	local crack = crackParts(function(name, size, rim, color)
		return if rim then glassPlate(cast, name, size) else glow(cast, name, color, size)
	end, H)
	element(cast, function(t)
		local fade = 1 - lin(t, E - 0.16, E)
		if t < C - 0.03 or fade <= 0 then
			hideCrack(crack)
			return t < E
		end
		poseCrack(crack, P, H, outBack(lin(t, C - 0.03, C + 0.07)), roll, fade, spike(t, C, 0.03, 0.28))
		return true
	end)

	-- The wave front: black glass flakes shearing off the crack across the footprint, spinning, gold rims catching light.
	local n = if fin then (if reduced then 4 else 8) else (if reduced then 3 else 6)
	local flakes = {}
	local rng = rngFor(cast, 40 + beat)
	for i = 1, n do
		local f = { h = glassPlate(cast, "Shard", Vector3.new(1.2, 3.8, 1.2)), spin = rng:NextNumber(-1, 1), lag = rng:NextNumber(0, 0.05) }
		if beat == 2 then
			f.to = o + dir * (16 + 24 * (i - 0.5) / n) + rgt * ((if i % 2 == 0 then 1 else -1) * rng:NextNumber(1, 4)) + UP * rng:NextNumber(2, 6)
		else
			local spread = if fin then 60 else 50
			local a = -spread + 2 * spread * (i - 0.5) / n
			local r = if fin then 24 else 20
			f.to = o + turnFlat(dir, a) * r + UP * rng:NextNumber(1.5, 5)
		end
		flakes[i] = f
	end
	element(cast, function(t)
		local fade = 1 - lin(t, E - 0.14, E)
		for _, f in flakes do
			local u = lin(t, C + f.lag, C + f.lag + (if fin then 0.3 else 0.24))
			if t < C + f.lag or fade <= 0 then
				hide(f.h)
			else
				local from = P + UP * (H * 0.5)
				local p = bezier(from, (from + f.to) * 0.5 + UP * 2, f.to, smooth(u))
				local spinA = 720 * u * f.spin
				setPlace(f.h, frameXY(p, turnFlat(dir, spinA), UP:Lerp(dir, 0.5 * u)), Vector3.new(1.2, 3.8, 1.2), fade)
			end
		end
		return t < E
	end)

	at(cast, C, function()
		flash(cast, P + UP * (H * 0.5 + 0.6), if fin then 30 else 22)
		if fin then
			burst(cast, "Impact", "ShockRingGround", { at = o + dir * 6, size = 40, color = { emissive = ART.deep, dark = ART.dark } })
		end
	end)
	if fin then
		at(cast, C + 0.2, function()
			shardFall(cast, P + UP * 9, 30)
		end)
	end
end

-- ── E Fracture Claw: the shoulder pulls back, one claw stroke, and a red fracture tears down the lane through floor and
-- air, 24 tall, in a zigzag of torn black glass panels (never end-on), shedding black shards (Tier 2: the floor plates
-- along it heave) ───────────────────────────────────────────────────────────────────────────────────────────────────
M.E = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local rgt = right(dir)
	local parts = partTimes(cast)
	local p1 = parts[1] or { at = C, endsAt = C + 0.3, footprint = cast.fp }
	local p2 = parts[2] or { at = C + 0.55 }
	local fp1 = p1.footprint or cast.fp or {}
	local o = fp1.origin or cast.casterFloor
	o = Vector3.new(o.X, cast.floorY, o.Z)
	local ldir = (typeof(fp1.direction) == "Vector3" and unitFlat(fp1.direction)) or dir
	local lrgt = right(ldir)
	local L = fp1.length or 95
	local half = (fp1.width or 26) * 0.5
	local sweep0, sweep1 = p1.at, (p1.endsAt or (p1.at + 0.3))
	local reduced = qualityOf(cast) == "Reduced"
	local soft = softField(cast)
	local HT = 24

	-- the arm: the black shoulder pulls back and the plates open (splayed claws and spikes), then the stroke across
	local arm = cursedArm(cast, reduced)
	element(cast, function(t)
		if t < W or t > E then
			hideArm(arm)
			return t < E
		end
		local w = pawPos(cast)
		local pull = ramp(t, W, R - 0.08) * (1 - ramp(t, R - 0.06, R + 0.04))
		local stroke = ramp(t, R - 0.06, R + 0.08)
		local a = (ldir * (1 - 0.7 * pull) - ldir * 0.0 + lrgt * (0.8 * pull - 0.6 * stroke) + UP * (0.6 * pull - 0.4 * stroke))
		poseArm(arm, w - ldir * (1.5 * pull) + ldir * (2.5 * stroke * (1 - ramp(t, C + 0.3, E - 0.2))) + UP * (1.0 * pull), a,
			1.35 + 0.15 * pull, pull + 0.4 * stroke * (1 - ramp(t, C, C + 0.5)), 1 - lin(t, E - 0.15, E), math.max(pull * 0.5, stroke * (1 - ramp(t, C + 0.2, C + 0.8))))
		return true
	end)

	-- the claw stroke itself: three crimson slashes cut across the air at the paw at the release
	local slash = glow(cast, "ClawCut3", ART.saturated, Vector3.new(6, 8, 0.3))
	element(cast, function(t)
		local f = spike(t, R + 0.02, 0.05, 0.3)
		if f <= 0.01 then
			hide(slash)
		else
			local w = pawPos(cast)
			local c = w + ldir * 3 + UP * 2.5
			setPlace(slash, CFrame.lookAt(c, c + towardCamera(c)) * CFrame.Angles(0, 0, rad(-35)), Vector3.new(6 * (0.6 + 0.4 * f), 8 * (0.6 + 0.4 * f), 0.3), f)
		end
		return t < E
	end)

	-- The tear: n zigzag segments from 4 to L - 3 down the lane, alternating across it (inside the lane), each a torn black
	-- glass panel 24 tall at its peak faced to the camera side, with a crimson crack web and a crimson floor seam, born as
	-- the sweep front passes it.
	local n = if reduced then 4 else 6
	local pts = {}
	for i = 0, n do
		local side = if i % 2 == 0 then -1 else 1
		local lat = side * 0.95 * half * (if i == 0 then 0.25 else 1)
		pts[i] = o + ldir * (8 + (L - 11) * i / n) + lrgt * lat
	end
	local segs = {}
	for i = 1, n do
		local a, b = pts[i - 1], pts[i]
		local born = sweep0 + (sweep1 - sweep0) * (i - 0.5) / n
		segs[i] = {
			a = a, b = b, born = born,
			pane = glassPlate(cast, "GlassPane", Vector3.new(4, HT, 0.6)),
			web = glow(cast, "CrackPlane", ART.saturated, Vector3.new(4, HT, 0.3)),
			core = if i % 2 == 1 then glow(cast, "CrackPlane", ART.core, Vector3.new(4, HT, 0.3)) else nil,
			floor = glow(cast, "BeamCylinder", ART.saturated, Vector3.new(1.4, 1, 1.4)),
			taper = 0.55 + 0.9 * (i - 1) / math.max(1, n - 1), -- rises down the lane, 13 near to 35 far, so every panel shows over the one before it
		}
	end
	element(cast, function(t)
		local close = 1 - smooth(lin(t, E - 0.5, E - 0.05))
		for i, s in segs do
			local grow = outBack(lin(t, s.born - 0.04, s.born + 0.1))
			local h = HT * s.taper * grow * (1 - 0.3 * lin(t, p2.at, p2.at + 0.4)) * close
			if t < s.born - 0.04 or h <= 0.1 then
				hide(s.pane)
				hide(s.web)
				hide(s.core)
				hide(s.floor)
			else
				local mid = (s.a + s.b) * 0.5
				local along = s.b - s.a
				local len = along.Magnitude
				local x = along.Unit
				local cam = towardCamera(mid)
				local z = x:Cross(UP)
				if z:Dot(cam) < 0 then
					x = -x
				end
				local cf = CFrame.fromMatrix(mid, x, UP) -- Z faces the camera side
				local zc = cf.ZVector
				setPlace(s.pane, cf, Vector3.new(len * 1.04, h, 0.6), 0.9 * close)
				local wc = cf * CFrame.new(0, h * 0.5, 0)
				setPlace(s.web, wc + zc * 0.45, Vector3.new(len * 1.08, h, 0.3), close)
				if s.core then
					local heat = 0.35 + 0.65 * spike(t, s.born, 0.03, 0.35)
					setPlace(s.core, (wc * CFrame.Angles(0, 0, math.pi)) + zc * 0.6, Vector3.new(len * 0.6, h * 0.62, 0.3), heat * close)
				end
				setLine(s.floor, s.a + UP * 0.25, s.b + UP * 0.25, 1.4, (0.6 + 0.4 * spike(t, s.born, 0.03, 0.3)) * close)
			end
		end
		return t < E
	end)

	-- Part 2: black shards fall out of the tear (glass plates with gold rims, tumbling), and the floor plates along it
	-- heave (Tier 2 second set piece).
	local rng = rngFor(cast, 21)
	local shards = {}
	for i = 1, (if reduced then 4 else 12) do
		local s = segs[1 + (i - 1) % n]
		local u = rng:NextNumber(0.2, 0.8)
		local from = s.a:Lerp(s.b, u) + UP * rng:NextNumber(10, 21)
		shards[i] = {
			h = glassPlate(cast, "Shard", Vector3.new(1.1, 3.6, 1.1)), from = from,
			to = Vector3.new(from.X, cast.floorY + 0.6, from.Z) + lrgt * rng:NextNumber(-3, 3),
			at = p2.at - 0.08 + rng:NextNumber(0, 0.22), spin = rng:NextNumber(-1, 1),
		}
	end
	element(cast, function(t)
		local fade = 1 - lin(t, E - 0.35, E)
		for _, s in shards do
			if t < s.at or fade <= 0 then
				hide(s.h)
			else
				local u = clamp((t - s.at) / 0.5, 0, 1)
				local p = s.from:Lerp(s.to, u * u)
				setPlace(s.h, frameXY(p, turnFlat(ldir, 400 * u * s.spin), UP:Lerp(ldir, u)), Vector3.new(1.1, 3.6, 1.1), fade)
			end
		end
		return t < E
	end)
	local heave = {}
	for i = 1, (if reduced then 3 else 6) do
		local side = if i % 2 == 0 then 1 else -1
		heave[i] = { h = stonePlate(cast, "SlabTorn", Vector3.new(9, 7, 1.6)), p = o + ldir * (12 + (L - 24) * (i - 0.5) / (if reduced then 3 else 6)) + lrgt * (side * 0.62 * half), side = side }
	end
	element(cast, function(t)
		local up = outBack(lin(t, p2.at - 0.06, p2.at + 0.1)) * (1 - smooth(lin(t, E - 0.5, E - 0.1)))
		for _, hv in heave do
			if up <= 0.02 then
				hide(hv.h)
			else
				local face = lrgt * -hv.side
				setPlace(hv.h, look(hv.p, face) * CFrame.Angles(rad(-28), 0, 0), Vector3.new(9, 7 * up, 1.6), 1)
			end
		end
		return t < E
	end)
	if soft then
		local lobes = {}
		local nl = if reduced then 3 else 6
		for i = 1, nl do
			lobes[i] = { tok = Soft.Lobe(soft, ART.glass), p = o + ldir * (8 + (L - 16) * (i - 0.5) / nl) }
		end
		element(cast, function(t)
			local alpha = (if t >= p2.at then 0.8 else 0) * (1 - lin(t, E - 0.5, E))
			for _, l in lobes do
				Soft.Place(l.tok, l.p + UP * 2.5, 2.6, alpha)
			end
			return t < E
		end)
	end

	-- Niagara: the claw flash (source), embers riding the tearing front (path), flashes as the panels tear (contact), the
	-- shard fall and the fault dust at part 2 (decay).
	at(cast, R, function()
		flash(cast, pawPos(cast) + ldir * 3 + UP * 2.5, 22)
	end)
	at(cast, sweep0, function()
		speciesBurst(cast, "SeamEmbers", { at = function()
			local u = lin(clockOf(cast), sweep0, sweep1)
			return CFrame.new(o + ldir * (4 + (L - 7) * u) + UP * 10)
		end, size = 34, loopFor = math.max(0.3, sweep1 - sweep0 + 0.1), color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "RubbleSpray" })
	end)
	for i = 1, n, (if reduced then 2 else 1) do
		if i % 2 == 1 or not reduced then
			at(cast, segs[i].born, function()
				flash(cast, (segs[i].a + segs[i].b) * 0.5 + UP * 12, 28)
			end)
		end
	end
	at(cast, p2.at, function()
		for i = 2, n, (if reduced then 3 else 2) do
			shardFall(cast, (segs[i].a + segs[i].b) * 0.5 + UP * 12, 44)
		end
		faultDust(cast, o + ldir * (L * 0.5), 56)
		burst(cast, "Impact", "RubbleSpray", { at = o + ldir * (L * 0.35) + UP * 2, size = 34, color = { dark = ART.dark, emissive = ART.saturated } })
	end)
end

-- ── F Seam stamp: the cursed knuckle stamps the floor; a circular crack races round it, the disc drops, and its plates
-- burst up in sequence round the ring (ERUPT, Launch) ───────────────────────────────────────────────────────────────
M.F = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local o = cast.casterFloor
	local centre = (cast.fp and cast.fp.origin) or (o + dir * 10)
	centre = Vector3.new(centre.X, cast.floorY, centre.Z)
	local radius = (cast.fp and cast.fp.radius) or 22
	local reduced = qualityOf(cast) == "Reduced"
	local soft = softField(cast)
	local knuckle = o + dir * 3

	local arm = cursedArm(cast, reduced)
	element(cast, function(t)
		if t < W or t > E then
			hideArm(arm)
			return t < E
		end
		local w = pawPos(cast)
		local rear = ramp(t, W, R - 0.06) * (1 - ramp(t, R - 0.05, R + 0.03))
		local stamp = ramp(t, R - 0.05, R + 0.03) * (1 - ramp(t, C + 0.3, E - 0.1))
		local a = dir * 0.4 + UP * (1.2 * rear - 1.6 * stamp)
		poseArm(arm, w + UP * (2 * rear) + dir * (1.5 * stamp), a, 1.2, 0.3 * rear, 1 - lin(t, E - 0.12, E), stamp)
		return true
	end)

	-- the circular crack: crimson seam segments racing round the ring from the knuckle side both ways
	local nseg = if reduced then 10 else 16
	local base = math.atan2((knuckle - centre):Dot(right(dir)), (knuckle - centre):Dot(dir))
	local ring = {}
	for i = 1, nseg do
		local a0 = (i - 1) * 2 * math.pi / nseg
		local d = math.abs(((a0 + math.pi / nseg - base + math.pi) % (2 * math.pi)) - math.pi)
		ring[i] = { h = glow(cast, "BeamCylinder", ART.saturated, Vector3.new(1.1, 1, 1.1)), a0 = a0, a1 = a0 + 2 * math.pi / nseg, at = C + 0.12 * d / math.pi }
	end
	local function onRing(a, r)
		return centre + (dir * math.cos(a) + right(dir) * math.sin(a)) * r + UP * 0.25
	end
	element(cast, function(t)
		local fade = 1 - lin(t, E - 0.3, E)
		for _, s in ring do
			local u = lin(t, s.at, s.at + 0.05)
			if s.h then
				s.h:SetColor(ART.saturated:Lerp(ART.core, spike(t, s.at, 0.02, 0.25)))
			end
			setLine(s.h, onRing(s.a0, radius * 0.95), onRing(s.a0 + (s.a1 - s.a0) * u, radius * 0.95), 1.1, (if t >= s.at then 1 else 0) * fade * (0.7 + 0.3 * spike(t, s.at, 0.02, 0.3)))
		end
		return t < E
	end)
	-- radial cracks from the knuckle into the disc, and the crimson web glowing in the dropped floor (saturated lines, no
	-- bright disc)
	local radials = {}
	for i = 1, (if reduced then 4 else 6) do
		radials[i] = { h = glow(cast, "BeamCylinder", ART.saturated, Vector3.new(0.8, 1, 0.8)), a = base + math.pi + (i - 0.5) * 2 * math.pi / (if reduced then 4 else 6) }
	end
	local floorWeb = acquire(cast, "CrackPlane", { color = ART.dark, transparency = 0, outline = false, size = Vector3.new(radius * 1.8, radius * 1.8, 0.3) })
	element(cast, function(t)
		local u = lin(t, C, C + 0.1)
		local fade = 1 - lin(t, E - 0.3, E)
		for _, rd in radials do
			local tip = onRing(rd.a, radius * 0.93)
			if rd.h then
				rd.h:SetColor(ART.core:Lerp(ART.saturated, lin(t, C + 0.05, C + 0.45)))
			end
			setLine(rd.h, knuckle + UP * 0.25, (knuckle + UP * 0.25):Lerp(tip, u), 0.8, (if t >= C then 0.9 else 0) * fade)
		end
		if t < C then
			hide(floorWeb)
		else
			setPlace(floorWeb, CFrame.new(centre + UP * 0.12) * CFrame.Angles(-math.pi / 2, 0, 0), Vector3.new(radius * 1.8, radius * 1.8, 0.3), 0.75 * fade)
		end
		return t < E
	end)

	-- the disc's plates: sector plates laid flat round the centre; they drop at the contact, then burst up in sequence
	-- (ordered from the knuckle round the ring), tipping up on their inner edge to about 75 deg (18 tall), and settle back
	-- in the tail. A plate in the cone between the camera and the caster stays low (law 8: the camera line stays clear).
	local nw = if reduced then 5 else 8
	local plates = {}
	local cam = cameraPos()
	for i = 1, nw do
		local a = base + math.pi + (i - 0.5) * 2 * math.pi / nw
		local rdir = (dir * math.cos(a) + right(dir) * math.sin(a))
		local order = math.abs(((a - base + math.pi) % (2 * math.pi)) - math.pi) / math.pi
		local mid = centre + rdir * (radius * 0.55)
		local blocked = false
		if cam then
			local toCam = unitFlat(cam - o)
			local v = mid - o
			blocked = flat(v).Magnitude < 18 and unitFlat(v):Dot(toCam) > 0.75
		end
		plates[i] = { h = stonePlate(cast, "SlabTorn", Vector3.new(8, 16, 1.4)), rdir = rdir, at = C + 0.12 + 0.05 * order * nw * 0.5, maxTip = if blocked then 15 else 75 }
	end
	local wPlate = 2 * math.pi * radius * 0.55 / nw * 0.95
	local lPlate = radius * 0.82
	element(cast, function(t)
		local fade = 1 - lin(t, E - 0.25, E)
		for _, p in plates do
			if t < p.at - 0.02 or fade <= 0 then
				hide(p.h)
			else
				local drop = 1.2 * (1 - lin(t, p.at - 0.02, p.at + 0.04))
				local tip = p.maxTip * outBack(lin(t, p.at, p.at + 0.14)) * (1 - smooth(lin(t, E - 0.6, E - 0.15)))
				local inner = centre + p.rdir * (radius * 0.12) + UP * (0.2 - drop + 1.5 * lin(t, p.at, p.at + 0.1))
				local tangent = p.rdir:Cross(UP)
				local cf = frameXY(inner, tangent, p.rdir) * CFrame.Angles(rad(tip), 0, 0)
				setPlace(p.h, cf, Vector3.new(wPlate, lPlate, 1.4), fade)
			end
		end
		return t < E
	end)
	if soft then
		local lobes = {}
		local nl = if reduced then 4 else 8
		for i = 1, nl do
			lobes[i] = { tok = Soft.Lobe(soft, ART.glass), a = base + (i - 0.5) * 2 * math.pi / nl }
		end
		element(cast, function(t)
			local alpha = (if t >= C + 0.12 then 0.8 else 0) * (1 - lin(t, E - 0.45, E))
			for _, l in lobes do
				Soft.Place(l.tok, onRing(l.a, radius * 0.9) + UP * 2, 2.4, alpha)
			end
			return t < E
		end)
	end
	at(cast, R, function()
		flash(cast, knuckle + UP * 1.5, 20)
	end)
	at(cast, C + 0.14, function()
		faultDust(cast, centre, 60)
		shardFall(cast, centre + UP * 9, 40)
	end)
end

-- ── R Fault cross: two strokes carve an X of cracks 20 tall in the air over the crossing, and each lane cracks open down
-- its length on the floor (the planted cracks stay, registry) ─────────────────────────────────────────────────────────
M.R = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local o = cast.casterFloor
	local parts = partTimes(cast)
	local reduced = qualityOf(cast) == "Reduced"
	local lanes = {}
	for i = 1, 2 do
		local p = parts[i] or { at = C + (i - 1) * 0.22 }
		local fp = p.footprint or {}
		local ld = (typeof(fp.direction) == "Vector3" and unitFlat(fp.direction)) or turnFlat(dir, if i == 1 then -35 else 35)
		local len = fp.length or 50
		local start = fp.origin or (o + dir * 26 - ld * 25)
		start = Vector3.new(start.X, cast.floorY, start.Z)
		lanes[i] = { at = p.at, endsAt = p.endsAt or (p.at + 0.16), d = ld, len = len, start = start }
	end
	local Xc = (lanes[1].start + lanes[1].d * (lanes[1].len * 0.5) + lanes[2].start + lanes[2].d * (lanes[2].len * 0.5)) * 0.5

	local arm = cursedArm(cast, reduced)
	element(cast, function(t)
		if t < W or t > E then
			hideArm(arm)
			return t < E
		end
		local w = pawPos(cast)
		local load = ramp(t, W, R)
		local s1 = ramp(t, R - 0.05, lanes[1].at + 0.06) * (1 - ramp(t, lanes[2].at - 0.12, lanes[2].at - 0.04))
		local s2 = ramp(t, lanes[2].at - 0.08, lanes[2].at + 0.06)
		local a = dir + right(dir) * (0.9 * s1 - 0.9 * s2) + UP * (0.5 * load - 0.3 * (s1 + s2))
		poseArm(arm, w + dir * (2 * (s1 + s2)) + UP * (1.2 * load), a, 1.3, 0.5 * load, 1 - lin(t, E - 0.12, E), math.max(s1, s2))
		return true
	end)

	-- floor cracks: a jagged crimson seam down each lane's spine, racing from its start over the stroke's sweep
	local nl = if reduced then 4 else 6
	for li, ln in lanes do
		local rng = rngFor(cast, 60 + li)
		local pts = {}
		for j = 0, nl do
			local lat = if j == 0 or j == nl then 0 else rng:NextNumber(-2.2, 2.2)
			pts[j] = ln.start + ln.d * (2 + (ln.len - 4) * j / nl) + right(ln.d) * lat + UP * 0.25
		end
		ln.segs = {}
		for j = 1, nl do
			ln.segs[j] = glow(cast, "BeamCylinder", ART.saturated, Vector3.new(1.2, 1, 1.2))
		end
		ln.webs = {}
		for j = 1, (if reduced then 1 else 2) do
			ln.webs[j] = { h = glow(cast, "CrackPlane", ART.deep, Vector3.new(11, 11, 0.3)), p = ln.start + ln.d * (ln.len * (if reduced then 0.5 else j / 3)) }
		end
		element(cast, function(t)
			local fade = 1 - lin(t, E - 0.3, E)
			local u = lin(t, ln.at - 0.02, ln.endsAt)
			for j, h in ln.segs do
				local f0, f1 = (j - 1) / nl, j / nl
				local v = clamp((u - f0) / (f1 - f0), 0, 1)
				setLine(h, pts[j - 1], pts[j - 1]:Lerp(pts[j], v), 1.2, (if v > 0 then 1 else 0) * fade * (0.75 + 0.25 * spike(t, ln.at, 0.02, 0.3)))
			end
			for _, w in ln.webs do
				if t < ln.at + 0.05 then
					hide(w.h)
				else
					setPlace(w.h, CFrame.new(w.p + UP * 0.12) * CFrame.Angles(-math.pi / 2, 0, 0), Vector3.new(11, 11, 0.3), 0.8 * fade)
				end
			end
			return t < E
		end)
	end

	-- the X in the air: two torn black glass strokes 27 long leaning 40 deg off vertical, crossing over the lanes'
	-- crossing at 11.5 (top about 22), faced to the camera, each carved at its stroke's part time from one end
	local strokes = {}
	for i = 1, 2 do
		strokes[i] = {
			pane = glassPlate(cast, "GlassPane", Vector3.new(4.6, 34, 0.6)),
			web = glow(cast, "CrackPlane", ART.saturated, Vector3.new(8, 34, 0.3)),
			core = glow(cast, "BeamCylinder", ART.core, Vector3.new(0.7, 1, 0.7)),
			at = lanes[i].at, sgn = if i == 1 then 1 else -1,
		}
	end
	local XL, XH = 34, 14
	element(cast, function(t)
		local n = towardCamera(Xc)
		local side = UP:Cross(n).Unit
		local shatter = lin(t, E - 0.45, E - 0.15)
		local fade = 1 - shatter
		for _, s in strokes do
			local grow = smooth(lin(t, s.at - 0.04, s.at + 0.08))
			if t < s.at - 0.04 or fade <= 0 then
				hide(s.pane)
				hide(s.web)
				hide(s.core)
			else
				local d = (UP * math.cos(rad(40)) + side * (s.sgn * math.sin(rad(40)))).Unit
				local c0 = Xc + UP * XH - d * (XL * 0.5) - UP * (3 * shatter * shatter)
				local len = XL * grow
				local x = d:Cross(n).Unit
				local cf = CFrame.fromMatrix(c0, x, d) -- bottom-edge pivot (GlassPane), Y along the stroke
				local zc = cf.ZVector
				if zc:Dot(n) < 0 then
					zc = -zc
				end
				setPlace(s.pane, cf, Vector3.new(4.6, len, 0.6), 0.9 * fade)
				setPlace(s.web, cf * CFrame.new(0, len * 0.5, 0) + zc * 0.45, Vector3.new(8, len, 0.3), fade)
				setLine(s.core, c0 + zc * 0.7, c0 + d * len + zc * 0.7, 0.7, fade * (0.55 + 0.45 * spike(t, s.at + 0.04, 0.03, 0.4)))
			end
		end
		return t < E
	end)
	for i = 1, 2 do
		at(cast, lanes[i].at, function()
			flash(cast, Xc + UP * XH, 30)
			speciesBurst(cast, "SeamEmbers", { at = Xc + UP * XH, size = 30, loopFor = 0.8, color = { emissive = ART.saturated, dark = ART.dark } }, nil)
		end)
	end
	at(cast, E - 0.45, function()
		shardFall(cast, Xc + UP * 12, 46)
	end)
end

-- ── Q Riftbreaker: the cursed arm swells to three times its size, seams blazing; the hammer; the whole view cracks like
-- a struck window (a black glass pane 84 wide, 48 tall, curving across the view 22 ahead), red lines spreading from the
-- paw to its every edge and to every hanging crack; the pieces slide out of place, then fall away as the hit lands along
-- every line, under a frozen, drained sky (TIME) ─────────────────────────────────────────────────────────────────────
M.Q = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local rgt = right(dir)
	local o = cast.casterFloor
	local parts = partTimes(cast)
	local p1 = parts[1] or { at = C }
	local p2 = parts[2] or { at = C + 1.0 }
	local reduced = qualityOf(cast) == "Reduced"
	local soft = softField(cast)
	local paw0 = o + dir * 3

	-- Sky (Tier 4, TIME): the world drains and freezes from the late wind-up to just after the pieces fall.
	local piece
	pcall(function()
		piece = SkySetPiece.Push(KIT_ID)
	end)
	cast.sky = piece
	element(cast, function(t)
		if not piece then
			return false
		end
		local drain = smooth(lin(t, W + 0.2, R - 0.2)) * (1 - smooth(lin(t, p2.at + 0.4, E - 0.2)))
		local baseB = piece:Base("Lighting", "Brightness") or 2
		piece:Set({
			Lighting = { Brightness = baseB * (1 - 0.15 * drain) },
			ColorCorrection = { Contrast = 0.12 * drain, Saturation = -0.3 * drain,
				TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(255, 226, 226), drain) },
		})
		if t >= E then
			piece:Pop()
			return false
		end
		return true
	end)

	-- The arm swells 1x -> 3.2x through the wind-up, seams going white-hot; held high, then the hammer at the release.
	local arm = cursedArm(cast, reduced)
	element(cast, function(t)
		if t < W or t > E then
			hideArm(arm)
			return t < E
		end
		local w = pawPos(cast)
		local swell = outBack(lin(t, W + 0.1, R - 0.25))
		local raise = smooth(ramp(t, W + (R - W) * 0.15, R - 0.12))
		local hammer = ramp(t, R - 0.1, R + 0.02)
		local shrink = smooth(lin(t, p2.at + 0.3, E - 0.1))
		local a = dir * 0.5 + UP * (1.3 * raise * (1 - hammer) - 1.4 * hammer)
		poseArm(arm, w + UP * (3 * raise * (1 - hammer)) + dir * (2 * hammer), a, 1 + 2.2 * swell * (1 - shrink), 0.5 * swell, 1 - lin(t, E - 0.12, E),
			math.max(swell, spike(t, C, 0.02, 0.5)) * (1 - 0.6 * shrink))
		return true
	end)

	-- The window: plates (black glass with gold rims) on a shallow arc (centre 30 behind the caster, radius 52, +-48 deg:
	-- 84 across, ends 4.8 ahead and 38.6 to each side, middle 22 ahead), 48 tall, leaning back 15 deg; a crimson glow
	-- panel behind each column (shows through the seams as the plates part); a crimson crack web over each column.
	local cols = if reduced then 4 else 6
	local rows = if reduced then 2 else 4
	local RA, SPAN, HTOT, LEAN = 52, 84, 48, rad(15)
	local arcC = o - dir * 30
	local colW = RA * rad(SPAN) / cols * 1.03
	local rowH = HTOT / rows
	local rng = rngFor(cast, 77)
	local columns = {}
	for j = 1, cols do
		local phi = rad(-SPAN / 2 + SPAN * (j - 0.5) / cols)
		local out = (dir * math.cos(phi) + rgt * math.sin(phi))
		local inward = -out
		local base = arcC + out * RA
		local x = inward:Cross(UP).Unit
		local up = UP * math.cos(LEAN) - inward * math.sin(LEAN)
		local col = {
			base = base, inward = inward, x = x, up = up, delay = 0.04 + 0.22 * math.abs(math.deg(phi)) / (SPAN / 2),
			backing = glow(cast, "GlassPane", ART.saturated, Vector3.new(colW * 0.9, HTOT * 0.95, 0.4)),
			web = glow(cast, "CrackPlane", ART.saturated, Vector3.new(colW * 1.05, HTOT * 0.96, 0.3)),
			core = glow(cast, "CrackPlane", ART.core, Vector3.new(colW * 0.85, HTOT * 0.72, 0.3)),
			plates = {},
		}
		for r = 1, rows do
			table.insert(col.plates, {
				h = glassPlate(cast, "GlassPane", Vector3.new(colW * 0.98, rowH * 0.98, 0.6)),
				r = r, slideN = rng:NextNumber(-1.6, 1.6), slideX = rng:NextNumber(-0.8, 0.8), roll = rad(rng:NextNumber(-7, 7)),
				fallDelay = rng:NextNumber(0, 0.25) + 0.05 * (rows - r), tip = rad(rng:NextNumber(35, 80)) * (if rng:NextNumber() < 0.5 then -1 else 1),
			})
		end
		columns[j] = col
	end
	local star = glow(cast, "CrackPlane", ART.complement, Vector3.new(20, 20, 0.3))
	local form0, form1 = R - 0.55, R - 0.1
	local slide0, slide1 = p1.at + 0.35, p1.at + 0.8
	element(cast, function(t)
		local formA = smooth(lin(t, form0, form1))
		local endA = 1 - lin(t, E - 0.3, E)
		for _, col in columns do
			local crackU = outBack(lin(t, p1.at + col.delay, p1.at + col.delay + 0.12))
			local fallA = 1 - lin(t, p2.at + 0.05, p2.at + 0.35)
			-- crimson glow behind and the crack web in front: from the strike until the pieces fall
			local glowA = (if t >= p1.at + col.delay then 1 else 0) * fallA * endA
			local mid = col.base + col.up * (HTOT * 0.5)
			local cfMid = CFrame.fromMatrix(mid, col.x, col.up)
			local zc = cfMid.ZVector
			if zc:Dot(col.inward) < 0 then
				zc = -zc
			end
			setPlace(col.backing, CFrame.fromMatrix(col.base - col.inward * 1.2, col.x, col.up), Vector3.new(colW * 0.9, HTOT * 0.95, 0.4), 0.75 * glowA)
			setPlace(col.web, cfMid + zc * 0.6, Vector3.new(colW * 1.05 * math.max(0.05, crackU), HTOT * 0.96 * math.max(0.05, crackU), 0.3), glowA)
			local heatQ = 0.8 + 0.2 * math.max(spike(t, p1.at + col.delay, 0.03, 0.4), spike(t, p2.at, 0.03, 0.35))
			setPlace(col.core, (cfMid * CFrame.Angles(0, 0, math.pi)) + zc * 0.75 - col.up * (HTOT * 0.12),
				Vector3.new(colW * 0.85 * math.max(0.05, crackU), HTOT * 0.72 * math.max(0.05, crackU), 0.3), glowA * heatQ)
			for _, p in col.plates do
				if t < form0 or endA <= 0 then
					hide(p.h)
				else
					local slide = smooth(lin(t, slide0, slide1))
					local tf = t - (p2.at + p.fallDelay)
					local drop, tipA = 0, 0
					if tf > 0 then
						drop = 30 * tf * tf
						tipA = p.tip * smooth(clamp(tf / 0.7, 0, 1))
					end
					local alpha = 0.95 * formA * (1 - lin(tf, 0.35, 0.8)) * endA
					local b = col.base + col.up * ((p.r - 1) * rowH) + col.inward * (p.slideN * slide + 2.5 * math.max(0, tf)) + col.x * (p.slideX * slide) - UP * drop
					local cf = CFrame.fromMatrix(b, col.x, col.up) * CFrame.Angles(0, 0, p.roll * slide) * CFrame.Angles(tipA, 0, 0)
					setPlace(p.h, cf, Vector3.new(colW * 0.98, rowH * 0.98 * (0.7 + 0.3 * formA), 0.6), alpha)
				end
			end
		end
		-- the impact star where the floor lines meet the window's foot
		local sf = spike(t, p1.at + 0.03, 0.04, 0.6)
		if t < p1.at or t > p2.at + 0.4 then
			hide(star)
		else
			local c0 = arcC + dir * RA + UP * 8 - dir * 0.8
			setPlace(star, CFrame.lookAt(c0, c0 - dir), Vector3.new(22, 22, 0.3), (0.55 + 0.45 * sf) * (1 - lin(t, p2.at + 0.1, p2.at + 0.4)))
		end
		return t < E
	end)

	-- Floor lines: jagged crimson seams racing from the paw to the window's foot and out toward the lower screen corners;
	-- at part 2 they flash golden white (the hit lands along every line), then fade.
	local nf = if reduced then 5 else 9
	local flines = {}
	for i = 1, nf do
		local target
		if i == 1 then
			target = o + rgt * 32 - dir * 4
		elseif i == nf then
			target = o - rgt * 32 - dir * 4
		else
			local phi = rad(-SPAN / 2 + SPAN * (i - 1.5) / (nf - 2))
			target = arcC + (dir * math.cos(phi) + rgt * math.sin(phi)) * (RA - 0.5)
		end
		local midp = paw0:Lerp(target, 0.5) + right(unitFlat(target - paw0)) * rng:NextNumber(-3, 3)
		flines[i] = {
			a = glow(cast, "BeamCylinder", ART.saturated, Vector3.new(1.3, 1, 1.3)),
			b = if reduced then nil else glow(cast, "BeamCylinder", ART.saturated, Vector3.new(1.3, 1, 1.3)),
			mid = midp, target = target,
		}
	end
	element(cast, function(t)
		local u = lin(t, p1.at, p1.at + 0.22)
		local hit = spike(t, p2.at, 0.03, 0.35)
		local alpha = (if t >= p1.at then 1 else 0) * (1 - lin(t, p2.at + 0.3, E - 0.3))
		for _, fl in flines do
			local a0 = paw0 + UP * 0.3
			local m = fl.mid + UP * 0.3
			local b0 = fl.target + UP * 0.3
			local col = ART.deep:Lerp(ART.saturated, 0.6 * lin(t, p1.at, p1.at + 0.3)):Lerp(ART.core, hit)
			if fl.a then
				fl.a:SetColor(col)
			end
			if fl.b then
				fl.b:SetColor(col)
				setLine(fl.a, a0, a0:Lerp(m, clamp(u * 2, 0, 1)), 1.3 + hit, alpha)
				setLine(fl.b, m, m:Lerp(b0, clamp(u * 2 - 1, 0, 1)), 1.3 + hit, if u > 0.5 then alpha else 0)
			else
				setLine(fl.a, a0, a0:Lerp(b0, u), 1.3 + hit, alpha)
			end
		end
		return t < E
	end)

	-- Joins: a crimson line from the paw to every crack already hanging (this caster's live cracks), drawn at the strike;
	-- they flash at part 2 when the server shatters every crack (the registry bursts each one). Visual budget only (12/4
	-- lines); the server strikes every crack.
	local joins = {}
	for i, e in liveCracks(casterKeyOf(cast)) do
		if i > (if reduced then 4 else 12) then
			break
		end
		joins[i] = { h = glow(cast, "BeamCylinder", ART.saturated, Vector3.new(0.9, 1, 0.9)), to = e.floor + UP * (CRACK_H * 0.5 + 0.6) }
	end
	element(cast, function(t)
		local u = lin(t, p1.at + 0.08, p1.at + 0.3)
		local hit = spike(t, p2.at, 0.03, 0.3)
		local alpha = (if t >= p1.at + 0.08 then 1 else 0) * (1 - lin(t, p2.at + 0.1, p2.at + 0.4))
		for _, j in joins do
			if j.h then
				j.h:SetColor(ART.saturated:Lerp(ART.core, hit))
			end
			setLine(j.h, paw0 + UP * 0.5, (paw0 + UP * 0.5):Lerp(j.to, u), 0.9 + 0.6 * hit, alpha)
		end
		return t < E
	end)

	-- Glass dust where the pieces land (soft volume, at the window's foot).
	if soft then
		local lobes = {}
		local nl = if reduced then 3 else 6
		for i = 1, nl do
			local phi = rad(-SPAN / 2 + SPAN * (i - 0.5) / nl)
			lobes[i] = { tok = Soft.Lobe(soft, ART.glass), p = arcC + (dir * math.cos(phi) + rgt * math.sin(phi)) * (RA - 3) }
		end
		element(cast, function(t)
			local alpha = (if t >= p2.at + 0.4 then 0.85 else 0) * (1 - lin(t, E - 0.6, E))
			for _, l in lobes do
				Soft.Place(l.tok, l.p + UP * 3, 3.4, alpha)
			end
			return t < E
		end)
	end

	-- Niagara: the swelling arm's seam embers (source, through the wind-up), the hammer flash and the window's impact
	-- star (contact), embers along the window's foot while it holds (path), shard falls from every column and fault
	-- dust where the pieces land (decay).
	at(cast, W + 0.3, function()
		speciesBurst(cast, "SeamEmbers", { at = function()
			return CFrame.new(pawPos(cast) + UP * 1.5)
		end, size = 22, loopFor = math.max(0.4, R - W - 0.3), color = { emissive = ART.saturated, dark = ART.dark } }, nil)
	end)
	at(cast, p1.at, function()
		flash(cast, paw0 + UP * 2, 44, ART.core)
		flash(cast, arcC + dir * RA + UP * 10, 64)
	end)
	at(cast, p1.at + 0.12, function()
		speciesBurst(cast, "SeamEmbers", { at = arcC + dir * (RA - 2) + UP * 4, size = 60, loopFor = 0.9, color = { emissive = ART.saturated, dark = ART.dark } }, nil)
	end)
	at(cast, p2.at, function()
		for j = 1, cols, (if reduced then 2 else 1) do
			local col = columns[j]
			shardFall(cast, col.base + col.up * 18, 60)
		end
	end)
	at(cast, p2.at + 0.45, function()
		for j = 1, cols, (if reduced then 3 else 2) do
			faultDust(cast, columns[j].base + columns[j].inward * 3, 64)
		end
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
	freeOwn(cast)
	for _, form in cast.forms do
		form.dead = true
		if form.model then
			form.model:Destroy()
			form.model = nil
		end
	end
	table.clear(cast.forms)
	if cast.soft then
		pcall(Soft.End, cast.soft)
		cast.soft = nil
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
	local cast = {
		id = payload.castId,
		k = k,
		payload = payload,
		slot = k.slot,
		beat = k.beat,
		finisher = k.finisher,
		fp = fp,
		parts = partsInfo,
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
			warn("[E04] " .. tostring(cast.slot) .. ": " .. tostring(err))
		end
	end
	table.sort(cast.events, function(a, b)
		return a.at < b.at
	end)
end

-- The hook: ground Mark CastVerbs from AbilityMechanics' plant / detonate planted (kind "Crack"). Apply plants a crack
-- in the registry (drawn hanging over its floor point for its lifetime); detonate shatters it on the detonating cast's
-- clock at that part's time (a skipped detonation, planted in an area the caster left, just clears it).
local function onVerb(payload)
	if payload.verb ~= "Mark" then
		return
	end
	local cast = payload.castId and casts[payload.castId]
	if not cast then
		return
	end
	local at = if type(payload.at) == "number" then payload.at else serverNow()
	for _, target in payload.targets or {} do
		local pos = target.from or target.to
		if target.enemyId == nil and target.ground and typeof(pos) == "Vector3" and target.echo ~= nil then
			if target.phase == "detonate" then
				if target.skipped then
					dropCrack(target.echo)
				else
					-- the detonating part's time (payload part index; else the cast's last part, Q's part 2)
					local pidx = payload.part or payload.partIndex
					local tc = nil
					for _, p in partTimes(cast) do
						if pidx == nil or p.index == pidx then
							tc = p.at
						end
					end
					tc = tc or clockOf(cast)
					shatterCrack(target.echo, cast, tc)
				end
			elseif target.phase == "apply" then
				plantCrack(target.echo, pos, at, target.duration, cast)
			end
		end
	end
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
					warn("[E04] event: " .. tostring(err))
				end
			end
			for i = #cast.elements, 1, -1 do
				local ok, alive = pcall(cast.elements[i], t)
				if not ok then
					warn("[E04] element: " .. tostring(alive))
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
	local okC, errC = pcall(stepCracks)
	if not okC then
		warn("[E04] cracks: " .. tostring(errC))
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
	if kind == "CastVerb" then
		local ok, err = pcall(onVerb, payload)
		if not ok then
			warn("[E04] verb: " .. tostring(err))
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

local MESHES = { "CrackPlane", "GlassPane", "ClawHook", "Shard", "SlabTorn", "BeamCylinder", "ClawCut3" }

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
	-- body belongs to the universal avatar cast clip: E04 writes no avatar joints; its cursed arm rides the hand.
	RunService:BindToRenderStep("FractureHoundCastPose", Enum.RenderPriority.Character.Value + 2, function()
		if next(casts) or next(hiddenModels) then
			performPets()
		end
	end)
	RunService.Heartbeat:Connect(function()
		if next(casts) or next(cues) then
			step()
		end
	end)
	local function warm()
		task.spawn(function()
			pcall(Pool.Prewarm, MESHES, 2)
		end)
		pcall(Flip.Preload, {
			{ SPECIES_LIB, "CrackFlash" }, { SPECIES_LIB, "ShardFall" }, { SPECIES_LIB, "SeamEmbers" }, { SPECIES_LIB, "FaultDust" },
			{ "Energy", "Starburst" }, { "Impact", "ImpactFlash" }, { "Impact", "DustSkirt" },
			{ "Impact", "RubbleSpray" }, { "Impact", "ShockRingGround" },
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

local studioOwner = IS_STUDIO and localPlayer and localPlayer:FindFirstChild("FractureHoundStudioBridge")
if not studioOwner then
	Species.Start()
	if IS_STUDIO and localPlayer then
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "FractureHoundStudioBridge"
		bridge.OnInvoke = function(command, args)
			if command == "debug" then
				return Species.Debug()
			elseif command == "bench" then
				-- Cost of one pet re-pose (the E paw before the shift), averaged over `n` calls on a live E04 pet.
				local model = companion(localPlayer.UserId, KIT_ID)
				if not model then
					return { error = "no E04 companion" }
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
