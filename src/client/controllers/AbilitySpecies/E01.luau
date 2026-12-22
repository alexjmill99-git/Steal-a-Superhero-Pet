--!nonstrict
-- E01 Hollowhoof species hero layers (pet ability overhaul, Phase 4 batch 7, claude-ability-e01-1210). Loaded by
-- CastDirector's species loader. Template seam: S20 Rainlope (batch 5's accepted skinned module: S40/S13 seam, channel ->
-- bone map, J3 Reduced fix, K3 law 11 fix, SkySetPiece), built from the batch 7 plumbing parts with
-- tools/ability_gate/assemble.py. Decisions: D:\Roblox\SuperheroPets\ability\E01\PROGRESS.md ("Decisions").
--
-- Self-starting: listens to EchowingNet.CastFX itself and acts only while ReplicatedStorage.AbilityOverhaul is true
-- and only for casts whose abilityKit.kitId == "E01". The Cast Director draws the shared spectacle stack; this module
-- draws Hollowhoof's own night: upright horseshoe arches of foxfire thrown off its stamps (M1), a stampede of spectral
-- flame horses down the lane with the lantern flying ahead (E), a foxfire wisp vortex drawn into the hollow collar (F),
-- the jack-o'-lantern swung on a chain of green fire and reined back (R), and the Q: night and a green moon, the
-- lantern grown to 30 across rising like a second moon, a headless smoke rider 45 tall on a ghost horse throwing a
-- pumpkin down the lane, fire pouring from the lantern's mouth and a wave of ghost hooves.
-- Every hero has a white-hot core (arch edges, the lantern's eyes and grin), foxfire yellow-green or lantern orange
-- body and a coal dark (haze, outline shells, smoke).
--
-- Roster 5 (no body yet): the pet performance is keyed by the card's planned sockets (hollow collar, mane, hooves,
-- tail) through BONE_MAP channels; the floating lantern head is this module's own socket (lanternSocket), placed from
-- the collar channel's bone. The stand-in body is reached only through that map (Decisions, "Channel map"). Nothing here
-- names the stand-in species. The avatar's body belongs to the universal avatar cast clip: E01 floats its lantern beside
-- the avatar's hand and never poses avatar joints.
--
-- Hook "Two bodies" (server op `lantern`): abilityKit.hook.lantern = { point, height, parts, corridor, footprints,
-- width }. The lantern strikes its parts from `point`; the foxfire corridor between horse and lantern is drawn as a
-- burning floor line and flashes when the lantern's part lands.
--
-- Every element runs on CastDirector.Clock(castId) and the server's part times; casts end on the cast clock (G19).
-- Pool geometry is acquired under the castId and quality, so the Director's End frees it. Every species part fades
-- through GroundReaction's warning factor (law 11, per-part pass plus the probe plan, K3). The Q's sky goes through the
-- shared SkySetPiece arbiter. Soft matter (foxfire, pumpkin fire, the rider's smoke) is the shared AbilitySoftVolume over
-- coal cores; glows are AbilitySoftOrb; the chain is AbilitySoftLine; horses are AbilityRigDouble copies of the
-- companion; plain parts are under 1.5 studs or floor art (plainShare <= 0.05).
--
-- Niagara: shared /Game/AbilityLib Energy and Impact effects plus four species systems from
-- /Game/AbilityLib/Species/E01 (NS_FoxfireBurst, NS_LanternBurst, NS_WispSpiral, NS_RiderSmoke), registered by the
-- generated Vfx/E01HollowhoofNiagara module as library "Hollowhoof" once baked.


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

-- Optional modules (pcall-guarded): the shared soft helpers (retrofit F1/F2: smoke and foxfire are Niagara volumes over
-- coal cores, the lantern glow an orb; chains are soft lines) and PetController.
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
local RigDouble = optional("AbilityRigDouble")

-- The generated species library (absent until the first bake is uploaded; every species burst is pcall-guarded and
-- the shared layers carry the move meanwhile).
do
	local vfx = Shared:FindFirstChild("Vfx")
	local generated = vfx and vfx:FindFirstChild("E01HollowhoofNiagara")
	if generated then
		-- The generated module only returns its entries; register them as AbilityLibrary.Hollowhoof (S05 pattern).
		local ok, entries = pcall(require, generated)
		if ok and type(entries) == "table" and next(entries) ~= nil then
			Library.Hollowhoof = Library.Hollowhoof or entries
		end
	end
end

local PetController = optional("PetController")

local KIT_ID = "E01"
-- Species art palette (Decisions): white-hot foxfire core, foxfire yellow-green bodies, deep green shadows, coal dark
-- (haze, outline shells, smoke; never near-black), lantern orange; `lime` is the pale foxfire edge, `pumpkin` and
-- `pumpkinDeep` the jack-o'-lantern's shell, `stem` its stem, `smoke` the rider's coal smoke.
local ART = {
	core = Color3.fromRGB(240, 255, 214),
	saturated = Color3.fromRGB(150, 226, 40),
	deep = Color3.fromRGB(70, 120, 22),
	dark = Color3.fromRGB(52, 58, 46),
	complement = Color3.fromRGB(255, 132, 24),
	lime = Color3.fromRGB(206, 255, 120),
	pumpkin = Color3.fromRGB(236, 110, 20),
	pumpkinDeep = Color3.fromRGB(150, 58, 14),
	flame = Color3.fromRGB(255, 176, 60),
	stem = Color3.fromRGB(58, 74, 30),
	smoke = Color3.fromRGB(66, 72, 60),
	moon = Color3.fromRGB(196, 255, 150),
}
local SPECIES_LIB = "Hollowhoof"
local UP = Vector3.yAxis
local rad = math.rad
local clamp = math.clamp
local localPlayer = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local ENEMY_TAG = "BatEnemy"

-- ── Channel map (roster 5: the card's planned sockets onto the stand-in's bones; Decisions "Channel map") ──────────
-- Channels (model space, the pet faces -Z): +X pitch lifts the front; legs: +X swings a leg forward. Collar is the
-- hollow collar (the empty neck the lantern floats over; the stand-in's head bone plays it), Mane the flaming mane,
-- ForeL/ForeR and HindL/HindR the hooves, Tail the tail. When the horse body lands, this map is the only edit (B6, H3).
-- Bones a rig lacks are skipped by boneRigFor.
local BONE_MAP = {
	Body = { { "Body", 1 } },
	Collar = { { "Head", 1 } },
	Mane = { { "Body", 0.15 } }, -- real body (11 Dec): no mane bone; the Head bone carries only the lantern shell
	ForeL = { { "FrontL", 0.5 }, { "FrontLowerL", 0.3 }, { "FrontPawL", 0.2 } },
	ForeR = { { "FrontR", 0.5 }, { "FrontLowerR", 0.3 }, { "FrontPawR", 0.2 } },
	HindL = { { "HindL", 0.6 }, { "HindLowerL", 0.2 }, { "HindPawL", 0.2 } },
	HindR = { { "HindR", 0.6 }, { "HindLowerR", 0.2 }, { "HindPawR", 0.2 } },
	Tail = { { "TailBase", 0.55 }, { "TailArc", 0.45 } },
}
-- The bone the floating lantern head rides above (the collar channel's first bone).
local LANTERN_BONE = "Head"
-- Real body (HollowhoofRig, 11 Dec): its jack-o'-lantern is its own shell skinned to LANTERN_BONE. While a cast runs,
-- this module's lantern performs in its place, so the shell is sunk out of sight below the floor (Collar channel).
local LANTERN_SHELL_SINK = 40
-- Atlas / native fallback (a private build without the skinned stand-in): channel -> group name.
local GROUP_MAP = { Body = "Body", Collar = "Head", Mane = "Head", ForeL = "ForeL", ForeR = "ForeR", HindL = "HindL", HindR = "HindR", Tail = "Tail" }
local GROUP_ORDER = { "Body", "Head", "ForeL", "ForeR", "HindL", "HindR", "Tail" }
-- ownPart's default colour when a call passes none (the kit's saturated role, never pure white).
local OWN_DEFAULT_COLOR = ART.saturated

local Species = {}

-- ── State ────────────────────────────────────────────────────────────────────────────────────────
local casts = {} -- castId -> cast
local cues = {} -- unused (no cross-cast cue: the lantern is drawn per cast); Debug lists it
local folder
local partFree = {}
local stats = {
	casts = 0, active = 0, peakOwnParts = 0, ownParts = 0, poseMicros = 0, poseFrames = 0, poseMaxMicros = 0,
	law11Faded = 0, forms = 0, strikes = 0, hiddenFrames = 0, horses = 0, lanterns = 0, corridors = 0,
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
	folder = Workspace:FindFirstChild("HollowhoofFx")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "HollowhoofFx"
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

-- Pet performance on the rig: deltas per channel at cast time t. The horse performs every move itself (never hidden).
-- Joints that start each move (Decisions): M1 a fore hoof (ForeR beat 1, ForeL beat 2, both on the finisher after a
-- short rear), with the collar dipping at each stamp; E the body (a rear with both fores pawing, then the charge, body
-- low and hinds driving, mane streaming); F the collar (lowered and thrust at the pack, fores braced wide, hinds dug
-- in); R the body and collar (a yaw into the swing that throws the chain, then the backward rein pull, hinds sitting);
-- Q a full rear (fores cycling) held through the lantern's rise, then the stamp down at the throw.
local function performPet(cast, t)
	local info = cast.info
	local W, R, C, E = info.windupAt, info.releaseAt, info.contactAt, info.tailUntil
	local out = {}
	local function done()
		-- the body's own lantern shell hides while the module's lantern performs (t 0..E: the lantern is drawn)
		if LANTERN_SHELL_SINK and t >= 0 and t <= E then
			out.Collar = CFrame.new(0, -LANTERN_SHELL_SINK, 0)
		end
		return out
	end
	if t < W or t > E + 0.4 then
		return done()
	end
	local slot = cast.slot
	local settle = 1 - ramp(t, E - 0.25, E + 0.35) -- everything eases back to rest over the tail's end
	local load = ramp(t, W, R) * (1 - ramp(t, R, C + 0.04))
	if slot == "M1" then
		local beat = cast.beat or 1
		local stamp = ramp(t, R - 0.04, C + 0.02) * settle
		local recoil = math.sin(math.pi * clamp((t - C) / 0.25, 0, 1)) * settle
		if beat == 1 or beat == 2 then
			local main, other = "ForeR", "ForeL"
			if beat == 2 then
				main, other = "ForeL", "ForeR"
			end
			-- the stamping hoof lifts high and drives down; the collar dips into the stamp; the hinds brace
			out[main] = pitch(70 * load - 30 * stamp)
			out[other] = pitch(-8 * load)
			out.Body = CFrame.new(0, 0.25 * load - 0.15 * stamp, 0) * pitch(8 * load - 6 * stamp) * ang(0, 0, (if beat == 1 then -5 else 5) * load)
			out.Collar = pitch(12 * load - 22 * stamp + 6 * recoil)
			out.Mane = ang(0, 0, 10 * recoil)
			out.HindL, out.HindR = pitch(-12 * stamp), pitch(-12 * stamp)
			out.Tail = ang(15 * load - 10 * stamp, 0, 0)
		else
			-- the finisher: a short rear on the hinds, both fores high, then both hooves come down together
			local rear = smooth(ramp(t, W, R - 0.02)) * (1 - ramp(t, R - 0.02, C + 0.03))
			out.Body = CFrame.new(0, 0.9 * rear - 0.2 * stamp, 0.3 * rear) * pitch(30 * rear - 8 * stamp)
			out.ForeL = pitch(85 * rear - 25 * stamp)
			out.ForeR = pitch(95 * rear - 25 * stamp)
			out.HindL, out.HindR = pitch(-25 * rear - 10 * stamp), pitch(-25 * rear - 10 * stamp)
			out.Collar = pitch(-18 * rear - 20 * stamp) * ang(0, -20 * stamp, 0) -- turns toward the lantern's bite (right)
			out.Mane = ang(0, 0, 14 * recoil)
			out.Tail = ang(30 * rear - 10 * stamp, 0, 0)
		end
	elseif slot == "E" then
		-- rear and paw (anticipation), then the charge: body low and long, hinds driving, mane streaming back
		local rear = smooth(ramp(t, W, R - 0.1)) * (1 - ramp(t, R - 0.1, R + 0.05))
		local paw = math.sin((t - W) * 16) * rear
		local run = ramp(t, R - 0.05, R + 0.05) * (1 - ramp(t, C + 0.45, C + 0.7)) * settle
		local gallop = math.sin((t - R) * 22) * run
		out.Body = CFrame.new(0, 1.2 * rear - 0.3 * run + 0.25 * math.abs(gallop), 0.3 * rear) * pitch(38 * rear - 8 * run + 4 * gallop)
		out.ForeL = pitch(80 * rear + 25 * paw + 45 * gallop)
		out.ForeR = pitch(90 * rear - 25 * paw - 45 * gallop)
		out.HindL = pitch(-30 * rear - 40 * gallop)
		out.HindR = pitch(-30 * rear + 40 * gallop)
		out.Collar = pitch(-20 * rear - 18 * run)
		out.Mane = pitch(-25 * run) * ang(0, 0, 8 * gallop)
		out.Tail = ang(35 * rear + 30 * run, 8 * gallop, 0)
	elseif slot == "F" then
		-- the collar lowers and thrusts at the pack; fores braced wide, hinds dug in; it holds while the wisps pour in
		local lower = smooth(ramp(t, W, R - 0.05))
		local thrust = ramp(t, R - 0.05, R + 0.06) * (1 - ramp(t, C + 0.5, E - 0.2)) * settle
		local hold = lower * settle
		local shake = math.sin((t - C) * 34) * ramp(t, C, C + 0.05) * (1 - ramp(t, C + 0.35, C + 0.6))
		out.Collar = pitch(-30 * hold - 12 * thrust) * ang(0, 0, 4 * shake)
		out.Body = CFrame.new(0, -0.35 * hold, -0.3 * thrust) * pitch(-10 * hold)
		out.ForeL = pitch(-15 * hold) * ang(0, 0, 12 * hold)
		out.ForeR = pitch(-15 * hold) * ang(0, 0, -12 * hold)
		out.HindL, out.HindR = pitch(20 * hold), pitch(20 * hold)
		out.Mane = ang(0, 0, 10 * shake)
		out.Tail = ang(-20 * hold, 0, 0)
	elseif slot == "R" then
		-- a yaw into the swing (the chain is held at the collar), the collar sweeping the arc right to left, then the
		-- backward rein pull at part 2 (body up and back, hinds sitting)
		local parts = info.parts or {}
		local back = (parts[2] and parts[2].at) or (C + 0.75)
		local wind = smooth(ramp(t, W, R))
		local swing = smooth(ramp(t, R - 0.05, C + 0.55))
		local pull = ramp(t, back - 0.12, back + 0.05) * settle
		local yaw = 30 * wind * (1 - swing) - 35 * swing * (1 - pull) -- out to the right, then across to the left
		out.Body = CFrame.new(0, 0.5 * pull, 0.6 * pull) * pitch(22 * pull - 4 * wind) * ang(0, yaw, -6 * swing * (1 - pull))
		out.Collar = pitch(-10 * wind + 18 * pull) * ang(0, yaw * 0.8, 0)
		out.ForeL = pitch(20 * pull + 10 * swing)
		out.ForeR = pitch(25 * pull)
		out.HindL, out.HindR = pitch(30 * pull), pitch(30 * pull)
		out.Mane = ang(0, 0, -16 * swing * (1 - pull) + 10 * pull)
		out.Tail = ang(20 * pull, -25 * swing, 0)
	elseif slot == "Q" then
		-- a full rear (fores cycling) held through the lantern's rise, then the stamp down at the throw
		local rear = smooth(ramp(t, W + 0.1, W + (R - W) * 0.55)) * (1 - ramp(t, R - 0.04, R + 0.08))
		local cycle = math.sin((t - W) * 13) * rear
		local stamp = ramp(t, R - 0.04, R + 0.06) * (1 - ramp(t, C + 0.9, E - 0.3)) * settle
		out.Body = CFrame.new(0, 1.6 * rear - 0.2 * stamp, 0.6 * rear) * pitch(55 * rear - 6 * stamp)
		out.ForeL = pitch(80 * rear + 30 * cycle - 20 * stamp)
		out.ForeR = pitch(90 * rear - 30 * cycle - 20 * stamp)
		out.HindL, out.HindR = pitch(-45 * rear - 10 * stamp), pitch(-45 * rear - 10 * stamp)
		out.Collar = pitch(-30 * rear - 15 * stamp)
		out.Mane = pitch(-20 * rear) * ang(0, 0, 10 * cycle)
		out.Tail = ang(40 * rear + 10 * stamp, 0, 0)
	end
	return done()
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

-- E01: no multi-part own-part form (S20's gazelle construct): creatures are AbilityRigDouble copies of the companion
-- (the spectral horses, the Q's ghost horse) and the rider is soft smoke. FORMS stays empty (Debug lists it).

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

-- The cast's soft field (foxfire, pumpkin fire and coal smoke on the shared helper; the species sheets once baked,
-- the neutral Soft sheets until then), or nil when the helper is missing. Call it before the move adds any element:
-- elements run last-added first, so its flush runs after every layer.
local function softField(cast)
	if cast.soft == nil then
		cast.soft = false
		if Soft and Soft.Ready and Soft.Ready() then
			local floorY = cast.floorY
			local lib = Library[SPECIES_LIB]
			local own = lib and lib.RiderSmoke
			cast.soft = Soft.New({
				castId = cast.id,
				quality = qualityOf(cast),
				speciesId = KIT_ID,
				floorY = floorY,
				library = if own then SPECIES_LIB else nil,
				smoke = if own then "RiderSmoke" else nil,
				hot = if own then "RiderSmoke" else nil, -- its emissive pass: glowing folds
				hotTint = ART.saturated,
				warning = function(pos)
					return law11Factor(pos, floorY)
				end,
				onError = function(err)
					warn("[E01] soft: " .. tostring(err))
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

-- Foxfire flame style (yellow-green, hero = true: the gate counts the flame volume toward hero height).
local function foxStyle(cast, name, cell, colour)
	local soft = softField(cast)
	if not soft then
		return nil
	end
	cast.flameStyles = cast.flameStyles or {}
	local key = name .. (cell or 0)
	if not cast.flameStyles[key] then
		cast.flameStyles[key] = Soft.FlameStyle(soft, key, { cell = cell or 12, colour = colour or ART.saturated, life = 0.6, gap = 0.1, hero = true })
	end
	return cast.flameStyles[key]
end

-- A set of flame points (one group per body) placed every frame with place(points, alpha).
local function flamePoints(cast, n, name, cell, colour, group)
	local soft = softField(cast)
	local style = foxStyle(cast, name, cell, colour)
	local pts = {}
	if soft and style then
		for i = 1, n do
			pts[i] = Soft.Flame(soft, style, group or name)
		end
	end
	return pts
end

-- The cast's soft line set (the foxfire chain), or nil.
local function lineSet(cast)
	if cast.lines == nil then
		cast.lines = false
		if Line and Line.Ready and Line.Ready() then
			local floorY = cast.floorY
			cast.lines = Line.New({
				castId = cast.id,
				quality = qualityOf(cast),
				speciesId = KIT_ID,
				floorY = floorY,
				colour = { emissive = ART.saturated, core = ART.core, dark = ART.dark },
				warning = function(pos)
					return law11Factor(pos, floorY)
				end,
				onError = function(err)
					warn("[E01] line: " .. tostring(err))
				end,
			})
		end
	end
	return cast.lines or nil
end

-- The cast's orb set (the lantern's inner glow, the green moon), or nil.
local function orbSet(cast)
	if cast.orbSet == nil then
		cast.orbSet = false
		if Orb and Orb.Ready and Orb.Ready() then
			cast.orbSet = Orb.New({
				castId = cast.id,
				quality = qualityOf(cast),
				speciesId = KIT_ID,
				colour = ART.complement,
				core = ART.core,
				tint = ART.flame,
				onError = function(err)
					warn("[E01] orb: " .. tostring(err))
				end,
			})
		end
	end
	return cast.orbSet or nil
end

-- ── Spectral horses: frozen copies of the companion's own body (AbilityRigDouble), recoloured as foxfire ghosts ──
-- One snapshot per client and pose key; copies per cast (destroyed at endCast). nil when no companion body exists
-- (an avatar cast with no pet in the world): the move keeps its arches and flames.
local ghostSnaps = {}
-- The caster's companion: by species, else the owner's companion (an avatar cast's speciesId is the kit or the
-- stand-in's id, Studio 11 Dec: the E herd found no model on the stand-in).
local function companionOf(cast)
	local model = cast.model or companion(cast.userId, cast.speciesId)
	if model then
		return model
	end
	local folder = Workspace:FindFirstChild("EchowingCompanions")
	local owner = Players:GetPlayerByUserId(cast.userId)
	local want = owner and owner:GetAttribute("AbilityFixturePet")
	local first
	for _, m in (folder and folder:GetChildren()) or {} do
		if m:IsA("Model") and m:GetAttribute("OwnerUserId") == cast.userId then
			if want and m:GetAttribute("SpeciesId") == want then
				return m
			end
			first = first or m
		end
	end
	return first
end

local function ghostSnapshot(cast, poseKey, pose)
	if not RigDouble then
		return nil
	end
	local model = companionOf(cast)
	if not model then
		return nil
	end
	local key = model:GetFullName() .. "|" .. (poseKey or "")
	local snap = ghostSnaps[key]
	if snap and snap.model and snap.model.Parent ~= nil then
		return snap
	end
	local ok, s = pcall(RigDouble.Snapshot, model, { pose = pose, parent = getFolder() })
	if not ok or not s then
		return nil
	end
	for _, entry in s.parts do
		local p = entry.part
		for _, child in p:GetChildren() do
			if child:IsA("SurfaceAppearance") or child:IsA("Decal") or child:IsA("Texture") then
				child:Destroy()
			end
		end
		if p:IsA("MeshPart") then
			pcall(function()
				p.TextureID = ""
			end)
		end
		p.Material = Enum.Material.Neon
		-- Studio 11 Dec: solid foxfire ghosts (no translucent hero). Deep green (70,120,22) read darker than the lime
		-- floor and lost the brightest 5%; the saturated 150,226,40 glowed pale yellow (no pale hero): a mid foxfire green
		p.Color = Color3.fromRGB(118, 196, 30)
		entry.alpha = 0.08
	end
	s.model.Parent = nil
	ghostSnaps[key] = s
	return s
end

local function ghostCopy(cast, snap)
	if not snap then
		return nil
	end
	local ok, d = pcall(RigDouble.Copy, snap, { parent = getFolder() })
	if not ok or not d then
		return nil
	end
	cast.doubles = cast.doubles or {}
	table.insert(cast.doubles, d)
	stats.horses += 1
	return d
end

-- Place a ghost: foot centre `foot`, facing `face`, height `h` studs, opacity a (0 hides), law 11 at its foot.
local function placeGhost(cast, d, foot, face, h, a, tilt)
	if not d then
		return
	end
	if a <= 0.01 then
		pcall(RigDouble.Place, d, PARK, 1)
		return
	end
	local scale = h / math.max(0.5, d.height or 1) -- Double.height is the body's height at scale 1 (the pet's size)
	local frame = CFrame.lookAlong(foot, unitFlat(face)) * (tilt or CFrame.identity)
	pcall(RigDouble.Place, d, frame, scale)
	-- SetAlpha adds transparency over each part's base (0.35): 0 = the ghost at its base opacity
	pcall(RigDouble.SetAlpha, d, 1 - a)
	for _, e in d.parts do
		law11Part(e.part, cast.floorY) -- law 11 per part (every frame the ghost is placed)
	end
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

-- ── E01 shared pieces ───────────────────────────────────────────────────────────────────────────────
-- A pool mesh line from a to b (BeamCylinder: pivot at the base, length along +Y).
local function lineCF(a, b)
	if (b - a).Magnitude < 1e-3 then
		return CFrame.new(a)
	end
	return CFrame.lookAt(a, b) * CFrame.Angles(-math.pi / 2, 0, 0)
end

local function camFlat(p)
	return unitFlat(cameraPos() - p)
end

local function bezier(a, b, c, u)
	local v = 1 - u
	return a * (v * v) + b * (2 * v * u) + c * (u * u)
end

local function fire(cast, effect, pos, size, emissive, fallback)
	return speciesBurst(cast, effect, { at = pos, size = size, color = { emissive = emissive or ART.saturated, dark = ART.dark } }, fallback)
end

-- Foxfire contact: the species FoxfireBurst (green flame and coal smoke) with the shared ImpactFlash standing in.
local function foxBurst(cast, pos, size)
	fire(cast, "FoxfireBurst", pos, size, ART.saturated, { "Impact", "ImpactFlash" })
end

-- Lantern contact: the species LanternBurst (orange fire and sparks) with the shared Starburst standing in.
local function lanternBurst(cast, pos, size)
	fire(cast, "LanternBurst", pos, size, ART.complement, { "Energy", "Starburst" })
end

local function groundRing(cast, pos, size)
	burst(cast, "Impact", "ShockRingGround", { at = pos, size = size, color = { emissive = ART.deep, dark = ART.dark } })
end

-- ── The horseshoe arch: an upright foxfire crescent (tips on the floor: a horseshoe), white-hot leading edge, coal
-- haze behind, foxfire flame points along its crown. placeArch(a, floorPos, facing, s, fade) every frame; s = 0 hides.
local function newArch(cast, w, h, flames, cell)
	local reduced = qualityOf(cast) == "Reduced"
	local a = {
		w = w,
		h = h,
		body = mesh(cast, "CrescentThick", ART.saturated, Enum.Material.Neon, Vector3.new(w, w * 0.08, h)),
		edge = mesh(cast, "CrescentThin", ART.core, Enum.Material.Neon, Vector3.new(w * 1.05, w * 0.03, h * 1.04)),
		back = if reduced then nil else haze(cast, "CrescentThick", Vector3.new(w * 1.12, w * 0.1, h * 1.1)),
		flames = flamePoints(cast, if reduced then math.max(2, (flames or 6) // 2) else (flames or 6), "arch", cell or 12),
	}
	stats.strikes += 1
	return a
end

local function hideArch(a)
	hide(a.body)
	hide(a.edge)
	hide(a.back)
	for _, f in a.flames do
		Soft.Place(f, PARK.Position, 0.1, 0)
	end
end

-- Studio 11 Dec: a pooled crescent's pivot is its curvature centre (1.1 x its height beyond the band), so the arch is
-- placed by its mesh centre: tips on the floor, crown at h.
local function placeCentred(h, centreCF)
	h:PivotTo(centreCF * CFrame.new(h.pivotLocal or Vector3.zero))
end

local function placeArch(a, pos, facing, s, fade)
	if (s or 0) <= 0.02 or (fade or 0) <= 0.01 then
		hideArch(a)
		return
	end
	local w, h = a.w * s, a.h * s
	local f = unitFlat(facing)
	if a.body then
		a.body:SetSize(Vector3.new(w, a.w * 0.08 * s, h))
		placeCentred(a.body, archFrame(pos + UP * (h * 0.5), f))
		a.body:SetTransparency(1 - fade)
	end
	if a.edge then
		-- the white-hot edge is a thin rim just behind the body (only its outer contour shows), never the hold
		a.edge:SetSize(Vector3.new(w * 1.05, a.w * 0.03 * s, h * 1.04))
		placeCentred(a.edge, archFrame(pos - f * (0.3 * s) + UP * (h * 0.52), f))
		a.edge:SetTransparency(1 - fade)
	end
	if a.back then
		a.back:SetSize(Vector3.new(w * 1.14, a.w * 0.1 * s, h * 1.12))
		placeCentred(a.back, archFrame(pos - f * (0.9 * s) + UP * (h * 0.56), f))
		a.back:SetTransparency(1 - 0.55 * fade)
	end
	local n = #a.flames
	local r = right(f)
	for i, tok in a.flames do
		local th = math.pi * (i - 0.5) / n
		local p = pos + r * (math.cos(th) * w * 0.46) + UP * (math.sin(th) * h * 0.92)
		Soft.Place(tok, p, 1.5 * s, fade)
	end
end

-- ── The jack-o'-lantern (the horse's floating head): five pumpkin lobes (BoulderRound, outlined), a stem, two
-- triangle eyes and a grin (Neon, white-hot to lantern orange), an inner glow (orb) and a crown of foxfire.
-- placeJack(j, centre, diameter, faceDir, grin 0..1 open, alpha); hideJack(j).
local function newJack(cast, crown)
	local reduced = qualityOf(cast) == "Reduced"
	local j = { lobes = {}, eyes = {}, flames = {} }
	for i = 1, (if reduced then 4 else 5) do
		j.lobes[i] = mesh(cast, "BoulderRound", if i % 2 == 0 then ART.pumpkinDeep else ART.pumpkin, Enum.Material.SmoothPlastic, Vector3.new(1, 1, 1))
	end
	j.stem = mesh(cast, "Menhir", ART.stem, Enum.Material.SmoothPlastic, Vector3.new(1, 1, 1))
	for i = 1, 2 do
		j.eyes[i] = acquire(cast, "Shard", { material = Enum.Material.Neon, color = ART.core, transparency = 0, outline = false, size = Vector3.new(1, 1, 1) })
	end
	j.grin = acquire(cast, "CrescentThick", { material = Enum.Material.Neon, color = ART.flame, transparency = 0, outline = false, size = Vector3.new(1, 0.1, 0.4) })
	local set = orbSet(cast)
	j.glow = set and Orb.Add(set, { size = 6, core = 0.5, coreOff = 0.2, glow = 2.6, hero = true }) or nil
	if crown ~= false then
		j.flames = flamePoints(cast, if reduced then 2 else 3, "crown", 14, ART.saturated, "crown" .. tostring(j))
	end
	stats.lanterns += 1
	return j
end

local function hideJack(j)
	for _, h in j.lobes do
		hide(h)
	end
	hide(j.stem)
	for _, h in j.eyes do
		hide(h)
	end
	hide(j.grin)
	if j.glow then
		pcall(Orb.Hide, j.glow)
	end
	for _, f in j.flames do
		Soft.Place(f, PARK.Position, 0.1, 0)
	end
end

local function placeJack(j, c, D, face, grin, alpha)
	if D <= 0.05 or alpha <= 0.01 then
		hideJack(j)
		return
	end
	local f = unitFlat(face)
	local r = f:Cross(UP).Unit
	local n = #j.lobes
	for i, h in j.lobes do
		if h then
			local a = (i - 0.5) / n * math.pi * 2 + 0.3
			local off = (r * math.cos(a) + f * math.sin(a)) * D * 0.19
			local size = Vector3.new(D * 0.66, D * 0.86, D * 0.6)
			h:SetSize(size)
			h:PivotTo(CFrame.lookAlong(c + off - UP * (size.Y * 0.5), (r * math.cos(a) + f * math.sin(a))))
			h:SetTransparency(1 - alpha)
		end
	end
	if j.stem then
		j.stem:SetSize(Vector3.new(D * 0.13, D * 0.22, D * 0.13))
		j.stem:PivotTo(CFrame.lookAlong(c + UP * (D * 0.36), r) * CFrame.Angles(0, 0, rad(12)))
		j.stem:SetTransparency(1 - alpha)
	end
	local fc = c + f * (D * 0.43)
	for i, h in j.eyes do
		if h then
			local side = if i == 1 then -1 else 1
			h:SetSize(Vector3.new(D * 0.15, D * 0.17, D * 0.06) * (j.eyeScale or 1))
			h:PivotTo(CFrame.fromMatrix(fc + UP * (D * 0.05) + r * (side * D * 0.16), r, UP) * CFrame.Angles(0, 0, rad(180)))
			h:SetTransparency(1 - alpha)
		end
	end
	if j.grin then
		local open = 0.35 + 0.65 * clamp(grin or 0, 0, 1)
		local size = Vector3.new(D * 0.52, D * 0.05, D * 0.2 * open * (j.grinScale or 1))
		j.grin:SetSize(size)
		-- X across the face, Y out of the face, Z up: the crescent's tips point up (a grin)
		j.grin:PivotTo(CFrame.fromMatrix(fc - UP * (D * 0.06), r, f))
		j.grin:SetTransparency(1 - alpha)
		j.grin:SetColor(ART.flame:Lerp(ART.core, (j.hot or 0.5) * clamp(grin or 0, 0, 1)))
	end
	if j.glow then
		pcall(Orb.Place, j.glow, c + f * (D * 0.12), D * 0.62, 0.35 * alpha, 0.6 * alpha)
	end
	for i, tok in j.flames do
		local a = (i - 1) / math.max(1, #j.flames) * math.pi * 2
		Soft.Place(tok, c + UP * (D * 0.42) + (r * math.cos(a) + f * math.sin(a)) * (D * 0.16), D * 0.18, alpha)
	end
end

-- Where the lantern floats when it is home: over the collar bone on the pet, above and right of the hand on the avatar.
local function lanternHome(cast)
	if cast.casterKind == "pet" then
		local model = companionOf(cast)
		if model then
			local rig = rigFor(model)
			local entries = rig and rig.map and rig.map.Collar
			local bone = entries and entries[1] and entries[1].bone
			for _, e in entries or {} do
				if e.bone and e.bone.Name == LANTERN_BONE then
					bone = e.bone
				end
			end
			if bone and bone:IsA("Bone") then
				-- the lantern bone's rest place on its moving parent (the real body sinks its own lantern shell out
				-- of sight while this lantern performs, so the bone's posed position is not the home)
				local parent = bone.Parent
				local cf = if parent and parent:IsA("Bone") then parent.TransformedWorldCFrame * bone.CFrame else bone.TransformedWorldCFrame
				return cf.Position + UP * 2.6 + cast.dir * 0.8
			end
			local ok, pivot = pcall(model.GetPivot, model)
			if ok then
				return pivot.Position + UP * 4 + cast.dir * 1.5
			end
		end
		return casterNow(cast) + UP * 6
	end
	return socketOf(cast) + UP * 2.2 + right(cast.dir) * 1.6
end

-- The lantern's strike point for this cast (hook.lantern, floor) and its floating height.
local function lanternAt(cast)
	local l = cast.lantern
	return l.point + UP * l.height, l.point
end

-- The foxfire corridor between the horse and the lantern: a burning floor line (Neon BeamCylinder over a coal haze
-- strip) with flame points along it; it flashes when the lantern's part lands. from(t) and to(t) give its ends.
local function corridor(cast, from, to, showAt, flashAt, untilT)
	local reduced = qualityOf(cast) == "Reduced"
	local lineM = mesh(cast, "BeamCylinder", ART.saturated, Enum.Material.Neon, Vector3.new(1, 1, 1))
	local under = acquire(cast, "BeamCylinder", { material = Enum.Material.SmoothPlastic, color = ART.dark, transparency = 0.5, outline = false, size = Vector3.new(1, 1, 1) })
	local flames = flamePoints(cast, if reduced then 3 else 6, "corridor", 10, ART.saturated, "corridor")
	stats.corridors += 1
	element(cast, function(t)
		if t < showAt or t > untilT then
			hide(lineM)
			hide(under)
			for _, tok in flames do
				Soft.Place(tok, PARK.Position, 0.1, 0)
			end
			return t <= untilT
		end
		local a0, b0 = from(t), to(t)
		local a = Vector3.new(a0.X, cast.floorY + 0.25, a0.Z)
		local b = Vector3.new(b0.X, cast.floorY + 0.25, b0.Z)
		local grow = smooth(lin(t, showAt, showAt + 0.15))
		local flash = spike(t, flashAt, 0.05, 0.45)
		local fade = 1 - lin(t, untilT - 0.3, untilT)
		local bb = a:Lerp(b, grow)
		local w = 0.7 + 1.1 * flash
		if lineM then
			lineM:SetSize(Vector3.new(w, (bb - a).Magnitude, w))
			lineM:PivotTo(lineCF(a, bb))
			lineM:SetColor(ART.saturated:Lerp(ART.core, flash))
			lineM:SetTransparency(1 - (0.45 + 0.55 * flash) * fade)
		end
		if under then
			under:SetSize(Vector3.new(3.2, (bb - a).Magnitude, 0.3))
			under:PivotTo(lineCF(a - UP * 0.1, bb - UP * 0.1))
			under:SetTransparency(1 - 0.55 * fade)
		end
		for i, tok in flames do
			local u = (i - 0.5) / #flames
			Soft.Place(tok, a:Lerp(bb, u) + UP * 1.2, 1.2 + 0.8 * flash, fade * (0.5 + 0.5 * flash) * (if u <= grow then 1 else 0))
		end
		return true
	end)
end

-- The foxfire chain (soft line path) from the collar socket to the lantern, sagging by `sag`.
local function chainPath(cast, legs)
	local set = lineSet(cast)
	if not set then
		return nil
	end
	local ok, path = pcall(Line.Path, set, legs, { width = 3.6 })
	return if ok then path else nil
end

local function poseChain(path, a, b, sag, alpha, t)
	if not path then
		return
	end
	local pts = {}
	local n = 7
	for i = 0, n - 1 do
		local u = i / (n - 1)
		local p = a:Lerp(b, u) - UP * (sag * 4 * u * (1 - u))
		pts[i + 1] = p
	end
	pcall(Line.PosePath, path, pts, { alpha = alpha, width = 3.6, body = 0.9, t = t })
end

local function hideChain(path)
	if path then
		pcall(Line.HidePath, path)
	end
end

-- A second orb set in foxfire green with a white-hot core (the lantern's set is orange): the Q moon and the F hole.
local function greenOrbs(cast)
	if cast.moonSet == nil then
		cast.moonSet = false
		if Orb and Orb.Ready and Orb.Ready() then
			local okM, setM = pcall(Orb.New, { castId = cast.id, quality = qualityOf(cast), speciesId = KIT_ID, colour = ART.deep, core = ART.core, tint = ART.saturated })
			cast.moonSet = okM and setM or false
		end
	end
	return cast.moonSet or nil
end

local M = {}

-- ── M1 Ember hoof: three stamps throwing horseshoe arches of foxfire; the lantern bites on the finisher ─────────────
M.M1 = function(cast)
	local k = cast.k
	local beat = cast.beat or 1
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local rgt = right(dir)
	local o = cast.casterFloor
	softField(cast)
	local jack = newJack(cast)
	local parts = partTimes(cast)
	-- the lantern: home over the collar (or the hand), facing the camera; on the finisher it swings round the right flank
	-- on a short foxfire chain and bites at the lantern point
	local Lh, Lf = lanternAt(cast)
	local biteAt = (parts[2] and parts[2].at) or (C + 0.12)
	local chain = if beat == 3 then chainPath(cast, 4) else nil
	element(cast, function(t)
		if t > E then
			hideJack(jack)
			hideChain(chain)
			return false
		end
		local home = lanternHome(cast)
		local fade = 1 - lin(t, E - 0.15, E)
		if beat ~= 3 then
			local bob = math.sin(t * 6) * 0.25
			local nod = spike(t, C, 0.05, 0.25)
			placeJack(jack, home + UP * (bob - 0.6 * nod), 3.6, camFlat(home), 0.2 + 0.6 * nod, fade)
			return true
		end
		local u = smooth(lin(t, R - 0.08, biteAt))
		local back = smooth(lin(t, biteAt + 0.2, E - 0.05))
		local swingMid = o + dir * 6 + rgt * 14 + UP * 7
		local p = bezier(home, swingMid, Lh, u):Lerp(home, back)
		local bite = spike(t, biteAt, 0.04, 0.16)
		local D = 3.6 + 4.4 * u * (1 - back)
		local face = if u > 0.5 and back < 0.5 then unitFlat(Lf - o) else camFlat(p)
		placeJack(jack, p - UP * bite * 1.2, D, face:Lerp(camFlat(p), 0.4), 1 - bite, fade)
		poseChain(chain, home, p, 1.5, (u > 0.05 and back < 0.95) and 1 or 0, t)
		return true
	end)
	if beat == 3 then
		at(cast, biteAt, function()
			lanternBurst(cast, Lh - UP * 1.5, 12)
			groundRing(cast, Lf, 16)
		end)
		corridor(cast, function()
			return casterNow(cast)
		end, function()
			return Lf
		end, biteAt - 0.06, biteAt, E)
	end
	-- the horseshoe arches: beat 1 three fanned across the 140-degree fan, beat 2 one racing down the short lane,
	-- the finisher one great arch over the whole fan; each born at the stamping hoof and thrown out
	local specs = {}
	if beat == 1 then
		for _, a in { -40, 0, 40 } do
			table.insert(specs, { d = turnFlat(dir, a), from = 3, to = 21, w = 13, h = 12, dur = 0.2 })
		end
	elseif beat == 2 then
		table.insert(specs, { d = dir, from = 3, to = 34, w = 13, h = 11, dur = 0.18 })
		table.insert(specs, { d = dir, from = 3, to = 22, w = 11, h = 8.5, dur = 0.18, lag = 0.07, dim = 0.55 })
	else
		-- the finisher: three great arches 13 tall over the whole fan (one crescent 28 across read as a sky arch)
		for _, a in { -32, 0, 32 } do
			table.insert(specs, { d = turnFlat(dir, a), from = 4, to = 22, w = 21, h = 17, dur = 0.2, flames = 6, cell = 14 })
		end
	end
	for _, s in specs do
		local a = newArch(cast, s.w, s.h, s.flames or 5, s.cell)
		local t0 = C - 0.03 + (s.lag or 0)
		element(cast, function(t)
			if t < R - 0.02 then
				hideArch(a)
				return true
			end
			if t > E then
				hideArch(a)
				return false
			end
			-- born small at the hoof during the release, thrown out at contact, holding at the edge, then sinking
			local born = smooth(lin(t, R - 0.02, t0))
			local u = smooth(lin(t, t0, t0 + s.dur))
			local sink = smooth(lin(t, E - 0.2, E))
			local pos = o + s.d * (s.from + (s.to - s.from) * u) - UP * (s.h * 0.6 * sink)
			placeArch(a, pos, s.d, 0.45 + 0.55 * born, (s.dim or 1) * (1 - 0.4 * sink))
			return true
		end)
		at(cast, t0 + s.dur * 0.6, function()
			foxBurst(cast, o + s.d * (s.from + (s.to - s.from) * 0.6) + UP * 2, if beat == 3 then 16 else 10)
		end)
	end
	at(cast, C, function()
		local hoof = o + dir * 2.5
		foxBurst(cast, hoof + UP, if beat == 3 then 12 else 8)
		groundRing(cast, hoof, if beat == 3 then 22 else 12)
	end)
end

-- ── E Lantern Stampede: it rears and charges; a dozen spectral flame horses gallop the lane in two waves, hoof fronts
-- landing as arches 20 tall; the lantern flies ahead laughing and lands at the lane's end ─────────────────────────────
M.E = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local rgt = right(dir)
	local o = cast.casterFloor
	local reduced = qualityOf(cast) == "Reduced"
	softField(cast)
	local parts = partTimes(cast)
	local p1 = (parts[1] and parts[1].at) or C
	local p2 = (parts[2] and parts[2].at) or (C + 0.3)
	local p3 = (parts[3] and parts[3].at) or (C + 0.55)
	local Lh, Lf = lanternAt(cast)
	local moveTo = (type(k.movement) == "table" and typeof(k.movement.to) == "Vector3") and Vector3.new(k.movement.to.X, cast.floorY, k.movement.to.Z) or (o + dir * 60)

	-- the herd: frozen copies of the companion recoloured as foxfire ghosts; manes are foxfire flame points
	local snap = ghostSnapshot(cast, "E")
	local n = if reduced then 8 else 16
	local herd = {}
	local rng = rngFor(cast, 5)
	for i = 1, n do
		local wave = if i <= n / 2 then 1 else 2
		local lane = ((i - 1) % (n / 2) + 0.5) / (n / 2) * 2 - 1 -- -1..1 across the lane
		herd[i] = {
			d = ghostCopy(cast, snap),
			wave = wave,
			side = lane * 15 + rng:NextNumber(-1, 1),
			start = (if wave == 1 then p1 - 0.12 else p2 - 0.12) + rng:NextNumber(0, 0.08),
			from = (if wave == 1 then 7 else 4) + rng:NextNumber(-2, 2), -- ahead of the caster: never beside the camera
			to = (if wave == 1 then 44 else 50) + rng:NextNumber(-4, 4),
			phase = rng:NextNumber(0, math.pi * 2),
			mane = flamePoints(cast, if reduced then 1 else 2, "mane", 16, ART.saturated, "mane" .. i),
		}
	end
	local H = 21 -- ghost height to the head; manes reach about 31
	element(cast, function(t)
		local alive = t <= E
		for _, h in herd do
			local show = smooth(lin(t, h.start, h.start + 0.12))
			local u = lin(t, h.start, h.start + 0.55)
			local fade = show * (1 - smooth(lin(t, h.start + 0.5, h.start + 0.85)))
			local gallop = math.sin((t - h.start) * 20 + h.phase)
			-- Studio 11 Dec: the herd runs ahead of the charging caster (the follow camera rides the dash)
			local foot = casterNow(cast) + dir * (h.from + (h.to - h.from) * u) + rgt * h.side
			if fade > 0.01 and alive then
				placeGhost(cast, h.d, foot + UP * (0.6 * math.abs(gallop)), dir, H, fade, CFrame.Angles(rad(6 * gallop), 0, 0))
				for m, tok in h.mane do
					Soft.Place(tok, foot + UP * (H * (0.78 + 0.14 * m)) - dir * (1.5 * m), 2.0, fade)
				end
			else
				placeGhost(cast, h.d, foot, dir, H, 0)
				for _, tok in h.mane do
					Soft.Place(tok, PARK.Position, 0.1, 0)
				end
			end
		end
		return alive
	end)

	-- hoof fronts landing in waves: arches 20 tall across the lane at the herd's front
	local waves = if reduced then { { p1 + 0.12, 26 }, { p2 + 0.2, 40 } } else { { p1 + 0.1, 26 }, { p1 + 0.28, 34 }, { p2 + 0.22, 44 } }
	for i, wv in waves do
		local a = newArch(cast, 44, 26, 8, 16)
		local when, dist = wv[1], wv[2]
		element(cast, function(t)
			if t > E then
				hideArch(a)
				return false
			end
			local s = shiftScale(t, when - 0.08, nil, 0.14)
			local fade = 1 - smooth(lin(t, when + 0.45, when + 0.85))
			if s <= 0.02 or fade <= 0.01 then
				hideArch(a)
				return true
			end
			-- each wave lands 30-50 ahead of the charging caster where it is when the wave forms (never over the camera)
			a.base = a.base or casterNow(cast)
			local pos = a.base + dir * (dist + 6 * lin(t, when - 0.08, when + 0.5)) - UP * (20 * 0.4 * (1 - fade))
			placeArch(a, pos, dir, s, fade)
			return true
		end)
		at(cast, when, function()
			local p = (a.base or casterNow(cast)) + dir * dist
			foxBurst(cast, p + UP * 3, 22)
			burst(cast, "Impact", "DustSkirt", { at = p, size = 26, color = { dark = ART.dark, emissive = ART.deep } })
			if i == 1 then
				groundRing(cast, p, 30)
			end
		end)
	end

	-- the lantern flies ahead laughing (grin pulsing) and lands at the lane's end
	local jack = newJack(cast)
	element(cast, function(t)
		if t > E then
			hideJack(jack)
			return false
		end
		local home = lanternHome(cast)
		local fade = 1 - lin(t, E - 0.2, E)
		local u = smooth(lin(t, R - 0.05, p3 - 0.05))
		local land = spike(t, p3, 0.04, 0.2)
		local mid = o + dir * 40 - rgt * 16 + UP * 13 -- flies left of the herd so it never hides the arches
		local p = bezier(home, mid, Lh, u)
		local laugh = 0.5 + 0.5 * math.sin(t * 50)
		local D = 3.6 + 4.4 * smooth(lin(t, R - 0.05, R + 0.25))
		placeJack(jack, p - UP * (2 * land), D, camFlat(p), if u < 1 then laugh else 1 - 0.6 * land, fade)
		return true
	end)
	at(cast, p3, function()
		lanternBurst(cast, Lf + UP * 4, 20)
		groundRing(cast, Lf, 22)
	end)
	corridor(cast, function()
		return moveTo
	end, function()
		return Lf
	end, p3 - 0.1, p3, E)
	-- release: the rear's hooves land
	at(cast, R, function()
		foxBurst(cast, o + dir * 2 + UP, 12)
	end)
end

-- ── F Hollow collar: the collar lowers at the pack; foxfire wisps spiral in toward the hole and the enemies are drawn
-- in; the lantern bites beyond the pack ────────────────────────────────────────────────────────────────────────────
M.F = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local rgt = right(dir)
	local o = cast.casterFloor
	local reduced = qualityOf(cast) == "Reduced"
	local soft = softField(cast)
	local parts = partTimes(cast)
	local p2 = (parts[2] and parts[2].at) or (C + 0.45)
	local fp1 = parts[1] and parts[1].footprint
	local Cf = (fp1 and fp1.origin) and Vector3.new(fp1.origin.X, cast.floorY, fp1.origin.Z) or (o + dir * 12)
	local RAD = (fp1 and fp1.radius) or 22
	local Lh, Lf = lanternAt(cast)

	-- the funnel: deep-green banded funnel 16 tall spinning over the hole (FunnelBands, Neon) with a coal haze funnel
	local funnel = mesh(cast, "FunnelBands", ART.saturated, Enum.Material.Neon, Vector3.new(1, 1, 1))
	local hazeF = haze(cast, "FunnelTornado", Vector3.new(1, 1, 1))
	if funnel then
		pcall(funnel.Spin, funnel, -5)
	end
	element(cast, function(t)
		if t > E then
			hide(funnel)
			hide(hazeF)
			return false
		end
		local s = shiftScale(t, R - 0.12, E - 0.35, 0.18)
		if s <= 0.02 then
			hide(funnel)
			hide(hazeF)
			return true
		end
		local squeeze = 1 - 0.35 * smooth(lin(t, C, p2))
		local size = Vector3.new(RAD * 1.3 * squeeze, 16, RAD * 1.3 * squeeze) * s
		if funnel then
			funnel:SetSize(size)
			funnel:PivotTo(CFrame.new(Cf) * funnel:GetPivot().Rotation)
			funnel:SetTransparency(0.1)
		end
		if hazeF then
			hazeF:SetSize(size * 1.08)
			hazeF:PivotTo(CFrame.new(Cf))
			hazeF:SetTransparency(0.6)
		end
		return true
	end)

	-- the hole: a white-hot foxfire eye at the vortex's floor (the move's brightest value, not the lime floor)
	local holeSet = greenOrbs(cast)
	local hole = holeSet and Orb.Add(holeSet, { size = 7, core = 0.85, coreOff = 0.1, glow = 3.0, hero = true }) or nil
	element(cast, function(t)
		if not hole then
			return false
		end
		local a = smooth(lin(t, R - 0.05, R + 0.1)) * (1 - smooth(lin(t, E - 0.45, E - 0.15)))
		if a <= 0.01 or t > E then
			pcall(Orb.Hide, hole)
			return t <= E
		end
		local pulse = 1 + 0.25 * spike(t, p2, 0.04, 0.25)
		pcall(Orb.Place, hole, Cf + UP * 2.2, 7 * pulse, a, a)
		return true
	end)

	-- the wisps: flame points and coal smoke lobes on spiral arms drawn inward and down to the hole, then up into the
	-- collar; each wisp cycles every 0.6 s through the pull
	local nW = if reduced then 5 else 10
	local wisps = {}
	local smokeStyle = { name = "wisp", fill = 7, life = 0.8, rise = 0.05 }
	for i = 1, nW do
		wisps[i] = {
			flame = flamePoints(cast, 1, "wisp", 10, ART.saturated, "wisp" .. i)[1],
			smoke = soft and Soft.Lobe(soft, ART.smoke, false, nil, smokeStyle, "wisp" .. i) or nil,
			a0 = (i - 1) / nW * math.pi * 2,
			phase = (i - 1) / nW,
		}
	end
	element(cast, function(t)
		local live = t >= R - 0.1 and t <= E - 0.2
		local fade = smooth(lin(t, R - 0.1, R + 0.1)) * (1 - smooth(lin(t, E - 0.5, E - 0.2)))
		local collar = lanternHome(cast) - UP * 2.6
		for _, w in wisps do
			if live then
				local u = ((t - R) / 0.6 + w.phase) % 1
				local p
				if u < 0.8 then
					local v = u / 0.8
					local radius = RAD * 0.95 * (1 - v) + 1.2
					local ang_ = w.a0 + v * 4.2
					p = Cf + (dir * math.cos(ang_) + rgt * math.sin(ang_)) * radius + UP * (2 + 13 * (1 - v) ^ 1.4)
				else
					p = Cf:Lerp(collar, (u - 0.8) / 0.2) + UP * 1.5
				end
				if w.flame then
					Soft.Place(w.flame, p, 1.3, fade)
				end
				if w.smoke then
					Soft.Place(w.smoke, p - UP * 0.6, 1.1, 0.8 * fade)
				end
			else
				if w.flame then
					Soft.Place(w.flame, PARK.Position, 0.1, 0)
				end
				if w.smoke then
					Soft.Place(w.smoke, PARK.Position, 0.1, 0)
				end
			end
		end
		return t <= E
	end)

	-- the floor ring: 16 ArcSegments in foxfire contracting from the disc's edge to the hole
	local segs = {}
	for i = 1, (if reduced then 8 else 16) do
		segs[i] = mesh(cast, "ArcSegment", ART.deep, Enum.Material.SmoothPlastic, Vector3.new(1, 1, 1)) -- floor art in palette darks (unlit: never the read)
	end
	local ok0, entry = pcall(MeshKit.Get, "ArcSegment")
	local band = ok0 and entry and entry.anchors and entry.anchors.band
	local centre = ok0 and entry and entry.anchors and entry.anchors.centre
	local r0 = (band and centre) and math.max(0.05, Vector3.new(band.X - centre.X, 0, band.Z - centre.Z).Magnitude) or 1
	element(cast, function(t)
		if t > E then
			for _, h in segs do
				hide(h)
			end
			return false
		end
		local show = smooth(lin(t, R - 0.1, R + 0.05)) * (1 - smooth(lin(t, E - 0.4, E - 0.1)))
		if show <= 0.01 then
			for _, h in segs do
				hide(h)
			end
			return true
		end
		-- the band's outer edge stays inside the disc (full run 11 Dec: drawn art p95 2.49 past the edge)
		local radius = math.max(1, (RAD - 3) * (1 - 0.8 * smooth(lin(t, C, p2 + 0.1))))
		local kx = radius / r0
		for i, h in segs do
			if h then
				h:SetSize(Vector3.new(kx * 1, 0.8, kx * 1))
				h:PivotTo(CFrame.new(Cf + UP * 0.2) * CFrame.Angles(0, (i - 1) * math.pi * 2 / #segs + t * 1.5, 0))
				h:SetTransparency(1 - 0.45 * show)
			end
		end
		return true
	end)

	-- the lantern hangs beyond the pack and bites when it arrives
	local jack = newJack(cast)
	element(cast, function(t)
		if t > E then
			hideJack(jack)
			return false
		end
		local home = lanternHome(cast)
		local fade = 1 - lin(t, E - 0.2, E)
		local u = smooth(lin(t, W + 0.1, R))
		local bite = spike(t, p2, 0.05, 0.18)
		local p = home:Lerp(Lh, u) + UP * (0.4 * math.sin(t * 5))
		placeJack(jack, p - UP * (1.5 * bite), 3.6 + 3.4 * u, camFlat(p), 0.3 + 0.7 * bite, fade)
		return true
	end)
	at(cast, C, function()
		fire(cast, "WispSpiral", Cf + UP * 6, RAD * 1.4, ART.saturated, { "Energy", "EnergyMotes" })
		groundRing(cast, Cf, RAD * 1.6)
	end)
	at(cast, p2, function()
		lanternBurst(cast, Lh, 14)
		foxBurst(cast, Cf + UP * 2, 18)
	end)
	corridor(cast, function()
		return casterNow(cast)
	end, function()
		return Lf
	end, p2 - 0.08, p2, E)
end

-- ── R Lantern reins: the lantern swings out on a chain of green fire through a wide arc 16 tall and is reined back ──
M.R = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local rgt = right(dir)
	local o = cast.casterFloor
	local reduced = qualityOf(cast) == "Reduced"
	softField(cast)
	local parts = partTimes(cast)
	local p2 = (parts[2] and parts[2].at) or (C + 0.75)
	local Lh, Lf = lanternAt(cast)
	local endAng = math.deg(math.atan2((Lf - o):Dot(rgt), (Lf - o):Dot(dir)))
	local endRad = flat(Lf - o).Magnitude
	local jack = newJack(cast)
	local chain = chainPath(cast, if reduced then 4 else 6)
	local trail = flamePoints(cast, if reduced then 4 else 8, "trail", 14, ART.saturated, "trail")
	local hist = {}
	-- the swept arc: a burning foxfire crescent left along the chain's sweep (coal haze under it), its crown 16 up; the
	-- slash crescent's pivot is its curvature centre, so it is pivoted at the horse and tilted up along the arc's middle
	local midAng = (70 + endAng) * 0.5
	local sweep = mesh(cast, "CrescentThick", ART.saturated, Enum.Material.Neon, Vector3.new(1, 0.05, 0.4358))
	local sweepHaze = haze(cast, "CrescentThick", Vector3.new(1, 0.07, 0.4358))
	local sweepEdge = mesh(cast, "CrescentThin", ART.core, Enum.Material.Neon, Vector3.new(1, 0.02, 0.4315))
	element(cast, function(t)
		local a = smooth(lin(t, R - 0.02, C + 0.25)) * (1 - smooth(lin(t, p2 - 0.1, p2 + 0.3)))
		if a <= 0.01 or t > E then
			hide(sweep)
			hide(sweepHaze)
			hide(sweepEdge)
			return t <= E
		end
		local kk = 76 * (0.7 + 0.3 * smooth(lin(t, R, C + 0.45)))
		local md = turnFlat(dir, midAng)
		local base = CFrame.lookAlong(o + UP * 4, md) * CFrame.Angles(rad(24), 0, 0)
		if sweep then
			sweep:SetSize(Vector3.new(kk, 0.06 * kk, 0.4358 * kk))
			sweep:PivotTo(base)
			sweep:SetTransparency(1 - a)
		end
		if sweepHaze then
			sweepHaze:SetSize(Vector3.new(kk * 1.06, 0.07 * kk, 0.4358 * kk * 1.1))
			sweepHaze:PivotTo(base * CFrame.new(0, -1.2, 0))
			sweepHaze:SetTransparency(1 - 0.6 * a)
		end
		if sweepEdge then
			-- the leading rim: a thin white-hot crescent just outside the burning band
			sweepEdge:SetSize(Vector3.new(kk * 1.04, 0.02 * kk, 0.4315 * kk * 1.04))
			sweepEdge:PivotTo(base * CFrame.new(0, 0.4, 0))
			sweepEdge:SetTransparency(1 - a)
		end
		return true
	end)
	local function swingPos(t)
		-- 0: wind-up circle beside the collar; 1: the arc from +70 deg (right) through the front to the arc's end
		local u = smooth(lin(t, R - 0.05, C + 0.55))
		local a = 70 + (endAng - 70) * u
		local radius = 26 + (endRad - 26) * u
		local h = 6 + 10 * math.sin(math.pi * math.min(1, u * 1.25))
		return o + turnFlat(dir, a) * radius + UP * math.max(h, 5)
	end
	element(cast, function(t)
		if t > E then
			hideJack(jack)
			hideChain(chain)
			for _, tok in trail do
				Soft.Place(tok, PARK.Position, 0.1, 0)
			end
			return false
		end
		local home = lanternHome(cast)
		local fade = 1 - lin(t, E - 0.2, E)
		local p
		if t < R - 0.05 then
			-- wind-up: the lantern whirls on a short chain beside the collar
			local w = lin(t, W, R)
			local a = t * 14
			p = home + (rgt * math.cos(a) + dir * math.sin(a)) * (2 + 4 * w) + UP * (1 + 2 * w)
		elseif t < p2 - 0.12 then
			p = swingPos(t)
			if t > C + 0.55 then
				p = p:Lerp(Lf + UP * 5, smooth(lin(t, C + 0.55, p2 - 0.12)))
			end
		else
			-- reined back along the corridor, skimming the floor
			local v = smooth(lin(t, p2 - 0.12, p2 + 0.3))
			p = (Lf + UP * 5):Lerp(home + UP * 1.5, v)
		end
		local D = 3.6 + 6.4 * smooth(lin(t, R - 0.1, R + 0.15)) * (1 - smooth(lin(t, p2 + 0.2, E - 0.2)))
		local grin = 0.4 + 0.6 * smooth(lin(t, p2 - 0.15, p2))
		placeJack(jack, p, D, camFlat(p), grin, fade)
		poseChain(chain, home, p, if t < p2 - 0.12 then 2.5 else 0.5, fade, t)
		-- the trail: flame points left along the lantern's last positions (the arc burns behind it)
		table.insert(hist, 1, p)
		if #hist > 40 then
			table.remove(hist)
		end
		local trailFade = smooth(lin(t, R - 0.05, R + 0.1)) * (1 - smooth(lin(t, C + 0.6, C + 0.9)))
		for i, tok in trail do
			local q = hist[math.min(#hist, 1 + (i - 1) * 4)]
			Soft.Place(tok, q, 2.2 - 0.12 * i, trailFade * (1 - (i - 1) / (#trail + 1)))
		end
		return true
	end)
	at(cast, C + 0.25, function()
		foxBurst(cast, swingPos(C + 0.25), 16)
	end)
	at(cast, p2, function()
		lanternBurst(cast, Lf + UP * 4, 16)
		groundRing(cast, Lf, 16)
	end)
	at(cast, p2 + 0.3, function()
		foxBurst(cast, o + dir * 3 + UP * 2, 14)
	end)
	corridor(cast, function()
		return casterNow(cast)
	end, function()
		return Lf
	end, R, p2, E)
end

-- ── Q Midnight Cavalcade: night and a green moon; the lantern grows to 30 across and rises like a second moon; a
-- headless smoke rider 45 tall on a ghost horse throws a pumpkin down the lane; fire pours from the lantern's mouth after
-- it and a hundred ghost hooves follow ───────────────────────────────────────────────────────────────────────────────
M.Q = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local rgt = right(dir)
	local o = cast.casterFloor
	local reduced = qualityOf(cast) == "Reduced"
	local soft = softField(cast)
	local parts = partTimes(cast)
	local p1 = (parts[1] and parts[1].at) or C
	local p2 = (parts[2] and parts[2].at) or (C + 0.35)
	local p3 = (parts[3] and parts[3].at) or (C + 0.85)
	local Lh, Lf = lanternAt(cast)
	local DQ = 30

	-- Sky (Tier 4): night with a green cast over this client (SkySetPiece, one per client)
	local piece
	pcall(function()
		piece = SkySetPiece.Push(KIT_ID)
	end)
	cast.sky = piece
	element(cast, function(t)
		if not piece then
			return false
		end
		local night = smooth(lin(t, W + 0.1, W + 0.8)) * (1 - smooth(lin(t, E - 0.6, E - 0.05)))
		local baseB = piece:Base("Lighting", "Brightness") or 2
		local baseT = piece:Base("Lighting", "ClockTime") or 14
		piece:Set({
			Lighting = { Brightness = baseB * (1 - 0.6 * night), ClockTime = baseT + (24 - baseT) * night },
			ColorCorrection = { Contrast = 0.12 * night, Saturation = -0.1 * night, Brightness = -0.02 * night,
				TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(228, 246, 218), night) },
		})
		if t >= E then
			piece:Pop()
			return false
		end
		return true
	end)

	-- the green moon, far up-left in the default frame
	-- the moon is its own orb set in foxfire green with a white-hot core (the lantern set is orange)
	local set = greenOrbs(cast)
	local moon = set and Orb.Add(set, { size = 40, core = 0.9, coreOff = 0.1, glow = 2.6, hero = false }) or nil
	local moonPos = o + dir * 112 - rgt * 62 + UP * 38 -- Studio 11 Dec: at 250 the moon never drew in the gate frame
	element(cast, function(t)
		if not moon then
			return false
		end
		local a = smooth(lin(t, W + 0.2, W + 0.9)) * (1 - smooth(lin(t, E - 0.5, E - 0.05)))
		if a <= 0.01 or t > E then
			pcall(Orb.Hide, moon)
			return t <= E
		end
		pcall(Orb.Place, moon, moonPos, 40, a, a)
		return true
	end)

	-- the lantern grows to 30 across and rises over the lane like a second moon, its grin opening; fire pours from its
	-- mouth after the pumpkin (part 2)
	local jack = newJack(cast)
	jack.hot = 1 -- the giant lantern's grin opens white-hot (the Q's core value), wide, with burning eyes
	jack.grinScale = 1.8
	jack.eyeScale = 1.8
	element(cast, function(t)
		if t > E then
			hideJack(jack)
			return false
		end
		local home = lanternHome(cast)
		local u = smooth(lin(t, W + 0.25, R - 0.1))
		local fade = 1 - lin(t, E - 0.3, E)
		local p = bezier(home, o + dir * 30 + UP * 26, Lh, u)
		local D = 3.6 + (DQ - 3.6) * u
		local grin = 0.2 + 0.8 * smooth(lin(t, W + 0.5, R - 0.1)) -- wide open by the throw (the held identity frame)
		placeJack(jack, p + UP * (0.8 * math.sin(t * 2)), D, camFlat(p), grin, fade)
		return true
	end)
	local mouth = Lh - UP * (DQ * 0.08) + camFlat(Lh) * (DQ * 0.45)
	local pour = flamePoints(cast, if reduced then 3 else 6, "pour", 22, ART.flame, "pour")
	element(cast, function(t)
		local a = smooth(lin(t, p2 - 0.08, p2 + 0.05)) * (1 - smooth(lin(t, E - 0.8, E - 0.3)))
		for i, tok in pour do
			local u = (i - 0.5) / #pour
			Soft.Place(tok, mouth:Lerp(Lf + UP * 2, u), 2.8 + 1.5 * u, if a > 0.01 and t <= E then a else 0)
		end
		return t <= E
	end)
	local col = soft and Soft.Column(soft, { base = Lf, height = 22, width = 20, seed = 3, smoke = ART.smoke, fire = ART.flame, cell = 34, flameCell = 24, key = "pourColumn" }) or nil
	if col then
		element(cast, function(t)
			local a = smooth(lin(t, p2 - 0.05, p2 + 0.15)) * (1 - smooth(lin(t, E - 0.7, E - 0.2)))
			Soft.ColumnStep(col, smooth(lin(t, p2 - 0.05, p2 + 0.35)), if t <= E then a else 0, a, 0)
			return t <= E
		end)
	end

	-- the colossus: a ghost horse 18 tall and a headless rider of coal smoke 45 tall in its saddle, three-quarter
	-- side-on ahead of the caster (Decisions, "Colossus framing")
	local P = o + dir * 52 + rgt * 24 -- right of the lantern's line so the smoke never hides the grinning moon
	local face = turnFlat(dir, -40)
	local side = right(face)
	local horse = ghostCopy(cast, ghostSnapshot(cast, "Q"))
	local HH = 18
	local S = P + UP * (HH * 0.8) -- the saddle
	local riderIn = W + 0.45
	element(cast, function(t)
		if not horse then
			return false
		end
		local a = smooth(lin(t, W + 0.3, W + 0.8)) * (1 - smooth(lin(t, E - 0.6, E - 0.1)))
		local rear = spike(t, R - 0.1, 0.4, 0.5)
		placeGhost(cast, horse, P, face, HH, if t <= E then a else 0, CFrame.Angles(rad(14 * rear), 0, 0))
		return t <= E
	end)
	-- the rider skeleton (saddle frame: x = side, y = up, z = face) and the throwing arm
	local function riderPts(t)
		local throwU = smooth(lin(t, R - 0.35, R)) -- arm raises
		local swing = smooth(lin(t, R - 0.05, R + 0.15)) -- arm comes over and down the lane
		local lean = 3 * throwU - 4 * swing
		local function at_(x, y, z)
			return S + side * x + UP * y + face * (z + lean * y / 25)
		end
		local hand
		if swing > 0 then
			hand = at_(9, 26, 2):Lerp(at_(6, 14, 14), swing)
		else
			hand = at_(7, 11, 2):Lerp(at_(9, 26, 2), throwU)
		end
		local shoulderR = at_(7, 21, 0)
		local pts = {
			{ at_(0, 3, 0), 5.5 }, { at_(0, 8, 0), 6 }, { at_(0, 13, 0), 6 }, { at_(0, 18, 0), 6 }, -- torso
			{ at_(-7, 21, 0), 4.8 }, { shoulderR, 4.8 }, -- shoulders
			{ at_(-6, 6, -3), 5.2 }, { at_(6, 6, -3), 5.2 }, { at_(-8, 13, -2), 4.5 }, -- cloak
			{ at_(-9, 15, 2), 3.6 }, { at_(-8, 10, 4), 3.2 }, -- left arm (reins)
			{ shoulderR:Lerp(hand, 0.5), 3.6 }, { hand, 3.2 }, -- right arm (the pumpkin arm)
		}
		return pts, hand, at_
	end
	local smokeStyle = { name = "rider", fill = 7.5, life = 1.3, rise = 0.04 }
	local riderLobes = {}
	if soft then
		local nPts = 13
		for i = 1, nPts do
			if not reduced or i % 2 == 1 or i >= 12 then
				riderLobes[i] = Soft.Lobe(soft, ART.smoke, false, nil, smokeStyle, "rider")
			end
		end
		pcall(Soft.Reserve, soft, ART.smoke, 5, smokeStyle)
	end
	local collarFlames = flamePoints(cast, if reduced then 2 else 4, "collar", 22, ART.saturated, "collar")
	local core = acquire(cast, "Menhir", { material = Enum.Material.SmoothPlastic, color = Color3.fromRGB(58, 64, 52), transparency = 0, outline = false, size = Vector3.new(1, 1, 1) })
	element(cast, function(t)
		local alive = t <= E
		local grow = smooth(lin(t, riderIn, riderIn + 0.6))
		local a = smooth(lin(t, riderIn, riderIn + 0.25)) * (1 - smooth(lin(t, E - 0.7, E - 0.15)))
		if not alive then
			a = 0
		end
		local pts, _, at_ = riderPts(t)
		for i, lobe in riderLobes do
			local p = pts[i]
			if lobe and p then
				local hFrac = (p[1].Y - S.Y) / 26
				Soft.Place(lobe, p[1], p[2], if hFrac <= grow + 0.05 then a else 0)
			end
		end
		for i, tok in collarFlames do
			local ang_ = (i - 1) / math.max(1, #collarFlames) * math.pi * 2 + t * 3
			Soft.Place(tok, at_(math.cos(ang_) * 1.6, 23 + 2.5 * (i % 2), math.sin(ang_) * 1.6), 3.4, if grow > 0.85 then a else 0)
		end
		if core then
			local ck = smooth(lin(t, riderIn + 0.15, riderIn + 0.6)) * (1 - smooth(lin(t, E - 0.9, E - 0.5)))
			if ck <= 0.01 or not alive then
				hide(core)
			else
				local size = Vector3.new(7, 17 * ck, 5)
				core:SetSize(size)
				core:PivotTo(CFrame.lookAlong(at_(0, 1, 0), face))
				core:SetTransparency(0)
			end
		end
		return alive
	end)

	-- the pumpkin under its right arm, thrown down the lane to the lantern point at the release (part 1)
	local pumpkin = newJack(cast, false)
	local landAt = p2 - 0.02
	element(cast, function(t)
		if t > E then
			hideJack(pumpkin)
			return false
		end
		local _, hand = riderPts(math.min(t, R))
		local a = smooth(lin(t, riderIn + 0.3, riderIn + 0.5))
		if t < R then
			placeJack(pumpkin, hand, 6, camFlat(hand), 0.5, a)
		elseif t < landAt then
			local u = lin(t, R, landAt)
			local p = bezier(hand, hand:Lerp(Lf, 0.5) + UP * 10, Lf + UP * 3, u)
			placeJack(pumpkin, p, 6, camFlat(p), 1, 1)
		else
			hideJack(pumpkin)
		end
		return true
	end)
	at(cast, landAt, function()
		lanternBurst(cast, Lf + UP * 3, 30)
		burst(cast, "Impact", "RubbleSpray", { at = Lf, size = 26, color = { emissive = ART.pumpkin, dark = ART.dark } })
		groundRing(cast, Lf, 50)
	end)

	-- the fronts: part 1 a low foxfire wave chasing the pumpkin down the lane; part 3 the hundred ghost hooves (small
	-- ghost horses racing the lane behind a foxfire wave front, hoof prints burning on the floor)
	local fp1 = parts[1] and parts[1].footprint
	local LEN = (fp1 and fp1.length) or 130
	local WID = (fp1 and fp1.width) or 34
	local function front(t0, dur, h, hot)
		local wf = mesh(cast, "WaveFront", ART.saturated, Enum.Material.Neon, Vector3.new(1, 1, 1))
		local flames = flamePoints(cast, if reduced then 3 else 6, "front" .. h, 16, ART.saturated, "front" .. t0)
		element(cast, function(t)
			local u = lin(t, t0, t0 + dur)
			local a = smooth(lin(t, t0 - 0.05, t0 + 0.05)) * (1 - smooth(lin(t, t0 + dur, t0 + dur + 0.35)))
			if a <= 0.01 or t > E then
				hide(wf)
				for _, tok in flames do
					Soft.Place(tok, PARK.Position, 0.1, 0)
				end
				return t <= E
			end
			local p = o + dir * (4 + (LEN - 4) * u)
			if wf then
				wf:SetSize(Vector3.new(WID, h, h * 0.8))
				wf:PivotTo(CFrame.lookAlong(p, dir))
				wf:SetColor(ART.saturated:Lerp(ART.core, hot * (1 - u)))
				wf:SetTransparency(1 - a)
			end
			for i, tok in flames do
				local x = ((i - 0.5) / #flames - 0.5) * WID * 0.9
				Soft.Place(tok, p + rgt * x + UP * (h * 0.8), 2.2, a)
			end
			return true
		end)
	end
	front(p1, 0.6, 7, 0.6)
	front(p3, 0.8, 10, 0.4)
	local snapSmall = ghostSnapshot(cast, "E")
	local gallop = {}
	for i = 1, (if reduced then 3 else 6) do
		gallop[i] = { d = ghostCopy(cast, snapSmall), side = ((i - 0.5) / (if reduced then 3 else 6) - 0.5) * WID * 0.8, lag = (i % 3) * 0.06 }
	end
	element(cast, function(t)
		for _, g in gallop do
			local u = lin(t, p3 - 0.05 + g.lag, p3 + 0.8 + g.lag)
			local a = smooth(lin(t, p3 - 0.1, p3 + 0.05)) * (1 - smooth(lin(t, p3 + 0.7, p3 + 1.1)))
			local foot = o + dir * (2 + (LEN - 14) * u) + rgt * g.side
			placeGhost(cast, g.d, foot + UP * (0.5 * math.abs(math.sin(t * 22 + g.side))), dir, 9, if t <= E then a else 0)
		end
		return t <= E
	end)
	-- hoof prints (floor art, 0.25 thick, under 1.5 studs across): burning behind the part 3 front
	local prints = {}
	local rng = rngFor(cast, 9)
	for i = 1, (if reduced then 16 else 40) do
		local p = ownPart(cast, "block", Enum.Material.Neon, ART.saturated)
		if p then
			table.insert(prints, { part = p, along = rng:NextNumber(6, LEN - 4), x = rng:NextNumber(-0.45, 0.45) * WID, rot = rng:NextNumber(0, 360) })
		end
	end
	element(cast, function(t)
		for _, pr in prints do
			local reachT = p3 + 0.8 * (pr.along / LEN)
			local a = smooth(lin(t, reachT, reachT + 0.05)) * (1 - smooth(lin(t, E - 0.8, E - 0.2)))
			if a <= 0.01 or t > E then
				pr.part.CFrame = PARK
			else
				pr.part.Size = Vector3.new(1.3, 0.25, 1.4)
				pr.part.CFrame = CFrame.new(o + dir * pr.along + rgt * pr.x + UP * 0.15) * CFrame.Angles(0, rad(pr.rot), 0)
				pr.part.Transparency = 1 - 0.9 * a
			end
		end
		return t <= E
	end)
	at(cast, p3, function()
		foxBurst(cast, o + dir * 10 + UP * 3, 26)
		burst(cast, "Impact", "DustSkirt", { at = o + dir * 20, size = 40, color = { dark = ART.dark, emissive = ART.deep } })
	end)
	at(cast, R, function()
		foxBurst(cast, o + dir * 3 + UP, 16)
		groundRing(cast, o + dir * 4, 30)
	end)
	corridor(cast, function()
		return casterNow(cast)
	end, function()
		return Lf
	end, p2 - 0.1, p2, E)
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
	for _, model in cast.models or {} do
		model:Destroy()
	end
	for _, d in cast.doubles or {} do
		pcall(RigDouble.Destroy, d)
	end
	cast.doubles = nil
	if cast.soft then
		pcall(Soft.End, cast.soft)
		cast.soft = nil
	end
	if cast.orbSet then
		pcall(Orb.End, cast.orbSet)
		cast.orbSet = nil
	end
	if cast.moonSet then
		pcall(Orb.End, cast.moonSet)
		cast.moonSet = nil
	end
	if cast.lines then
		pcall(Line.End, cast.lines)
		cast.lines = nil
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

-- The lantern's state for this cast (hook.lantern), with a fallback from the row's own offset when the hook is
-- missing (a cast whose row names no lantern op still floats the lantern beside the collar).
local FALLBACK_AT = { M1 = { 6, 4, 4 }, E = { 82, 0, 9 }, F = { 38, 0, 7 }, R = { 30, -24, 14 }, Q = { 78, -8, 34 } }
local function readLantern(cast, hook)
	local h = type(hook.lantern) == "table" and hook.lantern or nil
	local point = h and typeof(h.point) == "Vector3" and h.point or nil
	local height = h and h.height or nil
	if not point then
		local f = FALLBACK_AT[cast.slot] or FALLBACK_AT.M1
		point = cast.casterFloor + cast.dir * f[1] + right(cast.dir) * f[2]
		height = f[3]
	end
	cast.lantern = {
		point = Vector3.new(point.X, cast.floorY, point.Z),
		height = height or 6,
		hook = h,
		corridor = h and h.corridor or nil,
		parts = {},
	}
	for _, entry in (h and h.parts) or {} do
		cast.lantern.parts[entry.index] = entry.footprint
	end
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
	readLantern(cast, hook)
	casts[cast.id] = cast
	stats.casts += 1
	stats.active += 1
	local script_ = M[cast.slot]
	if script_ then
		local ok, err = pcall(script_, cast)
		if not ok then
			warn("[E01] " .. tostring(cast.slot) .. ": " .. tostring(err))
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
					warn("[E01] event: " .. tostring(err))
				end
			end
			for i = #cast.elements, 1, -1 do
				local ok, alive = pcall(cast.elements[i], t)
				if not ok then
					warn("[E01] element: " .. tostring(alive))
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

local MESHES = { "CrescentThick", "CrescentThin", "BoulderRound", "Menhir", "Shard", "BeamCylinder", "ArcSegment", "SphereShell", "FunnelTornado", "WaveFront" }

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
	-- body belongs to the universal avatar cast clip: E01 writes no avatar joints; its lantern floats by the hand.
	RunService:BindToRenderStep("HollowhoofCastPose", Enum.RenderPriority.Character.Value + 2, function()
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
			{ SPECIES_LIB, "FoxfireBurst" }, { SPECIES_LIB, "LanternBurst" }, { SPECIES_LIB, "WispSpiral" },
			{ SPECIES_LIB, "RiderSmoke" },
			{ "Energy", "Starburst" }, { "Impact", "ImpactFlash" }, { "Impact", "DustSkirt" },
			{ "Impact", "RubbleSpray" }, { "Impact", "SmokeLinger" }, { "Impact", "ShockRingGround" },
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

local studioOwner = IS_STUDIO and localPlayer and localPlayer:FindFirstChild("HollowhoofStudioBridge")
if not studioOwner then
	Species.Start()
	if IS_STUDIO and localPlayer then
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "HollowhoofStudioBridge"
		bridge.OnInvoke = function(command, args)
			if command == "debug" then
				return Species.Debug()
			elseif command == "bench" then
				-- Cost of one pet re-pose (the E paw before the shift), averaged over `n` calls on a live E01 pet.
				local model = companion(localPlayer.UserId, KIT_ID)
				if not model then
					return { error = "no E01 companion" }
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
