--!nonstrict
-- S25 Stormnet species hero layers (pet ability overhaul, Phase 4 batch 7). Loaded by CastDirector's species loader.
-- Template: batch 5's skinned S20 module (S13 seam: skinned body-plan rig, channel -> bone map, J3 Reduced fix, K3 law 11
-- fix, SkySetPiece). Decisions: D:\Roblox\SuperheroPets\ability\S25\PROGRESS.md ("Decisions").
--
-- Self-starting: listens to EchowingNet.CastFX itself and acts only while ReplicatedStorage.AbilityOverhaul is true
-- and only for casts whose abilityKit.kitId == "S25". The Cast Director draws the shared spectacle stack; this module
-- draws the garden spider's storm silk: M1 threads shot to the target with a storm-yellow pulse bursting at the far end,
-- E's tent of ten silk bars over a lattice that drops and lights, F's silk anchor stakes with a zigzag snapped taut at
-- ankle height, R's spindle hauling every thread in, and the Q: eight anchor lines, an orb web 80 across tilted over
-- the field under a graphite stormcloud, dropped and cinched into a cocoon that lightning turns into a white ball.
-- Silk is ivory-gold (never pure white); storm yellow is the lit thread and the arc; graphite is the dark layer.
--
-- The pet performs every move itself (re-posed at RenderPriority Character+2 after PetController and BodyPlanPose,
-- through the channel map). Avatar casts never pose the avatar: threads leave the avatar's hand.
--
-- Hook "Web" (server op `web`): abilityKit.hook.web = { threads, footprints, shock, haul, width }; CastVerb Mark events
-- with `web` carry each new thread (phase apply: thread, a, b), each shock or haul strike (phase strike) and each reeled
-- or skipped thread (phase detonate, ground). Live threads are drawn by the web cue (one per client, SoftLine, newest
-- first within the Beam budget: 8 Full, 4 Reduced); the server keeps every thread (no cap).
--
-- Every element runs on CastDirector.Clock(castId) and the server's part times; casts end on the cast clock (G19).
-- Pool geometry is acquired under the castId and quality, so the Director's End frees it. Every species part fades
-- through GroundReaction's warning factor (law 11). The Q's sky goes through SkySetPiece.
--
-- Niagara: shared /Game/AbilityLib Energy and Impact effects plus five species systems from
-- /Game/AbilityLib/Species/S25 (NS_ThreadPulse, NS_LatticeCrackle, NS_StormCloud, NS_CocoonFlash, NS_SilkSpin),
-- registered by the generated Vfx/S25StormnetNiagara module as library "Stormnet" once baked.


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
-- Shared soft helpers (retrofit F1/F2): smoke (the Q cloud, E haze, R dust), lines (threads, bolts), orbs (beads, ball).
local function optional(name)
	local module = controllers:FindFirstChild(name)
	if module and module:IsA("ModuleScript") then
		local ok, result = pcall(require, module)
		if ok then
			return result
		end
	end
	return nil
end
local Soft = optional("AbilitySoftVolume")
local Line = optional("AbilitySoftLine")
local Orb = optional("AbilitySoftOrb")

-- The generated species library (absent until the first bake is uploaded; every species burst is pcall-guarded and
-- the shared layers carry the move meanwhile).
do
	local vfx = Shared:FindFirstChild("Vfx")
	local generated = vfx and vfx:FindFirstChild("S25StormnetNiagara")
	if generated then
		-- The generated module only returns its entries; register them as AbilityLibrary.Stormnet (S05 pattern).
		-- Studio phase 2 Dec, gate run 1: without this every species burst fell back to the shared stand-ins.
		local ok, entries = pcall(require, generated)
		if ok and type(entries) == "table" and next(entries) ~= nil then
			Library.Stormnet = Library.Stormnet or entries
		end
	end
end

local PetController
do
	local module = controllers:FindFirstChild("PetController")
	if module then
		local ok, result = pcall(require, module)
		if ok then
			PetController = result
		end
	end
end

local KIT_ID = "S25"
-- Species art palette (Decisions): ivory-gold silk, storm-yellow lit threads and arcs, white-hot contact cores, deep storm
-- amber, graphite storm dark, garden-spider copper (Tier 3 third accent). `lime` is the ROLE edge role (lit storm
-- yellow), `complement` the silk, `grey` the cloud's lit grey.
local ART = {
	core = Color3.fromRGB(255, 246, 214),
	silk = Color3.fromRGB(226, 206, 150),
	gold = Color3.fromRGB(222, 190, 108), -- web ribbons: ivory-gold against sky and cloud (never cream-white)
	membrane = Color3.fromRGB(224, 198, 128), -- translucent silk sheets between lit ribs
	lit = Color3.fromRGB(255, 212, 36),
	saturated = Color3.fromRGB(196, 140, 12),
	deep = Color3.fromRGB(120, 82, 8),
	dark = Color3.fromRGB(42, 44, 56),
	cloud = Color3.fromRGB(58, 60, 76),
	grey = Color3.fromRGB(86, 88, 104),
	copper = Color3.fromRGB(178, 92, 40),
	complement = Color3.fromRGB(226, 206, 150),
	lime = Color3.fromRGB(255, 212, 36),
	black = Color3.fromRGB(30, 31, 40),
}
local SPECIES_LIB = "Stormnet"
local UP = Vector3.yAxis
local rad = math.rad
local clamp = math.clamp
local localPlayer = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local ENEMY_TAG = "BatEnemy"

-- ── Species data (channel -> bone map and the fallback groups) ───────────────────────────────────────
-- Cast performance (StormnetRig, octopod; skinned body-plan seam from S13). Channels in model space, the pet faces -Z:
-- +X pitch lifts the front. Leg channels are authored for the left legs; the right legs take the mirror (x, -y, -z), as
-- the profile's {S} poses do. Retarget is a map edit (B6, H3): channel -> { { bone, weight } }.
local BONE_MAP = {
	Body = { { "Body", 1 } },
	Head = { { "Head", 1 } },
	Abdomen = { { "Abdomen", 1 } },
	ForeL = { { "Leg1L", 0.65 }, { "Leg1TipL", 0.35 } },
	ForeR = { { "Leg1R", 0.65 }, { "Leg1TipR", 0.35 } },
	MidL = { { "Leg2L", 0.65 }, { "Leg2TipL", 0.35 } },
	MidR = { { "Leg2R", 0.65 }, { "Leg2TipR", 0.35 } },
	BackL = { { "Leg3L", 0.65 }, { "Leg3TipL", 0.35 } },
	BackR = { { "Leg3R", 0.65 }, { "Leg3TipR", 0.35 } },
	HindL = { { "Leg4L", 0.65 }, { "Leg4TipL", 0.35 } },
	HindR = { { "Leg4R", 0.65 }, { "Leg4TipR", 0.35 } },
}
-- Atlas / native fallback (rigs land mid-batch): channel -> group name.
local GROUP_MAP = {
	Body = "Body", Head = "Head", Abdomen = "Abdomen", ForeL = "Leg1L", ForeR = "Leg1R", MidL = "Leg2L", MidR = "Leg2R",
	BackL = "Leg3L", BackR = "Leg3R", HindL = "Leg4L", HindR = "Leg4R",
}
local GROUP_ORDER = { "Body", "Head", "Abdomen", "Leg1L", "Leg1R", "Leg2L", "Leg2R", "Leg3L", "Leg3R", "Leg4L", "Leg4R" }
-- ownPart's default colour when a call passes none (the kit's saturated role, never pure white).
local OWN_DEFAULT_COLOR = ART.saturated

local Species = {}

