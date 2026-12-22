--!nonstrict
-- E02 Brickwright species hero layers (pet ability overhaul, Phase 4 batch 7, claude-ability-e02-1210). Loaded by
-- CastDirector's species loader. Template seam: S20 Rainlope (batch 5's accepted skinned module: S40/S13 seam, channel ->
-- bone map, J3 Reduced fix, K3 law 11 fix, SkySetPiece), built from the batch 7 plumbing parts with
-- tools/ability_gate/assemble.py. Decisions: D:\Roblox\SuperheroPets\ability\E02\PROGRESS.md ("Decisions").
--
-- Self-starting: listens to EchowingNet.CastFX itself and acts only while ReplicatedStorage.AbilityOverhaul is true
-- and only for casts whose abilityKit.kitId == "E02". The Cast Director draws the shared spectacle stack; this module
-- draws Brickwright's own building site: studded brick-red bricks (square-stud StudTile texture, umber outline) flicked
-- into a stack and tail-slapped over (M1), a brick grown to 30 across over the hard hat and dropped flat studs down
-- (E), a paddle tail construct that slaps the disc level (F), a wall laid course by course down the lane and toppled
-- sideways (R), and the Q: hard-hat yellow scaffolding, four brick-red arches 50 tall built from flying bricks, the
-- gold keystone tapped in and pulled out, the vault coming down inward under a warm dust sky.
-- Every hero has a white-hot core (seat flashes, mortar light), brick red or hard-hat yellow body and an umber dark
-- (outline Highlight, mortar dust).
--
-- Roster 5 (no body yet): the pet performance is keyed by the card's planned sockets (paws pair, flat tail, hard hat,
-- teeth) through BONE_MAP channels; the stand-in body is reached only through that map (Decisions, "Channel map").
-- Nothing here names the stand-in species. The avatar's body belongs to the universal avatar cast clip: E02 attaches
-- its bricks and keystone to the avatar's hand and never poses avatar joints.
--
-- Hook "Structures" (server op `siege`, L17's op reused as is): abilityKit.hook.siege = { walls, knocks, footprints,
-- plant }. Planted structures (the M1 stack, E's fallen brick) outlive their cast in a module-level registry drawn on
-- server time (stepStructures), and fall on the server's fall lane at the knocking part's time.
--
-- Every element runs on CastDirector.Clock(castId) and the server's part times; casts end on the cast clock (G19).
-- Pool geometry is acquired under the castId and quality, so the Director's End frees it. Every species part fades
-- through GroundReaction's warning factor (law 11, per-part pass plus the probe plan, K3). The Q's sky goes through the
-- shared SkySetPiece arbiter. Soft matter (mortar dust) is the shared AbilitySoftVolume over umber cores; the keystone
-- glow is AbilitySoftOrb; plain parts are textured brick (StudTile) or under 1.5 studs (plainShare <= 0.05).
--
-- Niagara: shared /Game/AbilityLib Energy and Impact effects plus four species systems from
-- /Game/AbilityLib/Species/E02 (NS_MortarBurst, NS_BrickSwarm, NS_KeystoneFlare, NS_CollapseDust), registered by the
-- generated Vfx/E02BrickwrightNiagara module as library "Brickwright" once baked.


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

-- Optional modules (pcall-guarded): the shared soft helpers (retrofit F1/F2: mortar dust is Niagara smoke over umber
-- cores, the keystone glow an orb) and PetController.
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

-- The generated species library (absent until the first bake is uploaded; every species burst is pcall-guarded and
-- the shared layers carry the move meanwhile).
do
	local vfx = Shared:FindFirstChild("Vfx")
	local generated = vfx and vfx:FindFirstChild("E02BrickwrightNiagara")
	if generated then
		-- The generated module only returns its entries; register them as AbilityLibrary.Brickwright (S05 pattern).
		local ok, entries = pcall(require, generated)
		if ok and type(entries) == "table" and next(entries) ~= nil then
			Library.Brickwright = Library.Brickwright or entries
		end
	end
end

local PetController = optional("PetController")

local KIT_ID = "E02"
-- Species art palette (Decisions): warm white-hot core, brick red bodies, deep brick shadows, umber dark (outline shells
-- and mortar dust, never near-black), hard-hat yellow scaffolding, seams and hard hat; `lime` is the ROLE edge role (pale
-- hard-hat light), `grey` the mortar dust, `gold` the keystone, `fur` the beaver brown (paddle tail).
local ART = {
	core = Color3.fromRGB(255, 240, 204),
	saturated = Color3.fromRGB(178, 52, 38),
	deep = Color3.fromRGB(122, 34, 26),
	dark = Color3.fromRGB(72, 44, 30),
	complement = Color3.fromRGB(250, 196, 28),
	lime = Color3.fromRGB(255, 226, 120),
	grey = Color3.fromRGB(150, 126, 104),
	gold = Color3.fromRGB(240, 182, 60),
	goldHot = Color3.fromRGB(255, 224, 140),
	fur = Color3.fromRGB(110, 72, 44),
	brickLit = Color3.fromRGB(204, 74, 52),
}
local SPECIES_LIB = "Brickwright"
local UP = Vector3.yAxis
local rad = math.rad
local clamp = math.clamp
local localPlayer = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local ENEMY_TAG = "BatEnemy"

-- ── Channel map (roster 5: the card's planned sockets onto the stand-in's bones; Decisions "Channel map") ──────────
-- Channels (model space, the pet faces -Z): +X pitch lifts the front; legs: +X swings a leg forward. PawL/PawR are the
-- beaver's forepaws (the pair that carries bricks and the keystone), Hat the head with its hard hat (the teeth nod rides
-- it: the stand-in has no jaw bone), Tail the flat paddle tail, HindL/HindR the braced hind legs.
-- Real body (11 Dec): BrickwrightBeaverRig. Every bone named here exists on it; HindLower{S} (absent on the stand-in)
-- takes 0.2 of the thigh's former 0.7. Bones a rig lacks are skipped by boneRigFor.
local BONE_MAP = {
	Body = { { "Body", 1 } },
	Hat = { { "Head", 1 } },
	PawL = { { "FrontL", 0.5 }, { "FrontLowerL", 0.3 }, { "FrontPawL", 0.2 } },
	PawR = { { "FrontR", 0.5 }, { "FrontLowerR", 0.3 }, { "FrontPawR", 0.2 } },
	HindL = { { "HindL", 0.5 }, { "HindLowerL", 0.2 }, { "HindPawL", 0.3 } },
	HindR = { { "HindR", 0.5 }, { "HindLowerR", 0.2 }, { "HindPawR", 0.3 } },
	Tail = { { "TailBase", 0.45 }, { "TailArc", 0.35 }, { "TailTip", 0.2 } },
}
-- Atlas / native fallback (a private build without the skinned stand-in): channel -> group name.
-- Cast socket (SOCKET_MAP): every socket move of the beaver (M1 held brick and volley, E brick rise, Q keystone) leaves
-- the forepaws, so the pet socket is the right forepaw, not CastOrigin (the rig puts CastOrigin at the muzzle).
local SOCKET_BONE = "FrontPawR"
local GROUP_MAP = { Body = "Body", Hat = "Head", PawL = "ForeL", PawR = "ForeR", HindL = "HindL", HindR = "HindR", Tail = "Tail" }
local GROUP_ORDER = { "Body", "Head", "ForeL", "ForeR", "HindL", "HindR", "Tail" }
-- ownPart's default colour when a call passes none (the kit's saturated role, never pure white).
local OWN_DEFAULT_COLOR = ART.saturated

local Species = {}

-- ── State ────────────────────────────────────────────────────────────────────────────────────────
local casts = {} -- castId -> cast
local cues = {} -- planted structures (module registry, outlive their cast): list of entries
local folder
local partFree = {}
local stats = {
	casts = 0, active = 0, peakOwnParts = 0, ownParts = 0, poseMicros = 0, poseFrames = 0, poseMaxMicros = 0,
	law11Faded = 0, forms = 0, strikes = 0, hiddenFrames = 0, structures = 0, knocks = 0, bricks = 0,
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
	folder = Workspace:FindFirstChild("BrickwrightBeaverFx")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "BrickwrightBeaverFx"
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

-- Pet performance on the rig: deltas per channel at cast time t. The beaver performs every move itself (never hidden).
-- Joints that start each move (Decisions): M1 the forepaws (a paw flick per beat, alternating; the hard hat nods the
-- brick away), the finisher the spine and tail (a half spin that brings the paddle tail round onto the stack); E both
-- forepaws and the hard hat (it rears and lifts the brick over its hat, then drives it down); F the tail (it cocks high
-- over the back, the hind legs brace, the slap pulls the spine down); R the right forepaw (trowel pats down the lane,
-- the head tracking the courses) then the left paw's shove; Q the forepaws (keystone held high, the tap, the step back
-- and the pull) then a hard-hat duck as the vault comes down.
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
		local flick = ramp(t, R - 0.03, C + 0.02) * settle
		if beat == 1 or beat == 2 then
			-- the flicking paw cocks back and snaps forward; the hard hat nods the brick away; hinds brace
			local main, other = "PawR", "PawL"
			if beat == 2 then
				main, other = "PawL", "PawR"
			end
			out[main] = pitch(-35 * load + 75 * flick) * ang(0, 0, (if beat == 1 then -10 else 10) * flick)
			out[other] = pitch(10 * load - 10 * flick)
			out.Hat = pitch(14 * load - 16 * flick)
			out.Body = CFrame.new(0, 0.3 * load, 0) * pitch(6 * load - 6 * flick) * ang(0, (if beat == 1 then 8 else -8) * flick, 0)
			out.HindL, out.HindR = pitch(-10 * flick), pitch(-10 * flick)
			out.Tail = ang(-12 * load + 8 * flick, 0, 0)
		else
			-- the finisher: a half spin from the spine brings the paddle tail round and down onto the stack
			local spin = smooth(ramp(t, W + (R - W) * 0.2, C + 0.08))
			local slap = ramp(t, R - 0.04, C + 0.04) * settle
			local back = 1 - ramp(t, C + 0.15, E - 0.05)
			out.Body = CFrame.new(0, 0.6 * math.sin(math.pi * spin), 0) * ang(0, 180 * spin * back, 0) * ang(0, 0, 10 * slap)
			out.Tail = ang(45 * load - 70 * slap, 0, 0)
			out.HindL, out.HindR = pitch(-25 * slap), pitch(-20 * slap)
			out.PawL, out.PawR = pitch(20 * load), pitch(20 * load)
			out.Hat = pitch(-10 * slap)
		end
	elseif slot == "E" then
		local lift = ramp(t, W, R - 0.1) * (1 - ramp(t, R - 0.02, R + 0.1))
		local drive = ramp(t, R - 0.05, R + 0.06) * settle
		local shake = math.sin((t - C) * 30) * ramp(t, C, C + 0.05) * (1 - ramp(t, C + 0.1, C + 0.5))
		out.Body = CFrame.new(0, 1.0 * lift - 0.3 * drive, 0.4 * lift) * pitch(34 * lift - 10 * drive)
		out.PawL, out.PawR = pitch(95 * lift - 20 * drive), pitch(95 * lift - 20 * drive)
		out.Hat = pitch(-25 * lift + 18 * drive) * ang(0, 0, 4 * shake) -- looks up under the brick, then down at the drop
		out.HindL, out.HindR = pitch(-20 * lift), pitch(-20 * lift)
		out.Tail = ang(-30 * lift + 20 * drive, 0, 0) -- the paddle props it up while it lifts
	elseif slot == "F" then
		local cock = ramp(t, W, R - 0.08) * (1 - ramp(t, R - 0.04, R + 0.03))
		local slap = ramp(t, R - 0.05, R + 0.04) * settle
		local hop = math.sin(math.pi * clamp((t - (R - 0.15)) / 0.3, 0, 1))
		out.Tail = ang(70 * cock - 60 * slap, 0, 0)
		out.Body = CFrame.new(0, 0.8 * hop, 0) * pitch(-12 * cock + 10 * slap)
		out.HindL, out.HindR = pitch(-30 * cock + 10 * slap), pitch(-30 * cock + 10 * slap)
		out.PawL, out.PawR = pitch(25 * cock - 15 * slap), pitch(25 * cock - 15 * slap)
		out.Hat = pitch(-10 * cock + 14 * slap)
	elseif slot == "R" then
		-- trowel pats down the lane (right paw, 4 quick pats over the build), then the left paw's shove topples the wall
		local build = ramp(t, R - 0.05, C + 0.55)
		local pat = math.abs(math.sin((t - R) * 22)) * build * (1 - ramp(t, C + 0.5, C + 0.6))
		local shove = ramp(t, C + 0.7, C + 0.85) * settle
		local load = ramp(t, W, R)
		out.PawR = pitch(-20 * load + 50 * pat) * ang(0, -15 * build, 0)
		out.PawL = pitch(10 * load + 60 * shove) * ang(0, 0, -25 * shove)
		out.Hat = ang(-10 * load, -20 * build * (1 - shove) + 15 * shove, 0)
		out.Body = pitch(8 * load) * ang(0, -10 * build + 12 * shove, -8 * shove)
		out.Tail = ang(15 * pat, -20 * shove, 0)
	elseif slot == "Q" then
		-- keystone held high, the tap at the release, the step back and the pull, then the duck as the vault comes down
		local rear = ramp(t, W + (R - W) * 0.45, R - 0.15)
		local tap = spike(t, R, 0.08, 0.2)
		local pullAt = C + 0.6
		local stepBack = ramp(t, C + 0.3, pullAt)
		local pull = ramp(t, pullAt, pullAt + 0.12)
		local duck = ramp(t, C + 1.0, C + 1.2) * settle
		local held = rear * (1 - pull)
		out.Body = CFrame.new(0, 1.1 * held - 0.4 * duck, 0.4 * held + 1.4 * stepBack * (1 - duck * 0.5)) * pitch(36 * held - 14 * duck)
		out.PawL = pitch(100 * held + 18 * tap - 60 * pull * (1 - duck))
		out.PawR = pitch(100 * held + 18 * tap - 60 * pull * (1 - duck))
		out.Hat = pitch(-28 * held + 30 * duck) * ang(0, 0, 4 * tap)
		out.HindL, out.HindR = pitch(-25 * held + 15 * duck), pitch(-25 * held + 15 * duck)
		out.Tail = ang(-35 * held + 30 * pull, 0, 0)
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
	rig.socket = bones[SOCKET_BONE] or bones.CastOrigin or bones.Head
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

