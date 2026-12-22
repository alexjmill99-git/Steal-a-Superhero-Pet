--!nonstrict
-- S20 Rainlope species hero layers (pet ability overhaul, Phase 4 batch 5). Loaded by CastDirector's species loader.
-- Template seam: batch 4 mongoose test pet (S13 seam: skinned body-plan rig, channel -> bone map, J3 Reduced fix, G16 law 11
-- probe plan). Decisions: D:\Roblox\SuperheroPetsbility\S20\PROGRESS.md ("Decisions").
--
-- Self-starting: listens to EchowingNet.CastFX itself and acts only while ReplicatedStorage.AbilityOverhaul is true
-- and only for casts whose abilityKit.kitId == "S20". The Cast Director draws the shared spectacle stack; this module
-- draws Rainlope's own weather: monsoon-blue water crescents with white spray edges thrown off the kicks, the 26-tall
-- waterspout that walks the E lane and collapses into a downpour, the cloudburst column over F's landing, R's two
-- crossing sheets of slanting rain, and the Q: the sky splitting from savanna gold to slate-black cloud, the rain
-- curtain, the flood and thirty studded water gazelles stampeding in a 20-tall wave, the sun breaking through behind.
-- Every hero has a white spray core, monsoon blue body and a slate (palette dark) haze or outline behind it.
--
-- The pet performs every move itself (re-posed at RenderPriority Character+2 after PetController and BodyPlanPose,
-- through the channel map; never hidden). Avatar casts never pose the avatar: a water gazelle construct springs from
-- the hand and performs the kicks ahead of it.
--
-- Hook "Rain follows" (server op `wet`): abilityKit.hook.wet = { cloud = { id, radius, lag, from, to }, soaked, wet }.
-- Each caster's raincloud is drawn as a cue (slate cloud puffs and falling rain streaks) that trails the caster with
-- the op's own lag until the cloud's `to`; CastPulse beat "wet" drips spray on newly wet enemies.
--
-- Every element runs on CastDirector.Clock(castId) and the server's part times; casts end on the cast clock (G19).
-- Pool geometry is acquired under the castId and quality, so the Director's End frees it. Every species part fades
-- through GroundReaction's warning factor (law 11, S13 per-part pass plus the S30/S39 probe-plan test, G16).
-- The Q's sky goes through the shared SkySetPiece arbiter (never saves or restores Lighting itself).
--
-- Niagara: shared /Game/AbilityLib Energy and Impact effects plus six species systems from
-- /Game/AbilityLib/Species/S20 (NS_SplashCrescent, NS_Waterspout, NS_Downpour, NS_RainSheet, NS_FloodSurge,
-- NS_StormCloud), registered by the generated Vfx/S20RainlopeNiagara module as library "Rainlope" once baked.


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
local Soft = nil -- shared soft-hero helper (retrofit F1/F2): clouds are Niagara smoke, rain sheets pour
do
	local softModule = controllers:FindFirstChild("AbilitySoftVolume")
	if softModule and softModule:IsA("ModuleScript") then
		local ok, result = pcall(require, softModule)
		Soft = if ok then result else nil
	end
end

-- The generated species library (absent until the first bake is uploaded; every species burst is pcall-guarded and
-- the shared layers carry the move meanwhile).
do
	local vfx = Shared:FindFirstChild("Vfx")
	local generated = vfx and vfx:FindFirstChild("S20RainlopeNiagara")
	if generated then
		-- The generated module only returns its entries; register them as AbilityLibrary.Rainlope (S05 pattern).
		-- Studio phase 2 Dec, gate run 1: without this every species burst fell back to the shared stand-ins.
		local ok, entries = pcall(require, generated)
		if ok and type(entries) == "table" and next(entries) ~= nil then
			Library.Rainlope = Library.Rainlope or entries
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

local KIT_ID = "S20"
-- Species art palette (Decisions): white spray core, monsoon blue water bodies, deep blue limbs and shadows, slate storm
-- dark (the palette dark, never near-black), savanna gold flank stripe, sky strip and sun; `lime` is the ROLE edge role
-- (pale spray Neon), `grey` the slate cloud.
local ART = {
	core = Color3.fromRGB(240, 248, 255),
	saturated = Color3.fromRGB(40, 110, 205),
	deep = Color3.fromRGB(22, 62, 140),
	dark = Color3.fromRGB(34, 42, 58),
	complement = Color3.fromRGB(226, 174, 64),
	lime = Color3.fromRGB(196, 228, 255),
	grey = Color3.fromRGB(70, 80, 98),
	cloud = Color3.fromRGB(40, 46, 60),
	black = Color3.fromRGB(26, 30, 40),
	gold = Color3.fromRGB(246, 196, 92),
}
local SPECIES_LIB = "Rainlope"
local UP = Vector3.yAxis
local rad = math.rad
local clamp = math.clamp
local localPlayer = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local ENEMY_TAG = "BatEnemy"

local Species = {}

-- ── State ────────────────────────────────────────────────────────────────────────────────────────
local casts = {} -- castId -> cast
local cues = {} -- caster key -> raincloud cue { userId, kind, speciesId, from, to, radius, lag, pos, parts }
local folder
local partFree = {}
local stats = {
	casts = 0, active = 0, peakOwnParts = 0, ownParts = 0, poseMicros = 0, poseFrames = 0, poseMaxMicros = 0,
	law11Faded = 0, forms = 0, clouds = 0, wetPulses = 0, gazelles = 0, hiddenFrames = 0,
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
	folder = Workspace:FindFirstChild("RainlopeFx")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "RainlopeFx"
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
	part.Color = color or Color3.new(1, 1, 1)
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

-- The cast's soft field (cloud bodies and rain sheets on the shared helper), or nil when the helper is missing. Call it
-- before the move adds any element: elements run last-added first, so the flush added here runs after every layer.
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
					warn("[S20] soft: " .. tostring(err))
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


-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Cast performance (RainlopeRig, quadruped_jointed; skinned body-plan seam from S13)
-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- The mongoose's own body performs only while it is visible: the anticipation before each shift (it starts every move
-- itself: the tail cocks, the spine coils or rears) and the shake after it returns. Between, the rig is hidden on the
-- client and the beast form performs. Channels (model space, the mongoose faces -Z): +X pitch lifts the front; legs:
-- +X swings a leg forward. Retarget is a map edit (B6, H3): channel -> { { bone, weight } }.
local BONE_MAP = {
	Body = { { "Body", 1 } },
	Head = { { "Head", 1 } },
	ForeL = { { "FrontL", 0.6 }, { "FrontLowerL", 0.4 } },
	ForeR = { { "FrontR", 0.6 }, { "FrontLowerR", 0.4 } },
	HindL = { { "HindL", 0.6 }, { "HindLowerL", 0.4 } },
	HindR = { { "HindR", 0.6 }, { "HindLowerR", 0.4 } },
	Tail = { { "TailBase", 0.45 }, { "TailArc", 0.35 }, { "TailTip", 0.2 } },
}
-- Atlas / native fallback (rigs land mid-batch): channel -> group name.
local GROUP_MAP = { Body = "Body", Head = "Head", ForeL = "FrontL", ForeR = "FrontR", HindL = "HindL", HindR = "HindR", Tail = "Tail" }
local GROUP_ORDER = { "Body", "Head", "FrontL", "FrontR", "HindL", "HindR", "Tail" }

local function pitch(deg)
	return CFrame.Angles(rad(deg), 0, 0)
end

local function ang(x, y, z)
	return CFrame.Angles(rad(x or 0), rad(y or 0), rad(z or 0))
end

-- Pet performance on the rig: deltas per channel at cast time t. The gazelle performs every move itself (never hidden).
-- Joints that start each move (Decisions): M1 the hind legs (a stotting buck: spine rocks forward, hinds kick back), the
-- finisher both hinds from a leap; E the forelegs (it rears and stamps the spout up from its hooves); F the hinds and
-- spine (a deep crouch, then a stretched leap); R the head and neck (horn toss left then right calls the two squalls);
-- Q the head (it rears, head high to the splitting sky) then a full gallop leading the herd.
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
		local kick = ramp(t, R - 0.02, C + 0.03) * settle
		local hop = math.sin(math.pi * math.clamp((t - W) / math.max(0.1, C + 0.15 - W), 0, 1))
		if beat == 1 then
			out.Body = CFrame.new(0, 0.6 * hop, 0) * pitch(-8 * load + 10 * kick)
			out.ForeL, out.ForeR = pitch(-20 * load + 70 * kick), pitch(-10 * load + 40 * kick)
			out.Head = pitch(12 * load - 10 * kick)
		elseif beat == 2 then
			out.Body = CFrame.new(0, 1.2 * hop, -0.6 * kick) * pitch(-12 * kick)
			out.HindL, out.HindR = pitch(-60 * kick), pitch(-50 * kick)
			out.ForeL, out.ForeR = pitch(40 * kick), pitch(40 * kick)
		elseif beat == 3 then
			out.Body = CFrame.new(0, 0.9 * hop, 0) * ang(0, 200 * smooth(ramp(t, R - 0.05, C + 0.2)) * settle, 0) * pitch(-14 * kick)
			out.HindL, out.HindR = pitch(-70 * kick), pitch(-70 * kick)
			out.Tail = ang(30 * kick, 0, 0)
		else
			out.Body = CFrame.new(0, 2.2 * hop, 0) * pitch(16 * load - 28 * kick)
			out.HindL, out.HindR = pitch(30 * load - 85 * kick), pitch(30 * load - 85 * kick)
			out.ForeL, out.ForeR = pitch(-35 * load + 20 * kick), pitch(-35 * load + 20 * kick)
			out.Head = pitch(-14 * load + 18 * kick)
			out.Tail = ang(40 * kick, 0, 0)
		end
		out.Tail = (out.Tail or CFrame.identity) * ang(-15 * load, 0, 0)
	elseif slot == "E" then
		local rear = ramp(t, W, R - 0.08) * (1 - ramp(t, R + 0.05, R + 0.18))
		local stamp = ramp(t, R - 0.05, R + 0.05) * settle
		local twist = math.sin((t - R) * 14) * stamp * (1 - ramp(t, C + 0.6, C + 1.2))
		out.Body = CFrame.new(0, 0.9 * rear, 0.4 * rear) * pitch(36 * rear - 6 * stamp) * ang(0, 10 * twist, 0)
		out.ForeL, out.ForeR = pitch(70 * rear - 20 * stamp), pitch(55 * rear - 20 * stamp)
		out.Head = pitch(-20 * rear + 14 * stamp) * ang(0, 12 * twist, 0)
		out.Tail = ang(25 * rear, 20 * twist, 0)
	elseif slot == "F" then
		local crouch = ramp(t, W, R - 0.35) * (1 - ramp(t, R - 0.35, R - 0.25))
		local air = ramp(t, R - 0.35, R - 0.25) * (1 - ramp(t, C - 0.12, C))
		local land = ramp(t, C - 0.05, C + 0.05) * (1 - ramp(t, C + 0.2, C + 0.6))
		out.Body = CFrame.new(0, -0.7 * crouch - 0.4 * land, 0) * pitch(-10 * crouch + 12 * air - 8 * land)
		out.HindL, out.HindR = pitch(35 * crouch - 70 * air), pitch(35 * crouch - 70 * air)
		out.ForeL, out.ForeR = pitch(-30 * crouch + 75 * air - 25 * land), pitch(-30 * crouch + 75 * air - 25 * land)
		out.Head = pitch(10 * crouch - 12 * air + 10 * land)
		out.Tail = ang(-20 * crouch + 35 * air, 0, 0)
	elseif slot == "R" then
		local left = ramp(t, W, W + (R - W) * 0.45) * (1 - ramp(t, W + (R - W) * 0.5, R - 0.05))
		local rightToss = ramp(t, W + (R - W) * 0.5, R - 0.05) * (1 - ramp(t, C + 0.1, C + 0.4))
		local stamp = ramp(t, R - 0.04, R + 0.04) * settle
		out.Head = ang(-18 * (left + rightToss), 40 * left - 40 * rightToss, 15 * left - 15 * rightToss)
		out.Body = ang(0, 10 * left - 10 * rightToss, 0) * pitch(-6 * stamp)
		out.ForeL, out.ForeR = pitch(30 * left - 10 * stamp), pitch(30 * rightToss - 10 * stamp)
		out.Tail = ang(20 * stamp, -25 * left + 25 * rightToss, 0)
	elseif slot == "Q" then
		local rear = ramp(t, W, R - 0.3) * (1 - ramp(t, R - 0.1, R + 0.1))
		local run = ramp(t, R - 0.05, R + 0.1) * (1 - ramp(t, C + 0.3, C + 0.8))
		local g = math.sin((t - R) * 16)
		out.Body = CFrame.new(0, 1.2 * rear + 0.5 * run * math.abs(g), 0.3 * rear) * pitch(40 * rear + 6 * g * run)
		out.ForeL, out.ForeR = pitch(70 * rear + 45 * g * run), pitch(60 * rear + 45 * g * run)
		out.HindL, out.HindR = pitch(-45 * g * run), pitch(-45 * g * run)
		out.Head = pitch(-30 * rear - 8 * run)
		out.Tail = ang(30 * rear + 20 * run, 0, 0)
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

