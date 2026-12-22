--!nonstrict
-- S40 Shifttail species hero layers (pet ability overhaul, Phase 4 batch 4). Loaded by CastDirector's species loader.
-- Template seam: S13 Haildrum (skinned body-plan rig); plumbing from the accepted batch-4 test pet S31 plus L08's
-- Reduced Effects fix. Decisions: D:\Roblox\SuperheroPets\ability\S40\PROGRESS.md ("Decisions").
--
-- Self-starting: listens to EchowingNet.CastFX itself and acts only while ReplicatedStorage.AbilityOverhaul is true
-- and only for casts whose abilityKit.kitId == "S40". The Cast Director draws the shared spectacle stack; this module
-- draws Shifttail's own: the beast forms (cat, ram, kangaroo, crocodile, rhino, hawk, gorilla, wolf, bear, elephant,
-- tyrannosaur and the true mongoose), each an opaque studded-brick construct in jungle green with rust stripes, lime lit
-- edges, white-hot strike points, a dark moss outline and the mongoose's own rust tail; their heroes (claw cuts, horn
-- and kick arches, the crocodile's wake, the rhino's earth bow waves and furrow, the hawk's rakes and feathers, the
-- gorilla's fists and slab heave, the roar ring, craters and tail wake); the species Niagara layers; the pet's own
-- anticipation and recovery (re-posed at RenderPriority Character+2, after PetController and BodyPlanPose); and the hook.
--
-- Pet casts hide the rig on the client (LocalTransparencyModifier, re-applied after PetController each frame; never a
-- rig edit) while a form stands in for it. Avatar casts never hide or pose the avatar: the form springs out ahead of it.
--
-- Hook "Beast forms" (server op `sequence`): abilityKit.hook.sequence = { run, forms, need, armed, fired, strike,
-- footprints }. A cast that carries the fifth strike draws "True form" (the giant mongoose pouncing on the strike's
-- D-S, landing on the part's time); the run shows on the caster's own tail as up to four lime rings, white and
-- spinning when armed (the armed cue).
--
-- Every element runs on CastDirector.Clock(castId) and the server's part times; casts end on the cast clock (G19).
-- Pool geometry is acquired under the castId and quality, so the Director's End frees it. Every species part fades
-- through GroundReaction's warning factor (law 11, S13 per-part pass plus the S30/S39 probe-plan test, G16).
--
-- Niagara: shared /Game/AbilityLib Energy and Impact effects plus four species systems from
-- /Game/AbilityLib/Species/S40 (NS_ShiftBurst, NS_PloughSpray for E, NS_RoarBlast and NS_StompCrater for Q), registered
-- by the generated Vfx/S40ShifttailNiagara module as library "Shifttail" once baked.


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

-- The generated species library (absent until the first bake is uploaded; every species burst is pcall-guarded and
-- the shared layers carry the move meanwhile).
do
	local vfx = Shared:FindFirstChild("Vfx")
	local generated = vfx and vfx:FindFirstChild("S40ShifttailNiagara")
	if generated then
		-- The generated module only returns its entries; register them as AbilityLibrary.Shifttail (S05 pattern).
		-- Studio phase 2 Dec, gate run 1: without this every species burst fell back to the shared stand-ins.
		local ok, entries = pcall(require, generated)
		if ok and type(entries) == "table" and next(entries) ~= nil then
			Library.Shifttail = Library.Shifttail or entries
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

local KIT_ID = "S40"
-- Species art palette (Decisions): warm white-hot core, jungle green bodies, dark moss shadow (never near-black), rust
-- stripes and the mongoose's own tail, Tier 3 lime lit edges.
local ART = {
	core = Color3.fromRGB(255, 246, 214),
	saturated = Color3.fromRGB(46, 168, 72),
	dark = Color3.fromRGB(28, 52, 30),
	complement = Color3.fromRGB(196, 84, 38),
	lime = Color3.fromRGB(170, 236, 90),
	grey = Color3.fromRGB(150, 142, 128),
	deep = Color3.fromRGB(30, 112, 50),
}
local SPECIES_LIB = "Shifttail"
local UP = Vector3.yAxis
local rad = math.rad
local clamp = math.clamp
local localPlayer = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local ENEMY_TAG = "BatEnemy"

local Species = {}

-- ── State ────────────────────────────────────────────────────────────────────────────────────────
local casts = {} -- castId -> cast
local cues = {} -- caster key -> armed cue { userId, kind, speciesId, forms, armed, untilAt, parts }
local folder
local partFree = {}
local stats = {
	casts = 0, active = 0, peakOwnParts = 0, ownParts = 0, poseMicros = 0, poseFrames = 0, poseMaxMicros = 0,
	law11Faded = 0, forms = 0, strikes = 0, armedCues = 0, hiddenFrames = 0,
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
	local f = 1
	if bottomOf(part) < floorY + LAW11_LOW then
		local cf, sz = part.CFrame, part.Size * 0.5
		f = law11Factor(part.Position, floorY)
		if f >= 1 then
			for _, c in { Vector3.new(sz.X, 0, sz.Z), Vector3.new(-sz.X, 0, sz.Z), Vector3.new(sz.X, 0, -sz.Z), Vector3.new(-sz.X, 0, -sz.Z) } do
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
	folder = Workspace:FindFirstChild("ShifttailFx")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "ShifttailFx"
		folder.Parent = Workspace
	end
	return folder
end

local PARK = CFrame.new(0, -4096, 0)
-- ── Kit stand-ins (soft-hero retrofit G08, 10 Dec; from the G05 L03 stand-in) ───────────────────────────────────
-- own(..., kit) returns a stand-in with the Part fields the moves write (Size, CFrame, Transparency, Color, Material,
-- Reflectance) and read (Position), forwarded to a pooled kit mesh fitted to the same box. No call site's motion
-- changes. Without the pool or MeshKit the old plain Part is used.
--   beam    BeamCylinder along the box's long axis, a third wider (Neon glow bars; Metal rods keep their material)
--   disc    RimDisc for a Cylinder part's disc (thickness on the part's X)    plate  RimDisc for a flat Block (Y thick)
--   pane    GlassPane, the box's thinnest axis its thickness                  sphere SphereShell at the box's smallest axis
--   spike   SpikeSingle along the long axis                                   shard  Shard along the long axis
--   slab    SlabTorn   menhir Menhir   boulder BoulderAngular   round BoulderRound   cairn CairnSlab
-- own(..., "tex:<Name>") keeps the Block and lays an F4 tiling texture on its six faces (tinted with the part colour,
-- fading with the part); such parts are destroyed at release, never pooled.
local KIT_MESH = { beam = "BeamCylinder", disc = "RimDisc", plate = "RimDisc", pane = "GlassPane", sphere = "SphereShell",
	spike = "SpikeSingle", shard = "Shard", slab = "SlabTorn", menhir = "Menhir", boulder = "BoulderAngular",
	round = "BoulderRound", cairn = "CairnSlab" }
local KIT_FIELDS = { Size = true, CFrame = true, Transparency = true, Color = true, Material = true, Reflectance = true }
local KIT_TEX = { StudTile = { "rbxassetid://87617840836162", 4 }, RivetedSteel = { "rbxassetid://126628384904380", 8 },
	GoldLeaf = { "rbxassetid://113186699228128", 4 }, Paper = { "rbxassetid://121418545718476", 6 } }
local TEX_FACES = { Enum.NormalId.Top, Enum.NormalId.Bottom, Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right }

local Stand = {}

local function isStand(p)
	return type(p) == "table" and getmetatable(p) == Stand
end

local function longY(cf, size)
	if size.Y >= size.X and size.Y >= size.Z then
		return cf, size
	elseif size.X >= size.Z then
		return cf * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(size.Y, size.X, size.Z)
	end
	return cf * CFrame.Angles(math.pi / 2, 0, 0), Vector3.new(size.X, size.Z, size.Y)
end

local function thinZ(cf, size)
	if size.Z <= size.X and size.Z <= size.Y then
		return cf, size
	elseif size.Y <= size.X then
		return cf * CFrame.Angles(math.pi / 2, 0, 0), Vector3.new(size.X, size.Z, size.Y)
	end
	return cf * CFrame.Angles(0, math.pi / 2, 0), Vector3.new(size.Z, size.Y, size.X)
end

local function standApply(self)
	local d = rawget(self, "_d")
	local cf, size, t = d.CFrame, d.Size, d.Transparency
	local h = d.h
	if h.released then
		return
	end
	if t >= 0.995 or cf == PARK then
		h:SetTransparency(1)
		return
	end
	local kit = d.kit
	local name = KIT_MESH[kit]
	local mcf, msize = cf, size
	if kit == "beam" then
		mcf, msize = longY(cf, size)
		local w = math.max(msize.X, msize.Z) * 1.33
		msize = Vector3.new(w, msize.Y, w)
	elseif kit == "spike" or kit == "shard" then
		mcf, msize = longY(cf, size)
	elseif kit == "disc" then
		mcf = cf * CFrame.Angles(0, 0, -math.pi / 2)
		msize = Vector3.new(size.Y, size.X, size.Z)
	elseif kit == "pane" then
		mcf, msize = thinZ(cf, size)
		msize = Vector3.new(msize.X, msize.Y, math.max(0.3, msize.Z))
	elseif kit == "sphere" then
		local m = math.min(size.X, size.Y, size.Z)
		msize = Vector3.new(m, m, m)
	elseif kit == "menhir" then
		msize = Vector3.new(size.X * 1.35, size.Y, size.Z)
	elseif kit == "slab" then
		msize = Vector3.new(size.X * 1.12, size.Y * 1.06, size.Z)
	end
	h:SetSize(msize)
	h:PivotTo(mcf * CFrame.new(MeshKit.PivotLocal(name, msize)))
	h:SetTransparency(t)
end

Stand.__index = function(self, k)
	local d = rawget(self, "_d")
	if k == "Position" then
		return d.CFrame.Position
	elseif KIT_FIELDS[k] then
		return d[k]
	end
	return Stand[k]
end

Stand.__newindex = function(self, k, v)
	local d = rawget(self, "_d")
	if not KIT_FIELDS[k] or d[k] == v then
		return
	end
	d[k] = v
	local h = d.h
	if k == "Color" then
		if not h.released then
			h.Part.Color = v
		end
		return
	elseif k == "Material" then
		if not h.released then
			h.Part.Material = v
		end
		return
	elseif k == "Reflectance" then
		if not h.released then
			h.Part.Reflectance = v
		end
		return
	end
	standApply(self)
end

function Stand.Destroy(self)
	local d = rawget(self, "_d")
	for _, kid in d.kids or {} do
		kid:Destroy()
	end
	d.kids = nil
	if d.h and not d.h.released then
		pcall(function()
			d.h:Release()
		end)
	end
end

function Stand.GetAttribute()
	return nil
end

-- The pooled mesh part, for attachments and trails; they are destroyed with the stand-in.
function Stand.Adopt(self, inst)
	local d = rawget(self, "_d")
	d.kids = d.kids or {}
	table.insert(d.kids, inst)
	inst.Parent = d.h.Part
end

-- A stand-in for pool owner `castId`, nil when it cannot be made.
local function kitOwn(castId, quality, kit, color, material, lifetime)
	local name = KIT_MESH[kit]
	local entry = name and MeshKit and MeshKit.Get(name)
	if not (entry and Pool) then
		return nil
	end
	local energy = entry.kind == "energy"
	local ok, h = pcall(Pool.Acquire, name, {
		castId = castId,
		quality = quality,
		lifetime = lifetime or 120, -- a leak guard only: casts release on their own clocks
		cframe = PARK,
		color = color,
		material = if energy then Enum.Material.Neon else Enum.Material.SmoothPlastic,
		outline = false,
		transparency = 1,
	})
	if not ok or not h then
		stats.meshDenied += 1
		return nil
	end
	local d = { kit = kit, h = h, Size = Vector3.one, CFrame = PARK, Transparency = 1, Color = color, Material = material, Reflectance = 0 }
	if material then
		h.Part.Material = material
	end
	if color then
		h.Part.Color = color
	end
	h:SetTransparency(1)
	return setmetatable({ _d = d }, Stand)
end

-- Lay an F4 tiling texture on a Block's faces; the textures follow the part's Transparency (faster, since the front
-- and back faces stack: S38) and its Color.
local function texture(p, name)
	local spec = KIT_TEX[name]
	if not spec then
		return
	end
	local list = {}
	for _, face in TEX_FACES do
		local tx = Instance.new("Texture")
		tx.Name = "G08Tex"
		tx.Texture = spec[1]
		tx.Face = face
		tx.StudsPerTileU, tx.StudsPerTileV = spec[2], spec[2]
		tx.Color3 = p.Color
		tx.Transparency = p.Transparency
		tx.Parent = p
		table.insert(list, tx)
	end
	local function sync()
		local t = p.Transparency
		local want = 1 - (1 - t) ^ 2
		for _, tx in list do
			tx.Transparency = want
		end
	end
	p:GetPropertyChangedSignal("Transparency"):Connect(sync)
	p:GetPropertyChangedSignal("Color"):Connect(function()
		for _, tx in list do
			tx.Color3 = p.Color
		end
	end)
	sync()
end

local SHAPES = { disc = Enum.PartType.Cylinder, cyl = Enum.PartType.Cylinder, ball = Enum.PartType.Ball, block = Enum.PartType.Block, wedge = Enum.PartType.Wedge }

local function ownPart(cast, shape, material, color, extra, kit)
	-- Own parts per cast (beast-form segments are own parts; one form alive at a time): 90 Full, 60 Reduced.
	local cap = (if qualityOf(cast) == "Reduced" then 60 else 90) + (extra or 0)
	if cast.ownCount >= cap then
		return nil
	end
	-- Soft-hero retrofit (G08): a `kit` part is a pooled kit mesh stand-in (the plain Part when the pool refuses).
	local standIn = kit and kitOwn(cast.id, qualityOf(cast), kit, color or Color3.new(1, 1, 1), material or Enum.Material.Neon)
	if standIn then
		standIn.Transparency = 0
		cast.ownCount += 1
		stats.ownParts += 1
		stats.peakOwnParts = math.max(stats.peakOwnParts, stats.ownParts)
		table.insert(cast.own, standIn)
		return standIn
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
		if isStand(part) or part:GetAttribute("Shape") == "silhouette" then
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


-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Cast performance (ShifttailRig, quadruped_jointed; skinned body-plan seam from S13)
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

-- Pet performance on the rig: deltas per channel at cast time t (only while the rig is visible).
local function performPet(cast, t)
	local info = cast.info
	local W, E = info.windupAt, info.tailUntil
	local inAt = cast.hideFrom or W
	local backAt = cast.hideTo or E
	local out = {}
	if t < W or t > E then
		return out
	end
	local slot = cast.slot
	if t < inAt + 0.04 then
		-- Anticipation, led by the tail (the profile's lead joint): it cocks, the spine coils or rears.
		local a = ramp(t, W, inAt)
		if slot == "Q" then
			out.Body = CFrame.new(0, 0.5 * a, 0.2 * a) * pitch(40 * a)
			out.Head = pitch(16 * a)
			out.ForeL, out.ForeR = pitch(30 * a), pitch(30 * a)
			out.Tail = ang(-30 * a, 0, 0)
		elseif slot == "E" then
			local paw = math.sin((t - W) * 30) * a
			out.Body = CFrame.new(0, -0.2 * a, 0) * pitch(-8 * a)
			out.Head = pitch(-18 * a)
			out.ForeL = pitch(25 * paw)
			out.Tail = ang(12 * a, 0, 0)
		elseif slot == "F" then
			out.Body = CFrame.new(0, -0.3 * a, 0) * pitch(10 * a)
			out.HindL, out.HindR = pitch(-25 * a), pitch(-25 * a)
			out.Head = pitch(14 * a)
			out.Tail = ang(-20 * a, 0, 0)
		elseif slot == "R" then
			out.Body = CFrame.new(0, 0.3 * a, 0) * pitch(28 * a)
			out.ForeL, out.ForeR = pitch(45 * a), pitch(45 * a)
			out.Tail = ang(10 * a, 0, 0)
		else
			out.Body = CFrame.new(0, -0.15 * a, 0) * ang(0, 14 * a, 0)
			out.Tail = ang(-12 * a, 30 * a, 0)
			out.Head = pitch(-6 * a)
		end
	elseif t > backAt then
		-- The shake after it turns back into the mongoose.
		local k = 1 - ramp(t, backAt, backAt + 0.35)
		local shake = math.sin((t - backAt) * 38) * k
		out.Body = ang(0, 0, 8 * shake)
		out.Head = ang(0, 12 * shake, 0)
		out.Tail = ang(0, -20 * shake, 0)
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

-- The mongoose's own tail, kept by every form: three bushy links from `parent` at `at`, `len` long, rest pitch `up`.
local function mongooseTail(list, parent, from, len, thick, up)
	local l = len / 3
	seg(list, "TailA", parent, from.X, from.Y, from.Z, 0, 0, l * 0.5, thick, thick, l * 1.05, "block", "tail", up, 0, 0)
	seg(list, "TailA2", "TailA", 0, 0, l * 0.62, 0, 0, 0, thick * 1.08, thick * 1.08, l * 0.16, "block", "tail2")
	seg(list, "TailB", "TailA", 0, 0, l, 0, 0, l * 0.5, thick * 0.9, thick * 0.9, l * 1.05, "block", "tail", -8, 0, 0)
	seg(list, "TailB2", "TailB", 0, 0, l * 0.55, 0, 0, 0, thick * 0.98, thick * 0.98, l * 0.16, "block", "tail2")
	seg(list, "TailC", "TailB", 0, 0, l, 0, 0, l * 0.45, thick * 0.75, thick * 0.75, l * 0.95, "block", "tail2", -8, 0, 0)
	seg(list, "TailTip", "TailC", 0, 0, l * 0.9, 0, 0, l * 0.1, thick * 0.5, thick * 0.5, l * 0.3, "block", "hot")
end

-- A four-legged form. p: len, legU, legL, bodyH, w, neck, neckUp, head = Vector3, snout, legW, tail, tailT, tailUp,
-- stripes (count), ears ("point" | "round" | nil), body/head roles.
local function quadruped(p)
	local list = {}
	local legLen = p.legU + p.legL
	local y0 = legLen + p.bodyH * 0.5
	local bodyRole = p.role or "body"
	seg(list, "Body", nil, 0, y0, 0, 0, 0, 0, p.w, p.bodyH, p.len, "block", bodyRole)
	for i = 1, p.stripes or 3 do
		local z = -p.len * 0.3 + (i - 1) * (p.len * 0.6 / math.max(1, (p.stripes or 3) - 1))
		seg(list, "Stripe" .. i, "Body", 0, 0, z, 0, 0, 0, p.w * 1.04, p.bodyH * 1.04, p.len * 0.07, "block", p.stripeRole or "stripe")
	end
	seg(list, "Ridge", "Body", 0, p.bodyH * 0.5, 0, 0, 0.04 * p.bodyH, 0, p.w * 0.22, p.bodyH * 0.08, p.len * 0.86, "block", "edge")
	seg(list, "Belly", "Body", 0, -p.bodyH * 0.42, 0, 0, 0, 0, p.w * 0.8, p.bodyH * 0.2, p.len * 0.8, "block", "deep")
	seg(list, "Neck", "Body", 0, p.bodyH * 0.18, -p.len * 0.5, 0, 0, -p.neck * 0.5, p.w * 0.55, p.bodyH * 0.62, p.neck, "block", bodyRole, p.neckUp or 25, 0, 0)
	local h = p.head
	seg(list, "Head", "Neck", 0, 0, -p.neck, 0, h.Y * 0.1, -h.Z * 0.45, h.X, h.Y, h.Z, "block", p.headRole or bodyRole, -(p.neckUp or 25) * 0.8, 0, 0)
	seg(list, "Snout", "Head", 0, -h.Y * 0.15, -h.Z * 0.85, 0, 0, -p.snout * 0.5, h.X * 0.62, h.Y * 0.55, p.snout, "block", p.headRole or bodyRole)
	seg(list, "Nose", "Snout", 0, h.Y * 0.08, -p.snout, 0, 0, 0, h.X * 0.3, h.Y * 0.22, h.X * 0.2, "block", "deep")
	seg(list, "EyeL", "Head", -h.X * 0.5, h.Y * 0.2, -h.Z * 0.62, 0, 0, 0, h.X * 0.16, h.X * 0.16, h.X * 0.16, "ball", "eye")
	seg(list, "EyeR", "Head", h.X * 0.5, h.Y * 0.2, -h.Z * 0.62, 0, 0, 0, h.X * 0.16, h.X * 0.16, h.X * 0.16, "ball", "eye")
	if p.ears == "point" then
		seg(list, "EarL", "Head", -h.X * 0.32, h.Y * 0.5, -h.Z * 0.3, 0, h.Y * 0.22, 0, h.X * 0.22, h.Y * 0.45, h.Z * 0.18, "wedge", bodyRole, 0, 180, 0)
		seg(list, "EarR", "Head", h.X * 0.32, h.Y * 0.5, -h.Z * 0.3, 0, h.Y * 0.22, 0, h.X * 0.22, h.Y * 0.45, h.Z * 0.18, "wedge", bodyRole, 0, 180, 0)
	elseif p.ears == "round" then
		seg(list, "EarL", "Head", -h.X * 0.38, h.Y * 0.5, -h.Z * 0.25, 0, 0, 0, h.X * 0.3, h.X * 0.3, h.X * 0.14, "ball", bodyRole)
		seg(list, "EarR", "Head", h.X * 0.38, h.Y * 0.5, -h.Z * 0.25, 0, 0, 0, h.X * 0.3, h.X * 0.3, h.X * 0.14, "ball", bodyRole)
	end
	local lw = p.legW
	for _, leg in { { "FL", -1, -1 }, { "FR", 1, -1 }, { "HL", -1, 1 }, { "HR", 1, 1 } } do
		local n, sx, sz = leg[1], leg[2], leg[3]
		seg(list, n .. "U", "Body", sx * p.w * 0.34, -p.bodyH * 0.3, sz * p.len * 0.36, 0, -p.legU * 0.5, 0, lw, p.legU + p.bodyH * 0.2, lw * 1.1, "block", bodyRole)
		seg(list, n .. "L", n .. "U", 0, -p.legU, 0, 0, -p.legL * 0.5, 0, lw * 0.82, p.legL, lw * 0.95, "block", "deep")
		if p.claws and sz < 0 then
			seg(list, n .. "Claw", n .. "L", 0, -p.legL, -lw * 0.3, 0, 0, -lw * 0.25, lw * 0.9, lw * 0.25, lw * 0.6, "wedge", "hot")
		end
	end
	mongooseTail(list, "Body", Vector3.new(0, p.bodyH * 0.25, p.len * 0.5), p.tail or p.len * 0.8, p.tailT or p.w * 0.45, p.tailUp or -20)
	return list
end

local function addTo(list, extra)
	for _, s in extra do
		table.insert(list, s)
	end
	return list
end

do
	-- Cat (panther): 4.6 at the shoulder line, 8 when it rears to swipe. Claws white-hot.
	local cat = quadruped({ len = 6, legU = 1.4, legL = 1.1, bodyH = 1.7, w = 1.6, neck = 1.0, neckUp = 25, head = Vector3.new(1.5, 1.3, 1.4), snout = 0.55, legW = 0.6, ears = "point", claws = true, tail = 5.5, tailT = 0.6, tailUp = -30 })
	FORMS.cat = { segs = cat, height = 4.6 }

	-- Ram: wooly body, curled rust-ivory horns with white-hot faces; about 8 with the horns.
	local ram = quadruped({ len = 5.4, legU = 1.4, legL = 1.2, bodyH = 2.6, w = 2.5, neck = 1.0, neckUp = 20, head = Vector3.new(1.6, 1.5, 1.8), snout = 0.8, legW = 0.75, tail = 4.5, tailT = 0.7, tailUp = -10 })
	addTo(ram, {})
	for _, side in { { "L", -1 }, { "R", 1 } } do
		local n, s = side[1], side[2]
		seg(ram, "Horn" .. n .. "1", "Head", s * 0.85, 0.55, -0.4, 0, 0.45, 0.1, 0.65, 1.0, 0.7, "block", "horn", -20, 0, s * -35)
		seg(ram, "Horn" .. n .. "2", "Horn" .. n .. "1", 0, 0.9, 0.2, 0, 0, 0.5, 0.6, 0.6, 1.1, "block", "horn", 60, 0, 0)
		seg(ram, "Horn" .. n .. "3", "Horn" .. n .. "2", 0, -0.1, 1.0, 0, -0.45, 0, 0.55, 1.0, 0.55, "block", "horn", 70, 0, 0)
		seg(ram, "Horn" .. n .. "Face", "Horn" .. n .. "3", 0, -0.95, 0, 0, 0, -0.32, 0.5, 0.5, 0.12, "block", "hot")
	end
	FORMS.ram = { segs = ram, height = 6.5 }

	-- Wolf: Q first shift, 8 tall.
	local wolf = quadruped({ len = 6.6, legU = 1.8, legL = 1.5, bodyH = 2.1, w = 1.8, neck = 1.6, neckUp = 35, head = Vector3.new(1.5, 1.4, 1.6), snout = 1.3, legW = 0.65, ears = "point", tail = 5.0, tailT = 0.7, tailUp = -15 })
	seg(wolf, "Fang", "Snout", 0, -0.45, -1.1, 0, 0, 0, 0.7, 0.25, 0.2, "block", "hot")
	FORMS.wolf = { segs = wolf, height = 7.6 }

	-- Bear: Q second shift, 14 when it rears.
	local bear = quadruped({ len = 9, legU = 2.0, legL = 1.8, bodyH = 4.2, w = 4.0, neck = 1.2, neckUp = 15, head = Vector3.new(2.8, 2.5, 2.6), snout = 1.2, legW = 1.4, ears = "round", claws = true, tail = 6, tailT = 1.0, tailUp = -5, stripes = 4 })
	seg(bear, "Hump", "Body", 0, 2.0, -2.6, 0, 0, 0, 3.0, 1.8, 3.0, "ball", "body")
	FORMS.bear = { segs = bear, height = 8.4 }

	-- Elephant: Q third shift, 24 tall with the trunk raised. Tusks white-hot, ears wide.
	local el = quadruped({ len = 14, legU = 5.0, legL = 4.0, bodyH = 8, w = 7.0, neck = 1.5, neckUp = 8, head = Vector3.new(5.2, 5.0, 4.4), snout = 0.6, legW = 2.6, tail = 9, tailT = 1.4, tailUp = 10, stripes = 4 })
	for _, side in { { "L", -1 }, { "R", 1 } } do
		local n, s = side[1], side[2]
		seg(el, "Ear" .. n, "Head", s * 2.6, 0.6, -1.2, s * 2.6, -0.5, 0, 5.2, 5.6, 0.5, "block", "body", 0, s * -25, 0)
		seg(el, "EarRim" .. n, "Ear" .. n, s * 5.2, 0, 0, 0, -0.5, 0, 0.35, 5.6, 0.6, "block", "edge")
		seg(el, "Tusk" .. n, "Head", s * 1.3, -1.6, -3.6, 0, -0.2, -1.2, 0.6, 0.6, 2.8, "block", "hot", -25, 0, 0)
	end
	seg(el, "Trunk1", "Head", 0, -0.8, -4.2, 0, -1.4, 0, 1.6, 3.0, 1.6, "block", "body", 15, 0, 0)
	seg(el, "Trunk2", "Trunk1", 0, -2.8, 0, 0, -1.3, 0, 1.3, 2.8, 1.3, "block", "body", 15, 0, 0)
	seg(el, "Trunk3", "Trunk2", 0, -2.6, 0, 0, -1.1, 0, 1.0, 2.4, 1.0, "block", "stripe", 15, 0, 0)
	FORMS.elephant = { segs = el, height = 19 }

	-- Rhino: E, 16 tall mid-stride with the horn. Horn white-hot at the tip.
	local rh = quadruped({ len = 13, legU = 3.2, legL = 2.6, bodyH = 7.2, w = 6.4, neck = 1.4, neckUp = -5, head = Vector3.new(3.6, 3.6, 4.6), snout = 2.4, legW = 2.2, ears = "point", tail = 8, tailT = 1.3, tailUp = 0, stripes = 4 })
	seg(rh, "Shoulder", "Body", 0, 3.0, -3.2, 0, 0, 0, 5.0, 2.8, 4.0, "ball", "body")
	seg(rh, "Horn", "Snout", 0, 1.1, -1.8, 0, 1.6, 0, 1.4, 3.4, 1.6, "wedge", "horn", -18, 180, 0)
	seg(rh, "HornTip", "Horn", 0, 3.2, 0.3, 0, 0, 0, 0.7, 1.0, 0.8, "wedge", "hot", 0, 180, 0)
	seg(rh, "Horn2", "Head", 0, 1.9, -1.2, 0, 0.7, 0, 1.0, 1.6, 1.2, "wedge", "horn", -10, 180, 0)
	FORMS.rhino = { segs = rh, height = 15.6 }

	-- The true mongoose (fifth strike and the Q's last footprint): grizzled grey and rust, about 3.2 tall at scale 1.
	local mg = quadruped({ len = 4.4, legU = 0.7, legL = 0.6, bodyH = 1.2, w = 1.1, neck = 0.9, neckUp = 30, head = Vector3.new(0.95, 0.8, 0.9), snout = 0.75, legW = 0.38, ears = "round", tail = 4.4, tailT = 0.55, tailUp = -25, stripes = 3, role = "mon", headRole = "mon", stripeRole = "mon2" })
	seg(mg, "Fangs", "Snout", 0, -0.32, -0.6, 0, 0, 0, 0.5, 0.22, 0.14, "block", "hot")
	FORMS.mongoose = { segs = mg, height = 3.2 }

	-- Crocodile: M1 finisher, 14 long with the mongoose tail; teeth white-hot, lime back scutes.
	local cr = quadruped({ len = 5.5, legU = 0.55, legL = 0.45, bodyH = 1.3, w = 2.2, neck = 0.4, neckUp = 0, head = Vector3.new(1.4, 0.9, 1.4), snout = 2.6, legW = 0.55, tail = 6.2, tailT = 0.95, tailUp = 0, stripes = 4 })
	for i = 1, 4 do
		seg(cr, "Scute" .. i, "Body", 0, 0.72, -2.0 + (i - 1) * 1.3, 0, 0.2, 0, 1.2, 0.45, 0.7, "wedge", "edge")
	end
	seg(cr, "TeethL", "Snout", -0.42, -0.25, -1.3, 0, 0, 0, 0.12, 0.25, 2.2, "block", "hot")
	seg(cr, "TeethR", "Snout", 0.42, -0.25, -1.3, 0, 0, 0, 0.12, 0.25, 2.2, "block", "hot")
	FORMS.croc = { segs = cr, height = 2.4 }

	-- Kangaroo: M1 beat 3, 9 tall, upright on big hind legs, leaning on its (mongoose) tail.
	local kg = {}
	seg(kg, "Body", nil, 0, 4.2, 0.4, 0, 1.4, 0, 2.2, 3.6, 2.0, "block", "body", -20, 0, 0)
	seg(kg, "Stripe1", "Body", 0, 0.6, 0, 0, 0, 0, 2.3, 0.3, 2.1, "block", "stripe")
	seg(kg, "Stripe2", "Body", 0, 1.8, 0, 0, 0, 0, 2.3, 0.3, 2.1, "block", "stripe")
	seg(kg, "Ridge", "Body", 0, 1.4, 1.0, 0, 0, 0.05, 0.4, 3.0, 0.2, "block", "edge")
	seg(kg, "Belly", "Body", 0, 1.2, -1.0, 0, 0, -0.05, 1.5, 2.6, 0.2, "block", "deep")
	seg(kg, "Head", "Body", 0, 3.4, -0.2, 0, 0.5, -0.4, 1.2, 1.2, 1.5, "block", "body", 20, 0, 0)
	seg(kg, "Snout", "Head", 0, 0.2, -1.1, 0, 0, -0.4, 0.8, 0.7, 0.9, "block", "body")
	seg(kg, "EyeL", "Head", -0.6, 0.75, -0.75, 0, 0, 0, 0.22, 0.22, 0.22, "ball", "eye")
	seg(kg, "EyeR", "Head", 0.6, 0.75, -0.75, 0, 0, 0, 0.22, 0.22, 0.22, "ball", "eye")
	seg(kg, "EarL", "Head", -0.4, 1.0, -0.1, 0, 0.8, 0, 0.35, 1.7, 0.4, "block", "body", 0, 0, 15)
	seg(kg, "EarR", "Head", 0.4, 1.0, -0.1, 0, 0.8, 0, 0.35, 1.7, 0.4, "block", "body", 0, 0, -15)
	seg(kg, "ArmL", "Body", -1.1, 2.4, -0.8, 0, -0.7, 0, 0.45, 1.6, 0.45, "block", "deep", -30, 0, 0)
	seg(kg, "ArmR", "Body", 1.1, 2.4, -0.8, 0, -0.7, 0, 0.45, 1.6, 0.45, "block", "deep", -30, 0, 0)
	for _, side in { { "L", -1 }, { "R", 1 } } do
		local n, s = side[1], side[2]
		seg(kg, "Thigh" .. n, "Body", s * 1.0, 0.3, 0, 0, -1.0, -0.3, 1.1, 2.4, 1.6, "block", "body", 40, 0, 0)
		seg(kg, "Shin" .. n, "Thigh" .. n, 0, -2.1, -0.4, 0, -1.0, 0, 0.6, 2.2, 0.6, "block", "deep", -80, 0, 0)
		seg(kg, "Foot" .. n, "Shin" .. n, 0, -2.1, 0, 0, -0.15, -1.0, 0.7, 0.35, 2.6, "block", "deep", 40, 0, 0)
		seg(kg, "Toe" .. n, "Foot" .. n, 0, -0.15, -2.3, 0, 0, 0, 0.75, 0.3, 0.45, "block", "hot")
	end
	mongooseTail(kg, "Body", Vector3.new(0, 0, 0.9), 6.0, 1.0, 50)
	FORMS.kangaroo = { segs = kg, height = 8.6 }

	-- Hawk: F, 22 wingspan; white-hot beak and talons, lime leading edges.
	local hk = {}
	seg(hk, "Body", nil, 0, 3, 0, 0, 0, 0, 1.8, 1.6, 4.4, "block", "body")
	seg(hk, "Stripe1", "Body", 0, 0, -0.6, 0, 0, 0, 1.9, 1.7, 0.3, "block", "stripe")
	seg(hk, "Stripe2", "Body", 0, 0, 0.8, 0, 0, 0, 1.9, 1.7, 0.3, "block", "stripe")
	seg(hk, "Belly", "Body", 0, -0.75, 0, 0, 0, 0, 1.4, 0.2, 3.6, "block", "deep")
	seg(hk, "Head", "Body", 0, 0.5, -2.3, 0, 0.2, -0.6, 1.3, 1.3, 1.5, "block", "body")
	seg(hk, "Beak", "Head", 0, 0, -1.3, 0, -0.15, -0.35, 0.5, 0.6, 0.8, "wedge", "hot", 0, 180, 0)
	seg(hk, "EyeL", "Head", -0.66, 0.3, -0.9, 0, 0, 0, 0.26, 0.26, 0.26, "ball", "eye")
	seg(hk, "EyeR", "Head", 0.66, 0.3, -0.9, 0, 0, 0, 0.26, 0.26, 0.26, "ball", "eye")
	for _, side in { { "L", -1 }, { "R", 1 } } do
		local n, s = side[1], side[2]
		seg(hk, "WingIn" .. n, "Body", s * 0.9, 0.4, -0.6, s * 2.3, 0, 0.4, 4.6, 0.3, 2.8, "block", "body")
		seg(hk, "EdgeIn" .. n, "WingIn" .. n, 0, 0, -0.9, s * 2.3, 0.05, 0, 4.6, 0.36, 0.3, "block", "edge")
		seg(hk, "WingOut" .. n, "WingIn" .. n, s * 4.5, 0, 0, s * 3.0, 0, 0.6, 6.0, 0.25, 2.2, "block", "body")
		-- rework 1 (r1off): white-hot outer leading edges; with the darker kit palette the Director's light no longer
		-- lifted F's brightest 5% (0.34), and the V wings are the held peak.
		seg(hk, "EdgeOut" .. n, "WingOut" .. n, 0, 0, -0.5, s * 3.0, 0.05, 0, 6.0, 0.4, 0.42, "block", "hot")
		seg(hk, "Tip" .. n, "WingOut" .. n, s * 6.0, 0, 0.4, s * 0.8, 0, 0.6, 1.6, 0.22, 1.4, "block", "stripe")
		seg(hk, "Leg" .. n, "Body", s * 0.5, -0.8, 0.3, 0, -0.6, 0, 0.35, 1.2, 0.35, "block", "deep")
		seg(hk, "Talon" .. n, "Leg" .. n, 0, -1.2, 0, 0, -0.15, -0.3, 0.7, 0.3, 0.9, "wedge", "hot")
	end
	mongooseTail(hk, "Body", Vector3.new(0, 0.2, 2.2), 4.6, 0.75, -5)
	FORMS.hawk = { segs = hk, height = 4 }

	-- Gorilla: R, 18 tall, huge chest and arms; studded fists (pool FistGiantBrick on the forearms' ends) with
	-- white-hot knuckles.
	local go = {}
	seg(go, "Hips", nil, 0, 5.0, 1.0, 0, 0, 0, 5.0, 2.6, 3.4, "block", "deep")
	seg(go, "Torso", "Hips", 0, 1.0, 0, 0, 3.8, -0.4, 6.6, 7.4, 4.4, "block", "body", 20, 0, 0)
	seg(go, "Stripe1", "Torso", 0, 2.2, 0, 0, 0, 0, 6.7, 0.6, 4.5, "block", "stripe")
	seg(go, "Stripe2", "Torso", 0, 4.4, 0, 0, 0, 0, 6.7, 0.6, 4.5, "block", "stripe")
	seg(go, "Chest", "Torso", 0, 4.4, -2.0, 0, 0, -0.2, 4.6, 3.6, 0.6, "block", "deep")
	seg(go, "Ridge", "Torso", 0, 3.8, 2.25, 0, 0, 0, 0.8, 6.4, 0.3, "block", "edge")
	seg(go, "Head", "Torso", 0, 7.6, -0.8, 0, 1.2, -0.6, 3.0, 2.8, 3.0, "block", "body", -20, 0, 0)
	seg(go, "Brow", "Head", 0, 1.9, -2.1, 0, 0, 0, 3.0, 0.7, 0.8, "block", "deep")
	seg(go, "Muzzle", "Head", 0, 0.5, -2.0, 0, 0, -0.4, 2.0, 1.3, 1.0, "block", "deep")
	seg(go, "EyeL", "Head", -0.7, 1.4, -2.1, 0, 0, 0, 0.4, 0.4, 0.4, "ball", "eye")
	seg(go, "EyeR", "Head", 0.7, 1.4, -2.1, 0, 0, 0, 0.4, 0.4, 0.4, "ball", "eye")
	for _, side in { { "L", -1 }, { "R", 1 } } do
		local n, s = side[1], side[2]
		seg(go, "Arm" .. n, "Torso", s * 3.8, 6.4, -0.4, 0, -3.0, 0, 2.4, 6.4, 2.4, "block", "body")
		seg(go, "Fore" .. n, "Arm" .. n, 0, -6.0, 0, 0, -3.0, 0, 2.6, 6.2, 2.6, "block", "deep")
		seg(go, "Knuck" .. n, "Fore" .. n, 0, -10.2, 0, 0, 0, 0, 2.8, 0.5, 2.8, "block", "hot")
		seg(go, "Leg" .. n, "Hips", s * 1.8, -0.8, 0, 0, -2.2, 0, 2.2, 4.4, 2.2, "block", "deep")
	end
	mongooseTail(go, "Hips", Vector3.new(0, 0.4, 1.6), 7.0, 1.3, -30)
	FORMS.gorilla = { segs = go, height = 17.5 }

	-- Tyrannosaur: Q, authored 10 tall (head up) and drawn at scale 5 (50 tall). Horizontal body over two legs, tiny
	-- arms, a separate jaw, white-hot teeth, lime spine ridge, rust stripes; its tail IS the mongoose's tail.
	local tr = {}
	seg(tr, "Hips", nil, 0, 4.4, 0.6, 0, 0, 0, 2.4, 2.4, 2.4, "block", "body")
	seg(tr, "Torso", "Hips", 0, 0.2, -0.6, 0, 0.1, -1.9, 2.6, 2.9, 4.2, "block", "body", 14, 0, 0)
	for i = 1, 3 do
		seg(tr, "Stripe" .. i, "Torso", 0, 0.1, -0.7 - (i - 1) * 1.2, 0, 0, 0, 2.7, 3.0, 0.32, "block", "stripe")
	end
	seg(tr, "Spine", "Torso", 0, 1.5, -1.9, 0, 0.05, 0, 0.5, 0.25, 4.0, "block", "edge")
	seg(tr, "Belly", "Torso", 0, -1.35, -1.9, 0, 0, 0, 1.9, 0.3, 3.6, "block", "deep")
	seg(tr, "Neck", "Torso", 0, 0.6, -3.8, 0, 0, -0.8, 1.7, 2.0, 1.8, "block", "body", 22, 0, 0)
	seg(tr, "Head", "Neck", 0, 0.1, -1.4, 0, 0.35, -1.5, 1.9, 1.8, 3.3, "block", "body", -30, 0, 0)
	seg(tr, "Brow", "Head", 0, 1.2, -1.2, 0, 0, 0, 2.0, 0.4, 1.4, "block", "stripe")
	seg(tr, "EyeL", "Head", -0.95, 0.85, -1.1, 0, 0, 0, 0.36, 0.36, 0.36, "ball", "eye")
	seg(tr, "EyeR", "Head", 0.95, 0.85, -1.1, 0, 0, 0, 0.36, 0.36, 0.36, "ball", "eye")
	seg(tr, "TeethTop", "Head", 0, -0.62, -1.6, 0, 0, 0, 1.6, 0.3, 2.6, "block", "hot")
	seg(tr, "Jaw", "Head", 0, -0.55, 0.0, 0, -0.35, -1.45, 1.6, 0.7, 2.9, "block", "deep")
	seg(tr, "TeethLow", "Jaw", 0, 0.1, -1.6, 0, 0, 0, 1.4, 0.26, 2.2, "block", "hot")
	for _, side in { { "L", -1 }, { "R", 1 } } do
		local n, s = side[1], side[2]
		seg(tr, "Arm" .. n, "Torso", s * 1.3, -0.4, -3.3, 0, -0.5, -0.1, 0.4, 1.2, 0.4, "block", "deep", -40, 0, 0)
		seg(tr, "Claw" .. n, "Arm" .. n, 0, -1.1, 0, 0, -0.1, -0.15, 0.5, 0.25, 0.5, "wedge", "hot")
		seg(tr, "Thigh" .. n, "Hips", s * 1.4, -0.2, 0, 0, -1.2, -0.2, 1.4, 3.0, 1.9, "block", "body", 20, 0, 0)
		seg(tr, "Shin" .. n, "Thigh" .. n, 0, -2.6, -0.4, 0, -0.9, 0, 0.9, 2.0, 1.0, "block", "deep", -45, 0, 0)
		seg(tr, "Foot" .. n, "Shin" .. n, 0, -1.9, 0, 0, -0.1, -0.6, 1.2, 0.4, 1.9, "block", "deep", 25, 0, 0)
		seg(tr, "Toes" .. n, "Foot" .. n, 0, -0.1, -1.5, 0, 0, -0.1, 1.2, 0.3, 0.4, "block", "hot")
	end
	mongooseTail(tr, "Hips", Vector3.new(0, 0.5, 1.1), 8.5, 1.9, 5)
	FORMS.trex = { segs = tr, height = 10 }
end

-- Build a form's parts (own parts, in a Model with one dark outline Highlight). Returns the form or nil.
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
		-- Reduced Effects drops the belly shading and the second tail bands, never the silhouette or the lit edges.
		local skip = reduced and (s.name == "TailA2" or s.name == "TailB2" or s.name == "Belly")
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
-- Returns the world joint frames by segment name (for sockets: fists, jaws, tail tip, talons).
local function drawForm(form, root, pose, scale)
	if not form or form.dead then
		return nil
	end
	local frames = {}
	local hidden = scale <= 0.02
	local resize = not hidden and math.abs(scale - form.scale) > 1e-3
	-- Rework 1 (owner orbit clip, 2 Dec): a pet cast from a pet standing beside the camera put the 18-tall gorilla in
	-- the camera's face. A form whose root comes within its own height of the camera fades out locally (fully inside
	-- 0.55 x height); the forms on avatar casts stand 30+ studs from the camera and never fade.
	local camFade = 0
	local cam = Workspace.CurrentCamera
	if cam and not hidden then
		local reach = math.max(4, (form.def.height or 4) * scale)
		local off = cam.CFrame.Position - root.Position
		local dist = Vector3.new(off.X, 0, off.Z).Magnitude
		camFade = 1 - math.clamp((dist - reach * 0.55) / (reach * 0.45), 0, 1)
	end
	if math.abs(camFade - (form.camFade or 0)) > 0.02 then
		form.camFade = camFade
		for _, part in form.parts do
			part.LocalTransparencyModifier = camFade * 0.92
		end
	end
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
					local cf = jf * CFrame.new(s.centre * scale)
					if s.shape == "cyl" then
						cf *= CFrame.Angles(0, 0, math.pi * 0.5)
					end
					part.CFrame = cf
				end
			end
		end
	end
	if resize then
		form.scale = scale
	end
	return frames
end

-- Return a form's parts to the free list mid-cast (the Q runs five forms one after another under one cap).
local function releaseForm(cast, form)
	if not form or form.dead then
		return
	end
	form.dead = true
	local set = {}
	for _, part in form.parts do
		set[part] = true
	end
	for i = #cast.own, 1, -1 do
		local part = cast.own[i]
		if set[part] then
			table.remove(cast.own, i)
			law11Own[part] = nil
			part.CFrame = PARK
			part.Parent = getFolder()
			local shape = part:GetAttribute("Shape") or "block"
			partFree[shape] = partFree[shape] or {}
			table.insert(partFree[shape], part)
			cast.ownCount -= 1
			stats.ownParts -= 1
		end
	end
	if form.model then
		form.model:Destroy()
		form.model = nil
	end
end

-- Size in and out of a shift: 0 before `inAt`, outBack to 1 over `dur`, back down to 0 over the shift-out.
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

local function nativeSize(name, k)
	local ok, e = pcall(MeshKit.Get, name)
	local n = (ok and type(e) == "table" and e.nativeSize) or Vector3.one
	return n * k
end

-- A pooled mesh in the species palette with the dark moss outline shell (energy or brick).
local function mesh(cast, name, color, material, size)
	return acquire(cast, name, { material = material or Enum.Material.Neon, color = color, transparency = 0, outline = true, outlineColor = ART.dark, size = size })
end

local function hide(h)
	if h and not h.released then
		h:PivotTo(PARK)
	end
end

-- The shift: a ShiftBurst at the form's chest and a lime ring closing round it (source layer of every move).
local function shiftFx(cast, pos, size)
	speciesBurst(cast, "ShiftBurst", { at = pos, size = size, color = { emissive = ART.saturated, dark = ART.dark } }, { "Energy", "Starburst" })
	burst(cast, "Energy", "SparkShower", { at = pos, size = size * 0.6, color = { emissive = ART.lime } })
	local ring = mesh(cast, "RingTorus", ART.lime, Enum.Material.Neon, Vector3.new(size * 1.2, size * 0.08, size * 1.2))
	if ring then
		local t0 = clockOf(cast)
		element(cast, function(t)
			local u = lin(t, t0, t0 + 0.22)
			if u >= 1 then
				hide(ring)
				return false
			end
			local d = size * (1.25 - 1.05 * smooth(u))
			ring:SetSize(Vector3.new(d, size * 0.08, d))
			ring:PivotTo(CFrame.new(pos) * CFrame.Angles(0, u * 6, 0))
			ring:SetTransparency(0.1 + 0.8 * u)
			return true
		end)
	end
end

-- The form's base point and facing for this cast (pet: the server origin; avatar: `lead` studs ahead on the cast line).
local function baseOf(cast, lead)
	local d = cast.dir
	if cast.casterKind == "pet" then
		return cast.casterFloor, d
	end
	return cast.casterFloor + d * (lead or 0), d
end

-- Pet casts hide the rig from `from` to `to`; avatar casts never hide anything.
local function hideWindow(cast, from, to)
	if cast.casterKind == "pet" then
		cast.hideFrom, cast.hideTo = from, to
	end
end

local function partTimes(cast)
	local list = {}
	for _, p in cast.parts do
		if type(p.at) == "number" and not (cast.strike and p.index == cast.strike.index) then
			table.insert(list, p)
		end
	end
	table.sort(list, function(a, b)
		return a.at < b.at
	end)
	return list
end

-- An upright crescent arch across `facing` at `pos`: chord `w` across, `h` tall, bulging up (CrescentThick or Thin).
local function archFrame(pos, facing)
	return look(pos, facing) * CFrame.Angles(rad(90), 0, 0)
end

-- A white-hot strike flash on a form's hit (return 1: M1 brightest 5% 0.30): a six-point star of Neon core blades that
-- snaps open over 0.06 s and fades by 0.36 s, facing the camera, plus a white ImpactFlash.
local function hitFlash(cast, pos, size)
	burst(cast, "Impact", "ImpactFlash", { at = pos, size = size * 1.6, color = { emissive = ART.core } })
	local blades = {}
	for i = 1, 3 do
		blades[i] = ownPart(cast, "block", Enum.Material.Neon, ART.core, nil, "beam")
	end
	local t0 = clockOf(cast)
	element(cast, function(t)
		local a = lin(t, t0, t0 + 0.06)
		local fade = 1 - lin(t, t0 + 0.16, t0 + 0.36)
		local cam = Workspace.CurrentCamera
		local toCam = if cam then unitFlat(cam.CFrame.Position - pos, -cast.dir) else -cast.dir
		for i, b in blades do
			if b then
				if fade <= 0 then
					b.CFrame = PARK
				else
					local len = size * (0.35 + 0.65 * outBack(a))
					b.Size = Vector3.new(len * 0.12, len, 0.2)
					b.CFrame = look(pos, -toCam) * CFrame.Angles(0, 0, rad(i * 60))
					b.Transparency = 1 - fade
				end
			end
		end
		return fade > 0
	end)
end

local M = {}

-- ── M1 Quick change: cat swipe, ram butt, kangaroo kick, crocodile tail whip ────────────────────────
local M1_KIND = { "cat", "ram", "kangaroo", "croc" }

local function catPose(t, inAt, R, C, E)
	local rear = ramp(t, inAt, R) * (1 - ramp(t, E - 0.22, E - 0.08))
	local swipe = ramp(t, C - 0.05, C + 0.08)
	local p = {}
	p.Body = pitch(42 * rear) * ang(0, -18 * rear * (1 - swipe) + 22 * swipe * rear, 0)
	p.HLU, p.HRU = pitch(-42 * rear), pitch(-42 * rear)
	p.FLU = ang(70 * rear - 50 * swipe * rear, (-45 + 105 * swipe) * rear, 0)
	p.FRU = pitch(35 * rear)
	p.Head = pitch(-20 * rear) * ang(0, 15 * swipe * rear, 0)
	p.TailA = ang(25 * rear, 30 * swipe * rear, 0)
	return p, 1.4 * rear
end

local function ramPose(t, inAt, R, C, E)
	local load = ramp(t, inAt, R) * (1 - ramp(t, C - 0.02, C + 0.02))
	local butt = ramp(t, C - 0.03, C + 0.06) * (1 - ramp(t, E - 0.25, E - 0.1))
	local run = math.sin((t - R) * 40) * ramp(t, R, R + 0.03) * (1 - ramp(t, C, C + 0.05))
	local p = {}
	p.Body = CFrame.new(0, 0, 0.6 * load) * pitch(-6 * load + 8 * butt)
	p.Neck = pitch(-28 * load + 30 * butt)
	p.Head = pitch(-12 * load + 10 * butt)
	p.FLU, p.FRU = pitch(30 * run), pitch(-30 * run)
	p.HLU, p.HRU = pitch(-30 * run), pitch(30 * run)
	p.TailA = ang(-20 * butt, 0, 0)
	return p, 0
end

local function kangarooPose(t, inAt, R, C, E)
	local crouch = ramp(t, inAt, R) * (1 - ramp(t, C - 0.04, C))
	local kick = ramp(t, C - 0.04, C + 0.04) * (1 - ramp(t, E - 0.25, E - 0.1))
	local p = {}
	p.Body = pitch(-10 * crouch - 30 * kick)
	p.ThighL, p.ThighR = pitch(30 * crouch + 70 * kick), pitch(30 * crouch + 70 * kick)
	p.ShinL, p.ShinR = pitch(-30 * crouch + 75 * kick), pitch(-30 * crouch + 75 * kick)
	p.FootL, p.FootR = pitch(-35 * kick), pitch(-35 * kick)
	p.TailA = pitch(-15 * crouch - 25 * kick)
	p.Head = pitch(12 * kick)
	p.ArmL, p.ArmR = pitch(-30 * kick), pitch(-30 * kick)
	return p, 0.8 * crouch * 0 + 2.0 * kick
end

local function crocPose(t, inAt, R, C)
	local coil = ramp(t, inAt, R) * (1 - ramp(t, C - 0.03, C))
	local p = {}
	p.Body = ang(0, -25 * coil, 0)
	p.TailA = ang(0, 40 * coil, 0)
	p.TailB = ang(0, 25 * coil, 0)
	p.Head = pitch(8 * coil)
	return p, 0
end

M.M1 = function(cast)
	local k = cast.k
	local beat = cast.beat or 1
	local kind = M1_KIND[beat] or "cat"
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local inAt = W + math.min(0.06, (R - W) * 0.3)
	local outAt = E - 0.14
	hideWindow(cast, inAt + 0.03, outAt + 0.1)
	local lead = if kind == "croc" then 4.5 elseif kind == "cat" then 7 else 4 -- r1final: the cat at 4 and its arc at the caster drew 0.2 behind the fan apex (law 10); return 1: the croc whips 4.5 ahead (its wake no longer rings the camera; tail tip 13.5 < D-S 14.4)
	local base, dir = baseOf(cast, lead)
	local form = newForm(cast, kind)
	at(cast, inAt, function()
		shiftFx(cast, base + UP * 3, 8)
	end)
	at(cast, outAt, function()
		shiftFx(cast, base + UP * 2, 6)
	end)
	local parts = partTimes(cast)
	local p1 = parts[1] or { at = C, endsAt = C }
	local fp = cast.fp
	local spin0 = 0
	element(cast, function(t)
		local sc = shiftScale(t, inAt, outAt, 0.1)
		local pose, lift = {}, 0
		local root = look(base, dir)
		if kind == "cat" then
			pose, lift = catPose(t, inAt, R, C, E)
		elseif kind == "ram" then
			pose, lift = ramPose(t, inAt, R, C, E)
			local mv = k.movement
			if type(mv) == "table" and typeof(mv.from) == "Vector3" and typeof(mv.to) == "Vector3" then
				local u = lin(t, mv.start or R, mv.finish or C)
				local from = if cast.casterKind == "pet" then mv.from else mv.from + dir * lead
				local to = if cast.casterKind == "pet" then mv.to else mv.to + dir * lead
				local p = from:Lerp(to, u)
				root = look(Vector3.new(p.X, cast.floorY, p.Z), dir)
			end
		elseif kind == "kangaroo" then
			pose, lift = kangarooPose(t, inAt, R, C, E)
		else
			pose, lift = crocPose(t, inAt, R, C)
			local u = lin(t, p1.at, p1.endsAt)
			local roll = if t >= p1.at and t <= p1.endsAt + 0.12 then 1 else 0
			spin0 = 360 * smooth(u)
			-- r1g4/r1g6: it faces right so its tail starts on the left and sweeps the far half first (the near half, culled,
			-- comes last), and the death roll leaps clear of the avatar's head from the release, so the croc reads from
			-- the first whip frame.
			root = look(base, turnFlat(dir, 90)) * CFrame.Angles(0, rad(-spin0), 0)
			pose.Body = (pose.Body or CFrame.identity) * ang(0, 0, 180 * u * roll)
			local pre = ramp(t, R - 0.06, p1.at)
			lift = 4 * pre * (if u < 0.5 then 1 else math.sin(math.pi * u))
		end
		drawForm(form, root * CFrame.new(0, lift, 0), pose, sc)
		return t < E
	end)

	-- Heroes per beat.
	if kind == "cat" then
		-- Three claw cuts 9 tall rake the fan left to right (ClawCut3 upright, facing back at the caster), over a
		-- horizontal swipe crescent at paw height.
		local cuts = {}
		for i = 1, 3 do
			cuts[i] = { main = mesh(cast, "ClawCut3", ART.saturated, Enum.Material.Neon, nativeSize("ClawCut3", 14)), core = mesh(cast, "ClawCut3", ART.core, Enum.Material.Neon, nativeSize("ClawCut3", 12.8)) } -- return 1: M1 cover 0.092
		end
		local arc = mesh(cast, "CrescentThin", ART.saturated, Enum.Material.Neon, nativeSize("CrescentThin", 14)) -- gate2/4: 22 then 17 swung past the fan sides (0.28, 0.2)
		local r = (fp.radius or 21.6) * 0.62
		element(cast, function(t)
			for i, c in cuts do
				local t0 = C - 0.03 + (i - 1) * 0.045
				local a = lin(t, t0, t0 + 0.07)
				local fade = 1 - lin(t, t0 + 0.2, t0 + 0.45)
				if t < t0 or fade <= 0 then
					hide(c.main)
					hide(c.core)
				else
					local yaw = -36 + (i - 1) * 36 -- r1final: 12.5 claws at +-45 drew 0.19 past the fan sides (law 10)
					local d = turnFlat(dir, yaw)
					local p = cast.casterFloor + d * r + UP * 4.6
					local cf = look(p, -d) * CFrame.Angles(0, 0, rad(-25 + 10 * i))
					local s = 0.4 + 0.6 * outBack(a)
					if c.main then
						c.main:SetSize(nativeSize("ClawCut3", 14 * s))
						c.main:PivotTo(cf)
						c.main:SetTransparency(1 - fade)
					end
					if c.core then
						c.core:SetSize(nativeSize("ClawCut3", 12.8 * s))
						c.core:PivotTo(cf * CFrame.new(0, 0, -0.25))
						c.core:SetTransparency(1 - fade)
					end
				end
			end
			if arc then
				local a = lin(t, C - 0.04, C + 0.12)
				local fade = 1 - lin(t, C + 0.15, C + 0.4)
				if t < C - 0.04 or fade <= 0 then
					hide(arc)
				else
					local yaw = -22 + 44 * smooth(a) -- inside the F-S fan sides
					local d = turnFlat(dir, yaw)
					arc:PivotTo(look(cast.casterFloor + dir * 7 + UP * 2.5, d))
					arc:SetTransparency(1 - fade)
				end
			end
			return t < E
		end)
		at(cast, C, function()
			burst(cast, "Impact", "ImpactFlash", { at = cast.casterFloor + dir * r + UP * 3, size = 10, color = { emissive = ART.saturated } })
			hitFlash(cast, cast.casterFloor + dir * r + UP * 4.6, 9)
		end)
	elseif kind == "ram" then
		-- The horn shock: an upright arch 14 across and 9 tall travelling down the short lane on the sweep.
		local main = mesh(cast, "CrescentThick", ART.saturated, Enum.Material.Neon, Vector3.new(14, 1.1, 9))
		local core = mesh(cast, "CrescentThin", ART.core, Enum.Material.Neon, Vector3.new(11, 0.6, 7.5))
		local len = fp.length or 42.5
		local o = fp.origin or cast.casterFloor
		local sweep = (p1.endsAt or C) - (p1.at or C)
		element(cast, function(t)
			local u = if sweep > 0 then lin(t, p1.at, p1.endsAt) else (if t >= C then 1 else 0)
			local fade = 1 - lin(t, (p1.endsAt or C) + 0.05, (p1.endsAt or C) + 0.35)
			if t < C - 0.02 or fade <= 0 then
				hide(main)
				hide(core)
			else
				local p = Vector3.new(o.X, cast.floorY, o.Z) + dir * (6 + (len - 8) * smooth(u))
				local grow = 0.55 + 0.45 * outBack(lin(t, C - 0.02, C + 0.06))
				if main then
					main:SetSize(Vector3.new(14 * grow, 1.1, 9 * grow))
					main:PivotTo(archFrame(p + UP * (4.5 * grow), dir))
					main:SetTransparency(1 - fade)
				end
				if core then
					core:SetSize(Vector3.new(11 * grow, 0.6, 7.5 * grow))
					core:PivotTo(archFrame(p + dir * 0.6 + UP * (3.75 * grow), dir))
					core:SetTransparency(1 - fade)
				end
			end
			return t < E
		end)
		at(cast, C, function()
			burst(cast, "Energy", "SparkShower", { at = base + dir * 6 + UP * 4, size = 12, color = { emissive = ART.lime } })
			hitFlash(cast, base + dir * 7 + UP * 4, 7)
		end)
	elseif kind == "kangaroo" then
		-- Two foot-shock blades 9 tall spinning about the lane axis, flying down the short lane side by side.
		local blades = {}
		for i = 1, 2 do
			blades[i] = mesh(cast, "BladeSickle", ART.saturated, Enum.Material.Neon, Vector3.new(9, 0.5, 7))
		end
		local len = fp.length or 40
		local o = fp.origin or cast.casterFloor
		element(cast, function(t)
			local u = lin(t, p1.at, p1.endsAt)
			local fade = 1 - lin(t, (p1.endsAt or C) + 0.05, (p1.endsAt or C) + 0.32)
			for i, b in blades do
				if t < C - 0.02 or fade <= 0 then
					hide(b)
				elseif b then
					local side = if i == 1 then -3.2 else 3.2
					local p = Vector3.new(o.X, cast.floorY, o.Z) + dir * (5 + (len - 7) * smooth(u)) + right(dir) * side + UP * 5
					b:PivotTo(look(p, dir) * CFrame.Angles(rad(90), 0, 0) * CFrame.Angles(0, (t - C) * 30 * (if i == 1 then 1 else -1), 0))
					b:SetTransparency(1 - fade)
				end
			end
			return t < E
		end)
		at(cast, C, function()
			burst(cast, "Impact", "ImpactFlash", { at = base + dir * 5 + UP * 3, size = 9, color = { emissive = ART.saturated } })
			hitFlash(cast, base + dir * 6 + UP * 4, 7)
		end)
	else
		-- The crocodile's death roll whips its tail round the disc; a standing green crescent wake follows the tail tip,
		-- white-hot on its leading edge. Return 1 (lead, 2 Dec): eight 8x16 arches 10.4 round the caster filled the near
		-- frame as a disc (cover 0.49). Now the croc whips 4.5 ahead, the wake rides the tail tip's own circle (r 7 round
		-- the croc) and each narrow arch (5.5 x 15) lives 0.3 s, so only a short arc trails the tail: a tail, not a disc.
		local wake = {}
		local n = if qualityOf(cast) == "Reduced" then 6 else 8
		for i = 1, n do
			wake[i] = { main = mesh(cast, "CrescentThick", ART.saturated, Enum.Material.Neon, Vector3.new(7, 1, 18)), core = mesh(cast, "CrescentThick", ART.core, Enum.Material.Neon, Vector3.new(6.5, 0.8, 16.8)) } -- r1g3: white-hot body, green rim
		end
		local r = 7
		local spinDir = -right(dir) -- the tail starts on the left (the croc faces right)
		element(cast, function(t)
			for i, w in wake do
				local ui = (i - 1) / n
				local born = p1.at + ((p1.endsAt or C) - p1.at) * ui
				local a = lin(t, born, born + 0.05)
				local fade = 1 - lin(t, born + 0.12, born + 0.3)
				if t < born or fade <= 0 then
					hide(w.main)
					hide(w.core)
				else
					-- the tail points opposite the croc's head and turns toward the right with the root's spin
					local d = turnFlat(spinDir, 360 * ui)
					local p = base + d * r
					-- r1g1/r1g6: the near arc stood up the middle of the frame as a green spike and the side arches, seen
					-- along their chord, crossed the frame edge; only the far half of the circle shows.
					local near = d:Dot(dir) < 0.05
					local tangent = turnFlat(d, 90)
					local s = 0.3 + 0.7 * outBack(a)
					if near then
						hide(w.main)
						hide(w.core)
					else
						if w.main then
							w.main:SetSize(Vector3.new(7 * s, 1, 18 * s))
							w.main:PivotTo(archFrame(p + UP * (9 * s), tangent) * CFrame.Angles(0, rad(90), 0))
							w.main:SetTransparency(1 - fade)
						end
						if w.core then
							w.core:SetSize(Vector3.new(6.5 * s, 0.8, 16.8 * s))
							w.core:PivotTo(archFrame(p + tangent * 0.5 + UP * (8.4 * s), tangent) * CFrame.Angles(0, rad(90), 0))
							w.core:SetTransparency(1 - fade)
						end
					end
				end
			end
			return t < E
		end)
		-- The white-hot crack of the whip as the tail passes the far side (a quarter round), with its moss dust (r1g3: the
		-- dust at contact made the pre-whip frame the held peak).
		at(cast, math.min(p1.at, R + 0.02), function()
			hitFlash(cast, base - right(dir) * r + UP * 6, 8) -- the whip starts on the left (r1g5: Reduced held frame)
		end)
		at(cast, p1.at + ((p1.endsAt or C) - p1.at) * 0.25, function()
			hitFlash(cast, base + dir * r + UP * 5, 9)
			burst(cast, "Impact", "DustSkirt", { at = base, size = 22, color = { dark = ART.dark, emissive = ART.saturated } })
		end)
	end
end

-- ── E Rhino rush: the rhino ploughs the lane between two earth bow waves; the furrow erupts ──────────

-- The avatar caster's live floor point (its root), so a form that leads a dashing avatar stays ahead of the body the
-- camera follows (Studio 2 Dec, gate4off: a form on the server's path parametrised by the cast clock fell behind the
-- avatar, and in the gate's frozen holds the camera sat inside the rhino). nil for pet casts or a missing root.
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

M.E = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local mv = type(k.movement) == "table" and k.movement or {}
	local ms, mf = mv.start or R, mv.finish or (C - 0.05)
	local inAt = if cast.casterKind == "pet" then W + (R - W) * 0.33 else W + 0.05
	local outAt = mf + 0.35
	hideWindow(cast, inAt + 0.03, outAt + 0.12)
	local _, dir = baseOf(cast, 5)
	local from = if typeof(mv.from) == "Vector3" then mv.from else cast.casterFloor
	local to = if typeof(mv.to) == "Vector3" then mv.to else cast.casterFloor + dir * 82
	if cast.casterKind ~= "pet" then
		-- Studio 2 Dec: at 5 ahead the 16-tall rump filled the follow camera (gate1); and with only the start moved
		-- out, the dashing avatar overtook the rhino and the camera ended up between the bow waves (gate3off). The
		-- rhino now runs 10 ahead of the avatar the whole way (its far end 92 < the L-L lane's 95).
		from += dir * 10
		to += dir * 10
	end
	from = Vector3.new(from.X, cast.floorY, from.Z)
	to = Vector3.new(to.X, cast.floorY, to.Z)
	local form = newForm(cast, "rhino")
	local reduced = qualityOf(cast) == "Reduced"
	-- Return 1 (lead, 2 Dec 15:00): seen from behind between two 24-tall bow waves the rhino read as a fan of rust
	-- planks. It now charges three-quarter/side-on (yawed 60 deg, horn and head to the frame's right, its right flank to
	-- the camera), 3 left of the lane line, and the ploughed earth is ONE bow wave thrown up on its far side ahead of the
	-- horn: a dark rust backdrop behind the head, never a slab between the camera and the rhino. The plough front (horn
	-- tip on the floor) is white-hot: a torn-floor lip and a flash every 0.12 s.
	local YAW, SIDE = 60, -3
	local BOWF = if reduced then { 21, 25, 19, 12 } else { 21, 25, 23, 19, 14, 9 }
	local slabs = {}
	for i = 1, #BOWF do
		local s = ownPart(cast, "block", Enum.Material.Plastic, if i % 2 == 0 then ART.complement else Color3.fromRGB(170, 70, 32), nil, "slab")
		local crest = (not reduced or i <= 3) and ownPart(cast, "block", Enum.Material.Neon, if i <= 3 then ART.core else ART.lime, nil, "beam") or nil -- r1g1: Reduced brightest 0.33
		if s and not isStand(s) then
			s.RightSurface, s.LeftSurface = Enum.SurfaceType.Studs, Enum.SurfaceType.Studs
		end
		local edge = if i <= 2 then ownPart(cast, "block", Enum.Material.Neon, ART.core, nil, "beam") else nil
		table.insert(slabs, { part = s, crest = crest, edge = edge, i = i, h = BOWF[i] })
	end
	local lip = ownPart(cast, "block", Enum.Material.Neon, ART.core, nil, "pane")
	local rhinoAt = function(t)
		local u = lin(t, ms, mf)
		local p = from:Lerp(to, u)
		local live = if t >= ms then liveCasterFloor(cast) else nil
		local span = math.max(0, (to - from):Dot(dir) - 8) -- the horn stays inside the lane's far end
		if live then
			local along = math.clamp((live + dir * 12 - from):Dot(dir), 0, span)
			p = from + dir * along
		else
			p = from + dir * math.min((p - from):Dot(dir), span)
		end
		if t > mf then
			p += dir * 3 * smooth(lin(t, mf, mf + 0.3)) -- the skid
		end
		return p + right(dir) * SIDE, u
	end
	at(cast, inAt, function()
		shiftFx(cast, from + UP * 7, 18)
	end)
	at(cast, outAt, function()
		local p = rhinoAt(outAt)
		shiftFx(cast, p + UP * 6, 16)
		burst(cast, "Impact", "SkidDust", { at = p, size = 24, direction = dir, color = { dark = ART.dark } })
	end)
	local nextSpray, nextFlash = ms, ms
	element(cast, function(t)
		local p = rhinoAt(t)
		local galloping = t >= ms and t <= mf
		local pose = {}
		local paw = (1 - ramp(t, ms - 0.05, ms)) * ramp(t, inAt, inAt + 0.15)
		pose.Head = pitch(-14 * ramp(t, inAt, ms))
		pose.FLU = pitch(30 * math.max(0, math.sin((t - inAt) * 16)) * paw)
		local bob = 0
		if galloping then
			local ph = (t - ms) * 15
			pose.FLU = pitch(38 * math.sin(ph))
			pose.FRU = pitch(38 * math.sin(ph + 0.6))
			pose.HLU = pitch(-38 * math.sin(ph + 3.1))
			pose.HRU = pitch(-38 * math.sin(ph + 3.7))
			pose.Body = pitch(4 * math.sin(ph * 2))
			pose.TailA = ang(-62, 15 * math.sin(ph), 0) -- tail up in the charge (keeps it inside the lane side-on)
			bob = 0.7 * math.abs(math.sin(ph))
		elseif t > mf then
			local sk = 1 - ramp(t, mf + 0.2, outAt)
			pose.Body = ang(0, 0, 9 * sk) * pitch(-6 * sk)
			pose.FLU, pose.FRU = pitch(-25 * sk), pitch(-25 * sk)
			pose.TailA = ang(-50 * sk, 0, 0)
		end
		local sc = shiftScale(t, inAt, outAt, 0.14)
		local yaw = YAW + 20 * smooth(lin(t, mf, mf + 0.3))
		local f = turnFlat(dir, yaw)
		local root = look(p, f) * CFrame.new(0, bob, 0)
		local frames = drawForm(form, root, pose, sc)
		local tip = frames and frames.HornTip
		local horn = if tip then Vector3.new(tip.Position.X, cast.floorY, tip.Position.Z) else p + f * 13
		-- The bow wave: rises as it starts, rides ahead of the horn on the far side, collapses after the far end.
		local grow = ramp(t, ms - 0.02, ms + 0.12) * (1 - ramp(t, mf + 0.05, mf + 0.45))
		local L = -right(f)
		for _, s in slabs do
			if s.part then
				if grow <= 0.01 or sc <= 0.02 then
					s.part.CFrame = PARK
					if s.crest then
						s.crest.CFrame = PARK
					end
					if s.edge then
						s.edge.CFrame = PARK
					end
				else
					local h = s.h * grow * (0.92 + 0.08 * math.sin(t * 20 + s.i))
					local tilt = rad(10 + 2 * s.i)
					local heightAxis = (UP * math.cos(tilt) + L * math.sin(tilt)).Unit
					local normal = (L * math.cos(tilt) - UP * math.sin(tilt)).Unit
					local foot = horn + f * (2 - (s.i - 1) * 3.3) + L * (2.6 + (s.i - 1) * 0.8)
					local centre = foot + heightAxis * (h * 0.5)
					s.part.Size = Vector3.new(0.9, math.max(0.2, h), 3.6)
					s.part.CFrame = CFrame.fromMatrix(centre, normal, heightAxis)
					if s.edge then
						s.edge.Size = Vector3.new(1.1, math.max(0.2, h * 0.92), 0.7)
						s.edge.CFrame = s.part.CFrame * CFrame.new(0, -h * 0.04, 1.8)
					end
					if s.crest then
						s.crest.Size = if s.i <= 3 then Vector3.new(1.8, 1.8, 4.4) else Vector3.new(1.1, 0.55, 3.9)
						s.crest.CFrame = CFrame.fromMatrix(foot + heightAxis * h, normal, heightAxis)
					end
				end
			end
		end
		if lip then
			if grow <= 0.01 or sc <= 0.02 then
				lip.CFrame = PARK
			else
				lip.Size = Vector3.new(2.6 * grow, 0.6, 6 * grow)
				lip.CFrame = look(horn + f * 1.5 + UP * 0.3, f)
			end
		end
		-- PloughSpray off both sides of the horn every 0.1 s while it ploughs (path layer); a white-hot flash at the
		-- plough front every 0.12 s (contact).
		if galloping and t >= nextSpray then
			nextSpray = t + (if reduced then 0.2 else 0.1)
			for side = -1, 1, 2 do
				speciesBurst(cast, "PloughSpray", { at = horn + L * side * 2.5, size = 34, direction = L * side, color = { emissive = ART.lime, dark = ART.complement } }, { "Impact", "RubbleSpray" })
			end
		end
		if galloping and t >= nextFlash then
			nextFlash = t + 0.12
			burst(cast, "Impact", "ImpactFlash", { at = horn + UP * 2.5, size = 9, color = { emissive = ART.core } })
		end
		return t < E
	end)
	-- The furrow erupts behind it (the RUSH cut line, the second part): clod columns down the lane.
	local parts = partTimes(cast)
	local eruptAt = (parts[2] and parts[2].at) or (C + 0.35)
	local clods = {}
	local nCols = if reduced then 4 else 7
	for i = 1, nCols do
		clods[i] = mesh(cast, "BrickChunk", ART.complement, Enum.Material.Plastic, nativeSize("BrickChunk", 3.2))
	end
	at(cast, eruptAt, function()
		for i = 1, nCols do
			local p = from:Lerp(to, (i - 0.5) / nCols)
			speciesBurst(cast, "StompCrater", { at = p, size = 26, color = { emissive = ART.saturated, dark = ART.complement } }, { "Impact", "BrickBurst" })
		end
	end)
	element(cast, function(t)
		for i, h in clods do
			if h then
				local tt = t - eruptAt - (i - 1) * 0.02
				if tt < 0 or tt > 0.9 then
					hide(h)
				else
					local p = from:Lerp(to, (i - 0.5) / nCols)
					local y = 28 * tt - 0.5 * 70 * tt * tt
					h:PivotTo(CFrame.new(p + UP * math.max(1, y + 1)) * CFrame.Angles(tt * 7, tt * 5, 0))
				end
			end
		end
		return t < E
	end)
end

-- ── F Hawk form: climbs to 16, dives and strafes the lane with talons out ───────────────────────────
M.F = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local mv = type(k.movement) == "table" and k.movement or {}
	local ms, mf = mv.start or R, mv.finish or (C - 0.05)
	local inAt = if cast.casterKind == "pet" then W + (R - W) * 0.35 else W + 0.04
	local outAt = mf + 0.18
	hideWindow(cast, inAt + 0.03, outAt + 0.1)
	local _, dir = baseOf(cast, 0)
	local lead = if cast.casterKind == "pet" then 0 else 3
	local from = (if typeof(mv.from) == "Vector3" then mv.from else cast.casterFloor) + dir * lead
	local to = (if typeof(mv.to) == "Vector3" then mv.to else cast.casterFloor + dir * 62) + dir * lead
	from = Vector3.new(from.X, cast.floorY, from.Z)
	to = Vector3.new(to.X, cast.floorY, to.Z)
	local form = newForm(cast, "hawk")
	local CLIMB = 13
	local touch = 0.3 -- fraction of the run where it reaches the floor and the rakes begin
	local hawkAt = function(t)
		if t < ms then
			local c = ramp(t, inAt + 0.05, ms)
			return from + UP * (2 + CLIMB * c), 0, c
		end
		local u = lin(t, ms, mf)
		local h = 2 + CLIMB * (1 - smooth(u / touch))
		if t > mf then
			h += 7 * smooth(lin(t, mf, outAt + 0.1))
		end
		local p = from:Lerp(to, u)
		local live = liveCasterFloor(cast)
		if live then
			-- just ahead of the diving avatar the camera follows (lead 3), clamped to the path
			local along = math.clamp((live + dir * 3 - from):Dot(dir), 0, (to - from):Dot(dir))
			p = from + dir * along
		end
		return p + UP * h, u, 1
	end
	at(cast, inAt, function()
		shiftFx(cast, from + UP * 3, 10)
	end)
	at(cast, outAt, function()
		local p = hawkAt(outAt)
		shiftFx(cast, p, 9)
	end)
	-- Release (gate1/2q: burst latency 0.19 s): the wing-beat that starts the dive throws its feathers and a downdraft.
	at(cast, ms, function()
		local p = hawkAt(ms)
		burst(cast, "Energy", "SparkShower", { at = p, size = 14, color = { emissive = ART.lime } })
		burst(cast, "Impact", "DustSkirt", { at = Vector3.new(p.X, cast.floorY, p.Z), size = 22, color = { dark = ART.dark, emissive = ART.saturated } })
		burst(cast, "Impact", "ImpactFlash", { at = p + UP * 1, size = 10, color = { emissive = ART.saturated } })
	end)
	-- Three talon rakes on the floor from the touchdown point to the hawk (hot head, green body).
	local rakes = {}
	for i = 1, 3 do
		rakes[i] = { body = ownPart(cast, "block", Enum.Material.Neon, ART.saturated), hot = ownPart(cast, "block", Enum.Material.Neon, ART.core) }
	end
	local feathers = {}
	for i = 1, (if qualityOf(cast) == "Reduced" then 2 else 4) do
		feathers[i] = mesh(cast, "FeatherBlade", ART.saturated, Enum.Material.Neon, nativeSize("FeatherBlade", 5))
	end
	local tdPoint = from:Lerp(to, touch)
	element(cast, function(t)
		local p, u = hawkAt(t)
		local pose = {}
		local diving = t >= ms and t <= mf
		local spread = 1
		if t < ms then
			-- Wings rise into a V as it climbs (the hero frame at the top: 22 wide, about 23 to the tips).
			local v = ramp(t, inAt + 0.05, ms)
			pose.WingInL, pose.WingInR = ang(0, 0, -65 * v), ang(0, 0, 65 * v)
			pose.WingOutL, pose.WingOutR = ang(0, 0, -20 * v), ang(0, 0, 20 * v)
			pose.Body = pitch(25 * v)
		elseif diving then
			local dv = 1 - ramp(u, touch - 0.05, touch + 0.05)
			pose.Body = pitch(-35 * dv)
			pose.WingInL, pose.WingInR = ang(0, 25 * dv, -10), ang(0, -25 * dv, 10)
			pose.WingOutL, pose.WingOutR = ang(0, 15, 0), ang(0, -15, 0)
			pose.LegL, pose.LegR = pitch(70 * (1 - dv)), pitch(70 * (1 - dv))
			pose.TailA = pitch(-10)
		else
			local flap = math.sin((t - mf) * 18)
			pose.WingInL, pose.WingInR = ang(0, 0, -40 * flap), ang(0, 0, 40 * flap)
			pose.Body = pitch(20)
		end
		local sc = shiftScale(t, inAt, outAt, 0.1) * spread
		drawForm(form, look(p - UP * 3, dir), pose, sc)
		-- Rakes from the touchdown point to the talons, fading after the run.
		local fade = 1 - lin(t, mf + 0.1, E - 0.05)
		local lenNow = if t >= ms then math.max(0, (u - touch)) * (to - from).Magnitude else 0
		for i, r in rakes do
			local off = right(dir) * ((i - 2) * 1.3)
			if lenNow < 0.5 or fade <= 0 then
				if r.body then
					r.body.CFrame = PARK
				end
				if r.hot then
					r.hot.CFrame = PARK
				end
			else
				local a = tdPoint + off + UP * 0.12
				local hotLen = math.min(5, lenNow)
				local bodyLen = lenNow - hotLen
				if r.body and bodyLen > 0.2 then
					r.body.Size = Vector3.new(0.55, 0.22, bodyLen)
					r.body.CFrame = look(a + dir * (bodyLen * 0.5), dir)
					r.body.Transparency = 1 - fade
				elseif r.body then
					r.body.CFrame = PARK
				end
				if r.hot then
					r.hot.Size = Vector3.new(0.7, 0.26, hotLen)
					r.hot.CFrame = look(a + dir * (bodyLen + hotLen * 0.5), dir)
					r.hot.Transparency = 1 - fade
				end
			end
		end
		-- Feather blades peel off the wingtips on the dive and drift down behind.
		for i, h in feathers do
			if h then
				local born = ms + (i - 1) * 0.015
				local age = t - born
				if age < 0 or age > 0.7 then
					hide(h)
				else
					local q0 = hawkAt(born)
					local side = if i % 2 == 0 then 1 else -1
					local pos = q0 + right(dir) * side * (9 + 3 * age) - dir * 6 * age - UP * 5 * age * age
					h:PivotTo(look(pos, dir) * CFrame.Angles(0, 0, side * (0.8 + 4 * age)))
					h:SetTransparency(lin(age, 0.4, 0.7))
				end
			end
		end
		return t < E
	end)
	-- Contact sparks at the talons along the rake (path) and a flash at the rake's end.
	local nextSpark = ms
	element(cast, function(t)
		if t >= ms and t <= mf and t >= nextSpark then
			local p, u = hawkAt(t)
			if u >= touch then
				nextSpark = t + 0.09
				burst(cast, "Energy", "SparkShower", { at = Vector3.new(p.X, cast.floorY + 0.5, p.Z), size = 9, color = { emissive = ART.lime } })
			end
		end
		return t < mf + 0.05
	end)
	at(cast, mf, function()
		burst(cast, "Impact", "ImpactFlash", { at = to + UP * 2, size = 14, color = { emissive = ART.saturated } })
	end)
end

-- ── R Gorilla slam: a gorilla 18 tall beats its chest and brings both fists down ────────────────────
M.R = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local inAt = if cast.casterKind == "pet" then W + (R - W) * 0.32 else W + 0.04
	local outAt = E - 0.3
	hideWindow(cast, inAt + 0.03, outAt + 0.12)
	local base, dir = baseOf(cast, 3)
	local centre = (cast.fp.origin and Vector3.new(cast.fp.origin.X, cast.floorY, cast.fp.origin.Z)) or (cast.casterFloor + dir * 10)
	local form = newForm(cast, "gorilla")
	local SCALE = 18 / 17.5
	-- Studio 2 Dec (gate1): on avatar casts a gorilla 3 ahead of the caster was seen from behind and filled the frame.
	-- It now rises on the FAR side of the impact and faces back toward the caster and camera, so its chest, face and
	-- both fists read from the front as they come down on the disc. Pet casts keep the pet's own spot and facing.
	local face = dir
	if cast.casterKind ~= "pet" then
		face = -dir
		base = centre + dir * 9
	end
	local fists = {
		L = mesh(cast, "FistGiantBrick", ART.saturated, Enum.Material.Plastic, nativeSize("FistGiantBrick", 4.4)),
		R = mesh(cast, "FistGiantBrick", ART.saturated, Enum.Material.Plastic, nativeSize("FistGiantBrick", 4.4)),
	}
	local reduced = qualityOf(cast) == "Reduced"
	-- White-hot knuckle plates on both fists (gate1: R's brightest 5% sat on the floor, 0.013 on the effect).
	local knuckles = { L = ownPart(cast, "block", Enum.Material.Neon, ART.core, nil, "pane"), R = ownPart(cast, "block", Enum.Material.Neon, ART.core, nil, "pane") }
	local heave = {}
	for i = 1, (if reduced then 5 else 8) do
		local s = ownPart(cast, "block", Enum.Material.Plastic, if i % 2 == 0 then ART.complement else ART.saturated, nil, "slab")
		if s and not isStand(s) then
			s.TopSurface = Enum.SurfaceType.Studs
		end
		heave[i] = s
	end
	-- The impact shock: a thin white-hot ring band racing out from the fists across the disc (a ring, never a
	-- filled floor disc), so the brightest pixels of the held frame sit on the contact (gate3: 0.03 on the effect,
	-- the Director's green floor ring was brighter).
	local shock = mesh(cast, "RingTorus", ART.core, Enum.Material.Neon, nativeSize("RingTorus", 6))
	local shock2 = mesh(cast, "RingTorus", ART.lime, Enum.Material.Neon, nativeSize("RingTorus", 6))
	local heaveHot = {}
	for i = 1, #heave do
		heaveHot[i] = ownPart(cast, "block", Enum.Material.Neon, ART.core, nil, "beam")
	end
	local rim = acquire(cast, "CraterRim", { material = Enum.Material.Plastic, color = ART.complement, transparency = 0, outline = true, outlineColor = ART.dark, size = nativeSize("CraterRim", 18) })
	at(cast, inAt, function()
		shiftFx(cast, base + UP * 9, 22)
	end)
	at(cast, outAt, function()
		shiftFx(cast, base + UP * 8, 20)
	end)
	at(cast, C, function()
		for _, side in { -1, 1 } do
			local p = centre - dir * 3 + right(dir) * side * 4
			speciesBurst(cast, "StompCrater", { at = p, size = 34, color = { emissive = ART.saturated, dark = ART.complement } }, { "Impact", "BrickBurst" })
		end
		burst(cast, "Impact", "DustSkirt", { at = centre, size = 46, color = { dark = ART.dark, emissive = ART.saturated } })
		burst(cast, "Impact", "ImpactFlash", { at = centre + UP * 2, size = 18, color = { emissive = ART.lime } })
	end)
	element(cast, function(t)
		local pose = {}
		local beat = ramp(t, inAt + 0.05, R - 0.15) * (1 - ramp(t, R - 0.15, R - 0.08))
		local drum = math.sin((t - inAt) * 26) * beat
		local raise = ramp(t, R - 0.15, C - 0.05) * (1 - ramp(t, C - 0.05, C + 0.02))
		local slam = ramp(t, C - 0.05, C + 0.02) * (1 - ramp(t, outAt - 0.2, outAt))
		pose.Torso = pitch(-10 * raise + 42 * slam)
		-- gate3: raised straight up (165) the fists left the frame top at the held peak; 135 keeps them overhead in frame.
		pose.ArmL = pitch(55 * math.max(0, drum) + 135 * raise + 118 * slam)
		pose.ArmR = pitch(55 * math.max(0, -drum) + 135 * raise + 118 * slam)
		pose.ForeL, pose.ForeR = pitch(-40 * beat + 10 * raise), pitch(-40 * beat + 10 * raise)
		pose.Head = pitch(10 * raise - 15 * slam)
		pose.LegL, pose.LegR = pitch(-15 * slam), pitch(-15 * slam)
		pose.TailA = pitch(-20 * slam)
		local sc = shiftScale(t, inAt, outAt, 0.14) * SCALE
		local frames = drawForm(form, look(base, face) * CFrame.new(0, 0.8 * raise, 0), pose, sc)
		for side, h in fists do
			if h then
				local f = frames and frames["Fore" .. side]
				if not f or sc <= 0.02 then
					hide(h)
				else
					h:SetSize(nativeSize("FistGiantBrick", 4.4 * sc))
					h:PivotTo(f * CFrame.new(0, -6.0 * sc, 0) * CFrame.Angles(rad(-90), 0, 0))
				end
			end
		end
		for side, kp in knuckles do
			local f = frames and frames["Fore" .. side]
			if kp then
				if not f or sc <= 0.02 then
					kp.CFrame = PARK
				else
					local glow = 0.35 + 0.65 * math.max(raise, slam)
					kp.Size = Vector3.new(4.2, 1.6, 2.6) * sc * glow
					kp.CFrame = f * CFrame.new(0, -8.1 * sc, 0)
				end
			end
		end
		-- The studded slab ring heaves up round the impact and falls back.
		local up = ramp(t, C, C + 0.1) * (1 - ramp(t, C + 0.45, E - 0.15))
		for i, s in heave do
			if s then
				if up <= 0.01 then
					s.CFrame = PARK
				else
					local a = rad((i - 1) * (360 / #heave) + 10)
					local d = (dir * math.cos(a) + right(dir) * math.sin(a)).Unit
					local p = centre + d * 13
					s.Size = Vector3.new(5, 0.9, 6)
					s.CFrame = look(p, d) * CFrame.Angles(rad(-62 * up), 0, 0) * CFrame.new(0, 0.45, -3 + 3 * math.cos(rad(62 * up)))
				end
			end
			local hh = heaveHot[i]
			if hh then
				if up <= 0.01 or not s then
					hh.CFrame = PARK
				else
					-- the slab's lifted (outer) edge, white-hot where it broke from the floor
					hh.Size = Vector3.new(5.2, 1.1, 1.1)
					hh.CFrame = s.CFrame * CFrame.new(0, 0.2, -3)
				end
			end
		end
		for i, h in { shock, shock2 } do
			if h then
				local u = lin(t, C + (i - 1) * 0.06, C + 0.42 + (i - 1) * 0.06)
				if t < C + (i - 1) * 0.06 or u >= 1 then
					hide(h)
				else
					h:SetSize(nativeSize("RingTorus", 6 + 34 * smooth(u)))
					h:PivotTo(CFrame.new(centre + UP * (1.2 + 0.6 * i)))
					h:SetTransparency(0.15 + 0.85 * u * u)
				end
			end
		end
		if rim then
			if t < C then
				hide(rim)
			else
				local g = outBack(lin(t, C, C + 0.12))
				rim:SetSize(nativeSize("CraterRim", 18 * math.max(0.2, g)))
				rim:PivotTo(CFrame.new(centre))
				rim:SetTransparency(lin(t, E - 0.35, E))
			end
		end
		return t < E
	end)
end

-- ── Q Apex form: wolf, bear, elephant, then the tyrannosaur: roar ring, two craters, tail circle ─────
local Q_FORMS = { { "wolf", 1.05 }, { "bear", 14 / 8.4 * 0.95 }, { "elephant", 24 / 19 } }
local TREX = 5 -- the tyrannosaur's scale (authored 10 tall)

M.Q = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local reduced = qualityOf(cast) == "Reduced"
	local start = if cast.casterKind == "pet" then W + 0.25 else W + 0.05
	local base, dir = baseOf(cast, 4)
	local rightW = right(dir)
	-- Server shapes: part 1 the roar disc, parts 2-3 the footfalls, parts 4-6 the tail fans.
	local fpParts = (cast.fp and cast.fp.parts) or {}
	local function centreOf(i, fwd, side)
		local f = fpParts[i]
		if f and typeof(f.origin) == "Vector3" then
			return Vector3.new(f.origin.X, cast.floorY, f.origin.Z)
		end
		return cast.casterFloor + dir * fwd + rightW * side
	end
	local P0 = centreOf(1, 44, 0)
	local F1 = centreOf(2, 48, -10)
	local F2 = centreOf(3, 52, 10)
	local times = partTimes(cast)
	local stomp1 = (times[2] and times[2].at) or (C + 0.8)
	local stomp2 = (times[3] and times[3].at) or (C + 1.4)
	local tail0 = (times[4] and times[4].at) or (C + 2.0)
	local tail1 = ((times[6] and times[6].endsAt) or (C + 2.3)) + 0.15
	local shrinkAt = tail1 + 0.12
	local sitUntil = math.max(shrinkAt + 0.5, E - 0.35)
	hideWindow(cast, start + 0.03, E - 0.08)

	-- Wind-up: three ever bigger forms bound forward, each a faster shift (0.45, 0.4, 0.35 s), then the rise.
	local rexAt = R - 0.35
	local slots = { start, start + 0.45, start + 0.85, rexAt }
	local spots = { base + dir * 6, base + dir * 14, base + dir * 24 }
	local qForms = {}
	for i, q in Q_FORMS do
		local t0, t1 = slots[i], slots[i + 1]
		local kind, scale = q[1], q[2]
		local spot = spots[i]
		local form
		at(cast, t0, function()
			form = newForm(cast, kind)
			qForms[i] = form
			shiftFx(cast, spot + UP * (FORMS[kind].height * scale * 0.5), FORMS[kind].height * scale * 1.3)
		end)
		at(cast, t1 + 0.02, function()
			releaseForm(cast, form)
		end)
		element(cast, function(t)
			if t < t0 then
				return true
			end
			if t > t1 + 0.02 then
				return false
			end
			local u = lin(t, t0, t1)
			local pose = {}
			if kind == "wolf" then
				local ph = (t - t0) * 22
				pose.FLU, pose.FRU = pitch(30 * math.sin(ph)), pitch(30 * math.sin(ph + 0.7))
				pose.HLU, pose.HRU = pitch(-30 * math.sin(ph + 3)), pitch(-30 * math.sin(ph + 3.6))
				pose.Neck = pitch(15 * u)
			elseif kind == "bear" then
				local rear = spike(t, (t0 + t1) * 0.5, 0.15, 0.2)
				pose.Body = pitch(55 * rear)
				pose.HLU, pose.HRU = pitch(-55 * rear), pitch(-55 * rear)
				pose.FLU, pose.FRU = pitch(80 * rear), pitch(80 * rear)
			else
				local trumpet = ramp(t, t0 + 0.05, t1 - 0.05)
				pose.Trunk1, pose.Trunk2, pose.Trunk3 = pitch(-70 * trumpet), pitch(-50 * trumpet), pitch(-40 * trumpet)
				pose.Body = pitch(10 * trumpet)
				pose.FLU, pose.FRU = pitch(40 * trumpet), pitch(40 * trumpet)
			end
			local sc = shiftScale(t, t0, t1 - 0.08, 0.08) * scale
			drawForm(form, look(spot + dir * 4 * u, dir), pose, sc)
			return true
		end)
	end

	-- The tyrannosaur.
	local walk = unitFlat(F2 - F1, rightW)
	local roarFacing = unitFlat(walk * math.cos(rad(30)) - dir * math.sin(rad(30)), walk)
	local rex
	local rexRoot = P0 - roarFacing * (7 * TREX)
	at(cast, rexAt, function()
		-- Return 1 (lead, 2 Dec): at Reduced (60 own parts) the elephant still held its parts when the rex was built, so
		-- the rex came out with holes. Every earlier form is released first and the rex gets 24 parts of headroom.
		for _, f in qForms do
			releaseForm(cast, f)
		end
		rex = newForm(cast, "trex", 24)
		-- Measure where the jaws sit at the roar pose, so the roar leaves from over the disc's centre.
		local probe = drawForm(rex, CFrame.lookAt(Vector3.zero, roarFacing), { Neck = pitch(-18), Head = pitch(-8), Jaw = pitch(38), Torso = pitch(-6) }, TREX)
		if probe and probe.Jaw then
			rexRoot = P0 - flat((probe.Jaw * CFrame.new(0, 0, -1.5 * TREX)).Position)
		end
		shiftFx(cast, rexRoot + UP * 20, 60)
	end)
	-- Roar ring (upright band, an ellipse from the camera) with a white-hot lip on its top edge (return 1: Q Reduced
	-- brightest 0.19; the white floor ring under it was hidden by the wall).
	local ring = mesh(cast, "RingWall", ART.saturated, Enum.Material.Neon, nativeSize("RingWall", 10))
	local ringCore = mesh(cast, "RingTorus", ART.core, Enum.Material.Neon, nativeSize("RingTorus", 10))
	local roarPart = times[1] or { at = C, endsAt = C + 0.5 }
	-- Craters at the footfalls (CraterRim and a studded slab heave each).
	local craters = {}
	for i, F in { F1, F2 } do
		local c = { at = if i == 1 then stomp1 else stomp2, p = F }
		c.rim = acquire(cast, "CraterRim", { material = Enum.Material.Plastic, color = ART.complement, transparency = 0, outline = true, outlineColor = ART.dark, size = nativeSize("CraterRim", 20) })
		c.slabs = {}
		for j = 1, (if reduced then 3 else 6) do
			local s = ownPart(cast, "block", Enum.Material.Plastic, if j % 2 == 0 then ART.complement else ART.saturated, nil, "slab")
			if s and not isStand(s) then
				s.TopSurface = Enum.SurfaceType.Studs
			end
			c.slabs[j] = s
		end
		craters[i] = c
		at(cast, c.at, function()
			speciesBurst(cast, "StompCrater", { at = F, size = 60, color = { emissive = ART.saturated, dark = ART.complement } }, { "Impact", "BrickBurst" })
			burst(cast, "Impact", "DustSkirt", { at = F, size = 56, color = { dark = ART.dark, emissive = ART.saturated } })
		end)
	end
	-- Tail-circle wake: tangent green arches round the second footfall, lit as the tail passes.
	local wake = {}
	for i = 1, (if reduced then 6 else 10) do
		wake[i] = { main = mesh(cast, "CrescentThick", ART.saturated, Enum.Material.Neon, Vector3.new(12, 1.4, 12)), core = mesh(cast, "CrescentThin", ART.core, Enum.Material.Neon, Vector3.new(9, 0.7, 9)) }
	end
	local mongoose
	at(cast, shrinkAt, function()
		shiftFx(cast, F2 + UP * 20, 60)
	end)
	at(cast, shrinkAt + 0.28, function()
		releaseForm(cast, rex)
		rex = nil
		mongoose = newForm(cast, "mongoose")
		shiftFx(cast, F2 + UP * 2, 8)
	end)
	at(cast, C - 0.02, function()
		local jaw = rex and rex.jawWorld
		speciesBurst(cast, "RoarBlast", { at = jaw or (P0 + UP * 22), size = 90, direction = roarFacing, color = { emissive = ART.saturated, dark = ART.dark } }, { "Energy", "MuzzleFlare" })
		burst(cast, "Impact", "ShockRingGround", { at = P0, size = 80, color = { emissive = ART.lime, dark = ART.dark } })
	end)
	local trail = ownPart(cast, "block", Enum.Material.Neon, ART.lime, nil, "beam")

	element(cast, function(t)
		-- Tyrannosaur pose and root.
		if rex and not rex.dead then
			local pose = {}
			local rise = outBack(lin(t, rexAt, R))
			local sc = TREX * (0.48 + 0.52 * rise)
			if t > shrinkAt then
				sc = TREX * (1 - 0.9 * smooth(lin(t, shrinkAt, shrinkAt + 0.28)))
			end
			local roar = ramp(t, R - 0.12, C) * (1 - ramp(t, roarPart.endsAt + 0.1, roarPart.endsAt + 0.35))
			local shake = math.sin(t * 60) * roar
			-- Studio 2 Dec (gate2): after the roar the head rose back to ~42 and left the frame top during the walk and
			-- the tail circle (the gate's held Q frame). It now stays low: a stalking walk, then a crouched spin.
			local stalk = ramp(t, C + 0.3, C + 0.6)
			local crouch = ramp(t, tail0 - 0.5, tail0)
			pose.Neck = pitch(30 * (1 - ramp(t, R - 0.12, C)) - 18 * roar - 16 * stalk - 8 * crouch)
			pose.Head = pitch(-8 * roar + 1.5 * shake + 10 * stalk)
			pose.Jaw = pitch(38 * roar + 14 * crouch)
			pose.Torso = pitch(-6 * roar - 9 * stalk - 8 * crouch)
			pose.ArmL, pose.ArmR = pitch(-30 * roar), pitch(-30 * roar)
			-- Facing: the roar three-quarter to the camera, then the walk across, then round to the camera for the tail.
			local face = roarFacing:Lerp(walk, ramp(t, C + 0.4, C + 0.7))
			face = unitFlat(face, walk)
			-- Step 1 lands the left foot on F1, step 2 the right foot on F2.
			local sideW = right(walk)
			local r1 = F1 + sideW * (1.4 * TREX)
			local r2 = F2 - sideW * (1.4 * TREX)
			local s1 = ramp(t, stomp1 - 0.35, stomp1)
			local s2 = ramp(t, stomp2 - 0.4, stomp2)
			local root = rexRoot:Lerp(r1, s1):Lerp(r2, s2)
			local liftL = math.sin(math.pi * lin(t, stomp1 - 0.35, stomp1))
			local liftR = math.sin(math.pi * lin(t, stomp2 - 0.4, stomp2))
			pose.ThighL = pitch(35 * liftL)
			pose.ShinL = pitch(-30 * liftL)
			pose.ThighR = pitch(35 * liftR)
			pose.ShinR = pitch(-30 * liftR)
			local bob = -0.6 * TREX * 0.1 * (spike(t, stomp1, 0.03, 0.15) + spike(t, stomp2, 0.03, 0.15))
			-- The tail circle: the tail points along Turn(dir, 360 u) through the three fans.
			local sweepU = lin(t, tail0, tail1)
			if t >= tail0 - 0.5 then
				local toCam = -dir
				local preU = ramp(t, tail0 - 0.5, tail0)
				face = unitFlat(face:Lerp(toCam, preU), toCam)
				if t >= tail0 then
					local tailDir = turnFlat(dir, 360 * smooth(sweepU))
					face = -tailDir
				end
				pose.TailA = ang(-6, 0, 0)
				pose.TailB = ang(-4, 0, 0)
			end
			local frames = drawForm(rex, look(root, face) * CFrame.new(0, bob, 0), pose, sc)
			if frames and frames.Jaw then
				rex.jawWorld = (frames.Jaw * CFrame.new(0, 0, -1.5 * sc)).Position
			end
		end
		-- The roar ring expands on the server's sweep, 10 tall, white floor ring under it.
		local ru = lin(t, roarPart.at, roarPart.endsAt)
		-- rework 1 (r1off): the last quarter of the sweep carried the 10-tall wall through the camera foreground (Q
		-- Reduced held frame a green wall); it fades as its near edge closes on the caster (radius 30 -> 40).
		local rfade = (1 - lin(t, roarPart.endsAt + 0.05, roarPart.endsAt + 0.4)) * (1 - lin(40 * ru, 30, 40))
		if t < roarPart.at - 0.02 or rfade <= 0 then
			hide(ring)
			hide(ringCore)
		else
			local d = math.max(2, 2 * 40 * ru) -- the server's disc sweep front, linear from the centre (law 10)
			if ring then
				ring:SetSize(Vector3.new(d, 10, d))
				ring:PivotTo(CFrame.new(P0) * CFrame.Angles(0, t * 1.5, 0))
				ring:SetTransparency(1 - rfade)
			end
			if ringCore then
				ringCore:SetSize(Vector3.new(d * 1.01, 1.6, d * 1.01))
				ringCore:PivotTo(CFrame.new(P0 + UP * 9.7))
				ringCore:SetTransparency(1 - rfade)
			end
		end
		-- Craters.
		for _, c in craters do
			local up = ramp(t, c.at, c.at + 0.1) * (1 - ramp(t, c.at + 0.6, E - 0.2))
			if c.rim then
				if t < c.at then
					hide(c.rim)
				else
					c.rim:SetSize(nativeSize("CraterRim", 20 * math.max(0.2, outBack(lin(t, c.at, c.at + 0.12)))))
					c.rim:PivotTo(CFrame.new(c.p))
					c.rim:SetTransparency(lin(t, E - 0.5, E))
				end
			end
			for j, s in c.slabs do
				if s then
					if up <= 0.01 then
						s.CFrame = PARK
					else
						local a = rad((j - 1) * (360 / #c.slabs) + 20)
						local d = (dir * math.cos(a) + rightW * math.sin(a)).Unit
						s.Size = Vector3.new(6, 1.1, 7)
						s.CFrame = look(c.p + d * 13, d) * CFrame.Angles(rad(-58 * up), 0, 0) * CFrame.new(0, 0.55, -3.5 + 3.5 * math.cos(rad(58 * up)))
					end
				end
			end
		end
		-- Tail wake round the second footfall.
		local n = #wake
		for i, wv in wake do
			local ui = (i - 1) / n
			local born = tail0 + (tail1 - 0.15 - tail0) * ui
			local a = lin(t, born, born + 0.06)
			local fade = 1 - lin(t, born + 0.25, born + 0.7)
			if t < born or fade <= 0 then
				hide(wv.main)
				hide(wv.core)
			else
				local d = turnFlat(dir, 360 * ui)
				local p = F2 + d * 30
				local tangent = turnFlat(d, 90)
				local s = 0.3 + 0.7 * outBack(a)
				if wv.main then
					wv.main:SetSize(Vector3.new(12 * s, 1.4, 12 * s))
					wv.main:PivotTo(archFrame(p, tangent) * CFrame.Angles(0, rad(90), 0))
					wv.main:SetTransparency(1 - fade)
				end
				if wv.core then
					wv.core:SetSize(Vector3.new(9 * s, 0.7, 9 * s))
					wv.core:PivotTo(archFrame(p + tangent * 0.7, tangent) * CFrame.Angles(0, rad(90), 0))
					wv.core:SetTransparency(1 - fade)
				end
			end
		end
		-- The mongoose sits in the last footprint, then streaks back to the caster in a lime line.
		if mongoose and not mongoose.dead then
			local back = lin(t, sitUntil, sitUntil + 0.25)
			local caster = cast.casterFloor
			if cast.casterKind == "pet" and cast.model and cast.model.Parent then
				local ok, pv = pcall(cast.model.GetPivot, cast.model)
				if ok then
					caster = Vector3.new(pv.Position.X, cast.floorY, pv.Position.Z)
				end
			end
			local p = F2:Lerp(caster, smooth(back))
			local pose = { Body = pitch(32 * (1 - back)), HLU = pitch(-40 * (1 - back)), HRU = pitch(-40 * (1 - back)), Head = pitch(-10) }
			local sc = shiftScale(t, shrinkAt + 0.28, sitUntil + 0.15, 0.1)
			drawForm(mongoose, look(p, unitFlat(caster - F2, -dir)), pose, sc)
			if trail then
				if back > 0 and back < 1 then
					local a = F2 + UP * 1.5
					local b = p + UP * 1.5
					local len = (b - a).Magnitude
					trail.Size = Vector3.new(0.5, 0.5, math.max(0.2, len))
					trail.CFrame = CFrame.lookAt((a + b) * 0.5, b)
					trail.Transparency = back * 0.6
				else
					trail.CFrame = PARK
				end
			end
		end
		return t < E
	end)
end

-- ── The fifth strike ("True form"): the giant mongoose pounces on the strike's D-S and bites ─────────
local function trueForm(cast, strike)
	local fp = strike.footprint
	if type(fp) ~= "table" or typeof(fp.origin) ~= "Vector3" or type(strike.at) ~= "number" then
		return
	end
	local P = Vector3.new(fp.origin.X, cast.floorY, fp.origin.Z)
	local landAt = strike.at
	local leapAt = landAt - 0.42
	local outAt = landAt + 0.5
	-- Studio 2 Dec (gate1): leaping from the caster put the giant body and its tail through the follow camera (the
	-- held frames of M1fin, F and R were a grey-rust wall). It now leaps ACROSS the view (side-on, never toward the
	-- camera) from 16 studs to the right of the bite, and the bite (jaws) sits at least 12 ahead of the caster along
	-- the camera's view line, so a strike centred on the caster (the croc disc) is bitten on its far side.
	local view = unitFlat(cast.dir, Vector3.zAxis)
	local cam = Workspace.CurrentCamera
	if cam then
		view = unitFlat(cam.CFrame.LookVector, view)
	end
	local ahead = (P - cast.casterFloor):Dot(view)
	local B = if ahead < 12 then P + view * (12 - ahead) else P -- the bite point (jaws)
	local dir = -right(view) -- facing across the view, right to left
	local L = B - dir * (4.5 * 12 / 3.2) -- body root on landing: the jaws are ~4.5 units ahead of it
	local S = L - dir * 9 -- the leap starts to the right (gate2q: from 16 it hung off the frame edge)
	local SCALE = 12 / 3.2
	local mg
	at(cast, leapAt - 0.08, function()
		mg = newForm(cast, "mongoose")
		shiftFx(cast, S + UP * 6, 16)
		stats.strikes += 1
	end)
	local claws = {}
	for i = 1, 4 do
		claws[i] = mesh(cast, "ClawCut3", ART.saturated, Enum.Material.Neon, nativeSize("ClawCut3", 10))
	end
	at(cast, landAt, function()
		speciesBurst(cast, "StompCrater", { at = P, size = 40, color = { emissive = ART.lime, dark = ART.complement } }, { "Impact", "BrickBurst" })
		burst(cast, "Impact", "ImpactFlash", { at = P + UP * 4, size = 22, color = { emissive = ART.lime } })
	end)
	at(cast, outAt, function()
		shiftFx(cast, P + UP * 6, 18)
	end)
	element(cast, function(t)
		if mg and not mg.dead then
			local u = lin(t, leapAt, landAt)
			local p = S:Lerp(L, smooth(u)) + UP * (7 * math.sin(math.pi * u))
			local bite = ramp(t, landAt - 0.05, landAt + 0.04) * (1 - ramp(t, outAt - 0.1, outAt))
			local pose = {
				Body = pitch(-18 * math.sin(math.pi * u) - 10 * bite),
				FLU = pitch(60 * u * (1 - bite)),
				FRU = pitch(60 * u * (1 - bite)),
				HLU = pitch(-50 * u),
				HRU = pitch(-50 * u),
				Neck = pitch(-25 * bite),
				Head = pitch(-20 * bite),
				TailA = pitch(25 * u),
			}
			local sc = shiftScale(t, leapAt - 0.08, outAt, 0.1) * SCALE
			drawForm(mg, look(p, dir), pose, sc)
		end
		for i, h in claws do
			if h then
				local a = lin(t, landAt - 0.02, landAt + 0.06)
				local fade = 1 - lin(t, landAt + 0.2, landAt + 0.55)
				if t < landAt - 0.02 or fade <= 0 then
					hide(h)
				else
					local d = turnFlat(dir, 45 + (i - 1) * 90)
					h:SetSize(nativeSize("ClawCut3", 10 * (0.4 + 0.6 * outBack(a))))
					h:PivotTo(look(P + d * 7 + UP * 5, d))
					h:SetTransparency(1 - fade)
				end
			end
		end
		return t < outAt + 0.2
	end)
end

-- ── The armed cue: the run on the caster's own tail (one lime ring per form; white and spinning armed) ─
local CUE_RING = Vector3.new(0.18, 1.5, 1.5)

local function cueKey(userId, kind, speciesId)
	return tostring(userId) .. ":" .. tostring(kind) .. ":" .. tostring(speciesId)
end

local function updateCue(cast, seq)
	if type(seq) ~= "table" then
		return
	end
	local key = cueKey(cast.userId, cast.casterKind, cast.speciesId)
	local cue = cues[key]
	if not cue then
		cue = { userId = cast.userId, kind = cast.casterKind, speciesId = cast.speciesId, parts = {} }
		cues[key] = cue
	end
	cue.forms = tonumber(seq.forms) or 0
	cue.armed = seq.armed == true
	cue.untilAt = serverNow() + 12
	cue.castId = cast.id
end

local function cueParts(cue)
	if #cue.parts == 0 then
		for i = 1, 4 do
			local p = Instance.new("Part")
			p.Name = "ShifttailCue" .. i
			p.Shape = Enum.PartType.Cylinder
			p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
			p.Size = CUE_RING
			p.Parent = getFolder()
			cue.parts[i] = p
		end
	end
	return cue.parts
end

local function dropCue(key, cue)
	for _, p in cue.parts do
		p:Destroy()
	end
	cues[key] = nil
end

local function stepCues()
	local now = serverNow()
	local active = 0
	for key, cue in cues do
		if now > (cue.untilAt or 0) or ((cue.forms or 0) <= 0 and not cue.armed) then
			dropCue(key, cue)
			continue
		end
		-- Where to draw: the pet's tail bones (hidden while a form stands in), or round the avatar's hand.
		local anchors = nil
		local hidden = false
		if cue.kind == "pet" then
			local model = companion(cue.userId, cue.speciesId)
			if model then
				hidden = hiddenModels[model] ~= nil
				local rig = rigFor(model)
				if rig and rig.kind == "bones" and rig.tail[1] and rig.tail[2] and rig.tail[3] then
					local a = rig.tail[1].TransformedWorldCFrame
					local b = rig.tail[2].TransformedWorldCFrame
					local c = rig.tail[3].TransformedWorldCFrame
					anchors = { a, a:Lerp(b, 0.5), b, b:Lerp(c, 0.6) }
				else
					local ok, pv = pcall(model.GetPivot, model)
					if ok then
						local back = pv * CFrame.new(0, 0.8, 2.2)
						anchors = { back, back * CFrame.new(0, 0, 0.6), back * CFrame.new(0, 0, 1.2), back * CFrame.new(0, 0, 1.8) }
					end
				end
			end
		else
			local fake = { casterKind = "avatar", userId = cue.userId, speciesId = cue.speciesId, casterFloor = Vector3.zero }
			local hand = socketOf(fake)
			if hand and hand.Magnitude > 0 then
				anchors = {}
				for i = 1, 4 do
					local a = now * 3 + i * math.pi * 0.5
					anchors[i] = CFrame.new(hand + Vector3.new(math.cos(a) * 1.4, 0.4 + 0.25 * i, math.sin(a) * 1.4)) * CFrame.Angles(0, -a, 0)
				end
			end
		end
		local parts = cueParts(cue)
		for i, p in parts do
			if not anchors or hidden then
				p.CFrame = PARK
			else
				local lit = cue.armed or i <= (cue.forms or 0)
				local pulse = if cue.armed then 1 + 0.25 * math.sin(now * 14 + i) else 1
				local cf = anchors[i] * CFrame.Angles(0, if cue.armed then now * 8 else 0, 0)
				p.Size = CUE_RING * Vector3.new(1, pulse, pulse) * (if lit then 1 else 0.8)
				p.Color = if cue.armed then ART.core elseif lit then ART.lime else ART.dark
				p.Material = if lit then Enum.Material.Neon else Enum.Material.SmoothPlastic
				p.CFrame = cf
				p.Transparency = 1 - warningOpacity(cf.Position, true) * (if lit then 1 else 0.7)
			end
		end
		active += 1
	end
	stats.armedCues = active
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
	local seq = type(hook.sequence) == "table" and hook.sequence or nil
	local cast = {
		id = payload.castId,
		k = k,
		payload = payload,
		slot = k.slot,
		beat = k.beat,
		finisher = k.finisher,
		fp = fp,
		parts = partsInfo,
		seq = seq,
		strike = seq and seq.fired and type(seq.strike) == "table" and seq.strike or nil,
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
	updateCue(cast, seq)
	local script_ = M[cast.slot]
	if script_ then
		local ok, err = pcall(script_, cast)
		if not ok then
			warn("[S40] " .. tostring(cast.slot) .. ": " .. tostring(err))
		end
	end
	if cast.strike then
		local ok, err = pcall(trueForm, cast, cast.strike)
		if not ok then
			warn("[S40] strike: " .. tostring(err))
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
					warn("[S40] event: " .. tostring(err))
				end
			end
			for i = #cast.elements, 1, -1 do
				local ok, alive = pcall(cast.elements[i], t)
				if not ok then
					warn("[S40] element: " .. tostring(alive))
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
	local cast = payload.castId and casts[payload.castId]
	if not cast then
		return
	end
	if (kind == "CastResolved" and payload.outcome == "canceled") or kind == "CastRejected" then
		endCast(cast)
	end
end

local MESHES = { "ClawCut3", "CrescentThin", "CrescentThick", "BladeSickle", "RingTorus", "RingWall", "FeatherBlade", "FistGiantBrick", "CraterRim", "BrickChunk" }

local started = false
function Species.Start()
	if started then
		return
	end
	started = true
	local net = ReplicatedStorage:WaitForChild("EchowingNet")
	local remote = net:WaitForChild("CastFX")
	remote.OnClientEvent:Connect(onEvent)
	-- The pet performance (and the hide while a beast form stands in) is written just before render, after
	-- PetController's pose and BodyPlanPose. The avatar's body belongs to the universal avatar cast clip: S40 writes no
	-- avatar joints and never hides the avatar; its forms spring out ahead of the hand.
	RunService:BindToRenderStep("ShifttailCastPose", Enum.RenderPriority.Character.Value + 2, function()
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
			{ SPECIES_LIB, "ShiftBurst" }, { SPECIES_LIB, "PloughSpray" }, { SPECIES_LIB, "RoarBlast" }, { SPECIES_LIB, "StompCrater" },
			{ "Energy", "Starburst" }, { "Energy", "SparkShower" }, { "Energy", "MuzzleFlare" },
			{ "Impact", "ImpactFlash" }, { "Impact", "DustSkirt" }, { "Impact", "SkidDust" }, { "Impact", "RubbleSpray" },
			{ "Impact", "BrickBurst" }, { "Impact", "ShockRingGround" },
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

local studioOwner = IS_STUDIO and localPlayer and localPlayer:FindFirstChild("ShifttailStudioBridge")
if not studioOwner then
	Species.Start()
	if IS_STUDIO and localPlayer then
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "ShifttailStudioBridge"
		bridge.OnInvoke = function(command, args)
			if command == "debug" then
				return Species.Debug()
			elseif command == "bench" then
				-- Cost of one pet re-pose (the E paw before the shift), averaged over `n` calls on a live S40 pet.
				local model = companion(localPlayer.UserId, KIT_ID)
				if not model then
					return { error = "no S40 companion" }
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
