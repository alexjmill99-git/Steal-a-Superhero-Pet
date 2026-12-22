--!nonstrict
-- S16 Verdigris species layers for the pet ability overhaul (Phase 4 batch 3, claude-ability-s16-1201).
--
-- Kit: Shared.Pets.AbilityKits.S16 (roster-4 "S16 Verdigris": transmutation, Tier 2, Standard, copper orange and
-- patina green). Template: S13 Haildrum's skinned body-plan seam, with plumbing copied from batch 1's S07 Switchstep (the
-- same "sprawler" kind): VerdigrisRig, BodyPlanPose profile "sprawler". Loaded by the Cast Director's species loader
-- from controllers/AbilitySpecies.
--
-- Self-starting: listens to EchowingNet.CastFX itself and acts only while ReplicatedStorage.AbilityOverhaul is true and
-- only for casts whose abilityKit.kitId == "S16". The Cast Director draws the shared spectacle stack (aura, dim, impact
-- frames, hit-stop, shake, light, rings, dust skirt); GroundReaction and EnemyReaction draw ground marks, debris, the
-- statues' Freeze shell, the Mark glyph and the other enemy verbs. This module draws what is the newt's own:
--   * the patina on enemies (hook "Patina", server op `stage`): crust plates at the feet (stage 1), to the waist (stage
--     2), a copper statue casing with a lit copper edge (stage 3), and the ring of flakes when R or Q strips it, all from
--     the server's enemy-less stage targets on Mark CastVerbs (phase = "stage", key = "Patina"); outside any one cast;
--   * the hero shapes: spit globs and crystal blooms (M1), the crystal tide with its 26-tall curling crest and the copper
--     plates (E), the patina film and its ring of crystal fronds (F), the standing wave of polished copper (R), and the
--     creeping patina field, the green sky, the 48-tall copper statue of the newt and the bell that shatters it (Q);
--   * the species Niagara layers (library "Verdigris": PatinaBloom, FlakeRing, StatueShatter) and the
--     shared Energy and Impact bakes;
--   * the cast performance of the pet on VerdigrisRig (composed onto BodyPlanPose's bones at RenderPriority
--     Character+2, after PetController), keyed by anatomical channel through CHANNEL_MAP. The avatar's body belongs to
--     the universal cast clip (v221): S16 never poses it; manual spits leave from PetController's "Hand" socket.
-- Clocks: every cast layer runs on CastDirector.Clock(castId) (server time less hit-stop) from the server events
-- (windupAt, releaseAt, contactAt, parts[].at, tailUntil); casts end on that clock (batch 1, G19), never on a
-- real-time net. Crusts, bursts of unseen casts and the sky run on server time.
-- Law 11: every species part (pooled meshes and own parts) is faded each frame, after its layer posed it, through
-- GroundReaction.WarningFactor(p, true) with its column tested no lower than the floor (batch 1, B7).
-- Law 10: drawn floor art stays inside each part's footprint; standing art (crystals, waves, the monument) is the hero.
--
-- Studio entry: S16StudioBridge (debug, bench, resetStats, layerLog) on the local player. Stats = { poseMicros,
-- poseFrames, poseMaxMicros } for the gate tool.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local controllers = script.Parent.Parent
local CastDirector = require(controllers:WaitForChild("CastDirector"))
local Pool = require(controllers:WaitForChild("VfxMeshPool"))
local Flip = require(controllers:WaitForChild("AbilityFlipbookPlayer"))
-- Soft-hero retrofit G02 (claude-retrofit-g02-1209, 9 Dec): spit globs on Soft.Glob, R haze slabs as smoke points, the
-- white-hot lip and crack bars as Neon BeamCylinder kit meshes, the hook's copper casing slabs carry the stud texture.
local Soft = nil
do
	local m = controllers:FindFirstChild("AbilitySoftVolume")
	if m and m:IsA("ModuleScript") then
		local ok, r = pcall(require, m)
		Soft = if ok then r else nil
	end
end
local STUD_TILE = "rbxassetid://87617840836162" -- F4 chunk B StudTile (4 studs per tile = 1-stud pitch)
local Ground = require(controllers:WaitForChild("GroundReaction"))
local PetControllerOk, PetController = pcall(require, controllers:WaitForChild("PetController"))
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Kits = require(Shared:WaitForChild("Pets"):WaitForChild("AbilityKits"))
local BodyPlanPose = require(Shared:WaitForChild("Pets"):WaitForChild("BodyPlanPose"))

local KIT_ID = "S16"
local LIB = "Verdigris" -- species Niagara library (S16VerdigrisNiagara), registered at module start
local UP = Vector3.yAxis
local rad = math.rad
local clamp = math.clamp
local localPlayer = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()

local Species = {}

-- Species bakes, registered as AbilityLibrary.Verdigris (generated from the bake manifest and upload receipts).
do
	local Vfx = Shared:FindFirstChild("Vfx")
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("S16VerdigrisNiagara")
	if libModule and mine then
		local ok, lib = pcall(require, libModule)
		local ok2, entries = pcall(require, mine)
		if ok and ok2 and type(lib) == "table" and type(entries) == "table" and next(entries) ~= nil then
			lib[LIB] = lib[LIB] or entries
		end
	end
end