local function seg(list, name, parent, jx, jy, jz, cx, cy, cz, sx, sy, sz, shape, role, rx, ry, rz)
	table.insert(list, {
		name = name,
		parent = parent,
		joint = CFrame.new(jx, jy, jz) * ang(rx, ry, rz),
		centre = Vector3.new(cx, cy, cz),
		size = Vector3.new(sx, sy, sz),
		shape = shape or "block",
		role = role or "body",
	})
end

-- The water gazelle construct (avatar casts and the Q's lead on an avatar cast): a Thomson's gazelle in studded monsoon
-- blue brick, deep blue legs, the savanna-gold flank stripe, spray-white lyre horns (lit edge role) and a white-hot
-- eye. Authored at scale 1 about 4.8 tall to the horn tips, facing -Z, origin on the floor under the body.
do
	local g = {}
	seg(g, "Body", nil, 0, 2.9, 0, 0, 0, 0, 1.3, 1.3, 3.6, "block", "body")
	seg(g, "Stripe", "Body", 0, -0.1, 0, 0, 0, 0, 1.36, 0.3, 3.0, "block", "stripe")
	seg(g, "Belly", "Body", 0, -0.55, 0, 0, 0, 0, 1.0, 0.25, 2.8, "block", "edge")
	seg(g, "Neck", "Body", 0, 0.4, -1.6, 0, 0.6, -0.1, 0.6, 1.4, 0.6, "block", "body", -25, 0, 0)
	seg(g, "Head", "Neck", 0, 1.3, -0.1, 0, 0.05, -0.45, 0.7, 0.7, 1.2, "block", "body", 25, 0, 0)
	seg(g, "Snout", "Head", 0, -0.1, -1.0, 0, 0, -0.2, 0.45, 0.45, 0.5, "block", "deep")
	seg(g, "EyeL", "Head", -0.36, 0.12, -0.6, 0, 0, 0, 0.16, 0.16, 0.16, "ball", "eye")
	seg(g, "EyeR", "Head", 0.36, 0.12, -0.6, 0, 0, 0, 0.16, 0.16, 0.16, "ball", "eye")
	for _, side in { { "L", -1 }, { "R", 1 } } do
		local n, s = side[1], side[2]
		seg(g, "Horn" .. n, "Head", s * 0.2, 0.35, -0.2, 0, 0.7, 0, 0.14, 1.4, 0.14, "block", "edge", 20, 0, s * 12)
		seg(g, "HornTip" .. n, "Horn" .. n, 0, 1.4, 0, 0, 0.25, -0.12, 0.12, 0.5, 0.12, "block", "hot", -35, 0, 0)
		seg(g, "Ear" .. n, "Head", s * 0.38, 0.3, 0.05, s * 0.25, 0.1, 0, 0.5, 0.2, 0.25, "block", "deep", 0, 0, s * -20)
	end
	for _, leg in { { "FL", -1, -1 }, { "FR", 1, -1 }, { "HL", -1, 1 }, { "HR", 1, 1 } } do
		local n, sx, sz = leg[1], leg[2], leg[3]
		seg(g, n .. "U", "Body", sx * 0.42, -0.4, sz * 1.35, 0, -0.6, 0, 0.36, 1.3, 0.42, "block", "body")
		seg(g, n .. "L", n .. "U", 0, -1.15, 0, 0, -0.55, 0, 0.22, 1.1, 0.24, "block", "deep")
		seg(g, n .. "Hoof", n .. "L", 0, -1.1, 0, 0, -0.06, 0, 0.3, 0.14, 0.32, "block", "hot")
	end
	seg(g, "Tail", "Body", 0, 0.4, 1.8, 0, -0.3, 0.15, 0.22, 0.7, 0.22, "block", "deep", 20, 0, 0)
	FORMS.gazelle = { segs = g, height = 4.8 }
end

-- Build a form's parts (own parts, in a Model with one slate outline Highlight). Returns the form or nil.
local function newForm(cast, kind, extra)
	local def = FORMS[kind]
	if not def then
		return nil
	end
	local model = Instance.new("Model")
	model.Name = "Form_" .. kind
	model.Parent = getFolder()
	local reduced = qualityOf(cast) == "Reduced"
	local form = { kind = kind, def = def, model = model, parts = {}, scale = -1, cast = cast }
	for _, s in def.segs do
		local skip = reduced and (s.name == "Belly" or s.name == "EarL" or s.name == "EarR")
		if not skip then
			local r = ROLE[s.role] or ROLE.body
			local part = ownPart(cast, s.shape, r[2], r[1], extra)
			if part then
				part.Parent = model
				if r[3] then
					part.TopSurface = Enum.SurfaceType.Studs
				end
				form.parts[s.name] = part
			end
		end
	end
	local hl = Instance.new("Highlight")
	hl.FillTransparency = 1
	hl.OutlineColor = ART.dark
	hl.OutlineTransparency = 0.1
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Adornee = model
	hl.Parent = model
	form.highlight = hl
	stats.forms += 1
	table.insert(cast.forms, form)
	return form
end

-- Pose a form: root CFrame (floor, facing -Z), pose = { [seg] = CFrame delta at its joint }, scale (studs per unit).
local function drawForm(form, root, pose, scale)
	if not form or form.dead then
		return nil
	end
	local frames = {}
	local hidden = scale <= 0.02
	local resize = not hidden and math.abs(scale - form.scale) > 1e-3
	for _, s in form.def.segs do
		local parent = if s.parent then frames[s.parent] else root
		if parent then
			local j = s.joint
			local jf = parent * CFrame.new(j.Position * scale) * j.Rotation
			local d = pose and pose[s.name]
			if d then
				jf *= d
			end
			frames[s.name] = jf
			local part = form.parts[s.name]
			if part then
				if hidden then
					part.CFrame = PARK
				else
					if resize then
						part.Size = s.size * scale
					end
					part.CFrame = jf * CFrame.new(s.centre * scale)
				end
			end
		end
	end
	if resize then
		form.scale = scale
	end
	return frames
end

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

-- ── Water gazelles as copies of the caster's own companion (legacy-29 phase 1, 11 Dec) ─────────────────────────
-- The avatar's water gazelle (M1, F, Q lead) and the Q herd are frozen copies of the live S20 companion through
-- AbilityRigDouble (one snapshot per companion, rest pose, its own texture tinted to water), posed per frame through
-- the same channel -> bone map as the pet (rotations only; the form's root carries the hops). The block construct
-- above stays as the fallback when no S20 companion is in the workspace or its body is not a mesh rig.
local Rig = nil
do
	local m = controllers:FindFirstChild("AbilityRigDouble")
	if m and m:IsA("ModuleScript") then
		local ok, r = pcall(require, m)
		Rig = if ok then r else nil
	end
end
local WATER_TINT = ART.saturated -- the copy's body colour: monsoon-blue water (its texture is stripped)
local FORM_CHANNEL = { Body = "Body", FLU = "ForeL", FRU = "ForeR", HLU = "HindL", HRU = "HindR", Neck = "Head", Head = "Head", Tail = "Tail" }
local snapCache = setmetatable({}, { __mode = "k" }) -- companion model -> { snap, fix, map } or false

local function tintWater(part, tint)
	part.Color = tint
end

-- The copy is water, not the pet's hide (r3: a tinted texture read as brown gazelles and lost the herd's light): strip
-- the colour map so the body is one smooth monsoon-blue surface with the mesh's own shading.
local function stripToWater(part)
	for _, c in part:GetChildren() do
		if c:IsA("SurfaceAppearance") or c:IsA("Decal") or c:IsA("Texture") then
			c:Destroy()
		end
	end
	if part:IsA("MeshPart") then
		pcall(function()
			part.TextureID = ""
		end)
	end
	part.Material = Enum.Material.SmoothPlastic
	part.Reflectance = 0.15
end

local function waterSnap(cast)
	if not Rig then
		return nil
	end
	local model = cast.model
	if not model or not model.Parent then
		model = companion(cast.userId, KIT_ID)
	end
	if not model then
		return nil
	end
	local cached = snapCache[model]
	if cached ~= nil then
		return cached or nil
	end
	local ok, snap = pcall(Rig.Snapshot, model, { name = "RainlopeWater" })
	if not ok or not snap or snap.kind ~= "mesh" then
		snapCache[model] = false
		return nil
	end
	for _, b in snap.bones do -- rest pose: the copy performs from the bind pose, not the frame it was copied on
		b.transform = CFrame.identity
		b.bone.Transform = CFrame.identity
	end
	for _, e in snap.parts do
		stripToWater(e.part)
		tintWater(e.part, WATER_TINT)
		e.alpha = math.max(e.alpha, 0.08) -- a little clear: water
	end
	-- the creature's facing in the copy's pivot frame (G07 S41: a root not built facing -Z turns the copy sideways)
	local fix = CFrame.identity
	local root = model.PrimaryPart
	local named = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Bone") then
			named[d.Name] = d
		end
	end
	local head, tail = named.Head, named.TailBase or named.Tail
	if root and head and tail then
		local n = root.CFrame.Rotation:VectorToObjectSpace(head.WorldPosition - tail.WorldPosition)
		n = Vector3.new(n.X, 0, n.Z)
		if n.Magnitude > 0.05 then
			fix = CFrame.lookAlong(Vector3.zero, n.Unit):Inverse()
		end
	end
	local pivotInv = snap.model:GetPivot():Inverse()
	local map = {}
	for _, b in snap.bones do
		for channel, targets in BONE_MAP do
			for _, tg in targets do
				if tg[1] == b.bone.Name then
					local basis = (pivotInv * restWorld(b.bone)).Rotation
					table.insert(map, { name = b.bone.Name, channel = channel, weight = tg[2], basis = basis, inv = basis:Inverse() })
				end
			end
		end
	end
	cached = { snap = snap, fix = fix, map = map }
	snapCache[model] = cached
	return cached
end

-- One water copy (nil without a mesh companion): parented to `parent` or its own Model in cast.models.
local function newWater(cast, parent, tint)
	local s = waterSnap(cast)
	if not s then
		return nil
	end
	local holder = parent
	if not holder then
		holder = Instance.new("Model")
		holder.Name = "WaterGazelle"
		holder.Parent = getFolder()
		cast.models = cast.models or {}
		table.insert(cast.models, holder)
		local hl = Instance.new("Highlight")
		hl.FillTransparency = 1
		hl.OutlineColor = ART.dark
		hl.OutlineTransparency = 0.1
		hl.DepthMode = Enum.HighlightDepthMode.Occluded
		hl.Adornee = holder
		hl.Parent = holder
	end
	local ok, d = pcall(Rig.Copy, s.snap, { parent = holder })
	if not ok or not d then
		return nil
	end
	if tint then
		for _, e in d.parts do
			tintWater(e.part, tint)
		end
	end
	local byName = {}
	for _, b in d.bones do
		byName[b.bone.Name] = b.bone
	end
	local entries = {}
	for _, m in s.map do
		local bone = byName[m.name]
		if bone then
			table.insert(entries, { bone = bone, channel = m.channel, weight = m.weight, basis = m.basis, inv = m.inv })
		end
	end
	stats.waterCopies = (stats.waterCopies or 0) + 1
	return { d = d, fix = s.fix, entries = entries, k = -1, cast = cast }
end

-- Pose a water copy: root (floor under the body, facing -Z), channel deltas (rotation only), height in studs, alpha.
local function drawWater(w, root, deltas, height, alpha)
	local d = w.d
	if height <= 0.05 or alpha <= 0.01 then
		d.model:PivotTo(PARK)
		return
	end
	local k = height / math.max(0.1, d.height)
	if w.k < 0 or math.abs(k - w.k) > 0.06 * w.k then -- ScaleTo is costly: rescale in 6% steps
		w.k = k
	end
	Rig.Place(d, root * w.fix, w.k)
	for _, en in w.entries do
		local dl = deltas and deltas[en.channel]
		if dl then
			local rot = dl.Rotation
			local delta = if en.weight == 1 then rot else CFrame.identity:Lerp(rot, en.weight)
			en.bone.Transform = en.inv * delta * en.basis
		else
			en.bone.Transform = CFrame.identity
		end
	end
	local floorY = w.cast.floorY or root.Position.Y
	for _, e in d.parts do
		local base = 1 - (1 - e.alpha) * alpha
		local f = if base < 1 then partFactor(e.part, floorY) else 1 -- law 11 on the drawn mesh
		if f < 1 then
			stats.law11Faded += 1
		end
		e.part.Transparency = 1 - (1 - base) * f
	end
end

-- The water gazelle: a companion copy, or the block construct when there is none.
local function newGazelle(cast, extra)
	local w = newWater(cast)
	if w then
		return { water = w }
	end
	return { form = newForm(cast, "gazelle", extra) }
end

local function drawGazelle(g, root, pose, scale)
	if g.water then
		local deltas = {}
		for key, cf in pose or {} do
			local ch = FORM_CHANNEL[key]
			if ch then
				deltas[ch] = cf
			end
		end
		drawWater(g.water, root, deltas, FORMS.gazelle.height * scale, if scale > 0.02 then 1 else 0)
	else
		drawForm(g.form, root, pose, scale)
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

-- A white-hot spray flash at a kick's contact: three white Neon blades snapping open toward the camera over 0.06 s and
-- gone by 0.34 s, over a white ImpactFlash (the brightest 5% sits on the kick).
local function sprayFlash(cast, pos, size)
	burst(cast, "Impact", "ImpactFlash", { at = pos, size = size * 1.5, color = { emissive = ART.core } })
	local blades = {}
	for i = 1, 3 do -- legacy-29: white Neon BeamCylinder blades (light lines), not Neon blocks
		blades[i] = acquire(cast, "BeamCylinder", { material = Enum.Material.Neon, color = ART.core, transparency = 1, outline = false, size = Vector3.new(1, 1, 1) })
	end
	local t0 = clockOf(cast)
	element(cast, function(t)
		local a = lin(t, t0, t0 + 0.06)
		local fade = 1 - lin(t, t0 + 0.14, t0 + 0.34)
		local cam = Workspace.CurrentCamera
		local toCam = if cam then unitFlat(cam.CFrame.Position - pos, -cast.dir) else -cast.dir
		for i, b in blades do
			if b then
				if fade <= 0 then
					hide(b)
				else
					local len = size * (0.35 + 0.65 * outBack(a))
					b:SetSize(Vector3.new(len * 0.12, len, len * 0.12))
					b:PivotTo(look(pos, -toCam) * CFrame.Angles(0, 0, rad(i * 60 + 15)) * CFrame.new(0, -len * 0.5, 0)) -- base pivot
					b:SetTransparency(1 - fade)
				end
			end
		end
		return fade > 0
	end)
end

-- A water crescent: monsoon blue Neon body (CrescentThick), white spray leading edge (CrescentThin a little ahead and
-- above) and a slate haze crescent behind it. pose(t) returns pos, facing, scale (0 hides), fade.
local function waterCrescent(cast, w, h, pose)
	local body = mesh(cast, "CrescentThick", ART.saturated, Enum.Material.Neon, Vector3.new(w, w * 0.08, h))
	local edge = mesh(cast, "CrescentThin", ART.core, Enum.Material.Neon, Vector3.new(w * 0.92, w * 0.03, h * 0.9))
	local back = qualityOf(cast) ~= "Reduced" and haze(cast, "CrescentThick", Vector3.new(w * 1.12, w * 0.1, h * 1.1)) or nil
	element(cast, function(t)
		local pos, facing, s, fade, alive = pose(t)
		if not pos or (s or 0) <= 0.02 or (fade or 0) <= 0 then
			hide(body)
			hide(edge)
			hide(back)
			return alive ~= false
		end
		local cf = archFrame(pos + UP * (h * 0.5 * s), facing)
		if body then
			body:SetSize(Vector3.new(w * s, w * 0.08 * s, h * s))
			body:PivotTo(cf)
			body:SetTransparency(1 - fade)
		end
		if edge then
			edge:SetSize(Vector3.new(w * 0.92 * s, w * 0.03 * s, h * 0.9 * s))
			edge:PivotTo(archFrame(pos + unitFlat(facing) * (0.6 * s) + UP * (h * 0.47 * s), facing))
			edge:SetTransparency(1 - fade)
		end
		if back then
			back:SetSize(Vector3.new(w * 1.12 * s, w * 0.1 * s, h * 1.1 * s))
			back:PivotTo(archFrame(pos - unitFlat(facing) * (0.8 * s) + UP * (h * 0.52 * s), facing))
			back:SetTransparency(1 - 0.55 * fade)
		end
		return alive ~= false
	end)
end

-- Falling rain: `n` thin streak bars (white-blue Neon) cycling from `top` to the floor inside `area(t, i)` (returns a
-- floor point or nil), slanted along `slant`, between `from` and `to`. Splash ticks at the floor are the RainSheet bake.
local function rainStreaks(cast, n, top, len, from, to, slant, area)
	local streaks = {}
	local rng = rngFor(cast, 77 + n)
	for i = 1, n do
		local p = ownPart(cast, "block", Enum.Material.Neon, if i % 3 == 0 then ART.core else ART.lime)
		if p then
			table.insert(streaks, { part = p, phase = rng:NextNumber(), speed = rng:NextNumber(1.6, 2.4), i = i })
		end
	end
	local tilt = slant or Vector3.zero
	element(cast, function(t)
		local fade = ramp(t, from, from + 0.12) * (1 - ramp(t, to - 0.2, to))
		for _, s in streaks do
			local base = if fade > 0 then area(t, s.i) else nil
			if not base then
				s.part.CFrame = PARK
			else
				local u = (s.phase + (t - from) * s.speed) % 1
				local y = top * (1 - u)
				local p = base + tilt * (y / math.max(1, top)) + UP * (y + len * 0.5)
				s.part.Size = Vector3.new(0.18, len, 0.18)
				s.part.CFrame = CFrame.lookAt(p, p + UP + tilt / math.max(1, top)) * CFrame.Angles(rad(90), 0, 0)
				s.part.Transparency = 1 - 0.85 * fade
			end
		end
		return t < to
	end)
end

local M = {}

-- ── M1 Rain stride: four leaping kicks, each throwing a water crescent ───────────────────────────────
M.M1 = function(cast)
	local k = cast.k
	local beat = cast.beat or 1
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local fp = cast.fp
	local parts = partTimes(cast)
	local p1 = parts[1] or { at = C, endsAt = C }
	local o = Vector3.new((fp.origin or cast.casterFloor).X, cast.floorY, (fp.origin or cast.casterFloor).Z)
	-- Avatar casts: the water gazelle springs from the hand 4 ahead and kicks; pet casts: the pet kicks (performPet).
	if cast.casterKind ~= "pet" then
		local form = newGazelle(cast)
		local base = cast.casterFloor + dir * 4
		element(cast, function(t)
			local sc = shiftScale(t, W + 0.02, E - 0.12, 0.1) * 1.4
			local kick = ramp(t, R - 0.02, C + 0.04) * (1 - ramp(t, E - 0.25, E - 0.1))
			local hop = math.sin(math.pi * math.clamp((t - W) / math.max(0.1, C + 0.2 - W), 0, 1))
			local pose = {
				Body = pitch(-14 * kick),
				HLU = pitch(-75 * kick), HRU = pitch(-75 * kick),
				FLU = pitch(30 * kick), FRU = pitch(30 * kick),
				Neck = pitch(10 * kick),
			}
			local spin = if beat == 3 then 200 * smooth(ramp(t, R - 0.05, C + 0.2)) else 0
			drawGazelle(form, look(base, dir) * CFrame.Angles(0, rad(spin), 0) * CFrame.new(0, (if beat == 4 then 3 else 1.2) * hop, 0), pose, sc)
			return t < E
		end)
	end
	-- Rain falls along its path: a short squall of streaks over the kick's ground (from the trailing cloud).
	if qualityOf(cast) ~= "Reduced" or beat == 4 then
		rainStreaks(cast, if beat == 4 then 10 else 6, 14, 2.6, W, E, dir * -2, function(_, i)
			return cast.casterFloor + dir * (6 + (i % 5) * 3) + right(dir) * ((((i * 7) % 7) - 3) * 0.9)
		end)
	end
	if beat == 1 then
		-- The fore kick: a 9-tall water crescent thrown out across the F-S fan to 0.7 of its radius.
		local r = (fp.radius or 21.6) * 0.7
		waterCrescent(cast, 18, 9, function(t)
			local a = lin(t, C - 0.03, C + 0.12)
			local fade = 1 - lin(t, C + 0.2, C + 0.42)
			if t < C - 0.03 then
				return nil, dir, 0, 0, true
			end
			return cast.casterFloor + dir * (3 + (r - 3) * smooth(a)), dir, 0.5 + 0.5 * outBack(math.min(1, a * 1.5)), fade, t < E
		end)
		at(cast, C, function()
			sprayFlash(cast, cast.casterFloor + dir * 5 + UP * 4, 8)
			speciesBurst(cast, "SplashCrescent", { at = cast.casterFloor + dir * 8 + UP * 3, size = 26, direction = dir, color = { emissive = ART.saturated, dark = ART.deep } }, { "Impact", "RubbleSpray" })
		end)
	elseif beat == 2 then
		-- The bounding kick: the crescent rides the short lane's sweep front.
		local len = fp.length or 42.5
		waterCrescent(cast, 14, 9.5, function(t)
			local u = lin(t, p1.at, p1.endsAt or C)
			local fade = 1 - lin(t, (p1.endsAt or C) + 0.05, (p1.endsAt or C) + 0.32)
			if t < C - 0.02 then
				return nil, dir, 0, 0, true
			end
			return o + dir * (4 + (len - 7) * smooth(u)), dir, 0.55 + 0.45 * outBack(lin(t, C - 0.02, C + 0.06)), fade, t < E
		end)
		at(cast, C, function()
			sprayFlash(cast, cast.casterFloor + dir * 5 + UP * 4, 7)
			speciesBurst(cast, "SplashCrescent", { at = cast.casterFloor + dir * 6 + UP * 3, size = 22, direction = dir, color = { emissive = ART.saturated, dark = ART.deep } }, { "Impact", "RubbleSpray" })
		end)
	elseif beat == 3 then
		-- The spinning buck: four crescents fly out round the disc on its sweep; the near quarter (toward the camera) is
		-- culled so no arch stands between the camera and the caster.
		local radius = fp.radius or 14.4
		for i = 1, 4 do
			local d = turnFlat(dir, -45 + (i - 1) * 90)
			if d:Dot(dir) > -0.5 then
				waterCrescent(cast, 11, 8.5, function(t)
					local born = p1.at + ((p1.endsAt or C) - p1.at) * (i - 1) / 4
					local u = lin(t, born, born + 0.12)
					local fade = 1 - lin(t, born + 0.2, born + 0.4)
					if t < born then
						return nil, d, 0, 0, true
					end
					return o + d * (3 + (radius - 4) * smooth(u)), d, 0.5 + 0.5 * outBack(u), fade, t < E
				end)
			end
		end
		at(cast, C, function()
			sprayFlash(cast, o + dir * 4 + UP * 4, 8)
			burst(cast, "Impact", "ShockRingGround", { at = o, size = radius * 2, color = { emissive = ART.saturated, dark = ART.deep } })
		end)
	else
		-- The finisher: from the top of its leap both hinds split a breaking wave 13 tall (WaveCurl, monsoon blue, a
		-- white spray crest) that rolls out across the F-S fan.
		local wave = mesh(cast, "WaveCurl", ART.saturated, Enum.Material.Neon, Vector3.new(24, 13, 6))
		local crest = mesh(cast, "CrescentThin", ART.core, Enum.Material.Neon, Vector3.new(22, 1, 5))
		local back = haze(cast, "WaveCurl", Vector3.new(27, 14, 7))
		local r = (fp.radius or 26.4) * 0.6
		element(cast, function(t)
			local a = lin(t, C - 0.04, C + 0.14)
			local fade = 1 - lin(t, C + 0.24, C + 0.5)
			if t < C - 0.04 or fade <= 0 then
				hide(wave)
				hide(crest)
				hide(back)
				return t < E
			end
			local s = 0.45 + 0.55 * outBack(a)
			local p = cast.casterFloor + dir * (4 + (r - 4) * smooth(a))
			if wave then
				wave:SetSize(Vector3.new(24 * s, 13 * s, 6 * s))
				wave:PivotTo(look(p, dir))
				wave:SetTransparency(1 - fade)
			end
			if back then
				back:SetSize(Vector3.new(27 * s, 14 * s, 7 * s))
				back:PivotTo(look(p - dir * 1.2, dir))
				back:SetTransparency(1 - 0.55 * fade)
			end
			if crest then
				crest:SetSize(Vector3.new(22 * s, 1, 5 * s))
				crest:PivotTo(look(p + dir * 1.5 + UP * (12.2 * s), dir))
				crest:SetTransparency(1 - fade)
			end
			return t < E
		end)
		at(cast, C, function()
			sprayFlash(cast, cast.casterFloor + dir * 6 + UP * 8, 11)
			speciesBurst(cast, "SplashCrescent", { at = cast.casterFloor + dir * 9 + UP * 4, size = 34, direction = dir, color = { emissive = ART.saturated, dark = ART.deep } }, { "Impact", "RubbleSpray" })
			-- Rework r1: no DustSkirt here: its floor-tinted dark dust read as a field of black spots under the finisher.
		end)
	end
end

-- ── E Monsoon spindle: a 26-tall waterspout spins up from the hooves and walks the lane, then collapses ───────────────
M.E = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local parts = partTimes(cast)
	local walk = parts[1] or { at = C, endsAt = C + 1.1, footprint = cast.fp }
	local crash = parts[2] or { at = C + 1.2, endsAt = C + 1.2 }
	local lane = (walk.footprint and walk.footprint.length) or 95
	local o = cast.casterFloor
	local reduced = qualityOf(cast) == "Reduced"
	local H = 26
	local FW = 25 -- Studio r02/r03: 14 wide covered 0.26, 19 wide 0.31 at the held peak; Rework r1: 25 (the clamped skirt cost 0.03)
	local funnel = mesh(cast, "FunnelTornado", ART.saturated, Enum.Material.Neon, Vector3.new(FW, H, FW))
	local bands = mesh(cast, "FunnelBands", ART.core, Enum.Material.Neon, Vector3.new(FW + 0.8, H, FW + 0.8))
	local shroud = not reduced and haze(cast, "FunnelTornado", Vector3.new(FW + 3, H + 1, FW + 3)) or nil
	local skirt = mesh(cast, "RingWall", ART.saturated, Enum.Material.Neon, Vector3.new(15, 3, 15))
	-- Where the spout stands: it spins up at the hooves (2 ahead) through the release, then walks with the sweep front
	-- to the lane's end (80, the collapse's D-S centre).
	local function spoutAt(t)
		local u = lin(t, walk.at, walk.endsAt or (walk.at + 1.1))
		return o + dir * (2 + (math.min(80, lane - 15) - 2) * smooth(u))
	end
	local loop
	element(cast, function(t)
		local grow = outBack(lin(t, W + (R - W) * 0.15, R + 0.05))
		local collapse = lin(t, crash.at - 0.12, crash.at + 0.05)
		local s = grow * (1 - collapse)
		if t < W + (R - W) * 0.15 or s <= 0.02 then
			hide(funnel)
			hide(bands)
			hide(shroud)
			hide(skirt)
			return t < E
		end
		local p = spoutAt(t)
		local spin = CFrame.Angles(0, t * 9, 0)
		-- A slow lean along the walk so the column reads as moving, never aimed down the camera axis.
		local lean = CFrame.Angles(rad(-8 * ramp(t, walk.at, walk.at + 0.2)), 0, 0)
		local base = look(p, dir) * lean
		if funnel then
			funnel:SetSize(Vector3.new(FW * s, H * s, FW * s))
			funnel:PivotTo(base * spin)
		end
		if bands then
			bands:SetSize(Vector3.new((FW + 0.8) * s, H * s, (FW + 0.8) * s))
			bands:PivotTo(base * CFrame.Angles(0, -t * 13, 0))
		end
		if shroud then
			shroud:SetSize(Vector3.new((FW + 3) * s, (H + 1) * s, (FW + 3) * s))
			shroud:PivotTo(base * CFrame.Angles(0, t * 5, 0))
		end
		if skirt then
			-- Rework r1 (law 10, hand-run probe): the skirt never reaches behind the lane's start at the spin-up.
			local sd = math.clamp(2 * ((p - o):Dot(dir) - 1), 3, 15) * s
			skirt:SetSize(Vector3.new(sd, 3 * s, sd))
			skirt:PivotTo(CFrame.new(p) * CFrame.Angles(0, -t * 7, 0))
		end
		return t < E
	end)
	-- Niagara: the spout's spray column loops on the moving spout (path layer); spray skirts kick off its base.
	at(cast, R - 0.05, function()
		loop = speciesBurst(cast, "Waterspout", { at = function()
			return CFrame.new(spoutAt(clockOf(cast)))
		end, size = 46, loopFor = math.max(0.3, crash.at - R), color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "DustColumn" })
	end)
	local n = if reduced then 3 else 7
	for i = 0, n - 1 do
		at(cast, walk.at + i * ((walk.endsAt or walk.at + 1.1) - walk.at) / n, function()
			local p = spoutAt(clockOf(cast))
			speciesBurst(cast, "SplashCrescent", { at = p + UP * 2, size = 18, direction = turnFlat(dir, if i % 2 == 0 then 90 else -90), color = { emissive = ART.saturated, dark = ART.deep } }, { "Impact", "SkidDust" })
		end)
	end
	-- Source: the hooves stamp it up (white flash at the hooves at the release), and a spray thread from the cast socket
	-- (the pet's CastOrigin bone or the avatar's hand, looked up at the release) to the spout's base.
	at(cast, R, function()
		sprayFlash(cast, o + dir * 2 + UP * 2, 9)
		local src = socketOf(cast)
		speciesBurst(cast, "SplashCrescent", { at = src, size = 14, direction = unitFlat(o + dir * 2 - src, dir), color = { emissive = ART.saturated, dark = ART.deep } }, { "Impact", "SkidDust" })
	end)
	-- Tier 2 second set piece: the spout collapses at the lane's end into a downpour (a falling column 26 tall that
	-- slams the D-S) and a splash crown 12 tall.
	local column = mesh(cast, "PillarColumn", ART.saturated, Enum.Material.Neon, Vector3.new(12, 26, 12))
	local core = mesh(cast, "BeamCylinder", ART.core, Enum.Material.Neon, Vector3.new(4, 26, 4))
	local crown = mesh(cast, "RingWall", ART.saturated, Enum.Material.Neon, Vector3.new(10, 12, 10))
	local crownRim = mesh(cast, "RingTorus", ART.core, Enum.Material.Neon, Vector3.new(10, 0.8, 10))
	local cp = (crash.footprint and crash.footprint.origin) or (o + dir * 80)
	cp = Vector3.new(cp.X, cast.floorY, cp.Z)
	local cr = math.min(10, ((crash.footprint and crash.footprint.radius) or 16) - 4) -- Rework r1: crown (outBack peak r ~10.4) inside the lane half-width 13 and the D-S disc (law 10)
	element(cast, function(t)
		local fall = lin(t, crash.at - 0.12, crash.at)
		local fade = 1 - lin(t, crash.at + 0.25, crash.at + 0.7)
		if t < crash.at - 0.12 or fade <= 0 then
			hide(column)
			hide(core)
			hide(crown)
			hide(crownRim)
			return t < E
		end
		local h = 26 * smooth(fall) * (1 - 0.6 * lin(t, crash.at, crash.at + 0.5))
		local top = cp + UP * 26
		if column then
			column:SetSize(Vector3.new(12, math.max(0.5, h), 12))
			column:PivotTo(CFrame.new(top - UP * h) * CFrame.Angles(0, t * 6, 0))
			column:SetTransparency(1 - fade)
		end
		if core then
			core:SetSize(Vector3.new(4, math.max(0.5, h), 4))
			core:PivotTo(CFrame.new(top - UP * h))
			core:SetTransparency(1 - fade)
		end
		local spread = outBack(lin(t, crash.at, crash.at + 0.25))
		local d = 6 + (cr * 2 - 8) * spread
		local ch = 12 * spread * (1 - lin(t, crash.at + 0.3, crash.at + 0.7))
		if crown then
			if t < crash.at then
				hide(crown)
			else
				crown:SetSize(Vector3.new(d, math.max(0.3, ch), d))
				crown:PivotTo(CFrame.new(cp) * CFrame.Angles(0, t * 3, 0))
				crown:SetTransparency(1 - fade)
			end
		end
		if crownRim then
			if t < crash.at then
				hide(crownRim)
			else
				crownRim:SetSize(Vector3.new(d, 0.8, d))
				crownRim:PivotTo(CFrame.new(cp + UP * math.max(0.3, ch)))
				crownRim:SetTransparency(1 - fade)
			end
		end
		return t < E
	end)
	at(cast, crash.at, function()
		stopFlip(loop)
		sprayFlash(cast, cp + UP * 6, 12)
		speciesBurst(cast, "Downpour", { at = cp, size = 50, color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "DustColumn" })
		burst(cast, "Impact", "ShockRingGround", { at = cp, size = cr * 2, color = { emissive = ART.saturated, dark = ART.deep } })
		burst(cast, "Impact", "DustSkirt", { at = cp, size = cr * 1.6, color = { dark = ART.deep, emissive = ART.deep } })
	end)