-- E02: no multi-part creature form (S20's gazelle construct). Avatar casts carry the bricks and the keystone on the
-- avatar's hand; the pet performs on its own body. FORMS stays empty (Debug lists it).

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

-- ── Studded brick: own Block parts under the F4 StudTile texture (square studs, 1-stud pitch; a Texture child clears
-- the plain-primitive gate, owner rule 8 Dec: no modelled round studs). Textures are made once per part and follow its
-- colour and fade (L12/S37 G07 pattern). A textured part goes back to its own free list (shape "brick") so a later
-- Neon or plain request never receives a textured part.
local STUD_TILE = "rbxassetid://87617840836162"
local function studTexture(p, faces)
	if p:FindFirstChild("E02Tex") then
		return
	end
	for _, face in faces or Enum.NormalId:GetEnumItems() do
		local tx = Instance.new("Texture")
		tx.Name = "E02Tex"
		tx.Texture = STUD_TILE
		tx.Face = face
		tx.StudsPerTileU, tx.StudsPerTileV = 4, 4
		tx.Color3 = p.Color
		tx.Parent = p
	end
	local function sync()
		local want = 1 - (1 - p.Transparency) ^ 2
		for _, tx in p:GetChildren() do
			if tx:IsA("Texture") then
				tx.Transparency = want
				tx.Color3 = p.Color
			end
		end
	end
	p:GetPropertyChangedSignal("Transparency"):Connect(sync)
	p:GetPropertyChangedSignal("Color"):Connect(sync)
	sync()
end

-- A studded brick (own part, shape "brick": textured on every face, SmoothPlastic so the stud texture reads).
local function brick(cast, color, extra)
	local p = ownPart(cast, "brick", Enum.Material.SmoothPlastic, color or ART.saturated, extra)
	if p then
		studTexture(p)
		stats.bricks += 1
	end
	return p
end

-- A Model holding a structure's bricks with one umber outline Highlight (the brick world's dark outline shell, law 5).
-- Budget: at most 3 per cast (12 Highlights per cast, design).
local function outlined(cast, name, parts)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = getFolder()
	for _, p in parts do
		if p then
			p.Parent = model
		end
	end
	local hl = Instance.new("Highlight")
	hl.FillTransparency = 1
	hl.OutlineColor = ART.dark
	hl.OutlineTransparency = 0.15
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Adornee = model
	hl.Parent = model
	if cast then
		cast.models = cast.models or {}
		table.insert(cast.models, model)
	end
	return model
end

-- The cast's soft field (mortar dust on the shared helper, neutral sheets tinted umber), or nil when the helper is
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
					warn("[E02] soft: " .. tostring(err))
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

-- ── E02 shared pieces ───────────────────────────────────────────────────────────────────────────────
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

-- A pool mesh line from a to b (BeamCylinder, Truss: pivot at the base, length along +Y).
local function lineCF(a, b)
	if (b - a).Magnitude < 1e-3 then
		return CFrame.new(a)
	end
	return CFrame.lookAt(a, b) * CFrame.Angles(-math.pi / 2, 0, 0)
end

-- Camera guard (checklist 2): a structure or hanging brick near the follow camera fades to 0.2 instead of enclosing
-- it (orbiting and strafing casts swing the camera round planted structures and pet casts).
local function camClear(c, r)
	local cam = workspace.CurrentCamera
	if not cam then
		return 1
	end
	local d = (cam.CFrame.Position - c).Magnitude
	return 0.2 + 0.8 * math.clamp((d - r) / 6, 0, 1)
end

local function park(p)
	if p then
		p.CFrame = PARK
	end
end

-- Place an own brick: centre c, X along `along`, Y toward `up`, size s, opacity a (0 hides).
local function putBrick(p, c, along, up, s, a)
	if not p then
		return
	end
	if a <= 0.01 then
		p.CFrame = PARK
		return
	end
	p.Size = s
	p.CFrame = frameXY(c, along, up)
	p.Transparency = 1 - a * camClear(c, s.Magnitude * 0.5)
end

local function bezier(a, b, c, u)
	local v = 1 - u
	return a * (v * v) + b * (2 * v * u) + c * (u * u)
end

-- Seat flash where a brick or slab lands: the species MortarBurst (white-hot seat, chips, umber dust) with the shared
-- ImpactFlash standing in until the sheet exists.
local function seat(cast, pos, size, emissive)
	return speciesBurst(cast, "MortarBurst", { at = pos, size = size, color = { emissive = emissive or ART.saturated, dark = ART.dark } },
		{ "Impact", "ImpactFlash" })
end

local function dustSkirt(cast, pos, size)
	burst(cast, "Impact", "DustSkirt", { at = pos, size = size, color = { dark = ART.dark, emissive = ART.grey } })
end

-- The caster's key in the structure registry (the avatar and each pet keep their own, as the server op does).
local function cueKey(userId, kind, speciesId)
	return tostring(userId) .. ":" .. tostring(kind) .. ":" .. tostring(speciesId)
end

-- Cast clock time -> server time (the registry draws planted structures on server time).
-- The offset is taken once per cast, so a registry entry can follow its host cast's clock while that cast lives (the
-- gate's frozen holds stop the cast clock; server time would run the structure ahead of its cast).
local function toServer(cast, tc)
	if not cast.srvOff then
		cast.srvOff = serverNow() - clockOf(cast)
	end
	return tc + cast.srvOff
end

-- The registry's "now" for an entry: its host cast's clock while that cast lives, server time after.
local function entryNow(e, now)
	local h = e.host
	if h and not h.ended and h.srvOff then
		return clockOf(h) + h.srvOff
	end
	return now
end

local function vec(v)
	if typeof(v) == "Vector3" then
		return v
	end
	if type(v) == "table" then
		return Vector3.new(v[1] or v.X or 0, v[2] or v.Y or 0, v[3] or v.Z or 0)
	end
	return nil
end

-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Structure registry: planted structures outlive their cast (8 s) and fall when a later move knocks them
-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Entries come from this client's casts: the M1 stack (beat 1 lays a loose three-course stack, beat 2 tops it out
-- and plants it), E's fallen brick (a slab) and the finisher's own quick stack when no stack stands. The server's
-- hook.siege names them (walls: id, a, b, height, expiresAt) and knocks them (knocks: id, part, fall lane). Drawn on
-- server time by a pseudo cast that owns their bricks, law 11 every frame.
-- E's slab: red body, two hard-hat yellow straps, two umber end caps (lead return 1, 10 Dec)
local SLAB_COLORS = { ART.saturated, ART.complement, ART.complement, ART.dark, ART.dark }
local STACK = Vector3.new(7, 3.25, 3.6) -- one stack brick (a two-stud brick grown x3.5): four courses stand 13 tall
local regCast = {
	id = KIT_ID .. "Structures", q = "Full", own = {}, ownCount = 0, handles = {}, models = {}, events = {}, elements = {},
	floorY = 0, k = { tailUntil = math.huge },
}

local function freeOne(cast, part)
	if not part then
		return
	end
	local i = table.find(cast.own, part)
	if i then
		table.remove(cast.own, i)
		cast.ownCount -= 1
		stats.ownParts -= 1
	end
	law11Own[part] = nil
	part.CFrame = PARK
	part.Parent = getFolder()
	local shape = part:GetAttribute("Shape") or "block"
	partFree[shape] = partFree[shape] or {}
	table.insert(partFree[shape], part)
end

local function dropEntry(e)
	for _, p in e.parts or {} do
		freeOne(regCast, p)
	end
	for _, p in e.craters or {} do
		freeOne(regCast, p)
	end
	e.parts, e.craters = nil, nil
	if e.model then
		e.model:Destroy()
		e.model = nil
	end
end

