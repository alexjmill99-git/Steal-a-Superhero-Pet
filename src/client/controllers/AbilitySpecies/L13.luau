--!nonstrict
-- L13 Silverglass species layers for the pet ability overhaul (Phase 4 batch 3, claude-ability-l13-1201).
--
-- Kit: Shared.Pets.AbilityKits.L13 (roster-2 "L13 Silverglass": mirror magic, Tier 4, Heavy). This module draws what
-- is specific to the species on top of the Cast Director's shared spectacle stack: the floating mirrors of the hook
-- (opaque mirrored slabs with lit edges, built here, one registry per client keyed by the server's planted-object
-- ids), the reflected owls inside them, the hero meshes (VfxMeshPool), the Niagara layers (AbilityFlipbookPlayer:
-- shared Energy/Impact bakes plus the species bakes in Shared.Vfx.L13SilverglassNiagara) and the cast performance of
-- the AtlasPetRig owl. The avatar's body belongs to the universal cast clip (AvatarCastAnimator); L13 only carries a
-- hand mirror in that clip's casting hand.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "L13". It listens to EchowingNet.CastFX itself (as S50 does); the Cast
-- Director loads it from controllers/AbilitySpecies.
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at, tailUntil) on
-- CastDirector.Clock(castId), so hit-stop pauses these layers with the rest of the cast. Casts end on the cast clock
-- only (batch 1 G19). Planted mirrors live on the frozen-aware server clock for their 8 s.
-- Hook (server op `mirror`): planted mirrors arrive as ground Mark applies (echo = id); reflections arrive as Mark
-- strike targets carrying the reflected footprint, and are predicted at acceptance from abilityKit.hook.mirror.reflect
-- so each one is drawn from its mirror on the part's own clock, where the server placed it (law 10).
-- Ownership in motion: the hand mirror follows the avatar's Hand socket and the eye glints the pet's CastOrigin
-- sockets every frame; mirrors, beams, shards and cages are planted at their server positions.
-- Performance: keyed by anatomical channel (CHANNELS maps each to the atlas owl's groups), re-posed at
-- RenderPriority.Character + 2 after PetController's BulkMoveTo, only while an L13 cast is active.
--
-- Studio entry: L13.Debug(), L13.WaitFreeze(slot, field, offset, kind), L13.FreezeAt, L13.Thaw, L13.LayerLog,
-- L13.Bench(n, frames), L13.Mirrors(), through the L13StudioBridge BindableFunction on the local player.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")

local L13 = {}

local KIT_ID = "L13"
local LIB = "Silverglass" -- species Niagara library (L13SilverglassNiagara, registered below)
local player = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local UP = Vector3.yAxis
local rad = math.rad
local PARK = CFrame.new(0, -4096, 0)
-- owl-double skins (skinned MeshParts) are drawn opaque or hidden, never see-through: a see-through skinned owl costs ~4 ms
-- crowd p95 (l13mesh 12 Dec, ab3); opaque or hidden costs nothing. Hysteresis: hide past OWL_HIDE, show again under OWL_SHOW.
local OWL_SHOW, OWL_HIDE = 0.4, 0.6
local owlSkin = setmetatable({}, { __mode = "k" })

local function optional(parent, name)
	local module = parent and parent:FindFirstChild(name)
	if not module or not module:IsA("ModuleScript") then
		return nil
	end
	local ok, result = pcall(require, module)
	return if ok then result else nil
end

local controllers = script.Parent and script.Parent.Parent
if not (controllers and controllers:FindFirstChild("CastDirector")) and player then
	-- A Studio hot-reload copy lives outside the controllers folder; find the live one.
	local scripts = player:FindFirstChild("PlayerScripts")
	local client = scripts and scripts:FindFirstChild("Client")
	controllers = client and client:FindFirstChild("controllers") or controllers
end
local Director = optional(controllers, "CastDirector")
local Pool = optional(controllers, "VfxMeshPool")
local Flip = optional(controllers, "AbilityFlipbookPlayer")
local Ground = optional(controllers, "GroundReaction")
local Rig = optional(controllers, "AbilityRigDouble") -- legacy-29 p4: the reflected owls are copies of the live companion
local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local Vfx = SharedFolder:FindFirstChild("Vfx")
-- Species Niagara library (generated L13SilverglassNiagara, a flat effect table), injected here as AbilityLibrary.Silverglass.
local Species = nil
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("L13SilverglassNiagara")
	if libModule and mine then
		local ok, lib = pcall(require, libModule)
		local ok2, entries = pcall(require, mine)
		if ok and ok2 and type(lib) == "table" and type(entries) == "table" and next(entries) ~= nil then
			lib.Silverglass = lib.Silverglass or entries
			Species = entries
		end
	end
end

-- ── Palette (kit) ────────────────────────────────────────────────────────────────────────────────
local CORE = Color3.fromRGB(240, 246, 255) -- white-hot glass edge
local COBALT = Color3.fromRGB(112, 150, 236) -- cold blue facets
local ICE = Color3.fromRGB(176, 200, 250) -- pale cobalt for glows
local DARK = Color3.fromRGB(22, 26, 44) -- black glass
local SILVER = Color3.fromRGB(196, 206, 222) -- mirror silver
local GLASS = Color3.fromRGB(146, 172, 236) -- the mirror face: cold-blue silver (opaque, lit by Reflectance)
local GLASS_PANE = GLASS:Lerp(Color3.new(1, 1, 1), 0.3) -- G09: the same face as a lit GlassPane
local DEEP = Color3.fromRGB(34, 44, 92) -- deep cobalt haze behind glowing heroes (law 5)
local TINT = { emissive = COBALT, core = CORE, dark = DARK }
local TINT_SILVER = { emissive = SILVER, core = CORE, dark = DARK }

local casts = {} -- castId -> state
local mirrors = {} -- key -> planted mirror (server id once bound, else "<castId>#<n>")
local stats = { accepted = 0, ignored = 0, frames = 0, errors = 0, lastError = nil, meshDenied = 0, recent = {}, mirrors = 0, bound = 0, reflections = 0, law11Faded = 0 }
local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end
local started = false

-- ── Audio envelope hooks (no sounds yet; L13\deliver\audio-cues.md lists the cues) ──────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function L13.SetAudioHook(fn)
	audioHook = if type(fn) == "function" then fn else nil
end

-- ── Small helpers ────────────────────────────────────────────────────────────────────────────────
local function enabled()
	return true
end

local function serverNow()
	return Workspace:GetServerTimeNow()
end

local function clockOf(castId)
	if Director and Director.Clock then
		local ok, value = pcall(Director.Clock, castId)
		if ok and type(value) == "number" then
			return value
		end
	end
	return serverNow()
end

-- Frozen-aware server time for the planted mirrors (a Studio review hold stops them too).
local function worldNow()
	return clockOf("__l13world")
end

local function clamp01(x)
	return if x < 0 then 0 elseif x > 1 then 1 else x
end

local function smooth(x)
	x = clamp01(x)
	return x * x * (3 - 2 * x)
end

local function easeOut(x, p)
	return 1 - (1 - clamp01(x)) ^ (p or 2.5)
end

local function easeIn(x, p)
	return clamp01(x) ^ (p or 2)
end

local function window(t, a, b)
	return clamp01((t - a) / math.max(1e-3, b - a))
end

local function envelope(t, a, b, fin, fout)
	if t < a or t > b then
		return 0
	end
	return math.min(clamp01((t - a) / math.max(1e-3, fin)), clamp01((b - t) / math.max(1e-3, fout)))
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function unitFlat(v, fallback)
	local f = flat(v)
	if f.Magnitude > 1e-3 then
		return f.Unit
	end
	return fallback or -Vector3.zAxis
end

local function rightOf(direction)
	return Vector3.new(-direction.Z, 0, direction.X)
end

local function rot(p, y, r)
	return CFrame.Angles(rad(p or 0), rad(y or 0), rad(r or 0))
end

local function hash(n)
	return (math.sin(n * 12.9898 + 78.233) * 43758.5453) % 1
end

local function turnFlat(direction, degrees)
	local a = rad(degrees)
	return (direction * math.cos(a) + rightOf(direction) * math.sin(a)).Unit
end

local function qualityOf(st)
	if Director and Director.Quality then
		local ok, q = pcall(Director.Quality, st.castId)
		if ok and (q == "Full" or q == "Reduced") then
			st.quality = q
			return q
		end
	end
	if player and player:GetAttribute("ReducedEffects") == true then
		return "Reduced"
	end
	return st.quality or "Full"
end

local function cameraFacing(position)
	local camera = Workspace.CurrentCamera
	if not camera then
		return CFrame.new(position)
	end
	return CFrame.lookAt(position, camera.CFrame.Position)
end

local function cameraPosition()
	local camera = Workspace.CurrentCamera
	return camera and camera.CFrame.Position or Vector3.zero
end

-- ── Per-layer stage log (first visible, peak, last visible per named layer, cast-clock seconds after windupAt) ──
local layerLogs = {}
local layerOrder = {}
local function stamp(st, name, amount)
	if not st or not st.t or not amount or amount <= 0 or not st.windupAt then
		return
	end
	local log = st.layerLog
	if not log then
		log = { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, quality = st.quality,
			clocks = { release = st.releaseAt - st.windupAt, contact = st.contactAt - st.windupAt, tail = st.tailUntil - st.windupAt }, layers = {} }
		st.layerLog = log
		layerLogs[st.castId] = log
		table.insert(layerOrder, st.castId)
		if #layerOrder > 24 then
			layerLogs[table.remove(layerOrder, 1)] = nil
		end
	end
	local rel = math.floor((st.t - st.windupAt) * 1000 + 0.5) / 1000
	local row = log.layers[name]
	if not row then
		log.layers[name] = { first = rel, peak = rel, last = rel, peakAmount = amount }
	else
		row.last = rel
		if amount > row.peakAmount then
			row.peakAmount, row.peak = amount, rel
		end
	end
end

-- ── Law 11: enemy warnings win ───────────────────────────────────────────────────────────────────
local function warningOpacity(position, anyHeight)
	if Ground and Ground.WarningFactor then
		local ok, k = pcall(Ground.WarningFactor, position, anyHeight)
		if ok and type(k) == "number" then
			return k
		end
	end
	return 1
end

local function fadeTo(transparency, opacity)
	return 1 - (1 - transparency) * opacity
end

-- Batch 1 B7: a part rising from or sinking into the floor is tested at no lower than the floor.
local LAW11_LOW = 4
local function law11Factor(position, floorY)
	if floorY and position.Y < floorY then
		position = Vector3.new(position.X, floorY, position.Z)
	end
	return warningOpacity(position, true)
end

-- True when a tall piece standing at `p` would sit on the camera-to-focus line (the follow camera looks at the caster):
-- such a piece is drawn as its lit frame only, so the caster and the pack stay in view (law 8).
local function blocksView(p, halfWidth)
	local camera = Workspace.CurrentCamera
	if not camera then
		return false
	end
	local c = flat(camera.CFrame.Position)
	local f = flat(camera.Focus.Position)
	local seg = f - c
	local len2 = seg:Dot(seg)
	if len2 < 1 then
		return false
	end
	local u = (flat(p) - c):Dot(seg) / len2
	if u < 0 or u > 1.2 then
		return false
	end
	return (c + seg * u - flat(p)).Magnitude < halfWidth
end

local occludes -- Phase 5 fix: defined with law11OwnPass below
local OCC_NEAR, OCC_OPACITY, OCC_MARGIN = 8, 0, 1.5 -- hidden, not translucent (a see-through pane over the camera costs fill); 8 studs round the camera, 1.5 round the sight line
local visCount
-- ── Pooled hero meshes ───────────────────────────────────────────────────────────────────────────
local function mesh(st, name, opts, poolId)
	if not Pool then
		return nil
	end
	opts = opts or {}
	opts.castId = poolId or st.castId
	opts.quality = st.quality
	opts.lifetime = opts.lifetime or 120 -- leak guard only; casts end on the cast clock
	opts.cframe = opts.cframe or PARK
	local ok, h = pcall(Pool.Acquire, name, opts)
	if not ok or not h then
		stats.meshDenied += 1
		return nil
	end
	st.meshes[h] = true
	return h
end

local function free(st, h)
	if h and st.meshes[h] then
		st.meshes[h] = nil
		pcall(function()
			h:Release()
		end)
	end
end

local function hide(h)
	if h then
		h:SetTransparency(1)
	end
end

-- A pooled mesh faded through law 11 at its own position (column tested at no lower than the floor).
local function show(h, transparency, floorY)
	if not h then
		return
	end
	local part = h.Part
	local p = if part then part.Position else h:GetPivot().Position
	local f = 1
	if transparency < 1 then
		f = law11Factor(p, floorY)
		if part and f >= 1 then
			-- a long blade or column: also test both ends of its long axis
			local cf, size = part.CFrame, part.Size
			local axis = if size.Y >= size.X and size.Y >= size.Z then cf.UpVector * size.Y elseif size.X >= size.Z then cf.RightVector * size.X else cf.LookVector * size.Z
			f = math.min(law11Factor(p + axis * 0.45, floorY), law11Factor(p - axis * 0.45, floorY))
		end
	end
	if part and transparency < 1 and occludes(part.CFrame, part.Size) then
		f = math.min(f, OCC_OPACITY)
		stats.occFaded = (stats.occFaded or 0) + 1
	end
	if f < 1 then
		stats.law11Faded += 1
	end
	local final = fadeTo(transparency, f)
	if final < 0.99 then
		visCount += 1
	end
	h:SetTransparency(final)
end

-- ── Niagara flipbooks ────────────────────────────────────────────────────────────────────────────
local function speciesReady(effect)
	return Species ~= nil and (effect == nil or Species[effect] ~= nil)
end

local function burst(st, library, effect, opts, poolId)
	if not Flip then
		return nil
	end
	opts.castId = poolId or st.castId
	opts.quality = st.quality
	opts.speciesId = KIT_ID
	opts.color = opts.color or TINT
	if opts.loopFor and not opts.lifetime then
		opts.lifetime = opts.loopFor
	end
	local ok, h = pcall(Flip.Burst, library, effect, opts)
	if not ok then
		stats.errors += 1
		stats.lastError = tostring(h)
		return nil
	end
	if h and st.flips then
		table.insert(st.flips, h)
	end
	return h
end

-- A species bake, or the named shared bake while the species sheets are not registered (before the bake lands).
local FALLBACK = {
	GlassShatter = { "Impact", "ImpactFlash" }, -- a bright stand-in, never a dark rubble cloud over the hero
	MirrorGlint = { "Energy", "Starburst" },
	ShardHaze = { "Impact", "SmokeLinger" },
}
local function speciesBurst(st, effect, opts, poolId)
	if speciesReady(effect) then
		return burst(st, LIB, effect, opts, poolId)
	end
	local f = FALLBACK[effect]
	return f and burst(st, f[1], f[2], opts, poolId) or nil
end

local function glint(st, position, size, color)
	return speciesBurst(st, "MirrorGlint", { at = cameraFacing(position), size = size or 14, lifetime = 0.5, brightness = 1.8, color = color or TINT })
end

local function stopFlip(h)
	if h and Flip then
		pcall(Flip.Stop, h)
	end
end

-- ── Own parts (mirrors, owls, crack lines): one folder, base transparency per part, law 11 each frame ─────
local fxFolder
local function folderFx()
	if not fxFolder or not fxFolder.Parent then
		fxFolder = Instance.new("Folder")
		fxFolder.Name = "L13Fx"
		fxFolder.Parent = Workspace
	end
	return fxFolder
end

local baseAlpha = {} -- part -> unfaded transparency set by its element this frame
local partFloor = {} -- part -> floor Y for the law 11 column test

local function newPart(className, size, color, material, reflect)
	local p = Instance.new(className or "Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Reflectance = reflect or 0
	p.Transparency = 1
	p.CFrame = PARK
	p.Parent = folderFx()
	baseAlpha[p] = 1
	return p
end

-- L13 mesh pass (12 Dec): a clone of a loaded merged-mesh template, set up like newPart.
local function newMeshPart(template, size, color, material, reflect)
	local p = template:Clone()
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Reflectance = reflect or 0
	p.Transparency = 1
	p.CFrame = PARK
	p.Parent = folderFx()
	baseAlpha[p] = 1
	return p
end

local function killPart(p)
	baseAlpha[p] = nil
	partFloor[p] = nil
	p:Destroy()
end

local function bottomOf(part)
	local cf, s = part.CFrame, part.Size
	local hy = math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z
	return math.min(part.Position.Y - hy * 0.5, part.Position.Y - s.Y * 0.5)
end

-- Phase 5 fix: camera occlusion. A species part whose box crosses the segment from the local camera to the local
-- player (or sits within OCC_NEAR studs of the camera) drops to OCC_OPACITY while it is there, so a mirror, shard or
-- owl never fills the default follow camera and hides enemy warnings. Set once per frame in step().
local occCam, occFocus, occSeg, occLen2 = nil, nil, nil, 1
local noOcc = setmetatable({}, { __mode = "k" }) -- parts the player holds (the hand mirror)
-- owl doubles: a skinned mesh's box is its whole bind-pose wingspan, far larger than the owl drawn, so the sight-line
-- test would hide the finisher and lunge owls at their held peak; they hide only near the camera
local occNearOnly = setmetatable({}, { __mode = "k" })
local function occlusionFrame()
	local camera = Workspace.CurrentCamera
	occCam, occFocus = nil, nil
	if not camera then
		return
	end
	local c = camera.CFrame.Position
	local character = player and player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local f = if root then root.Position + Vector3.new(0, 1.5, 0) else camera.Focus.Position
	occCam = c
	occFocus = c + (f - c) * 0.94 -- stop short of the body, so pieces touching the player do not count
	occSeg = occFocus - c
	occLen2 = math.max(1e-3, occSeg:Dot(occSeg))
end
function occludes(cf, size, nearOnly)
	if not occCam then
		return false
	end
	-- cheap reject: the part's bounding sphere against the camera segment
	local c = cf.Position
	local r = size.Magnitude * 0.5 + OCC_MARGIN + OCC_NEAR
	local u = math.clamp((c - occCam):Dot(occSeg) / occLen2, 0, 1)
	if (occCam + occSeg * u - c).Magnitude > r then
		return false
	end
	local a = cf:PointToObjectSpace(occCam)
	local hx, hy, hz = size.X * 0.5 + OCC_MARGIN, size.Y * 0.5 + OCC_MARGIN, size.Z * 0.5 + OCC_MARGIN
	if math.abs(a.X) < hx + OCC_NEAR and math.abs(a.Y) < hy + OCC_NEAR and math.abs(a.Z) < hz + OCC_NEAR then
		return true
	end
	if nearOnly then
		return false
	end
	local d = cf:VectorToObjectSpace(occSeg)
	local t0, t1 = 0, 1
	local function slab(o, dv, h)
		if math.abs(dv) < 1e-6 then
			return math.abs(o) <= h
		end
		local u1, u2 = (-h - o) / dv, (h - o) / dv
		if u1 > u2 then
			u1, u2 = u2, u1
		end
		t0, t1 = math.max(t0, u1), math.min(t1, u2)
		return t0 <= t1
	end
	return slab(a.X, d.X, hx) and slab(a.Y, d.Y, hy) and slab(a.Z, d.Z, hz)
end
-- the box actually drawn: a kit stand-in's pooled mesh, else the part
local function drawnBox(p)
	if typeof(p) == "Instance" then
		return p.CFrame, p.Size
	end
	local h = rawget(p, "_h")
	local part = h and h.Part
	if part then
		return part.CFrame, part.Size
	end
	return nil, nil
end

visCount = 0 -- Studio stat: L13 parts drawn this frame (each about one draw call)
local function law11OwnPass()
	for p, a in baseAlpha do
		if p.Parent then
			local floorY = partFloor[p]
			local f = 1
			if a < 1 and floorY and bottomOf(p) < floorY + LAW11_LOW then
				f = law11Factor(p.Position, floorY)
			end
			if a < 1 and not noOcc[p] then
				local cf, size = drawnBox(p)
				if cf and occludes(cf, size, occNearOnly[p]) then
					f = math.min(f, OCC_OPACITY)
					stats.occFaded = (stats.occFaded or 0) + 1
				end
			end
			if f < 1 then
				stats.law11Faded += 1
			end
			local final = fadeTo(a, f)
			if owlSkin[p] then
				local shown = p.Transparency < 0.5
				final = if (shown and final <= OWL_HIDE) or (not shown and final < OWL_SHOW) then 0 else 1
			end
			if final < 0.99 then
				visCount += 1
			end
			if math.abs(p.Transparency - final) > 0.004 then
				p.Transparency = final
			end
		end
	end
end

-- A rigid group of own parts posed with one BulkMoveTo. spec = { className, size, cf (local), color, material,
-- reflect, role }. Roles let the owner recolour edges or hide faces.
-- G09 retrofit (10 Dec): Group parts as pooled F4 kit meshes. A spec's `kit` names the mesh ("GlassPane",
-- "BeamCylinder", "Shard", "RimDisc", ...; nil keeps a plain part); mirror slabs are GlassPanes with their mirror
-- Reflectance, edges Neon BeamCylinders (GlassPane where a wall's edge is wider than 2 studs), shard points Shards, the
-- hand mirror RimDiscs. One pool id per Group, released in Destroy. Stand-ins sit in the law 11 tables like parts.
-- Soft-hero retrofit (G06, 9 Dec): construct parts as pooled kit meshes. Each spec may name `kit` (a MeshKit name,
-- "lens", "none" or false for a plain Part) and `thin` ("X", "Y" or "Z", the box axis a pane is thin along). Defaults:
-- a thin bar (both small sides under 0.3 of its length and at most 2 studs) is a Neon BeamCylinder a third wider; any
-- other Block is a GlassPane on its thinnest axis; a Cylinder disc is a flattened SphereShell lens (4.5% wider); a Ball is
-- a SphereShell at the size a Ball draws (its smallest axis); a Wedge stays a Part. A stand-in answers CFrame, Position,
-- Size, Color, Transparency and Name like a Part; a construct owns one pool castId, released with the construct.
local KitMeshKit = (function()
	local ok, m = pcall(function()
		return require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Vfx"):WaitForChild("MeshKit"))
	end)
	return if ok then m else nil
end)()
local kitSerial = 0
local KitPart = {}
local KIT_FIELDS = { CFrame = "_cf", Size = "_size", Color = "_color", Transparency = "_t", Name = "_name" }

local function kitThin(cf, size, axis)
	local x, y, z = size.X, size.Y, size.Z
	axis = axis or (if z <= x and z <= y then "Z" elseif x <= y then "X" else "Y")
	if axis == "Z" then
		return cf, size
	elseif axis == "X" then
		return CFrame.fromMatrix(cf.Position, cf.ZVector, cf.YVector), Vector3.new(z, y, x)
	end
	return CFrame.fromMatrix(cf.Position, cf.XVector, cf.ZVector), Vector3.new(x, z, y)
end

local function kitLong(cf, size)
	local x, y, z = size.X, size.Y, size.Z
	if y >= x and y >= z then
		return cf, size
	elseif x >= z then
		return CFrame.fromMatrix(cf.Position, cf.YVector, cf.XVector), Vector3.new(y, x, z)
	end
	return CFrame.fromMatrix(cf.Position, cf.XVector, cf.ZVector), Vector3.new(x, z, y)
end

local function kitChoose(spec)
	if spec.kit ~= nil then
		return spec.kit
	end
	local shape = spec.shape or Enum.PartType.Block
	if shape == Enum.PartType.Cylinder then
		return "lens"
	elseif shape == Enum.PartType.Ball then
		return "SphereShell"
	elseif shape ~= Enum.PartType.Block then
		return false
	end
	local s = spec.size
	local long = math.max(s.X, s.Y, s.Z)
	local mid = s.X + s.Y + s.Z - long - math.min(s.X, s.Y, s.Z)
	if mid <= 0.3 * long and mid <= 2 and not spec.thin then
		return "BeamCylinder"
	end
	return "GlassPane"
end

-- Pivot frame and mesh size for a part box (centre cf, size) drawn as kit mesh `name`.
local function kitBox(self, cf, size)
	local name = self._kit
	local f, d
	if name == "lens" then
		local dd = math.max(size.Y, size.Z) * 1.045
		return CFrame.fromMatrix(cf.Position, cf.ZVector, cf.YVector), Vector3.new(dd, dd, math.max(size.X, 0.05))
	elseif name == "SphereShell" then
		local dd = math.min(size.X, size.Y, size.Z)
		return cf, Vector3.new(dd, dd, dd)
	elseif name == "GlassPane" then
		f, d = kitThin(cf, size, self._thin)
	elseif name == "RimDisc" or name == "Coin" then
		f, d = CFrame.fromMatrix(cf.Position, cf.YVector, cf.XVector), Vector3.new(size.Y, size.X, size.Z)
	elseif name == "Shard" then
		f, d = kitLong(cf, size)
	elseif name == "BeamCylinder" then
		f, d = kitLong(cf, size)
		d = Vector3.new(d.X * 1.33, d.Y, d.Z * 1.33)
	else
		f, d = cf, size
	end
	return f * CFrame.new(KitMeshKit.PivotLocal(name, d)), d
end

function KitPart.__index(self, k)
	if k == "Position" then
		return rawget(self, "_cf").Position
	end
	local f = KIT_FIELDS[k]
	if f then
		return rawget(self, f)
	end
	return KitPart[k]
end

function KitPart:Put(cf, size)
	if size then
		rawset(self, "_size", size)
	end
	if cf then
		rawset(self, "_cf", cf)
	end
	local h = rawget(self, "_h")
	if not h then
		return
	end
	local pivot, meshSize = kitBox(self, self._cf, self._size)
	if meshSize ~= rawget(self, "_meshSize") then
		rawset(self, "_meshSize", meshSize)
		h:SetSize(meshSize)
	end
	h:PivotTo(pivot)
end

function KitPart:Release()
	local h = rawget(self, "_h")
	if h then
		rawset(self, "_h", nil)
		pcall(function()
			h:Release()
		end)
	end
end

function KitPart.__newindex(self, k, v)
	if k == "CFrame" then
		self:Put(v, nil)
	elseif k == "Size" then
		self:Put(nil, v)
	elseif k == "Color" then
		if rawget(self, "_color") == v then
			return
		end
		rawset(self, "_color", v)
		if self._h then
			self._h:SetColor(v)
		end
	elseif k == "Transparency" then
		rawset(self, "_t", v)
		if self._h then
			self._h:SetTransparency(v)
		end
	elseif k == "Material" then
		rawset(self, "_material", v)
		if self._h then
			self._h.Part.Material = v
		end
	else
		rawset(self, k, v)
	end
end

-- A stand-in for one spec, or nil when the spec stays a plain Part (the pool refuses, or kit = false).
local function kitPart(spec, poolId, outline)
	local name = kitChoose(spec)
	if not name or not Pool or not KitMeshKit then
		return nil
	end
	local base = { _shape = spec.shape or Enum.PartType.Block, _cf = PARK, _size = spec.size, _color = spec.color, _t = 1,
		_name = spec.name, _kit = name, _thin = spec.thin }
	if name == "none" then
		return setmetatable(base, KitPart)
	end
	local meshName = if name == "lens" then "SphereShell" else name
	local entry = KitMeshKit.Get(meshName)
	if not entry then
		return nil
	end
	local material = spec.material or Enum.Material.SmoothPlastic
	local brick = entry.kind == "brick"
	local ok, h = pcall(Pool.Acquire, meshName, {
		castId = poolId, quality = "Full", lifetime = math.huge, cframe = PARK, transparency = 1, color = spec.color,
		material = if brick then Enum.Material.SmoothPlastic else Enum.Material.Neon,
		outline = if (brick or spec.hull) and outline then true else false, outlineColor = outline,
	})
	if not ok or not h then
		return nil
	end
	if material ~= h.Part.Material then
		h.Part.Material = material
	end
	base._h = h
	return setmetatable(base, KitPart)
end

local function kitPrewarm()
	if Pool and Pool.Prewarm then
		task.spawn(function()
			pcall(Pool.Prewarm, { "SphereShell", "GlassPane", "BeamCylinder" }, 0)
		end)
	end
end

KitPart.Destroy = KitPart.Release

-- Moves a mixed list of Parts and stand-ins: Parts in one BulkMoveTo, stand-ins through their CFrame setter.
local function bulkMove(parts, frames)
	local real, realFrames = {}, {}
	for i, p in parts do
		if typeof(p) == "Instance" then
			table.insert(real, p)
			table.insert(realFrames, frames[i])
		else
			p.CFrame = frames[i]
		end
	end
	if #real > 0 then
		Workspace:BulkMoveTo(real, realFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

local Group = {}
Group.__index = Group

function Group.new(specs, scale)
	local self = setmetatable({ parts = {}, specs = specs, scale = scale or 1, frames = table.create(#specs), floorY = 0 }, Group)
	kitSerial += 1
	self.poolId = "L13kit:" .. kitSerial
	for i, spec in specs do
		local kp = not spec.template and spec.kit and kitPart({ name = spec.role, shape = spec.shape, size = spec.size * self.scale, color = spec.color,
			material = spec.material, kit = spec.kit, thin = spec.thin }, self.poolId, nil)
		if kp then
			rawset(kp, "Parent", folderFx()) -- law 11 tests p.Parent
			if spec.reflect and kp._h then
				kp._h.Part.Reflectance = spec.reflect
			end
			baseAlpha[kp] = 1
			self.parts[i] = kp
		elseif spec.template then
			self.parts[i] = newMeshPart(spec.template, spec.size * self.scale, spec.color, spec.material, spec.reflect)
		else
			self.parts[i] = newPart(spec.className, spec.size * self.scale, spec.color, spec.material, spec.reflect)
		end
	end
	return self
end

function Group:SetScale(k)
	if math.abs(k - self.scale) < 1e-3 then
		return
	end
	self.scale = k
	for i, spec in self.specs do
		self.parts[i].Size = spec.size * k
	end
end

-- pose(i, spec) -> optional extra local CFrame per part (applied after the spec's own cf)
function Group:PivotTo(frame, pose)
	local k = self.scale
	for i, spec in self.specs do
		local cf = spec.cf
		local local_ = CFrame.new(cf.Position * k) * cf.Rotation
		if pose then
			local extra = pose(i, spec)
			if extra then
				local_ = extra * local_
			end
		end
		self.frames[i] = frame * local_
	end
	bulkMove(self.parts, self.frames)
	self.frame = frame
	-- Phase 5 fix: which side of the mirror slabs the local camera sees (face toward the frame's LookVector)
	self.camFront = (cameraPosition() - frame.Position):Dot(frame.LookVector) >= 0
end

function Group:SetFloor(y)
	self.floorY = y
	for _, p in self.parts do
		partFloor[p] = y
	end
end

-- alpha(i, spec) -> base transparency, or a number for all
-- Phase 5 fix: an opaque slab hides its partner, so only the slab facing the camera is drawn (one draw call less per
-- mirror, shard and wall piece); while the slab is see-through (rise, fade) both stay.
function Group:SetAlpha(alpha)
	local front = self.camFront
	for i, p in self.parts do
		local spec = self.specs[i]
		local a = if type(alpha) == "function" then alpha(i, spec) else alpha
		if front ~= nil and a < 0.02 and spec.kit == "GlassPane" and ((spec.role == "back" and front) or (spec.role == "face" and not front)) then
			a = 1
		end
		baseAlpha[p] = a
	end
end

function Group:SetRoleColor(role, color)
	for i, spec in self.specs do
		if spec.role == role and self.parts[i].Color ~= color then
			self.parts[i].Color = color
		end
	end
end

function Group:Destroy()
	for _, p in self.parts do
		if typeof(p) ~= "Instance" then
			baseAlpha[p] = nil
			partFloor[p] = nil
			p:Release()
		else
			killPart(p)
		end
	end
	table.clear(self.parts)
end

-- ── The mirror (opaque mirrored slab, black-glass back, lit cobalt edges) ─────────────────────────────
-- Local frame: origin at the bottom centre, the mirror face toward -Z, height along +Y. Built at 1 x 1 and
-- scaled per axis through Group scale (width and height differ, so the specs are rebuilt per size).
local NEON = Enum.Material.Neon
local SMOOTH = Enum.Material.SmoothPlastic
local function mirrorSpecs(w, h, shard)
	local specs = {}
	local function add(role, className, size, cf, color, material, reflect)
		-- G09: slabs GlassPane (thin on Z), wedge points Shard, Neon edges the kit default (bar or pane by size).
		local kitName = if className == "WedgePart" then "Shard" elseif role == "face" or role == "back" then "GlassPane" else nil
		if role == "face" and color == GLASS then
			color = GLASS_PANE -- a lit GlassPane reads a step darker than the flat block's face
		end
		table.insert(specs, { role = role, className = className, size = size, cf = cf, color = color, material = material, reflect = reflect,
			kit = kitName, thin = if kitName == "GlassPane" then "Z" else nil, shape = Enum.PartType.Block })
	end
	local body = if shard then h * 0.8 else h
	add("face", "Part", Vector3.new(w, body, 0.3), CFrame.new(0, body / 2, 0), GLASS, SMOOTH, 0.18)
	add("back", "Part", Vector3.new(w * 1.04, body * 1.02, 0.3), CFrame.new(0, body / 2, 0.28), DARK, SMOOTH, 0.18)
	local e = if shard then math.max(0.6, w * 0.07) else math.max(0.3, w * 0.05)
	local rim = if shard then CORE else COBALT -- a shard's broken edges are white-hot glass
	add("edge", "Part", Vector3.new(e, body, 0.5), CFrame.new(-w / 2, body / 2, 0), rim, NEON)
	add("edge", "Part", Vector3.new(e, body, 0.5), CFrame.new(w / 2, body / 2, 0), rim, NEON)
	add("edge", "Part", Vector3.new(w, e, 0.5), CFrame.new(0, 0, 0), rim, NEON)
	if shard then
		-- a jagged point: two silver wedges leaning together, cobalt rims
		local top = h - body
		add("face", "WedgePart", Vector3.new(0.3, top, w * 0.55), CFrame.new(-w * 0.22, body + top / 2, 0) * rot(0, 90, 0), GLASS, SMOOTH, 0.18)
		add("face", "WedgePart", Vector3.new(0.3, top * 0.7, w * 0.45), CFrame.new(w * 0.27, body + top * 0.35, 0) * rot(0, -90, 0), GLASS, SMOOTH, 0.18)
		add("edge", "Part", Vector3.new(e, top * 1.05, 0.5), CFrame.new(-w * 0.22, body + top / 2, 0) * rot(0, 0, 32), CORE, NEON)
		-- a cold-blue facet line across the glass (the shard's mid value)
		add("edge", "Part", Vector3.new(e * 1.6, body * 0.9, 0.42), CFrame.new(w * 0.08, body * 0.5, -0.05) * rot(0, 0, 14), COBALT, NEON)
	else
		add("edge", "Part", Vector3.new(w, e, 0.5), CFrame.new(0, body, 0), COBALT, NEON)
		add("core", "Part", Vector3.new(w * 0.92, e * 0.4, 0.55), CFrame.new(0, body - e * 0.2, -0.05), CORE, NEON)
	end
	for _, spec in specs do
		if (spec.role == "edge" or spec.role == "core") and spec.className == "Part" then
			local sz = spec.size
			local long = math.max(sz.X, sz.Y, sz.Z)
			local mid = sz.X + sz.Y + sz.Z - long - math.min(sz.X, sz.Y, sz.Z)
			if mid <= 0.3 * long and mid <= 2 then
				spec.kit = "BeamCylinder"
			else
				spec.kit, spec.thin = "GlassPane", "Z"
			end
		end
	end
	return specs
end

-- L13 mesh pass (12 Dec): a planted mirror drawn as two uploaded merged meshes plus the core bar, 3 parts where the kit
-- assembly was 7 (about 6 drawn). Built in Blender from the same kit generators and kitBox placement as
-- mirrorSpecs(7, 16, false) (l13mesh/blender/build_mirror.py): MirrorGlass = face + back GlassPanes (one colour, set
-- each frame to the face colour or black glass by the side the camera sees: only one slab shows while opaque),
-- MirrorFrame = the four cobalt Neon BeamCylinder edges. The white core bar stays the kit BeamCylinder (its own colour).
-- Sizes are mirror-local bounding boxes at 7 x 16, scaled per axis for other sizes. Until both templates load (client
-- CreateMeshPartAsync, as S30's mace), or if they fail, mirrors keep the kit assembly.
local MIRROR_MESH = {
	glass = { meshId = "rbxassetid://79968764762199", size = Vector3.new(7.28, 16.32, 0.58), centre = Vector3.new(0, 8, 0.14) },
	frame = { meshId = "rbxassetid://87322771116987", size = Vector3.new(7.4655, 16.4655, 0.665), centre = Vector3.new(0, 8, 0) },
}
local mirrorTemplates = nil
task.spawn(function()
	local AssetService = game:GetService("AssetService")
	local out = {}
	for key, e in MIRROR_MESH do
		local id = tonumber(string.match(e.meshId, "(%d+)$"))
		local ok, part = pcall(function()
			return AssetService:CreateMeshPartAsync(Content.fromAssetId(id :: number),
				{ CollisionFidelity = Enum.CollisionFidelity.Box, RenderFidelity = Enum.RenderFidelity.Precise })
		end)
		if not ok or typeof(part) ~= "Instance" or not part:IsA("MeshPart") then
			stats.mirrorMeshError = tostring(part)
			return
		end
		out[key] = part
	end
	mirrorTemplates = out
end)

local function mirrorMeshSpecs(w, h)
	local t = mirrorTemplates
	if not t then
		return nil
	end
	local k = Vector3.new(w / 7, h / 16, 1)
	local g, f = MIRROR_MESH.glass, MIRROR_MESH.frame
	local e = math.max(0.3, w * 0.05)
	return {
		{ role = "glass", template = t.glass, size = g.size * k, cf = CFrame.new(g.centre * k), color = GLASS_PANE, material = SMOOTH, reflect = 0.18 },
		{ role = "edge", template = t.frame, size = f.size * k, cf = CFrame.new(f.centre * k), color = COBALT, material = NEON },
		{ role = "core", className = "Part", size = Vector3.new(w * 0.92, e * 0.4, 0.55), cf = CFrame.new(0, h - e * 0.2, -0.05), color = CORE,
			material = NEON, kit = "BeamCylinder", shape = Enum.PartType.Block },
	}
end

-- ── The reflected owl (black glass, cobalt-rimmed wings, white eyes) ──────────────────────────────────
-- Local frame: origin at the feet, facing -Z, 1 unit tall. Wings hinge at the shoulders; talons at the feet.
local OWL_SPECS = {}
do
	local function add(role, className, size, cf, color, material, reflect)
		table.insert(OWL_SPECS, { role = role, className = className, size = size, cf = cf, color = color, material = material, reflect = reflect })
	end
	local BALL = "Part"
	add("body", BALL, Vector3.new(0.56, 0.7, 0.12), CFrame.new(0, 0.42, 0), DARK, SMOOTH)
	add("belly", BALL, Vector3.new(0.38, 0.5, 0.06), CFrame.new(0, 0.4, -0.06), SILVER, SMOOTH)
	add("head", BALL, Vector3.new(0.52, 0.42, 0.12), CFrame.new(0, 0.88, 0), DARK, SMOOTH)
	add("ear", "WedgePart", Vector3.new(0.08, 0.18, 0.1), CFrame.new(-0.17, 1.1, 0), DARK, SMOOTH)
	add("ear", "WedgePart", Vector3.new(0.08, 0.18, 0.1), CFrame.new(0.17, 1.1, 0), DARK, SMOOTH)
	add("eye", BALL, Vector3.new(0.12, 0.12, 0.04), CFrame.new(-0.1, 0.9, -0.1), DARK, SMOOTH)
	add("eye", BALL, Vector3.new(0.12, 0.12, 0.04), CFrame.new(0.1, 0.9, -0.1), DARK, SMOOTH)
	add("iris", BALL, Vector3.new(0.06, 0.06, 0.03), CFrame.new(-0.1, 0.9, -0.12), COBALT, NEON)
	add("iris", BALL, Vector3.new(0.06, 0.06, 0.03), CFrame.new(0.1, 0.9, -0.12), COBALT, NEON)
	add("beak", "WedgePart", Vector3.new(0.07, 0.11, 0.05), CFrame.new(0, 0.82, -0.11) * rot(180, 0, 0), DARK, SMOOTH)
	add("wingL", "Part", Vector3.new(0.72, 0.34, 0.06), CFrame.new(-0.62, 0.55, 0.02), DARK, SMOOTH)
	add("wingR", "Part", Vector3.new(0.72, 0.34, 0.06), CFrame.new(0.62, 0.55, 0.02), DARK, SMOOTH)
	add("rimL", "Part", Vector3.new(0.74, 0.07, 0.08), CFrame.new(-0.62, 0.72, -0.02), SILVER, NEON)
	add("rimR", "Part", Vector3.new(0.74, 0.07, 0.08), CFrame.new(0.62, 0.72, -0.02), SILVER, NEON)
	-- the facial disc (a snowy owl's pale face) and the lit primaries along each wing's trailing edge
	add("disc", BALL, Vector3.new(0.4, 0.33, 0.05), CFrame.new(0, 0.88, -0.07), SILVER, NEON)
	add("rimL", "Part", Vector3.new(0.6, 0.05, 0.08), CFrame.new(-0.66, 0.4, -0.02), COBALT, NEON)
	add("rimR", "Part", Vector3.new(0.6, 0.05, 0.08), CFrame.new(0.66, 0.4, -0.02), COBALT, NEON)
	add("talon", "WedgePart", Vector3.new(0.07, 0.16, 0.2), CFrame.new(-0.12, 0.07, -0.12), COBALT, NEON)
	add("talon", "WedgePart", Vector3.new(0.07, 0.16, 0.2), CFrame.new(0.12, 0.07, -0.12), COBALT, NEON)
	for _, spec in OWL_SPECS do
		if spec.className == BALL and (spec.role == "body" or spec.role == "belly" or spec.role == "head" or spec.role == "eye" or spec.role == "disc" or spec.role == "iris") then
			spec.ball = true
		end
	end
end
local SHOULDER_L, SHOULDER_R = Vector3.new(-0.26, 0.62, 0.02), Vector3.new(0.26, 0.62, 0.02)

-- legacy-29 p4 (11 Dec): the reflected owl is a frozen copy of the caster's own L13 companion (AbilityRigDouble, one
-- snapshot per companion in the bind pose), its texture stripped to black glass that catches the sky (Reflectance), white
-- Neon eye glints on the copy's CastOrigin sockets. poseOwl drives the copy's wing, leg, head and body bones through
-- the same channel deltas the pet's performances write (rotations only), and leans the whole copy for the lunge. Its
-- MeshParts join the own-part law 11 pass (baseAlpha/partFloor), so every drawn mesh fades over enemy warnings. The
-- 19-part construct below stays only as the fallback with no mesh companion.
local OWL_GLASS = Color3.fromRGB(16, 20, 40) -- black glass with a cobalt cast (r2: 30,38,74 at 0.45 read pale crystal)
local OWL_BONES = {
	spine = { { "Body", 1 } },
	head = { { "NeckMid", 0.4 }, { "Head", 0.6 } },
	tail = { { "TailFan", 0.6 } },
	wingL = { { "WingL", 0.6 }, { "WristL", 0.2 } },
	wingR = { { "WingR", 0.6 }, { "WristR", 0.2 } },
	legL = { { "LegL", 0.85 }, { "FootL", -0.35 } },
	legR = { { "LegR", 0.85 }, { "FootR", -0.35 } },
}
local owlCompanion -- assigned after companionModel (userId -> L13 companion model or nil)
local owlSnaps = setmetatable({}, { __mode = "k" }) -- companion model -> { snap, fix, map } or false
local lastOwlModel = nil

local function boneRest(bone)
	local parent = bone.Parent
	if parent and parent:IsA("Bone") then
		return boneRest(parent) * bone.CFrame
	end
	return (if parent and parent:IsA("BasePart") then parent.CFrame else CFrame.identity) * bone.CFrame
end

local function owlSnap(model)
	if not Rig or not model or not model.Parent then
		return nil
	end
	local cached = owlSnaps[model]
	if cached ~= nil then
		return cached or nil
	end
	local ok, snap = pcall(Rig.Snapshot, model, { name = "SilverglassReflection" })
	if not ok or not snap or snap.kind ~= "mesh" then
		owlSnaps[model] = false
		return nil
	end
	for _, b in snap.bones do -- bind pose: the copy performs from rest, not from the frame it was copied on
		b.transform = CFrame.identity
		b.bone.Transform = CFrame.identity
	end
	for _, e in snap.parts do
		for _, c in e.part:GetChildren() do
			if c:IsA("SurfaceAppearance") or c:IsA("Decal") or c:IsA("Texture") then
				c:Destroy()
			end
		end
		if e.part:IsA("MeshPart") then
			pcall(function()
				e.part.TextureID = ""
			end)
		end
		e.part.Material = SMOOTH
		e.part.Color = OWL_GLASS
		e.part.Reflectance = 0.22
		e.alpha = 0
	end
	-- facing: head ahead of the tail in the root frame (G07 S41); an upright owl's head-tail line can be near vertical,
	-- so the fix applies only when its level part is clear
	local fix = CFrame.identity
	local root = model.PrimaryPart
	local named = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Bone") then
			named[d.Name] = d
		end
	end
	local head, tail = named.Head, named.TailFan or named.Tail
	if root and head and tail then
		local v = root.CFrame.Rotation:VectorToObjectSpace(head.WorldPosition - tail.WorldPosition)
		local level = Vector3.new(v.X, 0, v.Z)
		if level.Magnitude > 0.3 * v.Magnitude and level.Magnitude > 0.05 then
			fix = CFrame.lookAlong(Vector3.zero, level.Unit):Inverse()
		end
	end
	local pivotInv = snap.model:GetPivot():Inverse()
	local map = {}
	for i, b in snap.bones do
		for channel, targets in OWL_BONES do
			for _, tg in targets do
				if tg[1] == b.bone.Name then
					local basis = (pivotInv * boneRest(b.bone)).Rotation
					table.insert(map, { index = i, channel = channel, weight = tg[2], basis = basis, inv = basis:Inverse() })
				end
			end
		end
	end
	local eyes = {}
	local list = snap.model:GetDescendants()
	for i, d in list do
		if d:IsA("Attachment") and (d.Name == "CastOriginL" or d.Name == "CastOriginR") then
			table.insert(eyes, i)
		end
	end
	cached = { snap = snap, fix = fix, map = map, eyes = eyes }
	owlSnaps[model] = cached
	return cached
end

local OwlDouble = {}
OwlDouble.__index = OwlDouble

local owlPool = setmetatable({}, { __mode = "k" }) -- companion model -> { [height] = { parked OwlDouble } }
local function newOwlDouble(height, model, fresh)
	local byH = owlPool[model]
	local free = byH and byH[height]
	if not fresh and free and #free > 0 then
		local self = table.remove(free)
		for _, p in self.parts do
			baseAlpha[p] = 1
		end
		self.parked = true
		self.pooled = false
		stats.owlReused = (stats.owlReused or 0) + 1
		return self
	end
	local s = owlSnap(model)
	if not s then
		return nil
	end
	local tc0 = os.clock()
	local ok, d = pcall(Rig.Copy, s.snap, { parent = folderFx() })
	stats.tCopy = (stats.tCopy or 0) + (os.clock() - tc0) * 1000
	stats.nCopy = (stats.nCopy or 0) + 1
	if not ok or not d then
		return nil
	end
	local entries = {}
	for _, m in s.map do
		local b = d.bones[m.index]
		if b then
			table.insert(entries, { bone = b.bone, channel = m.channel, weight = m.weight, basis = m.basis, inv = m.inv })
		end
	end
	local self = setmetatable({ model = model, double = d, entries = entries, fix = s.fix, scale = height, height = height,
		k = height / math.max(0.1, d.height), eyeAtt = {}, eyes = {}, parts = {}, floorY = 0 }, OwlDouble)
	for _, e in d.parts do
		if e.part:IsA("MeshPart") then
			owlSkin[e.part] = true
		end
		e.part.Transparency = 1
		baseAlpha[e.part] = 1
		occNearOnly[e.part] = true
		table.insert(self.parts, e.part)
	end
	if #s.eyes > 0 then
		local list = d.model:GetDescendants()
		local eye = math.min(1.3, 0.08 * height) -- a glint under the 1.5-stud plain line
		for _, i in s.eyes do
			local a = list[i]
			if a and a:IsA("Attachment") then
				table.insert(self.eyeAtt, a)
				local p = newPart("Part", Vector3.one * eye, CORE, NEON)
				p.Shape = Enum.PartType.Ball
				occNearOnly[p] = true
				table.insert(self.eyes, p)
				table.insert(self.parts, p)
			end
		end
	end
	stats.owlDoubles = (stats.owlDoubles or 0) + 1
	return self
end

function OwlDouble:SetFloor(y)
	self.floorY = y
	for _, p in self.parts do
		partFloor[p] = y
	end
end

function OwlDouble:SetAlpha(alpha)
	for _, p in self.parts do
		baseAlpha[p] = alpha
	end
	if alpha >= 1 and not self.parked then
		self.parked = true
		self.double.model:PivotTo(PARK)
		for _, p in self.eyes do
			p.CFrame = PARK
		end
	end
end

function OwlDouble:Pose(frame, spread, lunge)
	self.parked = false
	local lean = CFrame.new(0, 0, -lunge * 0.35 * self.height) * rot(-lunge * 30, 0, 0)
	Rig.Place(self.double, frame * lean * self.fix, self.k)
	local deltas = {
		wingL = rot(0, -15 * spread, -85 * spread),
		wingR = rot(0, 15 * spread, 85 * spread),
		legL = rot(70 * lunge, 0, 0),
		legR = rot(70 * lunge, 0, 0),
		head = rot(-15 * spread + 10 * lunge, 0, 0),
		spine = rot(-10 * lunge, 0, 0),
		tail = rot(-20 * spread, 0, 0),
	}
	for _, en in self.entries do
		local dl = deltas[en.channel]
		local axis, angle = dl:ToAxisAngle()
		local delta = if angle == 0 then CFrame.identity else CFrame.fromAxisAngle(axis, angle * en.weight * 0.9)
		en.bone.Transform = en.inv * delta * en.basis
	end
	for i, a in self.eyeAtt do
		local p = self.eyes[i]
		if p then
			p.CFrame = CFrame.new(a.WorldPosition + frame.LookVector * 0.05 * self.height) -- r2: in front of the face, not inside it
		end
	end
end

local OWL_POOL_MAX = 14
function OwlDouble:Destroy()
	if self.pooled then
		return
	end
	for _, p in self.parts do
		baseAlpha[p] = nil
		partFloor[p] = nil
	end
	local model = self.model
	if model and model.Parent and self.double.model.Parent then
		local byH = owlPool[model] or {}
		owlPool[model] = byH
		local free = byH[self.height] or {}
		byH[self.height] = free
		if #free < OWL_POOL_MAX then
			self.pooled = true
			for _, p in self.parts do
				p.Transparency = 1
			end
			self.double.model:PivotTo(PARK)
			for _, p in self.eyes do
				p.CFrame = PARK
			end
			table.insert(free, self)
			return
		end
	end
	for _, p in self.eyes do
		killPart(p)
	end
	table.clear(self.parts)
	Rig.Destroy(self.double)
end

local OWL_WARM = { [16] = 12, [12] = 3, [9] = 2 } -- Q shard owls, finisher/mirror owls, M1 afterimages
local warmModels = setmetatable({}, { __mode = "k" })
local function warmOwlPool()
	for model in warmModels do
		if not model.Parent then
			warmModels[model] = nil
		else
			local byH = owlPool[model] or {}
			owlPool[model] = byH
			for height, want in OWL_WARM do
				local free = byH[height] or {}
				byH[height] = free
				if #free < want and (byH["made" .. height] or 0) < want then
					byH["made" .. height] = (byH["made" .. height] or 0) + 1
					local od = newOwlDouble(height, model, true)
					if od then
						od:Destroy() -- parks it in the pool
					end
					return -- one copy per frame
				end
			end
			warmModels[model] = nil
		end
	end
end

local function newOwl(height, model)
	model = model or lastOwlModel
	if model and model.Parent and Rig and owlSnaps[model] ~= false then
		warmModels[model] = warmModels[model] or true
	end
	if model and model.Parent then
		lastOwlModel = model
		local od = newOwlDouble(height, model)
		if od then
			return od
		end
	end
	local g = Group.new(OWL_SPECS, height)
	for i, spec in OWL_SPECS do
		if spec.ball then
			g.parts[i].Shape = Enum.PartType.Ball
		end
	end
	g.spread, g.lunge = 0, 0
	return g
end

-- spread 0 (folded) .. 1 (wide, raised); lunge 0 .. 1 (leaning in, talons thrown forward)
local function poseOwl(owl, frame, spread, lunge)
	if owl.double then
		owl:Pose(frame, spread, lunge)
		return
	end
	local k = owl.scale
	local lean = CFrame.new(0, 0, -lunge * 0.35 * k) * rot(-lunge * 30, 0, 0)
	local wingAngle = -70 + 100 * spread -- degrees about the shoulder (folded down to raised)
	owl:PivotTo(frame * lean, function(_, spec)
		if spec.role == "wingL" or spec.role == "rimL" then
			local s = SHOULDER_L * k
			return CFrame.new(s) * rot(0, -18 * spread, -wingAngle) * CFrame.new(-s)
		elseif spec.role == "wingR" or spec.role == "rimR" then
			local s = SHOULDER_R * k
			return CFrame.new(s) * rot(0, 18 * spread, wingAngle) * CFrame.new(-s)
		elseif spec.role == "talon" then
			return CFrame.new(0, lunge * 0.18 * k, -lunge * 0.3 * k) * rot(-lunge * 50, 0, 0)
		end
		return nil
	end)
end

-- ── Planted mirrors (the hook): one registry per client ──────────────────────────────────────────
-- m = { key, id?, castId, owner, position (floor), facing, w, h, shard, bornAt, expiresAt, revealAt, group, owl,
--       flashAt, lungeAt, nearCull }
local mirrorSerial = 0

local function ownerKeyOf(st)
	return tostring(st.userId) .. ":" .. tostring(st.kind) .. ":" .. tostring(st.species or KIT_ID)
end

local function addMirror(fields)
	mirrorSerial += 1
	local m = fields
	m.key = m.id or ((m.castId or "?") .. "#" .. mirrorSerial)
	m.seed = hash(mirrorSerial * 3.7)
	m.w = m.w or 7
	m.h = m.h or 16
	m.bornAt = m.bornAt or worldNow()
	m.expiresAt = m.expiresAt or (m.bornAt + 8.4)
	mirrors[m.key] = m
	stats.mirrors += 1
	return m
end

local function bindMirror(m, id, expiresAt)
	if m.id == id then
		return
	end
	mirrors[m.key] = nil
	m.id, m.key = id, id
	if expiresAt then
		m.expiresAt = expiresAt
	end
	mirrors[id] = m
	stats.bound += 1
end

local function destroyMirror(m)
	if m.group then
		m.group:Destroy()
		m.group = nil
	end
	if m.owl then
		m.owl:Destroy()
		m.owl = nil
	end
	mirrors[m.key] = nil
end

local function mirrorFace(m)
	-- centre of the mirror face in world space (for glints and owl placement)
	local bottom = (m.floorY or m.position.Y) + 1.5
	return Vector3.new(m.position.X, bottom + m.h * 0.5, m.position.Z)
end

-- A move's mirrors live on their cast's clock while it runs (a Director hold or hit-stop pauses them with it), then on
-- the frozen-aware world clock shifted by the hold time that cast accumulated (m.lag, set when the cast ends).
local function mirrorNow(m)
	if m.castId and casts[m.castId] then
		return clockOf(m.castId)
	end
	return worldNow() - (m.lag or 0)
end

local mirrorBuilds = 3 -- reset each frame in step()
local mirrorTick = 0 -- frame counter for the far-mirror 20 Hz step
local function stepMirror(m, now)
	if now > m.expiresAt + 0.05 then
		destroyMirror(m)
		return
	end
	local reveal = m.revealAt or m.bornAt
	if now < reveal then
		if m.group then
			m.group:SetAlpha(1)
		end
		return
	end
	if not m.group then
		if mirrorBuilds <= 0 then
			return -- built next frame (the reveal rise starts from under the floor)
		end
		mirrorBuilds -= 1
		m.floorY = m.floorY or m.position.Y
		local meshSpecs = not m.shard and mirrorMeshSpecs(m.w, m.h)
		m.group = Group.new(meshSpecs or mirrorSpecs(m.w, m.h, m.shard), 1)
		m.meshed = meshSpecs and true or nil
		if meshSpecs then
			stats.mirrorMesh = (stats.mirrorMesh or 0) + 1
		end
		m.group:SetFloor(m.floorY)
	end
	-- Phase 5 fix: a standing mirror far from the camera (risen, not flashing, no owl, not fading) bobs at 20 Hz, not
	-- every frame; its bob is 0.35 studs and its sway 6 degrees, so the step is invisible at that distance.
	if m.group and m.settled and not m.owl and now < m.expiresAt - 0.5 and (not m.flashAt or now > m.flashAt + 0.4 or now < m.flashAt - 0.2)
		and (not m.lungeAt or now > m.lungeAt + 0.4 or now < m.lungeAt - 0.25)
		and (cameraPosition() - m.position).Magnitude > 45 and (mirrorTick + m.slotTick) % 3 ~= 0 then
		return
	end
	local rise = easeOut(window(now, reveal, reveal + 0.35), 2.2)
	m.settled = rise >= 1
	m.slotTick = m.slotTick or math.floor((m.seed or 0) * 3)
	local fade = smooth(window(now, m.expiresAt - 0.45, m.expiresAt))
	local bob = math.sin(now * 1.4 + m.seed * 6.28) * 0.35
	local sway = math.sin(now * 0.7 + m.seed * 9) * 6
	local bottom = m.floorY + 1.5 + bob - (1 - rise) * m.h * 0.6
	local frame = CFrame.lookAlong(Vector3.new(m.position.X, bottom, m.position.Z), m.facing) * rot(0, sway, 0)
	local flash = if m.flashAt then envelope(now, m.flashAt - 0.04, m.flashAt + 0.35, 0.04, 0.3) else 0
	m.group:SetRoleColor("edge", COBALT:Lerp(CORE, flash))
	m.group:PivotTo(frame)
	if m.meshed then
		m.group:SetRoleColor("glass", if m.group.camFront then GLASS_PANE else DARK)
	end
	local nearCull = m.nearCull or blocksView(m.position, m.w * 0.5 + 3)
	m.group:SetAlpha(function(_, spec)
		if nearCull and (spec.role == "face" or spec.role == "back" or spec.role == "glass") then
			return 1
		end
		if spec.role == "core" then
			return fadeTo(0.05, (1 - fade) * rise)
		end
		return fadeTo(0, (1 - fade) * rise)
	end)
	-- the reflected owl steps up to the glass when the mirror reflects a strike
	local lungeOn = if m.lungeAt then envelope(now, m.lungeAt - 0.18, m.lungeAt + 0.35, 0.12, 0.25) else 0
	if lungeOn > 0 and not m.owl then
		local uid = tonumber(string.match(tostring(m.owner or ""), "^(%-?%d+)"))
		m.owl = newOwl(math.min(m.h * 0.75, 12), uid and owlCompanion and owlCompanion(uid) or nil)
		m.owl:SetFloor(m.floorY)
	end
	if m.owl then
		if lungeOn <= 0 then
			m.owl:SetAlpha(1)
		else
			local strike = if m.lungeAt then smooth(window(now, m.lungeAt - 0.12, m.lungeAt + 0.02)) * (1 - smooth(window(now, m.lungeAt + 0.1, m.lungeAt + 0.4))) else 0
			local owlFrame = frame * CFrame.new(0, m.h * 0.08, -0.6 - strike * 2.2)
			poseOwl(m.owl, owlFrame, 0.4 + 0.6 * strike, strike)
			m.owl:SetAlpha(fadeTo(0, lungeOn * (1 - fade)))
		end
	end
end

-- ── Reflections (law 10: each drawn where the server places it) ──────────────────────────────────────
-- desc = Tokens.Describe of the reflected footprint. Drawn on the owning cast's clock at `at`.
local function drawReflection(st, mirrorPos, desc, at, mirror)
	if type(desc) ~= "table" or typeof(desc.origin) ~= "Vector3" then
		return
	end
	stats.reflections += 1
	local dir = unitFlat(typeof(desc.direction) == "Vector3" and desc.direction or (desc.origin - mirrorPos), st.direction)
	local right = rightOf(dir)
	local floorY = desc.origin.Y
	local blades = {}
	local count = if st.quality == "Reduced" then 2 else 3
	local kind = desc.kind
	for i = 1, count + 1 do
		local core = i == count + 1
		local h = mesh(st, "BeamCylinder", { material = NEON, color = if core then CORE else COBALT, outline = false, size = Vector3.new(0.6, 1, 0.6) })
		blades[i] = h
	end
	local disc = nil
	if kind == "disc" or kind == "ring" then
		disc = mesh(st, "ShockDisc", { material = NEON, color = ICE, outline = false, size = Vector3.new(2, 0.2, 2) })
	end
	local glinted = false
	local reach, halfWidth, spread
	if kind == "lane" then
		reach, halfWidth = desc.length or 50, (desc.width or 16) * 0.5
	elseif kind == "fan" then
		reach, spread = desc.radius or 24, rad((desc.angle or 120) * 0.5)
	else
		reach = desc.radius or desc.outer or 16
	end
	table.insert(st.layers, function(t)
		if t < at - 0.2 then
			for _, h in blades do
				hide(h)
			end
			return true
		end
		if not glinted and t >= at - 0.12 then
			glinted = true
			if mirror then
				mirror.flashAt, mirror.lungeAt = at, at
			end
			glint(st, if mirror then mirrorFace(mirror) else mirrorPos + UP * 8, 16)
			cue("Reflection", st, mirrorPos)
		end
		local k = easeOut(window(t, at - 0.02, at + 0.16), 2.0)
		local fade = window(t, at + 0.16, at + 0.5)
		if fade >= 1 then
			for _, h in blades do
				free(st, h)
			end
			free(st, disc)
			return false
		end
		stamp(st, "reflection", reach * (1 - fade))
		for i, h in blades do
			if h then
				local core = i == #blades
				local lane = if core then 0 else (i - (count + 1) / 2) / math.max(1, count - 1)
				local a, b
				if kind == "lane" then
					local off = right * (lane * halfWidth * 0.8)
					a = desc.origin + off
					b = desc.origin + off + dir * (reach * k)
				elseif kind == "fan" then
					local ang = if core then 0 else lane * spread * 1.6
					local d = turnFlat(dir, math.deg(ang))
					a = desc.origin
					b = desc.origin + d * (reach * 0.97 * k)
				else
					-- a disc lands where the part landed: three claw lines across it, the strike arriving from the mirror's side
					local across = unitFlat(desc.origin - mirrorPos, dir)
					local side = rightOf(across) * (lane * reach * 0.45)
					a = desc.origin - across * reach * 0.85 + side
					b = a + across * (reach * 1.7 * k)
				end
				local len = (b - a).Magnitude
				if len < 0.2 then
					hide(h)
				else
					local y = floorY + (if core then 2.4 else 1.6)
					local mid = (a + b) / 2
					local thick = if core then 0.55 else 1.1
					h:SetSize(Vector3.new(thick, len, thick * 2.2))
					h:PivotTo(CFrame.lookAlong(Vector3.new(a.X, y, a.Z), unitFlat(b - a, dir)) * rot(-90, 0, 0))
					show(h, clamp01(fade * 1.1 + (if core then 0 else 0.05)), floorY)
					local _ = mid
				end
			end
		end
		if disc then
			local r = reach * (0.55 + 0.45 * k)
			disc:SetSize(Vector3.new(2 * r, 0.25, 2 * r))
			disc:PivotTo(CFrame.new(desc.origin + UP * 0.3))
			show(disc, clamp01(0.35 + fade), floorY)
		end
		return true
	end)
end

-- Reflections predicted at acceptance (abilityKit.hook.mirror.reflect), each drawn on its part's clock.
local function scheduleReflections(st)
	local hook = st.kit.hook and st.kit.hook.mirror
	if type(hook) ~= "table" then
		return
	end
	for _, r in hook.reflect or {} do
		local part = st.partsByIndex[r.part]
		local m = mirrors[r.mirror]
		if part and type(r.footprint) == "table" then
			local key = tostring(r.mirror) .. ":" .. tostring(r.part)
			st.reflected[key] = true
			drawReflection(st, m and m.position or r.footprint.origin, r.footprint, part.at, m)
		end
	end
end

-- ── Caster sockets ───────────────────────────────────────────────────────────────────────────────
local function companionModel(userId)
	local folder = Workspace:FindFirstChild("EchowingCompanions")
	if not folder then
		return nil
	end
	for _, model in folder:GetChildren() do
		if model:IsA("Model") and model:GetAttribute("OwnerUserId") == userId and model:GetAttribute("SpeciesId") == KIT_ID then
			return model
		end
	end
	return nil
end

owlCompanion = companionModel

local function findAttachment(model, name)
	local found = model and model:FindFirstChild(name, true)
	return if found and found:IsA("Attachment") then found else nil
end

local function avatarParts(userId)
	local owner = Players:GetPlayerByUserId(userId)
	local character = owner and owner.Character
	if not character then
		return nil
	end
	return character, character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm"), character:FindFirstChild("HumanoidRootPart")
end

local function petModel(st)
	local model = st.model
	if not model or not model.Parent then
		model = companionModel(st.userId)
		st.model = model
	end
	return model
end

-- The casting point: the owl's eyes (CastOrigin between them) or the avatar's casting hand.
local function castPoint(st)
	if st.kind == "pet" then
		local socket = findAttachment(petModel(st), "CastOrigin")
		if socket then
			return socket.WorldPosition
		end
		local model = petModel(st)
		return model and model.PrimaryPart and (model.PrimaryPart.Position + UP * 3)
	end
	local _, hand = avatarParts(st.userId)
	if hand then
		return (hand.CFrame * CFrame.new(0, -hand.Size.Y * 0.4, 0)).Position
	end
	return st.origin and (st.origin + UP * 3) or nil
end

local function eyePoints(st)
	if st.kind == "pet" then
		local model = petModel(st)
		local l, r = findAttachment(model, "CastOriginL"), findAttachment(model, "CastOriginR")
		if l and r then
			return l.WorldPosition, r.WorldPosition
		end
	end
	local p = castPoint(st)
	return p, p
end

local function floorBelow(position)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = { folderFx() }
	for _, name in { "EchowingCompanions", "VfxMeshPool", "AbilityFlipbookFx", "AbilityReactionLocal", "L13BeamAnchors", "EnemyActors" } do
		local f = Workspace:FindFirstChild(name)
		if f then
			table.insert(exclude, f)
		end
	end
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(exclude, p.Character)
		end
	end
	params.FilterDescendantsInstances = exclude
	local hit = Workspace:Raycast(position + UP * 6, -UP * 40, params)
	return if hit then hit.Position else position
end

-- ── The hand mirror (avatar casts): a round mirror with a cobalt rim, held in the casting hand ───────────
local HAND_SPECS = {
	{ role = "face", className = "Part", size = Vector3.new(0.12, 1.9, 1.9), cf = CFrame.new(0, 0, -0.9), color = SILVER, material = SMOOTH, reflect = 0.6, cyl = true, kit = "RimDisc", shape = Enum.PartType.Cylinder },
	{ role = "edge", className = "Part", size = Vector3.new(0.1, 2.2, 2.2), cf = CFrame.new(0.04, 0, -0.9), color = COBALT, material = NEON, cyl = true, kit = "RimDisc", shape = Enum.PartType.Cylinder },
	{ role = "back", className = "Part", size = Vector3.new(0.12, 2.0, 2.0), cf = CFrame.new(0.1, 0, -0.9), color = DARK, material = SMOOTH, cyl = true, kit = "RimDisc", shape = Enum.PartType.Cylinder },
	{ role = "back", className = "Part", size = Vector3.new(0.3, 0.3, 0.9), cf = CFrame.new(0, 0, 0), color = DARK, material = SMOOTH },
}
local handMirrors = {} -- userId -> { group, owner castId, releasedAt }

local function handMirrorFor(st)
	local h = handMirrors[st.userId]
	if not h or not h.group then
		local g = Group.new(HAND_SPECS, 1)
		for i, spec in HAND_SPECS do
			if spec.cyl then
				g.parts[i].Shape = Enum.PartType.Cylinder
			end
		end
		h = { group = g }
		for _, p in g.parts do
			noOcc[p] = true
		end
		handMirrors[st.userId] = h
	end
	h.owner, h.releasedAt = st.castId, nil
	return h
end

local function stepHandMirror(h, now)
	local _, hand = avatarParts(h.userId or 0)
	local st = casts[h.owner]
	if st then
		_, hand = avatarParts(st.userId)
	end
	if not hand or (h.releasedAt and now > h.releasedAt) then
		h.group:Destroy()
		h.group = nil
		return false
	end
	local frame = hand.CFrame * CFrame.new(0, -hand.Size.Y * 0.45, 0) * rot(0, 90, 0)
	h.group:PivotTo(frame)
	if not h.floorAt or now - h.floorAt > 0.2 or now < h.floorAt then
		h.floorAt = now
		h.group:SetFloor(floorBelow(hand.Position).Y)
	end
	local glow = if st and st.t then envelope(st.t, st.releaseAt - 0.12, st.releaseAt + 0.3, 0.1, 0.2) else 0
	h.group:SetRoleColor("edge", COBALT:Lerp(CORE, glow))
	h.group:SetAlpha(0)
	if not st and not h.releasedAt then
		h.releasedAt = now + 0.3
	end
	return true
end

-- ── Cast performance: the AtlasPetRig owl ────────────────────────────────────────────────────────
-- Performance data is keyed by anatomical channel; CHANNELS maps each channel to an atlas articulation group, so a
-- rebuilt rig is a map edit. Model axes: -Z forward, +X right. Positive pitch raises the front of a group (head up,
-- leg forward); a wing raises with roll -a on wingL and +a on wingR; a forward sweep is yaw -a on wingL, +a on wingR.
local CHANNELS = {
	spine = "Body",
	head = "Head",
	beak = "FaceJaw",
	eyes = "Emitter",
	wingL = "WingL",
	wingR = "WingR",
	legL = "LegL",
	legR = "LegR",
	tail = "Tail",
}

local rigs = setmetatable({}, { __mode = "k" })

local function rigOf(model)
	local rig = rigs[model]
	if rig then
		return rig
	end
	local articulation = model:FindFirstChild("Articulation")
	local art = model:FindFirstChild("BlockArt")
	if not articulation or not art or not model.PrimaryPart then
		return nil
	end
	local groups, byPivot = {}, {}
	for _, pivot in articulation:GetChildren() do
		local motor = pivot:IsA("BasePart") and pivot:FindFirstChildWhichIsA("Motor6D")
		local pieces = art:FindFirstChild(pivot.Name)
		if motor and pieces then
			local g = { name = pivot.Name, pivot = pivot, parentPart = motor.Part0, pieces = {} }
			for _, part in pieces:GetChildren() do
				if part:IsA("BasePart") then
					table.insert(g.pieces, part)
				end
			end
			byPivot[pivot] = g
			table.insert(groups, g)
		end
	end
	for _, g in groups do
		g.parent = byPivot[g.parentPart]
	end
	local function depth(g)
		local d = 0
		local p = g.parent
		while p do
			d += 1
			p = p.parent
		end
		return d
	end
	table.sort(groups, function(a, b)
		return depth(a) < depth(b)
	end)
	local parts, count = {}, 0
	for _, g in groups do
		count += 1 + #g.pieces
	end
	rig = { model = model, groups = groups, byName = {}, parts = parts, frames = table.create(count), count = count }
	for _, g in groups do
		rig.byName[g.name] = g
		table.insert(parts, g.pivot)
		for _, piece in g.pieces do
			table.insert(parts, piece)
		end
	end
	rigs[model] = rig
	return rig
end

-- motion = { root = CFrame (model space, about rootPivot), rootPivot = Vector3, [channel] = CFrame }
local function applyPose(model, motion)
	local rig = rigOf(model)
	if not rig then
		return
	end
	local byGroup = {}
	for channel, cf in motion do
		local group = CHANNELS[channel]
		if group then
			byGroup[group] = if byGroup[group] then byGroup[group] * cf else cf
		end
	end
	local modelFrame = model.PrimaryPart.CFrame
	local rootDelta = CFrame.identity
	if motion.root then
		local p = CFrame.new(motion.rootPivot or Vector3.zero)
		rootDelta = modelFrame * p * motion.root * p:Inverse() * modelFrame:Inverse()
	end
	local deltas = {}
	local frames = rig.frames
	local n = 0
	for _, g in rig.groups do
		local parentDelta = if g.parent then deltas[g.parent] else rootDelta
		local m = byGroup[g.name]
		local d = parentDelta
		if m then
			local pv = g.pivot.CFrame
			local basis = CFrame.new(pv.Position) * modelFrame.Rotation
			d = parentDelta * basis * m * basis:Inverse()
		end
		deltas[g] = d
		n += 1
		frames[n] = d * g.pivot.CFrame
		for _, piece in g.pieces do
			n += 1
			frames[n] = d * piece.CFrame
		end
	end
	Workspace:BulkMoveTo(rig.parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

-- ── Skinned plan rig (rebuilt L13: Bones on one MeshPart, no Articulation) ─────────────────────────
-- Same path as AbilitySpecies/L07 (S13 / L06 bone path): the motion table the performances write (keyed by CHANNEL's
-- group names) drives the rig's Bones in the model-pivot basis. A do-block keeps the module's top-level locals low.
do
local ROOT_BONES = { "Root", "Body" }
local BONE_MAP = {
	spine = { { "Body", 1 } },
	head = { { "NeckMid", 0.4 }, { "Head", 0.6 } },
	beak = { { "Head", 0.3 } },
	eyes = { { "Head", 0.2 } },
	tail = { { "TailFan", 0.6 } },
	wingL = { { "WingL", 0.6 }, { "WristL", 0.2 } },
	wingR = { { "WingR", 0.6 }, { "WristR", 0.2 } },
	legL = { { "LegL", 0.85 }, { "FootL", -0.35 } },
	legR = { { "LegR", 0.85 }, { "FootR", -0.35 } },
}
local BONE_GAIN = 0.9
-- L13 performances key the motion table by channel (CHANNELS maps channel -> atlas group inside applyPose),
-- so the bone map is keyed by channel too.
local CHANNEL = {}
for channel in CHANNELS do
	CHANNEL[channel] = channel
end
local BodyPlanPose = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Pets"):WaitForChild("BodyPlanPose"))
local boneRigs = setmetatable({}, { __mode = "k" })

local function restWorld(bone)
	local parent = bone.Parent
	if parent and parent:IsA("Bone") then
		return restWorld(parent) * bone.CFrame
	end
	return (if parent and parent:IsA("BasePart") then parent.CFrame else CFrame.identity) * bone.CFrame
end

local function boneRigOf(model)
	local cached = boneRigs[model]
	if cached ~= nil then
		return cached or nil
	end
	if model:FindFirstChild("Articulation") or not model:FindFirstChildWhichIsA("Bone", true) then
		boneRigs[model] = false
		return nil
	end
	local bones = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Bone") then
			bones[d.Name] = d
		end
	end
	local pivotInv = model:GetPivot():Inverse()
	local species = model:GetAttribute("SpeciesId") or "L13"
	local profile = if BodyPlanPose.Has(species) then BodyPlanPose.Get(species) else nil
	local driven = {}
	for _, name in (profile and profile.drives) or {} do
		driven[name] = true
	end
	local probe = bones.FrontL or bones.HindL
	local swap = probe ~= nil and (pivotInv * restWorld(probe)).Position.X > 0
	local function named(name)
		local last = name:sub(-1)
		if swap and (last == "L" or last == "R") then
			return name:sub(1, -2) .. (if last == "L" then "R" else "L")
		end
		return name
	end
	local rig = { map = {}, touched = {}, written = {}, base = {}, swap = swap, bones = bones }
	for channel, group in CHANNEL do
		if not rig.map[group] and BONE_MAP[channel] then
			local entries = {}
			for _, target in BONE_MAP[channel] do
				local bone = bones[named(target[1])]
				if bone then
					local basis = (pivotInv * restWorld(bone)).Rotation
					table.insert(entries, { bone = bone, weight = target[2], basis = basis, inv = basis:Inverse(), driven = driven[bone.Name] == true })
				end
			end
			rig.map[group] = entries
		end
	end
	for _, name in ROOT_BONES do
		local bone = bones[name]
		if bone then
			rig.root = { bone = bone, rest = pivotInv * restWorld(bone), driven = driven[name] == true }
			break
		end
	end
	-- The atlas body turned its root about PrimaryPart (the body centre); the rig's pivot is at the feet, so a root
	-- motion without rootPivot turns about the same body centre here (the E cartwheel, the M1 spin, the F screw).
	rig.rootPivot = if model.PrimaryPart then (pivotInv * model.PrimaryPart.CFrame).Position else Vector3.zero
	boneRigs[model] = rig
	L13.BoneRig = rig -- Studio check: L13.BoneRig.map / .swap
	return rig
end

-- PetController (Character + 1) rewrites driven bones every frame; if it skipped one (culled, frozen), its Transform
-- still equals what this wrote last frame, so the delta composes onto last frame's base instead of accumulating.
-- b56 lead (10 Dec, from L04 p2): Bone.Transform reads back in single precision, so "still holds what this wrote last
-- frame" is a tolerance test, never == (an exact test let a skipped driven bone compound its delta every frame).
local function sameFrame(a, b)
	if (a.Position - b.Position).Magnitude > 1e-3 then
		return false
	end
	local _, angle = a:ToObjectSpace(b):ToAxisAngle()
	return math.abs(angle) < 1e-3
end
local atlasApplyPose = applyPose
local function applyBonePose(model, motion)
	local rig = boneRigOf(model)
	if not rig then
		return atlasApplyPose(model, motion)
	end
	local acc, isDriven = {}, {}
	local function add(bone, driven, l)
		acc[bone] = if acc[bone] then acc[bone] * l else l
		isDriven[bone] = driven
	end
	if motion.root and rig.root then
		local p = CFrame.new(rig.rootPivot + (motion.rootPivot or Vector3.zero))
		local rest = rig.root.rest
		add(rig.root.bone, rig.root.driven, rest:Inverse() * (p * motion.root * p:Inverse()) * rest)
	end
	for group, cf in motion do
		local entries = rig.map[group]
		if entries and typeof(cf) == "CFrame" then
			local axis, angle = cf:ToAxisAngle()
			for _, e in entries do
				local delta = if angle == 0 then CFrame.identity else CFrame.fromAxisAngle(axis, angle * e.weight * BONE_GAIN)
				add(e.bone, e.driven, e.inv * delta * e.basis)
			end
		end
	end
	for bone, l in acc do
		if isDriven[bone] then
			local cur = bone.Transform
			if rig.written[bone] and sameFrame(cur, rig.written[bone]) then
				cur = rig.base[bone]
			end
			rig.base[bone] = cur
			local out = cur * l
			bone.Transform = out
			rig.written[bone] = out
		else
			bone.Transform = l
		end
		rig.touched[bone] = isDriven[bone]
	end
	for bone, driven in rig.touched do
		if not acc[bone] then
			if driven then
				if rig.written[bone] and sameFrame(bone.Transform, rig.written[bone]) then
					bone.Transform = rig.base[bone]
				end
			else
				bone.Transform = CFrame.identity
			end
			rig.touched[bone], rig.written[bone], rig.base[bone] = nil, nil, nil
		end
	end
end
-- b56 lead (10 Dec, phase 3): root travel carries what PetController hangs on the pet. PetController (Character + 1)
-- places the name plate and pen sign (BillboardGuis on the model, adorned to PrimaryPart) and the HoverShadow (a part in
-- the companions folder under the model pivot) every frame; the bones move only the skin, so a long motion.root (S58's
-- Q flight, L07's E cartwheel) left them behind. This runs after the pose (Character + 2): the labels get the root's
-- world translation added to their mount offset, the shadow its ground-plane part. Offsets reset when the root returns
-- to rest, including on the release call when a cast ends.
local carried = setmetatable({}, { __mode = "k" })
local function carryAttached(model, motion)
	local root = motion.root
	local off = if root then root.Position else Vector3.zero
	local st = carried[model]
	if not st then
		if off.Magnitude < 1e-3 then
			return
		end
		st = { labels = {} }
		for _, g in model:GetChildren() do
			if g:IsA("BillboardGui") then
				st.labels[g] = g.StudsOffsetWorldSpace
			end
		end
		carried[model] = st
	end
	if off.Magnitude < 1e-3 then
		-- Back at rest: restore the exact mount offsets (not base + a sub-millistud remainder) and stop carrying.
		for g, base in st.labels do
			if g.Parent == model then
				g.StudsOffsetWorldSpace = base
			end
		end
		carried[model] = nil
		return
	end
	local pivot = model:GetPivot()
	local world = pivot:VectorToWorldSpace(off)
	for g, base in st.labels do
		if g.Parent == model then
			-- StudsOffsetWorldSpace is drawn in the Adornee's rotation, not world axes (checks-p3 offset probe).
			local a = g.Adornee
			g.StudsOffsetWorldSpace = base + (if a and a:IsA("BasePart") then a.CFrame:VectorToObjectSpace(world) else world)
		end
	end
	local sh = st.shadow
	if not (sh and sh.Parent and sh.Parent == model.Parent) then
		sh = nil
		local folder = model.Parent
		if folder then
			local p = pivot.Position
			for _, c in folder:GetChildren() do
				if c.Name == "HoverShadow" and c:IsA("BasePart") then
					local d = c.Position - p
					if math.abs(d.X) < 0.1 and math.abs(d.Z) < 0.1 then
						sh = c
						break
					end
				end
			end
		end
		st.shadow = sh
	end
	if sh then
		sh.CFrame = sh.CFrame + Vector3.new(world.X, 0, world.Z)
	end
end
local poseBonesOnly = applyBonePose
applyBonePose = function(model, motion)
	poseBonesOnly(model, motion)
	if boneRigOf(model) then
		carryAttached(model, motion)
	end
end
applyPose = function(model, motion)
	-- the atlas path lifts the body by motion.lift; fold it into the root so the bones rise too
	if boneRigOf(model) and motion.lift and motion.lift ~= 0 then
		motion.root = CFrame.new(0, motion.lift, 0) * (motion.root or CFrame.identity)
		motion.lift = nil
	end
	applyBonePose(model, motion)
end

-- Posed sockets: a Bone's WorldPosition is its rest pose, TransformedWorldCFrame is the animated one.
local keepFindAttachment = findAttachment
findAttachment = function(model, name)
	local found = model and model:FindFirstChild(name, true)
	if found and found:IsA("Bone") then
		local cf = found.TransformedWorldCFrame
		return { WorldPosition = cf.Position, WorldCFrame = cf }
	end
	return keepFindAttachment(model, name)
end

-- The steel and hidden forms on the one skinned MeshPart: a pseudo atlas rig of that part.
local skins = setmetatable({}, { __mode = "k" })
local atlasRigOf = rigOf
rigOf = function(model)
	if not boneRigOf(model) then
		return atlasRigOf(model)
	end
	local skin = skins[model]
	if not skin then
		local parts = {}
		for _, d in model:GetDescendants() do
			if d:IsA("MeshPart") and d:FindFirstChildWhichIsA("Bone") then
				table.insert(parts, d)
			end
		end
		skin = { model = model, groups = { { name = "__skin", pieces = parts } }, byName = {}, parts = parts, count = #parts }
		skins[model] = skin
	end
	return skin
end

end


local function poseAdd(motion, channel, cf, w)
	if w <= 0.001 then
		return
	end
	local part = CFrame.identity:Lerp(cf, math.min(w, 1.5))
	motion[channel] = if motion[channel] then motion[channel] * part else part
end

local function lift(motion, y, pitch)
	motion.rootPivot = Vector3.new(0, 0, 0)
	motion.root = (motion.root or CFrame.identity) * CFrame.new(0, y, 0) * rot(pitch or 0, 0, 0)
end

local function wings(motion, raise, sweep, w)
	poseAdd(motion, "wingL", rot(0, -sweep, -raise), w)
	poseAdd(motion, "wingR", rot(0, sweep, raise), w)
end

local function phases(t, w0, r, ext, rec)
	local lead = math.min(0.12, (r - w0) * 0.4)
	local load = smooth(window(t, w0, r - lead))
	local strike = smooth(window(t, r - lead, r + ext))
	local recover = smooth(window(t, r + ext, r + ext + rec))
	return load * (1 - strike), strike * (1 - recover), recover
end

-- ── Cast state ───────────────────────────────────────────────────────────────────────────────────
local function newState(payload)
	local kit = payload.abilityKit
	local caster = kit.caster or {}
	local st = {
		castId = payload.castId,
		kit = kit,
		slot = kit.slot,
		beat = kit.beat,
		finisher = kit.finisher == true,
		kind = caster.kind or (if payload.actor == "Player" then "avatar" else "pet"),
		userId = caster.userId or payload.ownerId,
		species = caster.species or kit.speciesId,
		windupAt = kit.windupAt or payload.acceptedAt,
		releaseAt = kit.releaseAt or payload.releaseAt,
		contactAt = kit.contactAt or kit.releaseAt,
		tailUntil = kit.tailUntil or (kit.releaseAt + 1),
		footprint = kit.footprint,
		parts = kit.parts or {},
		partsByIndex = {},
		movement = kit.movement,
		origin = payload.origin,
		direction = unitFlat(payload.aim and payload.origin and (payload.aim - payload.origin) or -Vector3.zAxis),
		aim = payload.aim,
		meshes = {},
		flips = {},
		layers = {},
		own = {},
		reflected = {},
		quality = "Full",
		started = clockOf(payload.castId),
	}
	for _, part in st.parts do
		st.partsByIndex[part.index] = part
	end
	if typeof(kit.footprint) == "table" and typeof(kit.footprint.direction) == "Vector3" then
		st.direction = unitFlat(kit.footprint.direction, st.direction)
	end
	st.ownerKey = ownerKeyOf(st)
	return st
end

local function addLayer(st, fn)
	table.insert(st.layers, fn)
end

local function finishState(st)
	if st.done then
		return
	end
	st.done = true
	for h in st.meshes do
		pcall(function()
			h:Release()
		end)
	end
	table.clear(st.meshes)
	for _, h in st.flips do
		stopFlip(h)
	end
	for _, a in st.attachments or {} do
		a:Destroy()
	end
	for _, g in st.own do
		g:Destroy()
	end
	table.clear(st.own)
	if st.onFinish then
		pcall(st.onFinish)
	end
	st.lag = worldNow() - (st.t or clockOf(st.castId))
	for _, m in mirrors do
		if m.castId == st.castId then
			m.lag = st.lag
		end
	end
	casts[st.castId] = nil
end

local function ownGroup(st, g)
	table.insert(st.own, g)
	return g
end

-- Footprint helpers (Tokens.Describe tables from the server).
local function partFootprint(st, index)
	local fp = st.footprint
	if type(fp) == "table" and fp.kind == "multi" and fp.parts then
		return fp.parts[index] or fp.parts[1]
	end
	return fp
end

-- The server's `plant at = "ring"` points (AbilityMechanics plantPoints), for predicting where mirrors stand.
local function ringPoints(fp, count, ringRadius, phase, fallback)
	local dir = unitFlat(fp.direction or fallback or -Vector3.zAxis)
	local side = Vector3.new(-dir.Z, 0, dir.X)
	local centre = fp.origin
	local points = {}
	for i = 0, count - 1 do
		local a = rad(phase or 0) + i * 2 * math.pi / count
		points[i + 1] = centre + (dir * math.cos(a) + side * math.sin(a)) * ringRadius
	end
	return points
end

-- Near-arc cull: a tall opaque piece standing between the follow camera and the pack is drawn as its lit frame only.
local function nearArc(centre, point, casterPos, limitDeg)
	local toCaster = unitFlat(casterPos - centre)
	local toPoint = unitFlat(point - centre)
	return toCaster:Dot(toPoint) > math.cos(rad(limitDeg or 50))
end

local function casterFloor(st)
	if st.kind == "pet" then
		local model = petModel(st)
		if model and model.PrimaryPart then
			return floorBelow(model.PrimaryPart.Position)
		end
	end
	local _, _, root = avatarParts(st.userId)
	if root then
		return floorBelow(root.Position)
	end
	return st.origin or Vector3.zero
end

-- ── Move scripts ─────────────────────────────────────────────────────────────────────────────────
local Moves = {}

-- A vertical talon rake (pooled ClawCut3, three claw lines) swept across `centre`, facing the camera side.
local function rake(st, centre, dir, height, width, t0, t1, side, color, poolId)
	local outer = mesh(st, "ClawCut3", { material = NEON, color = color or COBALT, outline = true, outlineColor = DEEP, size = Vector3.new(width, height, 0.4) }, poolId)
	local inner = mesh(st, "ClawCut3", { material = NEON, color = CORE, outline = false, size = Vector3.new(width * 0.8, height * 0.82, 0.3) }, poolId)
	local haze = mesh(st, "ClawCut3", { material = SMOOTH, color = DEEP, outline = false, transparency = 0.5, size = Vector3.new(width * 1.25, height * 1.15, 0.2) }, poolId)
	local floorY = centre.Y
	return function(t)
		if t < t0 - 0.02 then
			hide(outer)
			hide(inner)
			hide(haze)
			return true
		end
		local k = easeOut(window(t, t0, t0 + (t1 - t0) * 0.45), 2.2)
		local fade = window(t, t0 + (t1 - t0) * 0.45, t1)
		if fade >= 1 then
			free(st, outer)
			free(st, inner)
			free(st, haze)
			return false
		end
		local right = rightOf(dir)
		local sweep = (k - 0.5) * width * 0.9 * (side or 1)
		local pos = centre + right * sweep + UP * (height * 0.5 + 0.6)
		local frame = CFrame.lookAlong(pos, -dir) * rot(0, 0, (side or 1) * (18 - 36 * k))
		for _, pair in { { outer, 0.0 }, { inner, 0.05 }, { haze, 0.5 } } do
			local h = pair[1]
			if h then
				h:PivotTo(frame * CFrame.new(0, 0, if h == haze then 0.4 else (if h == inner then -0.1 else 0)))
				show(h, clamp01(pair[2] + fade * (1 - pair[2]) * 1.05), floorY)
			end
		end
		stamp(st, "rake", height * width * (1 - fade))
		return true
	end
end

-- M1 · Reflected strike. Beat 1: right talon rake, a silver crescent of three claw lines 9 tall across the short fan.
-- Beat 2: two black-glass afterimage owls rake the lane from both flanks. Beat 3 (finisher): a hand mirror snaps up
-- at the flank, the reflected owl bursts out of it and both rake across the fan, 14 tall. The nearest live mirror's
-- reflection is drawn by the reflection layer on the same part clock.
function Moves.M1(st)
	local beat = st.beat or 1
	local fp = st.footprint or {}
	local origin = typeof(fp.origin) == "Vector3" and fp.origin or (st.origin or Vector3.zero)
	local dir = unitFlat(fp.direction or st.direction, st.direction)
	local right = rightOf(dir)
	local finisher = st.finisher
	local contact = st.contactAt
	local fadeEnd = math.min(st.tailUntil, contact + (if finisher then 0.45 else 0.3))
	if beat == 1 then
		local r = fp.radius or 26
		addLayer(st, rake(st, origin + dir * r * 0.55, dir, 11, r * 1.25, st.releaseAt, fadeEnd, -1, COBALT))
	elseif beat == 2 then
		local len = fp.length or 42
		local w = fp.width or 13.6
		for _, s in { -1, 1 } do
			local owl = ownGroup(st, newOwl(9, petModel(st)))
			owl:SetFloor(origin.Y)
			addLayer(st, function(t)
				local appear = envelope(t, st.windupAt, fadeEnd, 0.08, 0.15)
				if appear <= 0 then
					owl:SetAlpha(1)
					return t < fadeEnd
				end
				local run = easeOut(window(t, st.releaseAt - 0.04, contact + 0.18), 1.8)
				local pos = origin + right * (s * w * 0.42) + dir * (len * (0.08 + 0.55 * run))
				local strike = envelope(t, st.releaseAt - 0.05, contact + 0.22, 0.06, 0.12)
				poseOwl(owl, CFrame.lookAlong(pos + UP * 0.4, dir), 0.3 + 0.7 * strike, strike)
				owl:SetAlpha(fadeTo(0, appear))
				stamp(st, "afterimage", 9 * appear)
				return t < fadeEnd + 0.05
			end)
			addLayer(st, rake(st, origin + right * (s * w * 0.32) + dir * len * 0.5, dir, 9, w * 0.62, contact - 0.02, fadeEnd, s, COBALT))
		end
	else
		-- finisher: the hand mirror at the flank and the reflected owl bursting out of it
		local r = fp.radius or 32
		local spot = origin + right * (r * 0.42) + dir * (r * 0.18)
		local face = unitFlat(-right + dir * 0.4)
		local pane = ownGroup(st, Group.new(mirrorSpecs(6, 14, false), 1))
		pane:SetFloor(origin.Y)
		local owl = ownGroup(st, newOwl(12, petModel(st)))
		owl:SetFloor(origin.Y)
		local shattered = false
		addLayer(st, function(t)
			local up = easeOut(window(t, st.windupAt, st.windupAt + 0.15), 2.4)
			local gone = t >= contact + 0.06
			if not gone and t >= st.windupAt then
				pane:PivotTo(CFrame.lookAlong(spot + UP * (1 - up) * -10 + UP * 0.8, face))
				pane:SetAlpha(fadeTo(0, up))
			else
				pane:SetAlpha(1)
			end
			if gone and not shattered then
				shattered = true
				speciesBurst(st, "GlassShatter", { at = cameraFacing(spot + UP * 7), size = 34, lifetime = 0.9, color = TINT_SILVER })
				cue("PaneShatter", st, spot)
			end
			local strike = smooth(window(t, st.releaseAt - 0.08, contact + 0.05))
			local out = envelope(t, st.releaseAt - 0.2, fadeEnd, 0.08, 0.2)
			if out > 0 then
				local pos = spot + face * (1 + strike * 7)
				poseOwl(owl, CFrame.lookAlong(pos + UP * 0.4, face), 0.5 + 0.5 * strike, strike)
				owl:SetAlpha(fadeTo(0, out))
			else
				owl:SetAlpha(1)
			end
			stamp(st, "handMirror", 14 * up * (if gone then 0 else 1))
			return t < fadeEnd + 0.05
		end)
		addLayer(st, rake(st, origin + dir * r * 0.5, dir, 14, r * 1.2, contact - 0.02, fadeEnd, -1, COBALT))
		addLayer(st, rake(st, origin + dir * r * 0.5 + right * 2, turnFlat(dir, 25), 13, r * 1.0, contact + 0.02, fadeEnd, 1, SILVER))
	end
	-- performance: the owl's talons carry each rake (beat 1 right foot, beat 2 left, finisher both with a wing beat)
	st.perform = function(t, motion)
		local load, strike, recover = phases(t, st.windupAt, st.releaseAt, 0.14, 0.2)
		local side = if beat == 2 then -1 else 1
		local leg = if beat == 2 then "legL" else "legR"
		poseAdd(motion, "spine", rot(-14, side * 10, 0), load)
		poseAdd(motion, "spine", rot(12, -side * 12, 0), strike)
		poseAdd(motion, "head", rot(-10, -side * 15, 0), load + strike)
		poseAdd(motion, leg, rot(-30, 0, 0), load)
		poseAdd(motion, leg, rot(70, 0, side * 10), strike)
		if finisher then
			poseAdd(motion, "legL", rot(70, 0, -10), strike)
			wings(motion, 55, 20, load)
			wings(motion, -25, -35, strike)
			lift(motion, 1.2 * (load + strike), 0)
		else
			wings(motion, 30, 10, load)
			wings(motion, 5, -20, strike)
		end
		poseAdd(motion, "tail", rot(15, 0, 0), strike)
		local _ = recover
	end
end

-- E · Hall of mirrors. Six mirrors 16 tall rise round the disc. The owl rises 8 studs and one beam from its eyes
-- enters the first mirror and bounces between all six, drawing a hexagram (two triangles joined through the centre).
-- When the star closes the disc is struck and a reflected column 28 tall rises from the star's centre.
local STAR_PATH = { 0, 2, 4, 0, 3, 5, 1, 3 } -- offsets from the first mirror (two triangles joined through the centre)

function Moves.E(st)
	local fp = st.footprint or {}
	local centre = typeof(fp.origin) == "Vector3" and fp.origin or (st.aim or st.origin)
	local reduced = st.quality == "Reduced"
	local points = ringPoints(fp, 6, 20, 30, st.direction)
	local casterPos = st.origin or casterFloor(st)
	-- the first mirror: the one nearest the caster (the eye beam angles forward and down into it, never end-on)
	local first, best = 1, math.huge
	local ms = {}
	for i, p in points do
		local floor = floorBelow(p)
		ms[i] = addMirror({
			castId = st.castId, owner = st.ownerKey, position = floor, floorY = floor.Y,
			facing = unitFlat(centre - floor), w = 7, h = 16,
			bornAt = st.windupAt + 0.05 + (i - 1) * 0.05, expiresAt = st.contactAt + 8.2, pending = true,
		})
		local d = flat(floor - casterPos).Magnitude
		if d < best then
			first, best = i, d
		end
	end
	local function mirrorAt(k)
		return ms[((first - 1 + k) % 6) + 1]
	end
	local beamY = 9.5
	local function node(m)
		return Vector3.new(m.position.X, m.floorY + beamY, m.position.Z)
	end
	local beamAt = st.releaseAt - 0.55 -- the eye beam enters the first mirror
	local segStart = beamAt + 0.06
	local segTime = math.max(0.04, (st.releaseAt - 0.02 - segStart) / (#STAR_PATH - 1))
	local segments = {}
	for k = 1, #STAR_PATH - 1 do
		segments[k] = {
			a = mirrorAt(STAR_PATH[k]), b = mirrorAt(STAR_PATH[k + 1]),
			t0 = segStart + (k - 1) * segTime,
			outer = mesh(st, "BeamCylinder", { material = NEON, color = COBALT, outline = false, size = Vector3.new(1.6, 1, 1.6) }),
			core = mesh(st, "BeamCylinder", { material = NEON, color = CORE, outline = false, size = Vector3.new(0.7, 1, 0.7) }),
			haze = if reduced then nil else mesh(st, "BeamCylinder", { material = SMOOTH, color = DEEP, outline = false, transparency = 0.55, size = Vector3.new(3.2, 1, 3.2) }),
		}
	end
	local eyeBeam = {
		outer = mesh(st, "BeamCylinder", { material = NEON, color = COBALT, outline = false, size = Vector3.new(1.3, 1, 1.3) }),
		core = mesh(st, "BeamCylinder", { material = NEON, color = CORE, outline = false, size = Vector3.new(0.6, 1, 0.6) }),
	}
	local column = mesh(st, "PillarColumn", { material = NEON, color = COBALT, outline = false, size = Vector3.new(7, 28, 7) })
	local columnCore = mesh(st, "PillarColumn", { material = NEON, color = CORE, outline = false, size = Vector3.new(3, 28, 3) })
	local columnHaze = mesh(st, "PillarColumn", { material = SMOOTH, color = DEEP, outline = false, transparency = 0.5, size = Vector3.new(12, 30, 12) })
	local ring = mesh(st, "ShockDisc", { material = NEON, color = ICE, outline = false, size = Vector3.new(4, 0.3, 4) })
	local glinted = {}
	local contacted = false
	local floorY = centre.Y
	local function placeBeam(h, a, b, width, alpha)
		if not h then
			return
		end
		local len = (b - a).Magnitude
		if len < 0.1 then
			hide(h)
			return
		end
		h:SetSize(Vector3.new(width, len, width))
		h:PivotTo(CFrame.lookAlong(a, (b - a).Unit) * rot(-90, 0, 0))
		show(h, alpha, floorY)
	end
	addLayer(st, function(t)
		local endAt = st.contactAt + 0.55
		local flare = envelope(t, st.contactAt - 0.03, st.contactAt + 0.3, 0.03, 0.27)
		local fadeAll = window(t, st.contactAt + 0.15, endAt)
		-- the eye beam: from the eyes into the first mirror at release
		local eyeL, eyeR = eyePoints(st)
		local eye = if eyeL and eyeR then (eyeL + eyeR) / 2 else (castPoint(st) or casterPos + UP * 8)
		local firstNode = node(mirrorAt(0))
		if t >= beamAt and t < endAt then
			local k = easeOut(window(t, beamAt, beamAt + 0.06), 2)
			local b = eye:Lerp(firstNode, k)
			placeBeam(eyeBeam.outer, eye, b, 1.3 + flare, clamp01(fadeAll))
			placeBeam(eyeBeam.core, eye, b, 0.6 + flare * 0.6, clamp01(fadeAll))
			stamp(st, "eyeBeam", (b - eye).Magnitude)
		else
			hide(eyeBeam.outer)
			hide(eyeBeam.core)
		end
		-- the star: each bounce lights the next segment
		for k, seg in segments do
			if t < seg.t0 or t > endAt then
				hide(seg.outer)
				hide(seg.core)
				hide(seg.haze)
			else
				local a, b = node(seg.a), node(seg.b)
				local grow = easeOut(window(t, seg.t0, seg.t0 + segTime), 1.6)
				local tip = a:Lerp(b, grow)
				placeBeam(seg.outer, a, tip, 1.6 + flare * 1.2, clamp01(fadeAll))
				placeBeam(seg.core, a, tip, 0.7 + flare * 0.7, clamp01(fadeAll))
				placeBeam(seg.haze, a, tip, 3.6, clamp01(0.55 + fadeAll * 0.45))
				stamp(st, "star", (tip - a).Magnitude)
				if not glinted[k] then
					glinted[k] = true
					seg.a.flashAt = seg.t0
					glint(st, node(seg.a), 12)
					cue("Bounce", st, node(seg.a))
				end
			end
		end
		if t >= st.contactAt and not contacted then
			contacted = true
			speciesBurst(st, "GlassShatter", { at = cameraFacing(centre + UP * 2), size = 48, lifetime = 1.0, color = TINT })
			burst(st, "Energy", "RingPulse", { at = CFrame.new(centre + UP * 0.5) * rot(90, 0, 0), size = 44, lifetime = 0.6, brightness = 1.6 })
			if not reduced then
				burst(st, "Energy", "SparkShower", { at = CFrame.new(centre + UP * 14), size = 24, lifetime = 0.7 })
			end
			for _, m in ms do
				m.lungeAt = st.contactAt
				m.flashAt = st.contactAt
			end
			cue("StarClose", st, centre)
		end
		-- the reflected column rising from the star's centre
		local rise = easeOut(window(t, st.contactAt - 0.02, st.contactAt + 0.12), 2.4)
		local colFade = window(t, st.contactAt + 0.35, st.tailUntil - 0.1)
		if t >= st.contactAt - 0.02 and colFade < 1 then
			local h = 28 * rise
			for _, pair in { { column, 7, 0.05 }, { columnCore, 3, 0 }, { columnHaze, 12, 0.5 } } do
				local m = pair[1]
				if m then
					local wdt = pair[2] * (1 + 0.4 * flare)
					m:SetSize(Vector3.new(wdt, math.max(0.5, h), wdt))
					m:PivotTo(CFrame.new(centre))
					show(m, clamp01(pair[3] + colFade * (1 - pair[3])), floorY)
				end
			end
			stamp(st, "column", h * (1 - colFade))
		else
			hide(column)
			hide(columnCore)
			hide(columnHaze)
		end
		if ring then
			if t >= st.contactAt then
				local k = easeOut(window(t, st.contactAt, st.contactAt + 0.4), 2.2)
				local r = 4 + 18 * k
				ring:SetSize(Vector3.new(2 * r, 0.3, 2 * r))
				ring:PivotTo(CFrame.new(centre + UP * 0.25))
				show(ring, clamp01(0.2 + k * 0.8), floorY)
			else
				hide(ring)
			end
		end
		return t < st.tailUntil
	end)
	-- performance: rise on spread wings, the head tips down to aim the eyes, a wing beat at release, settle in the tail
	st.perform = function(t, motion)
		local rise = smooth(window(t, st.windupAt, st.releaseAt - 0.55)) * (1 - smooth(window(t, st.contactAt + 0.3, st.tailUntil)))
		local beat = envelope(t, st.releaseAt - 0.6, st.releaseAt + 0.25, 0.1, 0.2)
		lift(motion, 8 * rise, -6 * rise)
		wings(motion, 60 * rise - 50 * beat, 10 * rise, 1)
		poseAdd(motion, "head", rot(-28, 0, 0), rise)
		poseAdd(motion, "beak", rot(-12, 0, 0), beat)
		poseAdd(motion, "legL", rot(-35, 0, 0), rise)
		poseAdd(motion, "legR", rot(-35, 0, 0), rise)
		poseAdd(motion, "tail", rot(-20, 0, 0), rise)
		poseAdd(motion, "spine", rot(-8, 0, 0), beat)
	end
end

-- F · Through the glass. A mirror rises in front of the owl and it dives in; it bursts out of another mirror behind the
-- pack (or the live mirror nearest the target) in a spray of mirror shards that tears back through the pack along the
-- lane toward where it stepped in.
function Moves.F(st)
	local move = st.movement or {}
	local from = typeof(move.from) == "Vector3" and move.from or casterFloor(st)
	local to = typeof(move.to) == "Vector3" and move.to or (from + st.direction * 40)
	local dir = unitFlat(to - from, st.direction)
	local fp = st.footprint or {}
	local laneDir = -unitFlat(fp.direction or dir, dir) -- the spray travels back from the exit toward the entry
	local laneLen = math.min(fp.length or 70, flat(to - from).Magnitude + 2)
	local laneWidth = fp.width or 20
	local exitId = st.kit.hook and st.kit.hook.mirror and st.kit.hook.mirror.exit
	local reduced = st.quality == "Reduced"
	local entry = addMirror({
		castId = st.castId, owner = st.ownerKey, position = from, floorY = from.Y, facing = -dir, w = 7, h = 14,
		bornAt = st.windupAt, expiresAt = st.contactAt + 8.2, pending = true,
	})
	local exit = exitId and mirrors[exitId] or nil
	if not exit then
		exit = addMirror({
			castId = st.castId, owner = st.ownerKey, position = to, floorY = to.Y, facing = -dir, w = 7, h = 14,
			bornAt = st.releaseAt - 0.12, expiresAt = st.contactAt + 8.2, pending = true,
		})
	end
	local shards = {}
	local count = if reduced then 8 else 16
	for i = 1, count do
		local core = i % 3 == 0
		local black = i % 3 == 1
		shards[i] = {
			h = mesh(st, "Shard", { material = if black then SMOOTH else NEON, color = if core then CORE elseif black then DARK else COBALT, outline = not core, outlineColor = DEEP, size = Vector3.new(1.1, 5.2, 1.3) }),
			side = (hash(i * 1.7 + (tonumber(st.castId) or 0) % 97) - 0.5) * 2,
			height = 2 + 10 * hash(i * 2.3 + 1),
			speed = 0.8 + 0.4 * hash(i * 3.1),
			spin = (hash(i * 5.3) - 0.5) * 720,
		}
	end
	local hazeSheet = mesh(st, "StreakSheaf", { material = SMOOTH, color = DARK, outline = false, transparency = 0.35, size = Vector3.new(laneWidth * 0.7, 6, laneLen * 0.5) })
	local burstDone, entered = false, false
	local floorY = to.Y
	addLayer(st, function(t)
		if t >= st.releaseAt - 0.03 and not entered then
			entered = true
			entry.flashAt = st.releaseAt
			glint(st, mirrorFace(entry), 8)
			cue("StepIn", st, from)
		end
		if t >= st.contactAt - 0.02 and not burstDone then
			burstDone = true
			exit.flashAt = st.contactAt
			speciesBurst(st, "GlassShatter", { at = cameraFacing(to + UP * 6), size = 44, lifetime = 1.0, color = TINT_SILVER })
			burst(st, "Impact", "SpeedCone", { at = CFrame.lookAlong(to + UP * 5, laneDir), size = 26, lifetime = 0.4 })
			cue("BurstOut", st, to)
		end
		local k0 = st.contactAt - 0.02
		local fade = window(t, st.contactAt + 0.3, st.tailUntil)
		for i, s in shards do
			local h = s.h
			if h then
				if t < k0 or fade >= 1 then
					hide(h)
				else
					local u = easeOut(window(t, k0, k0 + 0.3 / s.speed), 1.6)
					-- the spray tears back over the pack and stops well short of the follow camera behind the exit
					local along = laneLen * 0.45 * u + 1.5
					local y = s.height * (1 - 0.5 * u) + 1
					local pos = to + laneDir * along + rightOf(laneDir) * (s.side * laneWidth * 0.45) + UP * y
					h:PivotTo(CFrame.lookAlong(pos, laneDir) * rot(-90, 0, 0) * rot(0, (t - k0) * s.spin, 0))
					show(h, clamp01(fade * 1.2), floorY)
					if i == 1 then
						stamp(st, "shardSpray", along)
					end
				end
			end
		end
		if hazeSheet then
			if t >= k0 and fade < 1 then
				local u = easeOut(window(t, k0, k0 + 0.3), 1.6)
				hazeSheet:SetSize(Vector3.new(laneWidth * 0.6, 4, math.max(1, laneLen * 0.6 * u)))
				hazeSheet:PivotTo(CFrame.lookAlong(to + laneDir * (laneLen * 0.3 * u) + UP * 2, laneDir))
				show(hazeSheet, clamp01(0.35 + fade * 0.65), floorY)
			else
				hide(hazeSheet)
			end
		end
		return t < st.tailUntil
	end)
	-- performance: crouch and fold the wings back, dive in (the blink), burst out spread with talons forward
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, st.releaseAt))
		local out = envelope(t, st.contactAt - 0.05, st.tailUntil, 0.05, 0.4)
		local before = if t < st.releaseAt + 0.06 then 1 else 0
		poseAdd(motion, "spine", rot(-24, 0, 0), load * before)
		poseAdd(motion, "head", rot(-18, 0, 0), load * before)
		wings(motion, -15, -40, load * before)
		wings(motion, 70, 15, out)
		poseAdd(motion, "legL", rot(60, 0, 0), out)
		poseAdd(motion, "legR", rot(60, 0, 0), out)
		poseAdd(motion, "spine", rot(14, 0, 0), out)
		poseAdd(motion, "tail", rot(25, 0, 0), out)
	end
end

-- R · Trapped. A mirror slab hangs 22 studs over the pack, face down, and falls flat on it; it unfolds into a mirror box
-- 16 tall whose cracks spread as the trapped pack pounds on the glass. Stun. It shatters.
function Moves.R(st)
	local fp = st.footprint or {}
	local centre = typeof(fp.origin) == "Vector3" and fp.origin or (st.aim or st.origin)
	local radius = fp.radius or 16
	local half = math.min(11, radius * 0.69) -- box corners stay inside the disc (half-diagonal 15.6 of 16)
	local wallH = 20
	local dir = unitFlat(fp.direction or st.direction, st.direction)
	local right = rightOf(dir)
	local floorY = centre.Y
	local reduced = st.quality == "Reduced"
	local slab = ownGroup(st, Group.new(mirrorSpecs(2 * half, 2 * half, false), 1))
	slab:SetFloor(floorY)
	local walls = {}
	local normals = { dir, -dir, right, -right } -- outward normals; [2] faces the caster (near wall)
	for i, n in normals do
		local g = ownGroup(st, Group.new(mirrorSpecs(2 * half, wallH, false), 1))
		g:SetFloor(floorY)
		walls[i] = { g = g, n = n, near = i == 2 }
	end
	local cracks = {}
	for i = 1, (if reduced then 2 else 4) do
		cracks[i] = mesh(st, "CrackPlane", { material = NEON, color = CORE, outline = false, size = Vector3.new(6, 6, 0.2) })
	end
	local shatterAt = st.contactAt + 1.15
	local shattered, landed = false, false
	addLayer(st, function(t)
		-- the hanging and falling slab
		local appear = easeOut(window(t, st.windupAt, st.windupAt + 0.25), 2)
		local fall = easeIn(window(t, st.contactAt - 0.32, st.contactAt), 2.2)
		if t < st.contactAt then
			local y = floorY + 22 - 21 * fall
			local spin = (t - st.windupAt) * 30 * (1 - fall)
			slab:PivotTo(CFrame.new(centre.X, y, centre.Z) * rot(0, spin, 0) * rot(90, 0, 0) * CFrame.new(0, -half, 0))
			slab:SetAlpha(fadeTo(0, appear))
			stamp(st, "slab", (22 - 21 * fall) * appear)
		else
			slab:SetAlpha(1)
		end
		if t >= st.contactAt and not landed then
			landed = true
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(centre + UP * 0.3), size = radius * 2, lifetime = 0.6 })
			glint(st, centre + UP * 6, 20)
			cue("CageSlam", st, centre)
		end
		-- the walls unfold from the slab's edges and stand as a mirror box
		local stand = easeOut(window(t, st.contactAt, st.contactAt + 0.16), 2.4)
		local gone = t >= shatterAt
		for i, w in walls do
			if t < st.contactAt or gone then
				w.g:SetAlpha(1)
			else
				local pound = if t > st.contactAt + 0.2 then math.max(0, math.sin((t - st.contactAt) * 18 + i)) * 0.25 else 0
				local base = centre + w.n * (half + pound * 0.3)
				local hinge = 90 * (1 - stand)
				-- face inward (toward the trapped pack): local -Z = -n
				local frame = CFrame.lookAlong(base, -w.n) * rot(-hinge, 0, 0)
				w.g:PivotTo(frame)
				w.g:SetAlpha(function(_, spec)
					if w.near and (spec.role == "face" or spec.role == "back") then
						return 1 -- the near wall stands as its lit frame only (the pack stays in view)
					end
					return 0
				end)
			end
		end
		if t >= st.contactAt and not gone then
			stamp(st, "cage", wallH * stand)
		end
		-- cracks spread on the inner faces as the pack pounds on the glass
		for i, c in ipairs(cracks) do
			local w = walls[({ 1, 3, 4, 1 })[i]]
			local t0 = st.contactAt + 0.22 + (i - 1) * 0.2
			if t < t0 or gone or not c then
				hide(c)
			else
				local k = easeOut(window(t, t0, t0 + 0.25), 2)
				local pos = centre + w.n * (half - 0.4) + UP * (5 + 3 * hash(i)) + rightOf(w.n) * ((hash(i * 3) - 0.5) * half)
				c:SetSize(Vector3.new(4 + 7 * k, 4 + 7 * k, 0.2))
				c:PivotTo(CFrame.lookAlong(pos, -w.n) * rot(0, 0, 40 * i)) -- on the inner face, seen through the culled near wall
				show(c, 0.1, floorY)
			end
		end
		if gone and not shattered then
			shattered = true
			for i, w in walls do
				if not reduced or i % 2 == 1 then
					speciesBurst(st, "GlassShatter", { at = cameraFacing(centre + w.n * half + UP * 6), size = 36, lifetime = 1.0, color = TINT_SILVER })
				end
			end
			cue("CageShatter", st, centre)
		end
		return t < st.tailUntil
	end)
	-- performance: wings raised high and the head down over the pack, a downstroke as the slab falls, a hold, a release
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, st.releaseAt))
		local down = envelope(t, st.contactAt - 0.32, st.contactAt + 0.6, 0.12, 0.4)
		local rec = smooth(window(t, st.contactAt + 0.6, st.tailUntil))
		wings(motion, 80 * load * (1 - down) * (1 - rec), 0, 1)
		wings(motion, -30, -20, down)
		poseAdd(motion, "head", rot(-25, 0, 0), load + down)
		poseAdd(motion, "spine", rot(-10, 0, 0), down)
		lift(motion, 2.5 * load * (1 - rec), 0)
	end
end

-- ── Q set piece: the black-glass sky (one per client; a second Q extends it) ──────────────────────────
local glassSky = nil

local function attachGlassGrade(sk)
	if sk.grade then
		return
	end
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "L13GlassGrade"
	grade.Parent = Lighting
	sk.grade = grade
end

local function acquireSky(st, centre)
	local ownerManual = st.kind == "avatar" and player ~= nil and st.userId == player.UserId
	if glassSky and not glassSky.done then
		if st.tailUntil > glassSky.untilAt then
			glassSky.untilAt = st.tailUntil
			glassSky.castId = st.castId
			glassSky.refresh = true
		end
		if ownerManual then
			attachGlassGrade(glassSky)
		end
		return glassSky
	end
	local sk = { castId = st.castId, centre = centre, back = unitFlat(centre - (st.origin or centre), st.direction), startAt = st.windupAt, untilAt = st.tailUntil, grade = nil, poolId = tostring(st.castId) .. "#sky", quality = st.quality, bakes = {} }
	if ownerManual then
		attachGlassGrade(sk)
	end
	sk.ghost = { castId = sk.poolId, quality = sk.quality, meshes = {}, flips = nil }
	glassSky = sk
	return sk
end

local function endSky(sk)
	if sk.done then
		return
	end
	sk.done = true
	for _, h in sk.bakes do
		stopFlip(h)
	end
	if sk.grade then
		sk.grade:Destroy()
	end
	if glassSky == sk then
		glassSky = nil
	end
end

local function stepSky(now)
	local sk = glassSky
	if not sk then
		return
	end
	if sk.castId and casts[sk.castId] then
		now = clockOf(sk.castId) -- on its cast's clock while that cast runs (holds and hit-stop pause it)
	end
	if now > sk.untilAt + 0.05 then
		endSky(sk)
		return
	end
	if sk.refresh then
		sk.refresh = false
		for _, h in sk.bakes do
			stopFlip(h)
		end
		table.clear(sk.bakes)
	end
	if #sk.bakes == 0 and now >= sk.startAt + 0.3 then
		local n = if sk.quality == "Reduced" then 0 else 2
		for i = 1, n do
			local a = (i - (n + 1) / 2) * 0.9
			local pos = sk.centre + sk.back * 22 + rightOf(sk.back) * (math.sin(a) * 26) + UP * 10
			local h = speciesBurst(sk.ghost, "ShardHaze", {
				at = function()
					return cameraFacing(pos)
				end,
				size = 56, loopFor = math.max(0.2, sk.untilAt - now), brightness = 1.2, color = { emissive = SILVER, core = CORE, dark = DEEP },
			}, sk.poolId)
			if h then
				table.insert(sk.bakes, h)
			end
		end
		if #sk.bakes == 0 then
			sk.bakes[1] = false
		end
	end
	local pile = easeOut(window(now, sk.startAt, sk.startAt + 1.0), 1.8)
	local fadeOut = smooth(window(now, sk.untilAt - 0.8, sk.untilAt))
	local d = (cameraPosition() - sk.centre).Magnitude
	local near = 1 - clamp01((d - 80) / 60)
	local glass = math.min(pile, 1 - fadeOut) * near
	if sk.grade then
		sk.grade.Brightness = -0.1 * glass
		sk.grade.Contrast = 0.2 * glass
		sk.grade.Saturation = -0.15 * glass
		sk.grade.TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(196, 210, 255), glass)
	end
end

-- Q · Shattered world. A mirror wall 50 tall stands beyond the pack and a white-hot crack runs across it. It breaks into
-- a dozen shards 46 tall that drift into a ring round the pack, a black-glass owl striking in every one at the same
-- moment. The shards slam together over the centre and every reflection lands at once; the shards spring back out and
-- hang as mirrors for 8 s. The sky turns to black glass.
local Q_RING, Q_COUNT, Q_PHASE = 36, 12, 15

function Moves.Q(st)
	local fp1 = partFootprint(st, 1) or st.footprint or {}
	local centre = typeof(fp1.origin) == "Vector3" and fp1.origin or (st.aim or st.origin)
	local dir = unitFlat(fp1.direction or st.direction, st.direction)
	local reduced = st.quality == "Reduced"
	local p2 = st.partsByIndex[2] and st.partsByIndex[2].at or (st.contactAt + 0.85)
	local p3 = st.partsByIndex[3] and st.partsByIndex[3].at or (st.contactAt + 1.45)
	local casterPos = st.origin or casterFloor(st)
	local floorY = centre.Y
	acquireSky(st, centre)
	-- the wall: 4 x 3 pieces, 54 wide and 50 tall, 30 beyond the pack, turned 20 degrees off the view axis
	local wallCentre = centre + dir * 28
	local wallFacing = turnFlat(-dir, 20)
	local wallRight = rightOf(-wallFacing)
	local cols, rows = 4, 3
	local pw, ph = 54 / cols, 50 / rows
	local slots = ringPoints(fp1, Q_COUNT, Q_RING, Q_PHASE, st.direction)
	local shards = {}
	for k = 1, Q_COUNT do
		local c = (k - 1) % cols
		local r = math.floor((k - 1) / cols)
		local slot = floorBelow(slots[k])
		shards[k] = {
			piece = nil, shard = nil, owl = nil, -- built in the layer, a few per frame

			wallPos = wallCentre + wallRight * ((c - (cols - 1) / 2) * pw) + UP * (r * ph),
			slot = slot, facing = unitFlat(centre - slot),
			near = nearArc(centre, slot, casterPos, 52) or flat(slot - casterPos).Magnitude < 22,
			seed = hash(k * 7.7),
		}
		-- the planted mirror the server leaves at this slot, revealed once the shards spring back after the slam
		addMirror({
			castId = st.castId, owner = st.ownerKey, position = slot, floorY = slot.Y, facing = unitFlat(centre - slot),
			w = 7, h = 16, bornAt = st.contactAt, revealAt = st.tailUntil - 0.3, expiresAt = st.contactAt + 8.2, pending = true,
			nearCull = shards[k].near,
		})
	end
	-- the crack across the wall: a chain of white-hot segments drawn left to right through the wind-up
	local crack = {}
	local crackN = if reduced then 6 else 10
	for i = 1, crackN do
		crack[i] = mesh(st, "BeamCylinder", { material = NEON, color = CORE, outline = true, outlineColor = DEEP, size = Vector3.new(0.9, 1, 0.9) })
	end
	local crackPts = {}
	for i = 0, crackN do
		local u = i / crackN
		local y = 22 + (hash(i * 4.1 + 2) - 0.5) * 14
		crackPts[i] = wallCentre + wallRight * ((u - 0.5) * 54) + UP * y - wallFacing * 0.4
	end
	local slamRing = mesh(st, "ShockDisc", { material = NEON, color = ICE, outline = false, size = Vector3.new(4, 0.3, 4) })
	local slamCore = mesh(st, "PillarColumn", { material = NEON, color = CORE, outline = false, size = Vector3.new(6, 40, 6) })
	local slamHaze = nil -- r8 review: the deep-haze column read as a black blot over the pack; the dark layer is the shards' black-glass backs and owls
	local trails = {}
	for k = 1, Q_COUNT do
		trails[k] = mesh(st, "BeamCylinder", { material = NEON, color = COBALT, outline = false, size = Vector3.new(2, 1, 2) })
	end
	local rakes = {}
	local broke, struck, slammed = false, false, false
	local function ensure(s, k, t, budget)
		if not s.piece and budget > 0 then
			budget -= 1
			s.piece = ownGroup(st, Group.new(mirrorSpecs(pw, ph, false), 1))
			s.piece:SetFloor(floorY)
		end
		if not s.shard and budget > 0 and t >= st.windupAt + 0.12 then
			budget -= 1
			s.shard = ownGroup(st, Group.new(mirrorSpecs(13, 50, true), 1))
			s.shard:SetFloor(floorY)
		end
		if not s.owl and budget > 0 and t >= st.contactAt and not s.near and not (reduced and k % 2 == 0) then
			budget -= 1
			s.owl = ownGroup(st, newOwl(16, petModel(st)))
			s.owl:SetFloor(floorY)
		end
		return budget
	end
	addLayer(st, function(t)
		local budget = 4
		for k, s in shards do
			budget = ensure(s, k, t, budget)
		end
		-- 1. the wall rises out of the floor and stands; the crack runs across it
		local wallUp = easeOut(window(t, st.windupAt + 0.05, st.windupAt + 0.6), 2.2)
		local crackRun = window(t, st.windupAt + 0.7, st.releaseAt + 0.05)
		local breakK = easeOut(window(t, st.contactAt, st.contactAt + 0.55), 2.0)
		for k, s in shards do
			-- wall piece -> shard: fly to the ring slot, turn to face the centre, grow to the shard
			if not s.piece or not s.shard then
				-- not built yet (the first frames of the wind-up)
				if s.piece then
					s.piece:SetAlpha(1)
				end
			elseif t < st.contactAt then
				local pos = s.wallPos - UP * (1 - wallUp) * 52
				s.piece:PivotTo(CFrame.lookAlong(pos, wallFacing))
				s.piece:SetAlpha(fadeTo(0, wallUp))
				s.shard:SetAlpha(1)
			else
				s.piece:SetAlpha(1)
				local slam = easeIn(window(t, p3 - 0.22, p3), 2.2)
				local back = easeOut(window(t, p3 + 0.05, p3 + 0.5), 2)
				local inR = Q_RING * (1 - slam * (1 - back) * 0.9)
				local ringPos = centre + unitFlat(s.slot - centre) * inR
				local pos = s.wallPos:Lerp(Vector3.new(ringPos.X, floorY + 1.5, ringPos.Z), breakK)
				local face = wallFacing:Lerp(s.facing, breakK)
				face = unitFlat(face, s.facing)
				local tumble = (1 - breakK) * 140 * (s.seed - 0.5)
				local scale = 0.35 + 0.65 * breakK
				local fadeBack = smooth(window(t, st.tailUntil - 0.45, st.tailUntil - 0.15)) -- the shards hang through the tail, then hand over to the planted mirrors
				s.shard:SetScale(scale)
				s.shard:PivotTo(CFrame.lookAlong(pos, face) * rot(tumble, tumble * 0.5, 0))
				local near = s.near
				local flash = math.max(envelope(t, p2 - 0.04, p2 + 0.3, 0.04, 0.26), envelope(t, p3 - 0.02, p3 + 0.25, 0.02, 0.23))
				s.shard:SetRoleColor("face", GLASS_PANE:Lerp(CORE, flash * 0.85))
				s.shard:SetAlpha(function(_, spec)
					if near and (spec.role == "face" or spec.role == "back") then
						return 1
					end
					return fadeTo(0, 1 - fadeBack)
				end)
				-- the owl in the shard
				local owlOn = envelope(t, st.contactAt + 0.3, st.tailUntil - 0.3, 0.15, 0.3) -- an owl stays in every shard
				if s.owl and owlOn > 0 and not near and not (reduced and k % 2 == 0) then
					local strike = smooth(window(t, p2 - 0.12, p2 + 0.02)) * (1 - smooth(window(t, p2 + 0.15, p2 + 0.45)))
					local owlPos = pos + face * (0.5 + strike * 2) + UP * 9
					poseOwl(s.owl, CFrame.lookAlong(owlPos, face), 0.8 + 0.2 * strike, strike)
					s.owl:SetAlpha(fadeTo(0, owlOn * (1 - fadeBack)))
				elseif s.owl then
					s.owl:SetAlpha(1)
				end
				-- the reflection lane of the slam: a cobalt streak from the slot to the flying shard
				local tr = trails[k]
				if tr then
					if t >= p3 - 0.22 and t < p3 + 0.35 then
						local a = Vector3.new(s.slot.X, floorY + 3, s.slot.Z)
						local b = Vector3.new(pos.X, floorY + 3, pos.Z)
						local len = (b - a).Magnitude
						if len > 0.3 then
							tr:SetSize(Vector3.new(2.4, len, 2.4))
							tr:PivotTo(CFrame.lookAlong(a, (b - a).Unit) * rot(-90, 0, 0))
							show(tr, clamp01(window(t, p3, p3 + 0.35)), floorY)
						else
							hide(tr)
						end
					else
						hide(tr)
					end
				end
			end
		end
		if t < st.contactAt then
			stamp(st, "wall", 50 * wallUp)
		elseif t < p3 + 0.5 then
			stamp(st, "shards", 46 * breakK)
		end
		-- the crack
		for i, h in crack do
			local u0 = (i - 1) / crackN
			if not h or t < st.windupAt + 0.7 or crackRun < u0 or t >= st.contactAt + 0.35 then
				hide(h)
			else
				local a = crackPts[i - 1]
				local b = a:Lerp(crackPts[i], clamp01((crackRun - u0) * crackN))
				local len = (b - a).Magnitude
				if len > 0.1 then
					local burstK = window(t, st.contactAt, st.contactAt + 0.35)
					h:SetSize(Vector3.new(0.9 + 1.6 * envelope(t, st.contactAt - 0.05, st.contactAt + 0.35, 0.05, 0.3), len, 0.9))
					h:PivotTo(CFrame.lookAlong(a, (b - a).Unit) * rot(-90, 0, 0))
					show(h, burstK, floorY)
				end
			end
		end
		if crackRun > 0 and t < st.contactAt then
			stamp(st, "crack", crackRun * 54)
		end
		-- 2. it breaks
		if t >= st.contactAt and not broke then
			broke = true
			speciesBurst(st, "GlassShatter", { at = cameraFacing(wallCentre + UP * 18), size = 44, lifetime = 1.1, color = { emissive = SILVER, core = CORE, dark = Color3.fromRGB(70, 80, 112) } })
			glint(st, wallCentre + UP * 22, 44)
			if not reduced then
				speciesBurst(st, "GlassShatter", { at = cameraFacing(wallCentre + UP * 36 + wallRight * 14), size = 60, lifetime = 1.1, color = TINT })
			end
			cue("WorldShatters", st, wallCentre)
		end
		-- 3. every owl strikes in its shard
		if t >= p2 - 0.05 and not struck then
			struck = true
			for k, s in shards do
				if not s.near and (not reduced or k % 2 == 1) then
					local pos = Vector3.new(s.slot.X, floorY, s.slot.Z) + s.facing * 2.5
					table.insert(rakes, rake(st, pos, -s.facing, 12, 9, p2 - 0.03, p2 + 0.4, 1, CORE))
					glint(st, pos + UP * 18, 14)
				end
			end
			for _, fn in rakes do
				addLayer(st, fn)
			end
			cue("OwlsStrike", st, centre)
		end
		-- 4. the slam
		if t >= p3 and not slammed then
			slammed = true
			speciesBurst(st, "GlassShatter", { at = cameraFacing(centre + UP * 4), size = 48, lifetime = 1.1, color = { emissive = COBALT, core = CORE, dark = Color3.fromRGB(70, 80, 112) } })
			burst(st, "Impact", "ShockDome", { at = CFrame.new(centre), size = 50, lifetime = 0.7, color = { emissive = ICE, core = CORE, dark = SILVER } })
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(centre + UP * 0.5), size = 44, lifetime = 0.9, color = { emissive = SILVER, core = CORE, dark = Color3.fromRGB(70, 80, 112) } })
			cue("Slam", st, centre)
		end
		local slamOn = envelope(t, p3 - 0.02, p3 + 0.6, 0.03, 0.5)
		if slamOn > 0 then
			local k = easeOut(window(t, p3, p3 + 0.45), 2.2)
			if slamRing then
				local r = 4 + 26 * k
				slamRing:SetSize(Vector3.new(2 * r, 0.3, 2 * r))
				slamRing:PivotTo(CFrame.new(centre + UP * 0.3))
				show(slamRing, clamp01(0.15 + k * 0.85), floorY)
			end
			for _, pair in { { slamCore, 6, 0 }, { slamHaze, 18, 0.45 } } do
				local m = pair[1]
				if m then
					m:SetSize(Vector3.new(pair[2] * (1 + k * 0.4), 40 * (0.3 + 0.7 * slamOn), pair[2] * (1 + k * 0.4)))
					m:PivotTo(CFrame.new(centre))
					show(m, clamp01(pair[3] + (1 - slamOn) * (1 - pair[3])), floorY)
				end
			end
			stamp(st, "slam", 40 * slamOn)
		else
			hide(slamRing)
			hide(slamCore)
			hide(slamHaze)
		end
		return t < st.tailUntil
	end)
	-- performance: the owl rises on fully spread wings, eyes on the wall; it rakes with its own talons as the owls strike
	-- and dives at the slam, then settles
	st.perform = function(t, motion)
		local rise = smooth(window(t, st.windupAt, st.releaseAt)) * (1 - smooth(window(t, p3 + 0.2, st.tailUntil)))
		local strike = envelope(t, p2 - 0.12, p2 + 0.3, 0.1, 0.2)
		local dive = envelope(t, p3 - 0.2, p3 + 0.4, 0.15, 0.25)
		lift(motion, 10 * rise - 3 * dive, -10 * dive)
		wings(motion, 85 * rise * (1 - dive) - 40 * dive, 15 * rise, 1)
		poseAdd(motion, "head", rot(-15, 0, 0), rise)
		poseAdd(motion, "legL", rot(70, 0, 0), strike)
		poseAdd(motion, "legR", rot(70, 0, 0), strike)
		poseAdd(motion, "spine", rot(-20, 0, 0), dive)
		poseAdd(motion, "tail", rot(-25, 0, 0), rise)
	end
end

-- ── Event handling ───────────────────────────────────────────────────────────────────────────────
local recent = {}
L13.Recent = recent

local function onAccepted(payload)
	local kit = payload.abilityKit
	if type(kit) ~= "table" or (kit.kitId or kit.speciesId) ~= KIT_ID or payload.replay then
		stats.ignored += 1
		return
	end
	if casts[payload.castId] then
		return
	end
	stats.accepted += 1
	local st = newState(payload)
	casts[st.castId] = st
	qualityOf(st)
	-- mirrors the server knows that this client does not (joined late, or dropped): stand them up now
	local hook = kit.hook and kit.hook.mirror
	if type(hook) == "table" then
		for _, live in hook.live or {} do
			if live.id and not mirrors[live.id] and typeof(live.at) == "Vector3" then
				addMirror({ id = live.id, castId = nil, owner = st.ownerKey, position = live.at, floorY = live.at.Y,
					facing = unitFlat((st.aim or st.origin or live.at) - live.at), bornAt = worldNow() - 1, expiresAt = (live.expiresAt or (serverNow() + 4)) })
			end
		end
	end
	if st.kind == "avatar" then
		local hm = handMirrorFor(st)
		hm.userId = st.userId
	end
	local script = Moves[st.slot]
	if script then
		local ta0 = os.clock()
		local ok, err = pcall(script, st)
		local ams = (os.clock() - ta0) * 1000
		stats.acceptMaxMs = math.max(stats.acceptMaxMs or 0, ams)
		if not ok then
			noteError(err)
			warn("[L13] " .. tostring(err))
		end
	end
	local ok, err = pcall(scheduleReflections, st)
	if not ok then
		noteError(err)
	end
end

-- A planted mirror (ground Mark apply with an echo id) or a reflection (Mark strike with a mirror id).
local function onVerb(payload)
	if payload.verb ~= "Mark" or type(payload.targets) ~= "table" then
		return
	end
	local st = casts[payload.castId] or recent[payload.castId]
	if not st then
		return
	end
	for _, target in payload.targets do
		if target.phase == "apply" and target.ground and target.echo and typeof(target.to) == "Vector3" then
			if not mirrors[target.echo] then
				local best, bestD = nil, 6
				for _, m in mirrors do
					if m.pending and not m.id and m.castId == payload.castId then
						local d = flat(m.position - target.to).Magnitude
						if d < bestD then
							best, bestD = m, d
						end
					end
				end
				local base = if casts[payload.castId] then clockOf(payload.castId) else worldNow() - (st.lag or 0)
				local expires = base + (target.duration or 8)
				if best then
					best.pending = false
					bindMirror(best, target.echo, expires)
				else
					addMirror({ id = target.echo, castId = payload.castId, owner = st.ownerKey, position = target.to, floorY = target.to.Y,
						facing = unitFlat((st.origin or target.to) - target.to), bornAt = base, expiresAt = expires, lag = st.lag })
				end
			end
		elseif target.phase == "strike" and target.mirror and type(target.footprint) == "table" then
			local key = tostring(target.mirror) .. ":" .. tostring(payload.part)
			if not st.reflected[key] and not st.done then
				st.reflected[key] = true
				local m = mirrors[target.mirror]
				-- the Q's own shards draw their slam themselves
				local own = st.slot == "Q" and m and m.castId == st.castId
				if not own then
					drawReflection(st, m and m.position or target.from or target.footprint.origin, target.footprint, clockOf(st.castId), m)
				end
			end
		end
	end
end

local function onEvent(kind, payload)
	if type(payload) ~= "table" then
		return
	end
	if kind == "CastAccepted" then
		onAccepted(payload)
		return
	end
	if kind == "CastVerb" then
		onVerb(payload)
		return
	end
	local st = casts[payload.castId]
	if not st then
		return
	end
	if kind == "CastResolved" then
		st.resolved = true
		if payload.outcome == "canceled" then
			finishState(st)
		end
	elseif kind == "CastRejected" then
		finishState(st)
	end
end

-- ── Frame step ───────────────────────────────────────────────────────────────────────────────────
local poseStats = { frames = 0, micros = 0, maxMicros = 0 }

local function step()
	if not enabled() then
		if next(casts) then
			for _, st in casts do
				finishState(st)
			end
		end
		for _, m in mirrors do
			destroyMirror(m)
		end
		return
	end
	stats.frames += 1
	if visCount and visCount > 0 then
		stats.visN = (stats.visN or 0) + 1
		stats.visSum = (stats.visSum or 0) + visCount
		stats.visMax = math.max(stats.visMax or 0, visCount)
	end
	visCount = 0
	occlusionFrame()
	mirrorBuilds = 3
	mirrorTick += 1
	if next(warmModels) then
		warmOwlPool()
	end
	-- performances first, so the sockets the layers read are this frame's pose
	local petMotions = {}
	for _, st in casts do
		st.t = clockOf(st.castId)
		if st.perform and st.kind == "pet" then
			local model = petModel(st)
			if model and model.PrimaryPart then
				local motion = petMotions[model] or {}
				petMotions[model] = motion
				local ok, err = pcall(st.perform, st.t, motion)
				if not ok then
					noteError(err)
				end
			end
		end
	end
	if next(petMotions) then
		local t0 = os.clock()
		for model, motion in petMotions do
			local ok, err = pcall(applyPose, model, motion)
			if not ok then
				noteError(err)
			end
		end
		local us = (os.clock() - t0) * 1e6
		poseStats.frames += 1
		poseStats.micros += us
		poseStats.maxMicros = math.max(poseStats.maxMicros, us)
	end
	local tq0 = os.clock()
	for id, st in casts do
		qualityOf(st)
		local alive = false
		for i = #st.layers, 1, -1 do
			local ok, keep = pcall(st.layers[i], st.t)
			if not ok then
				noteError(keep)
				keep = false
			end
			if keep then
				alive = true
			else
				table.remove(st.layers, i)
			end
		end
		-- ends on the cast clock only (batch 1 G19): a Director hold pauses st.t, so a frozen gate hold keeps every layer
		if (not alive and st.t > st.releaseAt) or st.t > st.tailUntil + 0.5 then
			recent[id] = st
			task.delay(8, function()
				recent[id] = nil
			end)
			finishState(st)
		end
	end
	local dtLayers = (os.clock() - tq0) * 1000
	stats.tLayers = (stats.tLayers or 0) + dtLayers
	stats.maxLayers = math.max(stats.maxLayers or 0, dtLayers)
	tq0 = os.clock()
	local now = worldNow()
	for _, m in mirrors do
		local ok, err = pcall(stepMirror, m, mirrorNow(m))
		if not ok then
			noteError(err)
			destroyMirror(m)
		end
	end
	for key, h in handMirrors do
		if h.group then
			local ok, keep = pcall(stepHandMirror, h, now)
			if not ok or not keep then
				if h.group then
					h.group:Destroy()
				end
				handMirrors[key] = nil
			end
		else
			handMirrors[key] = nil
		end
	end
	local dtMirrors = (os.clock() - tq0) * 1000
	stats.tMirrors = (stats.tMirrors or 0) + dtMirrors
	stats.maxMirrors = math.max(stats.maxMirrors or 0, dtMirrors)
	tq0 = os.clock()
	local ok, err = pcall(stepSky, now)
	if not ok then
		noteError(err)
	end
	law11OwnPass()
	local dtLaw11 = (os.clock() - tq0) * 1000
	stats.tLaw11 = (stats.tLaw11 or 0) + dtLaw11
	stats.maxLaw11 = math.max(stats.maxLaw11 or 0, dtLaw11)
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
local RenderStats = (function()
	local ok, v = pcall(function()
		return game:GetService("Stats")
	end)
	return if ok then v else nil
end)()
function L13.Start()
	if started then
		return
	end
	started = true
	L13.connections = {}
	RunService:BindToRenderStep("L13SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
		local t0 = os.clock()
		if IS_STUDIO and RenderStats then -- Studio-only render sampler (phase 5 frame-time study): busy = an L13 cast or mirror lives
			local key = if next(casts) or next(mirrors) then "rb" else "ri"
			stats[key .. "N"] = (stats[key .. "N"] or 0) + 1
			stats[key .. "Cpu"] = (stats[key .. "Cpu"] or 0) + RenderStats.RenderCPUFrameTime * 1000
			stats[key .. "Gpu"] = (stats[key .. "Gpu"] or 0) + RenderStats.RenderGPUFrameTime * 1000
			stats[key .. "Draw"] = (stats[key .. "Draw"] or 0) + RenderStats.SceneDrawcallCount
			stats[key .. "KTri"] = (stats[key .. "KTri"] or 0) + RenderStats.SceneTriangleCount / 1000
		end
		local ok, err = pcall(step)
		if next(casts) or next(mirrors) then
			local ms = (os.clock() - t0) * 1000
			stats.busyFrames = (stats.busyFrames or 0) + 1
			stats.busyMs = (stats.busyMs or 0) + ms
			stats.peakMs = math.max(stats.peakMs or 0, ms)
			if ms > 4 then
				stats.over4 = (stats.over4 or 0) + 1
			end
		end
		if not ok then
			noteError(err)
		end
	end)
	task.spawn(function()
		local net = ReplicatedStorage:WaitForChild("EchowingNet", math.huge)
		local remote = net and net:WaitForChild("CastFX", math.huge)
		if not remote or L13.stopped then
			return
		end
		L13.connections[#L13.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
			local ok, err = pcall(onEvent, kind, payload)
			if not ok then
				noteError(err)
			end
		end)
	end)
	local warmed = false
	local function warm()
		if warmed or not (Flip and Flip.Preload) then
			return
		end
		warmed = true
		local list = { { "Energy", "RingPulse" }, { "Energy", "SparkShower" }, { "Energy", "Starburst" }, { "Impact", "RubbleSpray" },
			{ "Impact", "SmokeLinger" }, { "Impact", "ShockRingGround" }, { "Impact", "ShockDome" }, { "Impact", "DustSkirt" }, { "Impact", "SpeedCone" } }
		for _, effect in { "GlassShatter", "MirrorGlint", "ShardHaze" } do
			if speciesReady(effect) then
				table.insert(list, { LIB, effect })
			end
		end
		task.spawn(function()
			pcall(Flip.Preload, list)
		end)
	end
	warm()
end

L13.Stats = poseStats -- re-pose cost (gate convention: poseFrames, poseMicros, poseMaxMicros)
setmetatable(poseStats, { __index = function(_, k)
	if k == "poseFrames" then
		return poseStats.frames
	elseif k == "poseMicros" then
		return if poseStats.frames > 0 then poseStats.micros / poseStats.frames else 0
	elseif k == "poseMaxMicros" then
		return poseStats.maxMicros
	elseif k == "casts" then
		return stats.accepted
	end
	return nil
end })

function L13.Debug()
	local live = {}
	for id, st in casts do
		local budget = nil
		if Flip and Flip.Budget then
			local ok, b = pcall(Flip.Budget, id)
			budget = ok and b or nil
		end
		table.insert(live, { castId = id, slot = st.slot, beat = st.beat, kind = st.kind, layers = #st.layers, quality = st.quality, flipBudget = budget, flips = #st.flips, own = #st.own })
	end
	local count, bound = 0, 0
	for _, m in mirrors do
		count += 1
		if m.id then
			bound += 1
		end
	end
	return { stats = stats, live = live, mirrors = count, boundMirrors = bound, species = speciesReady(), sky = glassSky ~= nil,
		pose = { frames = poseStats.frames, avgMicros = if poseStats.frames > 0 then poseStats.micros / poseStats.frames else 0, maxMicros = poseStats.maxMicros } }
end

function L13.Mirrors()
	local out = {}
	for key, m in mirrors do
		table.insert(out, { key = key, id = m.id, castId = m.castId, position = m.position, h = m.h, expiresIn = m.expiresAt - worldNow(), pending = m.pending == true })
	end
	return out
end

function L13.WaitFreeze(slot, field, offset, kind, timeout)
	if not IS_STUDIO then
		return nil
	end
	local deadline = os.clock() + (timeout or 10)
	local st
	while os.clock() < deadline do
		for _, candidate in casts do
			if candidate.slot == slot and (kind == nil or candidate.kind == kind) and not candidate.frozenSeen then
				st = candidate
				break
			end
		end
		if st then
			break
		end
		task.wait()
	end
	if not st then
		return { error = "no cast" }
	end
	st.frozenSeen = true
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	while clockOf(st.castId) < target and os.clock() < deadline + 10 do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		L13.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

function L13.FreezeAt(castId, field, offset)
	local st = casts[castId]
	if not IS_STUDIO or not st then
		return { error = "no cast" }
	end
	if Director and Director.Thaw then
		Director.Thaw()
	end
	L13.frozen = false
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	local deadline = os.clock() + 10
	while clockOf(castId) < target and os.clock() < deadline do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		L13.frozen = true
	end
	return { castId = castId, frozenAt = clockOf(castId) - st.windupAt }
end

function L13.Thaw()
	L13.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

function L13.Stop()
	L13.stopped = true
	RunService:UnbindFromRenderStep("L13SpeciesLayers")
	for _, c in L13.connections or {} do
		c:Disconnect()
	end
	for _, st in casts do
		finishState(st)
	end
	for _, m in mirrors do
		destroyMirror(m)
	end
	for key, h in handMirrors do
		if h.group then
			h.group:Destroy()
		end
		handMirrors[key] = nil
	end
	if glassSky then
		endSky(glassSky)
	end
end

function L13.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	L13.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("L13StudioBridge")
	if bridge then
		bridge.OnInvoke = function(command, ...)
			local fn = fresh[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
	end
	return true
end

function L13.LayerLog(castId)
	if castId then
		return layerLogs[castId]
	end
	local out = {}
	for _, id in layerOrder do
		table.insert(out, layerLogs[id])
	end
	return out
end

-- Studio bench: re-pose cost of n L13 atlas owls with a full cast pose.
function L13.Bench(n, frames)
	if not IS_STUDIO then
		return nil
	end
	local Rig = require(ReplicatedStorage.Shared.Pets.AtlasPetRig)
	local models = {}
	for i = 1, n or 5 do
		local m = Rig.Build(KIT_ID)
		m:PivotTo(CFrame.new(40 + i * 14, 0, 300))
		m.Parent = folderFx()
		models[i] = m
	end
	local total, peak = 0, 0
	for _ = 1, frames or 120 do
		local t0 = os.clock()
		for _, m in models do
			local motion = {}
			lift(motion, 4, -6)
			wings(motion, 60, 10, 1)
			poseAdd(motion, "head", rot(-20, 15, 0), 1)
			poseAdd(motion, "spine", rot(5, -10, 0), 1)
			poseAdd(motion, "legL", rot(60, 0, 0), 1)
			poseAdd(motion, "legR", rot(60, 0, 0), 1)
			poseAdd(motion, "tail", rot(20, 0, 0), 1)
			applyPose(m, motion)
		end
		local ms = (os.clock() - t0) * 1000
		total += ms
		peak = math.max(peak, ms)
		RunService.RenderStepped:Wait()
	end
	for _, m in models do
		m:Destroy()
	end
	return { bodies = n or 5, frames = frames or 120, avgMs = total / (frames or 120), peakMs = peak }
end

L13.Moves = Moves

if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("L13StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "L13StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = L13[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

L13.Start()

return L13