end

-- ── F Cloudburst step: it leaps 25 up through its cloud and lands; the cloud empties at once ───────────────────────
M.F = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local mv = type(k.movement) == "table" and k.movement or {}
	local land = (cast.fp and cast.fp.origin) or (typeof(mv.to) == "Vector3" and mv.to) or (cast.casterFloor + dir * 25)
	land = Vector3.new(land.X, cast.floorY, land.Z)
	local from = typeof(mv.from) == "Vector3" and Vector3.new(mv.from.X, cast.floorY, mv.from.Z) or cast.casterFloor
	local radius = (cast.fp and cast.fp.radius) or 22
	local reduced = qualityOf(cast) == "Reduced"
	local burstAt = land + dir * 12 -- Studio r02/r04: the downpour beside the landing, never around the follow camera
	local soft = softField(cast) -- first, so its flush runs after every layer below
	-- Avatar casts: the water gazelle makes the leap ahead of the hand.
	if cast.casterKind ~= "pet" then
		local form = newGazelle(cast)
		local ms, mf = mv.start or (R - 0.35), mv.finish or C
		element(cast, function(t)
			local u = smooth(lin(t, ms, mf))
			local p = from:Lerp(land, u) + UP * (10 * math.sin(math.pi * u))
			local air = ramp(t, ms, ms + 0.08) * (1 - ramp(t, mf - 0.08, mf))
			drawGazelle(form, look(p, dir), { Body = pitch(10 * air), FLU = pitch(70 * air), FRU = pitch(70 * air), HLU = pitch(-70 * air), HRU = pitch(-70 * air) }, shiftScale(t, W + 0.05, E - 0.15, 0.12) * 1.5)
			return t < E
		end)
	end
	-- The cloud over the landing: slate puffs gathering at 18 during the leap (it springs up through them). Niagara
	-- smoke points (shared helper) where the balls stood: one cloud, so one body, no groups.
	local puffs = {}
	local nPuffs = if reduced then 4 else 8
	local puffStyle = { name = "landingCloud", cell = 20 } -- the size classes chose 28 and the cloud hung over the column's white top
	for i = 1, nPuffs do
		if soft then
			table.insert(puffs, { tok = Soft.Lobe(soft, if i % 3 == 0 then ART.grey else ART.cloud, false, nil, puffStyle), off = Vector3.new(math.cos(i * 2.4) * (4 + i % 3 * 2.5), (i % 2) * 1.5, math.sin(i * 2.4) * (4 + i % 3 * 2.5)), d = 5.5 + (i % 3) * 1.5 })
		end
	end
	element(cast, function(t)
		local gather = smooth(lin(t, W, R))
		local empty = lin(t, C, C + 0.6)
		local fade = 1 - lin(t, C + 0.3, E - 0.1)
		for _, pf in puffs do
			if gather > 0.02 and fade > 0 then
				-- Rework r1 (J7): the gathering cloud stays small and faint during the leap and swells dark at the burst,
				-- so the frame with the cloud emptying over the landing wins the held peak; 15 up keeps it in frame.
				-- (Faint = 0.55: a lobe under the helper's 0.45 birth line stops emitting.)
				local burstUp = smooth(lin(t, C - 0.08, C + 0.06))
				local s = gather * (0.6 + 0.55 * burstUp) * (1 - 0.35 * empty)
				Soft.Place(pf.tok, burstAt + UP * (16 + 2 * empty) + pf.off * (1 + 0.4 * empty), pf.d * s * 0.5, fade * (0.55 + 0.45 * burstUp) * (1 - 0.35 * empty)) -- thins as it empties: the white core shows
			end
		end
		return t < E
	end)
	at(cast, W + 0.05, function()
		speciesBurst(cast, "StormCloud", { at = burstAt + UP * 16, size = 30, loopFor = math.max(0.3, C - W), color = { emissive = ART.grey, dark = ART.cloud } }, { "Impact", "SmokeLinger" })
	end)
	-- The downpour column (hero, 15 tall under the cloud): the cloud empties at once on the landing. Rework r1: deep
	-- monsoon-blue water (not cyan) with monsoon-blue rain columns falling round it from the cloud.
	local CH = 15
	local column = mesh(cast, "PillarColumn", ART.deep, Enum.Material.Neon, Vector3.new(10, CH, 10))
	local rainCols = {}
	for i = 1, (if reduced then 2 else 5) do
		-- legacy-29: Neon BeamCylinder light lines (a quarter wider than the 0.9 block: round shading), no outline
		local h = acquire(cast, "BeamCylinder", { material = Enum.Material.Neon, color = if i % 2 == 0 then ART.saturated else ART.deep, transparency = 1, outline = false, size = Vector3.new(1.2, 1, 1.2) })
		if h then
			table.insert(rainCols, { h = h, a = i * (math.pi * 2 / (if reduced then 2 else 5)) + 0.4, r = 6.5 + (i % 2) * 1.5 })
		end
	end
	local core = mesh(cast, "BeamCylinder", ART.core, Enum.Material.Neon, Vector3.new(4, 18, 4))
	local shroud = not reduced and haze(cast, "PillarColumn", Vector3.new(12.5, 18, 12.5)) or nil
	local crown = mesh(cast, "RingWall", ART.saturated, Enum.Material.Neon, Vector3.new(10, 12, 10))
	local rim = mesh(cast, "RingTorus", ART.deep, Enum.Material.Neon, Vector3.new(10, 0.8, 10))
	element(cast, function(t)
		local fall = lin(t, C - 0.1, C)
		local fade = 1 - lin(t, C + 0.35, C + 0.85)
		if t < C - 0.1 or fade <= 0 then
			hide(column)
			hide(core)
			hide(shroud)
			hide(crown)
			hide(rim)
			for _, rc in rainCols do
				hide(rc.h)
			end
			return t < E
		end
		local h = CH * smooth(fall)
		local top = burstAt + UP * CH
		if column then
			column:SetSize(Vector3.new(10, math.max(0.5, h), 10))
			column:PivotTo(CFrame.new(top - UP * h) * CFrame.Angles(0, t * 7, 0))
			column:SetTransparency(1 - 0.7 * fade) -- the white core reads through the water
		end
		for _, rc in rainCols do
			local hh = math.max(0.5, h * (0.85 + 0.15 * math.sin(rc.a * 3 + t * 8)))
			rc.h:SetSize(Vector3.new(1.2, hh, 1.2))
			rc.h:PivotTo(CFrame.new(top + Vector3.new(math.cos(rc.a + t * 0.6), 0, math.sin(rc.a + t * 0.6)) * rc.r - UP * hh)) -- base pivot
			rc.h:SetTransparency(1 - fade)
		end
		if core then
			core:SetSize(Vector3.new(4, math.max(0.5, h + 3), 4))
			core:PivotTo(CFrame.new(top - UP * h))
			core:SetTransparency(1 - fade)
		end
		if shroud then
			shroud:SetSize(Vector3.new(12.5, math.max(0.5, h), 12.5)) -- slate haze behind the water
			shroud:PivotTo(CFrame.new(top - UP * h))
		end
		local spread = outBack(lin(t, C, C + 0.28))
		local d = 8 + (radius * 2 - 10) * spread
		local cd = 7 + 6 * spread
		local ch = 12 * spread * (1 - lin(t, C + 0.35, C + 0.8))
		if t < C then
			hide(crown)
			hide(rim)
		else
			if crown then
				crown:SetSize(Vector3.new(cd, math.max(0.3, ch), cd))
				crown:PivotTo(CFrame.new(burstAt) * CFrame.Angles(0, t * 2, 0))
				crown:SetTransparency(1 - fade)
			end
			if rim then
				rim:SetSize(Vector3.new(cd + 5, 0.8, cd + 5))
				rim:PivotTo(CFrame.new(burstAt + UP * 0.4))
				rim:SetTransparency(1 - fade)
			end
		end
		return t < E
	end)
	rainStreaks(cast, if reduced then 8 else 18, CH, 3, C - 0.1, C + 0.9, Vector3.zero, function(_, i)
		local a = i * 2.39
		return burstAt + Vector3.new(math.cos(a), 0, math.sin(a)) * ((i % 6) * 3)
	end)
	at(cast, C, function()
		sprayFlash(cast, burstAt + UP * 5, 12)
		speciesBurst(cast, "Downpour", { at = burstAt, size = 46, color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "DustColumn" })
		burst(cast, "Impact", "ShockRingGround", { at = burstAt, size = radius * 1.2, color = { emissive = ART.deep, dark = ART.deep } })
	end)
end

-- ── R Crossing squalls: two slanting sheets of rain 22 tall sweep in from opposite sides and cross ─────────────────
M.R = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local parts = partTimes(cast)
	local p2 = parts[2] or { at = C + 0.35 }
	local centre = (parts[1] and parts[1].footprint and parts[1].footprint.origin) or (cast.casterFloor + dir * 18)
	centre = Vector3.new(centre.X, cast.floorY, centre.Z)
	local radius = (parts[1] and parts[1].footprint and parts[1].footprint.radius) or 22
	local reduced = qualityOf(cast) == "Reduced"
	local H = 22
	local soft = softField(cast) -- first, so its flush runs after every layer below
	-- Each sheet: a row of slanting monsoon-blue rain bars (studded water, Neon) along a 40-long line across the
	-- disc, a white spray crest bar along the top, and a slate haze panel behind. Sheet A enters from the left, sheet B
	-- from the right; they are yawed +-30 deg so they cross as an X (never end-on to the camera), meet over the centre
	-- at the contact and pass on to the far sides by the second hit.
	local function sheet(side)
		local yaw = side * 30
		local across = turnFlat(dir, 90 + yaw) -- the sheet's long axis
		local travel = -side * right(dir) -- it sweeps toward the other side
		-- Retrofit (8 Dec): the rain bars are a pouring sheet (shared helper, liquid class): the RainSheet bake born
		-- through a 40 x 22 box that rides the sweep, falling, monsoon blue with its glow pass. The crest is a Neon
		-- BeamCylinder (a third wider than the 0.7 bar: round shading reads dimmer).
		local pour = soft and Soft.Pour(soft, { sheet = "RainSheet", library = SPECIES_LIB, colour = ART.deep, tint = 1.55, glow = ART.saturated,
			cell = if reduced then 32 else 30, life = 0.8, fall = 4, reserve = if reduced then 30 else 60 }) -- a cell under ~30 shrank the bake's rain to dots
		local filled = false
		local crest = mesh(cast, "BeamCylinder", ART.core, Enum.Material.Neon, Vector3.new(0.95, 40, 0.95))
		local panel = not reduced and haze(cast, "GlassPane", Vector3.new(40, H, 1)) or nil
		local function offset(t)
			local u = lin(t, W + (R - W) * 0.3, p2.at + 0.1)
			return (1 - 2 * smooth(u)) * radius * 0.85 -- +0.85r -> 0 at the crossing -> -0.85r
		end
		element(cast, function(t)
			local show = ramp(t, W + (R - W) * 0.3, W + (R - W) * 0.5) * (1 - ramp(t, p2.at + 0.15, p2.at + 0.6))
			local mid = centre - travel * offset(t) -- starts on its own side
			if pour then
				if show <= 0.02 then
					Soft.PourPark(pour)
				else
					-- the sheet's box: 40 along `across`, as tall as the bars stood, slanting 18 deg along the sweep
					local h = H * show
					local rate = (if reduced then 24 else 50) * show
					-- the bake's rain stands up from its floor pivot (about 0.6 of the cell tall), so births fill the lower half
					Soft.PourSet(pour, look(mid + UP * (h * 0.22), across) * CFrame.Angles(0, 0, rad(18 * side)), Vector3.new(1.2, h * 0.44, 40), rate)
					if not filled then
						filled = true
						Soft.PourFill(pour, if reduced then 8 else 16) -- the sheet appears whole
					end
				end
			end
			if crest then
				if show <= 0.02 then
					hide(crest)
				else
					local p = mid + UP * (H * show)
					local along = unitFlat(across)
					crest:SetSize(Vector3.new(0.95, 40, 0.95))
					crest:PivotTo(CFrame.fromMatrix(p - along * 20, along:Cross(UP).Unit, along))
					crest:SetTransparency(0)
				end
			end
			if panel then
				if show <= 0.02 then
					hide(panel)
				else
					panel:SetSize(Vector3.new(40, H * show, 1))
					panel:PivotTo(look(mid + travel * 1.5 + UP * (H * show * 0.5), travel))
					panel:SetTransparency(1 - 0.5 * show)
				end
			end
			return t < E
		end)
		local loops = if reduced then 1 else 2
		for j = 1, loops do
			at(cast, W + (R - W) * 0.32, function()
				speciesBurst(cast, "RainSheet", { at = function()
					return CFrame.new(centre - travel * offset(clockOf(cast)) + across * ((j - 1.5) * 18))
				end, size = 30, loopFor = math.max(0.3, p2.at + 0.4 - clockOf(cast)), color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "SmokeLinger" })
			end)
		end
	end
	sheet(1)
	sheet(-1)
	-- The crossing: a white-hot burst where they meet over the centre, a downpour slam and the ground ring.
	at(cast, C, function()
		sprayFlash(cast, centre + UP * 11, 13)
		speciesBurst(cast, "Downpour", { at = centre, size = 44, color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "DustColumn" })
		burst(cast, "Impact", "ShockRingGround", { at = centre, size = radius * 2, color = { emissive = ART.saturated, dark = ART.deep } })
	end)
	at(cast, p2.at, function()
		burst(cast, "Impact", "DustSkirt", { at = centre, size = radius * 1.8, color = { dark = ART.deep, emissive = ART.deep } })
	end)
end

-- ── Q Season break: the sky splits, the rain curtain, the flood, thirty water gazelles stampede ─────────────────────
M.Q = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local parts = partTimes(cast)
	local curtain = parts[1] or { at = R }
	local herd = parts[2] or { at = R + 0.5, endsAt = R + 1.5 }
	local apex = cast.casterFloor
	local fanR = (herd.footprint and herd.footprint.radius) or 42
	local half = rad(((herd.footprint and herd.footprint.angle) or 160) * 0.5)
	local reduced = qualityOf(cast) == "Reduced"
	local soft = softField(cast) -- first, so its flush runs after every layer below
	local rgt = right(dir)

	-- Sky: the arbiter darkens this client's sky to slate during the split and lets the sun back at the end.
	local piece
	local ok = pcall(function()
		piece = SkySetPiece.Push(KIT_ID)
	end)
	if not ok then
		piece = nil
	end
	cast.sky = piece
	element(cast, function(t)
		if not piece then
			return false
		end
		local storm = smooth(lin(t, W + 0.2, herd.at + 0.45)) * (1 - smooth(lin(t, herd.endsAt or (R + 1.5), E - 0.1))) -- Rework r1: darkest when the wave is mid-fan (held peak)
		local sun = smooth(lin(t, (herd.endsAt or (R + 1.5)) - 0.3, E - 0.2))
		local baseB = piece:Base("Lighting", "Brightness") or 2
		piece:Set({
			Lighting = { Brightness = baseB * (1 - 0.4 * storm) },
			ColorCorrection = { Brightness = 0.04 * sun, Contrast = 0.12 * storm, Saturation = -0.15 * storm,
				TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(226, 232, 246), storm):Lerp(Color3.fromRGB(255, 240, 206), sun * 0.6) },
		})
		if t >= E then
			piece:Pop()
			return false
		end
		return true
	end)

	-- The split line overhead: a white-hot crack 120 long at 48 across the aim, the dry gold sky strip on the far side
	-- (savanna gold panels standing behind the fan), and a slate-black cloud bank rolling over the fan from the line.
	-- Rework r1: the cloud bank, the split and the gold strip sit where the follow camera sees them over the herd:
	-- black cloud 34 up 62-80 ahead, the white split line 27 up at 88, the gold strip 12-26 up at 100 behind the herd.
	local skyY = cast.floorY + 34
	local lineAt = apex + dir * 88
	-- legacy-29: the crack is a white Neon BeamCylinder (a line), the gold strip Neon GlassPanes (light panes)
	local crack = acquire(cast, "BeamCylinder", { material = Enum.Material.Neon, color = ART.core, transparency = 1, outline = false, size = Vector3.new(2.4, 1, 2.4) })
	local strip = {}
	for i = 1, (if reduced then 2 else 4) do
		local h = acquire(cast, "GlassPane", { material = Enum.Material.Neon, color = if i % 2 == 0 then ART.gold else ART.complement, transparency = 1, outline = false, size = Vector3.new(1, 5, 0.6) })
		if h then
			table.insert(strip, { h = h, i = i })
		end
	end
	-- The cloud bank: Niagara smoke points (shared helper) where the balls stood, one body rolling slowly over the fan.
	-- Retrofit: Reduced keeps the Full count now that the clouds cost no own parts (3 balls left the bank in pieces).
	local clouds = {}
	local nc = 10
	local bankStyle = { name = "bank", cell = 56 } -- 84 cells hid the white split line behind the bank
	for i = 1, nc do
		if soft then
			table.insert(clouds, { tok = Soft.Lobe(soft, if i % 4 == 0 then ART.grey else ART.black, false, nil, bankStyle), i = i, x = ((i - 1) % 5 - 2) * 24, z = math.floor((i - 1) / 5) * 12, d = 22 + (i % 3) * 6 })
		end
	end
	element(cast, function(t)
		local split = smooth(lin(t, W + 0.25, W + 0.7))
		local roll = smooth(lin(t, W + 0.5, herd.at + 0.4)) -- Rework r1: the bank is whole when the wave is mid-fan
		local leave = smooth(lin(t, herd.endsAt or (R + 1.5), E - 0.05))
		if crack then
			if split <= 0.02 or leave >= 0.98 then
				hide(crack)
			else
				local len = 150 * split
				crack:SetSize(Vector3.new(2.4, len, 2.4))
				crack:PivotTo(CFrame.fromMatrix(lineAt + UP * 27 - rgt * (len * 0.5), UP, rgt)) -- base pivot, Y along the line
				crack:SetTransparency(leave)
			end
		end
		for _, s in strip do
			if split <= 0.02 then
				hide(s.h)
			else
				local p = apex + dir * (100 + s.i * 3) + UP * (12 + s.i * 3.6)
				local size = Vector3.new(170 * split, 5, 0.6)
				s.h:SetSize(size)
				s.h:PivotTo(look(p, -dir) * CFrame.new(MeshKit.PivotLocal("GlassPane", size)))
				s.h:SetTransparency(0.05)
			end
		end
		for _, c in clouds do
			local shown = roll * (1 - 0.6 * leave)
			if shown > 0.02 then
				-- the bank rolls from the split line back over the fan toward the caster
				local ahead = 80 - c.z - 6 * roll -- the bank rolls from the split line toward the caster
				local p = apex + dir * ahead + rgt * (c.x + 4 * math.sin(t * 0.8 + c.i))
				Soft.Place(c.tok, Vector3.new(p.X, skyY - 3 * (c.i % 3) + 6 * leave, p.Z), c.d * (0.6 + 0.4 * shown) * 0.5, shown)
			end
		end
		return t < E
	end)
	local stormLoops = if reduced then 2 else 4
	for i = 1, stormLoops do
		at(cast, W + 0.5, function()
			speciesBurst(cast, "StormCloud", { at = apex + dir * 70 + rgt * ((i - (stormLoops + 1) / 2) * 30) + UP * 34, size = 60,
				loopFor = math.max(0.5, (herd.endsAt or (R + 1.5)) - clockOf(cast)), color = { emissive = ART.grey, dark = ART.black } }, { "Impact", "SmokeLinger" })
		end)
	end
	at(cast, W + 0.3, function()
		burst(cast, "Energy", "Starburst", { at = lineAt + UP * 27, size = 40, color = { emissive = ART.core } })
	end)

	-- The curtain: rain hits the fan like a curtain at the release (streaks 45 long from the cloud to the floor, plus
	-- the RainSheet bake across the fan).
	rainStreaks(cast, if reduced then 4 else 14, 46, 6, curtain.at - 0.1, herd.endsAt or (R + 1.5), dir * -4, function(_, i)
		local a = -half * 0.85 + (i % 8) / 7 * half * 1.7
		local r = 10 + ((i * 13) % 30)
		return apex + turnFlat(dir, math.deg(a)) * r
	end)
	local sheets = if reduced then 2 else 5
	for i = 1, sheets do
		at(cast, curtain.at, function()
			local a = -half * 0.8 + (i - 1) / math.max(1, sheets - 1) * half * 1.6
			speciesBurst(cast, "RainSheet", { at = apex + turnFlat(dir, math.deg(a)) * 26, size = 50,
				loopFor = math.max(0.5, (herd.endsAt or (R + 1.5)) - curtain.at), color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "SmokeLinger" })
		end)
	end

	-- The flood: the fan floods ankle deep in a second (nine thin deep-blue slices of the F-L lying on the floor, rising
	-- to 0.9, with a white spray lip along their rim).
	local slices = {}
	local ns = if reduced then 4 else 9
	for i = 1, ns do
		-- legacy-29: each slice is a kit GlassPane lying flat (SmoothPlastic after the acquire, so it is the dark flood, not
		-- a mirror; its raised frame reads as the water's edge) and the spray lip a white Neon BeamCylinder
		local p = acquire(cast, "GlassPane", { material = Enum.Material.Neon, color = Color3.fromRGB(24, 42, 76), transparency = 1, outline = false, size = Vector3.new(1, 1, 0.9) })
		if p and p.Part then
			p.Part.Material = Enum.Material.SmoothPlastic
		end
		local lip = not reduced and acquire(cast, "BeamCylinder", { material = Enum.Material.Neon, color = ART.core, transparency = 1, outline = false, size = Vector3.new(0.6, 1, 0.6) }) or nil
		table.insert(slices, { h = p, lip = lip, a = -half + (i - 0.5) / ns * half * 2 })
	end
	local sliceW = 1.8 * fanR * math.tan(half / ns) -- inside the arc (law 10)
	element(cast, function(t)
		local rise = smooth(lin(t, curtain.at + 0.2, curtain.at + 1.0))
		local drain = smooth(lin(t, E - 0.8, E))
		local depth = 0.9 * rise * (1 - drain)
		for _, s in slices do
			local d = turnFlat(dir, math.deg(s.a))
			if depth <= 0.02 then
				hide(s.h)
				hide(s.lip)
			else
				local reach = fanR * (0.3 + 0.66 * rise)
				-- Rework r1 (law 10): each slice starts where its corners sit inside the fan; the side slices narrow.
				local m = math.max(rad(2), half - math.abs(s.a))
				local w = sliceW * reach / fanR
				local r0 = math.min(0.5 * reach, (w * 0.5) / math.tan(m))
				w = math.min(w, 2 * r0 * math.tan(m))
				local len = math.max(0.5, reach - r0)
				if s.h then
					-- pane X across the slice, Y along it (bottom-edge pivot at the inner end), Z up = the flood's depth
					s.h:SetSize(Vector3.new(w, len, depth))
					s.h:PivotTo(CFrame.fromMatrix(apex + d * r0 + UP * (depth * 0.5), right(d), d))
					s.h:SetTransparency(0.25)
				end
				if s.lip then
					s.lip:SetSize(Vector3.new(0.6, w, 0.6))
					s.lip:PivotTo(CFrame.fromMatrix(apex + d * (reach - 0.3) + UP * (depth + 0.1) - right(d) * (w * 0.5), d, right(d)))
					s.lip:SetTransparency(0.1)
				end
			end
		end
		return t < E
	end)

	-- Sun breaks through behind them: five gold shafts slanting from the gold strip onto the fan at the tail.
	local shafts = {}
	for i = 1, (if reduced then 1 else 5) do
		local h = acquire(cast, "BeamCylinder", { material = Enum.Material.Neon, color = ART.gold, transparency = 1, outline = false, size = Vector3.new(4, 1, 4) })
		if h then
			table.insert(shafts, { h = h, i = i })
		end
	end
	-- The herd: thirty water gazelles (Reduced fifteen) form out of the flood and stampede across the fan on the sweep
	-- front, three rows leapfrogging so the wave stands 20 tall. One Model, one slate outline Highlight for the herd.
	local herdModel = Instance.new("Model")
	herdModel.Name = "Herd"
	herdModel.Parent = getFolder()
	cast.models = cast.models or {}
	table.insert(cast.models, herdModel)
	local hl = Instance.new("Highlight")
	hl.FillTransparency = 1
	hl.OutlineColor = ART.core -- Rework r1: the herd's white spray edge
	hl.OutlineTransparency = 0.1
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Adornee = herdModel
	hl.Parent = herdModel
	-- Rework r1 (lead 2 Dec 21:15): the held frame must show gazelles, not a field of white zigzags. Five parts per
	-- gazelle at Full (studded monsoon-blue body, neck-and-head, a white horn spike, deep-blue fore and hind legs), the
	-- herd's white spray edge is its Highlight outline, rows grow from front to back (scale 2.0/2.4/2.8) so the wave
	-- stands ~20 tall over the fan, every gazelle stays airborne (legs >= 3.5 up, never floor art), and a gazelle within
	-- 19 studs of the camera is culled so the nearest never fill the frame. Reduced keeps ten of three parts.
	local extra = if reduced then 0 else 150
	local hs, he = herd.at, herd.endsAt or (herd.at + 1.0) -- the herd's window (the surges, flashes and lead read it too)
	if waterSnap(cast) then

	-- legacy-29 (11 Dec): the herd is thirty (Reduced ten) water copies of the caster's own companion on the same rows,
	-- depths, leaps, stream and camera cull; rows pale to deep blue under the herd's white outline, legs galloping per
	-- frame. Heights 4.8 x the row scale (8.2 / 9.6 / 11). The block herd below stays as the fallback.
	local count = if reduced then 10 else 30
	local ROW_DEPTH = { 33, 39, 45 }
	local ROW_H = { 4.8 * 1.7, 4.8 * 2.0, 4.8 * 2.3 }
	local ROW_TINT = { ART.saturated, Color3.fromRGB(52, 128, 222), Color3.fromRGB(70, 146, 232) } -- the block herd's rows
	local herdW = {}
	for i = 1, count do
		local row = (i - 1) % 3
		local col = math.floor((i - 1) / 3)
		local w = newWater(cast, herdModel, ROW_TINT[row + 1])
		if w then
			table.insert(herdW, { w = w, row = row, x = (if reduced then -38 else -74) + col * 12.5 + row * 4.2, phase = col * 0.9 + row * 1.4 })
			stats.gazelles += 1
		end
	end
	element(cast, function(t)
		local form = smooth(lin(t, hs - 0.1, hs + 0.35)) -- they rise out of the flood; the wave is whole by mid-fan
		local fade = 1 - lin(t, he + 0.25, he + 0.75)
		local cam = Workspace.CurrentCamera
		local camPos = cam and cam.CFrame.Position
		for _, g in herdW do
			local x = g.x + 36 * (t - hs)
			local h = ROW_H[g.row + 1] * (0.6 + 0.4 * form) -- grows from 0.6 as the block herd did
			local leapPh = (t - hs) * 5 + g.phase
			local leap = math.abs(math.sin(leapPh))
			local y = 4.4 + (g.row * 1.5 + leap * 3.5) * form -- airborne: never floor art (law 10)
			local base = apex + dir * ROW_DEPTH[g.row + 1] + rgt * x + UP * y
			local near = camPos and (base + UP * (0.6 * h) - camPos).Magnitude < 19
			if form <= 0.02 or fade <= 0 or near then
				drawWater(g.w, CFrame.identity, nil, 0, 0)
			else
				local stretch = math.sin(leapPh * 2) -- gallop swing: fore reach while the hinds drive back
				local cf = look(base, rgt) * CFrame.Angles(rad(math.cos(leapPh) * 10), 0, 0)
				drawWater(g.w, cf, { ForeL = pitch(42 * stretch), ForeR = pitch(34 * stretch), HindL = pitch(-42 * stretch), HindR = pitch(-34 * stretch), Head = pitch(-8 * stretch), Tail = pitch(20 * leap) }, h, math.min(1, form * 4) * fade)
			end
		end
		return t < E
	end)
	else
	local count = if reduced then 10 else 30
	local ROW_DEPTH = { 33, 39, 45 }
	local ROW_SCALE = { 1.7, 2.0, 2.3 }
	local ROW_COLOR = { ART.saturated, Color3.fromRGB(52, 128, 222), Color3.fromRGB(70, 146, 232) }
	local gazelles = {}
	for i = 1, count do
		local row = (i - 1) % 3
		local col = math.floor((i - 1) / 3)
		local g = {
			body = ownPart(cast, "block", Enum.Material.SmoothPlastic, ROW_COLOR[row + 1], extra),
			head = ownPart(cast, "block", Enum.Material.SmoothPlastic, ROW_COLOR[row + 1], extra),
			horns = not reduced and ownPart(cast, "block", Enum.Material.Neon, ART.core, extra) or nil,
			fore = not reduced and ownPart(cast, "block", Enum.Material.SmoothPlastic, ART.deep, extra) or nil,
			hind = ownPart(cast, "block", Enum.Material.SmoothPlastic, ART.deep, extra),
			row = row,
			x = (if reduced then -38 else -74) + col * 12.5 + row * 4.2, -- Reduced: the ten in one 50-wide wave
			phase = col * 0.9 + row * 1.4,
		}
		for _, key in { "body", "head", "horns", "fore", "hind" } do
			local p = g[key]
			if p then
				p.Parent = herdModel
				if key == "body" or key == "head" then
					p.TopSurface = Enum.SurfaceType.Studs
				end
			end
		end
		if g.body and g.head then
			table.insert(gazelles, g)
			stats.gazelles += 1
		end
	end
	element(cast, function(t)
		local form = smooth(lin(t, hs - 0.1, hs + 0.35)) -- they rise out of the flood; the wave is whole by mid-fan
		local fade = 1 - lin(t, he + 0.25, he + 0.75)
		local cam = Workspace.CurrentCamera
		local camPos = cam and cam.CFrame.Position
		for _, g in gazelles do
			local x = g.x + 36 * (t - hs)
			local depth = ROW_DEPTH[g.row + 1]
			local s = ROW_SCALE[g.row + 1] * (0.6 + 0.4 * form)
			local leapPh = (t - hs) * 5 + g.phase
			local leap = math.abs(math.sin(leapPh))
			local y = 4.4 + (g.row * 1.5 + leap * 3.5) * form -- airborne: never floor art (law 10)
			local base = apex + dir * depth + rgt * x + UP * y
			local near = camPos and (base + UP * (3 * s) - camPos).Magnitude < 19
			if form <= 0.02 or fade <= 0 or near then
				for _, key in { "body", "head", "horns", "fore", "hind" } do
					if g[key] then
						g[key].CFrame = PARK
					end
				end
			else
				local pitchDeg = math.cos(leapPh) * 10
				local cf = look(base, rgt) * CFrame.Angles(rad(pitchDeg), 0, 0)
				local tr = 1 - fade
				g.body.Size = Vector3.new(1.3, 1.35, 3.6) * s
				g.body.CFrame = cf * CFrame.new(0, 2.9 * s, 0)
				g.body.Transparency = tr
				g.head.Size = Vector3.new(0.7, 2.1, 0.85) * s
				g.head.CFrame = cf * CFrame.new(0, 4.1 * s, -1.95 * s) * CFrame.Angles(rad(-28), 0, 0)
				g.head.Transparency = tr
				if g.horns then
					g.horns.Size = Vector3.new(0.28, 1.7, 0.28) * s
					g.horns.CFrame = cf * CFrame.new(0, 5.5 * s, -1.55 * s) * CFrame.Angles(rad(28), 0, 0)
					g.horns.Transparency = tr
				end
				-- legs stretched fore and back in flight, tucked at the top of the leap
				local stretch = math.sin(leapPh * 2) -- gallop swing
				if g.fore then
					g.fore.Size = Vector3.new(0.4, 2.8, 0.4) * s
					g.fore.CFrame = cf * CFrame.new(0, 2.5 * s, -1.4 * s) * CFrame.Angles(rad(-30 * stretch), 0, 0) * CFrame.new(0, -1.25 * s, 0)
					g.fore.Transparency = tr
				end
				if g.hind then
					g.hind.Size = Vector3.new(0.45, 2.9, 0.45) * s
					g.hind.CFrame = cf * CFrame.new(0, 2.5 * s, 1.4 * s) * CFrame.Angles(rad(30 * stretch), 0, 0) * CFrame.new(0, -1.3 * s, 0)
					g.hind.Transparency = tr
				end
			end
		end
		return t < E
	end)
	end
	-- The real one leads: avatar casts send a gold-rimmed water gazelle at the front's head (pet casts: the pet dashes
	-- with the herd under its own performance).
	if cast.casterKind ~= "pet" and not reduced then -- Reduced: no lead form (50-part budget)
		local lead = newGazelle(cast, extra)
		element(cast, function(t)
			local u = lin(t, hs, he)
			-- the real one at the head of the stream: crossing the fan side-on just ahead of the rows' front
			local p = apex + dir * 30 + rgt * (-4 + 34 * u) + UP * (3.5 + 3 * math.abs(math.sin((t - hs) * 5)))
			drawGazelle(lead, look(p, rgt), { Body = pitch(10 * math.sin((t - hs) * 6)) }, shiftScale(t, hs - 0.3, he + 0.3, 0.15) * 2.2)
			return t < E
		end)
	end
	-- The herd's spray: FloodSurge rolls on the front every 0.2 s across the fan (contact layer).
	local surges = if reduced then 3 else 6
	for i = 0, surges - 1 do
		at(cast, hs + i * (he - hs) / surges, function()
			local u = lin(clockOf(cast), hs, he)
			local front = 6 + (fanR - 6) * smooth(u)
			for j = -1, 1 do
				speciesBurst(cast, "FloodSurge", { at = apex + turnFlat(dir, j * 50) * math.max(front, 28) + UP * 4, size = 28, -- Rework r1: under the herd, not over the near frame direction = turnFlat(dir, j * 50),
					color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "RubbleSpray" })
			end
		end)
	end
	-- the herd forms out of the flood in a white spray burst across the fan (the Q's white-hot core at the held peak)
	for j = if reduced then 0 else -1, if reduced then 0 else 1 do
		at(cast, hs - 0.05 + math.abs(j) * 0.08, function()
			sprayFlash(cast, apex + dir * 36 + rgt * (j * 18) + UP * 7, if j == 0 then 22 else 16)
		end)
	end
	element(cast, function(t)
		local sun = smooth(lin(t, he - 0.2, he + 0.4)) * (1 - lin(t, E - 0.4, E))
		for _, s in shafts do
			if sun <= 0.02 then
				hide(s.h)
			else
				local from = apex + dir * 100 + rgt * ((s.i - (#shafts + 1) / 2) * 22) + UP * 26
				local to = apex + dir * 36 + rgt * ((s.i - (#shafts + 1) / 2) * 14)
				s.h:SetSize(Vector3.new(3.4 * sun, (to - from).Magnitude, 3.4 * sun))
				s.h:PivotTo(CFrame.lookAt(from, to) * CFrame.Angles(-math.pi / 2, 0, 0)) -- base pivot at `from`, Y toward `to`
				s.h:SetTransparency(1 - 0.7 * sun)
			end
		end
		return t < E
	end)
end

-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- The hook's cue: each caster's raincloud (slate puffs, falling streaks) trailing it with the op's lag until `to`
-- ════════════════════════════════════════════════════════════════════════════════════════════════
local function cueKey(userId, kind, speciesId)
	return tostring(userId) .. ":" .. tostring(kind) .. ":" .. tostring(speciesId)
end

local function cueParts(cue)
	if cue.parts then
		return cue.parts
	end
	local list = {}
	for i = 1, (if cue.soft then 0 else 5) do -- with the helper the puffs are Niagara smoke (cueSoft), not balls
		local p = Instance.new("Part")
		p.Shape = Enum.PartType.Ball
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Material = Enum.Material.SmoothPlastic
		p.Color = if i % 2 == 0 then ART.grey else ART.cloud
		p.Parent = getFolder()
		table.insert(list, { part = p, i = i, kind = "puff" })
	end
	for i = 1, 6 do
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Material = Enum.Material.Neon
		p.Color = ART.lime
		p.Parent = getFolder()
		table.insert(list, { part = p, i = i, kind = "drop" })
	end
	cue.parts = list
	return list
end

-- The raincloud's soft body: five smoke points on the shared helper, riding the cloud as it trails the caster.
local function cueSoft(cue)
	if cue.soft == nil then
		cue.soft = false
		if Soft and Soft.Ready and Soft.Ready() then
			cue.soft = Soft.New({ castId = "S20cue:" .. cue.key, quality = cue.quality, speciesId = KIT_ID, floorY = cue.floorY })
			local body = Soft.Body(Vector3.zAxis)
			cue.toks = {}
			for i = 1, 5 do
				cue.toks[i] = Soft.Lobe(cue.soft, if i % 2 == 0 then ART.grey else ART.cloud, false, body)
			end
		end
	end
	return cue.soft or nil
end

local function dropCue(key, cue)
	if cue.soft and Soft then
		pcall(Soft.End, cue.soft)
		cue.soft = nil
	end
	for _, e in cue.parts or {} do
		e.part:Destroy()
	end
	cue.parts = nil
	cues[key] = nil
end

local function updateCue(cast, wet)
	if type(wet) ~= "table" or type(wet.cloud) ~= "table" then
		return
	end
	local key = cueKey(cast.userId, cast.casterKind, cast.speciesId)
	local cue = cues[key]
	if not cue then
		cue = { userId = cast.userId, kind = cast.casterKind, speciesId = cast.speciesId, pos = cast.casterFloor, key = key, quality = qualityOf(cast) }
		cues[key] = cue
		stats.clouds += 1
	end
	cue.id = wet.cloud.id
	cue.to = tonumber(wet.cloud.to) or (serverNow() + 8)
	cue.radius = tonumber(wet.cloud.radius) or 11
	cue.lag = tonumber(wet.cloud.lag) or 0.7
	cue.model = cast.model
	cue.floorY = cast.floorY
end

local lastCueStep = os.clock()
local function stepCues()
	local now = serverNow()
	local dt = math.min(0.1, os.clock() - lastCueStep)
	lastCueStep = os.clock()
	for key, cue in cues do
		if now > cue.to then
			dropCue(key, cue)
			continue
		end
		-- The caster's floor point now (avatar root or the pet model), eased with the op's lag (the server's cloud).
		local target
		if cue.kind == "pet" then
			local model = cue.model
			if not model or not model.Parent then
				model = companion(cue.userId, cue.speciesId)
				cue.model = model
			end
			if model then
				local ok, pivot = pcall(model.GetPivot, model)
				target = ok and pivot.Position or nil
			end
		else
			local owner = Players:GetPlayerByUserId(cue.userId)
			local root = owner and owner.Character and owner.Character:FindFirstChild("HumanoidRootPart")
			target = root and root.Position or nil
		end
		if target then
			local floorY = cue.floorY or (target.Y - 3)
			target = Vector3.new(target.X, floorY, target.Z)
			cue.pos = cue.pos:Lerp(target, 1 - math.exp(-dt / math.max(0.05, cue.lag)))
		end
		local fadeOut = math.clamp((cue.to - now) / 1.0, 0, 1)
		local top = cue.pos + UP * 19
		local f = law11Factor(cue.pos, cue.floorY)
		local soft = cueSoft(cue)
		if soft then
			for i, tok in cue.toks do
				local a = i * 1.26 + now * 0.4
				Soft.Place(tok, top + Vector3.new(math.cos(a) * 3, (i % 2) * 0.8, math.sin(a) * 3), (3.6 + (i % 3) * 1.1) * 0.38, 0.8 * fadeOut) -- the old puffs were 30% clear and close-packed
			end
			Soft.Flush(soft, now)
		end
		for _, e in cueParts(cue) do
			if e.kind == "puff" then
				local a = e.i * 1.26 + now * 0.4
				e.part.Size = Vector3.one * (3.6 + (e.i % 3) * 1.1)
				e.part.CFrame = CFrame.new(top + Vector3.new(math.cos(a) * 3, (e.i % 2) * 0.8, math.sin(a) * 3))
				e.part.Transparency = 1 - (1 - 0.3) * fadeOut
			else
				local u = (now * 1.8 + e.i / 6) % 1
				local a = e.i * 1.05
				local p = top + Vector3.new(math.cos(a) * 2.6, -1 - 13 * u, math.sin(a) * 2.6) -- Rework r1: bottom stays 4.2 up (law 10)
				e.part.Size = Vector3.new(0.12, 1.6, 0.12)
				e.part.CFrame = CFrame.new(p)
				-- drops below 4 studs fade through the warning factor (law 11)
				local low = p.Y - (cue.floorY or p.Y) < LAW11_LOW
				e.part.Transparency = 1 - 0.8 * fadeOut * (if low then f else 1)
			end
		end
	end
end

-- A newly wet enemy (CastPulse beat "wet"): a small spray of drips on it.
local function onWetPulse(payload)
	if type(payload.wetIds) ~= "table" then
		return
	end
	for _, id in payload.wetIds do
		local model = findEnemy(id)
		if model then
			local p, ext = enemyTop(model)
			pcall(Flip.Burst, SPECIES_LIB, "SplashCrescent", { at = p + UP * (ext.Y * 0.5), size = 8, speciesId = KIT_ID, color = { emissive = ART.saturated, dark = ART.deep } })
			stats.wetPulses += 1
		end
	end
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
	if cast.soft and Soft then
		pcall(Soft.End, cast.soft)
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
	local wet = type(hook.wet) == "table" and hook.wet or nil
	local cast = {
		id = payload.castId,
		k = k,
		payload = payload,
		slot = k.slot,
		beat = k.beat,
		finisher = k.finisher,
		fp = fp,
		parts = partsInfo,
		wet = wet,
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
	updateCue(cast, wet)
	local script_ = M[cast.slot]
	if script_ then
		local ok, err = pcall(script_, cast)
		if not ok then
			warn("[S20] " .. tostring(cast.slot) .. ": " .. tostring(err))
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
					warn("[S20] event: " .. tostring(err))
				end
			end
			for i = #cast.elements, 1, -1 do
				local ok, alive = pcall(cast.elements[i], t)
				if not ok then
					warn("[S20] element: " .. tostring(alive))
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
	if kind == "CastPulse" and payload.wet and payload.beat == "wet" then
		local k = payload.kit
		if k == KIT_ID or (type(payload.abilityKit) == "table" and payload.abilityKit.kitId == KIT_ID) or payload.wetIds then
			pcall(onWetPulse, payload)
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

local MESHES = { "CrescentThin", "CrescentThick", "WaveCurl", "FunnelTornado", "FunnelBands", "PillarColumn", "BeamCylinder", "RingWall", "RingTorus", "GlassPane" }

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
	-- body belongs to the universal avatar cast clip: S20 writes no avatar joints; its water gazelle springs from the hand.
	RunService:BindToRenderStep("RainlopeCastPose", Enum.RenderPriority.Character.Value + 2, function()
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
			{ SPECIES_LIB, "SplashCrescent" }, { SPECIES_LIB, "Waterspout" }, { SPECIES_LIB, "Downpour" },
			{ SPECIES_LIB, "RainSheet" }, { SPECIES_LIB, "FloodSurge" }, { SPECIES_LIB, "StormCloud" },
			{ "Energy", "Starburst" }, { "Impact", "ImpactFlash" }, { "Impact", "DustSkirt" }, { "Impact", "SkidDust" },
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

local studioOwner = IS_STUDIO and localPlayer and localPlayer:FindFirstChild("RainlopeStudioBridge")
if not studioOwner then
	Species.Start()
	if IS_STUDIO and localPlayer then
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "RainlopeStudioBridge"
		bridge.OnInvoke = function(command, args)
			if command == "debug" then
				return Species.Debug()
			elseif command == "bench" then
				-- Cost of one pet re-pose (the E paw before the shift), averaged over `n` calls on a live S20 pet.
				local model = companion(localPlayer.UserId, KIT_ID)
				if not model then
					return { error = "no S20 companion" }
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
