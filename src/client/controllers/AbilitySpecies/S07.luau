--!nonstrict
-- S07 Switchstep species layers for the pet ability overhaul (Phase 4 batch 1, claude-ability-s07-1130).
--
-- Kit: Shared.Pets.AbilityKits.S07 (roster-2 "S07 Switchstep": portals and teleporting, Tier 1, Rapid, portal teal and
-- orange). Template: S13 Haildrum (skinned body-plan seam: SwitchstepRig, BodyPlanPose profile "sprawler"). Loaded by
-- the Cast Director's species loader from controllers/AbilitySpecies.
--
-- Self-starting: listens to EchowingNet.CastFX itself and acts only while ReplicatedStorage.AbilityOverhaul is true and
-- only for casts whose abilityKit.kitId == "S07". The Cast Director draws the shared spectacle stack (aura, dim, impact
-- frames, hit-stop, shake, light, rings, dust skirt); GroundReaction and EnemyReaction draw ground marks, debris, door
-- sigils (ground Mark apply) and enemy verbs. This module draws what is Switchstep's own:
--   * the doors (hook "Paired doors"): standing teal/orange ovals, floor and sky doors, drawn from the server's ground
--     Mark apply targets (op `plant at="pairs"`), held for their 5 s lifetime outside any one cast and flashed when an
--     attack relays through them (op `relay`, a ground-less Mark detonate target with relay = true);
--   * the hero shapes: the spectral gecko palms and slots (M1), the six-door spool with its exit columns and transit
--     streak (E), the swap doors, ring bursts and hand prints (F), the floor and sky doors with the transit column and
--     the giant foot stamp (R), the corner doors, the 50-wide sky door, the star cuts and the falling house brick (Q);
--   * the species Niagara layers (library "Switchstep": PortalBurst, RiftSwirl, HouseImpact) and the shared Energy and
--     Impact bakes;
--   * the cast performance of the pet on SwitchstepRig (composed onto BodyPlanPose's bones at RenderPriority
--     Character+2, after PetController), and hiding the pet on its own casts while it is "inside a portal" (lead
--     decision 30 Nov). The avatar's body belongs to the universal cast clip (v221): S07 never poses or hides it; its
--     transit is covered with a portal flash and a ring smear, and hand-side slots follow PetController's "Hand" socket.
-- Clocks: every cast layer runs on CastDirector.Clock(castId) (server time less hit-stop) from the server events
-- (windupAt, releaseAt, contactAt, parts[].at, tailUntil, movement); casts end on that clock (batch 1, G19), never on a
-- real-time net. Doors outlive casts and run on server time.
-- Law 11: every species part (pooled meshes and own parts, cast and door owned) is faded each frame, after its layer
-- posed it, through GroundReaction.WarningFactor(p, true) with its column tested no lower than the floor (lead, 00:45).
-- Law 10: drawn floor art stays inside each part's footprint; standing art is the hero.
--
-- Studio entry: S07StudioBridge (debug, bench, resetStats, layerLog) on the local player. Stats = { poseMicros,
-- poseFrames, poseMaxMicros } for the gate tool.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local controllers = script.Parent.Parent
local CastDirector = require(controllers:WaitForChild("CastDirector"))
local Pool = require(controllers:WaitForChild("VfxMeshPool"))
local Flip = require(controllers:WaitForChild("AbilityFlipbookPlayer"))
local Ground = require(controllers:WaitForChild("GroundReaction"))
local PetControllerOk, PetController = pcall(require, controllers:WaitForChild("PetController"))
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Kits = require(Shared:WaitForChild("Pets"):WaitForChild("AbilityKits"))
local BodyPlanPose = require(Shared:WaitForChild("Pets"):WaitForChild("BodyPlanPose"))
-- soft-hero retrofit G05 (9 Dec): streak heads are AbilitySoftOrb orbs; sheets and the house's underside are kit panes
local OrbOk, Orb = pcall(require, controllers:WaitForChild("AbilitySoftOrb"))
local MeshKitOk, MeshKit = pcall(require, Shared:WaitForChild("Vfx"):WaitForChild("MeshKit"))

local KIT_ID = "S07"
local LIB = "Switchstep" -- species Niagara library (S07SwitchstepNiagara), registered at module start
local UP = Vector3.yAxis
local rad = math.rad
local clamp = math.clamp
local localPlayer = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()

local Species = {}

-- Species bakes, registered as AbilityLibrary.Switchstep (generated from the bake manifest and upload receipts).
do
	local Vfx = Shared:FindFirstChild("Vfx")
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("S07SwitchstepNiagara")
	if libModule and mine then
		local ok, lib = pcall(require, libModule)
		local ok2, entries = pcall(require, mine)
		if ok and ok2 and type(lib) == "table" and type(entries) == "table" and next(entries) ~= nil then
			lib[LIB] = lib[LIB] or entries
		end
	end
end

-- ── Palette (kit) ────────────────────────────────────────────────────────────────────────────────
local CORE = Color3.fromRGB(236, 255, 250) -- white-hot with a teal cast
local TEAL = Color3.fromRGB(24, 222, 204) -- portal teal (saturated)
local TEAL_HOT = Color3.fromRGB(150, 255, 240)
local ORANGE = Color3.fromRGB(255, 132, 28) -- portal orange (complement, the second hue)
local ORANGE_HOT = Color3.fromRGB(255, 206, 140)
local DEEP = Color3.fromRGB(10, 38, 50) -- deep teal (alpha haze, outline shells)
local DEEP_EMBER = Color3.fromRGB(56, 26, 12) -- deep orange haze behind orange heroes
local HUE = { TEAL, ORANGE }
local HUE_HOT = { TEAL_HOT, ORANGE_HOT }
local HUE_DEEP = { DEEP, DEEP_EMBER }

-- ── State ────────────────────────────────────────────────────────────────────────────────────────
local casts = {} -- castId -> cast
local doors = {} -- server door id -> door (outlives its cast)
local folder
local partFree = {}
local stats = { casts = 0, active = 0, doors = 0, relays = 0, ownParts = 0, peakOwnParts = 0, law11Faded = 0, poseMicros = 0, poseFrames = 0, poseMaxMicros = 0 }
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
-- An owner is a cast or a door: { key (pool castId), q, items = {}, handles = {}, own = {}, ownCount, floorY }.
-- Layers set item.base (the unfaded transparency) and pose the item each frame; law11(owner) writes the final value.
local function getFolder()
	if folder and folder.Parent then
		return folder
	end
	folder = Workspace:FindFirstChild("S07SwitchstepFx")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "S07SwitchstepFx"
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
	if owner.orbSets then
		for _, set in owner.orbSets do
			pcall(Orb.End, set)
		end
		table.clear(owner.orbSets)
	end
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

local function vis(item, t)
	if item then
		item.base = clamp(t, 0, 1)
		if item.twoFaced then
			-- a SphereShell haze draws its near and far faces: sqrt of the ball's transparency keeps the ball's opacity
			item.base = math.sqrt(item.base)
		end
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