-- ── Palette (kit) ────────────────────────────────────────────────────────────────────────────────
local CORE = Color3.fromRGB(255, 244, 226) -- warm white-hot
local SAGE = Color3.fromRGB(132, 170, 140) -- chalky verdigris sage (saturated): patina
local SAGE_HOT = Color3.fromRGB(196, 228, 200)
local VERD = Color3.fromRGB(98, 142, 112) -- deeper patina crust
local CHALK = Color3.fromRGB(176, 202, 178) -- pale chalky crust
local COPPER = Color3.fromRGB(214, 116, 56) -- copper orange (complement): statues
local COPPER_HOT = Color3.fromRGB(255, 198, 140)
local COPPER_DEEP = Color3.fromRGB(150, 78, 38) -- weathered copper plates
local POLISH = Color3.fromRGB(240, 160, 92) -- polished copper (accent): R's wave
local DARK = Color3.fromRGB(58, 36, 22) -- deep bronze-brown (alpha haze, outline shells)
-- Q "Copper winter" sky: a muted green grade and air (one per client).
local SKY_TINT = Color3.fromRGB(196, 222, 198)
local SKY_AIR = Color3.fromRGB(150, 188, 156)
local SKY_DECAY = Color3.fromRGB(70, 96, 74)
-- Hook numbers (kit "Patina"; the server's `stage` op is the authority, these only time the client crust).
local STAGE_NEED = 3
local STAGE_LIFE = 6
local STATUE_LIFE = 6
-- The Q monument: the newt's own rig, pitched nose-up with its crest (gills) raised. Bone rotations in degrees.
local MONUMENT_PITCH = 14
local MONUMENT_POSE = { Head = { 18, 0, 0 }, GillL = { 0, -50, 40 }, GillR = { 0, 50, -40 }, Tail1 = { -14, 0, 0 }, Tail2 = { -10, 0, 0 }, Jaw = { -6, 0, 0 } }

-- ── State ────────────────────────────────────────────────────────────────────────────────────────
local casts = {} -- castId -> cast
local crusts = {} -- enemy id -> patina crust (outlives its cast)
local folder
local partFree = {}
local stats = { casts = 0, active = 0, crusts = 0, statues = 0, bursts = 0, ownParts = 0, peakOwnParts = 0, law11Faded = 0, poseMicros = 0, poseFrames = 0, poseMaxMicros = 0 }
Species.Stats = stats
local layerLog = {} -- Studio: { castId, slot, layer, at } first appearance of each layer

local function enabled()
	return true
end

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

-- 0 before a, rises to 1 over [a, a + rise], holds, falls to 0 over [b - fall, b].
local function window(t, a, rise, b, fall)
	if t < a or t > b then
		return 0
	end
	return math.min(ramp(t, a, a + rise), 1 - ramp(t, b - fall, b))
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

local function turn(d, degrees)
	local a = rad(degrees)
	return (d * math.cos(a) + right(d) * math.sin(a)).Unit
end

local function log(cast, layer)
	if not IS_STUDIO then
		return
	end
	cast.logged = cast.logged or {}
	if not cast.logged[layer] then
		cast.logged[layer] = true
		table.insert(layerLog, { castId = cast.id, slot = cast.slot, layer = layer, at = clockOf(cast) - cast.k.windupAt })
		if #layerLog > 400 then
			table.remove(layerLog, 1)
		end
	end
end

-- Frames. A standing oval faces `normal` (its axis); width runs along `side`, height along world up.
local function standFrame(centre, normal)
	local n = unitFlat(normal)
	local r = right(n)
	return CFrame.fromMatrix(centre, r, n, r:Cross(n))
end

-- A flat oval lying in the plane whose normal is `normal` (UP for the floor, -UP for a sky door seen from below).
local function flatFrame(centre, aim, normal)
	local a = unitFlat(aim)
	local n = normal or UP
	local r = right(a)
	if n.Y < 0 then
		r = -r
	end
	return CFrame.fromMatrix(centre, r, n, r:Cross(n))
end

-- A frame whose +X runs from a to b (CutLine, streak trails).
local function lineFrame(a, b, up)
	local d = b - a
	local len = d.Magnitude
	if len < 1e-3 then
		return CFrame.new(a), 0
	end
	local x = d / len
	local u = up or UP
	if math.abs(x:Dot(u)) > 0.98 then
		u = Vector3.xAxis
	end
	local z = x:Cross(u).Unit
	local y = z:Cross(x)
	return CFrame.fromMatrix((a + b) / 2, x, y, z), len
end

-- A glowing bar from a to b: a Neon BeamCylinder (axis Y, pivot at its base) when the item is a kit mesh, else the old
-- block along +X. Round shading reads narrower than a block face, so the beam is a third wider (notes, G01).
local placeLine -- defined after place()

-- A frame whose +Y runs along `axis` (columns, ring stacks).
local function axisFrame(base, axis)
	local y = axis.Unit
	local x = if math.abs(y.Y) < 0.98 then y:Cross(UP).Unit else Vector3.xAxis
	return CFrame.fromMatrix(base, x, y, x:Cross(y))
end

-- ── Floor ────────────────────────────────────────────────────────────────────────────────────────
local function floorAt(cast, p)
	local ok, sample = pcall(Ground.Sample, p + UP * 3)
	local y0 = (cast and cast.floorY) or p.Y
	if ok and type(sample) == "table" and type(sample.y) == "number" and math.abs(sample.y - y0) < 12 then
		return Vector3.new(p.X, sample.y, p.Z)
	end
	return Vector3.new(p.X, y0, p.Z)
end

-- ── Items: pooled meshes and own parts, with a per-frame law 11 pass ─────────────────────────────
-- An owner is a cast, a crust or a burst owner: { key (pool castId), q, items = {}, handles = {}, own = {}, ownCount, floorY }.
-- Layers set item.base (the unfaded transparency) and pose the item each frame; law11(owner) writes the final value.
local function getFolder()
	if folder and folder.Parent then
		return folder
	end
	folder = Workspace:FindFirstChild("S16VerdigrisFx")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "S16VerdigrisFx"
		folder.Parent = Workspace
	end
	return folder
end

local PARK = CFrame.new(0, -4096, 0)

local function mesh(owner, name, opts)
	opts = opts or {}
	opts.castId = owner.key
	opts.quality = owner.q or "Full"
	opts.lifetime = owner.poolLifetime or 120 -- leak guard only; End (cast clock) or door expiry releases everything
	opts.cframe = opts.cframe or PARK
	local base = opts.transparency or 0
	local ok, h = pcall(Pool.Acquire, name, opts)
	if not ok or not h then
		return nil
	end
	table.insert(owner.handles, h)
	local item = { h = h, base = base, applied = base }
	table.insert(owner.items, item)
	return item
end

local function own(owner, shape)
	local cap = if owner.q == "Reduced" then 50 else 110
	if owner.ownCount >= cap then
		return nil
	end
	local list = partFree[shape]
	local part = list and table.remove(list)
	if not part then
		part = Instance.new("Part")
		part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
		part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		if shape == "ball" then
			local m = Instance.new("SpecialMesh")
			m.MeshType = Enum.MeshType.Sphere
			m.Parent = part
		elseif shape == "cyl" then
			part.Shape = Enum.PartType.Cylinder
		end
		part:SetAttribute("Shape", shape)
		part.Parent = getFolder()
	end
	part.Material = Enum.Material.Neon
	part.Transparency = 1
	owner.ownCount += 1
	stats.ownParts += 1
	stats.peakOwnParts = math.max(stats.peakOwnParts, stats.ownParts)
	table.insert(owner.own, part)
	local item = { p = part, base = 1, applied = 1 }
	table.insert(owner.items, item)
	return item
end

local function freeOwner(owner)
	for _, h in owner.handles do
		pcall(function()
			h:Release()
		end)
	end
	table.clear(owner.handles)
	for _, part in owner.own do
		part.CFrame = PARK
		part.Transparency = 1
		local shape = part:GetAttribute("Shape") or "block"
		partFree[shape] = partFree[shape] or {}
		table.insert(partFree[shape], part)
		stats.ownParts -= 1
	end
	table.clear(owner.own)
	table.clear(owner.items)
	owner.ownCount = 0
end

-- Pose helpers (nil-safe: a denied acquire leaves the layer without that piece).
local function place(item, cf, size)
	if not item then
		return
	end
	if item.h then
		if size then
			item.h:SetSize(size)
		end
		item.h:PivotTo(cf)
	else
		if size then
			item.p.Size = size
		end
		item.p.CFrame = cf
	end
end

function placeLine(item, a, b, width)
	if not item then
		return
	end
	local d = b - a
	local len = d.Magnitude
	if item.h then
		if len < 1e-3 then
			item.h:PivotTo(PARK)
			return
		end
		item.h:SetSize(Vector3.new(width * 1.33, len, width * 1.33))
		item.h:PivotTo(CFrame.lookAt(a, b, if math.abs(d.Unit.Y) > 0.98 then Vector3.xAxis else UP) * CFrame.Angles(-math.pi / 2, 0, 0))
	else
		local cf, segLen = lineFrame(a, b)
		place(item, cf, Vector3.new(math.max(0.2, segLen), width, width))
	end
end

local function vis(item, t)
	if item then
		item.base = clamp(t, 0, 1)
	end
end

local function tint(item, c)
	if not item then
		return
	end
	if item.h then
		item.h:SetColor(c)
	else
		item.p.Color = c
	end
end

local function hide(item)
	if item then
		item.base = 1
		place(item, PARK)
	end
end

local function itemPart(item)
	return item and (item.p or (item.h and item.h.Part))
end

local LAW11_LOW = 4

local function bottomOf(part)
	local cf, s = part.CFrame, part.Size
	local hy = math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z
	-- The lower of the true bottom and the gate's own test (centre minus half the unrotated Size.Y), as baseline-A S13.
	return math.min(part.Position.Y - hy * 0.5, part.Position.Y - s.Y * 0.5)
end

local function law11Factor(p, floorY)
	-- GroundReaction ignores points more than 3 studs under the warning's floor; a part rising from or sinking into
	-- the floor still shows its top, so its column is tested no lower than the floor (lead, 00:45).
	if floorY and p.Y < floorY then
		p = Vector3.new(p.X, floorY, p.Z)
	end
	local ok, f = pcall(Ground.WarningFactor, p, true)
	return if ok and type(f) == "number" then f else 1
end

-- Camera clearing (lead review, 30 Nov; S13's camera-cone precedent): species parts within CLEAR_NEAR studs of the
-- camera, or standing in the line from the camera to the local caster, fade so the portals read ahead of the caster
-- instead of sweeping across the lens. Updated once per frame by updateCamera().
local CLEAR_NEAR, CLEAR_FULL, CLEAR_LINE = 14, 7, 3.5
local camPos, camFocus

local function updateCamera()
	local cam = Workspace.CurrentCamera
	camPos = cam and cam.CFrame.Position or nil
	local char = localPlayer and localPlayer.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	camFocus = hrp and hrp.Position or nil
end

local function cameraFactor(part)
	if not camPos then
		return 1
	end
	local p = part.Position
	local reach = math.min(part.Size.Magnitude * 0.5, 4)
	local d = (p - camPos).Magnitude - reach
	local f = 1
	if d < CLEAR_NEAR then
		f = clamp((d - CLEAR_FULL) / (CLEAR_NEAR - CLEAR_FULL), 0.08, 1)
	end
	if camFocus then
		local seg = camFocus - camPos
		local len2 = seg:Dot(seg)
		if len2 > 1 then
			local u = clamp((p - camPos):Dot(seg) / len2, 0, 1)
			if u > 0.04 and u < 0.92 and (p - (camPos + seg * u)).Magnitude < CLEAR_LINE + math.min(reach, 4) * 0.5 then
				f = math.min(f, 0.2)
			end
		end
	end
	return f
end

local function law11(owner)
	local floorY = owner.floorY or 0
	for _, item in owner.items do
		local part = itemPart(item)
		if part then
			local base = item.base
			local final = base
			if base < 1 then
				local f = cameraFactor(part)
				if owner.always or bottomOf(part) < floorY + LAW11_LOW then -- crusts ride enemies: always tested
					local w = law11Factor(part.Position, floorY)
					if w < 1 then
						stats.law11Faded += 1
					end
					f = math.min(f, w)
				end
				if f < 1 then
					final = 1 - (1 - base) * f
				end
			end
			if final ~= item.applied then
				item.applied = final
				if item.h then
					item.h:SetTransparency(final)
				else
					part.Transparency = final
				end
			end
		end
	end
end

-- ── Flipbooks ────────────────────────────────────────────────────────────────────────────────────
local function burst(owner, library, effect, opts)
	opts.castId = owner.key
	opts.quality = owner.q or "Full"
	opts.speciesId = KIT_ID
	local ok, h = pcall(Flip.Burst, library, effect, opts)
	return if ok then h else nil
end

-- ── Scheduler: events fire once at their time; elements update until they return false ─────────
local function at(cast, time, fn)
	table.insert(cast.events, { at = time, fn = fn })
end

local function element(cast, update)
	table.insert(cast.elements, update)
end

local kitCache
local function kitData()
	if kitCache == nil then
		local ok, kit = pcall(Kits.Get, KIT_ID)
		kitCache = if ok and kit then kit else false
	end
	return kitCache or nil
end


-- ── Primitives ───────────────────────────────────────────────────────────────────────────────────

local function outline(color)
	return { material = Enum.Material.Neon, color = color, outline = true, outlineColor = DARK, transparency = 0 }
end

-- A patina crystal growth: a sage SpikeCluster with a deep bronze outline shell and a white-hot SpikeSingle whose tip
-- stands just above the cluster (the brightest pixels sit on the growth's leading tip).
-- opts (E's chalky patina): { material = SmoothPlastic, coreW = 0.07 } for a matte crystal with only a thin hot edge.
local function newCrystal(owner, color, opts)
	local cr = { coreW = opts and opts.coreW or 0.2 }
	local spec = outline(color or SAGE)
	if opts and opts.material then
		spec.material = opts.material
	end
	cr.spike = mesh(owner, "SpikeCluster", spec)
	cr.core = mesh(owner, "SpikeSingle", { material = Enum.Material.Neon, color = CORE, outline = false, transparency = 0 })
	return cr
end

-- base: floor point; h: full height; w: width; grow 0..1; fade 0..1; lean (radians, toward `toward`); yaw (radians).
local function poseCrystal(cr, base, h, w, grow, fade, lean, yaw, toward)
	if grow <= 0.02 or fade >= 0.99 then
		hide(cr.spike)
		hide(cr.core)
		return
	end
	local frame = CFrame.new(base) * CFrame.Angles(0, yaw or 0, 0)
	if lean and lean ~= 0 then
		local d = unitFlat(toward or frame.LookVector)
		local axis = right(d)
		frame = CFrame.new(base) * CFrame.fromAxisAngle(axis, -lean) * (frame - frame.Position)
	end
	local hh = h * grow
	place(cr.spike, frame, Vector3.new(w, hh, w * 0.75))
	vis(cr.spike, fade)
	place(cr.core, frame, Vector3.new(w * cr.coreW, hh * 1.04, w * cr.coreW))
	vis(cr.core, 0.05 + 0.95 * fade)
end

-- The owner's soft field (shared helper), or nil. Flushed in step() after law11, ended in endCast.
local function softField(owner)
	if owner.soft == nil then
		owner.soft = false
		if Soft and Soft.Ready and Soft.Ready() then
			local floorY = owner.floorY or 0
			local ok, field = pcall(Soft.New, { castId = owner.key, quality = owner.q or "Full", speciesId = "S16", floorY = floorY,
				warning = function(pos)
					return law11Factor(pos, floorY)
				end,
				onError = function(err)
					warn("[S16] soft: " .. tostring(err))
				end })
			owner.soft = ok and field or false
		end
	end
	return owner.soft or nil
end

-- A pool handle that law11 does not drive (the soft helper sets its transparency); freed with the owner.
local function rawMesh(owner, name, opts)
	opts.castId = owner.key
	opts.quality = owner.q or "Full"
	opts.lifetime = owner.poolLifetime or 120
	opts.cframe = PARK
	local ok, h = pcall(Pool.Acquire, name, opts)
	if not ok or not h then
		return nil
	end
	table.insert(owner.handles, h)
	return h
end

-- A spit glob: a sage SphereShell with a white-hot highlight, shedding a sage trail (Soft.Glob, the liquid class).
-- The two own balls are the fallback when the helper or the pool is missing.
local function newGlob(owner, r)
	local field = softField(owner)
	if field then
		local core = rawMesh(owner, "SphereShell", { material = Enum.Material.Neon, color = SAGE_HOT, outline = false, transparency = 1 })
		local shine = rawMesh(owner, "SphereShell", { material = Enum.Material.Neon, color = CORE, outline = false, transparency = 1 })
		if core then
			local ok, glob = pcall(Soft.Glob, field, { colour = SAGE, size = 2 * (r or 1), core = core, shine = shine, glint = SAGE_HOT })
			if ok and glob then
				return { r = r or 1, glob = glob }
			end
		end
	end
	local g = { r = r or 1 }
	g.body = own(owner, "ball")
	if g.body then
		g.body.p.Color = SAGE_HOT
	end
	g.core = own(owner, "ball")
	if g.core then
		g.core.p.Color = CORE
	end
	return g
end

local function poseGlob(g, pos, s, fade)
	if g.glob then
		if not pos or s <= 0.02 or fade >= 0.99 then
			Soft.GlobHide(g.glob)
		else
			Soft.GlobPlace(g.glob, pos, 2 * g.r * s, 1 - fade)
		end
		return
	end
	if not pos or s <= 0.02 or fade >= 0.99 then
		hide(g.body)
		hide(g.core)
		return
	end
	local r = g.r * s
	place(g.body, CFrame.new(pos), Vector3.new(r, r, r) * 2)
	vis(g.body, fade)
	place(g.core, CFrame.new(pos), Vector3.new(r, r, r) * 1.1)
	vis(g.core, fade)
end

local function arc(a, b, apex, u)
	return a:Lerp(b, u) + UP * apex * 4 * u * (1 - u)
end

-- A flat floor disc (DiscRipple) with an alpha bronze under-disc: the patina film.
local function newFilm(owner, color, tr)
	local f = {}
	f.under = own(owner, "cyl")
	if f.under then
		f.under.p.Material = Enum.Material.SmoothPlastic
		f.under.p.Color = DARK
	end
	f.top = own(owner, "cyl")
	if f.top then
		f.top.p.Color = color or SAGE
	end
	f.tr = tr or 0.35
	return f
end

local function poseFilm(f, centre, r, fade)
	if r <= 0.1 or fade >= 0.99 then
		hide(f.under)
		hide(f.top)
		return
	end
	place(f.top, CFrame.new(centre + UP * 0.14) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(0.12, r * 2, r * 2))
	vis(f.top, 1 - (1 - f.tr) * (1 - fade))
	place(f.under, CFrame.new(centre + UP * 0.06) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(0.1, r * 2.02, r * 2.02))
	vis(f.under, 1 - (1 - 0.5) * (1 - fade))
end

-- Flakes: small sage or copper chips flung outward from a point and falling (own blocks; cheap, no pool).
local function flakeSpray(owner, centre, count, speed, color, t0, life, up)
	local chips = {}
	for i = 1, count do
		local chip = own(owner, "block")
		if chip then
			chip.p.Color = if i % 3 == 0 then CORE else color
			local a = (i / count) * math.pi * 2 + (i % 2) * 0.3
			chips[i] = { item = chip, v = Vector3.new(math.cos(a), (up or 0.5) + (i % 4) * 0.18, math.sin(a)) * speed * (0.75 + 0.1 * (i % 5)), spin = Vector3.new(i, i * 2, 3) }
		end
	end
	return function(t)
		local u = t - t0
		if u > life then
			for _, c in chips do
				hide(c.item)
			end
			return false
		end
		for _, c in chips do
			if u < 0 then
				hide(c.item)
			else
				local p = centre + c.v * u + UP * (-30 * u * u)
				if p.Y < (owner.floorY or centre.Y - 20) + 0.2 then
					p = Vector3.new(p.X, (owner.floorY or p.Y) + 0.2, p.Z)
				end
				place(c.item, CFrame.new(p) * CFrame.Angles(c.spin.X * u * 3, c.spin.Y * u * 3, c.spin.Z * u * 3), Vector3.new(0.9, 0.18, 1.3))
				vis(c.item, ramp(u, life * 0.55, life))
			end
		end
		return true
	end
end

-- ── Patina crust on enemies (the hook) ───────────────────────────────────────────────────────────
-- One crust per enemy, outside any cast, driven by the server's stage targets (Mark CastVerb, phase = "stage", key =
-- "Patina"): stage 1 a ring of crust plates at the feet, stage 2 up to the waist, stage 3 a copper statue casing with
-- crust on top and a lit copper edge. A strip bursts it in a ring of flakes. Timed on server time.
local function enemyModel(id)
	for _, m in CollectionService:GetTagged("BatEnemy") do
		if m:GetAttribute("EnemyId") == id then
			return m
		end
	end
	return nil
end

local PATCHES = 10
local statueHighlights = 0

local function newCrust(id, model)
	local cr = { always = true, key = "S16crust:" .. tostring(id), id = id, q = "Full", items = {}, handles = {}, own = {}, ownCount = 0, model = model, stage = 0, shown = 0, plates = {}, casing = {} }
	local cf, size = model:GetBoundingBox()
	cr.size = size
	cr.pivotOffset = model:GetPivot():ToObjectSpace(cf)
	cr.floorY = cf.Position.Y - size.Y * 0.5
	for i = 1, PATCHES do
		local plate = own(cr, "block")
		if plate then
			plate.p.Material = Enum.Material.SmoothPlastic
			plate.p.Color = if i % 3 == 0 then CHALK else VERD
		end
		cr.plates[i] = plate
	end
	for i = 1, 4 do
		local slab = own(cr, "block")
		if slab then
			slab.p.Material = Enum.Material.Metal
			slab.p.Color = COPPER
			-- the casing is a solid slab: it carries the stud texture tinted copper on its broad faces (mesh-requests)
			if not slab.p:FindFirstChild("S16Studs") then
				for _, face in { Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right } do
					local tx = Instance.new("Texture")
					tx.Name = "S16Studs"
					tx.Texture = STUD_TILE
					tx.Face = face
					tx.StudsPerTileU, tx.StudsPerTileV = 4, 4
					tx.Color3 = COPPER
					tx.Parent = slab.p
				end
			end
		end
		cr.casing[i] = slab
	end
	cr.cracks = {}
	for i = 1, 3 do
		local line = mesh(cr, "BeamCylinder", { material = Enum.Material.Neon, color = CORE, outline = false, transparency = 1 }) or own(cr, "block")
		if line and line.p then
			line.p.Color = CORE
		end
		cr.cracks[i] = line
	end
	cr.cap = own(cr, "block")
	if cr.cap then
		cr.cap.p.Material = Enum.Material.SmoothPlastic
		cr.cap.p.Color = VERD
	end
	return cr
end

local function crustFrame(cr)
	local model = cr.model
	if not model or not model.Parent then
		return nil
	end
	return model:GetPivot() * cr.pivotOffset
end

local function freeCrust(cr)
	if cr.highlight then
		cr.highlight:Destroy()
		cr.highlight = nil
		statueHighlights -= 1
	end
	freeOwner(cr)
	crusts[cr.id] = nil
	stats.crusts = math.max(0, stats.crusts - 1)
end

local function poseCrust(cr, now)
	local frame = crustFrame(cr)
	if not frame or now > cr.expiresAt + 0.4 then
		freeCrust(cr)
		return
	end
	local s = cr.size
	local fade = ramp(now, cr.expiresAt, cr.expiresAt + 0.4)
	local grow = ramp(now, cr.changedAt, cr.changedAt + 0.18)
	local level = cr.shown + (cr.stage - cr.shown) * grow
	local w, d, h = s.X * 0.5 + 0.25, s.Z * 0.5 + 0.25, s.Y
	local bottom = frame * CFrame.new(0, -h * 0.5, 0)
	for i, plate in cr.plates do
		local ring = (i - 1) % 5
		local tierIndex = math.floor((i - 1) / 5) -- 0 feet, 1 waist
		local needed = tierIndex + 1
		local a = ring / 5 * math.pi * 2 + tierIndex * 0.6
		local show = clamp(level - (needed - 1), 0, 1)
		if show <= 0.02 then
			hide(plate)
		else
			local y = 1.1 + tierIndex * h * 0.3
			local cf = bottom * CFrame.new(math.cos(a) * w, y, math.sin(a) * d) * CFrame.Angles(0, -a, rad(18 - 36 * (i % 2)))
			place(plate, cf, Vector3.new(0.35, (1.2 + 0.5 * tierIndex) * show, 1.4 + 0.4 * (i % 3)))
			vis(plate, fade)
		end
	end
	local statue = if cr.statue then ramp(now, cr.statueAt, cr.statueAt + 0.25) else 0
	-- With a copper Highlight the enemy itself reads as the statue; the slab casing is the fallback past the budget.
	local casing = if cr.highlight then 0 else statue
	for i, slab in cr.casing do
		if casing <= 0.02 then
			hide(slab)
		else
			local a = (i - 1) * math.pi / 2
			local off = Vector3.new(math.cos(a) * w * 0.98, h * 0.5 * casing, math.sin(a) * d * 0.98)
			local wide = if i % 2 == 1 then Vector3.new(0.3, h * casing, d * 2) else Vector3.new(w * 2, h * casing, 0.3)
			place(slab, bottom * CFrame.new(off), wide)
			vis(slab, fade)
		end
	end
	if statue > 0.02 then
		place(cr.cap, bottom * CFrame.new(0, h * statue + 0.15, 0), Vector3.new(w * 2.1, 0.4, d * 2.1))
		vis(cr.cap, fade)
	else
		hide(cr.cap)
	end
	-- the bell's crack lines across the statue's camera side
	local cracking = cr.crackAt and now >= cr.crackAt and now < cr.crackAt + 0.45
	for i, line in cr.cracks do
		if not cracking or not camPos then
			hide(line)
		else
			local toCam = unitFlat(camPos - frame.Position)
			local face = frame.Position + toCam * (math.max(w, d) + 0.3)
			local sideV = right(toCam)
			local y = (i - 2) * h * 0.25
			local tilt = (i - 2) * 0.5 + 0.35
			local a = face + UP * y - sideV * w * 0.9
			local bEnd = face + UP * (y + tilt * h * 0.3) + sideV * w * 0.9
			placeLine(line, a, a:Lerp(bEnd, ramp(now, cr.crackAt, cr.crackAt + 0.12)), 0.35)
			vis(line, 0)
		end
	end
	if cr.highlight then
		cr.highlight.OutlineTransparency = 0.1 + 0.9 * fade
		cr.highlight.FillTransparency = 0.2 + 0.8 * fade
	end
	law11(cr)
end

local function setCrust(id, stage, need, now, lifetime)
	if id == nil then
		return
	end
	local cr = crusts[id]
	if not cr then
		if stage <= 0 then
			return
		end
		local model = enemyModel(id)
		if not model then
			return
		end
		cr = newCrust(id, model)
		crusts[id] = cr
		stats.crusts += 1
	end
	cr.shown = cr.stage
	cr.stage = math.min(stage, 2)
	cr.changedAt = now
	cr.expiresAt = now + (lifetime or STAGE_LIFE)
	if stage >= need and not cr.statue then
		cr.statue = true
		cr.statueAt = now
		cr.crackAt = now -- the statue sets with a white-hot crackle (and again before the Q bell)
		cr.stage = 2
		stats.statues += 1
		if statueHighlights < 8 and cr.model then
			local hl = Instance.new("Highlight")
			hl.FillColor = COPPER
			hl.OutlineColor = COPPER_HOT
			hl.FillTransparency = 0.2
			hl.OutlineTransparency = 0.1
			hl.DepthMode = Enum.HighlightDepthMode.Occluded
			hl.Adornee = cr.model
			hl.Parent = getFolder()
			cr.highlight = hl
			statueHighlights += 1
		end
	end
end

-- A coated enemy bursts: the FlakeRing bake, a ring of chips, a sage floor shock ring. Drawn on `owner` (the stripping
-- cast when this client knows it, otherwise a short-lived owner of its own).
local bursts = {} -- short-lived owners for bursts of casts this client did not see begin
local function burstAt(owner, where, radius, statue, tNow)
	stats.bursts += 1
	local centre = where + UP * 2.2
	burst(owner, LIB, "FlakeRing", { at = centre, size = 42 * radius / 8, color = { emissive = if statue then COPPER else SAGE, dark = DARK }, lifetime = 1.0 })
	if statue then
		burst(owner, "Impact", "ImpactFlash", { at = centre, size = 10, color = COPPER_HOT, lifetime = 0.25 })
	end
	local ring = mesh(owner, "ShockDisc", { material = Enum.Material.Neon, color = if statue then COPPER_HOT else SAGE_HOT, outline = false, transparency = 0.2 })
	local spray = flakeSpray(owner, centre, if owner.q == "Reduced" then 6 else 12, 16, if statue then COPPER else SAGE, tNow, 0.9, 0.6)
	local t0 = tNow
	return function(t)
		local u = t - t0
		local alive = spray(t)
		if u > 0.6 then
			hide(ring)
		else
			local r = 1 + (radius * 0.95 - 1) * ramp(u, 0, 0.25)
			place(ring, CFrame.new(where + UP * 0.15), Vector3.new(r * 2, 0.4, r * 2))
			vis(ring, 0.15 + 0.85 * ramp(u, 0.2, 0.6))
		end
		return alive or u <= 0.6
	end
end

-- ── Q set piece: the green sky (one per client; a second Copper winter extends it) ──────────────────
local sky = nil

local function acquireSky(cast, untilAt, peakAt)
	if cast.casterKind ~= "avatar" or not localPlayer or cast.userId ~= localPlayer.UserId then
		return nil
	end
	if sky and not sky.done then
		sky.untilAt = math.max(sky.untilAt, untilAt)
		return sky
	end
	local Lighting = game:GetService("Lighting")
	local s = { startAt = cast.k.windupAt, peakAt = peakAt, untilAt = untilAt }
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "S16CopperWinterGrade"
	grade.Parent = Lighting
	s.grade = grade
	local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmo then
		s.atmo = atmo
		s.saved = { Color = atmo.Color, Decay = atmo.Decay, Haze = atmo.Haze, Density = atmo.Density }
	else
		atmo = Instance.new("Atmosphere")
		atmo.Name = "S16CopperWinterAir"
		atmo.Density = 0
		atmo.Parent = Lighting
		s.atmo = atmo
		s.created = true
		s.saved = { Color = atmo.Color, Decay = atmo.Decay, Haze = atmo.Haze, Density = 0 }
	end
	sky = s
	return s
end

local function endSky(s)
	if s.done then
		return
	end
	s.done = true
	if s.grade then
		s.grade:Destroy()
	end
	if s.atmo then
		if s.created then
			s.atmo:Destroy()
		else
			for key, value in s.saved do
				s.atmo[key] = value
			end
		end
	end
	if sky == s then
		sky = nil
	end
end

local function stepSky(now)
	local s = sky
	if not s then
		return
	end
	if now > s.untilAt + 0.05 then
		endSky(s)
		return
	end
	local k = math.min(ramp(now, s.startAt, s.peakAt), 1 - ramp(now, s.untilAt - 0.9, s.untilAt))
	s.level = k
	local g = s.grade
	g.TintColor = Color3.new(1, 1, 1):Lerp(SKY_TINT, 0.6 * k)
	g.Saturation = -0.12 * k
	g.Brightness = -0.04 * k
	g.Contrast = 0.12 * k
	local a = s.atmo
	local saved = s.saved
	a.Color = saved.Color:Lerp(SKY_AIR, k)
	a.Decay = saved.Decay:Lerp(SKY_DECAY, k)
	a.Haze = saved.Haze + (0.3 - saved.Haze) * k
	a.Density = saved.Density + (0.1 - saved.Density) * k
end

-- ── Cast performance on VerdigrisRig (skinned body-plan, BodyPlanPose "sprawler") ─────────────────
-- Performances are keyed by anatomical channel; CHANNEL_MAP is the one table from channel to this rig's bones (a rebuilt
-- rig is a map edit). Channels are model-space rotations (and a spine translation) composed onto BodyPlanPose's per-bone
-- basis, as S13 does on HaildrumRig and S07 on SwitchstepRig (same sprawler conventions): bones BodyPlanPose drives are
-- multiplied, the rest written absolutely and reset when no cast poses them. Model space: forward -Z, up +Y, right +X.
-- +X pitches a bone nose-up; a right forelimb (+X side) rolls up with +Z and swings forward with +Y, the left mirrors;
-- the tail lifts with -X and swings with Y; the gills fan outward with Y (left -Y, right +Y) and lift with Z.
local CHANNEL_MAP = {
	spine = "Body", chest = "Chest", head = "Head", jaw = "Jaw", gillL = "GillL", gillR = "GillR",
	foreL = "FrontL", foreLowerL = "FrontLowerL", forePawL = "FrontPawL",
	foreR = "FrontR", foreLowerR = "FrontLowerR", forePawR = "FrontPawR",
	hindL = "HindL", hindLowerL = "HindLowerL", hindPawL = "HindPawL",
	hindR = "HindR", hindLowerR = "HindLowerR", hindPawR = "HindPawR",
	tail1 = "Tail1", tail2 = "Tail2", tail3 = "Tail3", tail4 = "Tail4",
}

local function restWorld(bone)
	local parent = bone.Parent
	if parent and parent:IsA("Bone") then
		return restWorld(parent) * bone.CFrame
	end
	return (if parent and parent:IsA("BasePart") then parent.CFrame else CFrame.identity) * bone.CFrame
end

local rigCache = setmetatable({}, { __mode = "k" })

local function rigFor(model)
	local cached = rigCache[model]
	if cached ~= nil then
		return cached or nil
	end
	local bones = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Bone") then
			bones[d.Name] = d
		end
	end
	if not bones.Body then
		rigCache[model] = false
		return nil
	end
	local species = model:GetAttribute("SpeciesId") or KIT_ID
	local profile = BodyPlanPose.Has(species) and BodyPlanPose.Get(species) or nil
	local driven = {}
	for _, name in (profile and profile.drives) or {} do
		driven[name] = true
	end
	local pivotInv = model:GetPivot():Inverse()
	local rig = { map = {}, scale = (profile and profile.Scale) or 1, touched = {} }
	for channel, boneName in CHANNEL_MAP do
		local bone = bones[boneName]
		if bone then
			local basis = (pivotInv * restWorld(bone)).Rotation
			rig.map[channel] = { bone = bone, basis = basis, inv = basis:Inverse(), driven = driven[boneName] == true }
		end
	end
	rig.castOrigin = bones.CastOrigin
	rig.head = bones.Head
	rigCache[model] = rig
	return rig
end

local function repose(rig, deltas)
	local seen = {}
	for channel, d in deltas do
		local entry = rig.map[channel]
		if entry then
			local delta = d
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

-- Pose keys: { t, pose = { channel = { rx, ry, rz, px?, py?, pz? } (degrees, studs) } }, eased between keys.
local function poseAt(keys, t)
	if t <= keys[1].t then
		return keys[1].pose, keys[1].pose, 0
	end
	for i = 1, #keys - 1 do
		local a, b = keys[i], keys[i + 1]
		if t <= b.t then
			return a.pose, b.pose, smooth((t - a.t) / math.max(1e-3, b.t - a.t))
		end
	end
	return keys[#keys].pose, keys[#keys].pose, 0
end

local ZERO6 = { 0, 0, 0, 0, 0, 0 }
local function blendKeys(keys, t)
	local a, b, k = poseAt(keys, t)
	local out = {}
	local names = {}
	for name in a do
		names[name] = true
	end
	for name in b do
		names[name] = true
	end
	for name in names do
		local va, vb = a[name] or ZERO6, b[name] or ZERO6
		local v = {}
		for i = 1, 6 do
			v[i] = (va[i] or 0) + ((vb[i] or 0) - (va[i] or 0)) * k
		end
		if math.abs(v[1]) + math.abs(v[2]) + math.abs(v[3]) + math.abs(v[4]) + math.abs(v[5]) + math.abs(v[6]) > 1e-3 then
			out[name] = CFrame.new(v[4], v[5], v[6]) * CFrame.Angles(rad(v[1]), rad(v[2]), rad(v[3]))
		end
	end
	return out
end

local REST = {}

-- One distinct performance per move. The newt's gills and jaw start every spit; its forepaws and tail drive the tide;
-- the whole body presses flat and shivers to shed the film; a sideways whip of body and tail throws the polish; on the
-- Q it rears, raises its crest (gills and head up, tail lifted) and holds perfectly still until the bell.
local function performance(cast)
	if cast.keys then
		return cast.keys
	end
	local k = cast.k
	local W, Rl, C, T = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local keys = {}
	if cast.slot == "M1" then
		local b = k.beat or 1
		if b == 1 then
			local draw = { head = { 14, 0, 0 }, jaw = { -8, 0, 0 }, gillL = { 0, -28, 10 }, gillR = { 0, 28, -10 }, chest = { 6, 0, 0 }, spine = { 0, 0, 0, 0, 0, 0.25 } }
			local spit = { head = { -10, 0, 0 }, jaw = { -26, 0, 0 }, gillL = { 0, -40, 18 }, gillR = { 0, 40, -18 }, chest = { -6, 0, 0 }, spine = { -4, 0, 0, 0, 0, -0.35 }, tail1 = { 0, 8, 0 }, tail2 = { 0, 10, 0 } }
			keys = { { t = W, pose = REST }, { t = Rl, pose = draw }, { t = C, pose = spit }, { t = T, pose = REST } }
		elseif b == 2 then
			local coil = { head = { 6, 34, 0 }, chest = { 0, 18, 0 }, spine = { 0, 12, 0 }, foreR = { 0, -10, 30 }, foreLowerR = { 24, 0, 0 }, gillL = { 0, -20, 8 }, gillR = { 0, 20, -8 }, tail1 = { 0, -16, 0 }, tail2 = { 0, -20, 0 } }
			local sweep = { head = { -6, -30, 0 }, jaw = { -22, 0, 0 }, chest = { 0, -16, 0 }, spine = { 0, -10, 0 }, foreR = { 0, 40, -14 }, foreLowerR = { -16, 0, 0 }, gillL = { 0, -36, 16 }, gillR = { 0, 36, -16 }, tail1 = { 0, 18, 0 }, tail2 = { 0, 24, 0 } }
			keys = { { t = W, pose = REST }, { t = Rl, pose = coil }, { t = C + 0.04, pose = sweep }, { t = T, pose = REST } }
		else
			local rear = { spine = { 22, 0, 0, 0, 0.35, 0.3 }, chest = { 14, 0, 0 }, head = { 20, 0, 0 }, jaw = { -6, 0, 0 }, foreL = { 0, -10, -36 }, foreR = { 0, 10, 36 }, gillL = { 0, -44, 26 }, gillR = { 0, 44, -26 }, tail1 = { 10, 0, 0 }, tail2 = { 8, 0, 0 } }
			local lob = { spine = { -8, 0, 0, 0, -0.1, -0.45 }, chest = { -10, 0, 0 }, head = { -18, 0, 0 }, jaw = { -30, 0, 0 }, foreL = { 0, -26, -10 }, foreR = { 0, 26, 10 }, gillL = { 0, -50, 30 }, gillR = { 0, 50, -30 }, tail1 = { -10, 0, 0 }, tail2 = { -12, 0, 0 }, tail3 = { -10, 0, 0 } }
			local settle = { spine = { -3, 0, 0, 0, -0.1, 0 }, head = { -4, 0, 0 } }
			keys = { { t = W, pose = REST }, { t = Rl - 0.02, pose = rear }, { t = Rl + 0.08, pose = lob }, { t = C + 0.15, pose = settle }, { t = T, pose = REST } }
		end
	elseif cast.slot == "E" then
		local crouch = { spine = { -8, 0, 0, 0, -0.35, 0.3 }, chest = { -12, 0, 0 }, head = { -14, 0, 0 }, foreL = { 0, -8, 26 }, foreR = { 0, 8, -26 }, hindL = { 0, 14, -10 }, hindR = { 0, -14, 10 }, tail1 = { -14, 20, 0 }, tail2 = { -10, 26, 0 }, tail3 = { -6, 30, 0 }, gillL = { 0, -24, 12 }, gillR = { 0, 24, -12 } }
		local raise = { spine = { 16, 0, 0, 0, 0.3, 0.2 }, chest = { 16, 0, 0 }, head = { 12, 0, 0 }, foreL = { 0, -24, -48 }, foreR = { 0, 24, 48 }, foreLowerL = { 30, 0, 0 }, foreLowerR = { 30, 0, 0 }, tail1 = { 8, -10, 0 }, tail2 = { 8, -14, 0 }, gillL = { 0, -40, 24 }, gillR = { 0, 40, -24 } }
		local slam = { spine = { -10, 0, 0, 0, -0.4, -0.5 }, chest = { -16, 0, 0 }, head = { -16, 0, 0 }, jaw = { -18, 0, 0 }, foreL = { 0, -30, 20 }, foreR = { 0, 30, -20 }, foreLowerL = { -14, 0, 0 }, foreLowerR = { -14, 0, 0 }, tail1 = { -6, -24, 0 }, tail2 = { -4, -30, 0 }, tail3 = { 0, -34, 0 }, gillL = { 0, -46, 20 }, gillR = { 0, 46, -20 } }
		local watch = { spine = { -2, 0, 0, 0, -0.1, -0.2 }, head = { 6, 0, 0 }, gillL = { 0, -20, 8 }, gillR = { 0, 20, -8 }, tail1 = { 0, 10, 0 } }
		keys = { { t = W, pose = REST }, { t = W + 0.3, pose = crouch }, { t = Rl - 0.06, pose = raise }, { t = Rl + 0.06, pose = slam }, { t = C + 0.5, pose = slam }, { t = C + 0.9, pose = watch }, { t = T, pose = REST } }
	elseif cast.slot == "F" then
		local press = { spine = { -4, 0, 0, 0, -0.45, 0 }, chest = { -8, 0, 0 }, head = { -8, 0, 0 }, foreL = { 0, 0, 22 }, foreR = { 0, 0, -22 }, hindL = { 0, 0, -18 }, hindR = { 0, 0, 18 }, gillL = { 0, -34, 4 }, gillR = { 0, 34, -4 }, tail1 = { 4, 0, 0 } }
		local shiver1 = { spine = { 2, 8, 6, 0, -0.2, 0 }, chest = { 4, -6, 0 }, head = { 8, 10, 0 }, gillL = { 0, -48, 24 }, gillR = { 0, 48, -24 }, tail1 = { 0, -14, 0 }, tail2 = { 0, -18, 0 }, foreL = { 0, 0, -10 }, foreR = { 0, 0, 10 } }
		local shiver2 = { spine = { 2, -8, -6, 0, -0.2, 0 }, chest = { 4, 6, 0 }, head = { 8, -10, 0 }, gillL = { 0, -44, 22 }, gillR = { 0, 44, -22 }, tail1 = { 0, 14, 0 }, tail2 = { 0, 18, 0 }, foreL = { 0, 0, -10 }, foreR = { 0, 0, 10 } }
		keys = { { t = W, pose = REST }, { t = Rl, pose = press }, { t = C + 0.08, pose = shiver1 }, { t = C + 0.18, pose = shiver2 }, { t = C + 0.28, pose = shiver1 }, { t = C + 0.4, pose = shiver2 }, { t = T, pose = REST } }
	elseif cast.slot == "R" then
		local wind = { spine = { 0, 34, 0, 0, -0.1, 0 }, chest = { 0, 14, 0 }, head = { 4, 22, 0 }, foreL = { 0, -20, 10 }, foreR = { 0, 30, -16 }, tail1 = { 0, -24, 0 }, tail2 = { 0, -30, 0 }, tail3 = { 0, -34, 0 }, tail4 = { 0, -36, 0 }, gillL = { 0, -26, 10 }, gillR = { 0, 26, -10 } }
		local whip = { spine = { 0, -30, 0, 0, 0.1, -0.2 }, chest = { 0, -14, 0 }, head = { -4, -24, 0 }, jaw = { -14, 0, 0 }, foreL = { 0, 34, -18 }, foreR = { 0, -16, 10 }, tail1 = { 0, 30, 0 }, tail2 = { 0, 38, 0 }, tail3 = { 0, 44, 0 }, tail4 = { 0, 48, 0 }, gillL = { 0, -46, 24 }, gillR = { 0, 46, -24 } }
		local recoil = { spine = { 0, -8, 0 }, tail1 = { 0, 10, 0 }, tail2 = { 0, 12, 0 }, head = { 0, -6, 0 } }
		keys = { { t = W, pose = REST }, { t = Rl - 0.03, pose = wind }, { t = C + 0.1, pose = whip }, { t = C + 0.55, pose = recoil }, { t = T, pose = REST } }
	elseif cast.slot == "Q" then
		local kit = kitData()
		local bell = C + ((kit and kit.qBell) or 2.6)
		local crest = { spine = { 26, 0, 0, 0, 0.5, 0.4 }, chest = { 18, 0, 0 }, head = { 28, 0, 0 }, jaw = { -4, 0, 0 }, foreL = { 0, -14, -40 }, foreR = { 0, 14, 40 }, foreLowerL = { 18, 0, 0 }, foreLowerR = { 18, 0, 0 }, gillL = { 0, -52, 40 }, gillR = { 0, 52, -40 }, tail1 = { -22, 0, 0 }, tail2 = { -18, 0, 0 }, tail3 = { -12, 0, 0 }, tail4 = { -8, 0, 0 } }
		local still = { spine = { 28, 0, 0, 0, 0.55, 0.4 }, chest = { 20, 0, 0 }, head = { 30, 0, 0 }, foreL = { 0, -14, -42 }, foreR = { 0, 14, 42 }, foreLowerL = { 18, 0, 0 }, foreLowerR = { 18, 0, 0 }, gillL = { 0, -56, 44 }, gillR = { 0, 56, -44 }, tail1 = { -24, 0, 0 }, tail2 = { -20, 0, 0 }, tail3 = { -14, 0, 0 }, tail4 = { -10, 0, 0 } }
		local flinch = { spine = { -6, 0, 0, 0, -0.3, 0.2 }, chest = { -8, 0, 0 }, head = { -12, 0, 0 }, gillL = { 0, -20, 6 }, gillR = { 0, 20, -6 }, foreL = { 0, 0, 16 }, foreR = { 0, 0, -16 }, tail1 = { 0, 16, 0 } }
		keys = { { t = W, pose = REST }, { t = W + math.min(0.8, (Rl - W) * 0.4), pose = crest }, { t = Rl, pose = still }, { t = bell - 0.02, pose = still }, { t = bell + 0.12, pose = flinch }, { t = T, pose = REST } }
	end
	cast.keys = keys
	return keys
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
		local rig = rigFor(model)
		if rig then
			local keys = performance(cast)
			if #keys > 0 then
				repose(rig, blendKeys(keys, clockOf(cast)))
				any = true
			end
		end
	end
	if any then
		local micros = (os.clock() - started) * 1e6
		stats.poseMicros += micros
		stats.poseFrames += 1
		stats.poseMaxMicros = math.max(stats.poseMaxMicros, micros)
	end
end

-- The caster's socket: the pet's CastOrigin (its mouth) on a pet cast, the avatar's hand on a manual cast.
local function socketOf(cast)
	if cast.casterKind == "pet" then
		local model = cast.model or companion(cast.userId, cast.speciesId)
		cast.model = model
		local rig = model and rigFor(model)
		local bone = rig and (rig.castOrigin or rig.head)
		if bone then
			return bone.TransformedWorldCFrame.Position
		end
		return model and model:GetPivot().Position or nil
	end
	if PetControllerOk and PetController and PetController.GetSocket then
		local ok, cf = pcall(PetController.GetSocket, cast.userId, "Hand")
		if ok and typeof(cf) == "CFrame" then
			return cf.Position
		end
	end
	local owner = Players:GetPlayerByUserId(cast.userId)
	local hand = owner and owner.Character and (owner.Character:FindFirstChild("RightHand") or owner.Character:FindFirstChild("Right Arm"))
	return hand and hand.Position or nil
end

local function rootOf(cast)
	if cast.casterKind == "pet" then
		local model = cast.model or companion(cast.userId, cast.speciesId)
		cast.model = model
		return model and model:GetPivot().Position or nil
	end
	local owner = Players:GetPlayerByUserId(cast.userId)
	local hrp = owner and owner.Character and owner.Character:FindFirstChild("HumanoidRootPart")
	return hrp and hrp.Position or nil
end

-- ── Move scripts ─────────────────────────────────────────────────────────────────────────────────
local M = {}

local function partAt(cast, index)
	for _, part in cast.k.parts or {} do
		if part.index == index then
			return part.at
		end
	end
	return cast.k.contactAt
end

-- The camera side of the caster (flat unit vector from the caster toward the camera) for near-arc culling.
local function cameraSide(cast)
	local cam = Workspace.CurrentCamera
	if not cam then
		return -cast.dir
	end
	return unitFlat(cam.CFrame.Position - cast.casterFloor, -cast.dir)
end

-- M1 "Gill spit": three spits from the gills (from the avatar's hand on a manual cast). Beat 1 a volley of globs down
-- a short lane, splashing into a 9-tall crystal bloom; beat 2 one fat glob bursting across a fan that pops three
-- 10-tall growths in turn; beat 3 (finisher) a big lobbed glob that lands on the target and flowers into a 13-tall
-- crystal crown with a flake ring. Each splash leaves a patina film on the floor.
function M.M1(cast)
	local k = cast.k
	local W, Rl, C, T = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local b = k.beat or 1
	local fp = k.footprint or {}
	local dirB = unitFlat(fp.direction or cast.dir, cast.dir)
	local full = cast.q ~= "Reduced"
	local mouth0 = socketOf(cast) or (cast.casterFloor + UP * 3)
	local function mouth()
		return socketOf(cast) or mouth0
	end
	at(cast, Rl - 0.03, function()
		log(cast, "spit")
		burst(cast, "Energy", "MuzzleFlare", { at = mouth(), size = if b == 3 then 8 else 6, color = SAGE, lifetime = 0.3 })
	end)
	if b == 1 then
		local len, width = fp.length or 42.5, fp.width or 13.6
		local n = if full then 8 else 4
		local globs, targets = {}, {}
		for i = 1, n do
			globs[i] = newGlob(cast, 1.05)
			local u = (i - 1) / math.max(1, n - 1)
			local side = (if i % 2 == 0 then 1 else -1) * width * 0.22 * (0.4 + 0.6 * ((i * 37) % 10) / 10)
			targets[i] = floorAt(cast, cast.casterFloor + dirB * (len * (0.3 + 0.6 * u)) + right(dirB) * side)
		end
		local bloom = floorAt(cast, cast.casterFloor + dirB * (len * 0.58))
		local crystals = { newCrystal(cast), newCrystal(cast), newCrystal(cast) }
		local sprouts = {}
		for i = 1, n, 2 do
			table.insert(sprouts, { cr = newCrystal(cast), at = targets[i], t0 = C + (i - 1) * 0.008 + 0.03 })
		end
		local film = newFilm(cast, SAGE, 0.35)
		at(cast, C, function()
			log(cast, "bloom")
			burst(cast, LIB, "PatinaBloom", { at = bloom, size = 34, color = { emissive = SAGE, dark = DARK }, lifetime = 1.1 })
		end)
		element(cast, function(t)
			if t > T + 0.05 then
				for _, g in globs do
					poseGlob(g, nil, 0, 1)
				end
				for _, cr in crystals do
					poseCrystal(cr, bloom, 1, 1, 0, 1)
				end
				for _, sp in sprouts do
					poseCrystal(sp.cr, bloom, 1, 1, 0, 1)
				end
				poseFilm(film, bloom, 0, 1)
				return false
			end
			for i, g in globs do
				local t0 = Rl - 0.04 + (i - 1) * 0.012
				local t1 = C + (i - 1) * 0.008
				local u = lin(t, t0, t1)
				if t < t0 or t > t1 + 0.04 then
					poseGlob(g, nil, 0, 1)
				else
					poseGlob(g, arc(mouth(), targets[i] + UP * 0.6, 3, u), 1 - 0.4 * ramp(t, t1, t1 + 0.04), 0.05)
				end
			end
			local grow = outBack(lin(t, C, C + 0.12))
			local fade = ramp(t, T - 0.16, T)
			poseCrystal(crystals[1], bloom, 11, 6.4, grow, fade, 0, 0.3)
			poseCrystal(crystals[2], bloom + right(dirB) * 3 - dirB * 1.2, 9, 5, outBack(lin(t, C + 0.03, C + 0.15)), fade, rad(18), 1.2, right(dirB))
			poseCrystal(crystals[3], bloom - right(dirB) * 2.8 + dirB * 1.4, 8, 4.8, outBack(lin(t, C + 0.05, C + 0.17)), fade, rad(16), 2.4, -right(dirB))
			for idx, sp in sprouts do
				poseCrystal(sp.cr, sp.at, 5 + idx % 2, 2.8, outBack(lin(t, sp.t0, sp.t0 + 0.1)), fade, rad(12), idx, dirB)
			end
			poseFilm(film, bloom, 2 + 4.5 * ramp(t, C, C + 0.2), fade)
			return true
		end)
	elseif b == 2 then
		local radius = fp.radius or 21.6
		local origin = fp.origin and floorAt(cast, fp.origin) or cast.casterFloor
		local glob = newGlob(cast, 1.3)
		local splash = floorAt(cast, origin + dirB * 7)
		local spots, crystals, films = {}, {}, {}
		local angles = { -38, 0, 38 }
		for i = 1, 3 do
			spots[i] = floorAt(cast, origin + turn(dirB, angles[i]) * (radius * (if i == 2 then 0.7 else 0.58)))
			crystals[i] = newCrystal(cast)
			films[i] = newFilm(cast, SAGE, 0.4)
		end
		for i = 1, 3 do
			at(cast, C + (i - 1) * 0.06, function()
				log(cast, "erupt" .. i)
				burst(cast, LIB, "PatinaBloom", { at = spots[i], size = 36, color = { emissive = SAGE, dark = DARK }, lifetime = 1.1 })
			end)
		end
		element(cast, function(t)
			if t > T + 0.05 then
				poseGlob(glob, nil, 0, 1)
				for i = 1, 3 do
					poseCrystal(crystals[i], spots[i], 1, 1, 0, 1)
					poseFilm(films[i], spots[i], 0, 1)
				end
				return false
			end
			if t >= Rl - 0.04 and t <= C + 0.03 then
				poseGlob(glob, arc(mouth(), splash + UP, 2.5, lin(t, Rl - 0.04, C)), 1, 0)
			else
				poseGlob(glob, nil, 0, 1)
			end
			local fade = ramp(t, T - 0.15, T)
			for i = 1, 3 do
				local t0 = C + (i - 1) * 0.06
				local g = outBack(lin(t, t0, t0 + 0.1))
				poseCrystal(crystals[i], spots[i], 10, 4.4, g, fade, rad(14), i * 1.3, spots[i] - origin)
				poseFilm(films[i], spots[i], 1 + 4 * ramp(t, t0, t0 + 0.18), fade)
			end
			return true
		end)
	else
		local centre = floorAt(cast, fp.origin or cast.aimPoint)
		local radius = fp.radius or 13.6
		local glob = newGlob(cast, 1.7)
		local crown = newCrystal(cast)
		local ring = {}
		for i = 1, (if full then 5 else 3) do
			ring[i] = newCrystal(cast)
		end
		local film = newFilm(cast, SAGE, 0.3)
		local shock = mesh(cast, "ShockDisc", { material = Enum.Material.Neon, color = SAGE_HOT, outline = false, transparency = 0.2 })
		at(cast, C, function()
			log(cast, "crown")
			burst(cast, LIB, "PatinaBloom", { at = centre, size = 48, color = { emissive = SAGE, dark = DARK }, lifetime = 1.1 })
			burst(cast, LIB, "FlakeRing", { at = centre + UP * 3, size = 52, color = { emissive = SAGE, dark = DARK }, lifetime = 1.0 })
			burst(cast, "Impact", "ImpactFlash", { at = centre + UP * 4, size = 12, color = CORE, lifetime = 0.25 })
		end)
		local camSide = cameraSide(cast)
		element(cast, function(t)
			if t > T + 0.05 then
				poseGlob(glob, nil, 0, 1)
				poseCrystal(crown, centre, 1, 1, 0, 1)
				for _, cr in ring do
					poseCrystal(cr, centre, 1, 1, 0, 1)
				end
				poseFilm(film, centre, 0, 1)
				hide(shock)
				return false
			end
			if t >= Rl - 0.02 and t <= C + 0.02 then
				poseGlob(glob, arc(mouth(), centre + UP * 1.5, 13, lin(t, Rl - 0.02, C)), 1, 0)
			else
				poseGlob(glob, nil, 0, 1)
			end
			local fade = ramp(t, T - 0.18, T)
			poseCrystal(crown, centre, 13, 6.5, outBack(lin(t, C, C + 0.12)), fade, 0, 0.5)
			for i, cr in ring do
				local a = (i - 1) / #ring * 360 + 20
				local d = turn(camSide, a + 180 / #ring)
				local spot = centre + d * (radius * 0.5)
				poseCrystal(cr, spot, 8, 3.6, outBack(lin(t, C + 0.04, C + 0.16)), fade, rad(24), i, d)
			end
			poseFilm(film, centre, 2 + (radius * 0.9 - 2) * ramp(t, C, C + 0.2), fade)
			local u = ramp(t, C, C + 0.22)
			place(shock, CFrame.new(centre + UP * 0.12), Vector3.new(radius * 1.9 * u + 1, 0.4, radius * 1.9 * u + 1))
			vis(shock, 0.2 + 0.8 * ramp(t, C + 0.12, C + 0.45))
			return true
		end)
	end
end

-- E "Patina tide": the newt crouches, raises its forepaws and slams them down. At release the first row of crystals bursts
-- up at its paws with a white flash, then a tide of crystal growth races down the 95-stud lane in 0.75 s: rows of chalky
-- sage crystals the whole lane wide (four across, matte, only a thin white-hot edge), each standing on a band of
-- copper-orange bricks that the tide turns the floor into, behind a raised copper band racing down the lane, climbing from 9 tall at the caster to 24 at the far end, led by a full-width crest front 26 tall.
-- At the far end the crest collapses into a bloom.
-- Neon is the only opaque energy material the pool takes, and it blooms pale: E uses the deeper patina greens so the
-- tide reads sage-green, with only a thin white-hot core edge.
local PATINA = { coreW = 0.18 }
local HAZE_STYLE = { name = "rHaze", cell = 7, life = 0.8, alpha = 0.5, rise = 0.15 } -- low dust skirt at the wave foot -- the R wave's dark haze (fixed cell: G01 floor-haze rule)
local PATINA_A = Color3.fromRGB(98, 142, 112)
local PATINA_B = Color3.fromRGB(78, 122, 94)

function M.E(cast)
	local k = cast.k
	local W, Rl, C, T = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local fp = k.footprint or {}
	local full = cast.q ~= "Reduced"
	local dir = cast.dir
	local side = right(dir)
	local len = fp.length or 95
	local width = fp.width or 26
	local sweep = 0.75
	local start = cast.casterFloor + dir * 1.5
	local rows = if full then 6 else 4
	local perRow = if full then 4 else 3
	local grid = {}
	for i = 1, rows do
		local u = (i - 0.5) / rows
		local row = {
			d = len * u * 0.97,
			h = 9 + 15 * u,
			crystals = {},
			band = mesh(cast, "BrickPlate", { material = Enum.Material.SmoothPlastic, color = if i % 2 == 0 then COPPER else COPPER_DEEP, outline = true, outlineColor = DARK, transparency = 0 }),
		}
		for j = 1, perRow do
			row.crystals[j] = newCrystal(cast, if (i + j) % 2 == 0 then PATINA_A else PATINA_B, PATINA)
		end
		grid[i] = row
	end
	local crest = {}
	for j = 1, perRow + 1 do
		crest[j] = newCrystal(cast, PATINA_A, PATINA)
	end
	-- the tide front: a raised copper band racing down the lane under the sage crest
	local frontBand = mesh(cast, "BrickStudSlab", { material = Enum.Material.SmoothPlastic, color = COPPER, outline = true, outlineColor = DARK, transparency = 0 })
	-- its white-hot leading edge (the brightest pixels ride the tide front)
	local frontLip = mesh(cast, "BeamCylinder", { material = Enum.Material.Neon, color = CORE, outline = false, transparency = 1 }) or own(cast, "block")
	if frontLip and frontLip.p then
		frontLip.p.Color = CORE
	end
	local strip = own(cast, "block")
	if strip then
		strip.p.Material = Enum.Material.SmoothPlastic
		strip.p.Color = DARK
	end
	local film = own(cast, "block")
	if film then
		film.p.Color = SAGE
	end
	at(cast, Rl, function()
		log(cast, "slam")
		burst(cast, "Impact", "ImpactFlash", { at = start + dir * 5 + UP * 4, size = 18, color = CORE, lifetime = 0.25 })
		burst(cast, "Impact", "ShockRingGround", { at = start + dir * 4, size = 22, color = SAGE_HOT, lifetime = 0.5 })
		burst(cast, LIB, "PatinaBloom", { at = floorAt(cast, start + dir * grid[1].d), size = 46, color = { emissive = SAGE, dark = DARK }, lifetime = 1.1 })
	end)
	for i = 2, rows, 2 do
		at(cast, C + sweep * (grid[i].d / len), function()
			burst(cast, LIB, "PatinaBloom", { at = floorAt(cast, start + dir * grid[i].d), size = 50 + 30 * (grid[i].d / len), color = { emissive = SAGE, dark = DARK }, lifetime = 1.1 })
		end)
	end
	at(cast, C + sweep, function()
		log(cast, "crestCrash")
		local endP = floorAt(cast, start + dir * (len - 4))
		burst(cast, LIB, "FlakeRing", { at = endP + UP * 8, size = 60, color = { emissive = SAGE, dark = DARK }, lifetime = 1.0 })
		burst(cast, "Impact", "DustSkirt", { at = endP, size = 30, color = { dark = DARK }, lifetime = 1.0 })
	end)
	element(cast, function(t)
		if t > T + 0.05 then
			for _, row in grid do
				for _, cr in row.crystals do
					poseCrystal(cr, start, 1, 1, 0, 1)
				end
				hide(row.band)
			end
			for _, cr in crest do
				poseCrystal(cr, start, 1, 1, 0, 1)
			end
			hide(frontBand)
			hide(frontLip)
			hide(strip)
			hide(film)
			return false
		end
		local f = len * lin(t, C, C + sweep)
		local tail = ramp(t, T - 0.5, T)
		for i, row in grid do
			local tp = if i == 1 then Rl else C + sweep * (row.d / len)
			local g = if t >= tp then outBack(lin(t, tp, tp + 0.08)) else 0
			local base = floorAt(cast, start + dir * row.d)
			for j, cr in row.crystals do
				local off = ((j - 0.5) / perRow - 0.5) * width * 0.84
				local h = row.h * (0.82 + 0.18 * (((i * 7 + j * 3) % 5) / 4))
				poseCrystal(cr, base + side * off, h, math.min(width / perRow * 1.3, h * 0.7), g, tail, rad(12), i + j, dir + side * (off / width))
			end
			if g <= 0.02 then
				hide(row.band)
			else
				place(row.band, CFrame.lookAlong(base + UP * 0.1, dir), Vector3.new(width * 0.92, 1.6, len / rows * 0.85))
				vis(row.band, tail)
			end
		end
		if t < Rl or t > C + sweep + 0.3 then
			for _, cr in crest do
				poseCrystal(cr, start, 1, 1, 0, 1)
			end
			hide(frontBand)
			hide(frontLip)
		else
			local u = clamp(f / len, 0, 1)
			local hgt = 23 + 5 * math.min(1, u / 0.4)
			local crash = ramp(t, C + sweep, C + sweep + 0.3)
			local g = outBack(lin(t, Rl, Rl + 0.07)) * (1 - 0.9 * crash)
			local frontP = floorAt(cast, start + dir * math.max(5, f))
			place(frontBand, CFrame.lookAlong(frontP, dir), Vector3.new(width * 0.95, 2.6 * (1 - crash), 6))
			vis(frontBand, crash)
			local lipCf = CFrame.lookAlong(frontP + dir * 3.1 + UP * (2.4 * (1 - crash)), dir)
			placeLine(frontLip, lipCf * Vector3.new(-width * 0.465, 0, 0), lipCf * Vector3.new(width * 0.465, 0, 0), 1.5)
			vis(frontLip, crash)
			for j, cr in crest do
				local off = ((j - 0.5) / #crest - 0.5) * width * 0.88
				poseCrystal(cr, frontP + side * off, hgt * (0.86 + 0.14 * (j % 2)), width / #crest * 1.4, g, crash * 0.6, rad(18), j * 1.3, dir)
			end
		end
		if f > 0.5 then
			local mid = floorAt(cast, start + dir * (f * 0.5))
			local cf = CFrame.lookAlong(mid, dir)
			place(film, cf * CFrame.new(0, 0.06, 0), Vector3.new(width * 0.88, 0.12, f))
			vis(film, 1 - (1 - 0.5) * (1 - tail))
			place(strip, cf * CFrame.new(0, 0.03, 0), Vector3.new(width * 0.96, 0.06, f))
			vis(strip, 1 - (1 - 0.5) * (1 - tail))
		else
			hide(film)
			hide(strip)
		end
		return true
	end)
end

-- F "Verdant film": the newt presses flat and shivers. A thin skin of green spreads from it over the 16-stud disc in
-- 0.35 s, over floor and enemies. A ring of crystal fronds 13 tall bursts up round the caster at release and rides the
-- film's edge out to its rim, leaning outward. The camera-side arc of the ring is left open so the caster stays in view.
function M.F(cast)
	local k = cast.k
	local W, Rl, C, T = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local fp = k.footprint or {}
	local full = cast.q ~= "Reduced"
	local centre = fp.origin and floorAt(cast, fp.origin) or cast.casterFloor
	local radius = fp.radius or 16
	local sweep = 0.35
	local film = newFilm(cast, SAGE, 0.3)
	local edge = mesh(cast, "RingTorus", { material = Enum.Material.Neon, color = SAGE_HOT, outline = false, transparency = 0.15 })
	local n = if full then 14 else 8
	local camSide = cameraSide(cast)
	local fronds = {}
	for i = 1, n do
		local a = (i - 0.5) / n * 360
		local d = turn(camSide, a)
		if d:Dot(camSide) < math.cos(rad(38)) then -- skip the camera-side arc
			table.insert(fronds, { d = d, cr = newCrystal(cast), h = 12 + (i % 3) * 0.7 })
		end
	end
	at(cast, Rl, function()
		log(cast, "film")
		burst(cast, "Impact", "ShockRingGround", { at = centre, size = 14, color = SAGE_HOT, lifetime = 0.45 })
	end)
	at(cast, C + sweep, function()
		log(cast, "fronds")
		for i = 1, #fronds, 4 do
			burst(cast, LIB, "PatinaBloom", { at = centre + fronds[i].d * radius * 0.92, size = 40, color = { emissive = SAGE, dark = DARK }, lifetime = 1.1 })
		end
	end)
	element(cast, function(t)
		if t > T + 0.05 then
			poseFilm(film, centre, 0, 1)
			hide(edge)
			for _, fr in fronds do
				poseCrystal(fr.cr, centre, 1, 1, 0, 1)
			end
			return false
		end
		local r = math.max(0.5, radius * 0.97 * lin(t, C, C + sweep))
		local rf = 3.5 + (radius * 0.9 - 3.5) * lin(t, C, C + sweep)
		local fade = ramp(t, T - 0.3, T)
		if t < C then
			r = 1.5 * ramp(t, W, Rl)
		end
		poseFilm(film, centre, r, fade)
		place(edge, CFrame.new(centre + UP * 0.3), Vector3.new(r * 2, 0.8, r * 2))
		vis(edge, 0.15 + 0.85 * math.max(fade, ramp(t, C + sweep, C + sweep + 0.3)))
		for _, fr in fronds do
			local g = outBack(lin(t, Rl, Rl + 0.07))
			poseCrystal(fr.cr, floorAt(cast, centre + fr.d * rf), fr.h, 3.4, g, fade, rad(16), 0, fr.d)
		end
		return true
	end)
end

-- R "Tarnish reversal": a sideways whip of body and tail throws a standing wave of bright polished copper 18 tall
-- across the 140-degree fan (five upright segments, white-hot leading lip, deep bronze haze behind). It sweeps out to 32
-- studs in 0.45 s, burnishing the floor; every coated enemy it strips bursts in a ring of green flakes (drawn from the
-- server's stage strip targets in onMark).
function M.R(cast)
	local k = cast.k
	local W, Rl, C, T = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local fp = k.footprint or {}
	local full = cast.q ~= "Reduced"
	local origin = fp.origin and floorAt(cast, fp.origin) or cast.casterFloor
	local dir = unitFlat(fp.direction or cast.dir, cast.dir)
	local radius = fp.radius or 32
	local spread = (fp.angle or 140) * 0.5
	local sweep = 0.45
	local SEG = if full then 5 else 3
	local segs = {}
	for i = 1, SEG do
		local a = -spread + (i - 0.5) / SEG * spread * 2
		segs[i] = {
			a = a,
			wave = mesh(cast, "WaveFront", { material = Enum.Material.Neon, color = COPPER, outline = true, outlineColor = DARK, transparency = 0 }),
			lip = mesh(cast, "WaveFront", { material = Enum.Material.Neon, color = CORE, outline = false, transparency = 0.1 }),
			haze = if softField(cast) then nil else own(cast, "block"),
		}
		local field = softField(cast)
		if field then
			-- the dark haze behind the wave: three smoke points up the segment, one group per segment
			segs[i].puffs = {}
			for j = 1, 2 do
				segs[i].puffs[j] = Soft.Lobe(field, DARK, false, nil, HAZE_STYLE, i)
			end
		end
		if segs[i].haze then
			segs[i].haze.p.Material = Enum.Material.SmoothPlastic
			segs[i].haze.p.Color = DARK
		end
	end
	local sheen = mesh(cast, "CrescentThick", { material = Enum.Material.Neon, color = COPPER, outline = false, transparency = 0.35 })
	at(cast, Rl, function()
		log(cast, "polish")
		burst(cast, "Energy", "MuzzleFlare", { at = (socketOf(cast) or origin + UP * 3), size = 9, color = POLISH, lifetime = 0.3 })
	end)
	at(cast, C + sweep * 0.5, function()
		log(cast, "polishPeak")
		burst(cast, "Energy", "SparkShower", { at = origin + dir * radius * 0.55 + UP * 10, size = 22, color = COPPER_HOT, lifetime = 0.6 })
		if full then
			burst(cast, "Impact", "DustSkirt", { at = origin + dir * radius * 0.6, size = 34, color = { dark = DARK }, lifetime = 1.0 })
		end
	end)
	element(cast, function(t)
		if t > T + 0.05 then
			for _, s in segs do
				hide(s.wave)
				hide(s.lip)
				hide(s.haze)
			end
			hide(sheen)
			return false
		end
		local u = lin(t, C, C + sweep)
		local r = 3 + (radius * 0.95 - 3) * u
		local rise = outBack(lin(t, Rl, C + 0.1))
		local fade = ramp(t, C + sweep + 0.05, C + sweep + 0.55)
		local hgt = 18 * rise * (1 - 0.6 * fade)
		local segW = 2 * r * math.sin(rad(spread * 2 / SEG * 0.5)) * 1.12
		for _, s in segs do
			if t < Rl or fade >= 0.99 then
				hide(s.wave)
				hide(s.lip)
				hide(s.haze)
				for _, tok in s.puffs or {} do
					Soft.Place(tok, origin, 1, 0)
				end
			else
				local d = turn(dir, s.a)
				local base = floorAt(cast, origin + d * r)
				local cf = CFrame.lookAlong(base, d)
				place(s.wave, cf, Vector3.new(math.max(2, segW), hgt, hgt * 0.32))
				vis(s.wave, fade)
				place(s.lip, cf * CFrame.new(0, hgt * 0.8, -hgt * 0.1), Vector3.new(math.max(2, segW) * 0.96, hgt * 0.2, hgt * 0.12))
				vis(s.lip, 0.1 + 0.9 * fade)
				place(s.haze, cf * CFrame.new(0, hgt * 0.5, hgt * 0.3), Vector3.new(math.max(2, segW) * 1.05, hgt * 1.02, 1.2))
				vis(s.haze, 1 - (1 - 0.5) * (1 - fade))
				if s.puffs then
					local pr = math.max(1.2, math.min(math.max(2, segW) * 0.3, hgt * 0.12))
					for j, tok in s.puffs do
						Soft.Place(tok, cf * Vector3.new(math.max(2, segW) * (j - 1.5) * 0.5, pr * 0.8, -pr * 0.6), pr, 1.05 - fade) -- outside the wave
					end
				end
			end
		end
		if t < C then
			hide(sheen)
		else
			local R_ = r * 0.98
			place(sheen, CFrame.lookAlong(origin + UP * 0.2, dir), Vector3.new(1.7 * R_, 0.3, 0.75 * R_))
			vis(sheen, 0.35 + 0.65 * ramp(t, C + sweep, T))
		end
		return true
	end)
end

-- Q "Copper winter": the newt rears and raises its crest and holds still. Patina creeps outward from it over the
-- 30-stud field in 1.5 s: a sage film with a bronze under-layer, copper plates turning on the floor
-- and the sky goes a muted green. Beyond the field a 48-tall copper statue of the newt itself grows
-- out of the patina, crest raised, lit copper edges. Every enemy is a copper statue (server stage 3). A single clear
-- bell strikes: a white-copper ring races out along the floor across the field, the monument and every statue
-- crack and shatter outward (StatueShatter, the server's strip bursts), and the sky clears.
local function aabbY(parts)
	local lo, hi = math.huge, -math.huge
	for _, part in parts do
		local cf, sz = part.CFrame, part.Size
		local hy = (math.abs(cf.RightVector.Y) * sz.X + math.abs(cf.UpVector.Y) * sz.Y + math.abs(cf.LookVector.Y) * sz.Z) * 0.5
		lo = math.min(lo, part.Position.Y - hy)
		hi = math.max(hi, part.Position.Y + hy)
	end
	return lo, hi
end

-- The monument: a frozen copy of the newt's own rig (ReplicatedStorage.VerdigrisRig), copper Metal with lit copper
-- edges (a Highlight outline), the whole body pitched nose-up 28 degrees with its crest (gills) raised, scaled so it
-- stands `height` studs. A statue: posed once, then only moved. Returns nil when the rig template is missing.
local function newMonument(frame, height)
	local template = ReplicatedStorage:FindFirstChild("VerdigrisRig")
	if not template then
		return nil
	end
	local ok, model = pcall(function()
		return template:Clone()
	end)
	if not ok or not model then
		return nil
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BaseScript") or d:IsA("AnimationController") or d:IsA("Humanoid") or d:IsA("SurfaceAppearance") or d:IsA("Decal") or d:IsA("Texture") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.Anchored, d.CanCollide, d.CanQuery, d.CanTouch, d.CastShadow = true, false, false, false, false
			d.Material = Enum.Material.SmoothPlastic
			d.Color = COPPER -- a copper-orange statue under a thin patina film (the Highlight fill), white-hot lit edge
		end
	end
	for _, key in { "SpeciesId", "OwnerUserId" } do
		model:SetAttribute(key, nil)
	end
	model.Name = "S16Monument"
	local mon = { model = model, parts = {} }
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(mon.parts, d)
		elseif d:IsA("Bone") then
			local pose = MONUMENT_POSE[d.Name]
			if pose then
				d.Transform = CFrame.Angles(rad(pose[1]), rad(pose[2]), rad(pose[3]))
			end
		end
	end
	model.Parent = getFolder()
	model:PivotTo(frame)
	local lo, hi = aabbY(mon.parts)
	local scale = height / math.max(0.5, hi - lo)
	pcall(function()
		model:ScaleTo(scale)
	end)
	model:PivotTo(frame)
	lo, hi = aabbY(mon.parts)
	mon.lift = frame.Position.Y - lo
	mon.height = hi - lo
	mon.frame = frame
	local hl = Instance.new("Highlight")
	hl.FillColor = SAGE
	hl.FillTransparency = 0.8
	hl.OutlineColor = CORE
	hl.OutlineTransparency = 0
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Adornee = model
	hl.Parent = model
	mon.highlight = hl
	return mon
end

local function poseMonument(mon, rise, fade)
	local model = mon.model
	if not model.Parent then
		return
	end
	local sink = mon.height * (1 - rise)
	model:PivotTo(mon.frame + UP * (mon.lift - sink))
	for _, part in mon.parts do
		part.LocalTransparencyModifier = fade
	end
	mon.highlight.OutlineTransparency = 0.1 + 0.9 * fade
end

function M.Q(cast)
	local k = cast.k
	local W, Rl, C, T = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local kit = kitData()
	local full = cast.q ~= "Reduced"
	-- The patina creeps out over the last 1.5 s of the wind-up; at release the whole field turns to a statue garden.
	local cs = math.max(W + 0.2, Rl - ((kit and kit.qCreep) or 1.5))
	local creep = math.max(0.2, C - cs)
	local bellAt = partAt(cast, 2)
	if bellAt <= C then
		bellAt = C + ((kit and kit.qBell) or 1.0)
	end
	local radius = 30
	local fp = k.footprint or {}
	if fp.parts and fp.parts[1] and fp.parts[1].radius then
		radius = fp.parts[1].radius
	end
	local centre = cast.casterFloor
	local dir = cast.dir
	local monCfg = (kit and kit.qMonument) or { forward = 40, height = 48 }
	local monBase = floorAt(cast, centre + dir * monCfg.forward)
	-- in profile to the follow camera (facing the caster's right), rearing nose-up with its crest raised
	local monFrame = CFrame.lookAlong(monBase, right(dir)) * CFrame.Angles(rad(MONUMENT_PITCH), 0, 0)
	local s = acquireSky(cast, T, cs + creep * 0.8)
	cast.sky = s
	-- the creep: sage film over a bronze under-disc, a white-hot creeping rim, copper plates on the floor
	local film = newFilm(cast, SAGE, 0.25)
	local rim = mesh(cast, "RingTorus", { material = Enum.Material.Neon, color = SAGE_HOT, outline = false, transparency = 0.1 })
	local sigil = mesh(cast, "SigilRing", { material = Enum.Material.Neon, color = SAGE_HOT, outline = false, transparency = 0.25 })
	if sigil then
		pcall(function()
			sigil.h:Spin(1.5)
		end)
	end
	local plates = {}
	local camSide = cameraSide(cast)
	for i = 1, (if full then 14 else 6) do
		local a = i * 137.5
		local d = turn(dir, a)
		local r = radius * (0.25 + 0.7 * ((i * 0.618) % 1))
		if d:Dot(camSide) > 0.75 and r < 14 then
			r += 10 -- keep the camera-side cone near the caster clear
		end
		plates[i] = { d = d, r = r, item = mesh(cast, "BrickPlate", { material = Enum.Material.SmoothPlastic, color = if i % 2 == 0 then COPPER else VERD, outline = true, outlineColor = DARK, transparency = 0 }) }
	end
	-- the far rim: crystal spires grown out of the patina around the statue's feet (identity, not cover)
	local spires = {}
	for i = 1, (if full then 6 else 3) do
		local a = -60 + (i - 1) * (120 / math.max(1, (if full then 5 else 2)))
		spires[i] = { d = turn(dir, a), cr = newCrystal(cast), h = 10 + (i % 3) * 4 }
	end
	local ring = mesh(cast, "RingTorus", { material = Enum.Material.Neon, color = CORE, outline = false, transparency = 0 })
	local ringCopper = mesh(cast, "RingTorus", { material = Enum.Material.Neon, color = COPPER_HOT, outline = false, transparency = 0.1 })
	local mon = newMonument(monFrame, monCfg.height)
	cast.monument = mon
	local obelisk -- fallback hero when the rig template is missing
	if not mon then
		obelisk = { newCrystal(cast, COPPER), newCrystal(cast, COPPER) }
	end
	local monShards = {}
	at(cast, W + 0.2, function()
		log(cast, "crest")
	end)
	-- release: the crest flashes, a white ring snaps out at the caster's feet and the patina leaps outward
	local relRing = mesh(cast, "RingTorus", { material = Enum.Material.Neon, color = CORE, outline = false, transparency = 0 })
	at(cast, Rl, function()
		log(cast, "release")
		burst(cast, "Impact", "ImpactFlash", { at = centre + UP * 6, size = 22, color = CORE, lifetime = 0.25 })
		burst(cast, "Impact", "ShockRingGround", { at = centre, size = 30, color = SAGE_HOT, lifetime = 0.6 })
	end)
	-- the bell's crack lines: white-hot jagged lines across the monument's flank and every statue, just before it strikes
	local cracks = {}
	local crackCentre = monBase + UP * (monCfg.height * 0.42) - dir * 7
	local crackSeed = { 0.31, 0.77, 0.12, 0.58, 0.93, 0.44, 0.69, 0.05, 0.86, 0.22, 0.51, 0.38 }
	for arm = 1, 3 do
		local a = rad(arm * 120 + 25)
		local p = Vector3.zero
		for seg = 1, 4 do
			local jag = (crackSeed[(arm - 1) * 4 + seg] - 0.5) * 1.2
			local d2 = Vector2.new(math.cos(a + jag), math.sin(a + jag))
			local q = p + Vector3.new(d2.X, d2.Y, 0) * (4.5 + seg * 0.8)
			local item = mesh(cast, "BeamCylinder", { material = Enum.Material.Neon, color = CORE, outline = false, transparency = 1 }) or own(cast, "block")
			if item and item.p then
				item.p.Color = CORE
			end
			table.insert(cracks, { item = item, a = p, b = q, order = seg })
			p = q
		end
	end
	at(cast, bellAt - 0.3, function()
		log(cast, "bellCracks")
		local now = serverNow()
		for _, cr in crusts do
			if cr.statue then
				cr.crackAt = now
			end
		end
	end)
	at(cast, C, function()
		log(cast, "creep")
		burst(cast, "Impact", "ShockRingGround", { at = centre, size = 24, color = SAGE_HOT, lifetime = 0.6 })
	end)
	at(cast, C, function()
		log(cast, "garden")
		burst(cast, LIB, "PatinaBloom", { at = floorAt(cast, centre + dir * (radius - 5)), size = 70, color = { emissive = SAGE, dark = DARK }, lifetime = 1.1 })
	end)
	at(cast, bellAt, function()
		log(cast, "bell")
		burst(cast, LIB, "StatueShatter", { at = centre + dir * radius * 0.35, size = 110, color = { emissive = COPPER, dark = DARK }, lifetime = 1.5 })
		burst(cast, "Impact", "ImpactFlash", { at = monBase + UP * 30, size = 30, color = CORE, lifetime = 0.3 })
		if full then
			burst(cast, "Impact", "BrickBurst", { at = monBase + UP * 6, size = 40, color = COPPER, lifetime = 1.0 })
			burst(cast, LIB, "FlakeRing", { at = monBase + UP * 24, size = 90, color = { emissive = COPPER, dark = DARK }, lifetime = 1.0 })
		end
		table.insert(monShards, flakeSpray(cast, monBase + UP * 22, if full then 26 else 10, 34, COPPER, clockOf(cast), 1.4, 0.4))
	end)
	element(cast, function(t)
		for i = #monShards, 1, -1 do
			if not monShards[i](t) then
				table.remove(monShards, i)
			end
		end
		if t > T + 0.05 then
			poseFilm(film, centre, 0, 1)
			hide(rim)
			hide(sigil)
			hide(ring)
			hide(ringCopper)
			hide(relRing)
			for _, c in cracks do
				hide(c.item)
			end
			for _, p in plates do
				hide(p.item)
			end
			for _, sp in spires do
				poseCrystal(sp.cr, centre, 1, 1, 0, 1)
			end
			if obelisk then
				for _, cr in obelisk do
					poseCrystal(cr, centre, 1, 1, 0, 1)
				end
			end
			if mon then
				mon.model.Parent = nil
			end
			return #monShards > 0
		end
		local creepU = lin(t, cs, C)
		local r = math.max(0.5, radius * 0.98 * creepU)
		local shattered = ramp(t, bellAt, bellAt + 0.15)
		local tail = ramp(t, bellAt + 0.4, T)
		-- crest sigil at the caster through the wind-up
		local sr = 2 + 5 * ramp(t, W, Rl)
		place(sigil, CFrame.new(centre + UP * 0.2), Vector3.new(sr * 2, 0.3, sr * 2))
		vis(sigil, math.max(0.25, ramp(t, C, C + 0.6)))
		poseFilm(film, centre, if t < cs then 0 else r, tail)
		if t < cs or t > C + 0.3 then
			hide(rim)
		else
			place(rim, CFrame.new(centre + UP * 0.35), Vector3.new(r * 2, 1.2, r * 2))
			vis(rim, ramp(t, C, C + 0.3))
		end
		for _, p in plates do
			local tp = cs + creep * (p.r / radius)
			if t < tp then
				hide(p.item)
			else
				local u = t - tp
				local base = floorAt(cast, centre + p.d * p.r)
				local jump = if t > bellAt then (t - bellAt) * 9 else 0
				local cf = CFrame.lookAlong(base + UP * (0.2 + 0.5 * math.min(1, u / 0.2) + jump - 12 * math.max(0, t - bellAt) ^ 2), p.d) * CFrame.Angles(rad(-6 + 40 * shattered), 0, rad(30 * shattered))
				place(p.item, cf, Vector3.new(5, 1, 5))
				vis(p.item, tail)
			end
		end
		for _, sp in spires do
			local base = floorAt(cast, monBase + sp.d * 7 - dir * 3)
			local g = outBack(lin(t, cs + creep * 0.6, cs + creep * 0.6 + 0.3))
			poseCrystal(sp.cr, base, sp.h, sp.h * 0.42, g * (1 - shattered), 0, rad(10), 0, sp.d)
		end
		-- the release ring
		if t < Rl or t > Rl + 0.4 then
			hide(relRing)
		else
			local rr = 2 + 12 * ramp(t, Rl, Rl + 0.08)
			place(relRing, CFrame.new(centre + UP * 0.5), Vector3.new(rr * 2, 1.4, rr * 2))
			vis(relRing, ramp(t, Rl + 0.1, Rl + 0.4))
		end
		-- the crack lines on the monument's camera side: they race out from its chest in the 0.3 s before the bell
		local camRight = right(dir)
		local crackFrame = CFrame.fromMatrix(crackCentre, camRight, UP, camRight:Cross(UP))
		for _, c in cracks do
			local t0 = C - 0.12 + (c.order - 1) * 0.04
			if t < t0 or t > bellAt + 0.14 then
				hide(c.item)
			else
				local grow = lin(t, t0, t0 + 0.05)
				local a, b = crackFrame:PointToWorldSpace(c.a), crackFrame:PointToWorldSpace(c.a:Lerp(c.b, grow))
				placeLine(c.item, a, b, 0.6)
				-- white-hot as the statue sets, cooling to a faint line, white-hot again for the bell
				local hot = math.max(1 - ramp(t, C + 0.35, C + 0.8), ramp(t, bellAt - 0.3, bellAt - 0.1))
				vis(c.item, 0.65 * (1 - hot))
			end
		end
		-- the monument grows out of the patina behind the field from the release, holds, and shatters at the bell
		local rise = smooth(lin(t, cs, cs + math.min(1.2, creep * 0.8)))
		if mon then
			if shattered >= 0.99 then
				mon.model.Parent = nil
			else
				if not mon.model.Parent then
					mon.model.Parent = getFolder()
				end
				poseMonument(mon, math.max(0.02, rise), shattered)
			end
		elseif obelisk then
			poseCrystal(obelisk[1], monBase, monCfg.height, 12, rise * (1 - shattered), 0, 0, 0)
			poseCrystal(obelisk[2], monBase + right(dir) * 6, monCfg.height * 0.7, 9, rise * (1 - shattered), 0, rad(10), 1, right(dir))
		end
		-- the bell's ring: a white ring and a copper ring racing out along the floor to the field's edge
		if t < bellAt or t > bellAt + 0.8 then
			hide(ring)
			hide(ringCopper)
		else
			local u = t - bellAt
			local rr = 3 + (radius * 1.02 - 3) * ramp(u, 0, 0.5)
			place(ring, CFrame.new(centre + UP * 1), Vector3.new(rr * 2, 1.6, rr * 2))
			vis(ring, ramp(u, 0.2, 0.8))
			place(ringCopper, CFrame.new(centre + UP * 0.6), Vector3.new(rr * 1.92, 2.4, rr * 1.92))
			vis(ringCopper, 0.1 + 0.9 * ramp(u, 0.15, 0.7))
		end
		return true
	end)
end

-- ── Cast lifecycle ───────────────────────────────────────────────────────────────────────────────

local function endCast(cast)
	if cast.ended then
		return
	end
	cast.ended = true
	if cast.soft and Soft then
		pcall(Soft.End, cast.soft)
		cast.soft = nil
	end
	freeOwner(cast)
	if cast.monument then
		cast.monument.model:Destroy()
		cast.monument = nil
	end
	stats.active -= 1
	task.delay(0.1, function()
		casts[cast.id] = nil
	end)
end

-- The aim and the caster's floor point from the published footprint (FootprintTokens.Describe), per move.
local function geometry(cast, payload)
	local k = cast.k
	local fp = k.footprint or {}
	local origin = typeof(payload.origin) == "Vector3" and payload.origin or (fp.origin or Vector3.zero)
	local first = fp.parts and fp.parts[1]
	cast.floorY = (fp.origin and fp.origin.Y) or (first and first.origin and first.origin.Y) or (origin.Y - 3)
	local aim = typeof(payload.aim) == "Vector3" and payload.aim or nil
	local fallback = unitFlat((aim or (origin - Vector3.zAxis)) - origin)
	local dir, floor
	if cast.slot == "Q" and first then
		dir, floor = first.direction, first.origin
	elseif cast.slot == "M1" and fp.kind == "disc" then
		dir = fp.direction or fallback
		floor = Vector3.new(origin.X, cast.floorY, origin.Z)
	else
		dir, floor = fp.direction, fp.origin
	end
	cast.dir = unitFlat(dir or fallback, fallback)
	cast.casterFloor = floor or Vector3.new(origin.X, cast.floorY, origin.Z)
	if cast.slot == "M1" and fp.kind == "disc" then
		cast.casterFloor = Vector3.new(origin.X, cast.floorY, origin.Z)
	end
	cast.aimPoint = aim or (cast.casterFloor + cast.dir * 30)
end

local function begin(payload)
	local k = payload.abilityKit
	if casts[payload.castId] then
		return
	end
	local caster = type(k.caster) == "table" and k.caster or {}
	local cast = {
		id = payload.castId,
		key = payload.castId,
		k = k,
		payload = payload,
		slot = k.slot,
		casterKind = caster.kind or (if payload.actor == "Player" then "avatar" else "pet"),
		userId = caster.userId or payload.ownerId,
		speciesId = k.speciesId,
		events = {},
		elements = {},
		handles = {},
		items = {},
		own = {},
		ownCount = 0,
	}
	qualityOf(cast)
	geometry(cast, payload)
	if cast.casterKind == "pet" then
		cast.model = companion(cast.userId, cast.speciesId)
	end
	casts[cast.id] = cast
	stats.casts += 1
	stats.active += 1
	-- Live stages at acceptance (abilityKit.hook.stage): adopt crusts this client has not drawn yet (late joiners).
	local hook = type(k.hook) == "table" and k.hook.stage
	local patina = type(hook) == "table" and hook.Patina
	if type(patina) == "table" and type(patina.enemies) == "table" then
		local now = serverNow()
		for id, stage in patina.enemies do
			if not crusts[id] and type(stage) == "number" and stage > 0 then
				setCrust(id, stage, patina.need or STAGE_NEED, now, STAGE_LIFE)
			end
		end
	end
	local script_ = M[cast.slot]
	if script_ then
		local ok, err = pcall(script_, cast)
		if not ok then
			warn("[S16] " .. tostring(cast.slot) .. ": " .. tostring(err))
		end
	end
	table.sort(cast.events, function(a, b)
		return a.at < b.at
	end)
end

-- An owner for bursts of a cast this client never saw begin (another player's cast out of range at acceptance).
local function burstOwner(castId)
	local owner = bursts[castId]
	if not owner then
		owner = { key = tostring(castId) .. "#burst", q = "Reduced", items = {}, handles = {}, own = {}, ownCount = 0, updates = {}, untilAt = 0 }
		bursts[castId] = owner
	end
	return owner
end

-- Patina stage targets (Mark CastVerb, enemy-less, phase = "stage", key = "Patina"): coat, statue or strip-and-burst.
local function onMark(payload)
	local now = serverNow()
	local cast = casts[payload.castId]
	for _, target in payload.targets or {} do
		if target.enemyId == nil and target.phase == "stage" and target.key == "Patina" then
			local id = target.stageOf
			if (target.stage or 0) <= 0 then
				local cr = crusts[id]
				local at_ = typeof(target.from) == "Vector3" and target.from or nil
				if cr then
					local frame = crustFrame(cr)
					at_ = at_ or (frame and frame.Position)
					local wasStatue = cr.statue
					freeCrust(cr)
					target.wasStatue = wasStatue
				end
				if at_ and target.stripped then
					local owner = cast or burstOwner(payload.castId)
					local t = if cast then clockOf(cast) else now
					local update = burstAt(owner, at_, target.radius or 8, target.wasStatue or (target.stripped or 0) >= (target.need or STAGE_NEED), t)
					if cast then
						element(cast, update)
					else
						table.insert(owner.updates, update)
						owner.untilAt = math.max(owner.untilAt, now + 1.2)
					end
				end
			else
				setCrust(id, target.stage, target.need or STAGE_NEED, now, if target.statue then STATUE_LIFE else STAGE_LIFE)
			end
		end
	end
end

-- Q creep: the server's sweep pulses (each enemy the creep reaches) coat it to stage 2 at once on this client; the
-- statue lands with the server's stage 3 at the end of the creep.
local function onPulse(payload)
	local cast = casts[payload.castId]
	if not cast or cast.slot ~= "Q" or type(payload.targets) ~= "table" then
		return
	end
	local now = serverNow()
	for _, target in payload.targets do
		local id = type(target) == "table" and target.enemyId
		if id and not (crusts[id] and crusts[id].stage >= 2) then
			setCrust(id, 2, STAGE_NEED, now, STAGE_LIFE)
		end
	end
end

local function step()
	for _, cast in casts do
		if not cast.ended then
			local t = clockOf(cast)
			while cast.events[1] and t >= cast.events[1].at do
				local ev = table.remove(cast.events, 1)
				local ok, err = pcall(ev.fn)
				if not ok then
					warn("[S16] event: " .. tostring(err))
				end
			end
			for i = #cast.elements, 1, -1 do
				local ok, alive = pcall(cast.elements[i], t)
				if not ok then
					warn("[S16] element: " .. tostring(alive))
					table.remove(cast.elements, i)
				elseif not alive then
					table.remove(cast.elements, i)
				end
			end
			law11(cast)
			if cast.soft then
				local ok, err = pcall(Soft.Flush, cast.soft, t)
				if not ok then
					warn("[S16] soft: " .. tostring(err))
				end
			end
			-- End on the cast clock (batch 1, G19): a Director hold pauses it, so held frames keep every layer. Late
			-- elements (bursts a strip sent near the end) keep the cast open up to 1.2 s more.
			if t > cast.k.tailUntil + 0.15 and (#cast.elements == 0 or t > cast.k.tailUntil + 1.2) then
				endCast(cast)
			end
		end
	end
end

local function stepBursts(now)
	for id, owner in bursts do
		for i = #owner.updates, 1, -1 do
			local ok, alive = pcall(owner.updates[i], now)
			if not ok or not alive then
				table.remove(owner.updates, i)
			end
		end
		law11(owner)
		if #owner.updates == 0 and now > owner.untilAt then
			freeOwner(owner)
			bursts[id] = nil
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
	if kind == "CastVerb" and payload.verb == "Mark" then
		local ok, err = pcall(onMark, payload)
		if not ok then
			warn("[S16] mark: " .. tostring(err))
		end
		return
	end
	local cast = payload.castId and casts[payload.castId]
	if not cast then
		return
	end
	if kind == "CastPulse" then
		local ok, err = pcall(onPulse, payload)
		if not ok then
			warn("[S16] pulse: " .. tostring(err))
		end
		return
	end
	if (kind == "CastResolved" and payload.outcome == "canceled") or kind == "CastRejected" then
		endCast(cast)
	end
end

local MESHES = { "SpikeCluster", "SpikeSingle", "WaveCurl", "WaveFront", "BrickPlate", "BrickStudSlab", "DiscRipple", "ShockDisc", "RingTorus", "SigilRing", "CrescentThick" }

local started = false
function Species.Start()
	if started then
		return
	end
	started = true
	local net = ReplicatedStorage:WaitForChild("EchowingNet")
	local remote = net:WaitForChild("CastFX")
	remote.OnClientEvent:Connect(onEvent)
	-- The pet performance is written just before render, after PetController's pose.
	RunService:BindToRenderStep("VerdigrisCastPose", Enum.RenderPriority.Character.Value + 2, function()
		if next(casts) then
			performPets()
		end
	end)
	RunService.Heartbeat:Connect(function()
		local busy = next(casts) or next(crusts) or next(bursts) or sky
		if not busy then
			return
		end
		updateCamera()
		if next(casts) then
			step()
		end
		local now = serverNow()
		for _, cr in crusts do
			local ok, err = pcall(poseCrust, cr, now)
			if not ok then
				warn("[S16] crust: " .. tostring(err))
				freeCrust(cr)
			end
		end
		if next(bursts) then
			stepBursts(now)
		end
		if sky then
			local ok, err = pcall(stepSky, now)
			if not ok then
				warn("[S16] sky: " .. tostring(err))
				endSky(sky)
			end
		end
	end)
	-- Preload once at start (v236 warms sheets requested while the switch is off when it turns on).
	task.spawn(function()
		if enabled() then
			pcall(Pool.Prewarm, MESHES, 2)
		end
	end)
	pcall(Flip.Preload, {
		{ LIB, "PatinaBloom" }, { LIB, "FlakeRing" }, { LIB, "StatueShatter" },
		{ "Energy", "MuzzleFlare" }, { "Energy", "SparkShower" },
		{ "Impact", "ImpactFlash" }, { "Impact", "ShockRingGround" }, { "Impact", "BrickBurst" }, { "Impact", "DustSkirt" },
	})
end

-- Studio probes.
function Species.Debug()
	local out = { stats = table.clone(stats), casts = {}, crusts = {}, sky = sky and { level = sky.level, untilAt = sky.untilAt } or nil }
	for id, cast in casts do
		table.insert(out.casts, { id = id, slot = cast.slot, beat = cast.k.beat, kind = cast.casterKind, events = #cast.events, elements = #cast.elements, handles = #cast.handles, own = cast.ownCount, quality = cast.q, monument = cast.monument ~= nil })
	end
	for id, cr in crusts do
		table.insert(out.crusts, { id = tostring(id), stage = cr.stage, statue = cr.statue == true, ttl = cr.expiresAt - serverNow() })
	end
	return out
end

function Species.LayerLog()
	return layerLog
end

-- Re-pose cost: one pet re-posed `n` times with the Q crest pose (the gate reads Stats; this is the S50-style Bench).
function Species.Bench(n)
	local model = localPlayer and companion(localPlayer.UserId, KIT_ID)
	local rig = model and rigFor(model)
	if not rig then
		return { error = "no S16 companion" }
	end
	local fake = { k = { windupAt = 0, releaseAt = 1.3, contactAt = 1.35, tailUntil = 5.45 }, slot = "Q" }
	local keys = performance(fake)
	local deltas = blendKeys(keys, 1.0)
	n = n or 200
	local t0 = os.clock()
	for _ = 1, n do
		repose(rig, deltas)
	end
	local each = (os.clock() - t0) / n * 1e6
	return { microsPerPet = each, fivePets = each * 5 }
end

-- Studio: command-bar and MCP code runs in a separate VM. The game's own copy publishes a BindableFunction on the
-- local player; a second copy required from another VM sees it and stays inert (no double drawing).
local studioOwner = IS_STUDIO and localPlayer and localPlayer:FindFirstChild("S16StudioBridge")
if not studioOwner then
	Species.Start()
	if IS_STUDIO and localPlayer then
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "S16StudioBridge"
		bridge.OnInvoke = function(command, args)
			if command == "debug" then
				return Species.Debug()
			elseif command == "bench" then
				return Species.Bench(args and args.n)
			elseif command == "layerLog" then
				return Species.LayerLog()
			elseif command == "resetStats" then
				stats.poseMicros, stats.poseFrames, stats.poseMaxMicros, stats.law11Faded = 0, 0, 0, 0
				return true
			end
			return nil
		end
		bridge.Parent = localPlayer
	end
end

return Species