local function closeTo(e, a, b)
	return (e.a - a).Magnitude < 3 and (e.b - b).Magnitude < 3
end

-- A new registry entry. kind "stack" (courses of STACK bricks, landAt[j] = server time course j seats) or "slab"
-- (one brick, length x height x depth).
local function newEntry(o)
	local e = {
		kind = o.kind, key = o.key, a = o.a, b = o.b, height = o.height, depth = o.depth, from = o.from, untilAt = o.untilAt,
		landAt = o.landAt or {}, loose = o.loose, own = o.own, host = o.host,
	}
	table.insert(cues, e)
	stats.structures += 1
	return e
end

-- The live stack of a caster (loose or planted, not knocked), or nil.
local function stackOf(key, near)
	for _, e in cues do
		if e.kind == "stack" and e.key == key and not e.knockAt then
			if not near or ((e.a + e.b) * 0.5 - near).Magnitude < 8 then
				return e
			end
		end
	end
	return nil
end

-- Name registry entries by the server's ids and set the knocks this cast makes (server fall lane, server time).
local function readStructures(cast)
	local siege = cast.siege
	if type(siege) ~= "table" then
		return
	end
	local pa = siege.plant and vec(siege.plant.a)
	local pb = siege.plant and vec(siege.plant.b)
	for _, wv in siege.walls or {} do
		local a, b = vec(wv.a), vec(wv.b)
		if a and b and wv.id and pa and pb and (pa - a).Magnitude < 0.5 and (pb - b).Magnitude < 0.5 then
			cast.plantId = wv.id -- this cast's own plant: the move script draws it and names it
			cast.plantUntil = if type(wv.expiresAt) == "number" then wv.expiresAt else nil
		elseif a and b and wv.id then
			local found = nil
			for _, e in cues do
				if e.id == wv.id or (not e.id and not e.own and closeTo(e, a, b)) then
					found = e
					break
				end
			end
			if not found then
				-- planted before this client saw it: drawn whole from now
				local long = (b - a).Magnitude >= 20
				found = newEntry({ kind = if long then "slab" else "stack", a = a, b = b, height = wv.height or 13,
					depth = if long then 15 else STACK.Z, from = serverNow(), key = "?" })
			end
			found.id = wv.id
			if type(wv.expiresAt) == "number" then
				found.untilAt = wv.expiresAt
			end
		end
	end
	local times = partTimes(cast)
	for _, k in siege.knocks or {} do
		for _, e in cues do
			if e.id == k.id and not e.knockAt then
				local tc = cast.k.contactAt
				for _, p in times do
					if p.index == k.part then
						tc = p.at
					end
				end
				e.knockAt = toServer(cast, tc)
				e.knockCast = cast.id
				e.fallDir = vec(k.footprint and k.footprint.direction)
				stats.knocks += 1
				break
			end
		end
	end
end

-- Stud-shaped craters (2 x 4 square pits) left in the floor under a slab when it falls or expires: umber floor art.
local function showCraters(e, now)
	if e.craters then
		return
	end
	e.craters = {}
	e.cratersAt = now
	local axis = flat(e.b - e.a).Unit
	local n = Vector3.new(-axis.Z, 0, axis.X)
	local mid = (e.a + e.b) * 0.5
	for i = 1, 4 do
		for j = 1, 2 do
			local p = ownPart(regCast, "block", Enum.Material.SmoothPlastic, ART.dark)
			if p then
				p.Size = Vector3.new(4.6, 0.3, 4.6)
				p.CFrame = frameXY(mid + axis * ((i - 2.5) * 7) + n * ((j - 1.5) * 7) + UP * 0.12, axis, UP)
				table.insert(e.craters, p)
			end
		end
	end
end

local function stepStructures()
	if #cues == 0 then
		return
	end
	local sNow = serverNow()
	local floorY = math.huge
	for i = #cues, 1, -1 do
		local e = cues[i]
		local now = entryNow(e, sNow)
		local over = (e.untilAt and now > e.untilAt + (if e.kind == "slab" then 1.6 else 0)) or (e.knockAt and now > e.knockAt + 1.6)
		if over then
			dropEntry(e)
			table.remove(cues, i)
			continue
		end
		if now < e.from then
			continue
		end
		local axisV = flat(e.b - e.a)
		if axisV.Magnitude < 0.5 then
			continue
		end
		local axis = axisV.Unit
		local mid = (e.a + e.b) * 0.5
		floorY = math.min(floorY, mid.Y)
		if not e.parts then
			e.parts = {}
			for j = 1, (if e.kind == "slab" then 5 else 4) do
				e.parts[j] = brick(regCast, if e.kind == "slab" then SLAB_COLORS[j] else (if j == 4 then ART.brickLit else ART.saturated))
			end
			e.model = outlined(nil, "Structure", e.parts)
		end
		-- Fall: about the base edge on the fall side (the server lane runs along the structure's normal, away from the
		-- knocking move), 88 deg with gravity; the bricks then lie, slide a little and fade. Expiry: it sinks back into
		-- the floor over its last 0.6 s. A fallen or expired slab leaves its stud craters.
		local normal = Vector3.new(-axis.Z, 0, axis.X)
		local fallDir = (e.fallDir and unitFlat(e.fallDir)) or normal
		if fallDir:Dot(normal) < 0 then
			normal = -normal
		end
		local theta, alpha, sink = 0, 1, 0
		if e.knockAt and now >= e.knockAt then
			local f = clamp((now - e.knockAt) / 0.38, 0, 1)
			theta = rad(88) * f * f
			alpha = 1 - lin(now, e.knockAt + 0.8, e.knockAt + 1.5)
			if f >= 1 and not e.landed then
				e.landed = true
				local landLine = mid + normal * (e.height * 0.6)
				local L = axisV.Magnitude
				-- the bursts ride the knocking cast while it lives (Flip ties a burst to a cast id the Director knows)
				local host = (e.knockCast and casts[e.knockCast] and not casts[e.knockCast].ended and casts[e.knockCast]) or regCast
				seat(host, landLine, math.max(26, L * 1.4))
				dustSkirt(host, landLine, math.max(24, L * 1.2))
				if e.kind == "slab" then
					showCraters(e, now)
				end
			end
		elseif e.untilAt and now > e.untilAt - 0.6 then
			sink = lin(now, e.untilAt - 0.6, e.untilAt)
			alpha = 1 - sink
			if e.kind == "slab" and sink > 0.5 then
				showCraters(e, now)
			end
		end
		local depth = e.depth or STACK.Z
		local pivot = mid + normal * (depth * 0.5) - UP * (e.height * 0.9 * sink)
		local c, s = math.cos(theta), math.sin(theta)
		local function place(p, along, h, size, k)
			-- (x, y) in the fall plane relative to the pivot edge, rotated by theta toward the fall side
			local x, y = -depth * 0.5, h
			local xr, yr = x * c + y * s, -x * s + y * c
			local slide = if e.landed then normal * (1.5 * (k or 0) * lin(now, e.knockAt + 0.38, e.knockAt + 0.7)) else Vector3.zero
			putBrick(p, pivot + axis * along + normal * xr + UP * yr + slide, axis, normal * s + UP * c, size, alpha)
		end
		if e.kind == "slab" then
			local Ls = axisV.Magnitude
			place(e.parts[1], 0, e.height * 0.5, Vector3.new(Ls, e.height, depth), 0)
			for j, sgn in { -1, 1 } do
				place(e.parts[1 + j], sgn * Ls * 0.25, e.height * 0.5, Vector3.new(2.2, e.height + 0.3, depth + 0.3), 0)
				place(e.parts[3 + j], sgn * (Ls * 0.5 + 0.2), e.height * 0.5, Vector3.new(0.5, e.height + 0.5, depth + 0.5), 0)
			end
		else
			for j, p in e.parts do
				local land = e.landAt[j]
				if land and now < land - 0.14 then
					p.CFrame = PARK
				else
					local drop = if land then 1 - smooth(lin(now, land - 0.14, land)) else 0
					place(p, if j % 2 == 0 then 0.45 else -0.45, STACK.Y * (j - 0.5) + 7 * drop, STACK, j * 0.6)
				end
			end
		end
		for _, p in e.craters or {} do
			p.Transparency = 1 - 0.9 * (1 - lin(now, e.cratersAt + 1.0, e.cratersAt + 1.6))
		end
	end
	regCast.floorY = if floorY < math.huge then floorY else 0
	law11Pass(regCast)
end

-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Moves
-- ════════════════════════════════════════════════════════════════════════════════════════════════
local M = {}