-- ── State ────────────────────────────────────────────────────────────────────────────────────────
local casts = {} -- castId -> cast
local cues = {} -- web cue: one entry per live thread id (see the web cue section); part 08 lists them
local folder
local partFree = {}
local stats = {
	casts = 0, active = 0, peakOwnParts = 0, ownParts = 0, poseMicros = 0, poseFrames = 0, poseMaxMicros = 0,
	law11Faded = 0, forms = 0, threads = 0, threadsDrawn = 0, shocks = 0, hauls = 0, hiddenFrames = 0,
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
-- Merged-check fix (12 Dec): a conservative flat bound per live warning (x, z, reach), rebuilt each frame, so a part
-- whose bounding sphere is clear of every warning skips the 2-18 WarningFactor probes of partFactor (the largest
-- per-frame cost of the crowd step). nil = no bound (the Studio review hold's pinned copies): every part is probed.
local warnBounds = {}

local function refreshWarnings()
	liveWarnings = CollectionService:GetTagged("EchowingCombatWarning")
	liveWarningFloor = nil
	local first = liveWarnings[1]
	if first then
		local o = first:GetAttribute("WarningOrigin")
		liveWarningFloor = if typeof(o) == "Vector3" then o.Y else first.Position.Y
	end
	if IS_STUDIO and Workspace:GetAttribute("ReactionFrozenAt") ~= nil then
		warnBounds = nil
		return
	end
	local list = {}
	for _, w in liveWarnings do
		if w:IsA("BasePart") then
			local o = w:GetAttribute("WarningOrigin")
			local reach = (tonumber(w:GetAttribute("WarningRadius")) or 0) + (tonumber(w:GetAttribute("WarningLength")) or 0)
				+ (tonumber(w:GetAttribute("WarningWidth")) or 0) + w.Size.Magnitude * 0.5 + 1
			local p = w.Position
			table.insert(list, { p.X, p.Z, reach })
			if typeof(o) == "Vector3" then
				table.insert(list, { o.X, o.Z, reach })
			end
		end
	end
	warnBounds = list
end

-- False when the part's bounding sphere is clear of every live warning's flat bound (its law 11 factor is 1).
local function nearWarning(part)
	if warnBounds == nil then
		return true
	end
	local p = part.Position
	local r = part.Size.Magnitude * 0.5
	for _, b in warnBounds do
		local dx, dz = p.X - b[1], p.Z - b[2]
		local reach = b[3] + r
		if dx * dx + dz * dz <= reach * reach then
			return true
		end
	end
	return false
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
	if warnBounds ~= nil then
		local clear = true
		for _, b in warnBounds do
			local dx, dz = p.X - b[1], p.Z - b[2]
			if dx * dx + dz * dz <= b[3] * b[3] then
				clear = false
				break
			end
		end
		if clear then
			return 1 -- clear of every live warning's flat bound (merged-check fix)
		end
	end
	local y = floorY or p.Y
	return math.min(warningOpacity(Vector3.new(p.X, y + 0.5, p.Z), true), warningOpacity(Vector3.new(p.X, y + 3, p.Z), true))
end

local function partFactor(part, floorY)
	-- law 11 template fix (L14, 2 Dec): test against the live warning floor when it is higher than the cast's own
	if liveWarningFloor and liveWarningFloor > floorY then
		floorY = liveWarningFloor
	end
	if not nearWarning(part) then
		return 1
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
	folder = Workspace:FindFirstChild("StormnetFx")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "StormnetFx"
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

-- Pet performance on the rig: deltas per channel at cast time t. The spider performs every move itself (never hidden).
-- Joints that start each move (Decisions): M1 a foreleg flick (ForeL beat 1, ForeR beat 2, both on the finisher after a
-- rear on the hind pairs); E the rear with fore and mid legs spread to spin the lattice, a pluck down at the release and a
-- shudder at the light; F a crouch with the abdomen swinging side to side to lay the zigzag; R every leg reaching out then
-- hauling in; Q the spinneret skyward, a scuttle in place while the web forms, the cinch and the shudder.
-- Leg channels are authored for the left legs; legR mirrors (x, -y, -z) as the profile's {S} poses do.
local function legR(x, y, z)
	return ang(x, -y, -z)
end

local function legs(out, name, x, y, z)
	out[name .. "L"] = ang(x, y, z)
	out[name .. "R"] = legR(x, y, z)
end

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
		local flick = ramp(t, R - 0.03, C + 0.03) * settle
		if beat == 3 or cast.finisher then
			local rear = ramp(t, W, R - 0.04) * (1 - ramp(t, R, C + 0.05))
			local slam = ramp(t, R, C) * settle
			out.Body = CFrame.new(0, 0.5 * rear - 0.2 * slam, 0.3 * rear) * pitch(22 * rear - 8 * slam)
			legs(out, "Fore", 18 * rear - 8 * flick, -10 * rear - 22 * flick, -34 * rear + 10 * flick)
			legs(out, "Hind", -10 * rear, 6 * rear, 10 * rear)
			legs(out, "Back", -6 * rear, 4 * rear, 8 * rear)
			out.Abdomen = pitch(14 * rear - 10 * slam)
			out.Head = pitch(10 * rear - 12 * slam)
		else
			local side = if beat == 2 then "R" else "L"
			local lift = if side == "L" then ang(18 * load - 8 * flick, -10 * load - 22 * flick, -34 * load + 10 * flick)
				else legR(18 * load - 8 * flick, -10 * load - 22 * flick, -34 * load + 10 * flick)
			out["Fore" .. side] = lift
			out.Body = CFrame.new(0, 0.12 * load, 0.1 * load - 0.12 * flick) * pitch(10 * load - 6 * flick) * ang(0, (if side == "L" then 6 else -6) * flick, 0)
			out.Abdomen = pitch(10 * load - 6 * flick)
			out.Head = pitch(8 * load - 10 * flick)
		end
	elseif slot == "E" then
		local rear = ramp(t, W, R - 0.1) * (1 - ramp(t, R + 0.02, C + 0.1))
		local spin = math.sin((t - W) * 22) * ramp(t, W + 0.05, W + 0.15) * (1 - ramp(t, R - 0.12, R))
		local pluck = ramp(t, R - 0.04, C) * (1 - ramp(t, C + 0.3, C + 0.7))
		local light = (1 - ramp(t, C + 0.4, C + 0.9)) * ramp(t, C + 0.38, C + 0.42)
		local shudder = math.sin(t * 60) * light
		out.Body = CFrame.new(0, 0.45 * rear - 0.08 * pluck, 0.25 * rear - 0.2 * pluck) * pitch(26 * rear - 10 * pluck + 2 * shudder)
		legs(out, "Fore", 22 * rear - 14 * pluck + 8 * spin, -16 * rear - 20 * pluck, -44 * rear + 18 * pluck + 6 * shudder)
		legs(out, "Mid", 10 * rear - 6 * pluck - 8 * spin, -8 * rear - 6 * pluck, -30 * rear + 12 * pluck + 4 * shudder)
		out.Abdomen = pitch(16 * rear - 14 * pluck)
		out.Head = pitch(12 * rear - 8 * pluck)
	elseif slot == "F" then
		local crouch = ramp(t, W, R) * (1 - ramp(t, C + 0.3, E))
		local sway = math.sin((t - W) * 16) * ramp(t, W, W + 0.1) * (1 - ramp(t, C - 0.05, C + 0.15))
		local snap = ramp(t, C - 0.04, C + 0.04) * (1 - ramp(t, C + 0.25, C + 0.6))
		out.Body = CFrame.new(0, -0.35 * crouch, 0) * pitch(-8 * crouch) * ang(0, 18 * sway - 14 * snap, 0)
		out.Abdomen = ang(-12 * crouch, 30 * sway, 0) * pitch(-6 * snap)
		legs(out, "Hind", 0, 14 * crouch, -12 * crouch)
		legs(out, "Back", 0, 8 * crouch, -6 * crouch)
		legs(out, "Fore", -6 * snap, -10 * snap, 8 * snap)
		out.Head = ang(0, -14 * sway, 0)
	elseif slot == "R" then
		local reach = ramp(t, W, R) * (1 - ramp(t, R, C + 0.05))
		local haul = ramp(t, R, C + 0.3) * (1 - ramp(t, C + 0.6, E))
		local pump = math.sin((t - R) * 18) * haul
		out.Body = CFrame.new(0, 0.1 * reach, 0.35 * haul) * pitch(-6 * reach + 8 * haul)
		legs(out, "Fore", 10 * reach - 6 * haul, -18 * reach + 20 * haul, -14 * reach + 12 * haul)
		legs(out, "Mid", -12 * reach + 12 * haul, -16 * reach + 10 * haul, -16 * reach + 10 * haul)
		legs(out, "Back", 10 * reach - 10 * haul, 10 * reach - 10 * haul, -16 * reach + 10 * haul)
		legs(out, "Hind", -6 * reach + 4 * haul, 16 * reach - 16 * haul, -14 * reach + 10 * haul)
		out.Abdomen = pitch(-8 * reach + 16 * haul + 4 * pump)
		out.Head = pitch(-6 * reach + 6 * haul)
	elseif slot == "Q" then
		local rear = ramp(t, W, W + 0.35) * (1 - ramp(t, R - 0.05, C + 0.1))
		local run = ramp(t, W + 0.35, W + 0.5) * (1 - ramp(t, R - 0.1, R + 0.05))
		local g = math.sin((t - W) * 26)
		local cinch = ramp(t, C, C + 0.7) * (1 - ramp(t, C + 1.6, E))
		local shudder = math.sin(t * 55) * ramp(t, C + 1.28, C + 1.32) * (1 - ramp(t, C + 1.35, C + 1.9))
		out.Body = CFrame.new(0, 0.5 * rear + 0.12 * run * math.abs(g) - 0.15 * cinch, 0.2 * rear) * pitch(20 * rear - 6 * cinch + 3 * shudder)
		out.Abdomen = pitch(-30 * rear + 20 * cinch)
		legs(out, "Fore", 20 * rear + 18 * g * run - 10 * cinch, -18 * rear + 16 * cinch, -40 * rear + 14 * cinch + 6 * shudder)
		legs(out, "Mid", -18 * g * run - 6 * cinch, -10 * rear + 10 * cinch, -32 * rear + 12 * cinch)
		legs(out, "Back", 18 * g * run + 4 * cinch, 10 * rear - 10 * cinch, -28 * rear + 12 * cinch)
		legs(out, "Hind", -10 * rear - 18 * g * run + 6 * cinch, 20 * rear - 16 * cinch, -20 * rear + 12 * cinch)
		out.Head = pitch(-8 * rear + 6 * cinch)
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

-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Species helpers: soft field, line and orb sets, silk ribbons, silk and lit bars
-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- The template's beast forms are not used (the spider performs on its own rig); FORMS stays empty for part 08.

-- The cast's soft field (Q cloud, E apex haze, R dust skirt), or nil when the helper is missing. Call it before the move
-- adds any element: elements run last-added first, so the flush added here runs after every layer.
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
					warn("[S25] soft: " .. tostring(err))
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

-- A SoftLine set for this cast. kind "silk": ivory-gold bodies with a dim middle on the BeamStrip strand; kind "bolt":
-- storm-yellow lightning bodies with a white middle on the BoltStrip strands. Ended at endCast.
local LINE_KINDS = {
	silk = { strip = "BeamStrip", colour = { emissive = ART.silk, core = ART.silk, dark = ART.dark },
		settings = { bodyCore = 0.3, bodySolid = 0.9, bodyBrightness = 1.4, bodyTaper = 1, overlap = 0.1 } },
	lit = { strip = "BeamStrip", colour = { emissive = ART.lit, core = ART.core, dark = ART.deep },
		settings = { bodyCore = 0.4, bodySolid = 0.75, bodyBrightness = 2.4, bodyTaper = 1, overlap = 0.1 } },
	bolt = { strip = "BoltStrip", colour = { emissive = ART.lit, core = ART.core, dark = ART.dark },
		settings = { bodyCore = 0.5, bodySolid = 0.7, bodyBrightness = 3.0 } },
}
local function lineSet(cast, kind)
	cast.lines = cast.lines or {}
	if cast.lines[kind] == nil then
		cast.lines[kind] = false
		local def = LINE_KINDS[kind]
		if Line and def and (not Line.Ready or Line.Ready()) then
			local floorY = cast.floorY
			local ok, set = pcall(Line.New, {
				castId = cast.id,
				quality = qualityOf(cast),
				speciesId = KIT_ID,
				floorY = floorY,
				library = "Energy",
				strip = def.strip,
				colour = def.colour,
				settings = def.settings,
				warning = function(pos)
					return law11Factor(pos, floorY)
				end,
				onError = function(err)
					warn("[S25] line: " .. tostring(err))
				end,
			})
			cast.lines[kind] = if ok then set else false
		end
	end
	return cast.lines[kind] or nil
end

-- A thread (straight, no jitter) or a bolt (jagged) on a line set; nil without the helper.
local function newThread(cast, kind, width, o)
	local set = lineSet(cast, kind)
	if not set then
		return nil
	end
	o = o or {}
	local ok, bolt = pcall(Line.Bolt, set, {
		width = width * 1.6,
		body = width,
		bodyLegs = o.legs or (if kind == "bolt" then nil else 1),
		forks = o.forks or 0,
		reducedForks = o.reducedForks or 0,
		colour = o.colour,
	})
	return if ok then bolt else nil
end

local function poseThread(bolt, a, b, alpha, width, o)
	if not bolt then
		return
	end
	o = o or {}
	pcall(Line.Pose, bolt, a, b, {
		alpha = alpha,
		width = width * 1.6,
		body = width,
		amp = o.amp or 0,
		kink = o.kink or 0,
		grow = o.grow or 1,
		bow = o.bow or 0,
		taper = 1,
		t = o.t,
	})
end

local function hideThread(bolt)
	if bolt then
		pcall(Line.Hide, bolt)
	end
end

-- An orb set (pulse beads, the apex knot, the white ball). Ended at endCast.
local function orbSet(cast)
	if cast.orbs == nil then
		cast.orbs = false
		if Orb and (not Orb.Ready or Orb.Ready()) then
			local ok, set = pcall(Orb.New, {
				castId = cast.id,
				quality = qualityOf(cast),
				speciesId = KIT_ID,
				colour = ART.lit,
				core = ART.core,
				tint = { emissive = ART.lit, dark = ART.deep },
				onError = function(err)
					warn("[S25] orb: " .. tostring(err))
				end,
			})
			cast.orbs = if ok then set else false
		end
	end
	return cast.orbs or nil
end

local function newOrb(cast, o)
	local set = orbSet(cast)
	if not set then
		return nil
	end
	local ok, orb = pcall(Orb.Add, set, o)
	return if ok then orb else nil
end

local function placeOrb(orb, pos, d, alpha)
	if orb then
		pcall(Orb.Place, orb, pos, d, alpha, alpha)
	end
end

local function hideOrb(orb)
	if orb then
		pcall(Orb.Hide, orb)
	end
end

-- Silk ribbons: own untextured camera-facing Beams (the SoftLine body pattern; not plain parts and not Flip beams) for
-- the many fine strands of a web (E's grid, the Q rings). Attachments live on Terrain. Fade through law 11 at the lower
-- end. Destroyed at endCast.
-- Merged-check fix (12 Dec): ended casts return their ribbons to a module pool instead of destroying them, so a Q
-- (8 spokes and up to 80 chords) no longer builds 3 instances per strand in its acceptance frame.
local ribbonFree = {}
local function silkRibbon(cast, colour, emission)
	local terrain = Workspace:FindFirstChildOfClass("Terrain")
	if not terrain then
		return nil
	end
	local pooled = table.remove(ribbonFree)
	while pooled and not (pooled.beam.Parent and pooled.a0.Parent and pooled.a1.Parent) do
		pooled = table.remove(ribbonFree)
	end
	if pooled then
		pooled.colour = colour or ART.silk
		pooled.beam.Color = ColorSequence.new(pooled.colour)
		pooled.beam.LightEmission = emission or 0.25
		pooled.beam.Transparency = NumberSequence.new(1)
		pooled.beam.Enabled = false
		cast.ribbons = cast.ribbons or {}
		table.insert(cast.ribbons, pooled)
		return pooled
	end
	local a0 = Instance.new("Attachment")
	a0.Name = "S25Silk"
	a0.Parent = terrain
	local a1 = Instance.new("Attachment")
	a1.Name = "S25Silk"
	a1.Parent = terrain
	local beam = Instance.new("Beam")
	beam.Attachment0, beam.Attachment1 = a0, a1
	beam.FaceCamera = true
	beam.Segments = 1
	beam.Color = ColorSequence.new(colour or ART.silk)
	beam.LightEmission = emission or 0.25
	beam.LightInfluence = 0.6
	beam.Transparency = NumberSequence.new(1)
	beam.Enabled = false
	beam.Parent = terrain
	local r = { beam = beam, a0 = a0, a1 = a1, colour = colour or ART.silk }
	cast.ribbons = cast.ribbons or {}
	table.insert(cast.ribbons, r)
	return r
end

local function poseRibbon(cast, r, a, b, alpha, width, colour, emission)
	if not r then
		return
	end
	local f = math.min(law11Factor(a, cast.floorY), law11Factor(b, cast.floorY))
	local al = alpha * f
	if al <= 0.01 then
		r.beam.Enabled = false
		return
	end
	r.a0.WorldPosition, r.a1.WorldPosition = a, b
	r.beam.Width0, r.beam.Width1 = width, width
	r.beam.Transparency = NumberSequence.new(1 - al)
	if colour and colour ~= r.colour then
		r.colour = colour
		r.beam.Color = ColorSequence.new(colour)
	end
	if emission then
		r.beam.LightEmission = emission
	end
	r.beam.Enabled = true
end

local function freeRibbons(cast)
	for _, r in cast.ribbons or {} do
		r.beam.Enabled = false
		if #ribbonFree < 160 then
			table.insert(ribbonFree, r)
		else
			r.beam:Destroy()
			r.a0:Destroy()
			r.a1:Destroy()
		end
	end
	cast.ribbons = nil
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
	-- Merged-check fix (12 Dec): a parked handle is not re-pivoted every frame (elements hide their pieces each frame
	-- before contact and after the fade).
	if h and not h.released and not (h.Part and h.Part.Position.Y < -4000) then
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

-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Silk membranes and cocoon wraps (Rework 1, lead return 10 Dec: mass that belongs to each move)
-- ════════════════════════════════════════════════════════════════════════════════════════════════
local SoftPane = optional("AbilitySoftPane")

local function paneSetOf(cast)
	if cast.paneSet == nil then
		cast.paneSet = false
		if SoftPane and SoftPane.Ready and SoftPane.Ready() then
			local ok, set = pcall(SoftPane.New, { castId = cast.id, quality = qualityOf(cast), speciesId = KIT_ID, colour = ART.membrane,
				rim = false, edge = false, base = false })
			cast.paneSet = if ok then set else false
		end
	end
	return cast.paneSet or nil
end

-- A silk membrane: one AbilitySoftPane fill (GlassPane kit mesh, no rims: the lit bars and threads are its edges),
-- translucent ivory-gold SmoothPlastic, in cast.handles so law 11 fades it and endCast releases it.
local function membrane(cast, colour)
	local set = paneSetOf(cast)
	if not set then
		return nil
	end
	local ok, pane = pcall(SoftPane.Add, set, { colour = colour or ART.membrane, shell = 0, rim = false, edge = false, base = false })
	if not ok or not pane or not pane.fill then
		return nil
	end
	if pane.fill.Part then
		pane.fill.Part.Material = Enum.Material.SmoothPlastic
	end
	table.insert(cast.handles, pane.fill)
	return pane.fill
end

-- Pose a membrane as the quad a-b (bottom edge) to c-d (top edge, c over a): a sheet in that plane, its bottom-edge
-- centre at the bottom midpoint (the GlassPane pivot), mean width of the two edges.
local function placeQuad(h, a, b, c, d, alpha)
	if not h then
		return
	end
	local m0, m1 = (a + b) * 0.5, (c + d) * 0.5
	local xv = if (b - a).Magnitude > 0.05 then b - a else d - c
	local yv = m1 - m0
	local height = yv.Magnitude
	local width = ((b - a).Magnitude + (d - c).Magnitude) * 0.5
	if alpha <= 0.01 or width < 0.2 or height < 0.2 or xv.Magnitude < 0.05 then
		hide(h)
		return
	end
	local x = xv.Unit
	local y = yv - x * yv:Dot(x)
	if y.Magnitude < 0.05 then
		hide(h)
		return
	end
	h:SetSize(Vector3.new(width, height, 0.35))
	h:PivotTo(CFrame.fromMatrix(m0, x, y.Unit))
	h:SetTransparency(1 - math.clamp(alpha, 0, 1))
end

-- Cocoon wraps on struck mobs: a silk HelixCoil wound round each enemy within `radius` (flat) of `centre` at t0,
-- winding up over 0.25 s and following the model until t1. An art budget only (6 Full, 3 Reduced); damage is the server's.
local function wrapMobs(cast, centre, radius, t0, t1)
	local cap = if qualityOf(cast) == "Reduced" then 3 else 6
	at(cast, t0, function()
		local found = {}
		for _, m in CollectionService:GetTagged(ENEMY_TAG) do
			if m:IsA("Model") and m.Parent then
				local p, ext = enemyTop(m)
				local d = flat(p - centre).Magnitude
				if d <= radius then
					table.insert(found, { m = m, d = d, ext = ext })
				end
			end
		end
		table.sort(found, function(x, y)
			return x.d < y.d
		end)
		for i = 1, math.min(cap, #found) do
			local f = found[i]
			local coil = mesh(cast, "HelixCoil", ART.silk, Enum.Material.Neon)
			if coil and coil.Part then
				coil.Part.Material = Enum.Material.SmoothPlastic
			end
			local w = math.clamp(math.max(f.ext.X, f.ext.Z) * 1.15 + 1, 3, 14)
			local hh = math.clamp(f.ext.Y * 1.05, 3, 16)
			element(cast, function(t)
				if not coil then
					return false
				end
				local g = smooth(lin(t, t0, t0 + 0.25)) * (1 - lin(t, t1 - 0.25, t1))
				if g <= 0.01 or not f.m.Parent then
					hide(coil)
					return t < t1
				end
				local p = enemyTop(f.m)
				local foot = Vector3.new(p.X, math.min(p.Y - hh * 0.5, cast.floorY + 0.2), p.Z)
				coil:SetSize(Vector3.new(w, hh * g, w))
				coil:PivotTo(CFrame.new(foot) * CFrame.Angles(0, t * 5, 0))
				return t < t1
			end)
		end
	end)
end

-- A bar along a -> b: a pooled BeamCylinder (pivot at its base, +Y along the bar). Silk bars are SmoothPlastic
-- ivory-gold with the graphite outline; lit bars Neon storm yellow; cores Neon white-hot without an outline.
local function barFrame(a, b)
	local d = b - a
	local up = if math.abs(d.Unit:Dot(UP)) > 0.98 then Vector3.xAxis else UP
	return CFrame.lookAt(a, b, up) * CFrame.Angles(-math.pi / 2, 0, 0)
end

local function bar(cast, kind)
	local h
	if kind == "core" then
		h = acquire(cast, "BeamCylinder", { material = Enum.Material.Neon, color = ART.core, transparency = 0, outline = false })
	elseif kind == "edge" then
		h = acquire(cast, "BeamCylinder", { material = Enum.Material.Neon, color = ART.lit, transparency = 0, outline = false })
	elseif kind == "flat" then
		h = acquire(cast, "BeamCylinder", { material = Enum.Material.Neon, color = ART.silk, transparency = 0, outline = false })
		if h and h.Part then
			h.Part.Material = Enum.Material.SmoothPlastic
		end
	elseif kind == "lit" then
		h = mesh(cast, "BeamCylinder", ART.lit, Enum.Material.Neon)
	else
		h = mesh(cast, "BeamCylinder", ART.silk, Enum.Material.Neon)
		if h and h.Part then
			h.Part.Material = Enum.Material.SmoothPlastic
		end
	end
	if h then
		h.barKind = kind
	end
	return h
end

-- Switch a bar between silk and lit (material and colour), only when it changes.
local function setBarKind(h, kind)
	if not h or h.barKind == kind or not h.Part then
		return
	end
	h.barKind = kind
	if kind == "lit" then
		h.Part.Material = Enum.Material.Neon
		h.Part.Color = ART.lit
	else
		h.Part.Material = Enum.Material.SmoothPlastic
		h.Part.Color = ART.silk
	end
end

local function placeBar(h, a, b, width, alpha)
	if not h then
		return
	end
	local len = (b - a).Magnitude
	if len < 0.05 or (alpha or 1) <= 0.01 then
		hide(h)
		return
	end
	h:SetSize(Vector3.new(width, len, width))
	h:PivotTo(barFrame(a, b))
	h:SetTransparency(1 - (alpha or 1))
end

-- A crackle sheaf: `n` storm-yellow bolts fanning up from `base` to `height`, a white-hot core and BoltStrip strands,
-- born at t0 (grows 0.06 s, holds, gone by t0 + life). The M1 pulse burst.
local function sheaf(cast, base, height, n, t0, facing, life, spread)
	life = life or 0.4
	spread = spread or 0.7
	local bolts, strands, webs = {}, {}, {}
	for i = 1, n do
		bolts[i] = bar(cast, "lit")
	end
	local core = bar(cast, "core")
	local reduced = qualityOf(cast) == "Reduced"
	for i = 1, (if reduced then 1 else math.min(5, n)) do
		strands[i] = newThread(cast, "bolt", 1.3)
	end
	-- Silk membranes between the lit ribs (two bands per gap): the burst reads as a sheet of web, not loose wires.
	-- Reduced (merged-check fix, 12 Dec): one band per gap over the same span, so the sheet keeps its outline.
	for i = 1, n - 1 do
		webs[i] = if reduced then { membrane(cast) } else { membrane(cast), membrane(cast) }
	end
	local fwd = unitFlat(facing or cast.dir)
	local side = right(fwd)
	element(cast, function(t)
		local g = outBack(lin(t, t0, t0 + 0.06))
		local fade = 1 - lin(t, t0 + life * 0.45, t0 + life)
		if t < t0 or fade <= 0 then
			for _, b in bolts do
				hide(b)
			end
			hide(core)
			for _, s in strands do
				hideThread(s)
			end
			for _, w in webs do
				hide(w[1])
				hide(w[2])
			end
			return t < t0 + life + 0.05
		end
		local tips = {}
		for i, b in bolts do
			local a = (i - (n + 1) / 2) / math.max(1, n - 1) * 1.1
			tips[i] = base + UP * (height * g * (1 - 0.12 * math.abs(a))) + side * (height * spread * a) * g + fwd * (0.15 * height * math.sin(i * 2.1))
			placeBar(b, base, tips[i], if n >= 6 then 2.0 else 1.5, fade)
		end
		for i, w in webs do
			local lo = base + UP * 0.3
			if not w[2] then
				placeQuad(w[1], lo, lo, base:Lerp(tips[i], 0.92), base:Lerp(tips[i + 1], 0.92), 0.65 * fade)
				continue
			end
			placeQuad(w[1], lo, lo, base:Lerp(tips[i], 0.5), base:Lerp(tips[i + 1], 0.5), 0.65 * fade)
			placeQuad(w[2], base:Lerp(tips[i], 0.5), base:Lerp(tips[i + 1], 0.5), base:Lerp(tips[i], 0.92), base:Lerp(tips[i + 1], 0.92), 0.65 * fade)
		end
		placeBar(core, base, base + UP * (height * 0.6 * g), if n >= 6 then 2.6 else 2.0, fade)
		for i, s in strands do
			local a = (i - (#strands + 1) / 2) * 0.45
			poseThread(s, base, base + UP * (height * g) + side * (height * 0.4 * a), fade, 1.3, { amp = 0.8, kink = 1.2, t = t })
		end
		return true
	end)
end

-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Moves
-- ════════════════════════════════════════════════════════════════════════════════════════════════
local function floorOf(cast, p)
	return Vector3.new(p.X, cast.floorY, p.Z)
end

local function partOrigin(cast, part, fallback)
	local o = part and part.footprint and part.footprint.origin
	if typeof(o) == "Vector3" then
		return floorOf(cast, o)
	end
	return fallback
end

-- A pulse bead (SoftOrb) at `pos`, faded through law 11.
local function placeBead(cast, orb, pos, d, alpha)
	if alpha <= 0.01 then
		hideOrb(orb)
		return
	end
	placeOrb(orb, pos, d, alpha * law11Factor(pos, cast.floorY))
end

local M = {}

-- ── M1 Thread zap: three flicks, each a thread to the target with a pulse that bursts at its end ───────────
M.M1 = function(cast)
	local k = cast.k
	local beat = cast.beat or 1
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local fp = cast.fp
	local reduced = qualityOf(cast) == "Reduced"
	local o = partOrigin(cast, { footprint = fp }, cast.casterFloor)
	local ends = {}
	if beat == 1 then
		-- A fan flick: three threads (centre and +-35 deg) to 0.7 of the F-S radius, three sheaves 10 / 8 / 8 tall.
		local r = (fp.radius or 21.6) * 0.7
		for _, a in { 0, -35, 35 } do
			table.insert(ends, { pt = cast.casterFloor + turnFlat(dir, a) * r, h = if a == 0 then 12 else 10, n = if reduced then 2 else 4 })
		end
	elseif beat == 2 then
		-- A lane flick: one long thread down the L-S to 0.9 of its length; the pulse runs all the way.
		local len = fp.length or 42.5
		table.insert(ends, { pt = o + dir * (len * 0.9), h = 12, n = if reduced then 3 else 5, along = { 0.35, 0.65 } })
	else
		-- The finisher: one thread to the disc's centre and a crown of six bolts 14 tall (a shock: it runs every thread).
		table.insert(ends, { pt = o, h = 22, n = if reduced then 5 else 8, finisher = true })
	end
	local srcAt -- the socket, followed until the pulse leaves it (attached), then frozen
	for i, e in ends do
		local thread = newThread(cast, "silk", 0.7)
		local arc = (i == 1 or not reduced) and newThread(cast, "bolt", 1.4) or nil
		local bead = newOrb(cast, { size = 3.2, core = 0.6, coreOff = 0.1, shell = 0.15, glow = 3.4, life = 1, hero = i == 1 })
		local tip = e.pt + UP * 1.2
		element(cast, function(t)
			if t < R - 0.08 then
				return true
			end
			if t < C or not srcAt then
				srcAt = socketOf(cast)
			end
			local src = srcAt
			local grow = smooth(lin(t, R - 0.08, R + 0.02))
			local fade = 1 - lin(t, C + 0.22, E - 0.02)
			if fade <= 0 then
				hideThread(thread)
				hideThread(arc)
				hideOrb(bead)
				return t < E
			end
			-- The thread: silk, bowing a little as it flies, taut on arrival.
			poseThread(thread, src, tip, fade, 0.7, { grow = grow, bow = 1.2 * (1 - grow) })
			-- The pulse: a storm-yellow bead racing down it from the release to the contact.
			local u = lin(t, R + 0.0, C)
			if t >= R and u < 1 then
				placeBead(cast, bead, src:Lerp(tip, smooth(u)), 3.2, 1)
			else
				hideOrb(bead)
			end
			-- A thick lightning arc rides the lit thread behind the pulse, then fades with the burst.
			local la = ramp(t, R, R + 0.03) * (1 - ramp(t, C + 0.12, C + 0.28))
			if la > 0.01 then
				poseThread(arc, src, src:Lerp(tip, math.max(0.05, smooth(math.min(1, u)))), la * fade, 1.4, { amp = 0.7, kink = 1.0, t = t })
			else
				hideThread(arc)
			end
			return t < E
		end)
		local soft = (not e.finisher) and softField(cast) or nil
		if soft then
			local lobes = {}
			for j = 1, (if reduced then 2 else 3) do
				table.insert(lobes, Soft.Lobe(soft, ART.dark, false, nil, { name = "beatPuff", cell = 16 }))
			end
			element(cast, function(t)
				local g = smooth(lin(t, C, C + 0.1)) * (1 - lin(t, C + 0.35, E - 0.02))
				for j, l in lobes do
					if g > 0.02 then
						Soft.Place(l, e.pt + UP * 1.8 + right(dir) * ((j - 2) * 3.4) * (1 + lin(t, C, E)), 3.6, 0.55 + 0.45 * g)
					end
				end
				return t < E
			end)
		end
		at(cast, C, function()
			sheaf(cast, e.pt, e.h, e.n, C, dir, if e.finisher then 0.55 else 0.4, if e.finisher then 1.15 else 0.8)
			speciesBurst(cast, "ThreadPulse", { at = e.pt + UP * (e.h * 0.45), size = e.h * 1.5, color = { emissive = ART.lit, dark = ART.dark } }, { "Energy", "SparkShower" })
			for _, f in (if reduced then {} else e.along) or {} do -- Reduced: the ThreadPulse alone (merged-check fix)
				local src = srcAt or socketOf(cast)
				burst(cast, "Energy", "SparkShower", { at = src:Lerp(tip, f), size = 6, color = { emissive = ART.lit, dark = ART.deep } })
			end
		end)
		wrapMobs(cast, e.pt, if e.finisher then (fp.radius or 14.4) else 6, C, E)
	end
	at(cast, R, function()
		speciesBurst(cast, "SilkSpin", { at = socketOf(cast), size = 5, direction = dir, color = { emissive = ART.silk, dark = ART.dark } }, { "Energy", "EnergyMotes" })
	end)
	if beat == 3 then
		local radius = fp.radius or 14.4
		local spokes = {}
		for i = 1, (if reduced then 4 else 6) do
			spokes[i] = bar(cast, "lit")
		end
		local side = right(dir)
		element(cast, function(t)
			local a = ramp(t, C - 0.01, C + 0.04) * (1 - ramp(t, C + 0.3, C + 0.5))
			for i, b in spokes do
				local th = rad(30 + (i - 1) * 360 / #spokes)
				if a <= 0.01 then
					hide(b)
				else
					local tip = o + (dir * math.cos(th) + side * math.sin(th)) * (radius * 0.95 * smooth(lin(t, C, C + 0.1)))
					placeBar(b, o + UP * 0.6, tip + UP * 0.6, 0.9, a)
				end
			end
			return t < C + 0.55
		end)
		local soft = softField(cast)
		if soft then
			local lobes = {}
			for i = 1, (if reduced then 3 else 6) do
				local an = i * math.pi * 2 / (if reduced then 3 else 6)
				table.insert(lobes, { tok = Soft.Lobe(soft, ART.dark, false, nil, { name = "zapPuff", cell = 16 }), off = Vector3.new(math.cos(an) * 5.5, 2.2, math.sin(an) * 5.5) })
			end
			element(cast, function(t)
				local g = smooth(lin(t, C, C + 0.15)) * (1 - lin(t, C + 0.5, E - 0.05))
				for _, l in lobes do
					if g > 0.02 then
						Soft.Place(l.tok, o + l.off * (1 + lin(t, C, E)), 4.8, 0.55 + 0.45 * g)
					end
				end
				return t < E
			end)
		end
		at(cast, C, function()
			burst(cast, "Impact", "ShockRingGround", { at = o, size = radius * 1.7, color = { emissive = ART.lit, dark = ART.dark } })
			burst(cast, "Energy", "Starburst", { at = o + UP * 9, size = 16, color = { emissive = ART.core, dark = ART.deep } })
		end)
	end
end

-- ── E Storm lattice: a tent of silk bars over a lattice woven at head height; it drops and lights ─────────
M.E = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local side = right(dir)
	local reduced = qualityOf(cast) == "Reduced"
	local parts = partTimes(cast)
	local p1 = parts[1] or { at = C }
	local p2 = parts[2] or { at = C + 0.4 }
	local T = partOrigin(cast, p1, cast.casterFloor + dir * 26)
	local RAD, APEX, HEAD = 21, 25, 5.5
	local LIGHT = p2.at
	local soft = softField(cast)
	local N = if reduced then 8 else 10
	local bars, cores = {}, {}
	local rims = {}
	for i = 1, N do
		local a = rad(18 + (i - 1) * 360 / N)
		rims[i] = T + (dir * math.cos(a) + side * math.sin(a)) * RAD
		bars[i] = bar(cast, if reduced then "flat" else "silk")
		cores[i] = bar(cast, "edge")
	end
	-- Silk membranes (acquired before the chords so the 120 / 50 mesh budget never denies them; r1a lost them).
	local BANDS = if reduced then { 0, 0.45, 0.8 } else { 0, 0.3, 0.56, 0.8 }
	local faces = {}
	for i = 1, N do
		faces[i] = {}
		for b_ = 1, #BANDS - 1 do
			faces[i][b_] = membrane(cast)
		end
	end
	local knot = newOrb(cast, { size = 3.5, core = 0.6, coreOff = 0.1, shell = 0.1, glow = 3.6, life = 3, hero = true })
	-- The crush: after the light the bars fall inward onto the lattice.
	local function crushOf(t)
		return smooth(lin(t, LIGHT + 0.2, LIGHT + 0.55))
	end
	local function apexAt(t)
		return T + UP * (APEX * (1 - 0.75 * crushOf(t)))
	end
	-- Lit: the drop lights the tent (R..C+0.3, "it drops and lights") and the stun lights it again at part 2.
	local function litOf(t)
		local drop = ramp(t, R - 0.02, R + 0.03) * (1 - ramp(t, C + 0.2, C + 0.32))
		local stun = ramp(t, LIGHT - 0.02, LIGHT + 0.02) * (1 - ramp(t, LIGHT + 0.5, LIGHT + 0.75))
		return math.max(drop, stun)
	end
	local function barTop(i, t)
		local g = smooth(lin(t, W + 0.05 + i * 0.02, W + 0.3 + i * 0.02))
		local rim = rims[i]:Lerp(T, 0.45 * crushOf(t))
		return rim, rim:Lerp(apexAt(t), g), g
	end
	-- Chord rings round the tent (the web woven between the bars): silk, lit with the bars.
	local RINGS = if reduced then { 0.5 } else { 0.28, 0.54, 0.8 }
	local chords = {}
	for r_ = 1, #RINGS do
		chords[r_] = {}
		for i = 1, N do
			chords[r_][i] = bar(cast, "flat")
		end
	end
	element(cast, function(t)
		local fade = 1 - lin(t, E - 0.45, E - 0.05)
		local lit = litOf(t)
		for r_, f in RINGS do
			for i = 1, N do
				local h = chords[r_][i]
				local j = i % N + 1
				local ra, ta, ga = barTop(i, t)
				local rb, tb, gb = barTop(j, t)
				local born = smooth(lin(t, W + 0.25 + r_ * 0.06, W + 0.4 + r_ * 0.06))
				if born <= 0.01 or fade <= 0 or ga < f or gb < f then
					hide(h)
				else
					placeBar(h, ra:Lerp(apexAt(t), f), rb:Lerp(apexAt(t), f), 1.1, fade * born)
				end
			end
		end
		return t < E
	end)
	element(cast, function(t)
		local fade = 1 - lin(t, E - 0.45, E - 0.05)
		local lit = litOf(t)
		local crush = crushOf(t)
		local apex = apexAt(t)
		for i = 1, N do
			local g = smooth(lin(t, W + 0.05 + i * 0.02, W + 0.3 + i * 0.02))
			if g <= 0.01 or fade <= 0 then
				hide(bars[i])
				hide(cores[i])
			else
				local rim = rims[i]:Lerp(T, 0.45 * crush)
				-- Bars grow from the rim up to the apex ("spun in half a second").
				local top = rim:Lerp(apex, g)
				-- The bar stays ivory-gold silk; the light is a storm-yellow edge riding its outer face (rework return:
				-- yellow only on lit edges, threads and arcs).
				placeBar(bars[i], rim, top, 2.4, fade)
				if lit > 0.05 then
					local out = flat(rims[i] - T).Unit * 1.25
					placeBar(cores[i], rim + out + UP * 0.2, rim:Lerp(top, 0.92) + out * 0.5, 0.9, lit * fade)
				else
					hide(cores[i])
				end
			end
		end
		local kg = smooth(lin(t, W + 0.25, W + 0.4))
		if kg > 0 and fade > 0 then
			placeBead(cast, knot, apex, 3.5 * kg + 3 * spike(t, LIGHT, 0.03, 0.3), fade)
		else
			hideOrb(knot)
		end
		return t < E
	end)
	-- Silk membranes: the tent's faces are translucent ivory-gold sheets between the bars (bands up each face); the bars
	-- are their edges and only those light storm yellow. They grow with the bars and crush with the tent.
	element(cast, function(t)
		local fade = 1 - lin(t, E - 0.45, E - 0.05)
		local apex = apexAt(t)
		for i = 1, N do
			local j = i % N + 1
			local ra, _, ga = barTop(i, t)
			local rb, _, gb = barTop(j, t)
			for b_, h in faces[i] do
				local f0, f1 = BANDS[b_], BANDS[b_ + 1]
				if fade <= 0 or ga < f1 or gb < f1 then
					hide(h)
				else
					placeQuad(h, ra:Lerp(apex, f0) + UP * 0.2, rb:Lerp(apex, f0) + UP * 0.2, ra:Lerp(apex, f1), rb:Lerp(apex, f1), 0.62 * fade)
				end
			end
		end
		return t < E
	end)
	wrapMobs(cast, T, RAD, C, E)
	-- The lattice: G x G silk grid lines clipped to the disc, woven at head height (W+0.25..R), dropped in the travel
	-- (R..C), lit storm yellow at the light, then silk again under the crushed tent.
	local G = if reduced then 5 else 7
	local lines = {}
	for axis = 1, 2 do
		for j = 1, G do
			local off = (j - (G + 1) / 2) * (2 * RAD / (G + 1))
			local half = math.sqrt(math.max(0, RAD * RAD - off * off)) * 0.97
			local along = if axis == 1 then dir else side
			local across = if axis == 1 then side else dir
			table.insert(lines, {
				a = T + across * off - along * half,
				b = T + across * off + along * half,
				born = W + 0.25 + ((axis - 1) * G + j) * (0.4 / (2 * G)),
				r = silkRibbon(cast, ART.silk, 0.25),
			})
		end
	end
	element(cast, function(t)
		local fade = 1 - lin(t, E - 0.5, E - 0.05)
		local y = HEAD * (1 - smooth(lin(t, R, C))) + 0.35
		local lit = litOf(t)
		for _, ln in lines do
			local g = smooth(lin(t, ln.born, ln.born + 0.12))
			if g <= 0 or fade <= 0 then
				poseRibbon(cast, ln.r, ln.a, ln.b, 0, 0.1)
			else
				local a = ln.a + UP * y
				local b = a:Lerp(ln.b + UP * y, g)
				if lit > 0.3 then
					poseRibbon(cast, ln.r, a, b, fade, 1.3, ART.lit, 1)
				else
					poseRibbon(cast, ln.r, a, b, fade * 0.95, 0.85, ART.silk, 0.25)
				end
			end
		end
		return t < E
	end)
	-- The spinning thread from the socket to the apex knot while it spins the web (attached: followed every frame).
	local spin = newThread(cast, "silk", 0.4)
	element(cast, function(t)
		local a = smooth(lin(t, W, W + 0.2)) * (1 - lin(t, R, C + 0.1))
		if a <= 0.01 then
			hideThread(spin)
			return t < C + 0.2
		end
		poseThread(spin, socketOf(cast), apexAt(t), a, 0.4, { grow = smooth(lin(t, W, W + 0.2)) })
		return true
	end)
	-- Bolts crawl the bars at the light.
	local crawl = {}
	for i = 1, (if reduced then 3 else 6) do
		crawl[i] = newThread(cast, "bolt", 1.6, { forks = 1 })
	end
	element(cast, function(t)
		local a = math.max(ramp(t, LIGHT - 0.01, LIGHT + 0.02) * (1 - ramp(t, LIGHT + 0.25, LIGHT + 0.45)), 0.85 * litOf(t))
		for i, b in crawl do
			if a <= 0.01 then
				hideThread(b)
			else
				local rim = rims[((i * 3 + math.floor(t * 12)) % N) + 1]
				poseThread(b, apexAt(t), rim + UP * 0.4, a, 2.0, { amp = 1.0, kink = 1.5, t = t })
			end
		end
		return t < E
	end)
	-- Tier 2 second set piece and the dark layer: a dark slate storm cloud above and behind the tent (Soft lobes over a
	-- BoulderRound core), lit from inside, whose bolt drops and lights the tent (at R) and stuns (at the light).
	local CLOUD = T + dir * 16 + UP * 20
	local cloudCore = mesh(cast, "BoulderRound", ART.cloud, Enum.Material.Neon)
	if cloudCore and cloudCore.Part then
		cloudCore.Part.Material = Enum.Material.SmoothPlastic
	end
	if soft then
		local lobes = {}
		local n = if reduced then 5 else 11
		for i = 1, n do
			local across = ((i - 1) / math.max(1, n - 1) - 0.5) * 2
			table.insert(lobes, { tok = Soft.Lobe(soft, if i % 3 == 0 then ART.grey elseif i % 3 == 1 then ART.dark else ART.cloud, false, nil, { name = "tentCloud", cell = 40 }),
				off = side * (across * 30) + dir * (math.sin(i * 2.39) * 5) + UP * ((i % 3) * 2.5 - 2) })
		end
		element(cast, function(t)
			local g = smooth(lin(t, W, R)) * (1 - lin(t, E - 0.6, E - 0.1))
			for _, l in lobes do
				if g > 0.02 then
					Soft.Place(l.tok, CLOUD + l.off * (0.7 + 0.3 * g), 9 * (0.6 + 0.4 * g), 0.55 + 0.45 * g)
				end
			end
			return t < E
		end)
	end
	local cloudBolt = newThread(cast, "bolt", 2.2, { forks = 2, reducedForks = 1 })
	local cloudGlow = newOrb(cast, { size = 10, core = 0.35, coreOff = 0.1, shell = 0.25, glow = 3.2, life = 3, hero = false })
	element(cast, function(t)
		local cg = smooth(lin(t, W + 0.12, R + 0.05)) * (1 - lin(t, E - 0.5, E - 0.15))
		if cg <= 0.01 or not cloudCore then
			hide(cloudCore)
		else
			cloudCore:SetSize(Vector3.new(30, 9, 14) * cg)
			cloudCore:PivotTo(CFrame.new(CLOUD - UP * 1.5) * CFrame.Angles(0, 0.4, 0))
		end
		local a = math.max(ramp(t, R - 0.06, R - 0.01) * (1 - ramp(t, R + 0.12, R + 0.25)), ramp(t, LIGHT - 0.05, LIGHT) * (1 - ramp(t, LIGHT + 0.15, LIGHT + 0.3)))
		if a > 0.01 then
			poseThread(cloudBolt, CLOUD - UP * 3, apexAt(t), a, 2.2, { amp = 1.6, kink = 2.2, t = t })
		else
			hideThread(cloudBolt)
		end
		local glow = cg * math.max(a, 0.25 + 0.2 * math.sin(t * 19))
		if glow > 0.03 then
			placeBead(cast, cloudGlow, CLOUD + side * (8 * math.sin(t * 2.3)), 10 + 6 * a, glow)
		else
			hideOrb(cloudGlow)
		end
		return t < E
	end)
	-- The dark layer at the floor: a graphite storm skirt round the rim, kicked up as the lattice drops (R..C).
	if soft then
		local skirt = {}
		for i = 1, (if reduced then 5 else 10) do
			table.insert(skirt, { tok = Soft.Lobe(soft, if i % 2 == 0 then ART.dark else ART.cloud, false, nil, { name = "tentSkirt", cell = 16 }), i = i })
		end
		element(cast, function(t)
			local g = smooth(lin(t, R - 0.1, C + 0.05)) * (1 - lin(t, E - 0.7, E - 0.1))
			for _, l in skirt do
				if g > 0.02 then
					local a = rims[((l.i - 1) * N // #skirt) + 1]
					local p = a:Lerp(T, 0.45 * crushOf(t))
					Soft.Place(l.tok, p + UP * 2.2 + (p - T).Unit * 1.5 * g, 4.2 * (0.6 + 0.4 * g), 0.5 + 0.5 * g)
				end
			end
			return t < E
		end)
	end
	-- Niagara: source silk spray at the socket; path the crackle over the dropped lattice at the light; contact rings.
	at(cast, W + 0.05, function()
		speciesBurst(cast, "SilkSpin", { at = socketOf(cast), size = 8, direction = dir, color = { emissive = ART.silk, dark = ART.dark } }, { "Energy", "EnergyMotes" })
	end)
	at(cast, C, function()
		burst(cast, "Impact", "SmokeLinger", { at = T, size = 40, color = { emissive = ART.grey, dark = ART.dark } })
	end)
	at(cast, LIGHT, function()
		speciesBurst(cast, "LatticeCrackle", { at = T + UP * 0.5, size = 44, color = { emissive = ART.lit, dark = ART.dark } }, { "Energy", "ArcCrawl" })
		burst(cast, "Energy", "Starburst", { at = T + UP * APEX, size = 22, color = { emissive = ART.core, dark = ART.deep } })
		burst(cast, "Impact", "ShockRingGround", { at = T, size = RAD * 2, color = { emissive = ART.lit, dark = ART.dark } })
	end)
end

-- ── F Trip mesh: anchor stakes burst up along the lane; threads snap taut in a zigzag at ankle height ─────
M.F = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local fp = cast.fp
	local reduced = qualityOf(cast) == "Reduced"
	local parts = partTimes(cast)
	local p1 = parts[1] or { at = C, endsAt = C + 0.5 }
	local sweepEnd = p1.endsAt or (p1.at + 0.5)
	local d = unitFlat(fp.direction or cast.dir)
	local side = right(d)
	local o = partOrigin(cast, { footprint = fp }, cast.casterFloor)
	local L, Wd = fp.length or 95, fp.width or 26
	local half = Wd * 0.5 - 1.5
	local N = 7 -- the server's zigzag count
	local stakes = {}
	for i = 0, N do
		local f = 0.06 + 0.9 * i / N
		local p = o + d * (L * f) + side * (if i % 2 == 0 then -half else half)
		local s = {
			p = p,
			born = p1.at + (sweepEnd - p1.at) * f - 0.04,
			lean = if i % 2 == 0 then -1 else 1,
			spike = mesh(cast, "SpikeSingle", ART.dark, Enum.Material.Neon),
			wrap = mesh(cast, "HelixCoil", ART.silk, Enum.Material.Neon),
			vein = (not reduced) and bar(cast, "lit") or nil,
			knot = newOrb(cast, { size = 3.4, core = 0.7, coreOff = 0.1, shell = 0.1, glow = 3.6, life = 3, hero = true }),
		}
		if s.spike and s.spike.Part then
			s.spike.Part.Material = Enum.Material.SmoothPlastic
		end
		if s.wrap and s.wrap.Part then
			s.wrap.Part.Material = Enum.Material.SmoothPlastic
		end
		stakes[i + 1] = s
	end
	local H = 14
	element(cast, function(t)
		local sink = smooth(lin(t, E - 0.35, E - 0.02))
		for _, s in stakes do
			local g = outBack(lin(t, s.born, s.born + 0.1))
			if t < s.born or sink >= 1 then
				hide(s.spike)
				hide(s.wrap)
				hide(s.vein)
				hideOrb(s.knot)
				s.tip = nil
			else
				local h = H * g * (1 - sink)
				-- Leaning out over its lane edge (never past it at the top: 1.5 in at the foot, lean 6 deg inward).
				local cf = CFrame.new(s.p - UP * (H * sink * 0.2)) * CFrame.fromAxisAngle(d, rad(6 * s.lean))
				if s.spike then
					s.spike:SetSize(Vector3.new(3.0, math.max(0.2, h), 3.2))
					s.spike:PivotTo(cf)
				end
				if s.wrap then
					s.wrap:SetSize(Vector3.new(4.6, math.max(0.2, h * 0.55), 4.6))
					s.wrap:PivotTo(cf * CFrame.Angles(0, t * 4, 0))
				end
				-- The lit storm read: a storm-yellow vein up the stake and a white-hot knot on its tip, charged from
				-- the moment its thread snaps taut until the stakes sink.
				local tip = (cf * CFrame.new(0, h * 0.97, 0)).Position
				s.tip = tip
				local charge = ramp(t, s.born + 0.12, s.born + 0.18) * (1 - sink)
				local flick = 0.8 + 0.2 * math.sin(t * 31 + s.lean * 2)
				-- On the stake's face toward the caster (and the follow camera), not buried inside it.
				placeBar(s.vein, (cf * CFrame.new(0, h * 0.45, 0)).Position - d * 1.55, tip - d * 0.6, 1.0, charge)
				if charge > 0.02 then
					placeBead(cast, s.knot, tip, 3.4 + 1.2 * flick, charge)
				else
					hideOrb(s.knot)
				end
			end
		end
		return t < E
	end)
	-- Threads between the stakes' feet at ankle height: slack until both stakes stand, then they snap taut (silk), then
	-- crackle storm yellow for 0.35 s (BoltStrip strands), then hold silk until the tail.
	local threads = {}
	for i = 1, N do
		local a, b = stakes[i], stakes[i + 1]
		table.insert(threads, {
			a = a, b = b,
			snap = math.max(a.born, b.born) + 0.1,
			r = bar(cast, "silk"),
			sheet = membrane(cast),
			crackle = ((not reduced) or i % 2 == 1) and newThread(cast, "bolt", 1.4) or nil,
		})
	end
	element(cast, function(t)
		local fade = 1 - lin(t, E - 0.35, E - 0.05)
		for _, th in threads do
			local pa, pb = th.a.p + UP * 1.0, th.b.p + UP * 1.0
			if t < th.snap - 0.08 or fade <= 0 then
				hide(th.r)
				hide(th.sheet)
				hideThread(th.crackle)
			else
				-- The thread flies across from the near stake's foot and arrives taut.
				local taut = smooth(lin(t, th.snap - 0.08, th.snap))
				local lit = ramp(t, th.snap, th.snap + 0.03) * (1 - ramp(t, th.snap + 0.3, th.snap + 0.45))
				local hot = t >= th.snap -- crackles 0.35 s, then holds charged storm yellow until the tail
				setBarKind(th.r, if hot then "lit" else "silk")
				placeBar(th.r, pa, pa:Lerp(pb, taut), if hot then 1.3 else 0.9, fade)
				-- The trip mesh: a translucent silk sheet strung between the stakes above the thread.
				local qa, qb = th.a.p + UP * 0.3, th.a.p:Lerp(th.b.p, taut) + UP * 0.3
				placeQuad(th.sheet, qa, qb, qa + UP * 8.5, qb + UP * 8.5, 0.62 * fade * taut)
				if th.crackle and lit > 0.02 then
					poseThread(th.crackle, pa, pb, lit, 1.4, { amp = 0.7, kink = 0.8, t = t })
				elseif th.crackle and th.a.tip and th.b.tip and t > th.snap + 0.3 then
					-- At the hold the storm arcs stake tip to stake tip down the zigzag.
					local f = 0.55 + 0.45 * math.sin(t * 17 + th.snap * 9)
					poseThread(th.crackle, th.a.tip, th.b.tip, fade * f, 1.6, { amp = 1.4, kink = 1.8, t = t })
				else
					hideThread(th.crackle)
				end
			end
		end
		return t < E
	end)
	for i, th in threads do
		at(cast, th.snap, function()
			local pa, pb = th.a.p + UP * 1.0, th.b.p + UP * 1.0
			burst(cast, "Impact", "FissureLine", { at = pa:Lerp(pb, 0.5), size = (pb - pa).Magnitude, direction = unitFlat(pb - pa), color = { emissive = ART.lit, dark = ART.dark } })
			if (not reduced) or i % 2 == 1 then
				burst(cast, "Energy", "SparkShower", { at = th.b.p + UP * 12, size = 8, color = { emissive = ART.lit, dark = ART.deep } })
			end
		end)
	end
	at(cast, R, function()
		speciesBurst(cast, "SilkSpin", { at = socketOf(cast), size = 6, direction = d, color = { emissive = ART.silk, dark = ART.dark } }, { "Energy", "EnergyMotes" })
	end)
end

-- ── R Slack line: every thread and eight haul lines are wound into a silk spindle, which snaps ──────────
M.R = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local side = right(dir)
	local reduced = qualityOf(cast) == "Reduced"
	local parts = partTimes(cast)
	local p1 = parts[1] or { at = C }
	local p2 = parts[2] or { at = C + 0.45 }
	local K = partOrigin(cast, p1, cast.casterFloor + dir * 22)
	local RR = 21
	local H = 24
	local SNAP = p2.at
	local soft = softField(cast)
	local coil = mesh(cast, "HelixCoil", ART.silk, Enum.Material.Neon)
	if coil and coil.Part then
		coil.Part.Material = Enum.Material.SmoothPlastic
	end
	local core = bar(cast, "core")
	local inner = mesh(cast, "HelixCoil", ART.copper, Enum.Material.Neon)
	if inner and inner.Part then
		inner.Part.Material = Enum.Material.SmoothPlastic
	end
	local function heightAt(t)
		return H * smooth(lin(t, W + 0.1, C + 0.3))
	end
	element(cast, function(t)
		local h = heightAt(t)
		local snap = lin(t, SNAP, SNAP + 0.25)
		local fade = 1 - snap
		if h < 0.3 or fade <= 0 then
			hide(coil)
			hide(core)
			hide(inner)
			return t < E
		end
		local s = 1 + 0.7 * smooth(snap)
		if coil then
			coil:SetSize(Vector3.new(13 * s, h * (1 + 0.15 * snap), 13 * s))
			coil:PivotTo(CFrame.new(K) * CFrame.Angles(0, t * 7, 0))
			coil:SetTransparency(1 - fade)
		end
		if inner then
			inner:SetSize(Vector3.new(8 * s, h * 0.85, 8 * s))
			inner:PivotTo(CFrame.new(K) * CFrame.Angles(0, -t * 9, 0))
			inner:SetTransparency(1 - fade)
		end
		local lit = ramp(t, C - 0.02, C + 0.05)
		if lit > 0.02 then
			placeBar(core, K, K + UP * (h * 0.92), 2.0, lit * fade)
		else
			hide(core)
		end
		return t < E
	end)
	-- Eight haul lines (four at Reduced) from the D-M rim: laid out slack in the wind-up, hauled in taut from the
	-- release, their rim ends reeled onto the spindle by C+0.35.
	local NL = if reduced then 4 else 8
	local hauls = {}
	for i = 1, NL do
		local a = rad(22.5 + (i - 1) * 360 / NL)
		table.insert(hauls, { rim = K + (dir * math.cos(a) + side * math.sin(a)) * RR, r = bar(cast, "silk") })
	end
	-- Every live thread of this caster (abilityKit.hook.web.threads at acceptance) is hauled in the same way.
	local hooked = {}
	local list = (cast.web and cast.web.threads) or {}
	for i, th in list do
		if typeof(th.a) == "Vector3" and typeof(th.b) == "Vector3" then
			table.insert(hooked, {
				a = floorOf(cast, th.a), b = floorOf(cast, th.b),
				r = silkRibbon(cast, ART.lit, 1),
				strand = (i <= (if reduced then 2 else 5)) and newThread(cast, "bolt", 1.0) or nil,
			})
		end
	end
	element(cast, function(t)
		local lay = smooth(lin(t, W, R))
		local reel = smooth(lin(t, C - 0.05, C + 0.35))
		local fade = 1 - lin(t, SNAP, SNAP + 0.15)
		local h = heightAt(t)
		local hub = K + UP * (h * 0.55)
		for _, l in hauls do
			if lay <= 0.01 or fade <= 0 then
				hide(l.r)
			else
				local from = l.rim:Lerp(hub, reel) + UP * 0.4
				local lit = t >= C - 0.02
				setBarKind(l.r, if lit then "lit" else "silk")
				placeBar(l.r, from, from:Lerp(hub, lay), if lit then 1.8 else 1.2, fade)
			end
		end
		for _, th in hooked do
			if t < R - 0.05 or fade <= 0 then
				poseRibbon(cast, th.r, th.a, th.b, 0, 0.1)
				hideThread(th.strand)
			else
				local a = th.a:Lerp(hub, reel) + UP * 0.9
				local b = th.b:Lerp(hub, reel) + UP * 0.9
				poseRibbon(cast, th.r, a, b, fade, 0.65, ART.lit, 1)
				if th.strand and reel < 0.98 then
					poseThread(th.strand, a, b, fade, 1.0, { amp = 0.6, kink = 1, t = t })
				else
					hideThread(th.strand)
				end
			end
		end
		return t < SNAP + 0.2
	end)
	-- The vortex: a funnel of silk sheets swirling round the spindle (narrow at the foot, flared at the top), wound in
	-- with the haul and torn outward at the snap.
	local NF = if reduced then 4 else 8
	local funnel = {}
	for i = 1, NF do
		funnel[i] = { membrane(cast), membrane(cast) }
	end
	element(cast, function(t)
		local h = heightAt(t)
		local snap = lin(t, SNAP, SNAP + 0.3)
		local fade = (1 - snap) * smooth(lin(t, W + 0.15, R))
		if h < 1 or fade <= 0.01 then
			for _, f in funnel do
				hide(f[1])
				hide(f[2])
			end
			return t < E
		end
		local reel = smooth(lin(t, C - 0.05, C + 0.35))
		local flare = 1 + 0.8 * smooth(snap)
		local function p(theta, y)
			local r = (8 + 13 * (y / H)) * (1 - 0.25 * reel) * flare
			return K + (dir * math.cos(theta) + side * math.sin(theta)) * r + UP * y
		end
		local half = rad(360 / NF * 0.42)
		for i, f in funnel do
			local a0 = rad((i - 1) * 360 / NF) + t * 2.6
			for band = 1, 2 do
				local y0, y1 = h * (band - 1) / 2 + 0.3, h * band / 2
				local ta, tb = a0 + 0.5 * (y0 / H), a0 + 0.5 * (y1 / H)
				placeQuad(f[band], p(ta - half, y0), p(ta + half, y0), p(tb - half, y1), p(tb + half, y1), 0.62 * fade)
			end
		end
		return t < E
	end)
	-- Thick lightning arcs along the lit haul lines while they are reeled in.
	local arcs = {}
	for i = 1, (if reduced then 2 else 4) do
		arcs[i] = newThread(cast, "bolt", 1.5)
	end
	element(cast, function(t)
		local a = ramp(t, C - 0.02, C + 0.04) * (1 - ramp(t, SNAP - 0.05, SNAP + 0.1))
		local reel = smooth(lin(t, C - 0.05, C + 0.35))
		local hub = K + UP * (heightAt(t) * 0.55)
		for i, b in arcs do
			local l = hauls[((i - 1) * #hauls // #arcs) + 1]
			local from = l and (l.rim:Lerp(hub, reel) + UP * 0.4)
			if a <= 0.01 or not from or (hub - from).Magnitude < 1.5 then
				hideThread(b)
			else
				poseThread(b, from, hub, a, 1.5, { amp = 0.9, kink = 1.3, t = t })
			end
		end
		return t < SNAP + 0.2
	end)
	wrapMobs(cast, K, RR + 2, C, E)
	-- The dark layer: a graphite dust skirt round the spindle's foot from the haul to the tail.
	if soft then
		local lobes = {}
		for i = 1, (if reduced then 3 else 6) do
			local a = i * math.pi * 2 / (if reduced then 3 else 6)
			table.insert(lobes, { tok = Soft.Lobe(soft, ART.dark, false, nil, { name = "spindleDust", cell = 16 }), off = Vector3.new(math.cos(a) * 9, 1.6, math.sin(a) * 9) })
		end
		element(cast, function(t)
			local g = smooth(lin(t, C, C + 0.3)) * (1 - lin(t, E - 0.5, E - 0.1))
			for _, l in lobes do
				if g > 0.02 then
					Soft.Place(l.tok, K + l.off * (1 + 0.6 * lin(t, SNAP, E)), 4.6, 0.55 + 0.45 * g)
				end
			end
			return t < E
		end)
	end
	at(cast, R, function()
		speciesBurst(cast, "SilkSpin", { at = K + UP * 4, size = 14, color = { emissive = ART.silk, dark = ART.dark } }, { "Energy", "EnergyMotes" })
	end)
	at(cast, C, function()
		for i, th in hooked do
			if (not reduced) or i == 1 then -- Reduced: the first hooked thread's spark only (merged-check fix)
				burst(cast, "Energy", "SparkShower", { at = th.a:Lerp(th.b, 0.5) + UP, size = 6, color = { emissive = ART.lit, dark = ART.deep } })
			end
		end
	end)
	at(cast, SNAP, function()
		burst(cast, "Energy", "Starburst", { at = K + UP * 12, size = 26, color = { emissive = ART.core, dark = ART.deep } })
		burst(cast, "Impact", "ShockRingGround", { at = K, size = 27, color = { emissive = ART.lit, dark = ART.dark } })
		if not reduced then -- Reduced: the Starburst and ring carry the snap (merged-check fix)
			burst(cast, "Energy", "SparkShower", { at = K + UP * 8, size = 18, color = { emissive = ART.lit, dark = ART.deep } })
		end
	end)
end

-- ── Q Canopy snare: anchor lines, a tilted orb web under a stormcloud, dropped, cinched, struck into a ball ───
M.Q = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local side = right(dir)
	local reduced = qualityOf(cast) == "Reduced"
	local parts = partTimes(cast)
	local p1 = parts[1] or { at = C }
	local p2 = parts[2] or { at = C + 0.7 }
	local p3 = parts[3] or { at = C + 1.3 }
	local Qc = partOrigin(cast, p1, cast.casterFloor + dir * 56)
	local RAD = 40
	local CLOUD = Qc + dir * 50 + UP * 42
	local CINCH, STRIKE = p2.at, p3.at
	local soft = softField(cast)
	-- The web's frame at t: hub, in-plane axes (u across, v up the tilt), radial scale (the cinch).
	local TILT = rad(26)
	local function frame(t)
		-- Lit and tilted over the cloud from R; it sinks part way (C+0.1..C+0.6) and cinches (C+0.3..part 2) while still
		-- lit, so the held frame is the lit web over the thunderhead with the snare closing; its hub ends on the cocoon.
		local drop = smooth(lin(t, C + 0.1, C + 0.6))
		local tilt = TILT * (1 - 0.6 * drop)
		local hub = Qc - dir * (8 * (1 - drop)) + UP * (18 - 7.4 * drop)
		local v = dir * math.cos(tilt) + UP * math.sin(tilt)
		local cinch = smooth(lin(t, C + 0.3, CINCH))
		local scale = 1 - 0.8 * cinch
		return hub, side, v, scale
	end
	local function webPoint(t, rho, theta)
		local hub, u, v, scale = frame(t)
		return hub + (u * math.sin(theta) + v * math.cos(theta)) * (rho * scale)
	end
	-- Sky: a graphite storm dusk over the cast (one per client, through the arbiter).
	local piece
	pcall(function()
		piece = SkySetPiece.Push(KIT_ID)
	end)
	cast.sky = piece
	element(cast, function(t)
		if not piece then
			return false
		end
		local storm = smooth(lin(t, W + 0.2, R)) * (1 - smooth(lin(t, STRIKE + 0.6, E - 0.1)))
		local baseB = piece:Base("Lighting", "Brightness") or 2
		piece:Set({
			Lighting = { Brightness = baseB * (1 - 0.3 * storm) },
			ColorCorrection = { Contrast = 0.1 * storm, Saturation = -0.12 * storm,
				TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(226, 226, 236), storm) },
		})
		if t >= E then
			piece:Pop()
			return false
		end
		return true
	end)
	-- Eight anchor lines: four to sky anchors at 64 (bearings 45/135/225/315 off the web rim), four to floor stakes on
	-- the rim (0/90/180/270). They fire W..W+0.4, follow the web as it drops and cinches, flash at the strike, then fade.
	local anchors = {}
	for i = 0, 7 do
		local sky = i % 2 == 1
		local theta = rad(i * 45)
		local outward = dir * math.cos(theta) + side * math.sin(theta)
		local endP = if sky then Qc + outward * (RAD * 1.2) + UP * 64 else Qc + outward * (RAD * 0.95)
		anchors[i + 1] = { theta = theta, endP = endP, h = bar(cast, "silk"), born = W + 0.04 * i }
	end
	element(cast, function(t)
		local fade = 1 - lin(t, STRIKE + 0.3, STRIKE + 0.7)
		local flash = ramp(t, R - 0.03, R) * (1 - ramp(t, C + 0.3, C + 0.4)) + ramp(t, STRIKE - 0.02, STRIKE) * (1 - ramp(t, STRIKE + 0.2, STRIKE + 0.35))
		for _, a in anchors do
			local g = smooth(lin(t, a.born, a.born + 0.3))
			if g <= 0.01 or fade <= 0 then
				hide(a.h)
			else
				local rim = webPoint(t, RAD, a.theta)
				setBarKind(a.h, if flash > 0.5 then "lit" else "silk")
				placeBar(a.h, rim, rim:Lerp(a.endP, g), 2.0, fade)
			end
		end
		return t < STRIKE + 0.75
	end)
	-- The orb web: 8 spokes, then rings at 10/20/30/40 (16 chords each; 3 rings of 10 at Reduced), silk ribbons.
	local spokes = {}
	for i = 0, 7 do
		table.insert(spokes, { theta = rad(22.5 + i * 45), r = silkRibbon(cast, ART.silk, 0.25), born = W + 0.1 + i * 0.03 })
	end
	local rings = {}
	local nRings, nChords = (if reduced then 3 else 5), (if reduced then 10 else 16)
	for k_ = 1, nRings do
		local rho = RAD * k_ / nRings
		local ring = { rho = rho, born = W + 0.45 + (k_ - 1) * (1.0 / nRings), chords = {} }
		for c_ = 1, nChords do
			ring.chords[c_] = silkRibbon(cast, ART.silk, 0.25)
		end
		rings[k_] = ring
	end
	local function webLit(t)
		local held = ramp(t, R - 0.03, R) * (1 - ramp(t, CINCH + 0.05, CINCH + 0.2))
		return math.max(held, ramp(t, STRIKE - 0.02, STRIKE) * (1 - ramp(t, STRIKE + 0.15, STRIKE + 0.3)))
	end
	element(cast, function(t)
		local fade = 1 - lin(t, CINCH - 0.1, CINCH + 0.15)
		local lit = webLit(t)
		-- The web stays ivory-gold silk; storm yellow is only the lit strands (bolts) and arcs riding it.
		local colour = ART.gold
		local em = if lit > 0.3 then 0.45 else 0.3
		local hub = frame(t)
		for _, s in spokes do
			local g = smooth(lin(t, s.born, s.born + 0.2))
			if g <= 0 or fade <= 0 then
				poseRibbon(cast, s.r, hub, hub, 0, 0.1)
			else
				poseRibbon(cast, s.r, hub, webPoint(t, RAD * g, s.theta), fade, if lit > 0.3 then 2.2 else 1.8, colour, em)
			end
		end
		for _, ring in rings do
			local g = smooth(lin(t, ring.born, ring.born + 0.22))
			for c_, r in ring.chords do
				local a0 = (c_ - 1) / nChords * math.pi * 2
				local shown = (c_ - 1) / nChords < g
				if not shown or fade <= 0 then
					poseRibbon(cast, r, hub, hub, 0, 0.1)
				else
					local a1 = c_ / nChords * math.pi * 2
					poseRibbon(cast, r, webPoint(t, ring.rho, a0), webPoint(t, ring.rho, a1), fade, if lit > 0.3 then 1.8 else 1.5, colour, em)
				end
			end
		end
		return t < CINCH + 0.2
	end)
	-- Silk membranes: translucent ivory-gold sheets in every sector between the spokes, banded with the rings; they
	-- appear as the rings are spun, ride the sink and cinch, and go with the web.
	local SECT = if reduced then { 0.15, 0.6, 1.0 } else { 0.1, 0.4, 0.7, 1.0 }
	local sectors = {}
	for i = 0, 7 do
		local row = {}
		for b_ = 1, #SECT - 1 do
			row[b_] = membrane(cast)
		end
		sectors[i + 1] = { theta = rad(22.5 + i * 45), row = row }
	end
	element(cast, function(t)
		local fade = 1 - lin(t, CINCH - 0.1, CINCH + 0.15)
		for _, s in sectors do
			local a0, a1 = s.theta + rad(1), s.theta + rad(44)
			for b_, h in s.row do
				local f0, f1 = SECT[b_], SECT[b_ + 1]
				local born = smooth(lin(t, W + 0.45 + (f1 - 0.2), W + 0.45 + f1 - 0.02))
				if born <= 0.01 or fade <= 0 then
					hide(h)
				else
					placeQuad(h, webPoint(t, RAD * f0, a0), webPoint(t, RAD * f0, a1), webPoint(t, RAD * f1, a0), webPoint(t, RAD * f1, a1), 0.6 * born * fade)
				end
			end
		end
		return t < CINCH + 0.2
	end)
	wrapMobs(cast, Qc, RAD, C, STRIKE + 0.1)
	-- White-hot cores down every spoke and a hot hub knot while the web is lit (the three-value core).
	local spokeCores = {}
	for i = 1, (if reduced then 4 else 8) do
		spokeCores[i] = bar(cast, "core")
	end
	local hubKnot = newOrb(cast, { size = 6, core = 0.7, coreOff = 0.1, shell = 0.1, glow = 3.6, life = 4, hero = true })
	element(cast, function(t)
		local lit = webLit(t)
		local hub = frame(t)
		for i, h in spokeCores do
			if lit <= 0.3 then
				hide(h)
			else
				local theta = rad(22.5 + (i - 1) * (360 / #spokeCores))
				placeBar(h, hub, webPoint(t, RAD * 0.9, theta), 0.7, lit)
			end
		end
		if lit > 0.1 then
			placeBead(cast, hubKnot, hub, 6 + 3 * spike(t, R, 0.03, 0.25), lit)
		else
			hideOrb(hubKnot)
		end
		return t < STRIKE + 0.4
	end)
	-- The shock running the web at the release (identity beat) and at the strike: BoltStrip strands on the spokes.
	local strands = {}
	for i = 1, (if reduced then 3 else 8) do
		strands[i] = newThread(cast, "bolt", 2.4)
	end
	element(cast, function(t)
		local lit = webLit(t)
		local hub = frame(t)
		for i, s in strands do
			if lit <= 0.02 then
				hideThread(s)
			else
				local theta = rad(22.5 + (i - 1) * (360 / #strands))
				poseThread(s, hub, webPoint(t, RAD, theta), lit, 2.4, { amp = 1.2, kink = 1.4, t = t })
			end
		end
		return t < STRIKE + 0.4
	end)
	-- The stormcloud: graphite Niagara smoke lobes over two BoulderRound cores, gathering W+0.2..R over the centre.
	local cores = {}
	for i = 1, 3 do
		local c = mesh(cast, "BoulderRound", ART.cloud, Enum.Material.SmoothPlastic)
		if c and c.Part then
			c.Part.Material = Enum.Material.SmoothPlastic
		end
		cores[i] = c
	end
	local lobes = {}
	if soft then
		-- The thunderhead: a dark slate bank behind and above the web in frame (three rows), lower lobes darker.
		local n = if reduced then 12 else 36
		local perRow = n // 3
		for i = 1, n do
			local a = i * 2.39
			local row = (i - 1) // perRow
			local across = (((i - 1) % perRow) / math.max(1, perRow - 1) - 0.5) * 2
			local colour = if row == 0 then ART.dark elseif row == 1 then ART.cloud else ART.grey
			table.insert(lobes, { tok = Soft.Lobe(soft, colour, false, nil, { name = "stormCloud" .. row, cell = 72 }), off = side * (across * (125 - row * 18)) + dir * (math.sin(a) * 8 + row * 4) + UP * (row * 8 - 6) })
		end
	end
	element(cast, function(t)
		local g = smooth(lin(t, W + 0.2, R)) * (1 - lin(t, STRIKE + 0.8, E - 0.1))
		for _, l in lobes do
			if g > 0.02 then
				Soft.Place(l.tok, CLOUD + l.off * (0.6 + 0.4 * g), 24 * (0.5 + 0.5 * g), 0.55 + 0.45 * g)
			end
		end
		local cg = smooth(lin(t, W + 0.32, R + 0.1)) * (1 - lin(t, STRIKE + 0.7, E - 0.2))
		for i, c in cores do
			if cg <= 0.01 then
				hide(c)
			elseif c then
				c:SetSize(Vector3.new(64, 18, 26) * cg)
				c:PivotTo(CFrame.new(CLOUD + side * ((i - 2) * 62) - UP * 3) * CFrame.Angles(0, i * 1.7, 0))
			end
		end
		return t < E
	end)
	-- The cocoon: an ivory-gold silk shell wound by a copper coil, cinched at the centre; a top anchor line to the cloud.
	-- Lit from inside: glows and short arcs flashing inside the thunderhead, and with the bolts at the release and strike.
	local glows, cloudArcs = {}, {}
	for i = 1, (if reduced then 1 else 3) do
		glows[i] = newOrb(cast, { size = 14, core = 0.35, coreOff = 0.1, shell = 0.25, glow = 3.2, life = 4, hero = false })
		cloudArcs[i] = (i <= (if reduced then 1 else 2)) and newThread(cast, "bolt", 1.8, { forks = 1 }) or nil
	end
	element(cast, function(t)
		local g = smooth(lin(t, W + 0.3, R)) * (1 - lin(t, STRIKE + 0.6, E - 0.2))
		for i, orb in glows do
			local period = 0.42 + 0.11 * i
			local ph = (t + i * 0.17) % period
			local f = math.max(spike(ph, 0.03, 0.03, 0.18), spike(t, R, 0.03, 0.3), spike(t, STRIKE, 0.03, 0.3))
			local p = CLOUD + side * ((i - 2) * 62) + UP * (2 + 3 * math.sin(i * 1.7))
			if g > 0.02 and f > 0.05 then
				placeBead(cast, orb, p, 14 + 6 * f, g * f)
			else
				hideOrb(orb)
			end
			local arc = cloudArcs[i]
			if arc then
				if g > 0.02 and f > 0.3 then
					poseThread(arc, p - side * 10 + UP * 3, p + side * 12 - UP * 6, g * f, 1.8, { amp = 1.6, kink = 2.2, t = t })
				else
					hideThread(arc)
				end
			end
		end
		return t < E
	end)
	local shell = mesh(cast, "SphereShell", ART.silk, Enum.Material.Neon)
	if shell and shell.Part then
		shell.Part.Material = Enum.Material.SmoothPlastic
	end
	local wind = mesh(cast, "HelixCoil", ART.copper, Enum.Material.Neon)
	if wind and wind.Part then
		wind.Part.Material = Enum.Material.SmoothPlastic
	end
	local topLine = bar(cast, "silk")
	local ball = newOrb(cast, { size = 22, core = 0.7, coreOff = 0.15, shell = 0, glow = 3.4, life = 4, hero = true })
	element(cast, function(t)
		local cg = smooth(lin(t, C + 0.3, CINCH))
		local white = lin(t, STRIKE - 0.02, STRIKE + 0.04)
		local fade = 1 - lin(t, STRIKE + 0.6, E - 0.05)
		local centre = Qc + UP * (10 * cg)
		if cg <= 0.01 or white >= 1 then
			hide(shell)
			hide(wind)
		else
			if shell then
				shell:SetSize(Vector3.new(14, 20, 14) * cg)
				shell:PivotTo(CFrame.new(centre))
			end
			if wind then
				wind:SetSize(Vector3.new(15, 19, 15) * cg)
				wind:PivotTo(CFrame.new(centre - UP * (9.5 * cg)) * CFrame.Angles(0, t * 3, 0))
			end
		end
		local lg = smooth(lin(t, CINCH - 0.2, CINCH + 0.1)) * (1 - lin(t, STRIKE + 0.3, STRIKE + 0.6))
		if lg > 0.01 then
			setBarKind(topLine, if webLit(t) > 0.5 then "lit" else "silk")
			placeBar(topLine, centre + UP * (10 * cg), (centre + UP * (10 * cg)):Lerp(CLOUD - UP * 4, lg), 1.0, 1)
		else
			hide(topLine)
		end
		if white > 0 and fade > 0 then
			-- The white ball: white-hot at the strike, cooling toward storm yellow (the orb's lit body shows) as it fades.
			placeBead(cast, ball, Qc + UP * 11, 22 * (0.85 + 0.15 * outBack(white)) * (1 + 0.1 * lin(t, STRIKE, E)), fade)
		else
			hideOrb(ball)
		end
		return t < E
	end)
	-- The strike: lightning from the cloud down the top anchor into the cocoon.
	local strike = newThread(cast, "bolt", 3.0, { forks = 3, reducedForks = 1 })
	local hubBolt = newThread(cast, "bolt", 2.6, { forks = 2, reducedForks = 1 })
	element(cast, function(t)
		local a = ramp(t, STRIKE - 0.04, STRIKE) * (1 - ramp(t, STRIKE + 0.18, STRIKE + 0.32))
		if a > 0.01 then
			poseThread(strike, CLOUD - UP * 4, Qc + UP * 20, a, 3.0, { amp = 2.2, kink = 3, grow = smooth(lin(t, STRIKE - 0.04, STRIKE)), t = t })
		else
			hideThread(strike)
		end
		local b = ramp(t, R - 0.05, R - 0.01) * (1 - ramp(t, R + 0.15, R + 0.3))
		if b > 0.01 then
			poseThread(hubBolt, CLOUD - UP * 4, frame(t), b, 2.6, { amp = 1.8, kink = 2.5, grow = smooth(lin(t, R - 0.05, R - 0.01)), t = t })
		else
			hideThread(hubBolt)
		end
		return t < STRIKE + 0.35
	end)
	-- The smoke ring at the ball's foot (decay).
	if soft then
		local ring = {}
		for i = 1, (if reduced then 4 else 8) do
			local a = i * math.pi * 2 / (if reduced then 4 else 8)
			table.insert(ring, { tok = Soft.Lobe(soft, ART.dark, false, nil, { name = "ballSmoke", cell = 28 }), off = Vector3.new(math.cos(a) * 10, 1.5, math.sin(a) * 10) })
		end
		element(cast, function(t)
			local g = smooth(lin(t, STRIKE + 0.05, STRIKE + 0.4)) * (1 - lin(t, E - 0.6, E - 0.1))
			for _, l in ring do
				if g > 0.02 then
					Soft.Place(l.tok, Qc + l.off * (1 + 0.5 * lin(t, STRIKE, E)), 3.5, 0.55 + 0.45 * g)
				end
			end
			return t < E
		end)
	end
	-- Niagara.
	at(cast, W + 0.35, function()
		speciesBurst(cast, "SilkSpin", { at = frame(W + 0.35), size = 30, loopFor = math.max(0.3, R - W - 0.35), color = { emissive = ART.silk, dark = ART.dark } }, { "Energy", "EnergyMotes" })
		speciesBurst(cast, "StormCloud", { at = CLOUD, size = 60, loopFor = math.max(0.3, STRIKE + 0.6 - W - 0.35), color = { emissive = ART.lit, dark = ART.dark } }, { "Impact", "SmokeLinger" })
	end)
	for k_, ring in rings do
		if reduced and k_ > 1 then -- Reduced: motes on the first ring only (merged-check fix)
			break
		end
		at(cast, ring.born + 0.1, function()
			burst(cast, "Energy", "EnergyMotes", { at = frame(ring.born + 0.1), size = ring.rho * 2, color = { emissive = ART.lit, dark = ART.deep } })
		end)
	end
	at(cast, R, function()
		burst(cast, "Energy", "ArcCrawl", { at = frame(R), size = RAD * 2, color = { emissive = ART.lit, dark = ART.dark } })
	end)
	at(cast, C, function()
		burst(cast, "Impact", "SmokeLinger", { at = Qc, size = RAD * 1.6, color = { emissive = ART.grey, dark = ART.dark } })
	end)
	at(cast, STRIKE, function()
		speciesBurst(cast, "CocoonFlash", { at = Qc + UP * 11, size = 44, color = { emissive = ART.core, dark = ART.dark } }, { "Impact", "ImpactFlash" })
		burst(cast, "Energy", "Starburst", { at = Qc + UP * 14, size = 40, color = { emissive = ART.core, dark = ART.deep } })
		burst(cast, "Impact", "ShockRingGround", { at = Qc, size = 64, color = { emissive = ART.lit, dark = ART.dark } })
	end)
end

-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Web cue: the live threads of every Stormnet caster this client hears about (hook `web`), drawn at ankle height with
-- SoftLine (body + BeamStrip strand), newest first within the Beam budget (8 Full, 4 Reduced, plus 4 / 2 lit shock
-- flashes); the server keeps every thread. One pseudo cast id for the budget.
-- ════════════════════════════════════════════════════════════════════════════════════════════════
local WEB_CAST = "S25Web"
local web = { set = nil, litSet = nil, bolts = {}, flashes = {}, quality = nil }

local function cueKey(id)
	return tostring(id)
end

local function cueAdd(id, a, b, expiresAt, born)
	if id == nil or typeof(a) ~= "Vector3" or typeof(b) ~= "Vector3" then
		return
	end
	local key = cueKey(id)
	local entry = cues[key]
	if entry then
		entry.expiresAt = math.max(entry.expiresAt, expiresAt)
		return
	end
	cues[key] = { a = a, b = b, expiresAt = expiresAt, born = born or serverNow(), flashUntil = 0 }
	stats.threads += 1
end

local function dropCue(id)
	cues[cueKey(id)] = nil
end

local function webSets()
	local quality = if reduceFlashes() then "Reduced" else "Full"
	if web.set and web.quality == quality then
		return web.set, web.litSet
	end
	if web.set then
		pcall(Line.End, web.set)
		pcall(Line.End, web.litSet)
		web.set, web.litSet = nil, nil
	end
	if not Line or (Line.Ready and not Line.Ready()) then
		return nil, nil
	end
	local function new(kind)
		local def = LINE_KINDS[kind]
		local ok, set = pcall(Line.New, {
			castId = WEB_CAST, quality = quality, speciesId = KIT_ID, library = "Energy", strip = def.strip,
			colour = def.colour, settings = def.settings,
			warning = function(pos)
				return warningOpacity(pos)
			end,
		})
		return if ok then set else nil
	end
	web.set, web.litSet, web.quality = new("silk"), new("bolt"), quality
	web.bolts, web.flashes = {}, {}
	local n, f = (if quality == "Reduced" then 4 else 8), (if quality == "Reduced" then 2 else 4)
	for i = 1, n do
		local ok, b = pcall(Line.Bolt, web.set, { width = 1.4, body = 0.8, bodyLegs = 1 })
		web.bolts[i] = if ok then b else false
	end
	for i = 1, f do
		local ok, b = pcall(Line.Bolt, web.litSet, { width = 1.6, body = 1.0 })
		web.flashes[i] = if ok then b else false
	end
	return web.set, web.litSet
end

-- A web CastVerb (Mark with `web`): new threads, shock or haul strikes, reeled or skipped threads.
local function onWebVerb(payload)
	local now = serverNow()
	for _, target in payload.targets or {} do
		local id = target.thread or target.echo
		if target.phase == "apply" and target.thread then
			cueAdd(target.thread, target.a or target.from, target.b or target.to, now + (target.duration or 6), now)
		elseif target.phase == "strike" and target.thread then
			local entry = cues[cueKey(target.thread)]
			if entry then
				if target.haul then
					entry.hauledAt = now -- the R cast draws the reel; the cue stops drawing it
					stats.hauls += 1
				else
					entry.flashUntil = now + 0.35
					stats.shocks += 1
				end
			end
		elseif target.phase == "detonate" and target.ground and id then
			dropCue(id)
		end
	end
end

-- Threads already live when a Stormnet cast is accepted (late joiners and the R snapshot).
local function updateCue(cast, hookWeb)
	if type(hookWeb) ~= "table" then
		return
	end
	for _, th in hookWeb.threads or {} do
		cueAdd(th.id, th.a, th.b, th.expiresAt or (serverNow() + 6), nil)
	end
end

local function stepCues()
	local now = serverNow()
	local live = {}
	for key, entry in cues do
		if now >= entry.expiresAt or (entry.hauledAt and now - entry.hauledAt > 0.05) then
			cues[key] = nil
		else
			table.insert(live, entry)
		end
	end
	if #live == 0 then
		if web.set then
			pcall(Line.End, web.set)
			pcall(Line.End, web.litSet)
			web.set, web.litSet, web.bolts, web.flashes = nil, nil, {}, {}
		end
		return
	end
	local set = webSets()
	if not set then
		return
	end
	table.sort(live, function(x, y)
		return x.born > y.born
	end)
	local drawn, flashed = 0, 0
	for i, bolt in web.bolts do
		local entry = live[i]
		if bolt then
			if entry then
				local alpha = lin(now, entry.born, entry.born + 0.15) * (1 - lin(now, entry.expiresAt - 0.6, entry.expiresAt))
				local a, b = entry.a + UP * 0.9, entry.b + UP * 0.9
				pcall(Line.Pose, bolt, a, b, { alpha = alpha, width = 1.4, body = 0.8, amp = 0, taper = 1, t = now })
				drawn += 1
			else
				pcall(Line.Hide, bolt)
			end
		end
	end
	for _, entry in live do
		if entry.flashUntil > now and flashed < #web.flashes then
			flashed += 1
			local f = web.flashes[flashed]
			if f then
				local a = (entry.flashUntil - now) / 0.35
				pcall(Line.Pose, f, entry.a + UP * 0.9, entry.b + UP * 0.9, { alpha = a, width = 1.6, body = 1.0, amp = 0.6, kink = 1, t = now })
			end
		end
	end
	for i = flashed + 1, #web.flashes do
		if web.flashes[i] then
			pcall(Line.Hide, web.flashes[i])
		end
	end
	stats.threadsDrawn = drawn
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
	freeRibbons(cast)
	for _, set in cast.lines or {} do
		if set then
			pcall(Line.End, set)
		end
	end
	cast.lines = nil
	if cast.orbs then
		pcall(Orb.End, cast.orbs)
		cast.orbs = nil
	end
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
	local hook = type(k.hook) == "table" and k.hook or {}
	local hookWeb = type(hook.web) == "table" and hook.web or nil
	local cast = {
		id = payload.castId,
		k = k,
		payload = payload,
		slot = k.slot,
		beat = k.beat,
		finisher = k.finisher,
		fp = fp,
		parts = partsInfo,
		web = hookWeb,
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
	updateCue(cast, hookWeb)
	local script_ = M[cast.slot]
	if script_ then
		local ok, err = pcall(script_, cast)
		if not ok then
			warn("[S25] " .. tostring(cast.slot) .. ": " .. tostring(err))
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
					warn("[S25] event: " .. tostring(err))
				end
			end
			for i = #cast.elements, 1, -1 do
				local ok, alive = pcall(cast.elements[i], t)
				if not ok then
					warn("[S25] element: " .. tostring(alive))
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
	stepCues()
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
	if kind == "CastVerb" and payload.web then
		-- Hook `web` (only S25's op sets it): new, struck, reeled and skipped threads for the web cue.
		local ok, err = pcall(onWebVerb, payload)
		if not ok then
			warn("[S25] web: " .. tostring(err))
		end
		if payload.verb ~= "Mark" then
			return
		end
	end
	local cast = payload.castId and casts[payload.castId]
	if not cast then
		return
	end
	if (kind == "CastResolved" and payload.outcome == "canceled") or kind == "CastRejected" then
		endCast(cast)
	end
end

local MESHES = { "BeamCylinder", "SpikeSingle", "HelixCoil", "SphereShell", "BoulderRound" }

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
	-- body belongs to the universal avatar cast clip: S25 writes no avatar joints; threads leave the avatar's hand.
	RunService:BindToRenderStep("StormnetCastPose", Enum.RenderPriority.Character.Value + 2, function()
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
			{ SPECIES_LIB, "ThreadPulse" }, { SPECIES_LIB, "LatticeCrackle" }, { SPECIES_LIB, "StormCloud" },
			{ SPECIES_LIB, "CocoonFlash" }, { SPECIES_LIB, "SilkSpin" },
			{ "Energy", "Starburst" }, { "Energy", "SparkShower" }, { "Energy", "EnergyMotes" }, { "Energy", "ArcCrawl" },
			{ "Energy", "BoltStrip" }, { "Energy", "BeamStrip" }, { "Impact", "ImpactFlash" }, { "Impact", "FissureLine" },
			{ "Impact", "SmokeLinger" }, { "Impact", "ShockRingGround" },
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

local studioOwner = IS_STUDIO and localPlayer and localPlayer:FindFirstChild("StormnetStudioBridge")
if not studioOwner then
	Species.Start()
	if IS_STUDIO and localPlayer then
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "StormnetStudioBridge"
		bridge.OnInvoke = function(command, args)
			if command == "debug" then
				return Species.Debug()
			elseif command == "bench" then
				-- Cost of one pet re-pose (the E paw before the shift), averaged over `n` calls on a live S25 pet.
				local model = companion(localPlayer.UserId, KIT_ID)
				if not model then
					return { error = "no S25 companion" }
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