-- A ball as a SphereShell kit item (the Orb class's mesh, G05): Neon, or lit SmoothPlastic for a dark haze. The item
-- stays under the species driver (law 11, camera clear zone). Without the pool it is the old sphere-mesh part.
local function ball(owner, color, plastic)
	local item = mesh(owner, "SphereShell", { material = Enum.Material.Neon, color = color, outline = false, transparency = 1 })
	if item then
		if plastic then
			item.h.Part.Material = Enum.Material.SmoothPlastic
			item.twoFaced = true
		end
		return item
	end
	item = own(owner, "ball")
	if item then
		item.p.Color = color
		if plastic then
			item.p.Material = Enum.Material.SmoothPlastic
		end
	end
	return item
end

-- A kit GlassPane item for a flat box (soft-hero retrofit G05): `plastic` keeps a dark plate lit SmoothPlastic.
-- Without the pool or MeshKit it is the old block part.
local function paneItem(owner, color, plastic)
	if MeshKitOk and MeshKit then
		local item = mesh(owner, "GlassPane", { material = Enum.Material.Neon, color = color, outline = false, transparency = 1 })
		if item then
			if plastic then
				item.h.Part.Material = Enum.Material.SmoothPlastic
			end
			item.pane = true
			return item
		end
	end
	local item = own(owner, "block")
	if item then
		item.p.Color = color
		if plastic then
			item.p.Material = Enum.Material.SmoothPlastic
		end
	end
	return item
end

-- Place a box (cf, size) on a pane item: its thinnest axis onto the pane's Z, centred with MeshKit.PivotLocal.
local function placeBox(item, cf, size)
	if not item then
		return
	end
	if not item.pane then
		place(item, cf, size)
		return
	end
	local mcf, msize = cf, size
	if size.Z <= size.X and size.Z <= size.Y then
		mcf, msize = cf, size
	elseif size.Y <= size.X then
		mcf, msize = cf * CFrame.Angles(math.pi / 2, 0, 0), Vector3.new(size.X, size.Z, size.Y)
	else
		mcf, msize = cf * CFrame.Angles(0, math.pi / 2, 0), Vector3.new(size.Z, size.Y, size.X)
	end
	msize = Vector3.new(msize.X, msize.Y, math.max(0.3, msize.Z))
	local ok, off = pcall(MeshKit.PivotLocal, "GlassPane", msize)
	place(item, if ok then mcf * CFrame.new(off) else mcf, msize)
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
				if bottomOf(part) < floorY + LAW11_LOW then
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

-- ── Primitives ───────────────────────────────────────────────────────────────────────────────────

-- A portal: a hue rim (RingTorus, inverted-hull outline), a white-hot inner rim, a spinning ripple swirl and a deep
-- alpha haze filling the mouth (the "elsewhere"). Built on any owner; posed each frame by posePortal.
local function newPortal(owner, hue)
	local pv = { hue = hue }
	pv.haze = ball(owner, HUE_DEEP[hue], true)
	pv.swirl = mesh(owner, "SpiralDisc", { material = Enum.Material.Neon, color = HUE[hue], outline = false, transparency = 0.5, size = Vector3.new(4, 0.1, 4) })
	if pv.swirl then
		pcall(function()
			pv.swirl.h:Spin(if hue == 1 then 5 else -5)
		end)
	end
	pv.rim = mesh(owner, "RingTorus", { material = Enum.Material.Neon, color = HUE[hue], outline = true, outlineColor = HUE_DEEP[hue], transparency = 0, size = Vector3.new(4, 0.4, 4) })
	pv.core = mesh(owner, "RingTorus", { material = Enum.Material.Neon, color = CORE, outline = false, transparency = 0.1, size = Vector3.new(4, 0.3, 4) })
	return pv
end

-- frame: the portal centre, local Y = its axis (normal), local X = width, local Z = height. open 0..1 scales it,
-- glow 0..1 brightens the swirl and inner rim, fade 0..1 fades it all.
local function posePortal(pv, frame, w, h, open, glow, fade, hot)
	if open <= 0.02 or fade >= 0.99 then
		hide(pv.rim)
		hide(pv.core)
		hide(pv.swirl)
		hide(pv.haze)
		return
	end
	local sw, sh = math.max(0.2, w * open), math.max(0.2, h * open)
	local tube = math.max(0.5, math.min(w, h) * 0.075) * (pv.thick or 1)
	place(pv.rim, frame, Vector3.new(sw, tube, sh))
	vis(pv.rim, fade)
	place(pv.core, frame, Vector3.new(sw * 0.9, tube * 0.6, sh * 0.9))
	vis(pv.core, 1 - (1 - (if hot then 0 else 0.35 - 0.3 * glow)) * (1 - fade))
	place(pv.swirl, frame, Vector3.new(sw * 0.86, 0.25, sh * 0.86))
	vis(pv.swirl, 1 - (1 - (0.62 - 0.35 * glow)) * (1 - fade))
	place(pv.haze, frame * CFrame.new(0, 0.5, 0), Vector3.new(sw * 1.12, 0.7, sh * 1.1))
	vis(pv.haze, 1 - (1 - 0.42) * (1 - fade))
	if pv.swirl then
		tint(pv.swirl, HUE[pv.hue]:Lerp(HUE_HOT[pv.hue], glow))
	end
end

-- The spectral gecko palm: a pad, five splayed fingers and five round toe pads (the lamellae), with a deep haze
-- behind. frame: palm centre, local Y = toward the fingertips, local -Z = the palm's face.
local FINGER_ANGLES = { -58, -29, 0, 29, 58 }
local function newPalm(owner, hue)
	local pal = { hue = hue, fingers = {}, toes = {} }
	pal.haze = ball(owner, HUE_DEEP[hue], true)
	pal.pad = ball(owner, HUE[hue], false)
	for i = 1, 5 do
		pal.fingers[i] = ball(owner, HUE[hue], false)
		pal.toes[i] = ball(owner, CORE, false)
	end
	return pal
end

local function posePalm(pal, frame, s, fade, spread)
	if s <= 0.02 or fade >= 0.99 then
		hide(pal.pad)
		hide(pal.haze)
		for i = 1, 5 do
			hide(pal.fingers[i])
			hide(pal.toes[i])
		end
		return
	end
	spread = spread or 1
	place(pal.pad, frame, Vector3.new(4.4, 4.8, 1.3) * s)
	vis(pal.pad, fade)
	place(pal.haze, frame * CFrame.new(0, 2.2 * s, 0.9 * s), Vector3.new(8.4, 11.5, 0.8) * s)
	vis(pal.haze, 1 - (1 - 0.28) * (1 - fade))
	for i = 1, 5 do
		local a = rad(FINGER_ANGLES[i] * spread)
		local dir = Vector3.new(math.sin(a), math.cos(a), 0)
		local base = Vector3.new(math.sin(a) * 1.7, math.cos(a) * 2.0, 0) * s
		local len = (if i == 1 or i == 5 then 3.3 else 3.9) * s
		local rot = CFrame.Angles(0, 0, -a)
		place(pal.fingers[i], frame * CFrame.new(base + dir * len * 0.5) * rot, Vector3.new(0.95 * s, len, 0.95 * s))
		vis(pal.fingers[i], fade)
		place(pal.toes[i], frame * CFrame.new(base + dir * (len + 0.55 * s)) * rot, Vector3.new(2.1, 1.6, 1.1) * s)
		vis(pal.toes[i], fade)
	end
end

-- Palm height above its centre and below it (for standing it on the floor).
local function palmBottom(s)
	return 2.4 * s
end

-- A flat scar on the floor from a to b (Neon hot line over a wider deep under-strip).
local function newScar(owner, hue)
	local sc = { hue = hue }
	sc.under = own(owner, "block")
	if sc.under then
		sc.under.p.Material = Enum.Material.SmoothPlastic
		sc.under.p.Color = HUE_DEEP[hue]
	end
	sc.line = own(owner, "block")
	if sc.line then
		sc.line.p.Color = HUE_HOT[hue]
	end
	return sc
end

local function poseScar(sc, a, b, width, grow, fade)
	if grow <= 0.01 or fade >= 0.99 then
		hide(sc.line)
		hide(sc.under)
		return
	end
	local e = a:Lerp(b, grow)
	local d = flat(e - a)
	local len = math.max(0.2, d.Magnitude)
	local dir = if d.Magnitude > 1e-3 then d.Unit else -Vector3.zAxis
	local cf = CFrame.lookAlong((a + e) / 2 + UP * 0.12, dir)
	place(sc.line, cf, Vector3.new(width * 0.32, 0.16, len))
	vis(sc.line, fade)
	place(sc.under, cf * CFrame.new(0, -0.05, 0), Vector3.new(width, 0.12, len))
	vis(sc.under, 1 - (1 - 0.45) * (1 - fade))
end

-- An exit column: an erupting PillarColumn (hue shell over a white-hot core) thrown out of a door, a floor shock
-- ring, the species PortalBurst bake and a contact flash. height: the column's peak (studs).
local function exitColumn(cast, base, hue, t0, height, wide, ringR)
	local full = cast.q ~= "Reduced"
	local outer = mesh(cast, "PillarColumn", { material = Enum.Material.Neon, color = HUE[hue], outline = false, transparency = 0.2 })
	local inner = mesh(cast, "PillarColumn", { material = Enum.Material.Neon, color = CORE, outline = false, transparency = 0 })
	local ring = mesh(cast, "ShockDisc", { material = Enum.Material.Neon, color = HUE_HOT[hue], outline = false, transparency = 0.2 })
	local w = (wide or 1) * 7
	at(cast, t0, function()
		log(cast, "exitColumn")
		burst(cast, LIB, "PortalBurst", { at = base, size = 30 * height / 20, color = { emissive = HUE[hue], dark = HUE_DEEP[hue] }, lifetime = 0.9 })
		burst(cast, "Impact", "ImpactFlash", { at = base + UP * height * 0.5, size = 14, color = CORE, lifetime = 0.3 })
		if full then
			burst(cast, "Energy", "SparkShower", { at = base + UP * 2, size = 12, color = HUE_HOT[hue], lifetime = 0.6 })
		end
	end)
	element(cast, function(t)
		local u = t - t0
		if u < 0 then
			hide(outer)
			hide(inner)
			hide(ring)
			return true
		end
		if u > 0.85 then
			hide(outer)
			hide(inner)
			hide(ring)
			return false
		end
		local rise = outBack(u / 0.08)
		local hgt = height * math.max(0.05, rise) * (1 + 0.05 * math.sin(u * 30))
		local thin = 1 - 0.55 * ramp(u, 0.25, 0.8)
		local f = ramp(u, 0.35, 0.85)
		local cf = CFrame.new(base) * CFrame.Angles(0, u * 9, 0)
		place(outer, cf, Vector3.new(w * thin, hgt, w * thin))
		vis(outer, 0.15 + 0.85 * f)
		place(inner, cf, Vector3.new(w * 0.45 * thin, hgt * 0.96, w * 0.45 * thin))
		vis(inner, f)
		local r = 3 + ((ringR or 12) - 3) * ramp(u, 0, 0.3)
		place(ring, CFrame.new(base + UP * 0.1), Vector3.new(r * 2, 0.5, r * 2))
		vis(ring, 0.2 + 0.8 * ramp(u, 0.12, 0.45))
		return true
	end)
end

-- The transit streak: the gecko as a comet of light between doors. path = { { t, p, show } ... } in cast-clock time
-- (show = the streak is visible on the segment that starts at this key). Head: a white-hot ellipsoid; tail: a hue
-- line and a core line from where the head was 0.07 s ago.
local function samplePath(path, t)
	if t <= path[1].t then
		return path[1].p, path[1].show, 1
	end
	for i = 1, #path - 1 do
		local a, b = path[i], path[i + 1]
		if t <= b.t then
			local k = (t - a.t) / math.max(1e-3, b.t - a.t)
			return a.p:Lerp(b.p, k), a.show, i
		end
	end
	return path[#path].p, false, #path
end

local function streak(cast, path, hue, lift)
	lift = lift or 2.6
	-- the head: one AbilitySoftOrb (G05) - the 3.6 x 3.6 x 7 glow body at 0.55 clear round a white core half its width,
	-- stretched along the travel, with the orb's glow sheet. The old two balls when the helper or pool is out.
	local orb, head, glow = nil, nil, nil
	if OrbOk and Orb and Orb.Ready() then
		local set = Orb.New({ castId = cast.key, quality = cast.q or "Full", speciesId = KIT_ID, colour = HUE[hue], core = CORE, tint = HUE[hue] })
		orb = Orb.Add(set, { size = 3.6, core = 0.5, coreOff = 0, shell = 0.55, glow = 3.4, life = path[#path].t - path[1].t + 0.5, hero = true })
		if orb then
			cast.orbSets = cast.orbSets or {}
			table.insert(cast.orbSets, set)
		else
			pcall(Orb.End, set)
		end
	end
	if not orb then
		head = own(cast, "ball")
		if head then
			head.p.Color = CORE
		end
		glow = own(cast, "ball")
		if glow then
			glow.p.Color = HUE[hue]
		end
	end
	local tailHue = mesh(cast, "CutLine", { material = Enum.Material.Neon, color = HUE[hue], outline = false, transparency = 0.15 })
	local tailCore = mesh(cast, "CutLine", { material = Enum.Material.Neon, color = CORE, outline = false, transparency = 0 })
	local tEnd = path[#path].t
	local lastSeg = 0
	element(cast, function(t)
		local p, show, seg = samplePath(path, t)
		local q = samplePath(path, t - 0.07)
		if t > tEnd or t < path[1].t or not show then
			if orb then
				Orb.Hide(orb)
			end
			hide(head)
			hide(glow)
			hide(tailHue)
			hide(tailCore)
			return t <= tEnd
		end
		if seg ~= lastSeg then
			lastSeg = seg
			log(cast, "streak")
			local nextKey = path[seg + 1]
			if nextKey then
				burst(cast, "Energy", "SpeedCone", { at = p + UP * lift, size = 10, color = HUE[hue], lifetime = 0.3, direction = unitFlat(nextKey.p - p) })
			end
		end
		local hp, tp = p + UP * lift, q + UP * lift
		local dir = (hp - tp)
		local d = if dir.Magnitude > 1e-3 then dir.Unit else -Vector3.zAxis
		if orb then
			-- law 11 and the camera clear zone, as the species driver applies to its items
			local f = 1
			if orb.body and orb.body.Part then
				f = cameraFactor(orb.body.Part)
				if hp.Y - 1.8 < (cast.floorY or 0) + LAW11_LOW then
					f = math.min(f, law11Factor(hp, cast.floorY or 0))
				end
			end
			Orb.Place(orb, hp, 3.6, f, f, CFrame.lookAlong(hp, d), Vector3.new(1, 1, 7 / 3.6))
		end
		place(head, CFrame.lookAlong(hp, d), Vector3.new(1.8, 1.8, 4.6))
		vis(head, 0)
		place(glow, CFrame.lookAlong(hp, d), Vector3.new(3.6, 3.6, 7))
		vis(glow, 0.55)
		local cf, len = lineFrame(tp, hp)
		place(tailHue, cf, Vector3.new(math.max(1, len), 1.5, 1.5))
		vis(tailHue, 0.15)
		place(tailCore, cf, Vector3.new(math.max(1, len * 0.9), 0.6, 0.6))
		vis(tailCore, 0)
		return true
	end)
end

-- A ring smear round a moving caster (the avatar's transit, which S07 never hides): a tunnel of rings along its
-- travel, a hue sheath and a flash ring at each end. getPos() returns the caster root position; dir(t) the travel axis.
local function smear(cast, getPos, dirAt, t0, t1, hue)
	local rings = mesh(cast, "ConeRings", { material = Enum.Material.Neon, color = HUE[hue], outline = false, transparency = 0.4 })
	local flash = mesh(cast, "RingTorus", { material = Enum.Material.Neon, color = CORE, outline = false, transparency = 0.1 })
	at(cast, t0, function()
		local p = getPos()
		if p then
			burst(cast, "Impact", "ImpactFlash", { at = p, size = 10, color = HUE_HOT[hue], lifetime = 0.25 })
		end
	end)
	at(cast, t1, function()
		local p = getPos()
		if p then
			burst(cast, "Impact", "ImpactFlash", { at = p, size = 12, color = HUE_HOT[hue], lifetime = 0.3 })
		end
	end)
	element(cast, function(t)
		if t < t0 - 0.02 or t > t1 + 0.3 then
			hide(rings)
			hide(flash)
			return t <= t1 + 0.3
		end
		local p = getPos()
		if not p then
			return true
		end
		local d = dirAt(t)
		local a = window(t, t0 - 0.02, 0.05, t1 + 0.3, 0.3)
		place(rings, axisFrame(p - d * 3.5, d), Vector3.new(7, 9, 7))
		vis(rings, 1 - 0.6 * a)
		local fl = math.max(window(t, t0 - 0.02, 0.03, t0 + 0.2, 0.15), window(t, t1 - 0.02, 0.03, t1 + 0.25, 0.2))
		place(flash, axisFrame(p, d), Vector3.new(4 + 6 * fl, 0.6, 4 + 6 * fl))
		vis(flash, 1 - fl)
		return true
	end)
end

-- ── Doors (the hook) ─────────────────────────────────────────────────────────────────────────────
-- A door outlives its cast: it is drawn from the moment its cast opens it (predicted from the kit's door spec) until
-- the server's lifetime ends (ground Mark apply: duration), and flashes whenever an attack relays through it.
local doorSerial = 0

local function doorSize(spec, slot)
	if spec.stand == "floor" then
		return 10, 10 -- a small hatch just ahead of the caster (lead review), never a screen-filling floor swirl
	elseif spec.stand == "sky" then
		return 18, 18
	end
	if slot == "E" then
		return 15, 26 -- lead decision 4: E portals 26 tall
	elseif slot == "F" then
		return 9, 14 -- F door ovals 14
	elseif slot == "Q" then
		return 16, 20 -- roster: Q corner portals 20 tall
	end
	return 9, 14
end

-- A door keeps its own clock: its cast's clock while that cast lives (so hit-stop and a Director hold pause it, as
-- every cast layer), then server time. openAt, expiresAt and flashAt are on that clock.
local function newDoor(spec, pos, aim, slot, q, openAt, cast)
	doorSerial += 1
	local w, h = doorSize(spec, slot)
	local door = {
		key = "S07door:" .. tostring(localPlayer and localPlayer.UserId or 0) .. ":" .. doorSerial,
		q = q or "Full",
		items = {},
		handles = {},
		own = {},
		ownCount = 0,
		poolLifetime = 30,
		hue = spec.hue or 1,
		stand = spec.stand or "up",
		lift = spec.lift or 0,
		pos = pos,
		aim = aim,
		w = w,
		h = h,
		openAt = openAt,
		expiresAt = openAt + 7, -- until the server's planting names the real lifetime
		flashAt = -1e9,
		floorY = pos.Y,
		cast = cast,
		now = if cast then clockOf(cast) else serverNow(),
	}
	door.pv = newPortal(door, door.hue)
	stats.doors += 1
	return door
end

local function doorFrame(door)
	if door.stand == "floor" then
		-- A hatch opening out of the floor: tilted 55 deg up, its near edge on the floor, its face toward the caster's
		-- back (the follow camera). Standing art, never flat floor art outside a footprint (law 10).
		local a = unitFlat(door.aim)
		local tilt = rad(55)
		local nrm = (UP * math.cos(tilt) - a * math.sin(tilt)).Unit
		local rx = right(a)
		local centre = door.pos + UP * (door.h * 0.5 * math.sin(tilt)) + a * (door.h * 0.5 * math.cos(tilt))
		return CFrame.fromMatrix(centre, rx, nrm, rx:Cross(nrm))
	elseif door.stand == "sky" then
		return flatFrame(door.pos + UP * door.lift, door.aim, -UP)
	end
	return standFrame(door.pos + UP * (door.h * 0.5), door.aim)
end

local function doorMouth(door)
	if door.stand == "sky" then
		return door.pos + UP * door.lift
	elseif door.stand == "floor" then
		return door.pos + UP * (door.h * 0.4)
	end
	return door.pos + UP * (door.h * 0.5)
end

local function doorClock(door)
	return door.now or serverNow()
end

local function flashDoor(door, _now, big)
	door.flashAt = doorClock(door)
	burst(door, LIB, "PortalBurst", { at = if door.stand == "sky" then door.pos + UP * (door.lift - 6) else door.pos, size = if big then 30 else 22, color = { emissive = HUE[door.hue], dark = HUE_DEEP[door.hue] }, lifetime = 0.9 })
end

local function stepDoors(sn)
	for id, door in doors do
		-- advance the door's clock: the cast's clock while it lives, server time after
		local dt
		if door.cast and not door.cast.ended then
			local c = clockOf(door.cast)
			dt = c - (door.lastCast or c)
			door.lastCast = c
		else
			dt = sn - (door.lastServer or sn)
		end
		door.lastServer = sn
		door.now = (door.now or sn) + math.max(0, dt)
		local now = door.now
		local open = outBack(lin(now, door.openAt, door.openAt + 0.22))
		local close = 1 - smooth(lin(now, door.expiresAt - 0.3, door.expiresAt))
		local glow = math.exp(-math.max(0, now - door.flashAt) * 5)
		local pulse = 0.08 * math.sin(now * 7 + door.pos.X)
		posePortal(door.pv, doorFrame(door), door.w, door.h, open * close * (1 + glow * 0.12), clamp(glow + pulse, 0, 1), if now < door.openAt then 1 else 0, door.stand == "sky")
		if door.lines then
			for i = #door.lines, 1, -1 do
				local ok, alive = pcall(door.lines[i], now)
				if not ok or not alive then
					table.remove(door.lines, i)
				end
			end
		end
		law11(door)
		if now > door.expiresAt + 0.05 then
			freeOwner(door)
			pcall(Pool.ReleaseCast, door.key)
			doors[id] = nil
			stats.doors -= 1
		end
	end
end

-- ── Cast performance on SwitchstepRig (skinned body-plan, BodyPlanPose "sprawler") ─────────────────
-- Channels are model-space rotations (and a Body translation) composed onto BodyPlanPose's per-bone basis, as S13 does
-- on HaildrumRig: bones BodyPlanPose drives are multiplied, the rest written absolutely and reset when no cast poses
-- them. Model space: forward -Z, up +Y, right +X. A sprawler's forelimbs reach sideways, so for the right limb (+X)
-- +Z rolls it up and +Y swings it forward; the left limb mirrors (-Z up, -Y forward). +X pitches a bone nose-up;
-- the tail (+Z) lifts with -X and swings with Y.
local CHANNELS = { "Body", "Chest", "Head", "FrontL", "FrontLowerL", "FrontPawL", "FrontR", "FrontLowerR", "FrontPawR", "HindL", "HindLowerL", "HindPawL", "HindR", "HindLowerR", "HindPawR", "Tail1", "Tail2", "Tail3", "Tail4" }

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
	local rig = { map = {}, scale = (profile and profile.Scale) or 1, touched = {}, parts = {} }
	for _, channel in CHANNELS do
		local bone = bones[channel]
		if bone then
			local basis = (pivotInv * restWorld(bone)).Rotation
			rig.map[channel] = { bone = bone, basis = basis, inv = basis:Inverse(), driven = driven[channel] == true }
		end
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(rig.parts, d)
		end
	end
	rig.castOrigin = bones.CastOrigin
	rig.palmL = bones.PalmL
	rig.ground = bones.GroundFX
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

local function setHidden(rig, hidden)
	if rig.hidden == hidden then
		if hidden then
			for _, part in rig.parts do
				part.LocalTransparencyModifier = 1 -- PetController rewrites its root's modifier each frame
			end
		end
		return
	end
	rig.hidden = hidden
	for _, part in rig.parts do
		part.LocalTransparencyModifier = if hidden then 1 else 0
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

-- One distinct performance per move (the joints that start each move come from the gecko and its power: the palms
-- carry every slap and summon every door, the hind legs and tail spring the spool and the swap, the whole body
-- turns feet-first for the upside step, and the head tracks the sky door on the Q).
local function performance(cast)
	if cast.keys then
		return cast.keys, cast.hidden
	end
	local k = cast.k
	local W, Rl, C, T = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local keys, hidden = {}, {}
	local mv = k.movement
	if cast.slot == "M1" then
		local b = k.beat or 1
		local fin = k.finisher
		local L = (b % 2 == 0)
		local function arm(lift, fwd, elbow)
			local p = {}
			if fin or not L then
				p.FrontR, p.FrontLowerR, p.FrontPawR = { 0, fwd, lift }, { elbow, 0, 0 }, { elbow * 0.6, 0, 0 }
			end
			if fin or L then
				p.FrontL, p.FrontLowerL, p.FrontPawL = { 0, -fwd, -lift }, { elbow, 0, 0 }, { elbow * 0.6, 0, 0 }
			end
			return p
		end
		local up = arm(48, 22, 34)
		up.Chest = { 6, if L then 10 else -10, 0 }
		up.Body = { 6, 0, 0, 0, 0.1, 0.15 }
		up.Head = { 4, if L then 8 else -8, 0 }
		local hit = arm(-12, 46, -22)
		hit.Chest = { -9, if L then -12 else 12, 0 }
		hit.Body = { -6, 0, 0, 0, -0.05, -0.4 }
		hit.Head = { -6, 0, 0 }
		hit.Tail1, hit.Tail2, hit.Tail3 = { 0, if L then 12 else -12, 0 }, { 0, if L then 16 else -16, 0 }, { 0, if L then 20 else -20, 0 }
		keys = { { t = W, pose = REST }, { t = Rl, pose = up }, { t = C + 0.05, pose = hit }, { t = T, pose = REST } }
	elseif cast.slot == "E" then
		local coil = {
			Body = { -6, 0, 0, 0, -0.4, 0.3 },
			Chest = { -10, 0, 0 },
			Head = { -12, 0, 0 },
			HindL = { 0, 18, -14 },
			HindR = { 0, -18, 14 },
			FrontL = { 0, 10, 10 },
			FrontR = { 0, -10, -10 },
			Tail1 = { 0, 16, 0 },
			Tail2 = { 0, 22, 0 },
			Tail3 = { 0, 28, 0 },
			Tail4 = { 0, 34, 0 },
		}
		local spring = {
			Body = { 12, 0, 0, 0, 0.25, -0.7 },
			Chest = { 8, 0, 0 },
			Head = { 6, 0, 0 },
			HindL = { 0, -30, 6 },
			HindR = { 0, 30, -6 },
			FrontL = { 0, -40, -18 },
			FrontR = { 0, 40, 18 },
			Tail1 = { -10, -8, 0 },
			Tail2 = { -6, -10, 0 },
		}
		local land = {
			Body = { -10, 0, 0, 0, 0.2, 0 },
			FrontL = { 0, -10, -26 },
			FrontR = { 0, 10, 26 },
			HindL = { 0, 6, -20 },
			HindR = { 0, -6, 20 },
			Head = { 10, 0, 0 },
			Tail1 = { 0, -14, 0 },
			Tail2 = { 0, -18, 0 },
		}
		local squash = { Body = { -4, 0, 0, 0, -0.35, 0 }, FrontL = { 0, 0, -12 }, FrontR = { 0, 0, 12 }, Head = { -6, 0, 0 } }
		keys = { { t = W, pose = REST }, { t = W + 0.5, pose = coil }, { t = Rl - 0.04, pose = coil }, { t = Rl + 0.03, pose = spring }, { t = C - 0.05, pose = land }, { t = C + 0.18, pose = squash }, { t = T, pose = REST } }
		hidden = { { Rl + 0.03, (mv and mv.finish) or (C - 0.05) } }
	elseif cast.slot == "F" then
		local twist = { Body = { 0, -32, 0, 0, -0.3, 0 }, Head = { 0, 24, 0 }, Chest = { 0, -10, 0 }, Tail1 = { 0, -20, 0 }, Tail2 = { 0, -26, 0 }, Tail3 = { 0, -30, 0 }, HindL = { 0, 14, -10 }, HindR = { 0, -14, 10 } }
		local spin1 = { Body = { 0, 150, 0, 0, 0.35, 0 }, FrontL = { 0, 0, -30 }, FrontR = { 0, 0, 30 }, Tail1 = { 0, 26, 0 }, Tail2 = { 0, 32, 0 } }
		local spin2 = { Body = { 0, 330, 0, 0, 0.05, 0 }, FrontL = { 0, 0, -16 }, FrontR = { 0, 0, 16 }, Head = { 8, 0, 0 } }
		local settle = { Body = { 0, 360, 0, 0, -0.2, 0 } }
		keys = { { t = W, pose = REST }, { t = Rl - 0.02, pose = twist }, { t = C, pose = twist }, { t = C + 0.14, pose = spin1 }, { t = C + 0.3, pose = spin2 }, { t = C + 0.42, pose = settle }, { t = T, pose = { Body = { 0, 360, 0 } } } }
		hidden = { { Rl + 0.01, (mv and mv.finish) or C } }
	elseif cast.slot == "R" then
		local ms = (mv and mv.start) or (Rl - 0.25)
		local mf = (mv and mv.finish) or C
		local drop = ms + (mf - ms) * 0.8
		local rear = { Body = { 34, 0, 0, 0, 0.45, 0.35 }, Chest = { 12, 0, 0 }, Head = { 10, 0, 0 }, FrontL = { 0, -16, -34 }, FrontR = { 0, 16, 34 }, HindL = { 0, 10, 8 }, HindR = { 0, -10, -8 }, Tail1 = { 12, 0, 0 }, Tail2 = { 8, 0, 0 } }
		local feet = { Body = { 16, 0, 0, 0, 0.2, 0 }, Head = { -18, 0, 0 }, FrontL = { 0, 8, 38 }, FrontR = { 0, -8, -38 }, FrontLowerL = { -20, 0, 0 }, FrontLowerR = { -20, 0, 0 }, HindL = { 0, -8, 40 }, HindR = { 0, 8, -40 }, Tail1 = { -24, 0, 0 }, Tail2 = { -20, 0, 0 }, Tail3 = { -16, 0, 0 } }
		local stamp = { Body = { -6, 0, 0, 0, -0.5, 0 }, Chest = { -8, 0, 0 }, Head = { -10, 0, 0 }, FrontL = { 0, -14, -30 }, FrontR = { 0, 14, 30 }, HindL = { 0, 12, -26 }, HindR = { 0, -12, 26 }, Tail1 = { 0, 18, 0 }, Tail2 = { 0, 22, 0 } }
		keys = { { t = W, pose = REST }, { t = ms, pose = rear }, { t = drop, pose = feet }, { t = mf, pose = feet }, { t = C + 0.08, pose = stamp }, { t = C + 0.4, pose = { Body = { -2, 0, 0, 0, -0.15, 0 } } }, { t = T, pose = REST } }
		hidden = { { ms + 0.03, drop } }
	elseif cast.slot == "Q" then
		local call = { Body = { 6, 0, 0, 0, 0.3, 0 }, Chest = { 18, 0, 0 }, Head = { 20, 0, 0 }, FrontL = { 0, -10, -62 }, FrontR = { 0, 10, 62 }, FrontLowerL = { 20, 0, 0 }, FrontLowerR = { 20, 0, 0 }, Tail1 = { -16, 0, 0 }, Tail2 = { -10, 0, 0 } }
		local skid = { Body = { 12, 52, 0, 0, -0.2, 0.4 }, Chest = { 6, 10, 0 }, Head = { 6, -30, 0 }, FrontL = { 0, 20, -20 }, FrontR = { 0, -20, 20 }, HindL = { 0, 24, -10 }, HindR = { 0, -24, 10 }, Tail1 = { 0, -34, 0 }, Tail2 = { 0, -40, 0 }, Tail3 = { 0, -44, 0 } }
		local look = { Body = { 8, 20, 0, 0, 0, 0.2 }, Chest = { 16, 0, 0 }, Head = { 44, 0, 0 }, FrontL = { 0, 0, -10 }, FrontR = { 0, 0, 10 }, Tail1 = { 0, -12, 0 } }
		local flinch = { Body = { -6, 20, 0, 0, -0.35, 0.3 }, Chest = { -6, 0, 0 }, Head = { 10, 0, 0 }, FrontL = { 0, 0, -24 }, FrontR = { 0, 0, 24 } }
		keys = { { t = W, pose = REST }, { t = W + 0.6, pose = call }, { t = Rl, pose = call }, { t = C + 0.95, pose = skid }, { t = C + 1.2, pose = look }, { t = C + 1.85, pose = look }, { t = C + 2.0, pose = flinch }, { t = T, pose = REST } }
		hidden = { { Rl + 0.02, C + 0.95 } }
	end
	cast.keys, cast.hidden = keys, hidden
	return keys, hidden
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

local hiddenRigs = setmetatable({}, { __mode = "k" })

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
	local stillHidden = {}
	for model, cast in owner do
		local rig = rigFor(model)
		if rig then
			local t = clockOf(cast)
			local keys, hidden = performance(cast)
			if #keys > 0 then
				repose(rig, blendKeys(keys, t))
				any = true
			end
			local hide_ = false
			for _, w in hidden do
				if t >= w[1] and t < w[2] then
					hide_ = true
				end
			end
			if hide_ then
				setHidden(rig, true)
				hiddenRigs[rig] = true
				stillHidden[rig] = true
			end
		end
	end
	for rig in hiddenRigs do
		if not stillHidden[rig] then
			setHidden(rig, false)
			hiddenRigs[rig] = nil
		end
	end
	if any then
		local micros = (os.clock() - started) * 1e6
		stats.poseMicros += micros
		stats.poseFrames += 1
		stats.poseMaxMicros = math.max(stats.poseMaxMicros, micros)
	end
end

-- The caster's socket: the pet's CastOrigin (right palm) on a pet cast, the avatar's hand on a manual cast.
local function socketOf(cast)
	if cast.casterKind == "pet" then
		local model = cast.model or companion(cast.userId, cast.speciesId)
		cast.model = model
		local rig = model and rigFor(model)
		local bone = rig and rig.castOrigin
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

-- The caster's root (avatar HRP or the pet's pivot) for smears and flashes.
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

-- ── Doors predicted by a cast (drawn from the moment it opens them; the server's planting adopts them) ──────────
local kitCache
local function kitData()
	if kitCache == nil then
		local ok, kit = pcall(Kits.Get, KIT_ID)
		kitCache = if ok and kit then kit else false
	end
	return kitCache or nil
end

local function pairOp(slot)
	local kit = kitData()
	local row = kit and Kits.Row(kit, slot)
	for _, op in (row and row.hookOps) or {} do
		if op.op == "plant" and op.at == "pairs" then
			return op
		end
	end
	return nil
end

local function anchorPoint(cast, spec)
	local base = if spec.anchor == "target" then cast.aimPoint
		elseif spec.anchor == "moveEnd" then (cast.moveTo or cast.casterFloor)
		else cast.casterFloor
	local p = base + cast.dir * (spec.forward or 0) + right(cast.dir) * (spec.side or 0)
	return floorAt(cast, p)
end

-- openTimes[i]: cast-clock time door i (pair order, teal then orange) opens.
local function predictDoors(cast, openTimes)
	local op = pairOp(cast.slot)
	cast.predicted = {}
	if not op then
		return cast.predicted
	end
	local i = 0
	for _, pair in op.pairs do
		for hue = 1, 2 do
			i += 1
			local spec = { hue = hue, stand = pair[hue].stand, lift = pair[hue].lift }
			local door = newDoor(spec, anchorPoint(cast, pair[hue]), cast.dir, cast.slot, cast.q, openTimes[i] or cast.k.windupAt, cast)
			door.pending = tostring(cast.id) .. ":" .. i
			doors[door.pending] = door
			cast.predicted[i] = door
		end
	end
	return cast.predicted
end

-- A relay through a door: both doors flash, the exit throws a burst, and a light line jumps from mouth to mouth.
local function relayFx(cast, entry, exit, carried)
	stats.relays += 1
	local now = (exit and doorClock(exit)) or (entry and doorClock(entry)) or serverNow()
	if entry then
		flashDoor(entry, now, false)
	end
	if exit then
		flashDoor(exit, now, true)
		burst(exit, "Impact", "ImpactFlash", { at = doorMouth(exit), size = 14, color = CORE, lifetime = 0.3 })
	end
	if entry and exit then
		local owner = exit
		local line = mesh(owner, "CutLine", { material = Enum.Material.Neon, color = HUE[exit.hue], outline = false, transparency = 0.1 })
		local core = mesh(owner, "CutLine", { material = Enum.Material.Neon, color = CORE, outline = false, transparency = 0 })
		local a, b = doorMouth(entry), doorMouth(exit)
		local mid = (a + b) / 2 + UP * (4 + 0.08 * (b - a).Magnitude)
		local t0 = now
		exit.lines = exit.lines or {}
		table.insert(exit.lines, function(t)
			local u = (t - t0) / 0.35
			if u > 1 then
				hide(line)
				hide(core)
				return false
			end
			local k = math.min(1, u * 3)
			local tip = if k < 0.5 then a:Lerp(mid, k * 2) else mid:Lerp(b, (k - 0.5) * 2)
			local cf, len = lineFrame(a, tip)
			place(line, cf, Vector3.new(math.max(1, len), 1.8, 1.8))
			vis(line, ramp(u, 0.4, 1))
			place(core, cf, Vector3.new(math.max(1, len), 0.7, 0.7))
			vis(core, ramp(u, 0.3, 0.9))
			return true
		end)
	end
	if cast and carried and #carried > 0 and exit then
		burst(exit, LIB, "PortalBurst", { at = exit.pos, size = 30, color = { emissive = HUE[exit.hue], dark = HUE_DEEP[exit.hue] }, lifetime = 0.9 })
	end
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

local function fpPart(cast, index)
	local fp = cast.k.footprint or {}
	if fp.parts then
		return fp.parts[index] or {}
	end
	return fp
end

-- Palm frames. Upright: fingers up, face along `face`. Down: face down, fingers along `fwd`.
local function palmUpright(pos, face)
	local f = unitFlat(face)
	return CFrame.fromMatrix(pos, right(f), UP, -f)
end

local function palmDown(pos, fwd)
	local f = unitFlat(fwd)
	return CFrame.fromMatrix(pos, right(f), f, UP)
end

-- M1 "Pad sweep": four palm slaps. Each opens a slot at the caster's hand and a matching slot 15 studs out; the
-- spectral palm (10 tall; both palms 14 on the finisher) strikes out of the far slot. The slot pair closes with the beat
-- (lead decision 1). Beat 1 sweeps the left fan, 2 thrusts down the lane, 3 slaps down on the target, 4 claps open.
function M.M1(cast)
	local k = cast.k
	local W, Rl, C, T = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local b = k.beat or 1
	local fin = k.finisher == true
	local fp = k.footprint or {}
	local dirB = unitFlat(fp.direction or cast.dir, cast.dir)
	local hue = if b % 2 == 0 then 2 else 1
	local s = if fin then 1.75 else 1.55
	local slotDist = if fin then 12 else 15
	local slotB = floorAt(cast, cast.casterFloor + dirB * slotDist)
	local overhead = (b == 3)
	if overhead then
		slotB = floorAt(cast, fp.origin or cast.aimPoint)
	end
	local slotW, slotH = if fin then 12.5 else 11, if fin then 17 else 14
	local slotA = newPortal(cast, hue)
	local slotPortal = newPortal(cast, 3 - hue)
	local palms = { newPalm(cast, hue) }
	if fin then
		palms[2] = newPalm(cast, 3 - hue)
	end
	local column = overhead and mesh(cast, "BeamCylinder", { material = Enum.Material.Neon, color = HUE[hue], outline = false, transparency = 0.45 })
	local wave
	if b == 1 then
		wave = mesh(cast, "CrescentThick", { material = Enum.Material.Neon, color = HUE_HOT[hue], outline = false, transparency = 0.2 })
	elseif b == 2 then
		wave = mesh(cast, "WaveFront", { material = Enum.Material.Neon, color = HUE[hue], outline = false, transparency = 0.15 })
	elseif b == 3 then
		wave = mesh(cast, "ShockDisc", { material = Enum.Material.Neon, color = HUE_HOT[hue], outline = false, transparency = 0.2 })
	else
		wave = mesh(cast, "CrescentNested", { material = Enum.Material.Neon, color = HUE_HOT[hue], outline = false, transparency = 0.15 })
	end
	at(cast, Rl, function()
		log(cast, "slots")
		local hand = socketOf(cast)
		if hand then
			burst(cast, "Energy", "MuzzleFlare", { at = hand, size = 6, color = HUE[hue], lifetime = 0.3 })
		end
		burst(cast, "Energy", "MuzzleFlare", { at = slotB + UP * (if overhead then 10 else slotH * 0.5), size = 12, color = HUE[3 - hue], lifetime = 0.35 })
	end)
	at(cast, C, function()
		log(cast, "palm")
		local hit = if overhead then slotB + UP * 1 else slotB + dirB * 3 + UP * 4
		burst(cast, "Energy", "EnergyImpact", { at = hit, size = if fin then 22 else 14, color = { emissive = HUE[hue], dark = HUE_DEEP[hue] }, lifetime = 0.45 })
		if fin then
			burst(cast, "Energy", "Starburst", { at = slotB + UP * 7, size = 24, color = CORE, lifetime = 0.4 })
		end
	end)
	element(cast, function(t)
		if t > T + 0.05 then
			posePortal(slotA, CFrame.identity, 1, 1, 0, 0, 1)
			posePortal(slotPortal, CFrame.identity, 1, 1, 0, 0, 1)
			for _, pal in palms do
				posePalm(pal, CFrame.identity, 0, 1)
			end
			hide(column)
			hide(wave)
			return false
		end
		local close = 1 - ramp(t, T - 0.14, T)
		-- slot A at the hand (follows the socket every frame)
		local hand = socketOf(cast) or (cast.casterFloor + UP * 3)
		local openA = outBack(lin(t, W, W + 0.09)) * close
		posePortal(slotA, standFrame(hand + dirB * 0.8, dirB), 3, 4, openA, 0.4, 0)
		-- slot B
		local openB = outBack(lin(t, W + 0.03, Rl)) * close
		local glow = math.exp(-math.max(0, t - C) * 8)
		if overhead then
			posePortal(slotPortal, flatFrame(slotB + UP * 10.5, dirB, -UP), slotW + 3, slotW + 3, openB, glow, 0)
		else
			posePortal(slotPortal, standFrame(slotB + UP * slotH * 0.5, dirB), slotW, slotH, openB, glow, 0)
		end
		-- palm(s)
		local emerge = ramp(t, Rl - 0.03, C)
		local fade = ramp(t, C + 0.12, T - 0.03)
		for i, pal in palms do
			local cf
			if overhead then
				local y = 10.5 - 9.6 * (emerge ^ 1.6)
				cf = palmDown(slotB + UP * (y + 0.3) - dirB * 2, dirB)
			elseif b == 1 then
				local yaw = -40 + 70 * ramp(t, Rl, C + 0.08)
				local face = turn(dirB, yaw)
				cf = palmUpright(slotB + face * (0.5 + 2.5 * emerge) + UP * palmBottom(s), face)
			elseif b == 2 then
				cf = palmUpright(slotB + dirB * (0.5 + 6 * emerge) + UP * palmBottom(s), dirB)
			else
				local sgn = if i == 1 then -1 else 1
				local yaw = sgn * 46 * ramp(t, C - 0.04, C + 0.1)
				local face = turn(dirB, yaw)
				cf = palmUpright(slotB + right(dirB) * sgn * (2.4 + 3 * emerge) + face * (1 + 2.5 * emerge) + UP * palmBottom(s), face)
			end
			posePalm(pal, cf, s * math.max(0.05, emerge), fade, 0.85 + 0.25 * emerge)
		end
		if column then
			local a = window(t, Rl, 0.04, C + 0.25, 0.2)
			place(column, CFrame.new(slotB), Vector3.new(4.5, 10.5, 4.5))
			vis(column, 1 - 0.6 * a)
		end
		-- the wave front at contact (drawn inside the beat's footprint)
		local w = ramp(t, C, C + 0.2)
		local wf = ramp(t, C + 0.15, T)
		if t < C then
			hide(wave)
		elseif b == 1 then
			local R = 6 + ((fp.radius or 21.6) * 0.95 - 6) * w
			place(wave, CFrame.lookAlong(cast.casterFloor + UP * 0.25, dirB), Vector3.new(1.66 * R, 1.6, 0.72 * R))
			vis(wave, 0.1 + 0.9 * wf)
		elseif b == 2 then
			local d = slotDist + ((fp.length or 42.5) - slotDist - 3) * w
			place(wave, CFrame.lookAlong(cast.casterFloor + dirB * d, dirB), Vector3.new((fp.width or 13.6) * 0.92, 4.2, 4.6))
			vis(wave, 0.15 + 0.85 * wf)
		elseif b == 3 then
			local R = 3 + ((fp.radius or 13.6) * 0.95 - 3) * w
			place(wave, CFrame.new(slotB + UP * 0.1), Vector3.new(R * 2, 0.5, R * 2))
			vis(wave, 0.2 + 0.8 * wf)
		else
			local R = 8 + ((fp.radius or 28.8) * 0.94 - 8) * w
			place(wave, CFrame.lookAlong(cast.casterFloor + UP * 0.25, dirB), Vector3.new(1.85 * R, 0.4, 0.79 * R))
			vis(wave, 0.15 + 0.85 * wf)
		end
		return true
	end)
end

-- E "Switchback spool": six doors 26 tall open down the lane while a spring of light coils at the caster; at release it
-- dives into the first door, is thrown out of the second (a 20-tall exit column), runs across the lane into the third,
-- out of the fourth, into the fifth and out of the sixth at the far end (the 24-tall final column, Launch). A cut seam
-- follows it down the lane; its zigzag runs stay as floor scars. The avatar (never hidden) rides its real 0.7 s Dash
-- under a ring smear; a pet caster is hidden while it is inside the doors.
function M.E(cast)
	local k = cast.k
	local W, Rl, C, T = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local mv = k.movement
	local mf = (mv and mv.finish) or (C - 0.05)
	local opens = {}
	for i = 1, 6 do
		opens[i] = W + 0.06 + 0.1 * (i - 1)
	end
	local ds = predictDoors(cast, opens)
	local pos = {}
	for i = 1, 6 do
		pos[i] = (ds[i] and ds[i].pos) or cast.casterFloor
	end
	local p2, p3, p4 = partAt(cast, 2), partAt(cast, 3), partAt(cast, 4)
	local m23, m45 = p2 + 0.1, p3 + 0.12
	-- the spool: a spring of light round the caster that compresses through the wind-up and snaps at release
	local coil = mesh(cast, "HelixCoil", { material = Enum.Material.Neon, color = TEAL, outline = false, transparency = 0.25 })
	local sigil = mesh(cast, "SigilRing", { material = Enum.Material.Neon, color = TEAL_HOT, outline = false, transparency = 0.3 })
	if sigil then
		pcall(function()
			sigil.h:Spin(3)
		end)
	end
	element(cast, function(t)
		if t > Rl + 0.25 then
			hide(coil)
			hide(sigil)
			return false
		end
		local root = rootOf(cast) or cast.casterFloor
		local base = floorAt(cast, root)
		local squeeze = ramp(t, W, Rl)
		local snap = ramp(t, Rl, Rl + 0.12)
		local h = (10 - 6.5 * squeeze) * (1 - snap) + 0.5
		place(coil, CFrame.new(base) * CFrame.Angles(0, t * (6 + 14 * squeeze), 0), Vector3.new(7 - 1.5 * squeeze + 6 * snap, h, 7 - 1.5 * squeeze + 6 * snap))
		vis(coil, 0.2 + 0.8 * snap)
		local r = 3 + 5 * ramp(t, W, W + 0.4)
		place(sigil, CFrame.new(base + UP * 0.15), Vector3.new(r * 2, 0.3, r * 2))
		vis(sigil, 0.3 + 0.7 * ramp(t, Rl, Rl + 0.25))
		return true
	end)
	-- transit streak: visible on the runs between doors, invisible inside them
	streak(cast, {
		{ t = Rl - 0.06, p = cast.casterFloor, show = true },
		{ t = Rl, p = pos[1], show = false },
		{ t = p2, p = pos[2], show = true },
		{ t = m23, p = pos[3], show = false },
		{ t = p3, p = pos[4], show = true },
		{ t = m45, p = pos[5], show = false },
		{ t = mf, p = pos[6], show = false },
	}, 1)
	if cast.casterKind == "avatar" then
		local d = cast.dir
		smear(cast, function()
			return rootOf(cast)
		end, function()
			return d
		end, Rl, mf, 1)
	end
	-- the cut seam down the lane (part 1, the L-L sweep) and the zigzag scars
	local lane = fpPart(cast, 1)
	local seam = newScar(cast, 1)
	local scarA, scarB = newScar(cast, 2), newScar(cast, 2)
	local laneLen = lane.length or 95
	local sweepDur = 0.6
	element(cast, function(t)
		if t > T + 0.05 then
			poseScar(seam, cast.casterFloor, cast.casterFloor, 1, 0, 1)
			poseScar(scarA, pos[2], pos[3], 1, 0, 1)
			poseScar(scarB, pos[4], pos[5], 1, 0, 1)
			return false
		end
		local tail = ramp(t, C + 0.3, T)
		local front = lin(t, Rl, Rl + sweepDur)
		local a = cast.casterFloor + cast.dir * 1
		poseScar(seam, a, cast.casterFloor + cast.dir * (laneLen - 1), 3.2, front, tail)
		poseScar(scarA, pos[2], pos[3], 4.5, lin(t, p2, m23), tail)
		poseScar(scarB, pos[4], pos[5], 4.5, lin(t, p3, m45), tail)
		return true
	end)
	-- exits: 20-tall columns at doors 2 and 4, the 24-tall final column at the far end
	exitColumn(cast, pos[2], 2, p2, 20, 1, 7.6)
	exitColumn(cast, pos[4], 2, p3, 20, 1, 7.6)
	exitColumn(cast, pos[6], 2, p4, 25, 1.3, 10)
	for i, ti in { [2] = p2, [4] = p3, [6] = p4, [1] = Rl, [3] = m23, [5] = m45 } do
		at(cast, ti, function()
			if ds[i] then
				flashDoor(ds[i], serverNow(), i % 2 == 0)
			end
		end)
	end
	at(cast, p4, function()
		log(cast, "finalExit")
		burst(cast, "Energy", "Starburst", { at = pos[6] + UP * 12, size = 26, color = CORE, lifetime = 0.4 })
		burst(cast, "Impact", "DustSkirt", { at = pos[6], size = 26, color = { dark = DEEP }, lifetime = 1.0 })
	end)
	at(cast, C + 0.35, function()
		if cast.q ~= "Reduced" then
			for i = 1, 6, 2 do
				burst(cast, "Energy", "EnergyMotes", { at = pos[i] + UP * 13, size = 16, color = HUE[(i % 2 == 1) and 1 or 2], lifetime = 1.2 })
			end
		end
	end)
end

-- F "Swap print": a teal door opens round the caster and an orange door under the pack. It trades places with the pack:
-- it arrives out of the orange door in a ring burst (part 1) that leaves its glowing hand print, and the pack falls out
-- of the teal door where it stood, in a second ring burst with a second print (part 2; the server carries them).
function M.F(cast)
	local k = cast.k
	local W, Rl, C, T = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local mv = k.movement
	local mf = (mv and mv.finish) or C
	local ds = predictDoors(cast, { W + 0.01, W + 0.07 })
	local home = cast.casterFloor
	local away = cast.moveTo or (ds[2] and ds[2].pos) or (home + cast.dir * 30)
	local p1, p2 = partAt(cast, 1), partAt(cast, 2)
	local r1 = (fpPart(cast, 1).radius or 16)
	local r2 = (fpPart(cast, 2).radius or 13.6)
	local sigil = mesh(cast, "SigilRing", { material = Enum.Material.Neon, color = TEAL_HOT, outline = false, transparency = 0.3 })
	if sigil then
		pcall(function()
			sigil.h:Spin(-4)
		end)
	end
	local swapLine = mesh(cast, "CutLine", { material = Enum.Material.Neon, color = CORE, outline = false, transparency = 0 })
	local swapGlow = mesh(cast, "CutLine", { material = Enum.Material.Neon, color = TEAL, outline = false, transparency = 0.2 })
	local function ringBurst(centre, hue, t0, radius, printScale, colH)
		local ring = mesh(cast, "RingTorus", { material = Enum.Material.Neon, color = HUE_HOT[hue], outline = false, transparency = 0.1 })
		local disc = mesh(cast, "ShockDisc", { material = Enum.Material.Neon, color = HUE[hue], outline = false, transparency = 0.15 })
		local print_ = newPalm(cast, hue)
		exitColumn(cast, centre, hue, t0, colH, 1.1, radius * 0.7)
		at(cast, t0, function()
			log(cast, "ringBurst")
			burst(cast, "Energy", "RingPulse", { at = centre + UP * 0.4, size = radius * 2, color = HUE[hue], lifetime = 0.5, flat = true })
			burst(cast, "Impact", "ShockRingGround", { at = centre, size = radius * 1.9, color = { emissive = HUE[hue], dark = HUE_DEEP[hue] }, lifetime = 0.6 })
		end)
		element(cast, function(t)
			if t > T + 0.05 then
				hide(ring)
				hide(disc)
				posePalm(print_, CFrame.identity, 0, 1)
				return false
			end
			if t < t0 then
				hide(ring)
				hide(disc)
				posePalm(print_, CFrame.identity, 0, 1)
				return true
			end
			local g = ramp(t, t0, t0 + 0.22)
			local f = ramp(t, t0 + 0.2, T)
			local R = 2 + (radius * 0.93 - 2) * g
			place(ring, CFrame.new(centre + UP * (0.6 + 1.5 * (1 - g))), Vector3.new(R * 2, 1.2, R * 2))
			vis(ring, 0.1 + 0.9 * f)
			place(disc, CFrame.new(centre + UP * 0.1), Vector3.new(R * 2, 0.5, R * 2))
			vis(disc, 0.15 + 0.85 * f)
			-- the print: a giant gecko hand pressed flat into the floor
			local pf = CFrame.fromMatrix(centre + UP * 0.2 - cast.dir * (printScale * 2), right(cast.dir), cast.dir, UP)
			posePalm(print_, pf, printScale * (0.7 + 0.3 * g), 0.15 + 0.85 * ramp(t, t0 + 0.35, T), 1.05)
			return true
		end)
	end
	ringBurst(away, 2, p1, r1, 2.1, 13)
	ringBurst(home, 1, p2, r2, 1.8, 12.5)
	if cast.casterKind == "avatar" then
		local d = cast.dir
		smear(cast, function()
			return rootOf(cast)
		end, function()
			return d
		end, Rl, mf, 1)
	end
	element(cast, function(t)
		if t > p2 + 0.4 then
			hide(sigil)
			hide(swapLine)
			hide(swapGlow)
			return false
		end
		local r = 3 + 5 * ramp(t, W, Rl)
		place(sigil, CFrame.new(home + UP * 0.15), Vector3.new(r * 2, 0.3, r * 2))
		vis(sigil, 0.3 + 0.7 * ramp(t, Rl, Rl + 0.3))
		-- the trade: a light line jumps between the two door mouths at release and back as the pack crosses
		local a = math.max(window(t, Rl - 0.02, 0.03, Rl + 0.2, 0.15), window(t, p1 - 0.01, 0.03, p2 + 0.15, 0.15))
		local ha, hb = home + UP * 7, away + UP * 7
		local cf, len = lineFrame(ha, hb)
		place(swapLine, cf, Vector3.new(len, 0.8, 0.8))
		vis(swapLine, 1 - a)
		place(swapGlow, cf, Vector3.new(len, 2.4, 2.4))
		vis(swapGlow, 1 - 0.8 * a)
		return true
	end)
	at(cast, Rl, function()
		if ds[1] then
			flashDoor(ds[1], serverNow(), false)
		end
	end)
	at(cast, p1, function()
		if ds[2] then
			flashDoor(ds[2], serverNow(), true)
		end
	end)
	at(cast, p2, function()
		if ds[1] then
			flashDoor(ds[1], serverNow(), true)
		end
	end)
end

-- R "Upside step": a door opens out of the floor round the caster and another 24 studs over the landing. The caster
-- steps into the floor door and comes down out of the sky door feet first, down a 24-tall transit column, while a giant
-- spectral gecko foot falls with it and stamps the landing (Launch), leaving its print.
function M.R(cast)
	local k = cast.k
	local W, Rl, C, T = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local mv = k.movement
	local ms = (mv and mv.start) or (Rl - 0.25)
	local mf = (mv and mv.finish) or C
	local drop = ms + (mf - ms) * 0.8
	local height = (mv and mv.height and mv.height > 4) and mv.height or 24
	local ds = predictDoors(cast, { W + 0.01, W + 0.08 })
	local landing = cast.moveTo or (cast.casterFloor + cast.dir * 30)
	local sky = landing + UP * height
	local radius = fpPart(cast, 1).radius or 22
	local outer = mesh(cast, "BeamCylinder", { material = Enum.Material.Neon, color = TEAL, outline = false, transparency = 0.4 })
	local inner = mesh(cast, "BeamCylinder", { material = Enum.Material.Neon, color = CORE, outline = false, transparency = 0.1 })
	local tunnel = mesh(cast, "ConeRings", { material = Enum.Material.Neon, color = ORANGE_HOT, outline = false, transparency = 0.35 })
	local foot = newPalm(cast, 1)
	local disc = mesh(cast, "ShockDisc", { material = Enum.Material.Neon, color = TEAL_HOT, outline = false, transparency = 0.15 })
	local ring = mesh(cast, "RingTorus", { material = Enum.Material.Neon, color = ORANGE, outline = false, transparency = 0.1 })
	if cast.casterKind == "avatar" then
		local d = cast.dir
		smear(cast, function()
			return rootOf(cast)
		end, function(t)
			if t < ms + (mf - ms) * 0.2 then
				return UP
			elseif t < drop then
				return d
			end
			return -UP
		end, ms, mf, 1)
	end
	at(cast, Rl, function()
		log(cast, "release")
		burst(cast, LIB, "PortalBurst", { at = cast.casterFloor, size = 24, color = { emissive = TEAL, dark = DEEP }, lifetime = 0.9 })
		burst(cast, "Energy", "RingPulse", { at = cast.casterFloor + UP * 0.5, size = 16, color = TEAL, lifetime = 0.45, flat = true })
		burst(cast, "Energy", "Starburst", { at = sky, size = 18, color = ORANGE_HOT, lifetime = 0.35 })
		burst(cast, "Impact", "ImpactFlash", { at = sky, size = 14, color = CORE, lifetime = 0.3 })
	end)
	at(cast, ms, function()
		log(cast, "stepIn")
		if ds[1] then
			flashDoor(ds[1], serverNow(), true)
		end
	end)
	at(cast, drop - 0.06, function()
		log(cast, "skyDoor")
		if ds[2] then
			flashDoor(ds[2], serverNow(), true)
		end
		burst(cast, "Energy", "MuzzleFlare", { at = sky - UP * 1, size = 16, color = ORANGE, lifetime = 0.35 })
	end)
	at(cast, C, function()
		log(cast, "stamp")
		burst(cast, "Impact", "ShockDome", { at = landing, size = 30, color = { emissive = TEAL, dark = DEEP }, lifetime = 0.7 })
		burst(cast, "Impact", "BrickBurst", { at = landing, size = 26, color = { emissive = TEAL, dark = DEEP }, lifetime = 0.9 })
		burst(cast, LIB, "PortalBurst", { at = landing, size = 32, color = { emissive = TEAL, dark = DEEP }, lifetime = 0.9 })
		burst(cast, "Energy", "Starburst", { at = landing + UP * 3, size = 22, color = CORE, lifetime = 0.35 })
	end)
	element(cast, function(t)
		if t > T + 0.05 then
			hide(outer)
			hide(inner)
			hide(tunnel)
			hide(disc)
			hide(ring)
			posePalm(foot, CFrame.identity, 0, 1)
			return false
		end
		-- the transit column grows down out of the sky door, holds through the stamp, then thins away
		local grow = ramp(t, Rl - 0.02, mf)
		local fade = ramp(t, C + 0.1, C + 0.55)
		if grow > 0.01 and fade < 0.99 then
			local len = height * grow
			local base = sky - UP * len
			place(outer, CFrame.new(base) * CFrame.Angles(0, t * 8, 0), Vector3.new(6 * (1 - 0.5 * fade), len, 6 * (1 - 0.5 * fade)))
			vis(outer, 0.68 + 0.32 * fade)
			place(inner, CFrame.new(base), Vector3.new(3.4, len, 3.4))
			vis(inner, 0.9 * fade)
			place(tunnel, axisFrame(sky, -UP), Vector3.new(11, len * 0.95, 11))
			vis(tunnel, 0.5 + 0.5 * fade)
		else
			hide(outer)
			hide(inner)
			hide(tunnel)
		end
		-- the giant foot: falls feet first out of the sky door, presses flat as the print
		local fs = 2.3
		if t >= Rl - 0.02 then
			local fall = ramp(t, Rl - 0.02, C) ^ 1.5
			local y = (height - 2) * (1 - fall) + 0.25
			local cf = palmDown(landing + UP * y - cast.dir * fs * 2, cast.dir)
			posePalm(foot, cf, fs * (0.6 + 0.4 * ramp(t, Rl - 0.02, Rl + 0.12)), 0.05 + 0.9 * ramp(t, C + 0.3, T), 1)
		else
			posePalm(foot, CFrame.identity, 0, 1)
		end
		if t >= C then
			local g = ramp(t, C, C + 0.22)
			local f = ramp(t, C + 0.2, T)
			local R = 3 + (radius * 0.94 - 3) * g
			place(disc, CFrame.new(landing + UP * 0.1), Vector3.new(R * 2, 0.5, R * 2))
			vis(disc, 0.15 + 0.85 * f)
			place(ring, CFrame.new(landing + UP * (0.8 + 2 * (1 - g))), Vector3.new(R * 1.8, 1.2, R * 1.8))
			vis(ring, 0.1 + 0.9 * f)
		else
			hide(disc)
			hide(ring)
		end
		return true
	end)
end

-- Q "Four-corner transit": four doors 20 tall open at the field's corners and a fifth, 50 across, opens overhead,
-- tilted toward the caster. The gecko runs a star between the corners, a dozen crossings in a second, every pass a cut;
-- it skids to a stop outside the field and looks up. A studs-up brick the size of a house falls through the sky door
-- down a 44-tall transit tube and crashes into a 30-radius crater.
function M.Q(cast)
	local k = cast.k
	local W, Rl, T = k.windupAt, k.releaseAt, k.tailUntil
	local full = cast.q ~= "Reduced"
	local kit = kitData()
	local fieldDist = (kit and kit.qField) or 40
	local corners = (kit and kit.qCorners) or {}
	local star = (kit and kit.qStar) or {}
	local centre = floorAt(cast, cast.casterFloor + cast.dir * fieldDist)
	local function cornerPos(i)
		local c = corners[i] or { 0, 0 }
		return floorAt(cast, centre + cast.dir * c[1] + right(cast.dir) * c[2])
	end
	-- pair order {4,2},{3,1}: predicted doors 1..4 are corners 4, 2, 3, 1
	local ds = predictDoors(cast, { W + 0.1, W + 0.25, W + 0.4, W + 0.55 })
	local byCorner = { [4] = ds[1], [2] = ds[2], [3] = ds[3], [1] = ds[4] }
	-- the two near corners (3 and 4, nearer the camera) stand 27 tall with thick rims and frame the screen edges
	for _, i in { 3, 4 } do
		local door = byCorner[i]
		if door then
			door.w, door.h = 18, 27
			door.pv.thick = 1.9
		end
	end
	for _, i in { 1, 2 } do
		if byCorner[i] then
			byCorner[i].pv.thick = 1.4
		end
	end
	local nCuts = #star
	local meteorAt = partAt(cast, nCuts + 1)
	local runEnd = partAt(cast, nCuts) + 0.083
	local skidEnd = runEnd + 0.2
	local fallStart = meteorAt - 0.62
	-- the sky door
	local SKY_H = 32
	local skyC = centre + UP * SKY_H
	local n = (-UP * math.cos(rad(35)) - cast.dir * math.sin(rad(35))).Unit
	local rx = right(cast.dir)
	local skyFrame = CFrame.fromMatrix(skyC, rx, n, rx:Cross(n))
	local sky = newPortal(cast, 1)
	local skyRim2 = mesh(cast, "RingTorus", { material = Enum.Material.Neon, color = ORANGE, outline = true, outlineColor = DEEP_EMBER, transparency = 0 })
	local spiral = mesh(cast, "SpiralDisc", { material = Enum.Material.Neon, color = TEAL, outline = false, transparency = 0.55 })
	if spiral then
		pcall(function()
			spiral.h:Spin(-2.5)
		end)
	end
	local skyOpen, skyClose = W + 0.45, meteorAt + 0.5
	at(cast, skyOpen + 0.3, function()
		log(cast, "skyDoor")
		burst(cast, LIB, "RiftSwirl", { at = skyC - n * 0.5, size = 50, color = { emissive = TEAL, dark = DEEP }, loopFor = math.max(0.5, skyClose - (skyOpen + 0.3)) })
		if full then
			burst(cast, LIB, "RiftSwirl", { at = skyC - n * 1.0, size = 40, color = { emissive = ORANGE, dark = DEEP_EMBER }, loopFor = math.max(0.5, skyClose - (skyOpen + 0.3)) })
		end
	end)
	element(cast, function(t)
		if t > skyClose + 0.45 then
			posePortal(sky, skyFrame, 1, 1, 0, 0, 1)
			hide(skyRim2)
			hide(spiral)
			return false
		end
		local open = outBack(lin(t, skyOpen, skyOpen + 0.55)) * (1 - smooth(lin(t, skyClose, skyClose + 0.4)))
		local glow = math.max(window(t, fallStart - 0.2, 0.1, fallStart + 0.4, 0.3), 0.15 + 0.1 * math.sin(t * 6))
		posePortal(sky, skyFrame, 50, 50, open, glow, 0, true)
		if open > 0.02 then
			place(skyRim2, skyFrame, Vector3.new(55 * open, 3.6, 55 * open))
			vis(skyRim2, 0)
			place(spiral, skyFrame * CFrame.new(0, -0.3, 0), Vector3.new(44 * open, 0.6, 44 * open))
			vis(spiral, 0.45 - 0.25 * glow)
		else
			hide(skyRim2)
			hide(spiral)
		end
		return true
	end)
	-- the run: from the caster into corner 4, the star, then out to a skid beside the caster
	local path = { { t = Rl - 0.04, p = cast.casterFloor, show = true }, { t = partAt(cast, 1), p = cornerPos(star[1] and star[1][1] or 4), show = true } }
	for i = 1, nCuts do
		local s = star[i]
		path[#path].show = true
		table.insert(path, { t = partAt(cast, i) + 0.083, p = cornerPos(s[2]), show = true })
	end
	table.insert(path, { t = skidEnd, p = cast.casterFloor + cast.dir * 3 + right(cast.dir) * 3, show = false })
	streak(cast, path, 1, 2.8)
	-- each crossing: a floor scar the width of its lane, a standing slash and a flash at the corner it leaves
	for i = 1, nCuts do
		local fp = fpPart(cast, i)
		local ti = partAt(cast, i)
		local a = fp.origin or cornerPos(1)
		local d = unitFlat(fp.direction or cast.dir)
		local len = fp.length or 45
		local width = fp.width or 13.6
		local sc = newScar(cast, if i % 2 == 0 then 2 else 1)
		local slash = mesh(cast, "CutLine", { material = Enum.Material.Neon, color = if i % 2 == 0 then ORANGE_HOT else TEAL_HOT, outline = false, transparency = 0 })
		local blade = paneItem(cast, if i % 2 == 0 then ORANGE else TEAL, false) -- the cut's standing light sheet, 6 tall
		if blade and blade.p then
			blade.p.Color = if i % 2 == 0 then ORANGE else TEAL
		end
		local s0, s1 = floorAt(cast, a + d * 1), floorAt(cast, a + d * (len - 1))
		at(cast, ti, function()
			log(cast, "cut")
			local from = star[i] and byCorner[star[i][1]]
			if from then
				flashDoor(from, serverNow(), false)
			end
			if full then
				burst(cast, "Energy", "SparkShower", { at = s0 + UP * 3, size = 10, color = CORE, lifetime = 0.5 })
			end
		end)
		element(cast, function(t)
			if t > ti + 0.9 then
				poseScar(sc, s0, s1, 1, 0, 1)
				hide(slash)
				hide(blade)
				return false
			end
			local g = lin(t, ti, ti + 0.083)
			local f = ramp(t, ti + 0.25, ti + 0.9)
			poseScar(sc, s0, s1, width * 0.7, g, f)
			if g > 0 then
				local e = s0:Lerp(s1, g)
				local cf, l = lineFrame(s0 + UP * 3.2, e + UP * 3.2)
				place(slash, cf, Vector3.new(math.max(1, l), 1.1, 1.1))
				vis(slash, ramp(t, ti + 0.1, ti + 0.5))
				local mid = (s0 + e) / 2
				placeBox(blade, CFrame.lookAlong(mid + UP * 3.2, d), Vector3.new(0.25, 6.4 * (1 - 0.5 * f), math.max(1, l)))
				vis(blade, 0.5 + 0.5 * ramp(t, ti + 0.12, ti + 0.7))
			else
				hide(slash)
				hide(blade)
			end
			return true
		end)
	end
	at(cast, runEnd, function()
		log(cast, "skid")
		burst(cast, "Impact", "SkidDust", { at = cast.casterFloor + cast.dir * 3, size = 14, color = { dark = DEEP }, lifetime = 0.6, direction = -cast.dir })
		local root = rootOf(cast)
		if root then
			burst(cast, "Impact", "ImpactFlash", { at = root, size = 10, color = TEAL_HOT, lifetime = 0.25 })
		end
	end)
	if cast.casterKind == "avatar" then
		-- the avatar never leaves (no server move): a portal flash as the run leaves it (flipbooks only; a ring smear on a
		-- standing caster would lie outside the field as floor art)
		at(cast, Rl, function()
			local root = rootOf(cast)
			if root then
				burst(cast, "Impact", "ImpactFlash", { at = root, size = 12, color = TEAL_HOT, lifetime = 0.3 })
				burst(cast, "Energy", "RingPulse", { at = root, size = 10, color = TEAL, lifetime = 0.4 })
			end
		end)
	end
	-- the transit tube and the house
	local tubeO = mesh(cast, "BeamCylinder", { material = Enum.Material.ForceField, color = DEEP:Lerp(TEAL, 0.45), outline = false, transparency = 0.5 })
	local tubeI = mesh(cast, "BeamCylinder", { material = Enum.Material.Neon, color = TEAL, outline = false, transparency = 0.35 })
	local tubeRings = mesh(cast, "ConeRings", { material = Enum.Material.Neon, color = ORANGE_HOT, outline = false, transparency = 0.3 })
	local brick = mesh(cast, "Brick2x4", { material = Enum.Material.SmoothPlastic, color = ORANGE:Lerp(DEEP_EMBER, 0.22), outline = true, outlineColor = DEEP_EMBER, transparency = 0 })
	local brickTop = mesh(cast, "BrickStudSlab", { material = Enum.Material.SmoothPlastic, color = TEAL:Lerp(DEEP, 0.15), outline = true, outlineColor = DEEP, transparency = 0 })
	local brickBelly = paneItem(cast, DEEP_EMBER, true) -- the dark underside: a lit SmoothPlastic kit plate (G05)
	local crater = mesh(cast, "CraterRim", { material = Enum.Material.SmoothPlastic, color = DEEP:Lerp(TEAL, 0.25), outline = true, transparency = 0 })
	local shockA = mesh(cast, "ShockDisc", { material = Enum.Material.Neon, color = CORE, outline = false, transparency = 0.05 })
	local shockB = mesh(cast, "ShockDisc", { material = Enum.Material.Neon, color = ORANGE, outline = false, transparency = 0.2 })
	local bubble = mesh(cast, "DomeSmooth", { material = Enum.Material.ForceField, color = DEEP:Lerp(TEAL, 0.35), outline = false, transparency = 0.45 })
	local dome = mesh(cast, "DomeScallop", { material = Enum.Material.ForceField, color = DEEP, outline = false, transparency = 0.25 })
	local domeRim = mesh(cast, "RingWall", { material = Enum.Material.Neon, color = TEAL, outline = false, transparency = 0.35 })
	local dustWall = mesh(cast, "RingWall", { material = Enum.Material.ForceField, color = DEEP, outline = false, transparency = 0.2 })
	local BRICK = Vector3.new(26, 17, 46) -- a house: 26 x 46 studs, studs up
	at(cast, fallStart, function()
		log(cast, "house")
		burst(cast, "Energy", "MuzzleFlare", { at = skyC, size = 22, color = TEAL, lifetime = 0.35 })
	end)
	at(cast, meteorAt, function()
		log(cast, "crash")
		burst(cast, LIB, "HouseImpact", { at = centre, size = 72, color = { emissive = TEAL, dark = DEEP }, lifetime = 1.2 })
		if full then
			burst(cast, LIB, "HouseImpact", { at = centre + cast.dir * 2, size = 48, color = { emissive = ORANGE, dark = DEEP_EMBER }, lifetime = 1.0, passes = { "emissive" } })
		end
		burst(cast, "Impact", "BrickBurst", { at = centre, size = 34, color = { emissive = ORANGE, dark = DEEP }, lifetime = 1.0 })
		burst(cast, "Impact", "CraterRim", { at = centre, size = 56, color = { emissive = TEAL, dark = DEEP }, lifetime = 1.4 })
		burst(cast, "Impact", "DustSkirt", { at = centre, size = 52, color = { dark = DEEP }, lifetime = 1.2 })
	end)
	at(cast, meteorAt + 0.5, function()
		burst(cast, "Impact", "SmokeLinger", { at = centre, size = 40, color = { dark = DEEP }, lifetime = math.max(0.8, T - meteorAt - 0.5) })
	end)
	element(cast, function(t)
		if t > T + 0.05 then
			hide(tubeO)
			hide(tubeI)
			hide(tubeRings)
			hide(brick)
			hide(brickTop)
			hide(brickBelly)
			hide(crater)
			hide(shockA)
			hide(shockB)
			hide(dome)
			hide(domeRim)
			hide(bubble)
			hide(dustWall)
			return false
		end
		-- tube: from the floor to the sky door, from the house's first frame to just after the crash
		local tw = window(t, fallStart - 0.15, 0.15, meteorAt + 0.45, 0.35)
		if tw > 0.01 then
			place(tubeO, CFrame.new(centre) * CFrame.Angles(0, t * 4, 0), Vector3.new(26, SKY_H, 26))
			vis(tubeO, 1 - 0.45 * tw)
			place(tubeI, CFrame.new(centre), Vector3.new(6, SKY_H, 6))
			vis(tubeI, 1 - 0.8 * tw)
			place(tubeRings, axisFrame(skyC, -UP), Vector3.new(32, SKY_H * 0.95, 32))
			vis(tubeRings, 1 - 0.7 * tw)
		else
			hide(tubeO)
			hide(tubeI)
			hide(tubeRings)
		end
		-- the house: appears in the sky door, falls (ease-in), crashes, settles into the crater, then sinks away
		if t >= fallStart - 0.05 then
			local fall = lin(t, fallStart, meteorAt) ^ 2
			local restY = BRICK.Y * 0.5 - 1.4 * ramp(t, meteorAt, meteorAt + 0.3)
			local y = (SKY_H - 2) + (restY - (SKY_H - 2)) * fall
			local sink = ramp(t, T - 0.6, T)
			local tilt = 4 * ramp(t, meteorAt, meteorAt + 0.3)
			local spin = 25 * (1 - fall)
			local cf = CFrame.lookAlong(centre + UP * (y - sink * 6), turn(cast.dir, spin)) * CFrame.Angles(rad(tilt), 0, rad(tilt * 0.6))
			place(brick, cf, BRICK)
			local bv = 0.2 * sink + 0.8 * ramp(t, T - 0.25, T)
			vis(brick, bv)
			-- teal studs over the middle third (orange studs at both ends) and a dark underside
			place(brickTop, cf * CFrame.new(0, BRICK.Y * 0.5 - 0.6, 0), Vector3.new(BRICK.X * 0.98, 2.2, BRICK.Z * 0.36))
			vis(brickTop, bv)
			placeBox(brickBelly, cf * CFrame.new(0, -BRICK.Y * 0.5 + 0.9, 0), Vector3.new(BRICK.X * 1.01, 1.9, BRICK.Z * 1.01))
			vis(brickBelly, bv)
		else
			hide(brick)
			hide(brickTop)
			hide(brickBelly)
		end
		if t >= meteorAt then
			local g = ramp(t, meteorAt, meteorAt + 0.28)
			local f = ramp(t, meteorAt + 0.35, T)
			place(crater, CFrame.new(centre + UP * (-1.2 + 1.2 * g)), Vector3.new(54, 12 * g + 0.5, 54))
			vis(crater, ramp(t, T - 0.4, T))
			local Ra = 4 + 25 * g
			place(shockA, CFrame.new(centre + UP * 0.15), Vector3.new(Ra * 2, 0.6, Ra * 2))
			vis(shockA, 0.1 + 0.9 * f)
			local gb = ramp(t, meteorAt + 0.12, meteorAt + 0.42)
			local Rb = 4 + 24 * gb
			place(shockB, CFrame.new(centre + UP * 0.2), Vector3.new(Rb * 2, 0.5, Rb * 2))
			vis(shockB, if gb <= 0 then 1 else 0.2 + 0.8 * ramp(t, meteorAt + 0.45, T))
			-- the dust dome: bursts up to 26 radius and 16 tall, then sags and thins through the tail
			local dg = outBack(lin(t, meteorAt, meteorAt + 0.3))
			local dr = 6 + 20 * dg
			local dh = (5 + 11 * dg) * (1 - 0.4 * ramp(t, meteorAt + 0.6, T))
			place(dome, CFrame.new(centre) * CFrame.Angles(0, t * 0.6, 0), Vector3.new(dr * 2, dh, dr * 2))
			vis(dome, 0.35 + 0.65 * ramp(t, meteorAt + 0.7, T - 0.2))
			place(domeRim, CFrame.new(centre) * CFrame.Angles(0, -t * 1.2, 0), Vector3.new(dr * 2.1, 5 * dg + 0.5, dr * 2.1))
			-- the shock bubble: a translucent energy dome thrown out to the crater edge, 28 tall, gone within a second
			local bg = 1 - (1 - lin(t, meteorAt, meteorAt + 0.32)) ^ 2.5
			local br = 5 + 24 * bg
			place(bubble, CFrame.new(centre), Vector3.new(br * 2, 4 + 24 * bg, br * 2))
			vis(bubble, 0.4 + 0.6 * ramp(t, meteorAt + 0.6, meteorAt + 1.6))
			vis(domeRim, 0.25 + 0.75 * ramp(t, meteorAt + 0.3, meteorAt + 1.0))
			-- the crater's dust wall: palette dark, 11 tall round the rim, sagging through the tail
			local wg = 1 - (1 - lin(t, meteorAt, meteorAt + 0.25)) ^ 2
			local wr = 10 + 18 * wg
			place(dustWall, CFrame.new(centre) * CFrame.Angles(0, t * 0.8, 0), Vector3.new(wr * 2, (2 + 9 * wg) * (1 - 0.5 * ramp(t, meteorAt + 0.8, T)), wr * 2))
			vis(dustWall, 0.2 + 0.8 * ramp(t, meteorAt + 0.9, T - 0.1))
		else
			hide(dome)
			hide(domeRim)
			hide(bubble)
			hide(dustWall)
			hide(crater)
			hide(shockA)
			hide(shockB)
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
	freeOwner(cast)
	-- Predicted doors the server never planted (another zone, a canceled cast) close shortly after the cast.
	for _, door in cast.predicted or {} do
		if door.pending then
			door.expiresAt = math.min(door.expiresAt, doorClock(door) + 0.3)
		end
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
	cast.floorY = (fp.origin and fp.origin.Y) or (fp.parts and fp.parts[1] and fp.parts[1].origin and fp.parts[1].origin.Y) or (origin.Y - 3)
	local aim = typeof(payload.aim) == "Vector3" and payload.aim or nil
	local mv = k.movement
	cast.moveTo = mv and typeof(mv.to) == "Vector3" and mv.to or nil
	local fallback = unitFlat((aim or (origin - Vector3.zAxis)) - origin)
	local slot = cast.slot
	local dir, floor
	if slot == "E" and fp.parts and fp.parts[1] then
		dir, floor = fp.parts[1].direction, fp.parts[1].origin
	elseif slot == "F" and fp.parts and fp.parts[2] then
		floor = fp.parts[2].origin
		dir = if cast.moveTo then unitFlat(cast.moveTo - floor, fallback) else fallback
	elseif slot == "R" then
		floor = Vector3.new(origin.X, cast.floorY, origin.Z)
		dir = if cast.moveTo then unitFlat(cast.moveTo - floor, fallback) else fallback
	elseif slot == "Q" and fp.parts and fp.parts[#fp.parts] then
		local last = fp.parts[#fp.parts]
		dir = last.direction
		local kit = kitData()
		floor = last.origin - unitFlat(dir) * ((kit and kit.qField) or 40)
	elseif slot == "M1" then
		local b = k.beat or 1
		dir = fp.direction or fallback
		if b == 1 then
			dir = turn(unitFlat(dir), 15) -- beat 1's fan is turned 15 deg left of the aim
		end
		floor = if fp.kind == "disc" then Vector3.new(origin.X, cast.floorY, origin.Z) else fp.origin
	end
	cast.dir = unitFlat(dir or fallback, fallback)
	cast.casterFloor = floor or Vector3.new(origin.X, cast.floorY, origin.Z)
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
	local script_ = M[cast.slot]
	if script_ then
		local ok, err = pcall(script_, cast)
		if not ok then
			warn("[S07] " .. tostring(cast.slot) .. ": " .. tostring(err))
		end
	end
	table.sort(cast.events, function(a, b)
		return a.at < b.at
	end)
end

-- Ground Mark CastVerbs: door plantings (apply, with `door`) adopt the cast's predicted doors or draw new ones;
-- relays (a ground-less detonate target with relay = true) flash both doors and jump a light line between them.
local function onMark(payload)
	local cast = casts[payload.castId]
	local now = serverNow()
	local order = 0
	for _, target in payload.targets or {} do
		if target.enemyId == nil and target.door and target.phase == "apply" and target.ground then
			order += 1
			local door = doors[target.door]
			if not door then
				local pred = cast and cast.predicted and cast.predicted[order]
				if pred and pred.pending then
					doors[pred.pending] = nil
					pred.pending = nil
					door = pred
				else
					local aim = if cast then cast.dir else -Vector3.zAxis
					door = newDoor({ hue = target.hue, stand = target.stand, lift = target.lift }, target.from, aim, cast and cast.slot or "F", cast and cast.q or "Full", now, cast)
				end
			end
			if typeof(target.from) == "Vector3" then
				door.pos = target.from
				door.floorY = target.from.Y
			end
			door.hue = target.hue or door.hue
			door.id = target.door
			-- the server's lifetime, counted from the planting, on the door's own clock
			door.expiresAt = doorClock(door) + (target.duration or 5) - math.max(0, now - (payload.at or now))
			doors[target.door] = door
		elseif target.enemyId == nil and target.relay == true then
			relayFx(cast, doors[target.door], doors[target.exit], target.carried)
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
					warn("[S07] event: " .. tostring(err))
				end
			end
			for i = #cast.elements, 1, -1 do
				local ok, alive = pcall(cast.elements[i], t)
				if not ok then
					warn("[S07] element: " .. tostring(alive))
					table.remove(cast.elements, i)
				elseif not alive then
					table.remove(cast.elements, i)
				end
			end
			law11(cast)
			-- End on the cast clock (batch 1, G19): a Director hold pauses it, so held frames keep every layer.
			if t > cast.k.tailUntil + 0.15 then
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
	if kind == "CastVerb" and payload.verb == "Mark" then
		local ok, err = pcall(onMark, payload)
		if not ok then
			warn("[S07] mark: " .. tostring(err))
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

local MESHES = { "RingTorus", "DiscRipple", "PillarColumn", "ShockDisc", "CutLine", "ConeRings", "HelixCoil", "SigilRing", "CrescentThick", "CrescentNested", "WaveFront", "BeamCylinder", "SpiralDisc", "Brick2x4", "CraterRim", "DomeScallop", "RingWall", "DomeSmooth" }

local started = false
function Species.Start()
	if started then
		return
	end
	started = true
	local net = ReplicatedStorage:WaitForChild("EchowingNet")
	local remote = net:WaitForChild("CastFX")
	remote.OnClientEvent:Connect(onEvent)
	-- The pet performance (and its hiding inside a portal) is written just before render, after PetController's pose.
	RunService:BindToRenderStep("SwitchstepCastPose", Enum.RenderPriority.Character.Value + 2, function()
		if next(casts) then
			performPets()
		end
	end)
	RunService.Heartbeat:Connect(function()
		if next(casts) or next(doors) then
			updateCamera()
		end
		if next(casts) then
			step()
		end
		if next(doors) then
			stepDoors(serverNow())
		end
	end)
	-- Preload once at start (v236 warms sheets requested while the switch is off when it turns on).
	task.spawn(function()
		if enabled() then
			pcall(Pool.Prewarm, MESHES, 2)
		end
	end)
	pcall(Flip.Preload, {
		{ LIB, "PortalBurst" }, { LIB, "RiftSwirl" }, { LIB, "HouseImpact" },
		{ "Energy", "MuzzleFlare" }, { "Energy", "EnergyImpact" }, { "Energy", "Starburst" }, { "Energy", "SpeedCone" },
		{ "Energy", "SparkShower" }, { "Energy", "RingPulse" }, { "Energy", "EnergyMotes" },
		{ "Impact", "ImpactFlash" }, { "Impact", "ShockRingGround" }, { "Impact", "ShockDome" }, { "Impact", "BrickBurst" },
		{ "Impact", "DustSkirt" }, { "Impact", "SkidDust" }, { "Impact", "CraterRim" }, { "Impact", "SmokeLinger" },
	})
end

-- Studio probes.
function Species.Debug()
	local out = { stats = table.clone(stats), casts = {}, doors = {} }
	for id, cast in casts do
		table.insert(out.casts, { id = id, slot = cast.slot, beat = cast.k.beat, kind = cast.casterKind, events = #cast.events, elements = #cast.elements, handles = #cast.handles, own = cast.ownCount, quality = cast.q })
	end
	for id, door in doors do
		table.insert(out.doors, { id = tostring(id), hue = door.hue, stand = door.stand, pos = door.pos, ttl = door.expiresAt - doorClock(door), pending = door.pending ~= nil })
	end
	return out
end

function Species.LayerLog()
	return layerLog
end

-- Re-pose cost: one pet re-posed `n` times with the Q call pose (the gate reads Stats; this is the S50-style Bench).
function Species.Bench(n)
	local model = localPlayer and companion(localPlayer.UserId, KIT_ID)
	local rig = model and rigFor(model)
	if not rig then
		return { error = "no S07 companion" }
	end
	local fake = { k = { windupAt = 0, releaseAt = 1.2, contactAt = 1.25, tailUntil = 4.65 }, slot = "Q" }
	local keys = performance(fake)
	local deltas = blendKeys(keys, 0.9)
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
local studioOwner = IS_STUDIO and localPlayer and localPlayer:FindFirstChild("S07StudioBridge")
if not studioOwner then
	Species.Start()
	if IS_STUDIO and localPlayer then
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "S07StudioBridge"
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