-- ── M1 Stud tap: three flicks; the stack stands (beat 2 plants it) and the finisher tail-slaps it over ─────────────────
M.M1 = function(cast)
	local k = cast.k
	local beat = cast.beat or 1
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local rgt = right(dir)
	local o = cast.casterFloor
	local reduced = qualityOf(cast) == "Reduced"
	local key = cueKey(cast.userId, cast.casterKind, cast.speciesId)
	local site = o + dir * 13
	local plant = cast.siege and cast.siege.plant
	local pa, pb = plant and vec(plant.a), plant and vec(plant.b)
	if beat == 2 and pa and pb then
		site = Vector3.new(((pa + pb) * 0.5).X, cast.floorY, ((pa + pb) * 0.5).Z)
	end
	if beat == 1 or beat == 2 then
		-- The flicked brick: held at the paw or hand (looked up every frame) through the wind-up, then flicked in an arc
		-- that grows it from a two-stud brick (2.4 long) to a stack brick (7 long) as it seats on the stack.
		local held = brick(cast, ART.saturated)
		local course = if beat == 1 then 1 else 4
		local HELD = Vector3.new(4, 2, 2) -- a real four-stud brick in the paw (lead return 2, 10 Dec)
		element(cast, function(t)
			if t < W then
				park(held)
				return true
			end
			local src = socketOf(cast)
			if t < R then
				putBrick(held, src + UP * 1.2, rgt, UP, HELD * (0.6 + 0.4 * lin(t, W, W + 0.06)), 1)
				return true
			end
			local u = lin(t, R, C + 0.02)
			if u >= 1 then
				park(held)
				return false
			end
			local top = site + UP * (STACK.Y * (course - 0.5))
			local p = bezier(src, (src + top) * 0.5 + UP * 6, top, smooth(u))
			putBrick(held, p, rgt:Lerp(dir, 0.3 * math.sin(u * math.pi)), UP, HELD:Lerp(STACK, u), 1)
			return true
		end)
		-- The stack: beat 1 lays three courses (a loose stack the registry keeps 0.9 s past the beat), beat 2 tops it
		-- out with the fourth and plants it (the registry draws it for the server's 8 s).
		if beat == 1 then
			local landAt = { [4] = math.huge }
			for j = 1, 3 do
				landAt[j] = toServer(cast, C + 0.02 + (j - 1) * 0.07)
			end
			newEntry({ kind = "stack", key = key, a = site - rgt * 3.5, b = site + rgt * 3.5, height = STACK.Y * 3, depth = STACK.Z,
				from = toServer(cast, C - 0.15), untilAt = toServer(cast, E + 0.9), landAt = landAt, loose = true, own = true, host = cast })
		else
			local e = stackOf(key, site)
			if e and pa and pb then
				e.a, e.b, e.loose, e.own = pa, pb, false, false
				e.height = plant.height or 13
				e.landAt[4] = toServer(cast, C + 0.02)
				e.untilAt = cast.plantUntil or (toServer(cast, C) + 8)
				e.id = cast.plantId
			elseif pa and pb then
				local landAt = {}
				for j = 1, 4 do
					landAt[j] = toServer(cast, C - 0.12 + j * 0.035)
				end
				local e2 = newEntry({ kind = "stack", key = key, a = pa, b = pb, height = plant.height or 13, depth = STACK.Z,
					from = toServer(cast, C - 0.3), untilAt = cast.plantUntil or (toServer(cast, C) + 8), landAt = landAt, host = cast })
				e2.id = cast.plantId
			elseif e then
				e.landAt[4] = toServer(cast, C + 0.02)
				e.untilAt = toServer(cast, E + 0.9)
			end
		end
		-- The volley (BARRAGE), lead return 2 (10 Dec): real four-and-a-half-stud bricks (brick red, a darker red every
		-- fourth, one umber outline round the set) rise from the paw in the wind-up into a hovering two-course row 6 ahead
		-- (the held frame at the release shows the row), then fly out and lie in a row: an arc across the fan (beat 1) or
		-- two lines down the short lane (beat 2), seated with small red seat bursts. No white flash of our own here.
		local n = if reduced then 4 else 8
		local perRow = 4
		local BV = Vector3.new(5, 2.5, 2.5)
		local volley = {}
		local vparts = { held }
		local rng = rngFor(cast, 11 + beat)
		for i = 1, n do
			local target, along
			if beat == 1 then
				local a = -40 + 80 * (i - 0.5) / n
				target = o + turnFlat(dir, a) * 11
				along = right(turnFlat(dir, a))
			else
				target = o + dir * (8 + 30 * (i - 0.5) / n) + rgt * (if i % 2 == 0 then 3.5 else -3.5)
				along = dir
			end
			local col, row = (i - 1) % perRow, (i - 1) // perRow
			local part = brick(cast, if i % 4 == 0 then ART.deep else ART.saturated)
			table.insert(vparts, part)
			volley[i] = { part = part, target = target, along = along,
				hover = o + dir * 9 + rgt * ((col - (perRow - 1) * 0.5) * 5.3) + UP * (4.5 + row * 2.6),
				land = C - 0.02 + (i - 1) * (if beat == 2 then 0.025 else 0.012), spin = rng:NextNumber(-1, 1), lag = (i - 1) * 0.008 }
		end
		outlined(cast, "StudTap", vparts)
		element(cast, function(t)
			if t < W then
				for _, v in volley do
					park(v.part)
				end
				return true
			end
			local src = socketOf(cast)
			local fade = 1 - lin(t, E - 0.18, E)
			for _, v in volley do
				if t < R then
					local u = smooth(lin(t, W + v.lag, R - 0.02))
					putBrick(v.part, src:Lerp(v.hover, u) + UP * (2 * math.sin(math.pi * u)), rgt, UP, BV * (0.5 + 0.5 * u), 1)
				else
					local u = lin(t, R, v.land)
					local p = bezier(v.hover, (v.hover + v.target) * 0.5 + UP * 5, v.target + UP * (BV.Y * 0.5), smooth(u))
					putBrick(v.part, p, turnFlat(v.along, 540 * (1 - u) * v.spin), UP:Lerp(dir, 0.3 * (1 - u)), BV, fade)
				end
			end
			return t < E
		end)
		at(cast, C, function()
			seat(cast, site, 12)
			for i = 1, n, (if reduced then 2 else 3) do
				seat(cast, volley[i].target, 8)
			end
		end)
		return
	end
	-- Finisher: the spin and tail slap. A planted stack the server knocks falls on the server's lane (registry); a loose
	-- stack (beat 1 only) falls with the slap; with neither, the finisher pops up its own quick stack 11 ahead in the
	-- wind-up and slaps that over (same registry draw), so the 13-tall hero is always there.
	local soft = softField(cast)
	local knockedStack = false
	for _, e in cues do
		if e.kind == "stack" and e.knockCast == cast.id then
			knockedStack = true
		end
	end
	if not knockedStack then
		local loose = stackOf(key)
		if loose and loose.loose then
			loose.knockAt = toServer(cast, C)
			loose.knockCast = cast.id
			loose.fallDir = dir
		else
			local q = o + dir * 11
			local landAt = {}
			for j = 1, 4 do
				landAt[j] = toServer(cast, W + 0.04 + j * 0.035)
			end
			local e = newEntry({ kind = "stack", key = key .. "#fin", a = q - rgt * 3.5, b = q + rgt * 3.5, height = STACK.Y * 4, depth = STACK.Z,
				from = toServer(cast, W), untilAt = toServer(cast, E + 1), landAt = landAt, loose = true, own = true, host = cast })
			e.knockAt = toServer(cast, C)
			e.knockCast = cast.id
			e.fallDir = dir
		end
	end
	-- The skidding brick wall (WALL): two courses of bricks shoved out across the 120-degree fan by the slap, from 5 to
	-- 0.78 of the fan radius on the sweep.
	local fp = cast.fp
	local p1 = partTimes(cast)[1] or { at = C, endsAt = C + 0.2 }
	local radius = (fp.radius or 25.2)
	local wall = {}
	local cols = if reduced then 4 else 7
	local skid = {}
	for i = 1, cols do
		skid[i] = mesh(cast, "BeamCylinder", ART.core, Enum.Material.Neon, Vector3.new(0.7, 1, 0.7))
	end
	for i = 1, cols do
		for j = 1, 3 do
			table.insert(wall, { part = brick(cast, if j == 3 then ART.brickLit else ART.saturated), a = -48 + 96 * (i - 0.5) / cols, j = j })
		end
	end
	element(cast, function(t)
		local u = lin(t, p1.at - 0.04, (p1.endsAt or (p1.at + 0.2)) + 0.05)
		local fade = 1 - lin(t, E - 0.22, E)
		local rise = outBack(lin(t, p1.at - 0.06, p1.at + 0.06))
		for _, w in wall do
			if t < p1.at - 0.06 then
				park(w.part)
			else
				local d = turnFlat(dir, w.a)
				local r = 5 + (radius * 0.78 - 5) * smooth(u)
				local h = 3.6 * rise
				putBrick(w.part, o + d * r + UP * (h * (w.j - 0.5)), right(d), UP, Vector3.new(math.rad(96) * r / cols * 0.95, math.max(0.2, h), 2.2), fade)
			end
		end
		-- friction: a white-hot line where each column's foot skids on the floor (the finisher's brightest value)
		local hot = fade * (1 - lin(t, E - 0.3, E - 0.1))
		for i, g in skid do
			if g then
				if t < p1.at - 0.02 or hot <= 0.02 then
					hide(g)
				else
					local d = turnFlat(dir, -48 + 96 * (i - 0.5) / cols)
					local r = 5 + (radius * 0.78 - 5) * smooth(u) + 1.2
					local half = right(d) * (math.rad(96) * r / cols * 0.45)
					local c = o + d * r + UP * 0.35
					g:SetSize(Vector3.new(0.7, (half * 2).Magnitude, 0.7))
					g:PivotTo(lineCF(c - half, c + half))
					g:SetTransparency(1 - hot)
				end
			end
		end
		return t < E
	end)
	at(cast, C, function()
		burst(cast, "Impact", "ImpactFlash", { at = o + dir * 9 + UP * 4, size = 12, color = { emissive = ART.core } })
		burst(cast, "Impact", "ShockRingGround", { at = o + dir * 6, size = radius * 1.2, color = { emissive = ART.deep, dark = ART.dark } })
	end)
	at(cast, p1.endsAt or (C + 0.2), function()
		seat(cast, o + dir * (radius * 0.75), 26, ART.complement)
	end)
	-- Mortar dust kicked up behind the skidding wall (soft volume, one bank along the fan).
	if soft then
		local lobes = {}
		local nl = if reduced then 3 else 6
		for i = 1, nl do
			lobes[i] = { tok = Soft.Lobe(soft, ART.grey), a = -44 + 88 * (i - 0.5) / nl }
		end
		element(cast, function(t)
			local u = lin(t, p1.at - 0.04, (p1.endsAt or (p1.at + 0.2)) + 0.05)
			local alpha = (if t >= p1.at - 0.04 then 0.85 else 0) * (1 - lin(t, E - 0.35, E))
			for _, l in lobes do
				local d = turnFlat(dir, l.a)
				Soft.Place(l.tok, o + d * (4 + (radius * 0.78 - 7) * smooth(u)) + UP * 2, 1.7, alpha * 0.75)
			end
			return t < E
		end)
	end
end

