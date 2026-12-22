--!nonstrict
-- S31 Blueflash species hero layers (pet ability overhaul, Phase 4 batch 4 test pet). Loaded by CastDirector's
-- species loader. Template seam: S13 Haildrum (skinned body-plan rig). Decisions:
-- D:\Roblox\SuperheroPets\ability\S31\PROGRESS.md ("Decisions").
--
-- Self-starting: listens to EchowingNet.CastFX itself and acts only while ReplicatedStorage.AbilityOverhaul is true
-- and only for casts whose abilityKit.kitId == "S31". The Cast Director draws the shared spectacle stack; this module
-- draws Blueflash's own: lantern clusters, the beacon rail and its rockets, the blackout and starburst, the arc walls
-- and burned silhouettes, the night swarm, every held LIGHT on its enemy until its flash, the species Niagara layers
-- and the pet performance (re-posed at RenderPriority Character+2, after PetController and BodyPlanPose).
--
-- Hook "Delay" (server op `delay`): parts land lights, flashes strike them. The server announces each light as a Mark
-- CastVerb { phase = "apply", delay = true, light, lights } on an enemy and each flash as { phase = "detonate",
-- delay = true, lights = n, ids, damage | skipped }. Lights are drawn from those events, so what the player sees on an
-- enemy is exactly what will strike it; the pops land on the server's flash frame (law 10). Flash times ride in
-- abilityKit.hook.delay.flashes.
--
-- Every element runs on CastDirector.Clock(castId) and the server's part times; casts end on the cast clock (G19).
-- Pool geometry is acquired under the castId and quality, so the Director's End frees it. Every species part fades
-- through GroundReaction's warning factor (law 11, S13 per-part pass plus the S30/S39 probe-plan test, G16).
--
-- Niagara: shared /Game/AbilityLib Energy and Impact effects plus four species systems from
-- /Game/AbilityLib/Species/S31 (NS_LanternPop, NS_RocketBurst for E, NS_FireflyField and NS_FieldFlash for Q),
-- registered by the generated Vfx/S31BlueflashNiagara module as library "Blueflash" once baked.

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
local MeshKit = (function()
	local m = Shared:WaitForChild("Vfx"):FindFirstChild("MeshKit")
	local ok, kit = pcall(require, m)
	return if ok then kit else nil
end)()
local BodyPlanPose = require(Shared:WaitForChild("Pets"):WaitForChild("BodyPlanPose"))

-- The generated species library (absent until the first bake is uploaded; every species burst is pcall-guarded and
-- the shared layers carry the move meanwhile).
do
	local vfx = Shared:FindFirstChild("Vfx")
	local generated = vfx and vfx:FindFirstChild("S31BlueflashNiagara")
	if generated then
		-- The generated module only returns its entries; register them as AbilityLibrary.Blueflash (S05 pattern).
		-- Studio phase 2 Dec, gate run 1: without this every species burst fell back to the shared stand-ins.
		local ok, entries = pcall(require, generated)
		if ok and type(entries) == "table" and next(entries) ~= nil then
			Library.Blueflash = Library.Blueflash or entries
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

local KIT_ID = "S31"
-- Species art palette: warm white-gold core, firefly chartreuse, night blue dark (never near-black), lantern amber.
local ART = {
	core = Color3.fromRGB(255, 250, 214),
	saturated = Color3.fromRGB(186, 255, 58),
	dark = Color3.fromRGB(16, 28, 74),
	complement = Color3.fromRGB(255, 184, 52),
}
local SPECIES_LIB = "Blueflash"
local UP = Vector3.yAxis
local rad = math.rad
local clamp = math.clamp
local localPlayer = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local ENEMY_TAG = "BatEnemy"

local Species = {}