-- ── E Brickfall: the brick grows over the hard hat to 30 across, flips studs down and drops flat ─────────────────────
M.E = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local rgt = right(dir)
	local parts = partTimes(cast)
	local p1 = parts[1] or { at = C, footprint = cast.fp }
	local p2 = parts[2] or { at = C + 0.45 }
	local T = (p1.footprint and p1.footprint.origin) or (cast.casterFloor + dir * 24)
	local plant = cast.siege and cast.siege.plant
	local a, b = plant and vec(plant.a), plant and vec(plant.b)
	if a and b then
		T = (a + b) * 0.5
	end
	T = Vector3.new(T.X, cast.floorY, T.Z)
	local reduced = qualityOf(cast) == "Reduced"
	local soft = softField(cast) -- first, so its flush runs after every layer below
	local L, H, D = 30, 11, 15
	-- Lead return 1 (10 Dec): the brick hangs near and low so the whole brick and its fall read at the gate angle: 9
	-- ahead of the caster (about 31 from the camera), centre 11.5 (top about 20.5, inside the default frame), yawed 25
	-- deg and tipped 110 deg so its square-stud face turns toward the camera. It tumbles forward on an arc to the landing
	-- spot T (the damage footprint, unchanged) and lands flat, studs down. Slot size unchanged (30 x 11 x 15). Two
	-- hard-hat yellow straps and two umber end caps ride it (the brick isn't one flat red); one umber outline.
	-- Hang 9 ahead, slid further toward T (up to 24) until it stands 26 from the camera (a pet casting toward the
	-- camera never hangs the brick on it; at the gate camera the hang stays at 9).
	local hangAhead = 9
	local camPos = workspace.CurrentCamera and workspace.CurrentCamera.CFrame.Position
	if camPos then
		for h = 9, 24 do
			hangAhead = h
			local q = cast.casterFloor + dir * h - camPos
			if Vector3.new(q.X, 0, q.Z).Magnitude >= 26 then
				break
			end
		end
	end
	local HANG = cast.casterFloor + dir * hangAhead + UP * 11.5
	local YAW, TIP = 25, 110
	local function brickFrame(phi, yaw)
		local d2 = turnFlat(dir, yaw)
		return right(d2), UP * math.cos(rad(phi)) - d2 * math.sin(rad(phi))
	end
	-- (centre, along, up, size) at cast time t, from the wind-up to the contact
	local function brickState(t)
		if t < R - 0.24 then
			local src = socketOf(cast)
			local u = smooth(lin(t, W, R - 0.24))
			local along, up = brickFrame(TIP * u * u, YAW * u)
			return bezier(src + UP * 1.5, src + UP * 12 + dir * 2, HANG, u), along, up,
				Vector3.new(2.4, 0.9, 1.2):Lerp(Vector3.new(L, H, D), u ^ 1.4)
		elseif t < R then
			local along, up = brickFrame(TIP, YAW)
			return HANG + UP * (0.5 * math.sin(t * 9)), along, up, Vector3.new(L, H, D)
		end
		-- the tumble holds near the hang through most of the travel (the held frame reads the whole brick), then slams
		local u = lin(t, R, C)
		local along, up = brickFrame(TIP + (180 - TIP) * u * u, YAW)
		local land = T + UP * (H * 0.5)
		return bezier(HANG, (HANG + land) * 0.5 + UP * 7, land, u * u * u), along, up, Vector3.new(L, H, D)
	end
	local big = brick(cast, ART.saturated)
	local straps = { brick(cast, ART.complement), brick(cast, ART.complement) }
	local caps = { brick(cast, ART.dark), brick(cast, ART.dark) }
	outlined(cast, "Brickfall", { big, straps[1], straps[2], caps[1], caps[2] })
	element(cast, function(t)
		if t < W or t >= C then
			-- from the contact the registry draws the landed brick (a planted structure, same straps and caps)
			park(big)
			for i = 1, 2 do
				park(straps[i])
				park(caps[i])
			end
			return t < E
		end
		local c, along, up, s = brickState(t)
		local sc = s.X / L
		local vis = 1 -- putBrick applies the camera guard
		putBrick(big, c, along, up, s, vis)
		for i, sgn in { -1, 1 } do
			putBrick(straps[i], c + along * (sgn * s.X * 0.25), along, up, Vector3.new(2.2 * sc, s.Y + 0.3 * sc, s.Z + 0.3 * sc), vis)
			putBrick(caps[i], c + along * (sgn * (s.X * 0.5 + 0.2 * sc)), along, up, Vector3.new(0.5 * sc, s.Y + 0.5 * sc, s.Z + 0.5 * sc), vis)
		end
		return true
	end)
	-- The hot seam: four white-hot lines round the square-stud face. From the hang's last beat they ride that face (the
	-- leading face of the tumble, studs down at the landing), then flash on the floor round the brick's foot at contact.
	local glow = {}
	for i = 1, 4 do
		glow[i] = mesh(cast, "BeamCylinder", ART.core, Enum.Material.Neon, Vector3.new(1, 1, 1))
	end
	-- landed, the brick keeps its 25 deg yaw (three-quarter to the camera, inside the footprint disc)
	local lr, ld = right(turnFlat(dir, YAW)), turnFlat(dir, YAW)
	local offs = {
		-lr * (L * 0.5) - ld * (D * 0.5), lr * (L * 0.5) - ld * (D * 0.5),
		lr * (L * 0.5) + ld * (D * 0.5), -lr * (L * 0.5) + ld * (D * 0.5),
	}
	element(cast, function(t)
		local f
		local corners
		if t >= R - 0.06 and t < C then
			f = 0.55 + 0.45 * lin(t, R - 0.06, C)
			local c, along, up = brickState(t)
			local fwd = along:Cross(up).Unit
			local face = c + up * (H * 0.5 + 0.3)
			corners = {
				face - along * (L * 0.5) - fwd * (D * 0.5), face + along * (L * 0.5) - fwd * (D * 0.5),
				face + along * (L * 0.5) + fwd * (D * 0.5), face - along * (L * 0.5) + fwd * (D * 0.5),
			}
		else
			f = spike(t, C, 0.02, 0.45)
			local base = T + UP * 0.4
			corners = { base + offs[1], base + offs[2], base + offs[3], base + offs[4] }
		end
		for i, g in glow do
			if g then
				if f <= 0.01 then
					hide(g)
				else
					local p, q = corners[i], corners[i % 4 + 1]
					g:SetSize(Vector3.new(1, (q - p).Magnitude, 1))
					g:PivotTo(lineCF(p, q))
					g:SetTransparency(1 - f)
				end
			end
		end
		return t < E
	end)
	-- Tier 2 second set piece: the floor round it heaves into a ring of torn slabs (part 2) and a mortar-dust column
	-- 28 tall rises over the impact (soft hero: Niagara volume over an umber boulder core).
	local ring = {}
	local nr = if reduced then 4 else 8
	for i = 1, nr do
		local d = turnFlat(dir, (i - 0.5) * 360 / nr)
		ring[i] = { h = mesh(cast, "SlabTorn", if i % 2 == 0 then ART.deep else ART.saturated, Enum.Material.SmoothPlastic, Vector3.new(10, 7, 2)), d = d }
	end
	element(cast, function(t)
		local heave = outBack(lin(t, p2.at - 0.12, p2.at + 0.08)) * (1 - smooth(lin(t, p2.at + 0.4, E - 0.1)))
		for _, r in ring do
			if r.h then
				if heave <= 0.02 then
					hide(r.h)
				else
					r.h:SetSize(Vector3.new(10, 7 * heave, 2))
					r.h:PivotTo(look(T + r.d * 19, r.d) * CFrame.Angles(rad(-25), 0, 0))
				end
			end
		end
		return t < E
	end)
	if soft then
		local core = mesh(cast, "BoulderRound", Color3.fromRGB(110, 84, 64), Enum.Material.SmoothPlastic, Vector3.new(10, 7, 9))
		local col = Soft.Column(soft, { base = T, height = 28, width = 22, smoke = ART.grey, core = core, key = "edust", points = if reduced then 3 else 5 })
		element(cast, function(t)
			if t >= C then
				local grow = smooth(lin(t, C, C + 0.35))
				local alpha = 1 - lin(t, E - 0.5, E)
				Soft.ColumnStep(col, grow, alpha, nil, grow * alpha)
			end
			return t < E
		end)
	end
	-- Mortar dust sheds from under the hanging brick and streams off it as it tumbles (soft, weight cue).
	if soft then
		local shed = {}
		for i = 1, (if reduced then 3 else 6) do
			shed[i] = { tok = Soft.Lobe(soft, ART.grey), x = -12 + 24 * (i - 0.5) / (if reduced then 3 else 6), ph = i * 0.37 }
		end
		element(cast, function(t)
			local alpha = 0.75 * lin(t, R - 0.4, R - 0.2) * (1 - lin(t, C - 0.02, C + 0.04))
			if alpha <= 0 then
				for _, l in shed do
					Soft.Place(l.tok, T, 1, 0)
				end
				return t < E
			end
			local c, along = brickState(t)
			for _, l in shed do
				local fall = (t * 1.6 + l.ph) % 1
				Soft.Place(l.tok, c + along * l.x + UP * (-7 - 5 * fall), 1.9 + 0.8 * fall, alpha * (1 - 0.6 * fall))
			end
			return t < E
		end)
	end
	-- Niagara: a glint on the brick at the hang (source), the seat burst and dust wall at the landing (contact), the
	-- torn-slab rubble at the heave (decay).
	at(cast, R - 0.2, function()
		speciesBurst(cast, "KeystoneFlare", { at = HANG + UP * 4, size = 18, color = { emissive = ART.complement, dark = ART.dark } }, { "Energy", "Starburst" })
	end)
	at(cast, C, function()
		seat(cast, T, 48)
		speciesBurst(cast, "CollapseDust", { at = T, size = 56, color = { emissive = ART.complement, dark = ART.dark } }, { "Impact", "DustColumn" })
		burst(cast, "Impact", "ImpactFlash", { at = T + UP * 3, size = 26, color = { emissive = ART.core } })
		burst(cast, "Impact", "ShockRingGround", { at = T, size = 44, color = { emissive = ART.deep, dark = ART.dark } })
	end)
	at(cast, p2.at, function()
		dustSkirt(cast, T, 46)
		burst(cast, "Impact", "RubbleSpray", { at = T + UP * 2, size = 34, color = { dark = ART.dark, emissive = ART.saturated } })
	end)
	-- The landed brick is a planted structure: the registry draws it from the contact for the server's 8 s.
	if a and b then
		-- drawn at the brick's landed yaw about the server line's midpoint (the server wall line keeps its own a, b)
		local half = (b - a).Magnitude * 0.5
		local mid = (a + b) * 0.5
		local e = newEntry({ kind = "slab", key = cueKey(cast.userId, cast.casterKind, cast.speciesId), a = mid - lr * half, b = mid + lr * half, height = plant.height or H,
			depth = D, from = toServer(cast, C), untilAt = cast.plantUntil or (toServer(cast, C) + 8), host = cast })
		e.id = cast.plantId
	end
end