-- ── State ────────────────────────────────────────────────────────────────────────────────────────
local casts = {} -- castId -> cast
local lights = {} -- light id -> { id, cast, enemyId, model, part, slot, seed, landedAt, popAt, skipped }
local folder
local partFree = {}
local stats = {
	casts = 0, active = 0, peakOwnParts = 0, ownParts = 0, poseMicros = 0, poseFrames = 0, poseMaxMicros = 0,
	law11Faded = 0, lightsLanded = 0, lightsPopped = 0, lightsSkipped = 0, lightsLive = 0, flashes = 0,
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

local function standFactor(stand, floorY)
	-- Legacy-29 P2 (11 Dec): a kit stand-in answers CFrame/Size with its logical box, but the mesh drawn for it is
	-- re-axed (BeamCylinder long axis on Y) or grown (SphereShell to the box's largest side). The gate's probe tests the
	-- drawn MeshPart (bottom = Position.Y - Size.Y / 2), so test every drawn mesh, as L07/L17's law11Part does (r2 crowd
	-- streak 5 Full / 3 Reduced on SphereShell and BeamCylinder against the base's 1).
	local f = 1
	for _, h in rawget(stand, "_d").hs do
		if not h.released and h.Part and h.Part.Position.Y > -1000 then
			f = math.min(f, partFactor(h.Part, floorY))
		end
	end
	return f
end

local function law11Part(part, floorY)
	local rec = law11Own[part]
	if rec and part.Transparency == rec.applied then
		part.Transparency = rec.base -- its element did not set it this frame
	end
	local f = if part.Transparency >= 1 then 1 elseif typeof(part) == "table" then standFactor(part, floorY) else partFactor(part, floorY)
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

-- ── Folder and own parts (motes, lanterns, posts, silhouettes) ───────────────────────────────────────
local function getFolder()
	if folder and folder.Parent then
		return folder
	end
	folder = Workspace:FindFirstChild("BlueflashFx")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "BlueflashFx"
		folder.Parent = Workspace
	end
	return folder
end

local PARK = CFrame.new(0, -4096, 0)
local SHAPES = { disc = Enum.PartType.Cylinder, ball = Enum.PartType.Ball, block = Enum.PartType.Block }

-- ── Kit stand-ins (soft-hero retrofit G03) ───────────────────────────────────────────────────────
-- ownPart(..., kit) returns a stand-in with the Part fields the elements write (Size, CFrame, Transparency, Color,
-- Material) and read (Position), forwarded to pooled kit meshes fitted to the same box. No element's motion changes.
-- Without MeshKit, or when the pool refuses, it is the old plain part.
--   orb      SphereShell (Neon motes, glows)            beam  BeamCylinder along the box's long axis (flares, posts)
--   pane     GlassPane, Neon (light walls)               none  absorbs writes (a lantern cap: the Lantern has one)
--   lantern  Lantern (palette dark frame, outlined) + LanternGlow (the old body's colour), sharing the base pivot
local plainPart -- defined below (the old ownPart)
local KIT_MESH = { orb = "SphereShell", beam = "BeamCylinder", pane = "GlassPane" }
local STAND_FIELDS = { Size = true, CFrame = true, Transparency = true, Color = true, Material = true }
local Stand = {}

local function longY(cf, size)
	if size.Y >= size.X and size.Y >= size.Z then
		return cf, size
	elseif size.X >= size.Z then
		return cf * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(size.Y, size.X, size.Z)
	end
	return cf * CFrame.Angles(math.pi / 2, 0, 0), Vector3.new(size.X, size.Z, size.Y)
end

local function standPlace(h, name, cf, size, t)
	if not h or h.released then
		return
	end
	h:SetSize(size)
	h:PivotTo(cf * CFrame.new(MeshKit.PivotLocal(name, size)))
	h:SetTransparency(t)
end

local function standApply(d)
	if d.kit == "none" then
		return
	end
	local cf, size, t = d.CFrame, d.Size, d.Transparency
	if t >= 0.995 or cf == PARK then
		for _, h in d.hs do
			if not h.released then
				h:SetTransparency(1)
			end
		end
		return
	end
	if d.kit == "lantern" then
		-- The Lantern's box: the old body's footprint, 15% taller (its cap and ring), standing on the body's bottom.
		local H = size.Y * 1.15
		local base = cf * CFrame.new(0, -size.Y * 0.5, 0)
		local lsize = Vector3.new(0.74, 1, 0.74) * H
		local frame, glow = d.hs[1], d.hs[2]
		if frame and not frame.released then
			frame:SetSize(lsize)
			frame:PivotTo(base)
			frame:SetTransparency(t)
		end
		if glow and not glow.released then
			glow:SetSize(MeshKit.SizeFor("LanternGlow", H * 0.73 * 1.15)) -- 15% over the inlay rule: the lit lantern carried the old block's glow
			glow:PivotTo(base)
			glow:SetTransparency(t)
		end
		return
	end
	local name = KIT_MESH[d.kit]
	local mcf, msize = cf, size
	if d.kit == "orb" then
		msize = Vector3.one * math.max(size.X, size.Y, size.Z) * 1.02
	elseif d.kit == "beam" then
		mcf, msize = longY(cf, size)
		local w = math.max(msize.X, msize.Z)
		msize = Vector3.new(w * 1.05, msize.Y, w * 1.05)
	elseif d.kit == "pane" then
		msize = Vector3.new(size.X, size.Y, math.max(0.3, size.Z))
	end
	standPlace(d.hs[1], name, mcf, msize, t)
end

Stand.__index = function(self, k)
	local d = rawget(self, "_d")
	if k == "Position" then
		return d.CFrame.Position
	elseif STAND_FIELDS[k] then
		return d[k]
	end
	return Stand[k]
end

Stand.__newindex = function(self, k, v)
	local d = rawget(self, "_d")
	if not STAND_FIELDS[k] or d[k] == v then
		return
	end
	d[k] = v
	if k == "Color" then
		-- the lantern's frame keeps the palette dark; its glow takes the body colour
		local h = if d.kit == "lantern" then d.hs[2] else d.hs[1]
		if h and not h.released then
			h.Part.Color = v
		end
		return
	elseif k == "Material" then
		if d.kit == "beam" and d.hs[1] and not d.hs[1].released then
			d.hs[1].Part.Material = v
		end
		return
	end
	standApply(d)
end

function Stand.Release(self)
	for _, h in rawget(self, "_d").hs do
		if not h.released then
			pcall(function()
				h:Release()
			end)
		end
	end
end

local function standAcquire(cast, name, opts)
	opts.castId = cast.id
	opts.quality = qualityOf(cast)
	opts.lifetime = 120
	opts.cframe = PARK
	local ok, h = pcall(Pool.Acquire, name, opts)
	if (not ok or not h) and name == "SphereShell" then
		-- Legacy-29 P2 (11 Dec): the Q firefly swarm and field outgrow the cast's 120 pool parts; the overflow orbs take
		-- a second pool id (the S24 Q sky precedent) instead of falling back to plain Neon balls. One mesh per old ball,
		-- so the part count stays the base's. Released per stand-in in freeOwn.
		opts.castId = tostring(cast.id) .. "#swarm"
		ok, h = pcall(Pool.Acquire, name, opts)
	end
	return if ok then h else nil
end

local function ownPart(cast, shape, material, color, extra, kit)
	if kit and MeshKit then
		local cap = (if qualityOf(cast) == "Reduced" then 40 else 90) + (extra or 0)
		if cast.ownCount >= cap then
			return nil
		end
		local d = { kit = kit, hs = {}, Size = Vector3.one, CFrame = PARK, Transparency = 0, Color = color or Color3.new(1, 1, 1),
			Material = material or Enum.Material.Neon }
		local okAll = true
		if kit == "lantern" then
			local pal = cast.palette
			local frameColour = if pal then pal.dark:Lerp(pal.complement, 0.3) else Color3.new(0.2, 0.2, 0.25)
			local frame = standAcquire(cast, "Lantern", { color = frameColour, transparency = 1 })
			local glow = frame and standAcquire(cast, "LanternGlow", { material = Enum.Material.Neon, color = d.Color, outline = false, transparency = 1 })
			if frame then
				table.insert(d.hs, frame)
			end
			if glow then
				table.insert(d.hs, glow)
			end
			okAll = frame ~= nil and glow ~= nil
		elseif kit ~= "none" then
			local h = standAcquire(cast, KIT_MESH[kit], { material = Enum.Material.Neon, color = d.Color, outline = false, transparency = 1 })
			if h then
				if d.Material ~= Enum.Material.Neon then
					h.Part.Material = d.Material
				end
				table.insert(d.hs, h)
			end
			okAll = h ~= nil
		end
		if okAll then
			local self = setmetatable({ _d = d }, Stand)
			cast.ownCount += 1
			stats.ownParts += 1
			stats.peakOwnParts = math.max(stats.peakOwnParts, stats.ownParts)
			table.insert(cast.own, self)
			return self
		end
		for _, h in d.hs do
			pcall(function()
				h:Release()
			end)
		end
	end
	return plainPart(cast, shape, material, color, extra)
end

function plainPart(cast, shape, material, color, extra)
	-- `extra` raises the cap for the held-light motes, which have their own budget (MOTES_PER_CAST): Q's swarm used
	-- 81 of the 90 before any light landed, so most held lights drew nothing (lead condition 5).
	local cap = (if qualityOf(cast) == "Reduced" then 40 else 90) + (extra or 0)
	if cast.ownCount >= cap then
		return nil
	end
	local list = partFree[shape]
	local part = list and table.remove(list)
	if not part then
		part = Instance.new("Part")
		part.Shape = SHAPES[shape] or Enum.PartType.Block
		part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
		part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		part.Parent = getFolder()
	end
	part:SetAttribute("Shape", shape)
	part.Material = material or Enum.Material.Neon
	part.Color = color or Color3.new(1, 1, 1)
	part.Transparency = 0
	part.CFrame = PARK
	cast.ownCount += 1
	stats.ownParts += 1
	stats.peakOwnParts = math.max(stats.peakOwnParts, stats.ownParts)
	table.insert(cast.own, part)
	return part
end

local function freeOwn(cast)
	for _, part in cast.own do
		law11Own[part] = nil
		if getmetatable(part) == Stand then
			part:Release()
		elseif part:GetAttribute("Shape") == "silhouette" then
			part:Destroy()
		else
			part.CFrame = PARK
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
-- Cast performance (BlueflashRig, hexapod; skinned body-plan seam from S13)
-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Channels (model space, the firefly faces -Z): +X pitch lifts the front and lowers the rear, so +X on Lantern
-- (the Abdomen, behind) drops the lantern and -X flicks it up. Legs: `leg(side, swing, lift)` takes forward swing
-- and upward lift in degrees and signs them per side (left legs sit at -X: forward = -Y yaw, lift = -Z roll).
-- Retarget is a map edit (B6, H3): channel -> { { bone, weight } }.
local BONE_MAP = {
	Body = { { "Body", 1 } },
	Head = { { "Head", 1 } },
	Lantern = { { "Abdomen", 1 } },
	ForeL = { { "ArmL", 0.7 }, { "ForearmL", 0.3 } },
	ForeR = { { "ArmR", 0.7 }, { "ForearmR", 0.3 } },
	MidL = { { "MidL", 0.8 }, { "MidLowerL", 0.2 } },
	MidR = { { "MidR", 0.8 }, { "MidLowerR", 0.2 } },
	HindL = { { "HindL", 0.8 }, { "HindLowerL", 0.2 } },
	HindR = { { "HindR", 0.8 }, { "HindLowerR", 0.2 } },
}
-- Atlas / native fallback (rigs land mid-batch): channel -> group name.
local GROUP_MAP = { Body = "Body", Head = "Head", Lantern = "Abdomen", ForeL = "ArmL", ForeR = "ArmR", MidL = "MidL", MidR = "MidR", HindL = "HindL", HindR = "HindR" }
local GROUP_ORDER = { "Body", "Head", "Abdomen", "ArmL", "ArmR", "MidL", "MidR", "HindL", "HindR" }

local function leg(side, swing, lift)
	local s = if side == "L" then -1 else 1
	return CFrame.Angles(0, rad(swing * s), rad(lift * s))
end

local function pitch(deg)
	return CFrame.Angles(rad(deg), 0, 0)
end

local function legs(out, swingF, liftF, swingM, liftM, swingH, liftH)
	out.ForeL, out.ForeR = leg("L", swingF, liftF), leg("R", swingF, liftF)
	out.MidL, out.MidR = leg("L", swingM, liftM), leg("R", swingM, liftM)
	out.HindL, out.HindR = leg("L", swingH, liftH), leg("R", swingH, liftH)
end

-- Pet performance: deltas per channel at cast time t. Every move is led by the lantern (Abdomen).
local function performPet(cast, t)
	local info = cast.info
	local W, R, C = info.windupAt, info.releaseAt, info.contactAt
	local E = info.tailUntil
	local out = {}
	local env = ramp(t, W, W + 0.08) * (1 - ramp(t, E - 0.35, E))
	if env <= 0 then
		return out
	end
	local slot = cast.slot
	if slot == "M1" then
		-- Tuck the lantern under over the wind-up, snap it up at release; a smaller pump on the pop.
		local beat = cast.beat or 1
		local tuck = ramp(t, W, R) * (1 - ramp(t, R, R + 0.06))
		local snap = ramp(t, R, R + 0.06) * (1 - ramp(t, R + 0.2, R + 0.45))
		local pop = spike(t, cast.flashAt or (C + 0.5), 0.05, 0.25)
		out.Lantern = pitch(24 * tuck - 34 * snap + 10 * pop)
		out.Head = pitch(-8 * tuck + 6 * snap)
		local turn = if beat == 1 then -12 elseif beat == 2 then 0 else 0
		local rear = if beat == 3 then 14 else 4
		out.Body = CFrame.new(0, -0.15 * tuck + 0.1 * snap, 0) * pitch(rear * snap) * CFrame.Angles(0, rad(turn * snap), 0)
		local lift = if beat == 2 then 22 else 12
		legs(out, 10 * snap, lift * snap, 0, 0, -4 * snap, -6 * tuck)
	elseif slot == "E" then
		-- Front legs plant, the body rears and the lantern lifts high and back; at release it sweeps level down the
		-- lane; four lantern flicks as the pairs fire near to far.
		local rearUp = ramp(t, W, R - 0.05)
		local sweep = ramp(t, R - 0.05, R + 0.2)
		local hold = 1 - ramp(t, E - 0.6, E - 0.1)
		local flick = 0
		for _, f in cast.flashTimes do
			flick = math.max(flick, spike(t, f, 0.05, 0.12))
		end
		out.Body = CFrame.new(0, 0.35 * rearUp * (1 - sweep * 0.6) * hold, 0.2 * rearUp) * pitch((22 * rearUp * (1 - sweep) + 6 * sweep) * hold)
		out.Lantern = pitch((-38 * rearUp * (1 - sweep) + 12 * sweep - 16 * flick) * hold)
		out.Head = pitch((10 * rearUp - 14 * sweep) * hold)
		legs(out, (16 * rearUp - 10 * sweep) * hold, (-6 * rearUp + 8 * flick) * hold, 4 * rearUp * hold, 0, -8 * rearUp * hold, 4 * rearUp * hold)
	elseif slot == "F" then
		-- Crouch and fold (light going out), vanish; on arrival the legs splay and the lantern flares up.
		local mv = cast.k.movement
		local start = (type(mv) == "table" and mv.start) or R
		local finish = (type(mv) == "table" and mv.finish) or (R + 0.08)
		local crouch = ramp(t, W, start) * (1 - ramp(t, finish, finish + 0.05))
		local flare = ramp(t, finish, finish + 0.07) * (1 - ramp(t, finish + 0.45, E - 0.1))
		local pop = spike(t, cast.flashAt or (C + 0.3), 0.04, 0.2)
		out.Body = CFrame.new(0, -0.45 * crouch + 0.2 * flare, 0) * pitch(-6 * crouch + 12 * flare + 6 * pop)
		out.Lantern = pitch(18 * crouch - 36 * flare - 12 * pop)
		out.Head = pitch(-10 * crouch + 10 * flare)
		legs(out, -6 * crouch + 8 * flare, -14 * crouch + 22 * flare, 0, -12 * crouch + 18 * flare, 4 * crouch, -10 * crouch + 14 * flare)
	elseif slot == "R" then
		-- Lantern drawn back and down, body leaning back; two hard flicks a quarter second apart, each with a recoil.
		local draw = ramp(t, W, C - 0.03) * (1 - ramp(t, C - 0.03, C + 0.02))
		local f1 = spike(t, C, 0.03, 0.2)
		local f2 = spike(t, cast.flashAt or (C + 0.25), 0.03, 0.3)
		local settle = 1 - ramp(t, E - 0.5, E - 0.05)
		out.Body = CFrame.new(0, -0.1 * draw, 0.3 * draw + 0.15 * f2) * pitch((8 * draw - 5 * f1 + 12 * f2) * settle)
		out.Lantern = pitch((22 * draw - 34 * f1 - 46 * f2) * settle)
		out.Head = pitch((-6 * draw + 8 * f1 + 12 * f2) * settle)
		legs(out, (6 * draw - 8 * f2) * settle, (8 * f1 + 14 * f2) * settle, 0, (10 * draw + 6 * f2) * settle, -6 * draw * settle, 8 * draw * settle)
	elseif slot == "Q" then
		-- Rears near-vertical with the lantern raised to the sky; three synchronised lantern pumps, each bigger;
		-- the full flare on the flash; down again in the tail.
		local rise = ramp(t, W, W + 0.85)
		local down = ramp(t, (cast.flashAt or C + 3.1) + 0.25, E - 0.1)
		local pulse = 0
		for i, p in cast.pulseTimes or {} do
			pulse = math.max(pulse, spike(t, p, 0.18, 0.4) * (0.55 + 0.22 * i))
		end
		local flare = spike(t, cast.flashAt or (C + 3.1), 0.06, 0.35)
		local up = rise * (1 - down)
		out.Body = CFrame.new(0, 0.6 * up, 0.3 * up) * pitch(34 * up + 6 * flare)
		out.Lantern = pitch(-18 * up + 12 * pulse - 20 * flare)
		out.Head = pitch(14 * up + 4 * pulse)
		legs(out, 20 * up + 6 * pulse, 30 * up + 10 * pulse + 10 * flare, 6 * up, 10 * up + 8 * flare, -4 * up, 6 * up + 6 * flare)
	end
	if env < 1 then
		for k, v in out do
			out[k] = CFrame.identity:Lerp(v, env)
		end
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
	rig.lantern = bones.CastOrigin or bones.Abdomen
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

local function performPets()
	local started = os.clock()
	local owner = {}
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
	if any then
		local micros = (os.clock() - started) * 1e6
		stats.poseMicros += micros
		stats.poseFrames += 1
		stats.poseMaxMicros = math.max(stats.poseMaxMicros, micros)
	end
end

-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Shared pieces
-- ════════════════════════════════════════════════════════════════════════════════════════════════

-- The cast socket: the pet's lantern (CastOrigin bone on the Abdomen) or the avatar's hand.
local function socketOf(cast)
	if cast.casterKind == "pet" then
		local model = cast.model or companion(cast.userId, cast.speciesId)
		cast.model = model
		if model then
			local rig = rigFor(model)
			local bone = rig and rig.kind == "bones" and rig.lantern
			if bone then
				return bone.TransformedWorldCFrame.Position
			end
			local att = model:FindFirstChild("CastOrigin", true)
			if att and att:IsA("Attachment") then
				return att.WorldPosition
			end
			local ok, pivot = pcall(model.GetPivot, model)
			if ok then
				return pivot.Position + UP * 2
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

-- The lantern glow: a species part on the lantern (pet) or the hand (avatar), sized by `intensity(t)`.
-- Never a rig edit: an own Neon ball that follows the socket every frame.
local function lanternGlow(cast, intensity, untilAt)
	local pal = cast.palette
	local core = ownPart(cast, "ball", Enum.Material.Neon, pal.core, nil, "orb")
	local halo = ownPart(cast, "ball", Enum.Material.Neon, pal.saturated, nil, "orb")
	element(cast, function(t)
		local k = intensity(t)
		local p = socketOf(cast)
		if core then
			core.Size = Vector3.one * (0.5 + 0.9 * k)
			core.CFrame = CFrame.new(p)
			core.Transparency = if k <= 0.02 then 1 else 0.05
		end
		if halo then
			halo.Size = Vector3.one * (1.1 + 2.2 * k)
			halo.CFrame = CFrame.new(p)
			halo.Transparency = if k <= 0.02 then 1 else 0.45 + 0.3 * (1 - k)
		end
		return t < untilAt
	end)
end

-- A drifting mote: flies from `from` to `to` over [t0, t1] on an arc, then drifts and flickers about `to`.
local function moteAt(from, to, t, t0, t1, seed, drift)
	local u = smooth(lin(t, t0, t1))
	local mid = from:Lerp(to, 0.5) + UP * (2 + (to - from).Magnitude * 0.15)
	local a = from:Lerp(mid, u)
	local b = mid:Lerp(to, u)
	local p = a:Lerp(b, u)
	if t > t1 then
		local s = t - t1
		p += Vector3.new(math.sin(s * 1.7 + seed * 6.1) * drift, math.sin(s * 2.3 + seed * 3.7) * drift * 0.6 + s * 0.8, math.cos(s * 1.9 + seed * 4.3) * drift)
	end
	return p
end

-- A popping firework shell at `p`: a crossed pair of comic stars (never one flat camera card), radial spikes,
-- the species pop sheet and a night-blue smoke puff behind. `size` is the burst diameter in studs.
local function shell(cast, p, size, t0, opts)
	opts = opts or {}
	local pal = cast.palette
	local reduced = qualityOf(cast) == "Reduced"
	local stars = {}
	for i = 1, (if reduced then 1 else 2) do
		local h = acquire(cast, "StarBurst", { material = Enum.Material.Neon, color = if i == 1 then pal.core else pal.saturated, outline = false, transparency = 0.05 })
		if h then
			table.insert(stars, { h = h, turn = if i == 1 then 30 else -40 })
		end
	end
	local spikes = {}
	local count = if reduced then 0 else (opts.spikes or 6)
	local rnd = Random.new(math.floor(p.X * 7 + p.Z * 13 + t0 * 101) % 100000)
	for i = 1, count do
		local h = acquire(cast, "SpikeSingle", { material = Enum.Material.Neon, color = if i % 2 == 0 then pal.core else pal.saturated, outline = false, transparency = 0.1 })
		if h then
			local a = (i - 1) / count * math.pi * 2 + rnd:NextNumber(-0.2, 0.2)
			local e = rnd:NextNumber(-0.5, 0.9)
			local dir = Vector3.new(math.cos(a) * math.cos(e), math.sin(e), math.sin(a) * math.cos(e))
			table.insert(spikes, { h = h, dir = dir.Unit })
		end
	end
	at(cast, t0, function()
		speciesBurst(cast, opts.effect or "LanternPop", { at = p, size = size * 1.5, color = { emissive = pal.saturated, dark = pal.dark } }, { "Energy", "Starburst" })
		burst(cast, "Energy", "SparkShower", { at = p, size = size * 0.7, color = { emissive = pal.complement, dark = pal.dark } })
		if not reduced then
			burst(cast, "Impact", "SmokeLinger", { at = p - unitFlat(cameraPos() - p) * 1.5, size = size * 0.8, color = { emissive = pal.dark, dark = pal.dark } })
		end
	end)
	local life = opts.life or 0.45
	element(cast, function(t)
		if t < t0 then
			return true
		end
		local u = lin(t, t0, t0 + 0.07)
		local fade = lin(t, t0 + (opts.hold or 0.08), t0 + life)
		local s = size * (0.25 + 0.75 * outBack(u))
		for _, st in stars do
			local cf = facingCamera(p, st.turn) * CFrame.Angles(0, 0, rad((t - t0) * 90))
			st.h:SetSize(Vector3.new(1, 0.93489, 0.12488) * s)
			st.h:PivotTo(cf)
			st.h:SetTransparency(0.05 + 0.95 * fade)
		end
		for _, sp in spikes do
			local len = size * 0.42 * (0.3 + 0.7 * u)
			local droop = sp.dir + Vector3.new(0, -0.6 * fade, 0)
			local cf = CFrame.lookAt(p, p + droop.Unit) * CFrame.Angles(-math.pi / 2, 0, 0)
			sp.h:SetSize(Vector3.new(0.14128, 1, 0.16314) * len)
			sp.h:PivotTo(cf + droop.Unit * size * 0.12 * u)
			sp.h:SetTransparency(0.1 + 0.9 * fade)
		end
		if t > t0 + life then
			for _, st in stars do
				st.h:SetTransparency(1)
			end
			for _, sp in spikes do
				sp.h:SetTransparency(1)
			end
			return false
		end
		return true
	end)
end

-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Held lights on enemies (the Delay hook made readable, lead condition 5)
-- ════════════════════════════════════════════════════════════════════════════════════════════════
local MOTES_PER_CAST = { Full = 40, Reduced = 16 }

local function addLight(cast, target)
	local id = target.light
	if type(id) ~= "string" or lights[id] then
		return
	end
	local model = findEnemy(target.enemyId)
	local q = qualityOf(cast)
	local part
	cast.lightMotes = cast.lightMotes or 0
	if model and cast.lightMotes < MOTES_PER_CAST[q] then
		part = ownPart(cast, "ball", Enum.Material.Neon, cast.palette.saturated, MOTES_PER_CAST[q] + (cast.fieldBudget or 0), "orb")
		if part then
			cast.lightMotes += 1
		end
	end
	local t = clockOf(cast)
	local from = cast.lightSource and cast.lightSource(target) or socketOf(cast)
	lights[id] = {
		id = id,
		cast = cast,
		enemyId = target.enemyId,
		model = model,
		part = part,
		slot = target.lights or 1,
		seed = (#id % 17) / 17 + (target.lights or 1) * 0.31,
		landedAt = t,
		from = from,
	}
	stats.lightsLanded += 1
end

-- The flashing cast draws the pop at the enemy; the light motes flare white and vanish (or go dark when skipped).
local function popLights(fc, target)
	local ids = target.ids
	if type(ids) ~= "table" then
		return
	end
	local t = clockOf(fc)
	local p
	for _, id in ids do
		local light = lights[id]
		if light then
			light.popAt = t
			light.skipped = target.skipped == true
			if light.part and light.part.Parent then
				p = p or light.part.Position
			end
		end
	end
	if target.skipped then
		stats.lightsSkipped += #ids
		return
	end
	stats.lightsPopped += #ids
	local model = findEnemy(target.enemyId)
	if not p then
		if model then
			local pos, ext = enemyTop(model)
			p = pos + UP * (ext.Y * 0.5 + 0.8)
		elseif typeof(target.to) == "Vector3" then
			p = target.to + UP * 3
		else
			return
		end
	end
	local n = target.lights or #ids
	fc.pops = (fc.pops or 0) + 1
	-- Q's flash is every point at once (streaks, FieldFlash, the field motes); its per-enemy pops stay small so the
	-- white flash never outweighs the third pulse (rework, 2 Dec).
	local size = if fc.slot == "Q" then 3 + 0.5 * math.min(n, 8) else 5 + 1.6 * math.min(n, 8)
	if fc.pops <= (if qualityOf(fc) == "Reduced" then 4 else 10) then
		shell(fc, p, size, t, { spikes = if n >= 3 then 6 else 4, life = 0.4 })
	else
		speciesBurst(fc, "LanternPop", { at = p, size = size, color = { emissive = fc.palette.saturated, dark = fc.palette.dark } }, { "Energy", "Starburst" })
	end
	if fc.onPop then
		fc.onPop(target, p, n)
	end
end

local function stepLights()
	local live = 0
	for id, light in lights do
		local cast = light.cast
		if cast.ended then
			lights[id] = nil
			continue
		end
		local part = light.part
		local t = clockOf(cast)
		if light.popAt then
			local u = lin(t, light.popAt, light.popAt + (if light.skipped then 0.25 else 0.12))
			if part then
				if light.skipped then
					part.Color = cast.palette.dark
					part.Transparency = 0.3 + 0.7 * u
				else
					part.Color = cast.palette.core
					part.Size = Vector3.one * (0.9 + 2.2 * u)
					part.Transparency = u
				end
			end
			if u >= 1 then
				if part then
					part.Transparency = 1
					part.CFrame = PARK
				end
				lights[id] = nil
			end
			continue
		end
		live += 1
		if not part then
			continue
		end
		local model = light.model
		if not model or not model.Parent then
			model = findEnemy(light.enemyId)
			light.model = model
		end
		if not model then
			part.Transparency = 1
			continue
		end
		local pos, ext = enemyTop(model)
		local radius = math.max(ext.X, ext.Z) * 0.5 + 0.7
		local a = light.seed * 6.283 + t * (1.4 + 0.3 * (light.slot % 3)) + light.slot * 2.1
		local h = ext.Y * (0.15 + 0.12 * (light.slot % 4)) + math.sin(t * 2.6 + light.seed * 9) * 0.35
		local target = pos + Vector3.new(math.cos(a) * radius, h, math.sin(a) * radius)
		-- Arrive from the source over 0.25 s on a short arc (the light visibly lands).
		local arrive = lin(t, light.landedAt, light.landedAt + 0.25)
		local p = if arrive < 1 then moteAt(light.from, target, t, light.landedAt, light.landedAt + 0.25, light.seed, 0) else target
		-- Firefly blink: out of time unless the cast pulses them in rhythm (Q).
		local glow = 0.55 + 0.45 * math.sin(t * 5.3 + light.seed * 11)
		if cast.syncGlow then
			glow = cast.syncGlow(t, light)
		end
		part.Size = Vector3.one * (0.7 + 0.5 * glow)
		part.Color = cast.palette.saturated:Lerp(cast.palette.core, clamp(glow - 0.6, 0, 1))
		part.CFrame = CFrame.new(p)
		part.Transparency = 0.05 + 0.4 * (1 - glow)
	end
	stats.lightsLive = live
end

-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Moves
-- ════════════════════════════════════════════════════════════════════════════════════════════════
local M = {}

-- A drifting cluster of lights, `height` tall, standing on `centre` (radius `r`), launched from the socket at `t0`,
-- formed by `t1`, popping at `popAt`. Motes spiral in a spindle; the pop sends each out as a shell.
local function cluster(cast, centre, r, height, count, t0, t1, popAt, opts)
	opts = opts or {}
	local pal = cast.palette
	local rnd = rngFor(cast, opts.salt or 11)
	local from = socketOf(cast)
	local motes = {}
	for i = 1, count do
		local part = ownPart(cast, "ball", Enum.Material.Neon, if i % 3 == 0 then pal.core else pal.saturated, nil, "orb")
		if part then
			local y = (i - 0.5) / count
			local spread = r * (0.55 + 0.45 * math.sin(math.pi * clamp(y * 1.1, 0, 1)))
			local a = i * 2.39996 + rnd:NextNumber(0, 0.4)
			local lean = (opts.lean or Vector3.zero) * y
			table.insert(motes, {
				part = part,
				home = centre + Vector3.new(math.cos(a) * spread, 1 + y * (height - 1.5), math.sin(a) * spread) + lean,
				seed = rnd:NextNumber(),
				size = rnd:NextNumber(0.7, 1.25) * (opts.moteSize or 1),
				launch = t0 + rnd:NextNumber(0, 0.06),
			})
		end
	end
	-- Night-blue haze column behind the cluster (the dark value: alpha-blended, palette dark).
	at(cast, t1, function()
		burst(cast, "Impact", "SmokeLinger", { at = centre + UP * height * 0.45, size = height * 0.9, color = { emissive = pal.dark, dark = pal.dark } })
		speciesBurst(cast, "LanternPop", { at = centre + UP * height * 0.5, size = height * 0.6, brightness = 0.35, color = { emissive = pal.saturated, dark = pal.dark } }, { "Energy", "EnergyMotes" })
	end)
	element(cast, function(t)
		local popU = lin(t, popAt, popAt + 0.3)
		for _, m in motes do
			local p = moteAt(from, m.home, t, m.launch, t1, m.seed, 0.35)
			if t >= popAt then
				local out = (m.home - (centre + UP * height * 0.5))
				p = m.home + out.Unit * out.Magnitude * 0.9 * smooth(popU) + UP * popU * 1.5
			end
			local flick = 0.6 + 0.4 * math.sin(t * 9 + m.seed * 20)
			local hot = spike(t, popAt, 0.06, 0.08)
			m.part.Size = Vector3.one * m.size * (0.75 + 0.35 * flick + 1.2 * hot)
			m.part.Color = pal.saturated:Lerp(pal.core, math.max(hot, if flick > 0.92 then 0.6 else 0))
			m.part.CFrame = CFrame.new(p)
			m.part.Transparency = if t < m.launch then 1 else 0.05 + 0.95 * popU
		end
		return t < popAt + 0.32
	end)
	-- The pop: a shell on the cluster's crown (the brightest pixels sit on the hero at the pop).
	shell(cast, centre + UP * height * 0.62, opts.popSize or (height * 1.0), popAt, { spikes = opts.spikes or 6, life = 0.42 })
end

M.M1 = function(cast)
	local k, pal, fp = cast.k, cast.palette, cast.fp
	local W, R, C = k.windupAt, k.releaseAt, k.contactAt
	local beat = cast.beat or 1
	local popAt = cast.flashAt or (C + 0.5)
	lanternGlow(cast, function(t)
		return 0.35 + 0.4 * ramp(t, W, R) + 0.6 * spike(t, R + 0.02, 0.04, 0.2) + 0.5 * spike(t, popAt, 0.05, 0.2)
	end, popAt + 0.3)
	at(cast, R, function()
		burst(cast, "Energy", "MuzzleFlare", { at = socketOf(cast), size = 4, color = { emissive = pal.saturated, dark = pal.dark } })
	end)
	local dir = unitFlat(fp.direction or -Vector3.zAxis)
	if beat == 1 then
		-- A tossed fan spray: one leaning cluster across the 120° fan, 9 tall.
		local reach = (fp.radius or 20.4) * 0.55
		local centre = floorAt(cast, fp.origin + dir * reach)
		cluster(cast, centre, 6.5, 9, if qualityOf(cast) == "Reduced" then 7 else 12, R, C, popAt, { lean = right(dir) * 2.5, salt = 101, popSize = 12 })
		-- Two thinner side sprays mark the fan's breadth.
		for i, side in { -1, 1 } do
			local d = (CFrame.Angles(0, rad(42 * side), 0) * dir)
			local c2 = floorAt(cast, fp.origin + d * reach * 1.15)
			cluster(cast, c2, 2.5, 6, if qualityOf(cast) == "Reduced" then 2 else 4, R + 0.03, C, popAt + 0.02 * i, { salt = 110 + i, popSize = 5, spikes = 3, moteSize = 0.8 })
		end
	elseif beat == 2 then
		-- Twin clusters, one on each MULTI disc, 9 tall each, popping together.
		for i, part in fp.parts or {} do
			local centre = floorAt(cast, part.origin)
			cluster(cast, centre, 5, 9, if qualityOf(cast) == "Reduced" then 6 else 10, R + 0.02 * i, C, popAt, { salt = 200 + i, lean = right(dir) * (if i == 1 then -1.5 else 1.5), popSize = 11 })
		end
	else
		-- The finisher's lantern crown: eight faceted lantern blocks hung on a turning ring round a glowing column,
		-- 13 tall, popping as a chrysanthemum 14 across.
		local centre = floorAt(cast, fp.origin)
		local column = acquire(cast, "BeamCylinder", { material = Enum.Material.Neon, color = pal.saturated, outline = false, transparency = 0.1 })
		local lanterns = {}
		for i = 1, (if qualityOf(cast) == "Reduced" then 4 else 8) do
			local body = ownPart(cast, "block", Enum.Material.Neon, pal.complement, nil, "lantern")
			local cap = ownPart(cast, "block", Enum.Material.SmoothPlastic, pal.dark, nil, if getmetatable(body) == Stand then "none" else nil)
			if body then
				table.insert(lanterns, { body = body, cap = cap, a = (i - 1) / 8 * math.pi * 2 })
			end
		end
		element(cast, function(t)
			local grow = outBack(lin(t, R, C + 0.05))
			local popU = lin(t, popAt, popAt + 0.3)
			local hot = spike(t, popAt, 0.05, 0.1)
			if column then
				column:SetSize(Vector3.new(0.12825, 1, 0.1284) * 13 * math.max(0.05, grow) + Vector3.new(1.4, 0, 1.4))
				column:PivotTo(CFrame.new(centre))
				column:SetColor(pal.saturated:Lerp(pal.core, hot))
				column:SetTransparency(0.1 + 0.9 * popU)
			end
			for i, l in lanterns do
				local a = l.a + (t - R) * 1.2
				local y = 5 + 7 * grow + math.sin(t * 3 + i) * 0.3
				local p = centre + Vector3.new(math.cos(a) * 4.2 * grow, y, math.sin(a) * 4.2 * grow)
				local out = Vector3.new(math.cos(a), 0, math.sin(a))
				if t >= popAt then
					p += out * 6 * smooth(popU) + UP * 1.5 * popU
				end
				local cf = CFrame.lookAt(p, p + out) * CFrame.Angles(0, (t - R) * 2, 0)
				l.body.Size = Vector3.new(1.3, 1.8, 1.3)
				l.body.CFrame = cf
				l.body.Color = pal.complement:Lerp(pal.core, hot)
				l.body.Transparency = if t < R then 1 else popU
				if l.cap then
					l.cap.Size = Vector3.new(1.6, 0.35, 1.6)
					l.cap.CFrame = cf * CFrame.new(0, 1.05, 0)
					l.cap.Transparency = if t < R then 1 else popU
				end
			end
			return t < popAt + 0.32
		end)
		cluster(cast, centre, 3, 12, if qualityOf(cast) == "Reduced" then 5 else 9, R, C, popAt, { salt = 300, popSize = 19, spikes = 10 })
	end
end

-- E: the beacon rail. Six lantern pairs light far -> near over the wind-up; each fires near -> far as a rocket
-- column 26 tall whose shell bursts at the top on its quarter's flash.
local E_PAIRS = 6
-- A column's top sits about 3 below the follow camera's frame top at its distance (camera ~13 up, frame top ray
-- ~14.5 deg above level), so its shell bursts inside the frame: near 5 long, far ~24 (top ~36, E 24+).
local function E_TOP_AT(d)
	return 7 + 0.2586 * d
end
local E_POST = 9 -- lantern post height: the runway rows stand tall on both lane edges

M.E = function(cast)
	local k, pal, fp = cast.k, cast.palette, cast.fp
	local W, R, C = k.windupAt, k.releaseAt, k.contactAt
	local dir = unitFlat(fp.direction or -Vector3.zAxis)
	local side = right(dir)
	local length = fp.length or 95
	local half = (fp.width or 26) * 0.5
	local across = half - 1 -- the rows stand on the lane edges, inside the footprint
	local reduced = qualityOf(cast) == "Reduced"
	-- Flash time per quarter (server), from the op's flash list; a pair bursts on the flash of the quarter it stands in.
	local quarters = {}
	for _, f in (cast.hookDelay and cast.hookDelay.flashes) or {} do
		if f.along then
			table.insert(quarters, { a = f.along[1], b = f.along[2], at = f.at })
		end
	end
	local function burstAtFor(frac)
		for _, q in quarters do
			if frac >= q.a - 1e-3 and frac <= q.b + 1e-3 then
				return q.at
			end
		end
		return C + 0.4 + frac * 0.36
	end
	lanternGlow(cast, function(t)
		return 0.4 + 0.6 * ramp(t, W, R) + 0.4 * spike(t, C, 0.05, 0.3)
	end, (cast.lastFlash or C + 0.8) + 0.4)
	-- Lead return 1 (2 Dec): the held frame showed small lanterns at the centre; the double row and the 41-tall
	-- element were not in it. Now two rows of tall lantern posts stand on the lane edges (a runway read in
	-- perspective), and every pair's rocket column rises from its lantern top as the cast fires: all columns climb
	-- together from the release, each bursting on the flash of its quarter (near first), and a column stays standing
	-- as a fading trail after its burst, so the held frame shows both rows of columns beside the lane with the near
	-- ones bursting and the far ones still climbing (24+).
	local pairs_ = {}
	for i = 1, E_PAIRS do
		local frac = (i - 0.5) / E_PAIRS
		local along = fp.origin + dir * (length * frac)
		local lightAt = W + 0.12 + (E_PAIRS - i) / (E_PAIRS - 1) * (C - W - 0.16) -- far first, nearest at C - 0.04
		local burstAt = burstAtFor(frac)
		local launchAt = math.min(burstAt - 0.12, C + 0.02 + 0.1 * frac)
		local pair = { frac = frac, lightAt = lightAt, burstAt = burstAt, launchAt = launchAt, sides = {}, rocket = math.max(5, E_TOP_AT(24 + length * frac) - (E_POST + 2.4)) }
		for _, s in { -1, 1 } do
			local base = floorAt(cast, along + side * (across * s))
			local post = ownPart(cast, "block", Enum.Material.SmoothPlastic, pal.dark, nil, "beam")
			local body = ownPart(cast, "block", Enum.Material.Neon, pal.complement, nil, "lantern")
			local column = acquire(cast, "BeamCylinder", { material = Enum.Material.Neon, color = pal.saturated, outline = false, transparency = 0.05 })
			local smoke = acquire(cast, "BeamCylinder", { material = Enum.Material.SmoothPlastic, color = pal.dark, outline = false, transparency = 0.45 })
			local head = (not reduced) and acquire(cast, "SphereHex", { material = Enum.Material.Neon, color = pal.core, outline = false, transparency = 0 }) or nil
			table.insert(pair.sides, { base = base, post = post, body = body, column = column, smoke = smoke, head = head, s = s })
		end
		table.insert(pairs_, pair)
		at(cast, pair.launchAt, function()
			for _, sd in pair.sides do
				burst(cast, "Energy", "MuzzleFlare", { at = sd.base + UP * (E_POST + 2.4), size = 5, direction = UP, color = { emissive = pal.saturated, dark = pal.dark } })
				if not reduced then
					burst(cast, "Impact", "SmokeLinger", { at = sd.base + UP * 3, size = 6, color = { emissive = pal.dark, dark = pal.dark } })
				end
			end
		end)
		for _, sd in pair.sides do
			local top = sd.base + UP * (E_POST + 2.4 + pair.rocket + 1)
			-- E's shells hold open 0.4 s so the mid-fire frame shows every fired pair bursting.
			shell(cast, top, 14 + 8 * frac, burstAt, { effect = "RocketBurst", spikes = if reduced then 0 else 4, life = 1.1, hold = 0.45 })
		end
	end
	-- Lane floor runway: a thin night-blue strip down the centre, chartreuse dashes lighting far -> near (palette
	-- dark on the floor, never a bright disc).
	local dashes = {}
	for i = 1, (if reduced then 6 else 12) do
		local d = ownPart(cast, "block", Enum.Material.Neon, pal.saturated) -- floor runway dashes stay (floor)
		if d then
			table.insert(dashes, { part = d, frac = (i - 0.5) / (if reduced then 6 else 12) })
		end
	end
	local towardCam = function(p)
		return unitFlat(cameraPos() - p)
	end
	element(cast, function(t)
		local lastBurst = 0
		for _, pair in pairs_ do
			lastBurst = math.max(lastBurst, pair.burstAt)
		end
		local allOut = lin(t, lastBurst + 0.3, lastBurst + 1.0)
		for _, pair in pairs_ do
			local lit = ramp(t, pair.lightAt, pair.lightAt + 0.08)
			local rise = smooth(lin(t, pair.launchAt, pair.burstAt))
			local trail = lin(t, pair.burstAt + 0.45, pair.burstAt + 1.2)
			local hot = spike(t, pair.lightAt + 0.04, 0.04, 0.15) + spike(t, pair.launchAt, 0.03, 0.12) + spike(t, pair.burstAt, 0.04, 0.2)
			for _, sd in pair.sides do
				local up = outBack(lin(t, W, W + 0.25))
				local lampY = E_POST + 1.2
				if sd.post then
					sd.post.Size = Vector3.new(0.8, E_POST * up, 0.8)
					sd.post.CFrame = CFrame.new(sd.base + UP * E_POST * 0.5 * up)
					sd.post.Transparency = if up <= 0.01 then 1 else 0.05 + 0.9 * allOut
				end
				if sd.body then
					sd.body.Size = Vector3.new(3.6, 4.8, 3.6) * math.max(0.05, up)
					sd.body.CFrame = CFrame.lookAt(sd.base + UP * lampY * up, sd.base + UP * lampY * up + dir) * CFrame.Angles(0, (t - W) * 0.8, 0)
					sd.body.Color = pal.dark:Lerp(pal.complement, lit):Lerp(pal.core, clamp(hot, 0, 1))
					sd.body.Transparency = if up <= 0.01 then 1 else 0.02 + 0.9 * allOut
				end
				local colBase = sd.base + UP * (lampY + 1.2)
				local h = pair.rocket * math.max(0.03, rise)
				if sd.column then
					if t < pair.launchAt then
						sd.column:SetTransparency(1)
					else
						sd.column:SetSize(Vector3.new(3.2, h, 3.2))
						sd.column:PivotTo(CFrame.new(colBase + UP * h * 0.5) * CFrame.Angles(0, (t - pair.launchAt) * 6, 0))
						sd.column:SetColor(pal.saturated:Lerp(pal.core, clamp(spike(t, pair.burstAt, 0.06, 0.25) + 0.25 * (1 - rise), 0, 1)))
						sd.column:SetTransparency(0.05 + 0.95 * trail)
					end
				end
				if sd.smoke then
					-- The dark value: a night-blue smoke trail standing just behind each column (alpha blended).
					if t < pair.launchAt then
						sd.smoke:SetTransparency(1)
					else
						sd.smoke:SetSize(Vector3.new(5.5, h * 0.96, 5.5))
						sd.smoke:PivotTo(CFrame.new(colBase + UP * h * 0.48 - towardCam(colBase) * 1.6))
						sd.smoke:SetTransparency(0.45 + 0.55 * lin(t, pair.burstAt + 0.3, pair.burstAt + 1.3))
					end
				end
				if sd.head then
					if t < pair.launchAt or t > pair.burstAt + 0.05 then
						sd.head:SetTransparency(1)
					else
						sd.head:SetSize(Vector3.one * 1.8)
						sd.head:PivotTo(CFrame.new(colBase + UP * h))
						sd.head:SetTransparency(0)
					end
				end
			end
		end
		for _, d in dashes do
			local p = fp.origin + dir * (length * d.frac)
			local lit = ramp(t, W + 0.1 + (1 - d.frac) * (C - W - 0.15), W + 0.18 + (1 - d.frac) * (C - W - 0.15))
			local fired = spike(t, burstAtFor(d.frac), 0.05, 0.25)
			local fl = floorAt(cast, p)
			d.part.Size = Vector3.new(0.6, 0.12, 3.2)
			d.part.CFrame = CFrame.lookAt(fl + UP * 0.1, fl + UP * 0.1 + dir)
			d.part.Color = pal.dark:Lerp(pal.saturated, lit):Lerp(pal.core, fired)
			d.part.Transparency = if lit <= 0.01 then 1 else 0.35 - 0.2 * fired + 0.65 * allOut
		end
		return t < lastBurst + 1.3
	end)
	-- The species rocket trail sheet rides each column as it rises (source -> path).
	for _, pair in pairs_ do
		at(cast, pair.launchAt, function()
			for _, sd in pair.sides do
				speciesBurst(cast, "RocketBurst", { at = sd.base + UP * (E_POST + 3), size = 6, direction = UP, velocity = UP * (pair.rocket / math.max(0.2, pair.burstAt - pair.launchAt)) * 0.4, color = { emissive = pal.saturated, dark = pal.dark } }, { "Energy", "SparkShower" })
			end
		end)
	end
end

-- F: blackout blink. Light out (lantern off, the scene dips dark for two frames, one per client), then a starburst
-- 14 tall at the arrival point and lights in the disc; 0.3 s later every waiting light of this caster flashes.
local blackout = nil

local function dipScene(cast, startAt)
	if cast.casterKind ~= "avatar" or not localPlayer or cast.userId ~= localPlayer.UserId then
		return
	end
	if blackout and not blackout.done then
		blackout.untilAt = math.max(blackout.untilAt, startAt + 0.07)
		return
	end
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "S31Blackout"
	cc.Enabled = true
	cc.Parent = Lighting
	blackout = { cc = cc, startAt = startAt, untilAt = startAt + 0.07, depth = if reduceFlashes() then -0.25 else -0.55 }
	local b = blackout
	element(cast, function(t)
		if t < b.startAt then
			cc.Brightness = 0
			return true
		end
		if t > b.untilAt then
			b.done = true
			cc:Destroy()
			if blackout == b then
				blackout = nil
			end
			return false
		end
		cc.Brightness = b.depth
		cc.Contrast = 0.2
		cc.Saturation = -0.4
		return true
	end)
end

M.F = function(cast)
	local k, pal, fp = cast.k, cast.palette, cast.fp
	local W, R, C = k.windupAt, k.releaseAt, k.contactAt
	local mv = type(k.movement) == "table" and k.movement or {}
	local start = mv.start or R
	local finish = mv.finish or (R + 0.08)
	local from = typeof(mv.from) == "Vector3" and mv.from or cast.casterFloor
	local to = typeof(mv.to) == "Vector3" and mv.to or (fp.origin or cast.casterFloor)
	local flashAt = cast.flashAt or (C + 0.3)
	local reduced = qualityOf(cast) == "Reduced"
	local arrive = floorAt(cast, to)
	-- The lantern brightens, then goes out on the blink.
	lanternGlow(cast, function(t)
		if t >= start and t < finish then
			return 0
		end
		return 0.5 + 0.5 * ramp(t, W, start - 0.05) * (1 - ramp(t, start - 0.05, start)) + 0.8 * spike(t, finish, 0.01, 0.3) + 0.5 * spike(t, flashAt, 0.03, 0.2)
	end, flashAt + 0.4)
	-- The scene goes out for the two frames just before the jump (Studio phase 2 Dec: a dip over the jump itself
	-- was the frame held at release, a dark scene with no hero); the lantern stays dark through the jump and the
	-- light returns with the arrival flash.
	dipScene(cast, start - 0.07)
	-- The doused afterglow at the departure: six motes collapse into the dark.
	local dep = floorAt(cast, from)
	local ghosts = {}
	for i = 1, (if reduced then 3 else 6) do
		local g = ownPart(cast, "ball", Enum.Material.Neon, pal.saturated, nil, "orb")
		if g then
			table.insert(ghosts, { part = g, a = i / 6 * math.pi * 2 })
		end
	end
	element(cast, function(t)
		local u = lin(t, start, start + 0.45)
		for _, g in ghosts do
			local r = 3 * (1 - u)
			g.part.Size = Vector3.one * 0.7
			-- Kept above floor + 3 (gate run 2: the drawn-edge check read them as floor art outside the arrival disc).
			g.part.CFrame = CFrame.new(dep + Vector3.new(math.cos(g.a + u * 3) * r, 4 + u * 2.5, math.sin(g.a + u * 3) * r))
			g.part.Color = pal.saturated:Lerp(pal.dark, u)
			g.part.Transparency = if t < start then 1 else 0.2 + 0.8 * u
		end
		return t < start + 0.5
	end)
	-- The return (lead return 1, 2 Dec: the 14-wide white starburst and a yellow floor disc washed the frame, F cover
	-- 0.43 over its 0.20-0.30 band). Now a camera-flash flare at the new position: a thin white vertical streak 13
	-- tall, a short chartreuse horizontal streak and a small crossed star 8 across with six short rays, over a
	-- night-blue puff (the light coming back out of the dark). No floor flash.
	local stars = {}
	for i = 1, (if reduced then 1 else 2) do
		local h = acquire(cast, "StarBurst", { material = Enum.Material.Neon, color = if i == 1 then pal.core else pal.saturated, outline = false, transparency = 0 })
		if h then
			table.insert(stars, { h = h, turn = if i == 1 then 28 else -52 })
		end
	end
	local rays = {}
	local rayCount = if reduced then 4 else 6
	for i = 1, rayCount do
		local h = acquire(cast, "SpikeSingle", { material = Enum.Material.Neon, color = if i % 2 == 0 then pal.core else pal.saturated, outline = false, transparency = 0 })
		if h then
			table.insert(rays, { h = h, a = (i - 1) / rayCount * math.pi * 2 + math.pi / rayCount })
		end
	end
	local vflare = ownPart(cast, "block", Enum.Material.Neon, pal.core, nil, "beam")
	local hflare = ownPart(cast, "block", Enum.Material.Neon, pal.saturated, nil, "beam")
	local centre = arrive + UP * 5.5
	at(cast, finish, function()
		speciesBurst(cast, "LanternPop", { at = centre, size = 8, color = { emissive = pal.saturated, dark = pal.dark } }, { "Energy", "EnergyMotes" })
		if not reduced then
			burst(cast, "Impact", "SmokeLinger", { at = centre - unitFlat(cameraPos() - centre) * 2, size = 8, color = { emissive = pal.dark, dark = pal.dark } })
		end
	end)
	at(cast, flashAt, function()
		burst(cast, "Energy", "EnergyImpact", { at = centre, size = 7, color = { emissive = pal.core, dark = pal.dark } })
	end)
	element(cast, function(t)
		if t < finish then
			for _, st in stars do
				st.h:SetTransparency(1)
			end
			for _, r in rays do
				r.h:SetTransparency(1)
			end
			if vflare then
				vflare.Transparency = 1
			end
			if hflare then
				hflare.Transparency = 1
			end
			return true
		end
		local u = outBack(lin(t, finish, finish + 0.08))
		local second = spike(t, flashAt, 0.03, 0.12)
		local fade = lin(t, flashAt + 0.08, flashAt + 0.5)
		local s = 8 * (0.3 + 0.7 * u) * (1 + 0.15 * second)
		local face = facingCamera(centre, 0)
		for _, st in stars do
			st.h:SetSize(Vector3.new(1, 0.93489, 0.12488) * s)
			st.h:PivotTo(facingCamera(centre, st.turn) * CFrame.Angles(0, 0, rad((t - finish) * 60)))
			st.h:SetColor(if st.turn > 0 then pal.core else pal.saturated:Lerp(pal.core, second))
			st.h:SetTransparency(0.02 + 0.98 * fade)
		end
		for _, r in rays do
			local d = Vector3.new(math.cos(r.a), math.sin(r.a), 0)
			local cf0 = facingCamera(centre, 20)
			local rdir = cf0:VectorToWorldSpace(d)
			local len = 4.5 * u * (1 + 0.2 * second)
			r.h:SetSize(Vector3.new(0.14128, 1, 0.16314) * len)
			r.h:PivotTo(CFrame.lookAt(centre, centre + rdir) * CFrame.Angles(-math.pi / 2, 0, 0) + rdir * 1.6)
			r.h:SetTransparency(0.05 + 0.95 * fade)
		end
		if vflare then
			local h = 13 * (0.2 + 0.8 * u) * (1 + 0.1 * second)
			vflare.Size = Vector3.new(0.6, h, 0.3)
			vflare.CFrame = face + (arrive + UP * (h * 0.5) - centre)
			vflare.Transparency = 0.05 + 0.95 * fade
		end
		if hflare then
			local w = 10 * (0.2 + 0.8 * u) * (1 + 0.2 * second)
			hflare.Size = Vector3.new(w, 0.35, 0.3)
			hflare.CFrame = face
			hflare.Transparency = 0.1 + 0.9 * fade
		end
		return t < flashAt + 0.55
	end)
	cast.lightSource = function()
		return centre
	end
end

-- R: double exposure. Two thin light fronts race low through the fan (the second a ghost offset behind); the first
-- flash burns a giant silhouette of each lit enemy onto the air; the second flash detonates them.

-- R silhouettes (lead return 1, 2 Dec: the arc of dark panels read as a fence and the burned silhouettes, the move's
-- identity, were not legible). Each lit enemy's shape is burned onto the air as a giant afterimage about 16 tall,
-- standing just behind it (away from the caster): a night-blue body with a white-hot outline. The outline is a
-- white Neon copy of every part, larger and set back from the camera, so only its rim shows round the dark body.
local R_GHOST = 10 -- the afterimage's own height; it floats R_LIFT above the floor (top ~16)
local R_LIFT = 6

local function silhouetteOf(cast, model, cap, origin)
	local okBox, boxCf, boxSize = pcall(model.GetBoundingBox, model)
	if not okBox then
		return {}, nil
	end
	local feet = boxCf.Position - UP * boxSize.Y * 0.5
	local scale = clamp(R_GHOST / math.max(boxSize.Y, 1), 1.6, 2.4)
	local away = unitFlat(feet - origin)
	local anchor = feet + away * (1 + boxSize.Z * 0.5 * scale) + UP * R_LIFT
	local parts = {}
	local function copyOf(d, color, material)
		local ok, copy = pcall(function()
			local c = d:Clone()
			for _, child in c:GetChildren() do
				child:Destroy()
			end
			return c
		end)
		if not ok or not copy then
			return nil
		end
		copy.Anchored, copy.CanCollide, copy.CanQuery, copy.CanTouch, copy.CastShadow = true, false, false, false, false
		copy.Material = material
		copy.Color = color
		copy.Transparency = 1
		copy:SetAttribute("Shape", "silhouette")
		copy:SetAttribute("SpeciesId", nil)
		copy:SetAttribute("OwnerUserId", nil)
		copy:SetAttribute("EnemyId", nil)
		copy.Parent = getFolder()
		table.insert(cast.own, copy)
		cast.ownCount += 1
		stats.ownParts += 1
		return copy
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.Transparency < 0.9 and #parts < cap then
			local fill = copyOf(d, cast.palette.dark, Enum.Material.SmoothPlastic)
			local rim = copyOf(d, cast.palette.core, Enum.Material.Neon)
			if fill then
				local cf = CFrame.new(anchor + (d.Position - feet) * scale) * d.CFrame.Rotation
				table.insert(parts, { part = fill, rim = rim, cf = cf, size = d.Size * scale })
			end
		end
	end
	return parts, anchor + UP * boxSize.Y * scale * 0.5
end

M.R = function(cast)
	local k, pal, fp = cast.k, cast.palette, cast.fp
	local W, R, C = k.windupAt, k.releaseAt, k.contactAt
	local second = cast.flashAt or (C + 0.25)
	local reduced = qualityOf(cast) == "Reduced"
	local dir = unitFlat(fp.direction or -Vector3.zAxis)
	local radius = fp.radius or 32
	local angle = rad(fp.angle or 140)
	local origin = fp.origin
	lanternGlow(cast, function(t)
		return 0.3 + 0.9 * ramp(t, W, C - 0.02) + 0.6 * spike(t, second, 0.03, 0.3)
	end, second + 0.5)
	-- Gathering motes pulled into the lantern over the wind-up (anticipation at the source).
	at(cast, W + 0.05, function()
		burst(cast, "Energy", "ChargeOrb", { at = socketOf(cast), size = 5, color = { emissive = pal.saturated, dark = pal.dark } })
	end)
	-- The two exposures as thin light fronts racing low through the fan (lead return 1: the 18-tall panel walls read
	-- as a fence round the field). Wall 1 chartreuse leaves on the release frame, wall 2 amber 0.06 s behind. A
	-- segment within 16 studs of the camera is not drawn, so nothing passes through the view.
	local fronts = {}
	local count = if reduced then 7 else 13
	for w = 1, 2 do
		local segs = {}
		for i = 1, count do
			local seg = ownPart(cast, "block", Enum.Material.Neon, if w == 1 then pal.saturated else pal.complement, nil, "pane")
			if seg then
				table.insert(segs, { part = seg, i = i })
			end
		end
		table.insert(fronts, { segs = segs, t0 = R + (w - 1) * 0.06, lag = (w - 1) * 2.5, w = w })
	end
	element(cast, function(t)
		local cam = cameraPos()
		local seg = angle / count
		for _, front in fronts do
			local u = lin(t, front.t0, front.t0 + 0.3)
			local r = math.max(3, (4 + (radius - 5) * smooth(u)) - front.lag)
			local fade = lin(t, front.t0 + 0.22, front.t0 + 0.42)
			local hot = spike(t, front.t0 + 0.02, 0.02, 0.1)
			for _, sg in front.segs do
				local a = -angle / 2 + seg * (sg.i - 0.5)
				local d = CFrame.Angles(0, -a, 0) * dir
				local base = floorAt(cast, origin + d * r) + UP * (if front.w == 1 then 1.6 else 1.1)
				local width = 2 * r * math.sin(seg / 2) * 0.9
				sg.part.Size = Vector3.new(width, 0.35, 0.35)
				sg.part.CFrame = CFrame.lookAt(base, base - d)
				sg.part.Color = (if front.w == 1 then pal.saturated else pal.complement):Lerp(pal.core, clamp(hot, 0, 1))
				local near = (base - cam).Magnitude < 16
				sg.part.Transparency = if t < front.t0 or near then 1 else 0.05 + 0.95 * fade
			end
		end
		return t < R + 0.6
	end)
	-- The first flash leaving the lantern: a spray of light motes thrown through the fan (source -> path on the
	-- release frame).
	local spray = {}
	local srnd = rngFor(cast, 410)
	for i = 1, (if reduced then 10 else 24) do
		local m = ownPart(cast, "ball", Enum.Material.Neon, if i % 3 == 0 then pal.core else pal.saturated, nil, "orb")
		if m then
			local a = srnd:NextNumber(-angle / 2, angle / 2)
			table.insert(spray, { part = m, d = CFrame.Angles(0, -a, 0) * dir, reach = srnd:NextNumber(10, radius * 0.8), lift = srnd:NextNumber(1, 9), size = srnd:NextNumber(0.6, 1.3) })
		end
	end
	element(cast, function(t)
		local u = lin(t, R, R + 0.26)
		local fade = lin(t, R + 0.16, R + 0.32)
		local from = socketOf(cast)
		for _, m in spray do
			local p = from:Lerp(origin + m.d * m.reach + UP * m.lift, smooth(u))
			m.part.CFrame = CFrame.lookAt(p, p + m.d)
			m.part.Size = Vector3.new(m.size, m.size, m.size * (1 + 3 * (1 - fade)))
			m.part.Transparency = if t < R then 1 else 0.05 + 0.95 * fade
		end
		return t < R + 0.35
	end)
	-- Silhouettes: burned on the first flash for each enemy this cast lights (apply events), blown on the second.
	-- The first flash IS the release, so the burn happens on the release frame for every enemy standing in the fan
	-- (a client read, visual only); the server's apply events (lights, at the first damaging frame) add any it missed.
	cast.silhouettes = {}
	local burned = {}
	local capEnemies = if reduced then 3 else 8
	local function burnModel(model)
		if not model or burned[model] or #cast.silhouettes >= capEnemies then
			return
		end
		burned[model] = true
		local parts, centre = silhouetteOf(cast, model, if reduced then 6 else 12, origin)
		if #parts > 0 then
			table.insert(cast.silhouettes, { parts = parts, centre = centre, burnedAt = clockOf(cast) })
		end
	end
	cast.onApply = function(target)
		burnModel(findEnemy(target.enemyId))
	end
	at(cast, R, function()
		local found = {}
		for _, m in CollectionService:GetTagged(ENEMY_TAG) do
			local root = m:IsA("Model") and (m.PrimaryPart or m:FindFirstChild("HumanoidRootPart"))
			if root and root:IsA("BasePart") then
				local rel = flat(root.Position - origin)
				if rel.Magnitude <= radius and (rel.Magnitude < 0.1 or math.acos(clamp(rel.Unit:Dot(dir), -1, 1)) <= angle / 2) then
					table.insert(found, { m = m, d = rel.Magnitude })
				end
			end
		end
		table.sort(found, function(a, b)
			return a.d < b.d
		end)
		for _, f in found do
			burnModel(f.m)
		end
	end)
	at(cast, second, function()
		for _, s in cast.silhouettes do
			burst(cast, "Energy", "EnergyImpact", { at = s.centre, size = 12, color = { emissive = pal.core, dark = pal.dark } })
		end
	end)
	element(cast, function(t)
		local blow = lin(t, second, second + 0.45)
		local hot = spike(t, second, 0.02, 0.1)
		local cam = cameraPos()
		for _, s in cast.silhouettes do
			-- The burn: a white frame as it is struck, then the dark body with its white-hot outline.
			local burn = 1 - lin(t, s.burnedAt, s.burnedAt + 0.08)
			for _, sp in s.parts do
				local out = flat(sp.cf.Position - s.centre)
				out = if out.Magnitude > 0.05 then out.Unit else Vector3.xAxis
				local cf = sp.cf + (out * 7 + UP * 3) * smooth(blow)
				local spin = CFrame.Angles(rad(70) * blow, rad(40) * blow, 0)
				sp.part.CFrame = cf * spin
				sp.part.Size = sp.size * (1 - 0.35 * blow)
				sp.part.Color = pal.dark:Lerp(pal.saturated, clamp(0.1 + burn + hot * 1.2, 0, 1)):Lerp(pal.core, clamp(burn + hot - 0.6, 0, 1))
				sp.part.Material = if burn > 0.3 or hot > 0.3 then Enum.Material.Neon else Enum.Material.SmoothPlastic
				sp.part.Transparency = 0.08 + 0.92 * blow
				if sp.rim then
					local back = unitFlat(cf.Position - cam) * 1.2
					sp.rim.CFrame = (cf + back) * spin
					sp.rim.Size = (sp.size * (1 - 0.35 * blow)) * 1.08 + Vector3.one * 0.8
					sp.rim.Transparency = 0.02 + 0.98 * blow
				end
			end
		end
		return t < second + 0.5
	end)
end

-- Q: night display. Night falls (one per client; a second Q extends it), one light rises, then ten, then the swarm:
-- a spiral of fireflies 55 tall over the field, then they settle on every enemy; three synchronised pulses, each
-- brighter (pulse 3 = the held peak), and the white flash from every point on the fourth.
local night = nil
local Q_SWARM = 55

-- The night is the world's light going out, not only a grade over everything: sun and sky light drop to zero and the
-- ambient turns night blue, so the floor, walls and enemies go blue-black while the Neon fireflies keep their own
-- chartreuse (Studio phase 2 Dec, gate run 1: a -0.5 brightness / -0.45 saturation / blue tint grade turned the
-- fireflies pale yellow-grey along with the world). A lighter blue grade takes down what lights still reach (the
-- Director's cast light on the floor). Driven on each owning cast's own clock (gate run 2: on server time the night
-- ran out during the gate's held frames); an ended or canceled cast lifts it in 0.3 s. ExposureCompensation is the
-- Director's and is left alone.
-- b4sky (2 Dec): the grade and the Lighting go through the shared SkySetPiece arbiter, which captures the base once
-- for every overlapping sky cast and restores it when the last one ends (it replaces the keep-another-system's-value
-- guard here: another sky cast's mid-cast value is no longer taken as a base or kept after it ends).
local SkySetPiece = require(controllers:WaitForChild("SkySetPiece"))
local NIGHT_LIGHTING = {
	Brightness = 0,
	Ambient = Color3.fromRGB(10, 14, 38),
	OutdoorAmbient = Color3.fromRGB(16, 26, 66),
	EnvironmentDiffuseScale = 0,
	EnvironmentSpecularScale = 0,
}
local NIGHT_TINT = Color3.fromRGB(230, 236, 255)

local function mixValue(a, b, k)
	if typeof(a) == "Color3" then
		return a:Lerp(b, k)
	end
	return a + (b - a) * k
end

local function acquireNight(cast, startAt, untilAt)
	if cast.casterKind ~= "avatar" or not localPlayer or cast.userId ~= localPlayer.UserId then
		return nil
	end
	if night and not night.done then
		night.owners[cast] = { startAt = startAt, untilAt = untilAt }
		return night
	end
	local piece = SkySetPiece.Push("S31")
	local saved = {}
	for key in NIGHT_LIGHTING do
		saved[key] = piece:Base("Lighting", key)
	end
	local n = { piece = piece, owners = { [cast] = { startAt = startAt, untilAt = untilAt } }, done = false, lastK = 0 }
	night = n
	local conn
	local function finish()
		n.done = true
		if conn then
			conn:Disconnect()
		end
		piece:Pop() -- the grade and the Lighting return to base once no other sky cast holds them
		if night == n then
			night = nil
		end
	end
	conn = RunService.Heartbeat:Connect(function()
		local k, live = 0, false
		for owner, w in n.owners do
			if owner.ended then
				continue
			end
			local t = clockOf(owner)
			if t > w.untilAt then
				n.owners[owner] = nil
				continue
			end
			live = true
			k = math.max(k, ramp(t, w.startAt, w.startAt + 0.7) * (1 - ramp(t, w.untilAt - 0.8, w.untilAt)))
		end
		if not live then
			-- Every owner ended early (canceled) or ran past its end: lift from where it stands over 0.3 s.
			if not n.liftFrom then
				n.liftFrom, n.liftK = os.clock(), n.lastK
			end
			k = n.liftK * (1 - ramp(os.clock(), n.liftFrom, n.liftFrom + 0.3))
			if os.clock() > n.liftFrom + 0.3 then
				finish()
				return
			end
		end
		n.lastK = k
		local light = {}
		for key, target in NIGHT_LIGHTING do
			light[key] = mixValue(saved[key], target, k)
		end
		-- Light grade only (gate run 4: -0.18 and a strong blue tint left the white-hot fireflies pale lavender;
		-- the Lighting change and the night floor carry the dark).
		piece:Set({
			Lighting = light,
			ColorCorrection = { Brightness = -0.06 * k, Contrast = 0.15 * k, Saturation = 0, TintColor = Color3.new(1, 1, 1):Lerp(NIGHT_TINT, k) },
		})
	end)
	return n
end

M.Q = function(cast)
	local k, pal, fp = cast.k, cast.palette, cast.fp
	local W, C = k.windupAt, k.contactAt
	local flashAt = cast.flashAt or (C + 3.1)
	local pulses = cast.pulseTimes
	local reduced = qualityOf(cast) == "Reduced"
	local dir = unitFlat(fp.direction or -Vector3.zAxis)
	local centreFp = (fp.parts and fp.parts[1] and fp.parts[1].origin) or fp.origin or cast.casterFloor
	local fieldR = (fp.parts and fp.parts[1] and fp.parts[1].radius) or fp.radius or 40
	-- The swarm stands 16 ahead of the caster so the follow camera frames it whole and stays outside it.
	local swarmBase = floorAt(cast, centreFp + dir * 16)
	acquireNight(cast, W, k.tailUntil)
	-- Pulse brightness at t: out of time before the first pulse, then synchronised spikes, each brighter.
	local function pulseLevel(t)
		local level = 0
		for i, p in pulses do
			-- The third (last) pulse holds at full until the flash: the held frame is the brightest field before white.
			local s = if i == #pulses and t >= p then 1 - ramp(t, flashAt + 0.05, flashAt + 0.3) else spike(t, p, 0.22, 0.45)
			level = math.max(level, s * (0.45 + 0.275 * (i - 1)))
		end
		return level
	end
	cast.syncGlow = function(t, light)
		local rhythm = ramp(t, C + 0.5, (pulses[1] or C + 1) - 0.05)
		local free = 0.55 + 0.45 * math.sin(t * 5.3 + light.seed * 11)
		local sync = 0.35 + 0.65 * pulseLevel(t) / 1.0
		local flare = spike(t, flashAt, 0.03, 0.12)
		return math.max(free * (1 - rhythm) + sync * rhythm, flare * 1.4)
	end
	lanternGlow(cast, function(t)
		return 0.4 + 0.5 * ramp(t, W, W + 0.4) + 0.7 * pulseLevel(t) + 0.8 * spike(t, flashAt, 0.04, 0.3)
	end, flashAt + 0.6)
	-- One light rises, then ten.
	local first = ownPart(cast, "ball", Enum.Material.Neon, pal.saturated, nil, "orb")
	local ten = {}
	local rnd = rngFor(cast, 900)
	for i = 1, 10 do
		local a = rnd:NextNumber(0, math.pi * 2)
		local r = rnd:NextNumber(8, fieldR * 0.8)
		local p = ownPart(cast, "ball", Enum.Material.Neon, pal.saturated, nil, "orb")
		if p then
			table.insert(ten, { part = p, base = floorAt(cast, centreFp + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)), seed = rnd:NextNumber(), at = W + 0.55 + i * 0.02 })
		end
	end
	-- Then a thousand (lead return 1, 2 Dec: the held frame was a black field with one helix column; the kit's
	-- fireflies over the whole field did not read). The field motes rise from the floor everywhere in the footprint
	-- that the follow camera sees, about 3 in 5 settle onto the ground, bricks and grass (0.4-3.5 up) and the rest
	-- hang in the air up to 50 high, so the points spread over the whole visible field and sky. Every third is a
	-- white-hot core. They blink out of time, fall into the rhythm, and the third pulse holds until the flash, so
	-- the held frame is the brightest field before white. Far points are drawn larger so they stay points, not dust.
	local field = {}
	local fieldCount = if reduced then 110 else 160
	cast.fieldBudget = fieldCount + 20 -- the held-light motes keep their own budget on top (lead condition 5)
	local cam0 = Workspace.CurrentCamera and Workspace.CurrentCamera.CFrame or CFrame.lookAt(cast.casterFloor - dir * 24 + UP * 10, cast.casterFloor)
	local swarmAt = W + 0.75
	local riseAt = swarmAt -- the thousand rise right after the one and the ten, before the release
	for i = 1, fieldCount do
		local base
		for _ = 1, 12 do
			local a = rnd:NextNumber(0, math.pi * 2)
			local r = fieldR * 0.97 * math.sqrt(rnd:NextNumber())
			local p = centreFp + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
			local rel = p - cam0.Position
			if rel.Magnitude > 14 and rel.Unit:Dot(cam0.LookVector) > 0.45 then
				base = p
				break
			end
		end
		if base then
			local part = ownPart(cast, "ball", Enum.Material.Neon, if i % 2 == 0 then Color3.new(1, 1, 1) else pal.saturated, fieldCount + 20, "orb")
			if not part then
				break
			end
			local floor = floorAt(cast, base)
			local settles = rnd:NextNumber() < 0.6
			local high = if settles then rnd:NextNumber(3, 9) elseif i % 16 == 0 then rnd:NextNumber(44, 52) else 4 + 26 * rnd:NextNumber() ^ 1.4
			table.insert(field, {
				part = part,
				floor = floor,
				hang = high,
				rest = if settles then rnd:NextNumber(0.4, 3.5) else high,
				settleAt = riseAt + 0.9 + rnd:NextNumber(0, 0.5),
				at = riseAt + rnd:NextNumber(0, 0.7),
				seed = rnd:NextNumber(),
				hot = i % 2 == 0,
			})
		end
	end
	-- A faint guide where the first light rose (secondary only: the field is the hero).
	local helix = acquire(cast, "HelixRibbon", { material = Enum.Material.SmoothPlastic, color = pal.dark, outline = false, transparency = 0.72 })
	-- The field goes dark under the fireflies: a night-blue floor layer inside the footprint (gate run 3: the
	-- Director's cast light lit the plastic floor lime under the night). Palette dark, alpha blended, a softer
	-- outer band so no hard disc edge reads; fades with the night.
	local nightFloor = {}
	for i, spec in { { r = fieldR * 0.97, tr = 0.5 }, { r = fieldR * 0.8, tr = 0.12 } } do
		local d = ownPart(cast, "disc", Enum.Material.SmoothPlastic, pal.dark)
		if d then
			table.insert(nightFloor, { part = d, r = spec.r, tr = spec.tr, y = 0.08 + 0.04 * i })
		end
	end
	local floorCentre = floorAt(cast, centreFp)
	element(cast, function(t)
		local dark = ramp(t, W, W + 0.7) * (1 - ramp(t, k.tailUntil - 0.8, k.tailUntil))
		for _, f in nightFloor do
			f.part.Size = Vector3.new(0.2, f.r * 2, f.r * 2)
			f.part.CFrame = CFrame.new(floorCentre + UP * f.y) * CFrame.Angles(0, 0, math.pi / 2)
			f.part.Transparency = 1 - (1 - f.tr) * dark
		end
		return t < k.tailUntil
	end)
	local streaks = {}
	for _ = 1, (if reduced then 8 else 20) do
		local h = acquire(cast, "BeamCylinder", { material = Enum.Material.Neon, color = pal.core, outline = false, transparency = 0 })
		if h then
			local a = rnd:NextNumber(0, math.pi * 2)
			local r = rnd:NextNumber(3, fieldR * 0.9)
			table.insert(streaks, { h = h, base = floorAt(cast, centreFp + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)), len = rnd:NextNumber(5, 10) })
		end
	end
	element(cast, function(t)
		-- One light, then ten.
		if first then
			local u = lin(t, W + 0.25, W + 0.9)
			local p = socketOf(cast):Lerp(swarmBase + UP * 18, smooth(u))
			first.Size = Vector3.one * (1.2 + 0.4 * math.sin(t * 7))
			first.CFrame = CFrame.new(p)
			first.Transparency = if t < W + 0.25 or t > swarmAt + 0.3 then 1 else 0
		end
		for _, m in ten do
			local u = lin(t, m.at, m.at + 0.7)
			local p = m.base + UP * (1 + 14 * smooth(u)) + Vector3.new(math.sin(t * 2 + m.seed * 9), 0, math.cos(t * 2.3 + m.seed * 7)) * 0.8
			m.part.Size = Vector3.one * 0.9
			m.part.CFrame = CFrame.new(p)
			m.part.Transparency = if t < m.at or t > C + 0.3 then 1 else 0.1
		end
		local level = pulseLevel(t)
		local rhythm = ramp(t, C + 0.5, (pulses[1] or C + 1) - 0.05)
		local flare = spike(t, flashAt, 0.03, 0.15)
		-- The field motes hand over to the flash at once (streaks, pops, FieldFlash): the flash is short and thin, so
		-- the held frame is the third pulse, never the white flash (gate rework run 1 held flash + 0.04).
		local out = lin(t, flashAt, flashAt + 0.08)
		local camPos = cameraPos()
		for _, m in field do
			if t < m.at then
				m.part.Transparency = 1
				continue
			end
			local rise = smooth(lin(t, m.at, m.at + 0.9))
			local settle = smooth(lin(t, m.settleAt, m.settleAt + 0.6))
			local y = (m.hang + (m.rest - m.hang) * settle) * rise
			local wander = Vector3.new(math.sin(t * 1.7 + m.seed * 20), math.sin(t * 2.1 + m.seed * 13) * 0.5, math.cos(t * 1.9 + m.seed * 17)) * (0.9 * (1 - settle) + 0.15)
			local p = m.floor + UP * (0.4 + y) + wander
			local free = 0.5 + 0.5 * math.sin(t * 6 + m.seed * 30)
			local sync = 0.3 + 0.7 * level
			local blink = free * (1 - rhythm) + sync * rhythm
			local far = clamp((p - camPos).Magnitude / 40, 0.5, 2)
			m.part.Size = Vector3.one * ((if m.hot then 0.95 else 0.55) + (if m.hot then 1.5 else 1.05) * blink) * far
			m.part.Color = if m.hot then Color3.new(1, 1, 1) else pal.saturated:Lerp(pal.core, clamp(0.25 * level + flare, 0, 1))
			m.part.CFrame = CFrame.new(p)
			m.part.Transparency = if (p - camPos).Magnitude < 9 or t >= flashAt then 1 else 0.05 + 0.15 * (1 - blink) * (1 - rhythm)
		end
		if helix then
			local h = Q_SWARM * smooth(lin(t, W + 0.25, swarmAt + 0.6))
			helix:SetSize(Vector3.new(0.12, 1, 0.12) * math.max(1, h) + Vector3.new(2, 0, 2))
			helix:PivotTo(CFrame.new(swarmBase) * CFrame.Angles(0, t * 1.4, 0))
			helix:SetColor(pal.dark:Lerp(pal.saturated, 0.12 + 0.2 * level + 0.4 * flare))
			helix:SetTransparency(if t < W + 0.25 then 1 else math.min(1, 0.72 + 0.28 * out))
		end
		-- The flash: a short white streak up from points across the field (no floor disc, no camera wash).
		for _, s in streaks do
			local u = lin(t, flashAt, flashAt + 0.1)
			local fade = lin(t, flashAt + 0.1, flashAt + 0.35)
			if t < flashAt then
				s.h:SetTransparency(1)
			else
				s.h:SetSize(Vector3.new(0.5, s.len * (0.2 + 0.8 * u), 0.5))
				s.h:PivotTo(CFrame.new(s.base + UP * 0.5))
				s.h:SetTransparency(0.05 + 0.95 * fade)
			end
		end
		return t < flashAt + 0.6
	end)
	-- Niagara: the field of rising fireflies (source and path), tiled across the disc in bursts about 28 studs across
	-- (never one field-sized camera card); each pulse replays the tiles brighter; the flash snaps at every tile.
	local tiles = { centreFp + UP * 1 }
	local ring = if reduced then 3 else 6
	for i = 1, ring do
		local a = (i - 0.5) / ring * math.pi * 2
		table.insert(tiles, floorAt(cast, centreFp + Vector3.new(math.cos(a), 0, math.sin(a)) * fieldR * 0.55) + UP * 1)
	end
	local fields = {}
	at(cast, swarmAt - 0.1, function()
		for _, p in tiles do
			table.insert(fields, speciesBurst(cast, "FireflyField", { at = p, size = 28, loopFor = flashAt - swarmAt + 0.1, color = { emissive = pal.saturated, dark = pal.dark } }, { "Energy", "EnergyMotes" }))
		end
	end)
	for i, p in pulses do
		at(cast, p - 0.05, function()
			local b = 0.45 + 0.275 * (i - 1)
			for _, tp in tiles do
				speciesBurst(cast, "FireflyField", { at = tp, size = 28, brightness = b, color = { emissive = pal.saturated, dark = pal.dark } }, { "Energy", "EnergyMotes" })
			end
		end)
	end
	at(cast, flashAt, function()
		for _, h in fields do
			stopFlip(h)
		end
		for _, tp in tiles do
			speciesBurst(cast, "FieldFlash", { at = tp - UP * 1, size = 20, color = { emissive = pal.saturated, dark = pal.dark } }, { "Energy", "SparkShower" })
		end
	end)
	cast.lightSource = function()
		return swarmBase + UP * Q_SWARM * 0.5
	end
end

-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Cast lifecycle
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
	stats.active -= 1
	task.delay(0.1, function()
		casts[cast.id] = nil
	end)
end

local function begin(payload)
	local k = payload.abilityKit
	if casts[payload.castId] then
		return
	end
	local caster = type(k.caster) == "table" and k.caster or {}
	local fp = k.footprint or {}
	local partsInfo = k.parts or {}
	local hookDelay = type(k.hook) == "table" and k.hook.delay or nil
	local cast = {
		id = payload.castId,
		k = k,
		payload = payload,
		slot = k.slot,
		beat = k.beat,
		finisher = k.finisher,
		fp = fp,
		parts = partsInfo,
		hookDelay = hookDelay,
		-- The species art palette (the kit's palette roles are night blue for the shared Director/reaction layers).
		palette = ART,
		casterKind = caster.kind or (if payload.actor == "Player" then "avatar" else "pet"),
		userId = caster.userId or payload.ownerId,
		speciesId = k.speciesId,
		info = { windupAt = k.windupAt, releaseAt = k.releaseAt, contactAt = k.contactAt, tailUntil = k.tailUntil, parts = partsInfo },
		events = {},
		elements = {},
		handles = {},
		own = {},
		ownCount = 0,
	}
	-- Flash times (server clock) from the op; landing times are the parts with share > 0.
	cast.flashTimes = {}
	for _, f in (hookDelay and hookDelay.flashes) or {} do
		if type(f.at) == "number" then
			table.insert(cast.flashTimes, f.at)
		end
	end
	table.sort(cast.flashTimes)
	cast.flashAt = cast.flashTimes[1]
	cast.lastFlash = cast.flashTimes[#cast.flashTimes]
	cast.pulseTimes = {}
	for _, part in partsInfo do
		if (part.share or 0) > 0 and type(part.at) == "number" and part.at > (k.contactAt or 0) + 0.05 then
			table.insert(cast.pulseTimes, part.at)
		end
	end
	table.sort(cast.pulseTimes)
	local origin = typeof(payload.origin) == "Vector3" and payload.origin or (fp.origin or Vector3.zero)
	cast.floorY = (fp.origin and fp.origin.Y) or (fp.parts and fp.parts[1] and fp.parts[1].origin.Y) or (origin.Y - 3)
	cast.casterFloor = floorAt(cast, Vector3.new(origin.X, cast.floorY, origin.Z))
	if cast.casterKind == "pet" then
		cast.model = companion(cast.userId, cast.speciesId)
	end
	casts[cast.id] = cast
	stats.casts += 1
	stats.active += 1
	local script_ = M[cast.slot]
	if script_ then
		local ok, err = pcall(script_, cast)
		if not ok then
			warn("[S31] " .. tostring(cast.slot) .. ": " .. tostring(err))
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
					warn("[S31] event: " .. tostring(err))
				end
			end
			for i = #cast.elements, 1, -1 do
				local ok, alive = pcall(cast.elements[i], t)
				if not ok then
					warn("[S31] element: " .. tostring(alive))
					table.remove(cast.elements, i)
				elseif not alive then
					table.remove(cast.elements, i)
				end
			end
		end
	end
	stepLights()
	for _, cast in casts do
		if not cast.ended then
			law11Pass(cast)
			if clockOf(cast) > cast.k.tailUntil + 0.15 then
				endCast(cast)
			end
		end
	end
end

local function onVerb(payload)
	if payload.verb ~= "Mark" or type(payload.targets) ~= "table" then
		return
	end
	local cast = casts[payload.castId]
	if not cast then
		return
	end
	local popped = false
	for _, target in payload.targets do
		if type(target) == "table" and target.delay and target.enemyId ~= nil then
			if target.phase == "apply" then
				addLight(cast, target)
				if cast.onApply then
					pcall(cast.onApply, target)
				end
			elseif target.phase == "detonate" then
				popLights(cast, target)
				popped = true
			end
		end
	end
	if popped then
		stats.flashes += 1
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
		onVerb(payload)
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

local MESHES = { "StarBurst", "SpikeSingle", "BeamCylinder", "SphereHex", "GlassPane", "HelixRibbon" }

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
	-- body belongs to the universal avatar cast clip: S31 writes no avatar joints; its hand effects read the hand.
	RunService:BindToRenderStep("BlueflashCastPose", Enum.RenderPriority.Character.Value + 2, function()
		if next(casts) then
			performPets()
		end
	end)
	RunService.Heartbeat:Connect(function()
		if next(casts) or next(lights) then
			step()
		end
	end)
	local function warm()
		task.spawn(function()
			pcall(Pool.Prewarm, MESHES, 2)
		end)
		pcall(Flip.Preload, {
			{ SPECIES_LIB, "LanternPop" }, { SPECIES_LIB, "RocketBurst" }, { SPECIES_LIB, "FireflyField" }, { SPECIES_LIB, "FieldFlash" },
			{ "Energy", "Starburst" }, { "Energy", "SparkShower" }, { "Energy", "EnergyMotes" }, { "Energy", "EnergyImpact" },
			{ "Energy", "MuzzleFlare" }, { "Energy", "ChargeOrb" }, { "Energy", "RingPulse" },
			{ "Impact", "SmokeLinger" }, { "Impact", "ImpactFlash" },
		})
	end
	warm()
end

-- Studio probes.
function Species.Debug()
	local out = { stats = table.clone(stats), casts = {}, lights = 0 }
	for id, cast in casts do
		table.insert(out.casts, { id = id, slot = cast.slot, beat = cast.beat, kind = cast.casterKind, events = #cast.events, elements = #cast.elements, handles = #cast.handles, own = cast.ownCount, quality = cast.q, flashes = cast.flashTimes })
	end
	for _ in lights do
		out.lights += 1
	end
	return out
end

local studioOwner = IS_STUDIO and localPlayer and localPlayer:FindFirstChild("BlueflashStudioBridge")
if not studioOwner then
	Species.Start()
	if IS_STUDIO and localPlayer then
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "BlueflashStudioBridge"
		bridge.OnInvoke = function(command, args)
			if command == "debug" then
				return Species.Debug()
			elseif command == "bench" then
				-- Cost of one pet re-pose (the Q stance at its first pulse), averaged over `n` calls on a live S31 pet.
				local model = companion(localPlayer.UserId, KIT_ID)
				if not model then
					return { error = "no S31 companion" }
				end
				local fake = { slot = "Q", info = { windupAt = 0, releaseAt = 1.2, contactAt = 1.3, tailUntil = 5.5 }, flashAt = 4.4, pulseTimes = { 2.3, 3.0, 3.7 }, flashTimes = { 4.4 }, k = {} }
				local n = (args and args.n) or 200
				local deltas = performPet(fake, 2.3)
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
			elseif command == "resetStats" then
				stats.poseMicros, stats.poseFrames, stats.poseMaxMicros, stats.peakOwnParts = 0, 0, 0, stats.ownParts
				stats.law11Faded, stats.lightsLanded, stats.lightsPopped, stats.lightsSkipped, stats.flashes = 0, 0, 0, 0, 0
				return true
			end
			return nil
		end
		bridge.Parent = localPlayer
	end
end

return Species