-- ── F Paddle grade: the paddle tail construct rears 19 tall ahead and slaps the disc level ───────────────────────────
M.F = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local o = cast.casterFloor
	local centre = (cast.fp and cast.fp.origin) or (o + dir * 6)
	centre = Vector3.new(centre.X, cast.floorY, centre.Z)
	local radius = (cast.fp and cast.fp.radius) or 16
	local reduced = qualityOf(cast) == "Reduced"
	local soft = softField(cast)
	local hinge = o + dir * 2.5 + UP * 1.2
	local PL = 18
	-- The paddle (lead return 3, 10 Dec): built, not a brown cone. Six courses of square-stud brick (two staggered
	-- bricks per course, brick red and deep red), two hard-hat yellow bands across it and an umber tip cap, one umber
	-- outline; the beaver-tail outline is wider mid-length. A white-hot spine runs its length. It rears ahead of the
	-- caster (never behind it: the camera-to-caster line stays clear).
	local NCOURSE = 6
	local courses, pparts = {}, {}
	for i = 1, NCOURSE do
		for j = 1, 2 do
			local p = brick(cast, if (i + j) % 2 == 0 then ART.saturated else ART.deep)
			table.insert(courses, { part = p, i = i, j = j })
			table.insert(pparts, p)
		end
	end
	local bands = { brick(cast, ART.complement), brick(cast, ART.complement) }
	local cap = brick(cast, ART.dark)
	table.insert(pparts, bands[1])
	table.insert(pparts, bands[2])
	table.insert(pparts, cap)
	outlined(cast, "Paddle", pparts)
	local function tailWidth(f)
		return 11 * (0.72 + 0.28 * math.sin(math.pi * f))
	end
	local spine = mesh(cast, "BeamCylinder", ART.core, Enum.Material.Neon, Vector3.new(1.1, PL, 1.1))
	element(cast, function(t)
		local grow = outBack(lin(t, W, W + 0.18))
		local fade = 1 - lin(t, E - 0.45, E - 0.1)
		if t < W or fade <= 0 then
			for _, p in pparts do
				park(p)
			end
			hide(spine)
			return t < E
		end
		-- raised to 70 deg, cocked to 85 before the release, slapped flat at the contact
		local cock = ramp(t, W + 0.1, R - 0.06)
		local slap = smooth(lin(t, R - 0.04, C))
		-- after the slap the paddle rebounds to 40 deg and holds over the graded disc (the move's held identity)
		local rebound = outBack(lin(t, C + 0.04, C + 0.3))
		local cf = look(hinge, dir) * CFrame.Angles(rad((70 + 15 * cock) * (1 - slap) + 40 * rebound), 0, 0)
		local s = math.max(0.05, grow)
		local fwd, upv, rv = cf.LookVector, cf.UpVector, cf.RightVector
		local base = cf.Position - upv * 0.8
		local seg = PL * s / NCOURSE
		for _, c in courses do
			local w = tailWidth((c.i - 0.5) / NCOURSE) * s
			local split = (if c.i % 2 == 0 then 0.12 else -0.12) * w
			local wj = if c.j == 1 then w * 0.5 + split else w * 0.5 - split
			local xc = if c.j == 1 then -w * 0.5 + wj * 0.5 else w * 0.5 - wj * 0.5
			putBrick(c.part, base + fwd * ((c.i - 0.5) * seg) + rv * xc, rv, upv, Vector3.new(wj * 0.96, 1.8, seg * 0.94), fade)
		end
		for b, at2 in { 2, 4 } do
			local w = tailWidth(at2 / NCOURSE) * s
			putBrick(bands[b], base + fwd * (at2 * seg), rv, upv, Vector3.new(w + 0.4, 2.2, 1.1 * s), fade)
		end
		putBrick(cap, base + fwd * (PL * s - 0.6 * s), rv, upv, Vector3.new(tailWidth(0.95) * s * 0.92, 2.2, 1.3 * s), fade)
		local a0, a1 = cf.Position + upv * 0.35, (cf * CFrame.new(0, 0.35, -PL * s)).Position
		if spine then
			spine:SetSize(Vector3.new(1.1, PL * s, 1.1))
			spine:PivotTo(lineCF(a0, a1))
			spine:SetTransparency(1 - fade * (if t >= C - 0.04 then 1 else 0.55))
		end
		return t < E
	end)
	-- The graded floor: a smooth umber slab disc snaps over the footprint at the contact (floor art, 0.3 thick), and a
	-- brick lip ring (ArcSegments) races out from 3 to the disc edge (the WAVE front) and settles.
	local slab = ownPart(cast, "disc", Enum.Material.SmoothPlastic, Color3.fromRGB(92, 60, 40))
	local segs = {}
	local nseg = if reduced then 8 else 16
	for i = 1, nseg do
		segs[i] = mesh(cast, "ArcSegment", if i % 2 == 0 then ART.saturated else ART.brickLit, Enum.Material.SmoothPlastic, Vector3.new(1, 3, 0.3))
	end
	local LNAT = 2.414 -- ArcSegment: ring radius per unit of Size.X (MeshKit anchors centre -> band)
	element(cast, function(t)
		local snap = lin(t, C - 0.02, C + 0.04)
		local fade = 1 - lin(t, E - 0.35, E)
		if t < C - 0.02 or fade <= 0 then
			park(slab)
			for _, g in segs do
				hide(g)
			end
			return t < E
		end
		if slab then
			local r = radius * 0.97 * (0.3 + 0.7 * smooth(snap))
			slab.Size = Vector3.new(0.3, r * 2, r * 2)
			slab.CFrame = CFrame.new(centre + UP * 0.12) * CFrame.Angles(0, 0, rad(90))
			slab.Transparency = 1 - 0.9 * fade
		end
		local ru = outBack(lin(t, C, C + 0.26))
		local r = 3 + (radius * 0.95 - 3) * math.min(1.05, ru)
		local h = 3.2 * (1 - 0.6 * lin(t, C + 0.3, E - 0.2))
		local Ls = r / LNAT
		for i, g in segs do
			if g then
				g:SetSize(Vector3.new(Ls * (16 / nseg), h, 0.18 * Ls))
				g:PivotTo(CFrame.new(centre) * CFrame.Angles(0, (i - 0.5) * 2 * math.pi / nseg, 0))
				g:SetTransparency(1 - fade)
			end
		end
		return t < E
	end)
	-- Mortar dust kicked up round the lip (soft volume, one bank).
	if soft then
		local lobes = {}
		local nl = if reduced then 4 else 8
		for i = 1, nl do
			lobes[i] = { tok = Soft.Lobe(soft, ART.grey), a = i * (2 * math.pi / nl) }
		end
		element(cast, function(t)
			local u = lin(t, C, C + 0.3)
			local alpha = (if t >= C then 1 else 0) * (1 - lin(t, C + 0.5, E))
			for _, l in lobes do
				Soft.Place(l.tok, centre + Vector3.new(math.cos(l.a), 0, math.sin(l.a)) * (4 + (radius - 6) * smooth(u)) + UP * 2, 2.3, alpha * 0.8)
			end
			return t < E
		end)
	end
	at(cast, C, function()
		local mid = hinge + dir * (PL * 0.5)
		seat(cast, mid, 34)
		burst(cast, "Impact", "ImpactFlash", { at = mid + UP * 2, size = 18, color = { emissive = ART.core } })
		burst(cast, "Impact", "ShockRingGround", { at = centre, size = radius * 2, color = { emissive = ART.deep, dark = ART.dark } })
		burst(cast, "Impact", "RubbleSpray", { at = centre + UP, size = 26, color = { dark = ART.dark, emissive = ART.saturated } })
	end)
	at(cast, C + 0.2, function()
		for i = 1, (if reduced then 2 else 4) do
			seat(cast, centre + turnFlat(dir, 45 + i * 90) * (radius - 2), 14, ART.complement)
		end
	end)
end

-- ── R Course setter: a wall laid course by course down the lane's left edge, then toppled across the lane ────────────
M.R = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local rgt = right(dir)
	local parts = partTimes(cast)
	local p1 = parts[1] or { at = C, endsAt = C + 0.5, footprint = cast.fp }
	local p2 = parts[2] or { at = C + 0.85 }
	local o = (p1.footprint and p1.footprint.origin) or cast.casterFloor
	o = Vector3.new(o.X, cast.floorY, o.Z)
	local laneLen = (p1.footprint and p1.footprint.length) or 59.5
	local laneHalf = ((p1.footprint and p1.footprint.width) or 17) * 0.5
	local reduced = qualityOf(cast) == "Reduced"
	local soft = softField(cast)
	local H, TH = 16, 2.5
	local nC = if reduced then 4 else 5
	local nB = if reduced then 6 else 8
	local x0, x1 = 3, laneLen - 1.5
	local bl = (x1 - x0) / nB
	local ch = H / nC
	-- The wall stands on the lane's left edge (from -laneHalf - 1 to the hinge) and falls right across the lane: the
	-- fallen wall spans the hinge to hinge + 16, inside the lane (law 10), and it is never end-on to the camera.
	local hingeSide = -(laneHalf - TH - 0.3)
	-- fallen, the 16-tall wall must end inside the far lane edge: its courses settle (compress) as it lands
	local squeeze = math.max(0, 1 - (laneHalf - 0.3 - hingeSide) / H)
	local hingeCF = look(o + rgt * hingeSide, dir) -- -Z down the lane, +X across it (toward the fall)
	local build0, build1 = p1.at - 0.05, (p1.endsAt or (p1.at + 0.5))
	local fall0 = p2.at - 0.36
	local bricks = {}
	local rng = rngFor(cast, 31)
	for i = 1, nC do
		for j = 1, nB do
			local stagger = if i % 2 == 0 then 0.5 else 0
			local len = if stagger > 0 and j == nB then bl * 0.5 else bl
			table.insert(bricks, {
				part = brick(cast, if (i + j) % 3 == 0 then ART.brickLit else ART.saturated),
				z = x0 + (j - 1 + stagger) * bl + len * 0.5, len = len * 0.97, y = ch * (i - 0.5),
				seatAt = build0 + (build1 - build0) * ((i - 1) + (j - 1) / nB) / nC,
				scatter = dir * rng:NextNumber(-1, 1) * (1 + 0 * rng:NextNumber(-1, 1)),
			})
		end
	end
	element(cast, function(t)
		local f = clamp((t - fall0) / 0.36, 0, 1)
		local theta = rad(90) * f * f
		local fade = 1 - lin(t, E - 0.3, E)
		local landed = lin(t, p2.at, p2.at + 0.3)
		local rot = hingeCF * CFrame.Angles(0, 0, -theta)
		for _, b in bricks do
			if t < b.seatAt - 0.12 then
				park(b.part)
			else
				local drop = 1 - smooth(lin(t, b.seatAt - 0.12, b.seatAt))
				local k = 1 - squeeze * f
				local p = rot * Vector3.new(-TH * 0.5, (b.y + 6 * drop) * k, -b.z + 3 * drop) + b.scatter * (1.2 * landed)
				putBrick(b.part, p, rot.RightVector, rot.UpVector, Vector3.new(TH, ch * 0.96 * k, b.len), fade)
			end
		end
		return t < E
	end)
	-- The mortar seams: a hard-hat yellow light line along each course top as it fills (white-hot on the top course).
	local seams = {}
	for i = 1, nC do
		seams[i] = mesh(cast, "BeamCylinder", if i == nC then ART.core else ART.lime, Enum.Material.Neon, Vector3.new(0.85, 1, 0.85))
	end
	element(cast, function(t)
		local glow = 1 - lin(t, p2.at - 0.5, p2.at - 0.36)
		for i, g in seams do
			if g then
				local c0 = build0 + (build1 - build0) * (i - 1) / nC
				local u = lin(t, c0, c0 + (build1 - build0) / nC)
				if u <= 0 or glow <= 0 then
					hide(g)
				else
					local a = (hingeCF * CFrame.new(-TH * 0.5, ch * i, -x0)).Position
					local b = (hingeCF * CFrame.new(-TH * 0.5, ch * i, -(x0 + (x1 - x0) * u))).Position
					g:SetSize(Vector3.new(0.85, math.max(0.2, (b - a).Magnitude), 0.85))
					g:PivotTo(lineCF(a, b))
					g:SetTransparency(1 - glow)
				end
			end
		end
		return t < E
	end)
	-- The floor ruptures along the lane at the build front (FISSURE): torn slabs heave across the lane and sink.
	local nf = if reduced then 3 else 6
	local fis = {}
	for i = 1, nf do
		fis[i] = {
			h = mesh(cast, "SlabTorn", if i % 2 == 0 then ART.deep else ART.saturated, Enum.Material.SmoothPlastic, Vector3.new(12, 5, 2)),
			z = x0 + (x1 - x0) * (i - 0.5) / nf, at = build0 + (build1 - build0) * (i - 0.5) / nf,
		}
	end
	element(cast, function(t)
		for _, f in fis do
			if f.h then
				local up = outBack(lin(t, f.at - 0.06, f.at + 0.06)) * (1 - smooth(lin(t, f.at + 0.3, f.at + 0.7)))
				if up <= 0.02 then
					hide(f.h)
				else
					f.h:SetSize(Vector3.new(laneHalf * 1.4, 5 * up, 2))
					f.h:PivotTo(look(o + dir * f.z + rgt * 1.5, dir) * CFrame.Angles(rad(-30), 0, 0))
				end
			end
		end
		return t < E
	end)
	-- Niagara: the brick stream rides the build front (path), seat bursts as courses close, the topple's dust bank.
	at(cast, build0, function()
		speciesBurst(cast, "BrickSwarm", { at = function()
			local u = lin(clockOf(cast), build0, build1)
			return CFrame.new((hingeCF * CFrame.new(-TH * 0.5, H * 0.5, -(x0 + (x1 - x0) * u))).Position)
		end, size = 30, loopFor = math.max(0.3, build1 - build0), color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "RubbleSpray" })
	end)
	for i = 1, nC do
		at(cast, build0 + (build1 - build0) * i / nC, function()
			seat(cast, (hingeCF * CFrame.new(-TH * 0.5, ch * i, -x1)).Position, 14, ART.complement)
		end)
	end
	if soft then
		local bank = {}
		for i = 1, (if reduced then 3 else 6) do
			bank[i] = Soft.Lobe(soft, ART.grey)
		end
		element(cast, function(t)
			local alpha = (if t >= p2.at then 1 else 0) * (1 - lin(t, p2.at + 0.5, E))
			for i, tok in bank do
				Soft.Place(tok, o + dir * (x0 + (x1 - x0) * (i - 0.5) / #bank) + rgt * (hingeSide + H * 0.55) + UP * 3, 4.5, alpha)
			end
			return t < E
		end)
	end
	at(cast, p2.at, function()
		local nb = if reduced then 2 else 4
		for i = 1, nb do
			seat(cast, o + dir * (x0 + (x1 - x0) * (i - 0.5) / nb) + rgt * (hingeSide + H * 0.5), 26)
		end
		local mid = o + dir * ((x0 + x1) * 0.5) + rgt * (hingeSide + H * 0.5)
		dustSkirt(cast, mid, 40)
		burst(cast, "Impact", "ImpactFlash", { at = mid + UP * 2, size = 20, color = { emissive = ART.core } })
	end)
end

-- ── Q Keystone drop: scaffolding, four arches 50 tall from flying bricks, the keystone, the inward collapse ─────────
-- Colossus framing (Decisions): the vault's centre stands 62 ahead (the D-XL x1.1 centre), its four rib feet on the
-- 45-degree diagonals 32 out, so the nearest foot is 39 ahead and nothing encloses or crosses the camera. The crown (50
-- up) leaves the top of the default frame while it stands (G17); the identity beat is the tap: four complete arches
-- with gold light pouring down every rib inside the scaffolding. The collapse reads whole in frame.
M.Q = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local parts = partTimes(cast)
	local lock = parts[1] or { at = C, footprint = cast.fp }
	local lean = parts[2] or { at = C + 0.75 }
	local crash = parts[3] or { at = C + 1.15 }
	local Cq = (lock.footprint and lock.footprint.origin) or (cast.casterFloor + dir * 62)
	Cq = Vector3.new(Cq.X, cast.floorY, Cq.Z)
	local reduced = qualityOf(cast) == "Reduced"
	local soft = softField(cast)
	local FOOT, CROWN, GAP = 32, 50, 3
	local pullAt = C + 0.6

	-- Sky (Tier 4): a warm brick-dust dusk over this client while the vault stands (SkySetPiece, one per client).
	local piece
	pcall(function()
		piece = SkySetPiece.Push(KIT_ID)
	end)
	cast.sky = piece
	element(cast, function(t)
		if not piece then
			return false
		end
		local dusk = smooth(lin(t, W + 0.2, W + 0.9)) * (1 - smooth(lin(t, crash.at + 0.4, E - 0.1)))
		local baseB = piece:Base("Lighting", "Brightness") or 2
		piece:Set({
			Lighting = { Brightness = baseB * (1 - 0.15 * dusk) },
			ColorCorrection = { Contrast = 0.05 * dusk, Saturation = 0.05 * dusk,
				TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(255, 234, 214), dusk) },
		})
		if t >= E then
			piece:Pop()
			return false
		end
		return true
	end)

	-- The four ribs: rib r rises from its foot on a 45-degree diagonal (1 near right, 2 far right, 3 far left, 4 near
	-- left) along a quarter ellipse to the crown gap. Voussoirs are studded brick (13 per rib at Full, 7 at Reduced),
	-- each flying in from outside the field and seating foot first.
	local diag = {}
	for r = 1, 4 do
		diag[r] = turnFlat(dir, 135 - (r - 1) * 90)
	end
	-- Rib profile: horizontal distance from the centre and height at u (0 foot, 1 crown). The pointed profile leans in
	-- from the foot (about 23 deg) and meets the crown level, so the arch's curve reads inside the default frame.
	local function ribOff(u, inset)
		inset = inset or 0
		return GAP + (FOOT - GAP - inset) * (1 - u) ^ 0.75, (CROWN - inset) * u
	end
	local samples, ribLen = { 0 }, 0
	do
		local ph, pv = ribOff(0)
		for s = 1, 64 do
			local h, v = ribOff(s / 64)
			ribLen += math.sqrt((h - ph) ^ 2 + (v - pv) ^ 2)
			samples[s + 1] = ribLen
			ph, pv = h, v
		end
	end
	local function uAtLen(f)
		local target = f * ribLen
		for s = 1, 64 do
			if samples[s + 1] >= target then
				local a, b = samples[s], samples[s + 1]
				return (s - 1 + (target - a) / math.max(b - a, 1e-6)) / 64
			end
		end
		return 1
	end
	local nV = if reduced then 7 else 13
	local VS = Vector3.new(7, 6, ribLen / nV * 1.03)
	local vous = {}
	local B0, B1 = W + 0.35, W + 1.1
	local rng = rngFor(cast, 41)
	for r = 1, 4 do
		local side = right(diag[r])
		for i = 1, nV do
			local u = uAtLen((i - 0.5) / nV)
			local hd, hv = ribOff(u)
			local p = Cq + diag[r] * hd + UP * hv
			local h2, v2 = ribOff(math.min(1, u + 0.01))
			local h1, v1 = ribOff(math.max(0, u - 0.01))
			local tangent = (diag[r] * (h2 - h1) + UP * (v2 - v1)).Unit
			local fall = Cq + diag[r] * (hd * 0.3 + rng:NextNumber(0, 4)) + side * rng:NextNumber(-4, 4)
			table.insert(vous, {
				part = brick(cast, if (i + r) % 3 == 0 then ART.brickLit else ART.saturated), r = r, i = i, p = p,
				tangent = tangent, normal = tangent:Cross(side).Unit,
				seatAt = B0 + (B1 - B0) * (i - 1) / nV + (r - 1) * 0.03,
				from = p + diag[r] * rng:NextNumber(14, 22) + UP * rng:NextNumber(-4, 8) + side * rng:NextNumber(-8, 8),
				breakAt = lean.at + (1 - i / nV) * 0.12, landAt = crash.at - 0.05 * (i / nV),
				fall = Vector3.new(fall.X, cast.floorY + 2 + rng:NextNumber(0, 3), fall.Z), spin = rng:NextNumber(-1, 1),
			})
		end
	end
	element(cast, function(t)
		local fade = 1 - lin(t, E - 0.5, E)
		local shudder = spike(t, pullAt, 0.05, 0.35) * 0.4
		local sag = smooth(lin(t, lean.at - 0.1, lean.at + 0.1)) * 2.5
		for _, v in vous do
			if t < v.seatAt - 0.25 then
				park(v.part)
			else
				local side = right(diag[v.r])
				local seatP = v.p - diag[v.r] * (sag * v.i / nV)
				local p, tan
				if t < v.breakAt then
					-- flight in, then seated (with the shudder at the pull and the sag as the arches lean in)
					local u = smooth(lin(t, v.seatAt - 0.25, v.seatAt))
					p = bezier(v.from, (v.from + seatP) * 0.5 + UP * 4, seatP, u) + UP * (shudder * math.sin(t * 60 + v.i))
					tan = v.tangent:Lerp(side, (1 - u) * 0.5)
				else
					-- the collapse: each voussoir falls inward onto the pile (crown first), tumbling
					local u = lin(t, v.breakAt, v.landAt)
					p = bezier(seatP, seatP:Lerp(v.fall, 0.4) + UP * 3, v.fall, u * u)
					tan = v.tangent:Lerp(side * v.spin + UP * 0.2, math.min(1, u * 1.5))
				end
				putBrick(v.part, p, v.normal:Cross(tan), v.normal, VS, fade)
			end
		end
		return t < E
	end)

	-- The mortar bead: a white-hot line rides each rib's growing end through the build (the build's brightest value).
	local beads = {}
	for r = 1, 4 do
		beads[r] = mesh(cast, "BeamCylinder", ART.core, Enum.Material.Neon, Vector3.new(2.2, 1, 2.2))
	end
	element(cast, function(t)
		local f1 = math.min(1, lin(t, B0 - 0.05, B1))
		local f0 = math.max(0, f1 - 0.22)
		for r, g in beads do
			if g then
				if t < B0 - 0.05 or t > B1 + 0.15 then
					hide(g)
				else
					local hdA, hvA = ribOff(uAtLen(f0), 3.4)
					local hdB, hvB = ribOff(uAtLen(f1), 3.4)
					local a = Cq + diag[r] * hdA + UP * hvA
					local b = Cq + diag[r] * hdB + UP * hvB
					g:SetSize(Vector3.new(2.2, math.max(0.2, (b - a).Magnitude), 2.2))
					g:PivotTo(lineCF(a, b))
					g:SetTransparency(0.05 + 0.9 * lin(t, B1, B1 + 0.15))
				end
			end
		end
		return t < E
	end)

	-- Scaffolding: four hard-hat yellow lattice towers (Truss, 3 segments of 16) shoot up beside the feet in the
	-- wind-up's first 0.4 s, and three girders tie the far and side towers at 30 (none across the near side).
	local towers = {}
	local nSeg = if reduced then 2 else 3
	local segH = 48 / nSeg
	for r = 1, 4 do
		local segs = {}
		for s = 1, nSeg do
			segs[s] = mesh(cast, "Truss", ART.complement, Enum.Material.SmoothPlastic, Vector3.new(5.5, segH, 5.5))
		end
		towers[r] = { base = Cq + diag[r] * (FOOT + 5), segs = segs }
	end
	local girders = {}
	if not reduced then
		for _, y in { 16, 30 } do
			for _, pair in { { 2, 3 }, { 1, 2 }, { 3, 4 } } do
				table.insert(girders, { a = pair[1], b = pair[2], y = y, h = mesh(cast, "Truss", ART.complement, Enum.Material.SmoothPlastic, Vector3.new(3, 10, 3)) })
			end
		end
	end
	element(cast, function(t)
		local sink = smooth(lin(t, crash.at, crash.at + 0.9))
		local fade = 1 - lin(t, E - 0.4, E)
		for r, tw in towers do
			for s, h in tw.segs do
				if h then
					local t0 = W + 0.02 + (s - 1) * 0.07 + (r - 1) * 0.03
					local up = smooth(lin(t, t0, t0 + 0.18))
					if up <= 0.02 or fade <= 0 then
						hide(h)
					else
						h:SetSize(Vector3.new(5.5, segH * up, 5.5))
						h:PivotTo(look(tw.base, diag[r]) * CFrame.Angles(rad(6 * sink), 0, 0) * CFrame.new(0, (s - 1) * segH * up - 29 * sink, 0))
						h:SetTransparency(1 - fade)
					end
				end
			end
		end
		local gu = smooth(lin(t, W + 0.35, W + 0.55)) * (1 - sink)
		for _, g in girders do
			if g.h then
				if gu <= 0.02 then
					hide(g.h)
				else
					local a = towers[g.a].base + UP * g.y
					local b = towers[g.b].base + UP * g.y
					local m, half = a:Lerp(b, 0.5), (b - a) * 0.5 * gu
					g.h:SetSize(Vector3.new(3, (b - a).Magnitude * gu, 3))
					g.h:PivotTo(lineCF(m - half, m + half))
					g.h:SetTransparency(1 - fade)
				end
			end
		end
		return t < E
	end)

	-- Hundreds of bricks: the species BrickSwarm loops on each rib's growing end through the build (Niagara path layer).
	for n = 1, (if reduced then 2 else 4) do
		local rr = if reduced then n * 2 - 1 else n
		at(cast, B0, function()
			speciesBurst(cast, "BrickSwarm", { at = function()
				local hd, hv = ribOff(uAtLen(lin(clockOf(cast), B0, B1)))
				return CFrame.new(Cq + diag[rr] * hd + UP * hv)
			end, size = 44, loopFor = math.max(0.3, B1 - B0 + 0.1), color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "RubbleSpray" })
		end)
	end

	-- The keystone: gold (MeshKit Keystone) with a gold glow orb, held up at the paws or hand, flown to the crown and
	-- tapped in at the release; pulled out again at pullAt and flown back to the caster.
	local stone = mesh(cast, "Keystone", ART.gold, Enum.Material.SmoothPlastic, Vector3.new(8.1, 6.5, 5.7))
	local orb
	if Orb and Orb.Ready and Orb.Ready() then
		pcall(function()
			cast.orbSet = Orb.New({ castId = cast.id, quality = qualityOf(cast), speciesId = KIT_ID, colour = ART.gold, core = ART.goldHot })
			orb = Orb.Add(cast.orbSet, { size = 6, core = 0.6, coreOff = 0.15, glow = 3.4, hero = true })
		end)
	end
	local crownP = Cq + UP * (CROWN - 3.2)
	element(cast, function(t)
		if t < R - 0.8 or t > pullAt + 0.4 then
			hide(stone)
			if orb then
				pcall(Orb.Hide, orb)
			end
			return t < E
		end
		local src = socketOf(cast)
		local p, s
		-- held up, then flown to the crown, seated by R-0.2 so the light pours as it seats; the tap spike lands at R
		if t < R - 0.58 then
			p, s = src + UP * 1.5, 0.35
		elseif t < R - 0.2 then
			local u = smooth(lin(t, R - 0.58, R - 0.2))
			p, s = bezier(src + UP * 1.5, src:Lerp(crownP, 0.5) + UP * 14, crownP, u), 0.35 + 0.65 * u
		elseif t < pullAt then
			p, s = crownP - UP * (0.4 * spike(t, R + 0.02, 0.02, 0.12)), 1
		else
			local u = smooth(lin(t, pullAt, pullAt + 0.35))
			p, s = bezier(crownP, crownP:Lerp(src, 0.5) + UP * 10, src + UP * 1.5, u), 1 - 0.65 * u
		end
		if stone then
			stone:SetSize(Vector3.new(8.1, 6.5, 5.7) * s)
			stone:PivotTo(look(p, dir))
			stone:SetTransparency(0)
		end
		if orb then
			pcall(Orb.Place, orb, p + UP * (3.2 * s), 6 * s * (1 + 0.6 * spike(t, R, 0.05, 0.3)), 0.9, 1)
		end
		return t < E
	end)

	-- Gold light pours down every rib from the crown at the tap (the identity beat's brightest value): Neon lines along
	-- each rib's inner face, lit crown to foot over 0.25 s, cooling to hard-hat yellow by the pull.
	local light = {}
	local nL = if reduced then 2 else 4
	for r = 1, 4 do
		for s = 1, nL do
			table.insert(light, { r = r, s = s, h = mesh(cast, "BeamCylinder", ART.core, Enum.Material.Neon, Vector3.new(3, 1, 3)) })
		end
	end
	-- (arc fraction f: 0 foot, 1 crown; on the rib's inner face). The light pours crown to foot in about 0.12 s from the
	-- tap, white-hot first, gold by R+0.35 and hard-hat yellow by the pull.
	local function ribPoint(r, f)
		local hd, hv = ribOff(uAtLen(f), 3.4)
		return Cq + diag[r] * hd + UP * hv
	end
	element(cast, function(t)
		local on = t >= R - 0.2 and t < lean.at + 0.1
		local glow = 1 - lin(t, R + 0.35, pullAt)
		for _, l in light do
			if l.h then
				local lit = lin(t, R - 0.2 + (l.s - 1) * 0.07 / nL, R - 0.2 + l.s * 0.07 / nL)
				if not on or lit <= 0 then
					hide(l.h)
				else
					local a = ribPoint(l.r, 1 - (l.s - 1) / nL)
					local b = ribPoint(l.r, 1 - (l.s - 1 + lit) / nL)
					l.h:SetSize(Vector3.new(3, math.max(0.2, (b - a).Magnitude), 3))
					l.h:PivotTo(lineCF(a, b))
					pcall(function()
						l.h.Part.Color = ART.core:Lerp(ART.goldHot, lin(t, R + 0.1, R + 0.35)):Lerp(ART.complement, 1 - glow)
					end)
					l.h:SetTransparency(0.05 + 0.5 * (1 - glow))
				end
			end
		end
		return t < E
	end)

	-- The collapse dust: a soft column 30 tall over the pile (umber boulder core) under the species CollapseDust bake.
	if soft then
		local core = mesh(cast, "BoulderRound", Color3.fromRGB(110, 84, 64), Enum.Material.SmoothPlastic, Vector3.new(16, 11, 14))
		local col = Soft.Column(soft, { base = Cq, height = 30, width = 34, smoke = ART.grey, core = core, key = "qdust", points = if reduced then 3 else 5 })
		element(cast, function(t)
			if t >= crash.at - 0.1 then
				local grow = smooth(lin(t, crash.at - 0.1, crash.at + 0.4))
				local alpha = 1 - lin(t, E - 0.6, E)
				Soft.ColumnStep(col, grow, alpha, nil, grow * alpha)
			end
			return t < E
		end)
	end

	-- Niagara beats: the tap (KeystoneFlare + Starburst at the crown, seat bursts at the four feet), the pull (a smaller
	-- flare), the lean (BrickSwarm falling inward), the crash (CollapseDust, shock ring, rubble, dust skirt).
	at(cast, R, function()
		speciesBurst(cast, "KeystoneFlare", { at = crownP + UP * 3, size = 40, color = { emissive = ART.gold, dark = ART.dark } }, { "Energy", "Starburst" })
		burst(cast, "Energy", "Starburst", { at = crownP + UP * 3, size = 30, color = { emissive = ART.goldHot } })
		for r = 1, 4 do
			seat(cast, Cq + diag[r] * FOOT, 22, ART.complement)
		end
	end)
	at(cast, pullAt, function()
		speciesBurst(cast, "KeystoneFlare", { at = crownP + UP * 3, size = 26, color = { emissive = ART.gold, dark = ART.dark } }, { "Energy", "Starburst" })
	end)
	at(cast, lean.at, function()
		for r = 1, (if reduced then 2 else 4) do
			speciesBurst(cast, "BrickSwarm", { at = Cq + diag[r] * 14 + UP * 26, size = 40, color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "RubbleSpray" })
		end
	end)
	at(cast, crash.at, function()
		speciesBurst(cast, "CollapseDust", { at = Cq, size = 70, color = { emissive = ART.complement, dark = ART.dark } }, { "Impact", "DustColumn" })
		seat(cast, Cq, 50)
		burst(cast, "Impact", "ShockRingGround", { at = Cq, size = 80, color = { emissive = ART.deep, dark = ART.dark } })
		burst(cast, "Impact", "RubbleSpray", { at = Cq + UP * 3, size = 46, color = { dark = ART.dark, emissive = ART.saturated } })
		dustSkirt(cast, Cq, 70)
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
	if cast.soft then
		pcall(Soft.End, cast.soft)
		cast.soft = nil
	end
	if cast.orbSet then
		pcall(Orb.End, cast.orbSet)
		cast.orbSet = nil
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
	local siege = type(hook.siege) == "table" and hook.siege or nil
	local cast = {
		id = payload.castId,
		k = k,
		payload = payload,
		slot = k.slot,
		beat = k.beat,
		finisher = k.finisher,
		fp = fp,
		parts = partsInfo,
		siege = siege,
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
		models = {},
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
	local okS, errS = pcall(readStructures, cast) -- names planted structures and sets this cast's knocks (hook.siege)
	if not okS then
		warn("[E02] structures: " .. tostring(errS))
	end
	local script_ = M[cast.slot]
	if script_ then
		local ok, err = pcall(script_, cast)
		if not ok then
			warn("[E02] " .. tostring(cast.slot) .. ": " .. tostring(err))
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
					warn("[E02] event: " .. tostring(err))
				end
			end
			for i = #cast.elements, 1, -1 do
				local ok, alive = pcall(cast.elements[i], t)
				if not ok then
					warn("[E02] element: " .. tostring(alive))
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
	local okS, errS = pcall(stepStructures)
	if not okS then
		warn("[E02] structures: " .. tostring(errS))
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

local MESHES = { "Truss", "Keystone", "Paver", "SlabTorn", "BoulderRound", "BeamCylinder", "ArcSegment", "SphereShell" }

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
	-- body belongs to the universal avatar cast clip: E02 writes no avatar joints; its bricks fly from the hand.
	RunService:BindToRenderStep("BrickwrightCastPose", Enum.RenderPriority.Character.Value + 2, function()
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
			{ SPECIES_LIB, "MortarBurst" }, { SPECIES_LIB, "BrickSwarm" }, { SPECIES_LIB, "KeystoneFlare" },
			{ SPECIES_LIB, "CollapseDust" },
			{ "Energy", "Starburst" }, { "Impact", "ImpactFlash" }, { "Impact", "DustSkirt" },
			{ "Impact", "RubbleSpray" }, { "Impact", "DustColumn" }, { "Impact", "SmokeLinger" }, { "Impact", "ShockRingGround" },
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

local studioOwner = IS_STUDIO and localPlayer and localPlayer:FindFirstChild("BrickwrightBeaverStudioBridge")
if not studioOwner then
	Species.Start()
	if IS_STUDIO and localPlayer then
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "BrickwrightBeaverStudioBridge"
		bridge.OnInvoke = function(command, args)
			if command == "debug" then
				return Species.Debug()
			elseif command == "bench" then
				-- Cost of one pet re-pose (the E paw before the shift), averaged over `n` calls on a live E02 pet.
				local model = companion(localPlayer.UserId, KIT_ID)
				if not model then
					return { error = "no E02 companion" }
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
